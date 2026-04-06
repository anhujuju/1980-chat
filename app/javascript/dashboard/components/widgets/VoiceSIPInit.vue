<template>
  <div />
</template>

<script>
import { onMounted } from 'vue';
import voiceSIPClient from 'dashboard/helper/VoiceSIPClient';

export default {
  name: 'VoiceSIPInit',
  setup() {
    // Exponer globalmente
    window.voiceSIPClient = voiceSIPClient;
    console.log('[VoiceSIPInit] voiceSIPClient expuesto globalmente');

    onMounted(async () => {
      try {
        console.log('[VoiceSIPInit] Obteniendo configuración Voice...');
        
        // Obtener configuración del Voice Inbox
        const response = await fetch('/api/v1/accounts/voice_config');
        
        if (!response.ok) {
          console.log('[VoiceSIPInit] No hay Voice Inbox configurado');
          return;
        }

        const voiceConfig = await response.json();
        console.log('[VoiceSIPInit] Configuración obtenida:', voiceConfig);

        // Inicializar cliente SIP
        await voiceSIPClient.initialize(voiceConfig);
        
      } catch (error) {
        console.error('[VoiceSIPInit] Error al inicializar SIP:', error);
      }
    });

    return {};
  },
};
</script>
