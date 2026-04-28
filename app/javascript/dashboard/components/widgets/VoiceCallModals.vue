<!-- eslint-disable -->
<script>
/* eslint-disable no-underscore-dangle, no-unused-expressions */
import { ref, computed, onMounted, onBeforeUnmount } from 'vue';
import Modal from 'dashboard/components/Modal.vue';
import voiceSIPClient from 'dashboard/helper/VoiceSIPClient';
import { useStore } from 'dashboard/composables/store';
import Auth from 'dashboard/api/auth';

export default {
  name: 'VoiceCallModals',
  components: { Modal },
  setup() {
    const store = useStore();

    // --- State ---
    const showIncomingCall = ref(false);
    const showActiveCall = ref(false);
    const incomingCallFrom = ref('');
    const incomingSession = ref(null);
    const activeCallNumber = ref('');
    const activeSession = ref(null);
    const callStatus = ref('');
    const callDuration = ref(0);
    const callTimer = ref(null);
    const isMuted = ref(false);
    const isOnHold = ref(false);
    const remoteAudio = ref(null);

    // Transfer
    const showTransferPanel = ref(false);
    const transferTarget = ref('');

    // Presencia SIP — agentes registrados (recibidos por BroadcastChannel)
    const sipOnlineAgents = ref({}); // { userId: { name, extension, lastSeen } }
    const AGENT_STALE_MS = 90000;    // 90s sin heartbeat → considerado offline

    const connectedAgents = computed(() => {
      const now = Date.now();
      return Object.values(sipOnlineAgents.value)
        .filter(a => (now - a.lastSeen) < AGENT_STALE_MS)
        .sort((a, b) => a.name.localeCompare(b.name));
    });

    const updatePresence = (userId, name, extension, timestamp) => {
      sipOnlineAgents.value = {
        ...sipOnlineAgents.value,
        [userId]: { name, extension, lastSeen: timestamp || Date.now() },
      };
    };
    const removePresence = (userId) => {
      const copy = { ...sipOnlineAgents.value };
      delete copy[userId];
      sipOnlineAgents.value = copy;
    };

    // Estado de registro SIP del usuario actual
    const sipConfigured  = ref(false);  // true = tiene credenciales guardadas
    const sipRegistered  = ref(false);  // true = JsSIP registrado exitosamente
    const sipCurrentExt  = ref('');

    // Modal de configuración SIP por usuario
    const showSipConfig     = ref(false);
    const showSipAdvanced   = ref(false);
    const sipRegError       = ref('');
    const sipConfigForm = ref({
      websocket_server: 'wss://demo.1980tic.cloud:443/ws',
      domain:           'demo.1980tic.cloud',
      sipUser:          '',
      password:         '',
    });

    // Pre-rellena el formulario con credenciales existentes al abrir el modal
    const openSipConfig = () => {
      sipRegError.value = '';
      const cu  = store.getters['getCurrentUser'];
      const aid = store.getters['getCurrentAccountId'];
      if (cu?.id && aid) {
        const stored = JSON.parse(localStorage.getItem(`vc_sip_${aid}_${cu.id}`) || 'null');
        if (stored) {
          sipConfigForm.value.websocket_server = stored.websocket_server || 'wss://demo.1980tic.cloud:443/ws';
          sipConfigForm.value.domain           = stored.domain           || 'demo.1980tic.cloud';
          sipConfigForm.value.sipUser          = stored.extension        || '';
          sipConfigForm.value.password         = stored.password         || '';
        }
      }
      showSipConfig.value = true;
    };

    const saveSipConfig = async () => {
      const currentUser = store.getters['getCurrentUser'];
      const accountId   = store.getters['getCurrentAccountId'];
      if (!currentUser?.id || !accountId) {
        sipRegError.value = 'Error: sesión no disponible, recarga la página';
        return;
      }
      if (!sipConfigForm.value.sipUser || !sipConfigForm.value.password) return;
      sipRegError.value = '';
      const key = `vc_sip_${accountId}_${currentUser.id}`;
      localStorage.setItem(key, JSON.stringify({
        websocket_server: sipConfigForm.value.websocket_server || 'wss://demo.1980tic.cloud:443/ws',
        domain:           sipConfigForm.value.domain           || 'demo.1980tic.cloud',
        extension:        sipConfigForm.value.sipUser,
        password:         sipConfigForm.value.password,
        display_name:     currentUser.name,
      }));

      // Actualizar phone_number en el perfil del agente para que aparezca en la lista de agentes
      try {
        await Auth.profileUpdate({ phone_number: sipConfigForm.value.sipUser });
        await store.dispatch('agents/get');
      } catch (e) {
        // handled silently
      }

      showSipConfig.value = false;
      sipRegistered.value = false;
      sipConfigured.value = true;
      // Re-inicializar JsSIP con las nuevas credenciales
      if (window.voiceSIPReinit) window.voiceSIPReinit();
    };

    // Device
    const showDevicePanel = ref(false);
    const audioInputDevices = ref([]);
    const audioOutputDevices = ref([]);
    const selectedInputId = ref('');
    const selectedOutputId = ref('');

    // Ringtone — pre-created context to bypass browser autoplay policy
    let ringtoneCtx = null;
    let ringtoneTimer = null;
    let sharedAudioCtx = null;
    const initAudioCtx = () => {
      if (sharedAudioCtx) return;
      try {
        const Ctx = window.AudioContext || window.webkitAudioContext;
        if (Ctx) { sharedAudioCtx = new Ctx(); }
      } catch (_e) { /* handled silently */
      }
    };

    // BroadcastChannel para coordinación multi-agente
    let callBroadcast = null;
    try { callBroadcast = new BroadcastChannel('voice_call_1980'); } catch (_e) { /* handled silently */ }

    // --- Computed ---
    const callStatusText = computed(() => {
      const map = { ringing: 'Llamando...', progress: 'Conectando...', confirmed: 'En llamada' };
      return map[callStatus.value] || callStatus.value;
    });

    const formattedDuration = computed(() => {
      const m = Math.floor(callDuration.value / 60).toString().padStart(2, '0');
      const s = (callDuration.value % 60).toString().padStart(2, '0');
      return `${m}:${s}`;
    });

    // --- Timer ---
    const startCallTimer = () => {
      callDuration.value = 0;
      callTimer.value = setInterval(() => { callDuration.value += 1; }, 1000);
    };

    const stopCallTimer = () => {
      if (callTimer.value) { clearInterval(callTimer.value); callTimer.value = null; }
      callDuration.value = 0;
    };

    // --- Ringtone (Web Audio API) ---
    const startRingtone = () => {
      try {
        const Ctx = window.AudioContext || window.webkitAudioContext;
        if (!Ctx) return;
        // Reutilizar contexto pre-desbloqueado por gesture del usuario
        ringtoneCtx = sharedAudioCtx || new Ctx();
        const beep = () => {
          if (!ringtoneCtx || ringtoneCtx.state === 'closed') return;
          [[440, 0], [480, 0.55]].forEach(([freq, delay]) => {
            const osc = ringtoneCtx.createOscillator();
            const gain = ringtoneCtx.createGain();
            osc.connect(gain);
            gain.connect(ringtoneCtx.destination);
            osc.type = 'sine';
            osc.frequency.value = freq;
            const t = ringtoneCtx.currentTime + delay;
            gain.gain.setValueAtTime(0.35, t);
            gain.gain.exponentialRampToValueAtTime(0.001, t + 0.45);
            osc.start(t);
            osc.stop(t + 0.45);
          });
        };
        const play = () => { beep(); ringtoneTimer = setInterval(beep, 2200); };
        // resume() desbloquea contextos suspendidos por autoplay policy
        if (ringtoneCtx.state === 'suspended') {
          ringtoneCtx.resume().then(play).catch(play);
        } else {
          play();
        }
      } catch (e) {
        // handled silently
      }
    };

    const stopRingtone = () => {
      if (ringtoneTimer) { clearInterval(ringtoneTimer); ringtoneTimer = null; }
      // No cerrar sharedAudioCtx, solo el ringtoneCtx si es diferente
      try {
        if (ringtoneCtx && ringtoneCtx !== sharedAudioCtx) ringtoneCtx.close();
      } catch (_e) { /* handled silently */
      }
      ringtoneCtx = null;
    };

    // --- Desktop notification ---
    const showDesktopNotification = (from) => {
      if (!('Notification' in window)) return;
      const show = () => {
        try {
          const notif = new Notification('📞 Llamada entrante', { body: `De: ${from}`, requireInteraction: true });
          notif.addEventListener('error', () => { /* no-op */ });
        } catch (_e) { /* handled silently */
        }
      };
      if (Notification.permission === 'granted') {
        show();
      } else if (Notification.permission !== 'denied') {
        Notification.requestPermission().then(p => { if (p === 'granted') show(); });
      }
    };

    // --- Audio devices ---
    const loadAudioDevices = async () => {
      try {
        const devs = await navigator.mediaDevices.enumerateDevices();
        audioInputDevices.value = devs.filter(d => d.kind === 'audioinput');
        audioOutputDevices.value = devs.filter(d => d.kind === 'audiooutput');
      } catch (e) {
        // handled silently
      }
    };

    const changeOutputDevice = async (deviceId) => {
      if (!remoteAudio.value || typeof remoteAudio.value.setSinkId !== 'function') return;
      try {
        await remoteAudio.value.setSinkId(deviceId);
      } catch (e) {
        // handled silently
      }
    };

    const changeInputDevice = async (deviceId) => {
      if (!activeSession.value) return;
      try {
        const stream = await navigator.mediaDevices.getUserMedia({
          audio: { deviceId: { exact: deviceId } }, video: false,
        });
        const track = stream.getAudioTracks()[0];
        const pc = activeSession.value.connection;
        if (pc) {
          const sender = pc.getSenders().find(s => s.track && s.track.kind === 'audio');
          if (sender) {
            await sender.replaceTrack(track);
          }
        }
      } catch (e) {
        // handled silently
      }
    };

    const toggleDevicePanel = () => {
      showDevicePanel.value = !showDevicePanel.value;
      showTransferPanel.value = false;
      if (showDevicePanel.value) loadAudioDevices();
    };

    const toggleTransfer = () => {
      showTransferPanel.value = !showTransferPanel.value;
      showDevicePanel.value = false;
    };

    // --- Cleanup (moved before first usage to avoid no-use-before-define) ---
    const cleanup = () => {
      stopCallTimer();
      stopRingtone();
      showActiveCall.value = false;
      showTransferPanel.value = false;
      showDevicePanel.value = false;
      activeSession.value = null;
      activeCallNumber.value = '';
      callStatus.value = '';
      isMuted.value = false;
      isOnHold.value = false;
      transferTarget.value = '';
    };

    // --- Transfer ---
    const doTransfer = () => {
      if (!activeSession.value || !transferTarget.value) return;
      const domain = voiceSIPClient.config?.domain ||
                     sipConfigForm.value.domain ||
                     'demo.1980tic.cloud';
      try {
        activeSession.value.refer(`sip:${transferTarget.value}@${domain}`);
        cleanup();
      } catch (e) {
        // handled silently
      }
    };

    // --- Remote audio attach ---
    const attachRemoteAudio = (session) => {
      session.on('peerconnection', (e) => {
        const pc = e.peerconnection;
        pc.ontrack = (event) => {
          if (event.streams && event.streams[0] && remoteAudio.value) {
            remoteAudio.value.srcObject = event.streams[0];
          }
        };
        pc.addEventListener('addstream', (event) => {
          if (remoteAudio.value) {
            remoteAudio.value.srcObject = event.stream;
          }
        });
      });
    };

    // --- Incoming call ---
    const handleIncomingCall = (session) => {
      const from = session.remote_identity.uri.user;
      incomingSession.value = session;
      incomingCallFrom.value = from;
      showIncomingCall.value = true;
      startRingtone();
      showDesktopNotification(from);
    };

    const acceptCall = () => {
      if (!incomingSession.value) return;
      stopRingtone();
      // Notificar a otros agentes (otras pestañas) que la llamada fue contestada
      try { if (callBroadcast) callBroadcast.postMessage({ type: 'call-answered' }); } catch (_e) { /* handled silently */ }
      const session = incomingSession.value;

      session.on('confirmed', () => {
        callStatus.value = 'confirmed';
        startCallTimer();
      });
      session.on('ended', () => { cleanup(); });
      session.on('failed', () => { cleanup(); });

      attachRemoteAudio(session);
      session.answer({ mediaConstraints: { audio: true, video: false } });

      activeSession.value = session;
      activeCallNumber.value = incomingCallFrom.value;
      callStatus.value = 'progress';
      showIncomingCall.value = false;
      showActiveCall.value = true;
      incomingSession.value = null;
    };

    const rejectCall = () => {
      stopRingtone();
      if (incomingSession.value) {
        incomingSession.value.terminate();
        incomingSession.value = null;
      }
      showIncomingCall.value = false;
    };

    // --- Controls ---
    const toggleMute = () => {
      if (!activeSession.value) return;
      isMuted.value ? activeSession.value.unmute() : activeSession.value.mute();
      isMuted.value = !isMuted.value;
    };

    const toggleHold = () => {
      if (!activeSession.value) return;
      isOnHold.value ? activeSession.value.unhold() : activeSession.value.hold();
      isOnHold.value = !isOnHold.value;
    };

    const hangUp = () => {
      if (activeSession.value) activeSession.value.terminate();
      cleanup();
    };

    // --- Outgoing call ---
    const makeCall = (phoneNumber) => {
      const session = voiceSIPClient.makeCall(phoneNumber);
      if (!session) {
        return;
      }

      activeSession.value = session;
      activeCallNumber.value = phoneNumber;
      callStatus.value = 'ringing';
      showActiveCall.value = true;

      session.on('progress', () => { callStatus.value = 'progress'; });
      session.on('confirmed', () => { callStatus.value = 'confirmed'; startCallTimer(); });
      session.on('ended', () => { cleanup(); });
      session.on('failed', () => { cleanup(); });

      attachRemoteAudio(session);
    };

    // Exponer globalmente
    window.voiceCallModals = { makeCall };

    const _openSipConfigHandler    = ()  => openSipConfig();
    const _incomingCallHandler     = (e) => handleIncomingCall(e.detail.session);
    const _sipNotConfiguredHandler  = ()  => {
      sipConfigured.value = false;
      sipRegistered.value = false;
      openSipConfig();
    };
    const _sipRegisteredHandler     = (e) => {
      sipRegistered.value = true;
      sipConfigured.value = true;
      sipRegError.value   = '';
      sipCurrentExt.value = e.detail?.userInfo?.extension || '';
    };
    const _sipRegFailedHandler = (e) => {
      sipRegistered.value = false;
      const code = e.detail?.status || '';
      const cause = e.detail?.cause || '';
      sipRegError.value = `Error de registro SIP${code ? ` (${code})` : ''}${cause ? ': ' + cause : ''}`;
    };

    onMounted(() => {
      // Leer estado SIP existente en localStorage para mostrar estado correcto inmediatamente
      try {
        const cu  = store.getters['getCurrentUser'];
        const aid = store.getters['getCurrentAccountId'];
        if (cu?.id && aid) {
          const stored = JSON.parse(localStorage.getItem(`vc_sip_${aid}_${cu.id}`) || 'null');
          if (stored?.extension && stored?.password) {
            sipConfigured.value = true;
            sipCurrentExt.value = stored.extension;
          }
        }
      } catch (_e) { /* handled silently */
      }

      window.addEventListener('voice:openSipConfig',   _openSipConfigHandler);
      window.addEventListener('voice:incomingCall',    _incomingCallHandler);
      window.addEventListener('voice:sipNotConfigured', _sipNotConfiguredHandler);
      window.addEventListener('sip:registered',         _sipRegisteredHandler);
      window.addEventListener('sip:registrationFailed', _sipRegFailedHandler);

      // Pre-desbloquear AudioContext en primer gesto del usuario
      document.addEventListener('click', initAudioCtx);
      document.addEventListener('keydown', initAudioCtx);

      // BroadcastChannel: call-answered + presencia SIP
      if (callBroadcast) {
        callBroadcast.onmessage = (e) => {
          const { type, userId, name, extension, timestamp } = e.data;

          if (type === 'call-answered' && showIncomingCall.value) {
            stopRingtone();
            showIncomingCall.value = false;
            incomingSession.value = null;
          }

          if (type === 'sip-online' || type === 'sip-im-online' || type === 'sip-heartbeat') {
            if (userId && name && extension) updatePresence(userId, name, extension, timestamp);
          }

          if (type === 'sip-offline' && userId) {
            removePresence(userId);
          }
        };

        // Solicitar lista de agentes conectados
        try { callBroadcast.postMessage({ type: 'sip-who-is-online' }); } catch (_e) { /* handled silently */ }
      }
    });

    onBeforeUnmount(() => {
      cleanup();
      window.removeEventListener('voice:openSipConfig',   _openSipConfigHandler);
      window.removeEventListener('voice:incomingCall',    _incomingCallHandler);
      window.removeEventListener('voice:sipNotConfigured', _sipNotConfiguredHandler);
      window.removeEventListener('sip:registered',         _sipRegisteredHandler);
      window.removeEventListener('sip:registrationFailed', _sipRegFailedHandler);
      document.removeEventListener('click', initAudioCtx);
      document.removeEventListener('keydown', initAudioCtx);
      try { if (sharedAudioCtx) sharedAudioCtx.close(); } catch (_e) { /* handled silently */ }
      try { if (callBroadcast) callBroadcast.close(); } catch (_e) { /* handled silently */ }
    });

    return {
      showIncomingCall, showActiveCall, incomingCallFrom, activeCallNumber,
      callStatusText, formattedDuration, callDuration,
      isMuted, isOnHold, remoteAudio,
      showTransferPanel, transferTarget, connectedAgents,
      showDevicePanel, audioInputDevices, audioOutputDevices, selectedInputId, selectedOutputId,
      acceptCall, rejectCall, toggleMute, toggleHold, hangUp, makeCall,
      doTransfer, toggleTransfer, changeOutputDevice, changeInputDevice, toggleDevicePanel,
      showSipConfig, showSipAdvanced, sipConfigForm, saveSipConfig, openSipConfig, sipRegError,
      sipConfigured, sipRegistered, sipCurrentExt,
    };
  },
};
</script>

<template>
  <!-- Modal llamada entrante -->
  <Modal
    v-model:show="showIncomingCall"
    :close-on-backdrop-click="false"
    :show-close-button="false"
    :on-close="rejectCall"
  >
    <div class="vc-incoming">
      <div class="vc-avatar vc-avatar--pulse">
        <svg viewBox="0 0 24 24" fill="currentColor" width="32" height="32">
          <path
            d="M6.62 10.79c1.44 2.83 3.76 5.14 6.59 6.59l2.2-2.2c.27-.27.67-.36 1.02-.24 1.12.37 2.33.57 3.57.57.55 0 1 .45 1 1V20c0 .55-.45 1-1 1-9.39 0-17-7.61-17-17 0-.55.45-1 1-1h3.5c.55 0 1 .45 1 1 0 1.25.2 2.45.57 3.57.11.35.03.74-.25 1.02l-2.2 2.2z"
          />
        </svg>
      </div>
      <p class="vc-label">Llamada entrante</p>
      <h2 class="vc-number">{{ incomingCallFrom }}</h2>
      <div class="vc-row vc-row--gap mt-6">
        <button class="vc-action-btn vc-action-btn--reject" @click="rejectCall">
          <svg
            viewBox="0 0 24 24"
            fill="currentColor"
            width="20"
            height="20"
            style="transform: rotate(135deg)"
          >
            <path
              d="M6.62 10.79c1.44 2.83 3.76 5.14 6.59 6.59l2.2-2.2c.27-.27.67-.36 1.02-.24 1.12.37 2.33.57 3.57.57.55 0 1 .45 1 1V20c0 .55-.45 1-1 1-9.39 0-17-7.61-17-17 0-.55.45-1 1-1h3.5c.55 0 1 .45 1 1 0 1.25.2 2.45.57 3.57.11.35.03.74-.25 1.02l-2.2 2.2z"
            />
          </svg>
          Rechazar
        </button>
        <button class="vc-action-btn vc-action-btn--accept" @click="acceptCall">
          <svg viewBox="0 0 24 24" fill="currentColor" width="20" height="20">
            <path
              d="M6.62 10.79c1.44 2.83 3.76 5.14 6.59 6.59l2.2-2.2c.27-.27.67-.36 1.02-.24 1.12.37 2.33.57 3.57.57.55 0 1 .45 1 1V20c0 .55-.45 1-1 1-9.39 0-17-7.61-17-17 0-.55.45-1 1-1h3.5c.55 0 1 .45 1 1 0 1.25.2 2.45.57 3.57.11.35.03.74-.25 1.02l-2.2 2.2z"
            />
          </svg>
          Aceptar
        </button>
      </div>
    </div>
  </Modal>

  <!-- Modal configuración SIP por usuario -->
  <Teleport to="body">
    <div
      v-if="showSipConfig"
      class="vc-sip-backdrop"
      @click.self="showSipConfig = false"
    >
      <div class="vc-sip-config">
        <p class="vc-sip-config-title">Conectar teléfono SIP</p>
        <p class="vc-sip-config-sub">
          Ingresa tu número y contraseña SIP — tu administrador te los
          proporciona
        </p>

        <label class="vc-panel-label">Número / Usuario SIP</label>
        <input
          v-model="sipConfigForm.sipUser"
          class="vc-input"
          placeholder="ej: 3336025219"
          type="tel"
          autocomplete="username"
        />

        <label class="vc-panel-label">Contraseña SIP</label>
        <input
          v-model="sipConfigForm.password"
          class="vc-input"
          type="password"
          placeholder="••••••"
          autocomplete="current-password"
        />

        <!-- Ajustes avanzados (ocultos por defecto) -->
        <button
          type="button"
          class="vc-sip-advanced-toggle"
          @click="showSipAdvanced = !showSipAdvanced"
        >
          {{ showSipAdvanced ? '▲' : '▼' }} Ajustes avanzados (servidor /
          dominio)
        </button>
        <template v-if="showSipAdvanced">
          <label class="vc-panel-label">Servidor WebSocket</label>
          <input
            v-model="sipConfigForm.websocket_server"
            class="vc-input"
            placeholder="wss://tu-pbx.com:443/ws"
          />
          <label class="vc-panel-label">Dominio SIP</label>
          <input
            v-model="sipConfigForm.domain"
            class="vc-input"
            placeholder="tu-pbx.com"
          />
        </template>

        <!-- Error de registro -->
        <p v-if="sipRegError" class="vc-sip-error">{{ sipRegError }}</p>

        <div class="vc-row vc-row--gap" style="margin-top: 1rem">
          <button
            class="vc-panel-btn vc-panel-btn--cancel"
            @click="showSipConfig = false"
          >
            Cancelar
          </button>
          <button
            class="vc-panel-btn"
            :disabled="!sipConfigForm.sipUser || !sipConfigForm.password"
            @click="saveSipConfig"
          >
            Conectar SIP
          </button>
        </div>
      </div>
    </div>
  </Teleport>

  <!-- Indicador SIP persistente — siempre visible -->
  <Teleport to="body">
    <div
      class="vc-sip-pill"
      :class="[
        sipRegistered && 'vc-sip-pill--ok',
        sipConfigured && !sipRegistered && 'vc-sip-pill--pending',
      ]"
      title="Configurar teléfono SIP"
      @click="openSipConfig"
    >
      <span class="vc-sip-pill-dot" />
      <span v-if="sipRegistered">SIP {{ sipCurrentExt }}</span>
      <span v-else-if="sipConfigured">Conectando...</span>
      <span v-else>Conectar SIP</span>
    </div>
  </Teleport>

  <!-- Panel flotante llamada activa (sin backdrop — el usuario puede seguir trabajando) -->
  <Teleport to="body">
    <Transition name="vc-slide">
      <div v-if="showActiveCall" class="vc-float">
        <audio ref="remoteAudio" autoplay />

        <!-- Header: avatar + info + colgar -->
        <div class="vc-float-header">
          <div class="vc-float-avatar">
            <svg viewBox="0 0 24 24" fill="currentColor" width="18" height="18">
              <path
                d="M6.62 10.79c1.44 2.83 3.76 5.14 6.59 6.59l2.2-2.2c.27-.27.67-.36 1.02-.24 1.12.37 2.33.57 3.57.57.55 0 1 .45 1 1V20c0 .55-.45 1-1 1-9.39 0-17-7.61-17-17 0-.55.45-1 1-1h3.5c.55 0 1 .45 1 1 0 1.25.2 2.45.57 3.57.11.35.03.74-.25 1.02l-2.2 2.2z"
              />
            </svg>
          </div>
          <div class="vc-float-info">
            <p class="vc-status-text">{{ callStatusText }}</p>
            <h2 class="vc-number">{{ activeCallNumber }}</h2>
            <p v-if="callDuration > 0" class="vc-duration">
              {{ formattedDuration }}
            </p>
          </div>
          <button class="vc-hangup-btn" title="Colgar" @click="hangUp">
            <svg
              viewBox="0 0 24 24"
              fill="currentColor"
              width="20"
              height="20"
              style="transform: rotate(135deg)"
            >
              <path
                d="M6.62 10.79c1.44 2.83 3.76 5.14 6.59 6.59l2.2-2.2c.27-.27.67-.36 1.02-.24 1.12.37 2.33.57 3.57.57.55 0 1 .45 1 1V20c0 .55-.45 1-1 1-9.39 0-17-7.61-17-17 0-.55.45-1 1-1h3.5c.55 0 1 .45 1 1 0 1.25.2 2.45.57 3.57.11.35.03.74-.25 1.02l-2.2 2.2z"
              />
            </svg>
          </button>
        </div>

        <!-- Fila de controles -->
        <div class="vc-controls">
          <!-- Silenciar -->
          <button
            class="vc-ctrl"
            :class="[isMuted && 'vc-ctrl--active']"
            :title="isMuted ? 'Activar mic' : 'Silenciar'"
            @click="toggleMute"
          >
            <svg
              v-if="!isMuted"
              viewBox="0 0 24 24"
              fill="currentColor"
              width="20"
              height="20"
            >
              <path
                d="M12 14c1.66 0 3-1.34 3-3V5c0-1.66-1.34-3-3-3S9 3.34 9 5v6c0 1.66 1.34 3 3 3zm-1 1.93V19H9v2h6v-2h-2v-2.07A7.003 7.003 0 0 0 19 11h-2a5 5 0 0 1-10 0H5a7.003 7.003 0 0 0 6 6.93z"
              />
            </svg>
            <svg
              v-else
              viewBox="0 0 24 24"
              fill="currentColor"
              width="20"
              height="20"
            >
              <path
                d="M19 11h-1.7c0 .74-.16 1.43-.43 2.05l1.23 1.23c.56-.98.9-2.09.9-3.28zm-4.02.17c0-.06.02-.11.02-.17V5c0-1.66-1.34-3-3-3S9 3.34 9 5v.18l5.98 5.99zM4.27 3L3 4.27l6.01 6.01V11c0 1.66 1.33 3 2.99 3 .22 0 .44-.03.65-.08l1.66 1.66c-.71.33-1.5.52-2.31.52-2.76 0-5.3-2.1-5.3-5.1H5c0 3.41 2.72 6.23 6 6.72V21h2v-3.28c.91-.13 1.77-.45 2.54-.9L19.73 21 21 19.73 4.27 3z"
              />
            </svg>
            <span>{{ isMuted ? 'Activar' : 'Silenciar' }}</span>
          </button>

          <!-- Hold -->
          <button
            class="vc-ctrl"
            :class="[isOnHold && 'vc-ctrl--active']"
            :title="isOnHold ? 'Reanudar' : 'Pausar'"
            @click="toggleHold"
          >
            <svg viewBox="0 0 24 24" fill="currentColor" width="20" height="20">
              <path d="M6 19h4V5H6v14zm8-14v14h4V5h-4z" />
            </svg>
            <span>{{ isOnHold ? 'Reanudar' : 'Pausar' }}</span>
          </button>

          <!-- Transferir -->
          <button
            class="vc-ctrl"
            :class="[showTransferPanel && 'vc-ctrl--active']"
            title="Transferir"
            @click="toggleTransfer"
          >
            <svg viewBox="0 0 24 24" fill="currentColor" width="20" height="20">
              <path
                d="M10 9V5l-7 7 7 7v-4.1c5 0 8.5 1.6 11 5.1-1-5-4-10-11-11z"
              />
            </svg>
            <span>Transferir</span>
          </button>

          <!-- Dispositivo -->
          <button
            class="vc-ctrl"
            :class="[showDevicePanel && 'vc-ctrl--active']"
            title="Dispositivos"
            @click="toggleDevicePanel"
          >
            <svg viewBox="0 0 24 24" fill="currentColor" width="20" height="20">
              <path
                d="M12 1c-4.97 0-9 4.03-9 9v7c0 1.66 1.34 3 3 3h3v-8H5v-2c0-3.87 3.13-7 7-7s7 3.13 7 7v2h-4v8h3c1.66 0 3-1.34 3-3v-7c0-4.97-4.03-9-9-9z"
              />
            </svg>
            <span>Dispositivo</span>
          </button>
        </div>

        <!-- Panel transferencia -->
        <div v-if="showTransferPanel" class="vc-panel">
          <p class="vc-panel-title">Transferir a agente</p>
          <!-- Agentes con SIP conectado -->
          <div v-if="connectedAgents.length" class="vc-areas">
            <button
              v-for="agent in connectedAgents"
              :key="agent.extension"
              class="vc-area-btn"
              @click="
                transferTarget = agent.extension;
                doTransfer();
              "
            >
              {{ agent.name }}
              <span class="vc-area-ext">ext. {{ agent.extension }}</span>
            </button>
          </div>
          <p v-else class="vc-panel-empty">No hay agentes con SIP conectado</p>
          <!-- Input manual -->
          <div class="vc-row vc-row--gap">
            <input
              v-model="transferTarget"
              class="vc-input"
              placeholder="Número o extensión"
              type="tel"
              @keyup.enter="doTransfer"
            />
            <button
              class="vc-panel-btn"
              :disabled="!transferTarget"
              @click="doTransfer"
            >
              Transferir
            </button>
          </div>
        </div>

        <!-- Panel dispositivos -->
        <div v-if="showDevicePanel" class="vc-panel">
          <p class="vc-panel-title">Dispositivos de audio</p>
          <label class="vc-panel-label">Micrófono</label>
          <select
            v-model="selectedInputId"
            class="vc-select"
            @change="changeInputDevice(selectedInputId)"
          >
            <option
              v-for="(d, i) in audioInputDevices"
              :key="d.deviceId"
              :value="d.deviceId"
            >
              {{ d.label || 'Micrófono ' + (i + 1) }}
            </option>
          </select>
          <label class="vc-panel-label">Altavoz / Auricular</label>
          <select
            v-model="selectedOutputId"
            class="vc-select"
            @change="changeOutputDevice(selectedOutputId)"
          >
            <option
              v-for="(d, i) in audioOutputDevices"
              :key="d.deviceId"
              :value="d.deviceId"
            >
              {{ d.label || 'Altavoz ' + (i + 1) }}
            </option>
          </select>
        </div>
      </div>
    </Transition>
  </Teleport>
</template>

<style scoped lang="scss">
// Color tokens from Chatwoot design system (_next-colors.scss)
// Usage: rgb(var(--blue-9)) adapts automatically to dark/light mode

.vc-incoming {
  display: flex;
  flex-direction: column;
  align-items: center;
  padding: 2rem 1.5rem;
  min-width: 300px;
}

// Panel flotante — esquina inferior izquierda (encima del perfil de usuario)
.vc-float {
  position: fixed;
  bottom: 5rem;
  left: 0.5rem;
  z-index: 9990;
  width: 300px;
  border-radius: 0.875rem;
  background: rgb(var(--slate-2));
  border: 1px solid rgb(var(--slate-5));
  box-shadow:
    0 8px 32px rgba(0, 0, 0, 0.22),
    0 2px 8px rgba(0, 0, 0, 0.12);
  padding: 1rem;
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
}

.vc-float-header {
  display: flex;
  align-items: center;
  gap: 0.75rem;
}

.vc-float-avatar {
  width: 40px;
  height: 40px;
  border-radius: 50%;
  background: rgb(var(--blue-9));
  color: #fff;
  display: flex;
  align-items: center;
  justify-content: center;
  flex-shrink: 0;
}

.vc-float-info {
  flex: 1;
  min-width: 0;
  .vc-number {
    font-size: 1rem;
    margin: 0;
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
  }
  .vc-duration {
    font-size: 0.8rem;
    margin: 0;
  }
  .vc-status-text {
    margin: 0 0 0.1rem;
  }
}

// Transición slide desde la izquierda
.vc-slide-enter-active,
.vc-slide-leave-active {
  transition:
    opacity 0.22s ease,
    transform 0.25s ease;
}
.vc-slide-enter-from,
.vc-slide-leave-to {
  opacity: 0;
  transform: translateX(-1.5rem);
}

// Avatar pulsante con color brand
.vc-avatar {
  width: 64px;
  height: 64px;
  border-radius: 50%;
  background: rgb(var(--blue-9));
  color: #fff;
  display: flex;
  align-items: center;
  justify-content: center;
  margin-bottom: 1rem;
}

.vc-avatar--pulse {
  animation: vcPulse 1.5s ease-in-out infinite;
}

@keyframes vcPulse {
  0%,
  100% {
    box-shadow: 0 0 0 0 rgba(var(--blue-9), 0.5);
  }
  50% {
    box-shadow: 0 0 0 14px rgba(var(--blue-9), 0);
  }
}

// Texto secundario
.vc-label {
  font-size: 0.875rem;
  color: rgb(var(--slate-10));
  margin-bottom: 0.25rem;
}

// Número — blanco en oscuro, oscuro en claro (--slate-12 es adaptativo)
.vc-number {
  font-size: 1.5rem;
  font-weight: 700;
  color: rgb(var(--slate-12));
  margin-bottom: 0.25rem;
}

// Duración con color brand
.vc-duration {
  font-size: 1rem;
  font-family: monospace;
  color: rgb(var(--blue-11));
  margin-bottom: 1rem;
}

// Estado ("LLAMANDO..." etc.)
.vc-status-text {
  font-size: 0.7rem;
  text-transform: uppercase;
  letter-spacing: 0.06em;
  color: rgb(var(--slate-9));
  margin-bottom: 0.25rem;
}

.vc-row {
  display: flex;
  width: 100%;
}

.vc-row--gap {
  gap: 0.75rem;
}

// Botones Aceptar / Rechazar
.vc-action-btn {
  flex: 1;
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 0.5rem;
  padding: 0.75rem;
  border-radius: 0.5rem;
  border: none;
  font-size: 0.875rem;
  font-weight: 500;
  color: #fff;
  cursor: pointer;
  transition:
    opacity 0.15s,
    transform 0.1s;
  &:hover {
    opacity: 0.88;
  }
  &:active {
    transform: scale(0.97);
  }
}

// Rechazar → rojo ruby
.vc-action-btn--reject {
  background: rgb(var(--ruby-9));
}

// Aceptar → brand woot purple
.vc-action-btn--accept {
  background: rgb(var(--blue-9));
}

// Botón colgar — compacto en el header del panel flotante
.vc-hangup-btn {
  width: 44px;
  height: 44px;
  flex-shrink: 0;
  border-radius: 50%;
  background: rgb(var(--ruby-9));
  color: #fff;
  border: none;
  cursor: pointer;
  display: flex;
  align-items: center;
  justify-content: center;
  transition:
    opacity 0.15s,
    transform 0.1s;
  box-shadow: 0 3px 10px rgba(var(--ruby-9), 0.4);
  &:hover {
    opacity: 0.88;
  }
  &:active {
    transform: scale(0.95);
  }
}

// Fila de controles
.vc-controls {
  display: flex;
  gap: 0.5rem;
  flex-wrap: wrap;
  justify-content: center;
  width: 100%;
}

// Botón de control individual
.vc-ctrl {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 0.25rem;
  padding: 0.6rem 0.75rem;
  border-radius: 0.5rem;
  border: 1px solid rgb(var(--slate-5));
  background: rgb(var(--slate-2));
  color: rgb(var(--slate-11));
  cursor: pointer;
  font-size: 0.65rem;
  font-weight: 500;
  min-width: 66px;
  transition:
    background 0.15s,
    color 0.15s,
    border-color 0.15s;
  &:hover {
    background: rgb(var(--slate-3));
  }

  // Estado activo → color brand
  &--active {
    background: rgb(var(--blue-9));
    border-color: rgb(var(--blue-9));
    color: #fff;
    &:hover {
      opacity: 0.88;
    }
  }
}

// Indicador SIP persistente (siempre visible, esquina inferior izquierda)
.vc-sip-pill {
  position: fixed;
  bottom: 0.625rem;
  left: 0.625rem;
  z-index: 9000;
  display: flex;
  align-items: center;
  gap: 0.35rem;
  padding: 0.25rem 0.6rem;
  border-radius: 999px;
  border: 1px solid rgb(var(--slate-5));
  background: rgb(var(--slate-2));
  color: rgb(var(--slate-9));
  font-size: 0.68rem;
  font-weight: 500;
  cursor: pointer;
  transition:
    background 0.15s,
    color 0.15s;
  box-shadow: 0 1px 4px rgba(0, 0, 0, 0.12);

  &:hover {
    background: rgb(var(--slate-4));
    color: rgb(var(--slate-12));
  }

  // SIP conectado
  &--ok {
    border-color: #22c55e33;
    background: #16a34a18;
    color: #16a34a;
    .vc-sip-pill-dot {
      background: #22c55e;
    }
  }

  // SIP configurado pero aún conectando
  &--pending {
    border-color: rgb(var(--amber-6));
    color: rgb(var(--amber-9));
    .vc-sip-pill-dot {
      background: rgb(var(--amber-9));
    }
  }
}

.vc-sip-pill-dot {
  width: 6px;
  height: 6px;
  border-radius: 50%;
  background: rgb(var(--slate-7));
  flex-shrink: 0;
}

// Mensaje vacío en panel
.vc-panel-empty {
  font-size: 0.75rem;
  color: rgb(var(--slate-9));
  text-align: center;
  margin-bottom: 0.625rem;
}

// Botón cancelar en panel
.vc-panel-btn--cancel {
  background: rgb(var(--slate-4));
  color: rgb(var(--slate-11));
  &:hover {
    background: rgb(var(--slate-6));
  }
}

// Backdrop del modal de config SIP
.vc-sip-backdrop {
  position: fixed;
  inset: 0;
  z-index: 10000;
  background: rgba(0, 0, 0, 0.45);
  display: flex;
  align-items: center;
  justify-content: center;
}

// Tarjeta de configuración SIP
.vc-sip-config {
  background: rgb(var(--slate-1));
  border: 1px solid rgb(var(--slate-5));
  border-radius: 0.75rem;
  padding: 1.5rem;
  width: 340px;
  max-width: 90vw;
  display: flex;
  flex-direction: column;
  gap: 0.4rem;
  box-shadow: 0 8px 32px rgba(0, 0, 0, 0.25);
}

.vc-sip-config-title {
  font-size: 1rem;
  font-weight: 600;
  color: rgb(var(--slate-12));
  margin-bottom: 0.1rem;
}

.vc-sip-config-sub {
  font-size: 0.75rem;
  color: rgb(var(--slate-9));
  margin-bottom: 0.5rem;
}

.vc-sip-advanced-toggle {
  font-size: 0.7rem;
  color: rgb(var(--slate-8));
  background: none;
  border: none;
  cursor: pointer;
  padding: 0.2rem 0;
  margin: 0.25rem 0;
  text-align: left;
  &:hover {
    color: rgb(var(--slate-11));
  }
}

.vc-sip-error {
  font-size: 0.72rem;
  color: rgb(var(--ruby-9));
  background: rgb(var(--ruby-3));
  border: 1px solid rgb(var(--ruby-6));
  border-radius: 0.4rem;
  padding: 0.35rem 0.6rem;
  margin-top: 0.5rem;
}

// Grid de botones de área (transferencia rápida)
.vc-areas {
  display: grid;
  grid-template-columns: repeat(2, 1fr);
  gap: 0.4rem;
  margin-bottom: 0.625rem;
}

.vc-area-btn {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 0.1rem;
  padding: 0.45rem 0.5rem;
  border-radius: 0.4rem;
  border: 1px solid rgb(var(--slate-5));
  background: rgb(var(--slate-3));
  color: rgb(var(--slate-12));
  font-size: 0.75rem;
  font-weight: 500;
  cursor: pointer;
  transition: background 0.15s;
  &:hover {
    background: rgb(var(--blue-9));
    color: #fff;
    border-color: rgb(var(--blue-9));
  }
}

.vc-area-ext {
  font-size: 0.65rem;
  font-family: monospace;
  color: rgb(var(--slate-9));
  .vc-area-btn:hover & {
    color: rgba(255, 255, 255, 0.75);
  }
}

// Panel expandible (transferencia / dispositivos)
.vc-panel {
  width: 100%;
  margin-top: 0;
  padding: 0.875rem;
  border-radius: 0.5rem;
  background: rgb(var(--slate-2));
  border: 1px solid rgb(var(--slate-5));
}

.vc-panel-title {
  font-size: 0.7rem;
  font-weight: 600;
  color: rgb(var(--slate-10));
  text-transform: uppercase;
  letter-spacing: 0.05em;
  margin-bottom: 0.5rem;
}

.vc-panel-label {
  display: block;
  font-size: 0.75rem;
  color: rgb(var(--slate-10));
  margin-bottom: 0.25rem;
  margin-top: 0.5rem;
}

.vc-input {
  flex: 1;
  padding: 0.5rem 0.75rem;
  border: 1px solid rgb(var(--slate-6));
  border-radius: 0.375rem;
  font-size: 0.875rem;
  outline: none;
  background: rgb(var(--slate-1));
  color: rgb(var(--slate-12));
  &:focus {
    border-color: rgb(var(--blue-9));
  }
}

.vc-panel-btn {
  padding: 0.5rem 0.875rem;
  border-radius: 0.375rem;
  border: none;
  background: rgb(var(--blue-9));
  color: #fff;
  font-size: 0.875rem;
  font-weight: 500;
  cursor: pointer;
  white-space: nowrap;
  transition: opacity 0.15s;
  &:hover:not(:disabled) {
    opacity: 0.88;
  }
  &:disabled {
    opacity: 0.4;
    cursor: not-allowed;
  }
}

.vc-select {
  width: 100%;
  padding: 0.5rem 0.75rem;
  border: 1px solid rgb(var(--slate-6));
  border-radius: 0.375rem;
  font-size: 0.875rem;
  background: rgb(var(--slate-1));
  color: rgb(var(--slate-12));
  outline: none;
  &:focus {
    border-color: rgb(var(--blue-9));
  }
}
</style>
