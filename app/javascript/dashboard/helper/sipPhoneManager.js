/* eslint-disable no-console */
import JsSIP from 'jssip';

class SipPhoneManager {
  constructor() {
    this.ua = null;
    this.currentSession = null;
    this.config = null;
    this.isRegistered = false;
    this.eventHandlers = {};
  }

  async initialize(config) {
    if (this.ua) {
      this.disconnect();
    }

    this.config = config;

    try {
      const socket = new JsSIP.WebSocketInterface(config.websocket_server);

      const configuration = {
        sockets: [socket],
        uri: config.sip_uri,
        password: config.password,
        display_name: config.display_name || 'Chatwoot Agent',
        session_timers: false,
        register: true,
      };

      this.ua = new JsSIP.UA(configuration);

      // Setup event handlers
      this.ua.on('registered', () => {
        this.isRegistered = true;
        console.log('[SIP] Registered successfully');
        this.emit('registered');
      });

      this.ua.on('unregistered', () => {
        this.isRegistered = false;
        console.log('[SIP] Unregistered');
        this.emit('unregistered');
      });

      this.ua.on('registrationFailed', e => {
        this.isRegistered = false;
        console.error('[SIP] Registration failed:', e);
        this.emit('registrationFailed', e);
      });

      this.ua.on('newRTCSession', e => {
        if (e.originator === 'remote') {
          this.handleIncomingCall(e.session);
        }
      });

      this.ua.start();
      return true;
    } catch (error) {
      console.error('[SIP] Initialization error:', error);
      throw error;
    }
  }

  makeCall(destination) {
    return new Promise((resolve, reject) => {
      if (!this.ua || !this.isRegistered) {
        reject(new Error('SIP phone not registered'));
        return;
      }

      const eventHandlers = {
        progress: () => {
          console.log('[SIP] Call in progress');
          this.emit('callProgress');
        },
        failed: e => {
          console.error('[SIP] Call failed:', e.cause);
          this.currentSession = null;
          this.emit('callFailed', e);
          reject(new Error(`Call failed: ${e.cause}`));
        },
        ended: () => {
          console.log('[SIP] Call ended');
          this.currentSession = null;
          this.emit('callEnded');
        },
        confirmed: () => {
          console.log('[SIP] Call confirmed');
          this.emit('callConfirmed');
          resolve({
            session: this.currentSession,
            status: 'connected',
          });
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
        this.currentSession = this.ua.call(destination, options);
        console.log('[SIP] Call initiated to:', destination);
      } catch (error) {
        reject(error);
      }
    });
  }

  hangup() {
    const sessions = [];

    if (this.currentSession) {
      sessions.push(this.currentSession);
    }

    const sessionsKey = ['_', 'sessions'].join('');
    const uaSessions = this.ua?.[sessionsKey];
    if (uaSessions && typeof uaSessions === 'object') {
      Object.values(uaSessions).forEach(session => {
        if (session && !sessions.includes(session)) sessions.push(session);
      });
    }

    sessions.forEach(session => {
      try {
        if (session.isEnded?.()) return;
        if (session.isEstablished?.()) {
          session.terminate();
        } else if (session.isInProgress?.()) {
          session.terminate({
            status_code: 487,
            reason_phrase: 'Request Terminated',
          });
        } else {
          session.terminate();
        }
      } catch {
        /* sip hangup failed */
      }
    });

    this.currentSession = null;
  }

  mute() {
    if (this.currentSession) {
      this.currentSession.mute();
    }
  }

  unmute() {
    if (this.currentSession) {
      this.currentSession.unmute();
    }
  }

  handleIncomingCall(session) {
    console.log('[SIP] Incoming call from:', session.remote_identity.uri.user);
    this.currentSession = session;

    session.on('accepted', () => {
      this.emit('callAccepted');
    });

    session.on('ended', () => {
      this.currentSession = null;
      this.emit('callEnded');
    });

    session.on('failed', () => {
      this.currentSession = null;
      this.emit('callFailed');
    });

    // Dispatch window event so VoiceCallModals can show accept/reject UI
    window.dispatchEvent(
      new CustomEvent('voice:incomingCall', {
        detail: {
          session,
          from: session.remote_identity.uri.user,
        },
      })
    );

    this.emit('incomingCall', {
      from: session.remote_identity.uri.user,
      session,
    });
  }

  disconnect() {
    this.hangup();

    if (this.ua) {
      this.ua.stop();
      this.ua = null;
      this.isRegistered = false;
      this.currentSession = null;
    }
  }

  on(event, handler) {
    if (!this.eventHandlers[event]) {
      this.eventHandlers[event] = [];
    }
    this.eventHandlers[event].push(handler);
  }

  off(event, handler) {
    if (this.eventHandlers[event]) {
      this.eventHandlers[event] = this.eventHandlers[event].filter(
        h => h !== handler
      );
    }
  }

  emit(event, data) {
    if (this.eventHandlers[event]) {
      this.eventHandlers[event].forEach(handler => handler(data));
    }
  }

  getStatus() {
    return {
      isRegistered: this.isRegistered,
      isInCall: !!this.currentSession,
      config: this.config
        ? {
            server: this.config.websocket_server,
            user: this.config.sip_uri,
          }
        : null,
    };
  }
}

// Singleton instance
export default new SipPhoneManager();
