<template>
  <!-- Modal de llamada entrante -->
  <Modal
    v-model:show="showIncomingCall"
    :on-close="rejectCall"
  >
    <div class="flex flex-col items-center py-8 px-6">
      <div class="mb-6">
        <FluentIcon 
          icon="call-24-filled" 
          class="text-woot-500 animate-pulse" 
          size="64" 
        />
      </div>
      <h3 class="text-xl font-semibold text-slate-800 dark:text-slate-100 mb-2">
        Llamada entrante
      </h3>
      <p class="text-2xl font-bold text-woot-600 dark:text-woot-400 mb-8">
        {{ incomingCallFrom }}
      </p>
      <div class="flex gap-4 w-full">
        <Button
          variant="smooth"
          color-scheme="alert"
          size="large"
          class="flex-1"
          @click="rejectCall"
        >
          <FluentIcon icon="call-dismiss-24-filled" size="20" />
          <span class="ml-2">Rechazar</span>
        </Button>
        <Button
          variant="solid"
          color-scheme="success"
          size="large"
          class="flex-1"
          @click="acceptCall"
        >
          <FluentIcon icon="call-24-filled" size="20" />
          <span class="ml-2">Aceptar</span>
        </Button>
      </div>
    </div>
  </Modal>

  <!-- Modal de llamada activa -->
  <Modal
    v-model:show="showActiveCall"
    :on-close="() => {}"
  >
    <div class="flex flex-col items-center py-8 px-6">
      <div class="mb-4">
        <FluentIcon 
          icon="call-24-filled" 
          :class="callStatusClass"
          size="48" 
        />
      </div>
      <p class="text-sm text-slate-600 dark:text-slate-400 mb-1">
        {{ callStatusText }}
      </p>
      <h3 class="text-2xl font-bold text-slate-800 dark:text-slate-100 mb-2">
        {{ activeCallNumber }}
      </h3>
      <p v-if="callDuration > 0" class="text-lg font-mono text-slate-700 dark:text-slate-300 mb-6">
        {{ formattedDuration }}
      </p>
      
      <!-- Audio remoto -->
      <audio ref="remoteAudio" autoplay></audio>

      <!-- Controles -->
      <div class="flex gap-3 mt-4">
        <button
          @click="toggleMute"
          :class="['control-btn', isMuted && 'active']"
          type="button"
        >
          <FluentIcon 
            :icon="isMuted ? 'mic-off-24-filled' : 'mic-24-filled'" 
            size="24" 
          />
        </button>
        <button
          @click="hangUp"
          class="control-btn hangup"
          type="button"
        >
          <FluentIcon icon="call-dismiss-24-filled" size="24" />
        </button>
        <button
          @click="toggleHold"
          :class="['control-btn', isOnHold && 'active']"
          type="button"
        >
          <FluentIcon icon="pause-24-filled" size="24" />
        </button>
      </div>
    </div>
  </Modal>
</template>

<script>
import { ref, computed, onMounted, onBeforeUnmount } from 'vue';
import Modal from 'dashboard/components/Modal.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import FluentIcon from 'shared/components/FluentIcon/Index.vue';
import voiceSIPClient from 'dashboard/helper/VoiceSIPClient';

export default {
  name: 'VoiceCallModals',
  components: {
    Modal,
    Button,
    FluentIcon,
  },
  setup() {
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

    const callStatusText = computed(() => {
      if (callStatus.value === 'ringing') return 'Llamando...';
      if (callStatus.value === 'progress') return 'Conectando...';
      if (callStatus.value === 'confirmed') return 'En llamada';
      return callStatus.value;
    });

    const callStatusClass = computed(() => {
      if (callStatus.value === 'confirmed') return 'text-green-500 animate-pulse';
      return 'text-woot-500 animate-pulse';
    });

    const formattedDuration = computed(() => {
      const minutes = Math.floor(callDuration.value / 60);
      const seconds = callDuration.value % 60;
      return `${minutes.toString().padStart(2, '0')}:${seconds.toString().padStart(2, '0')}`;
    });

    const startCallTimer = () => {
      callDuration.value = 0;
      callTimer.value = setInterval(() => {
        callDuration.value++;
      }, 1000);
    };

    const stopCallTimer = () => {
      if (callTimer.value) {
        clearInterval(callTimer.value);
        callTimer.value = null;
      }
      callDuration.value = 0;
    };

    const handleIncomingCall = (session) => {
      console.log('[VoiceCallModals] Llamada entrante:', session.remote_identity.uri.user);
      incomingSession.value = session;
      incomingCallFrom.value = session.remote_identity.uri.user;
      showIncomingCall.value = true;
    };

    const acceptCall = () => {
      if (!incomingSession.value) return;

      console.log('[VoiceCallModals] Aceptando llamada...');
      const session = incomingSession.value;

      // Event handlers
      session.on('confirmed', () => {
        console.log('[VoiceCallModals] Llamada confirmada');
        callStatus.value = 'confirmed';
        startCallTimer();
      });

      session.on('ended', () => {
        console.log('[VoiceCallModals] Llamada terminada');
        cleanup();
      });

      session.on('failed', () => {
        console.log('[VoiceCallModals] Llamada falló');
        cleanup();
      });

      session.on('peerconnection', (e) => {
        const pc = e.peerconnection;
        pc.addEventListener('addstream', (event) => {
          console.log('[VoiceCallModals] Stream remoto recibido');
          if (remoteAudio.value) {
            remoteAudio.value.srcObject = event.stream;
          }
        });
      });

      // Responder llamada
      session.answer({ mediaConstraints: { audio: true, video: false } });

      // Actualizar UI
      activeSession.value = session;
      activeCallNumber.value = incomingCallFrom.value;
      callStatus.value = 'progress';
      showIncomingCall.value = false;
      showActiveCall.value = true;
      incomingSession.value = null;
    };

    const rejectCall = () => {
      console.log('[VoiceCallModals] Rechazando llamada');
      if (incomingSession.value) {
        incomingSession.value.terminate();
        incomingSession.value = null;
      }
      showIncomingCall.value = false;
    };

    const toggleMute = () => {
      if (!activeSession.value) return;

      if (isMuted.value) {
        activeSession.value.unmute();
        isMuted.value = false;
        console.log('[VoiceCallModals] Micrófono activado');
      } else {
        activeSession.value.mute();
        isMuted.value = true;
        console.log('[VoiceCallModals] Micrófono silenciado');
      }
    };

    const toggleHold = () => {
      if (!activeSession.value) return;

      if (isOnHold.value) {
        activeSession.value.unhold();
        isOnHold.value = false;
        console.log('[VoiceCallModals] Llamada reanudada');
      } else {
        activeSession.value.hold();
        isOnHold.value = true;
        console.log('[VoiceCallModals] Llamada en espera');
      }
    };

    const hangUp = () => {
      console.log('[VoiceCallModals] Colgando llamada');
      if (activeSession.value) {
        activeSession.value.terminate();
      }
      cleanup();
    };

    const cleanup = () => {
      stopCallTimer();
      showActiveCall.value = false;
      activeSession.value = null;
      activeCallNumber.value = '';
      callStatus.value = '';
      isMuted.value = false;
      isOnHold.value = false;
    };

    // Método expuesto para iniciar llamada desde otro componente
    const makeCall = (phoneNumber) => {
      console.log('[VoiceCallModals] Iniciando llamada a:', phoneNumber);
      
      const session = voiceSIPClient.makeCall(phoneNumber);
      if (!session) {
        console.error('[VoiceCallModals] No se pudo iniciar la llamada');
        return;
      }

      activeSession.value = session;
      activeCallNumber.value = phoneNumber;
      callStatus.value = 'ringing';
      showActiveCall.value = true;

      // Event handlers para llamada saliente
      session.on('progress', () => {
        callStatus.value = 'progress';
      });

      session.on('confirmed', () => {
        callStatus.value = 'confirmed';
        startCallTimer();
      });

      session.on('ended', () => {
        cleanup();
      });

      session.on('failed', () => {
        cleanup();
      });

      session.on('peerconnection', (e) => {
        const pc = e.peerconnection;
        pc.addEventListener('addstream', (event) => {
          if (remoteAudio.value) {
            remoteAudio.value.srcObject = event.stream;
          }
        });
      });
    };

    // Exponer método makeCall globalmente (inmediatamente)
    window.voiceCallModals = {
      makeCall,
    };
    console.log('[VoiceCallModals] window.voiceCallModals expuesto globalmente');

    // Escuchar evento de llamada entrante global
    onMounted(() => {
      window.addEventListener('voice:incomingCall', (e) => {
        handleIncomingCall(e.detail.session);
      });
    });

    onBeforeUnmount(() => {
      cleanup();
      window.removeEventListener('voice:incomingCall', handleIncomingCall);
    });

    return {
      showIncomingCall,
      showActiveCall,
      incomingCallFrom,
      activeCallNumber,
      callStatusText,
      callStatusClass,
      formattedDuration,
      callDuration,
      isMuted,
      isOnHold,
      remoteAudio,
      acceptCall,
      rejectCall,
      toggleMute,
      toggleHold,
      hangUp,
      makeCall,
    };
  },
};
</script>

<style scoped lang="scss">
.control-btn {
  width: 56px;
  height: 56px;
  border-radius: 50%;
  border: none;
  background: var(--s-100);
  color: var(--s-700);
  cursor: pointer;
  transition: all 0.2s;
  display: flex;
  align-items: center;
  justify-content: center;

  &:hover {
    background: var(--s-200);
    transform: scale(1.05);
  }

  &.active {
    background: var(--w-500);
    color: var(--white);
  }

  &.hangup {
    background: var(--r-500);
    color: var(--white);

    &:hover {
      background: var(--r-600);
    }
  }
}
</style>
