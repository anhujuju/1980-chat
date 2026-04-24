<script>
import { onMounted, onBeforeUnmount, watch, computed } from 'vue';
import { useStore } from 'dashboard/composables/store';
import voiceSIPClient from 'dashboard/helper/VoiceSIPClient';

// Canal compartido para presencia SIP y coordinacion multi-agente
const BROADCAST_CHANNEL = 'voice_call_1980';
// Clave localStorage: vc_sip_{accountId}_{userId}
const credKey = (accountId, userId) => `vc_sip_${accountId}_${userId}`;

export default {
  name: 'VoiceSIPInit',
  setup() {
    const store = useStore();
    window.voiceSIPClient = voiceSIPClient;

    let presenceBroadcast = null;
    let heartbeatTimer = null;
    let currentUserInfo = null; // { userId, name, extension }
    let stopAuthWatcher = null;
    let sipEventsBound = false;

    // --- Presencia ---
    const announceOnline = () => {
      if (!currentUserInfo) return;
      try {
        presenceBroadcast?.postMessage({
          type: 'sip-online',
          ...currentUserInfo,
          timestamp: Date.now(),
        });
      } catch {
        /* broadcast not supported */
      }
    };

    const announceOffline = () => {
      if (!currentUserInfo) return;
      try {
        presenceBroadcast?.postMessage({
          type: 'sip-offline',
          userId: currentUserInfo.userId,
        });
      } catch {
        /* broadcast not supported */
      }
    };

    // --- Manejadores de eventos SIP (solo se registran una vez) ---
    const onRegistered = () => {
      announceOnline();
      if (heartbeatTimer) clearInterval(heartbeatTimer);
      heartbeatTimer = setInterval(announceOnline, 30000);
    };

    const onUnregistered = () => {
      announceOffline();
      if (heartbeatTimer) {
        clearInterval(heartbeatTimer);
        heartbeatTimer = null;
      }
    };

    const bindSIPEvents = () => {
      if (sipEventsBound) return;
      window.addEventListener('sip:registered', onRegistered);
      window.addEventListener('sip:unregistered', onUnregistered);
      sipEventsBound = true;
    };

    // --- Inicializar JsSIP con credenciales del usuario ---
    // Esta funcion se llama SOLO cuando currentUser.id y accountId ya existen en el store
    const initSIP = async () => {
      try {
        const currentUser = store.getters.getCurrentUser;
        const accountId = store.getters.getCurrentAccountId;

        if (!currentUser?.id || !accountId) {
          return;
        }

        const key = credKey(accountId, currentUser.id);
        const stored = JSON.parse(localStorage.getItem(key) || 'null');

        if (!stored || !stored.extension || !stored.password) {
          window.dispatchEvent(
            new CustomEvent('voice:sipNotConfigured', {
              detail: { configured: false },
            })
          );
          return;
        }

        currentUserInfo = {
          userId: currentUser.id,
          name: currentUser.name,
          extension: stored.extension,
        };

        const domain = stored.domain || 'demo.1980tic.cloud';

        const voiceConfig = {
          provider: 'sip_generic',
          provider_config: {
            websocket_server:
              stored.websocket_server || 'wss://demo.1980tic.cloud:443/ws',
            sip_uri: `sip:${stored.extension}@${domain}`,
            password: stored.password,
            display_name: stored.display_name || currentUser.name || 'Agente',
            domain,
          },
        };

        const userInfo = {
          userId: currentUser.id,
          name: currentUser.name,
          extension: stored.extension,
        };

        bindSIPEvents();
        await voiceSIPClient.initialize(voiceConfig, userInfo);
      } catch {
        /* sip init failed silently */
      }
    };

    // Exponer reinit globalmente (llamado por VoiceCallModals tras guardar config)
    window.voiceSIPReinit = initSIP;

    onMounted(() => {
      // BroadcastChannel para responder a consultas de presencia
      try {
        presenceBroadcast = new BroadcastChannel(BROADCAST_CHANNEL);
      } catch {
        /* broadcast not supported */
      }

      if (presenceBroadcast) {
        presenceBroadcast.onmessage = e => {
          if (
            e.data.type === 'sip-who-is-online' &&
            voiceSIPClient.isRegistered &&
            currentUserInfo
          ) {
            try {
              presenceBroadcast.postMessage({
                type: 'sip-im-online',
                ...currentUserInfo,
                timestamp: Date.now(),
              });
            } catch {
              /* broadcast not supported */
            }
          }
        };
      }

      // Esperar reactivamente a que el store de auth tenga datos
      // (evita el bucle infinito de setTimeout que ocurre antes de que cargue el perfil)
      const userId = computed(() => store.getters.getCurrentUser?.id);
      const accId = computed(() => store.getters.getCurrentAccountId);

      let lastInitKey = null; // evitar doble-init con los mismos uid+aid
      stopAuthWatcher = watch(
        [userId, accId],
        ([uid, aid]) => {
          if (uid && aid) {
            const key = `${uid}_${aid}`;
            if (key === lastInitKey) return; // mismos valores, ya se inicializo
            lastInitKey = key;
            initSIP();
          }
        },
        { immediate: true }
      );
    });

    onBeforeUnmount(() => {
      if (stopAuthWatcher) {
        stopAuthWatcher();
        stopAuthWatcher = null;
      }
      if (heartbeatTimer) {
        clearInterval(heartbeatTimer);
        heartbeatTimer = null;
      }
      if (sipEventsBound) {
        window.removeEventListener('sip:registered', onRegistered);
        window.removeEventListener('sip:unregistered', onUnregistered);
      }
      announceOffline();
      try {
        presenceBroadcast?.close();
      } catch {
        /* broadcast not supported */
      }
    });

    return {};
  },
};
</script>

<template>
  <div />
</template>
