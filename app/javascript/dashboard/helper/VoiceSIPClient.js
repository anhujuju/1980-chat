// Cliente SIP WebRTC para Chatwoot
// Auto-registro con Voice Inbox configurado

import JsSIP from 'jssip';

class VoiceSIPClient {
  constructor() {
    this.ua = null;
    this.currentSession = null;
    this.isRegistered = false;
    this.config = null;
  }

  // Inicializar con configuración del Voice Inbox
  async initialize(voiceConfig) {
    if (!voiceConfig || voiceConfig.provider !== 'sip_generic') {
      console.log('[SIP] No hay Voice Inbox SIP Generic configurado');
      return false;
    }

    this.config = voiceConfig.provider_config;

    console.log('[SIP] Iniciando conexión SIP WebRTC...');
    console.log(`[SIP] Usuario: ${this.config.sip_uri}`);
    console.log(`[SIP] Servidor WebSocket: ${this.config.websocket_server}`);

    try {
      // Configurar JsSIP
      const socket = new JsSIP.WebSocketInterface(this.config.websocket_server);
      
      const configuration = {
        sockets: [socket],
        uri: this.config.sip_uri,
        password: this.config.password,
        display_name: this.config.display_name || 'Chatwoot Agent',
        session_timers: false,
        register: true,
        register_expires: 600,
      };

      this.ua = new JsSIP.UA(configuration);

      // Event listeners
      this.setupEventListeners();

      // Iniciar UA
      this.ua.start();

      return true;
    } catch (error) {
      console.error('[SIP] ❌ Error al inicializar:', error);
      return false;
    }
  }

  setupEventListeners() {
    // Conexión WebSocket
    this.ua.on('connected', () => {
      console.log('[SIP] ✅ WebSocket conectado');
    });

    this.ua.on('disconnected', () => {
      console.warn('[SIP] ⚠️ WebSocket desconectado');
      this.isRegistered = false;
    });

    // Registro SIP
    this.ua.on('registered', () => {
      this.isRegistered = true;
      console.log(`[SIP] ✅ Registro exitoso para ${this.config.sip_uri}`);
      console.log('[SIP] 🎯 Listo para realizar y recibir llamadas');
      
      // Emitir evento global
      window.dispatchEvent(new CustomEvent('sip:registered', { 
        detail: { uri: this.config.sip_uri } 
      }));
    });

    this.ua.on('unregistered', () => {
      this.isRegistered = false;
      console.log('[SIP] ⚠️ SIP no registrado');
    });

    this.ua.on('registrationFailed', (e) => {
      this.isRegistered = false;
      console.error('[SIP] ❌ Error de registro SIP');
      console.error(`[SIP] Causa: ${e.cause}`);
      console.error(`[SIP] Respuesta: ${e.response?.status_code} ${e.response?.reason_phrase}`);
      
      // Emitir evento de error
      window.dispatchEvent(new CustomEvent('sip:registrationFailed', { 
        detail: { 
          cause: e.cause,
          status: e.response?.status_code,
          reason: e.response?.reason_phrase
        } 
      }));
    });

    // Llamadas entrantes
    this.ua.on('newRTCSession', (e) => {
      const session = e.session;

      if (session.direction === 'incoming') {
        console.log('[SIP] 📞 Llamada entrante de:', session.remote_identity.uri.user);
        this.handleIncomingCall(session);
      }
    });
  }

  // Realizar llamada
  makeCall(phoneNumber) {
    if (!this.isRegistered) {
      console.error('[SIP] ❌ No se puede llamar: SIP no registrado');
      return null;
    }

    console.log(`[SIP] 📞 Iniciando llamada a: ${phoneNumber}`);

    const eventHandlers = {
      progress: () => {
        console.log('[SIP] 📞 Llamada en progreso...');
      },
      failed: (e) => {
        console.error('[SIP] ❌ Llamada falló:', e.cause);
        this.currentSession = null;
      },
      ended: () => {
        console.log('[SIP] ✅ Llamada finalizada');
        this.currentSession = null;
      },
      confirmed: () => {
        console.log('[SIP] ✅ Llamada conectada');
      },
    };

    const options = {
      eventHandlers,
      mediaConstraints: { audio: true, video: false },
      pcConfig: {
        iceServers: [
          { urls: ['stun:stun.l.google.com:19302'] }
        ]
      }
    };

    try {
      this.currentSession = this.ua.call(phoneNumber, options);
      console.log('[SIP] 🎯 Sesión de llamada iniciada');
      return this.currentSession;
    } catch (error) {
      console.error('[SIP] ❌ Error al iniciar llamada:', error);
      return null;
    }
  }

  // Colgar llamada actual
  hangup() {
    if (this.currentSession) {
      console.log('[SIP] 📴 Colgando llamada...');
      this.currentSession.terminate();
      this.currentSession = null;
    }
  }

  // Manejar llamada entrante
  handleIncomingCall(session) {
    console.log('[SIP] 📞 Emitiendo evento de llamada entrante');
    
    // Emitir evento global para que los modales lo capturen
    window.dispatchEvent(new CustomEvent('voice:incomingCall', { 
      detail: { 
        session,
        from: session.remote_identity.uri.user 
      } 
    }));
  }

  // Desconectar
  disconnect() {
    if (this.ua) {
      console.log('[SIP] 🔌 Desconectando SIP...');
      this.ua.stop();
      this.isRegistered = false;
    }
  }

  // Estado
  getStatus() {
    return {
      isRegistered: this.isRegistered,
      hasActiveCall: this.currentSession !== null,
      config: this.config
    };
  }
}

// Singleton
const voiceSIPClient = new VoiceSIPClient();

export default voiceSIPClient;
