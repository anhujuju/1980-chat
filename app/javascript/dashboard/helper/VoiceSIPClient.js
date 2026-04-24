// Cliente SIP WebRTC para Chatwoot
// Auto-registro con Voice Inbox configurado

import JsSIP from 'jssip';

class VoiceSIPClient {
  constructor() {
    this.ua = null;
    this.currentSession = null;
    this.isRegistered = false;
    this.config = null;
    this.userInfo = {};
  }

  // Inicializar con configuracion del Voice Inbox
  async initialize(voiceConfig, userInfo = {}) {
    if (!voiceConfig || voiceConfig.provider !== 'sip_generic') {
      return false;
    }

    // Parar UA anterior si existe
    if (this.ua) {
      try {
        this.ua.stop();
      } catch {
        /* ua stop failed */
      }
      this.ua = null;
    }

    this.config = voiceConfig.provider_config;
    this.userInfo = userInfo;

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
    } catch {
      /* sip init failed */
    }
    return false;
  }

  setupEventListeners() {
    // Conexion WebSocket
    this.ua.on('connected', () => {
      this.isRegistered = false;
    });

    this.ua.on('disconnected', () => {
      this.isRegistered = false;
    });

    // Registro SIP
    this.ua.on('registered', () => {
      this.isRegistered = true;
      window.dispatchEvent(
        new CustomEvent('sip:registered', {
          detail: { uri: this.config.sip_uri, userInfo: this.userInfo },
        })
      );
    });

    this.ua.on('unregistered', () => {
      this.isRegistered = false;
      window.dispatchEvent(
        new CustomEvent('sip:unregistered', {
          detail: { userInfo: this.userInfo },
        })
      );
    });

    this.ua.on('registrationFailed', e => {
      this.isRegistered = false;

      // Emitir evento de error
      window.dispatchEvent(
        new CustomEvent('sip:registrationFailed', {
          detail: {
            cause: e.cause,
            status: e.response?.status_code,
            reason: e.response?.reason_phrase,
          },
        })
      );
    });

    // Llamadas entrantes
    this.ua.on('newRTCSession', e => {
      const session = e.session;

      if (session.direction === 'incoming') {
        this.handleIncomingCall(session);
      }
    });
  }

  // Realizar llamada
  makeCall(phoneNumber) {
    if (!this.isRegistered) {
      return null;
    }

    const eventHandlers = {
      progress: () => {
        // call in progress
      },
      failed: () => {
        this.currentSession = null;
      },
      ended: () => {
        this.currentSession = null;
      },
      confirmed: () => {
        // call confirmed
      },
    };

    const options = {
      eventHandlers,
      mediaConstraints: { audio: true, video: false },
      pcConfig: {
        iceServers: [{ urls: ['stun:stun.l.google.com:19302'] }],
      },
    };

    try {
      this.currentSession = this.ua.call(phoneNumber, options);
      return this.currentSession;
    } catch {
      /* call failed */
    }
    return null;
  }

  // Colgar llamada actual
  hangup() {
    if (this.currentSession) {
      this.currentSession.terminate();
      this.currentSession = null;
    }
  }

  // Manejar llamada entrante
  // eslint-disable-next-line class-methods-use-this
  handleIncomingCall(session) {
    // Emitir evento global para que los modales lo capturen
    window.dispatchEvent(
      new CustomEvent('voice:incomingCall', {
        detail: {
          session,
          from: session.remote_identity.uri.user,
        },
      })
    );
  }

  // Desconectar
  disconnect() {
    if (this.ua) {
      this.ua.stop();
      this.isRegistered = false;
    }
  }

  // Estado
  getStatus() {
    return {
      isRegistered: this.isRegistered,
      hasActiveCall: this.currentSession !== null,
      config: this.config,
    };
  }
}

// Singleton
const voiceSIPClient = new VoiceSIPClient();

export default voiceSIPClient;
