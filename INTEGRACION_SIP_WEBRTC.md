# 🎯 Integración SIP WebRTC con Chatwoot

## ✅ Estado Actual

- **WebRTC Registrado**: ✅ Funcionando
- **Usuario**: 3336025219
- **Password**: TU_PASSWORD_SIP
- **Servidor**: wss://demo.1980tic.cloud:443/ws
- **Dominio**: demo.1980tic.cloud

---

## 📋 PASO 1: Crear Voice Inbox en Chatwoot

### Opción A: Via Rails Console (Recomendado)

```bash
# Conectar al servidor de Chatwoot
ssh root@demo.1980tic.cloud

# Entrar a Rails console
cd /home/chatwoot/chatwoot
RAILS_ENV=production bundle exec rails console

# Crear el canal de voz SIP
account = Account.find_by(id: 1)  # Ajusta el ID de tu cuenta

voice_channel = Channel::Voice.create!(
  account: account,
  provider: 'sip_generic',
  provider_config: {
    domain: 'demo.1980tic.cloud',
    username: '3336025219',
    password: 'TU_PASSWORD_SIP',
    websocket_server: 'wss://demo.1980tic.cloud:443/ws',
    sip_uri: 'sip:3336025219@demo.1980tic.cloud',
    display_name: 'Agente Chatwoot'
  }
)

# Crear el Inbox asociado
inbox = Inbox.create!(
  account: account,
  name: 'SIP WebRTC - 3336025219',
  channel: voice_channel,
  greeting_enabled: false,
  greeting_message: 'Bienvenido a soporte telefónico'
)

puts "✅ Voice Inbox creado con ID: #{inbox.id}"
puts "✅ Canal configurado: #{voice_channel.name}"
```

### Opción B: Via API (Para automatizar)

```bash
# Endpoint (requiere autenticación)
POST /api/v1/accounts/{account_id}/inboxes

# Payload JSON
{
  "name": "SIP WebRTC - 3336025219",
  "channel": {
    "type": "voice",
    "provider": "sip_generic",
    "provider_config": {
      "domain": "demo.1980tic.cloud",
      "username": "3336025219",
      "password": "TU_PASSWORD_SIP",
      "websocket_server": "wss://demo.1980tic.cloud:443/ws",
      "sip_uri": "sip:3336025219@demo.1980tic.cloud",
      "display_name": "Agente Chatwoot"
    }
  }
}
```

---

## 📋 PASO 2: Verificar Configuración

```bash
# En Rails console
inbox = Inbox.find_by(name: 'SIP WebRTC - 3336025219')
channel = inbox.channel

puts "Provider: #{channel.provider}"
puts "Config: #{channel.provider_config}"
puts "Webhook URL: #{channel.voice_call_webhook_url}"
```

---

## 📋 PASO 3: Integrar WebPhone en Frontend

### A. Crear componente Vue para WebPhone

Archivo: `chatwoot/app/javascript/dashboard/components/widgets/VoiceWebPhone.vue`

```vue
<template>
  <div class="webphone-widget">
    <div v-if="!sipConnected" class="connection-status">
      <button @click="connectSIP" :disabled="isConnecting">
        {{ isConnecting ? 'Conectando...' : 'Conectar Teléfono' }}
      </button>
    </div>
    <div v-else class="phone-connected">
      <span class="status-indicator connected"></span>
      <span>Teléfono conectado</span>

      <div v-if="activeCall" class="active-call">
        <p>Llamada activa con: {{ activeCall.remote }}</p>
        <button @click="hangUp" class="btn-danger">Colgar</button>
      </div>

      <div v-else class="call-controls">
        <input v-model="callNumber" placeholder="Número a llamar" />
        <button @click="makeCall" :disabled="!callNumber">Llamar</button>
      </div>
    </div>
  </div>
</template>

<script>
import JsSIP from 'jssip';

export default {
  name: 'VoiceWebPhone',
  data() {
    return {
      sipConnected: false,
      isConnecting: false,
      ua: null,
      activeCall: null,
      callNumber: '',
      config: null,
    };
  },
  async mounted() {
    await this.loadVoiceConfig();
  },
  methods: {
    async loadVoiceConfig() {
      try {
        const response = await this.$axios.get('/api/v1/accounts/voice_config');
        this.config = response.data;

        if (this.config.provider === 'sip_generic') {
          // Auto-conectar al cargar
          this.connectSIP();
        }
      } catch (error) {
        console.error('Error loading voice config:', error);
      }
    },

    connectSIP() {
      if (!this.config || this.config.provider !== 'sip_generic') {
        console.error('SIP Generic no configurado');
        return;
      }

      this.isConnecting = true;
      const cfg = this.config.provider_config;

      const socket = new JsSIP.WebSocketInterface(cfg.websocket_server);
      const configuration = {
        sockets: [socket],
        uri: cfg.sip_uri,
        password: cfg.password,
        display_name: cfg.display_name,
        register: true,
      };

      this.ua = new JsSIP.UA(configuration);

      this.ua.on('connected', () => {
        console.log('WebSocket conectado');
      });

      this.ua.on('registered', () => {
        console.log('SIP registrado exitosamente');
        this.sipConnected = true;
        this.isConnecting = false;
        this.$emit('sip-registered');
      });

      this.ua.on('registrationFailed', e => {
        console.error('Registro SIP falló:', e);
        this.isConnecting = false;
      });

      this.ua.on('newRTCSession', data => {
        const session = data.session;

        if (session.direction === 'incoming') {
          this.handleIncomingCall(session);
        }
      });

      this.ua.start();
    },

    makeCall() {
      if (!this.ua || !this.callNumber) return;

      const eventHandlers = {
        progress: () => console.log('Llamada en progreso...'),
        failed: e => {
          console.error('Llamada falló:', e);
          this.activeCall = null;
        },
        ended: () => {
          console.log('Llamada terminada');
          this.activeCall = null;
        },
        confirmed: () => {
          console.log('Llamada confirmada');
        },
      };

      const options = {
        eventHandlers,
        mediaConstraints: { audio: true, video: false },
      };

      const session = this.ua.call(this.callNumber, options);
      this.activeCall = {
        session,
        remote: this.callNumber,
      };
    },

    hangUp() {
      if (this.activeCall && this.activeCall.session) {
        this.activeCall.session.terminate();
        this.activeCall = null;
      }
    },

    handleIncomingCall(session) {
      // Mostrar notificación de llamada entrante
      this.$emit('incoming-call', {
        from: session.remote_identity.uri.user,
        session,
      });

      // Auto-responder o mostrar UI para aceptar/rechazar
      const answer = confirm(
        `Llamada entrante de ${session.remote_identity.uri.user}. ¿Aceptar?`
      );

      if (answer) {
        session.answer({ mediaConstraints: { audio: true, video: false } });
        this.activeCall = {
          session,
          remote: session.remote_identity.uri.user,
        };
      } else {
        session.terminate();
      }
    },
  },
  beforeUnmount() {
    if (this.ua) {
      this.ua.stop();
    }
  },
};
</script>

<style scoped>
.webphone-widget {
  padding: 16px;
  background: #fff;
  border-radius: 8px;
  box-shadow: 0 2px 8px rgba(0, 0, 0, 0.1);
}

.status-indicator {
  display: inline-block;
  width: 10px;
  height: 10px;
  border-radius: 50%;
  margin-right: 8px;
}

.status-indicator.connected {
  background-color: #44ce4b;
  box-shadow: 0 0 8px rgba(68, 206, 75, 0.6);
}

.call-controls {
  margin-top: 16px;
}

.call-controls input {
  padding: 8px;
  margin-right: 8px;
  border: 1px solid #ddd;
  border-radius: 4px;
}

.active-call {
  margin-top: 16px;
  padding: 12px;
  background: #f0f0f0;
  border-radius: 4px;
}

.btn-danger {
  background-color: #dc3545;
  color: white;
  border: none;
  padding: 8px 16px;
  border-radius: 4px;
  cursor: pointer;
}
</style>
```

---

## 📋 PASO 4: Registrar Componente

Archivo: `chatwoot/app/javascript/dashboard/routes/dashboard/Dashboard.vue`

```vue
<template>
  <div class="dashboard-wrapper">
    <!-- Contenido existente -->

    <!-- Agregar WebPhone -->
    <voice-web-phone
      v-if="hasVoiceInbox"
      @sip-registered="onSipRegistered"
      @incoming-call="onIncomingCall"
    />
  </div>
</template>

<script>
import VoiceWebPhone from '../../components/widgets/VoiceWebPhone.vue';

export default {
  components: {
    VoiceWebPhone,
  },
  computed: {
    hasVoiceInbox() {
      // Verificar si la cuenta tiene inbox de voz configurado
      return this.$store.getters['inboxes/getVoiceInbox'] !== null;
    },
  },
  methods: {
    onSipRegistered() {
      this.$toast.success('Teléfono conectado exitosamente');
    },
    onIncomingCall(callData) {
      // Crear conversación en Chatwoot para la llamada
      this.createCallConversation(callData);
    },
    createCallConversation(callData) {
      // Lógica para crear conversación desde llamada entrante
      console.log('Nueva llamada de:', callData.from);
    },
  },
};
</script>
```

---

## 📋 PASO 5: Agregar JsSIP al proyecto

```bash
cd /home/chatwoot/chatwoot

# Instalar JsSIP
npm install jssip --save
# o con yarn
yarn add jssip
```

---

## 🧪 PASO 6: Probar la Integración

1. **Reiniciar Chatwoot**:

```bash
sudo systemctl restart chatwoot-web.1.service
sudo systemctl restart chatwoot-worker.1.service
```

2. **Abrir Chatwoot en el navegador**
3. **El widget de teléfono debería aparecer**
4. **Click en "Conectar Teléfono"**
5. **Debería mostrar "Teléfono conectado"**

---

## 📊 Endpoints API Disponibles

### Obtener configuración de voz

```
GET /api/v1/accounts/{account_id}/voice_config
```

**Respuesta:**

```json
{
  "provider": "sip_generic",
  "provider_config": {
    "websocket_server": "wss://demo.1980tic.cloud:443/ws",
    "sip_uri": "sip:3336025219@demo.1980tic.cloud",
    "display_name": "Agente Chatwoot"
  }
}
```

---

## 🎯 Flujo de Llamadas

### Llamada Saliente:

1. Agente ingresa número en Chatwoot
2. WebPhone inicia SIP INVITE
3. Asterisk enruta llamada a destino
4. Se crea conversación en Chatwoot

### Llamada Entrante:

1. Cliente llama al número configurado
2. Asterisk recibe llamada
3. WebPhone en Chatwoot suena
4. Agente acepta → Se crea conversación automática

---

## ⚠️ Notas Importantes

- **Credenciales**: El password `TU_PASSWORD_SIP` se almacena en la BD de Chatwoot de forma segura
- **Puerto 443**: Funciona porque es HTTPS estándar (no bloqueado por firewalls)
- **WebSocket**: La conexión persiste mientras el agente esté online en Chatwoot
- **Audio**: Requiere permisos de micrófono en el navegador

---

## 📚 Próximos Pasos

1. ✅ Crear Voice Inbox
2. ⏳ Integrar componente Vue
3. ⏳ Probar llamadas de prueba
4. ⏳ Configurar notificaciones de llamadas entrantes
5. ⏳ Integrar con sistema de tickets de Chatwoot
