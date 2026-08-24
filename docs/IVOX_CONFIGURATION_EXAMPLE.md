# Configuración de iVox en Chatwoot - Ejemplo Práctico

## 🎯 Paso a Paso Real

### 1️⃣ Obtener Credenciales de iVox

**Accede a tu panel de iVox:**

- URL: https://panel.ivox.com (o el que uses)
- Ve a: **Extensiones** o **Users**
- Selecciona tu extensión (ej: 2001)

**Busca estos datos:**

```
Usuario/Extensión: 2001
Dominio SIP: ivox.com (o tu dominio personalizado)
Contraseña SIP: ********
Servidor: pbx.ivox.com
```

**⚠️ Importante:** Pregunta a soporte de iVox:

- ¿Cuál es el puerto WebSocket? (usualmente 8089)
- ¿Soportan WebRTC/WSS?
- ¿Cuál es la ruta WebSocket? (usualmente `/ws`)

---

### 2️⃣ Crear Inbox de Voz en Chatwoot

#### **Via Rails Console:**

```ruby
# Conéctate a la consola de Chatwoot
docker compose exec rails bundle exec rails console

# Obtén tu cuenta
account = Account.first

# Crea el canal de voz con iVox
voice_channel = Channel::Voice.create!(
  account: account,
  phone_number: '+593999999999',  # Tu número (puede ser ficticio)
  provider: 'sip_generic',
  provider_config: {
    websocket_server: 'wss://pbx.ivox.com:8089/ws',  # ← Pregunta URL exacta a iVox
    sip_uri: 'sip:2001@ivox.com',                     # ← Tu extensión
    password: 'TU_PASSWORD_AQUI',                     # ← Contraseña de extensión
    display_name: 'Agente Chatwoot'
  }
)

# Crea el inbox
inbox = account.inboxes.create!(
  name: 'iVox Voice',
  channel: voice_channel
)

puts "✅ Inbox creado: #{inbox.name}"
puts "📞 Canal: #{voice_channel.provider}"
```

---

### 3️⃣ El WebPhone se Conecta Automáticamente

Cuando abres Chatwoot en tu navegador:

1. **WebPhone detecta** configuración de iVox
2. **Se registra automáticamente** usando JsSIP:
   ```javascript
   // Esto ocurre automáticamente en el navegador
   JsSIP.UA.start()
   → WebSocket a wss://pbx.ivox.com:8089/ws
   → Envía REGISTER con sip:2001@ivox.com
   → iVox responde 200 OK
   → ✅ Conectado
   ```
3. **Widget aparece** en esquina inferior derecha:
   - 🟢 Verde = Listo para llamadas
   - 🔴 Rojo = Problemas de conexión

---

### 4️⃣ Hacer una Llamada

**Desde Chatwoot:**

1. Abre un contacto
2. Click en botón "📞 Call"
3. WebPhone marca directamente desde tu navegador
4. **Audio fluye**: Navegador ↔ iVox ↔ Destino

**Diagrama del flujo:**

```
Tu Navegador (WebPhone)
        ↓ WebSocket SIP (señalización)
      iVox PBX
        ↓ SIP/PSTN
   Teléfono Destino

Audio: Navegador ←→ WebRTC ←→ iVox ←→ Destino
```

---

## 🔧 Configuración de iVox (lado del PBX)

**Tu extensión en iVox debe tener:**

✅ **WebRTC habilitado**

- Busca opción "WebRTC" o "Browser Phone" en tu extensión
- Debe estar ON/Enabled

✅ **Transporte WebSocket**

- El servidor debe escuchar en puerto 8089 (WSS)
- Certificado SSL válido

✅ **Códecs compatibles**

- ULAW (G.711u)
- ALAW (G.711a)
- Opus (opcional, mejor calidad)

---

## 📋 Ejemplo Real Completo

### Supongamos que iVox te dio:

```
Extensión: 2001
Contraseña: MiPass123!
Dominio: cliente123.ivox.com
WebSocket: wss://cliente123.ivox.com:8089/ws
```

### Tu configuración sería:

```ruby
# Rails Console
Channel::Voice.create!(
  account: Account.first,
  phone_number: '+593999123456',
  provider: 'sip_generic',
  provider_config: {
    websocket_server: 'wss://cliente123.ivox.com:8089/ws',
    sip_uri: 'sip:2001@cliente123.ivox.com',
    password: 'MiPass123!',
    display_name: 'Juan - Agente 2001'
  }
)
```

### Lo que verás en el navegador:

```
╔════════════════════════╗
║ 🟢 Listo               ║ ← Widget WebPhone
║ Agente Juan            ║
╠════════════════════════╣
║                        ║
║   [  Ready  ]          ║
║                        ║
║ ● Conectado            ║
╚════════════════════════╝
```

---

## ❓ Preguntas Frecuentes

### ¿Necesito instalar algo?

**No.** Todo funciona en el navegador con WebRTC nativo.

### ¿Funciona en todos los navegadores?

**Sí**, en Chrome, Firefox, Edge, Safari (modernos).

### ¿Necesito extensión registrada en otro lado?

**No.** Tu navegador ES el teléfono. No necesitas softphone aparte.

### ¿Qué pasa si iVox no soporta WebSocket?

Necesitarías un gateway WebRTC (como Janus o Kamailio) como intermediario.

### ¿Puedo usar mi número iVox real?

Sí, el `phone_number` en Chatwoot es solo identificador. Las llamadas usan tu extensión SIP real.

---

## 🆘 Si iVox No Tiene WebSocket

### Opción A: Preguntar a iVox

"¿Soportan conexiones WebRTC? ¿Cuál es el endpoint WebSocket?"

### Opción B: Gateway Asterisk Local

Instalar Asterisk localmente como puente:

```
Navegador → WebSocket → Asterisk Local → SIP → iVox
```

### Opción C: Usar 3CX API (lo que estábamos haciendo)

Volver al enfoque original si iVox no soporta WebRTC.

---

## ✅ Verificación de Funcionamiento

### Paso 1: Probar WebSocket de iVox

```bash
# Desde terminal
curl -i -N \
  -H "Connection: Upgrade" \
  -H "Upgrade: websocket" \
  wss://pbx.ivox.com:8089/ws
```

Debe responder: `101 Switching Protocols`

### Paso 2: Ver logs del navegador

Abre DevTools (F12) → Console:

```
SIP REGISTER sent
SIP 200 OK received
✅ Registered successfully
```

### Paso 3: Hacer llamada de prueba

Click en "Call" en un contacto → Debe sonar

---

## 📞 ¿Siguiente Paso?

1. **Contacta a iVox** y pregunta si soportan WebRTC/WebSocket
2. Si **SÍ** → Sigue esta guía
3. Si **NO** → Volvemos a enfoque API (3CX style) o usamos gateway
