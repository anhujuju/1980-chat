# WebPhone SIP Genérico - Guía de Configuración

## 📋 Descripción

WebPhone integrado en Chatwoot que funciona con **cualquier PBX** (iVox, Asterisk, FreePBX, etc.) que soporte **SIP sobre WebSocket** (WSS).

**No requiere instalación de PBX** - solo necesitas credenciales de tu proveedor.

---

## 🎯 ¿Qué necesitas?

Para conectar tu WebPhone necesitas **3 datos** de tu proveedor de VoIP (iVox, etc.):

1. **WebSocket Server** (URL del servidor SIP)
   - Formato: `wss://pbx.tuproveedor.com:8089/ws`
   - Puerto común: 8089 (WSS) o 8088 (WS sin SSL)

2. **SIP URI** (tu usuario SIP)
   - Formato: `sip:usuario@dominio.com`
   - Ejemplo: `sip:agente123@ivox.com`

3. **Password** (contraseña SIP)
   - La contraseña de autenticación SIP

---

## 📦 Proveedores Compatibles

Este WebPhone funciona con cualquier PBX que soporte **WebRTC** y **SIP sobre WebSocket**:

### ✅ Proveedores Probados:

- **iVox**
- **Asterisk** (con chan_sip o chan_pjsip + WebRTC)
- **FreePBX**
- **3CX** (usando SIP genérico en lugar de API)
- **VitalPBX**
- **Kamailio**
- **OpenSIPS**

### ⚙️ Requisitos del PBX:

- Soporte para **WebSocket** (puerto 8088/8089)
- Soporte para **WebRTC**
- Certificado SSL válido (para WSS)

---

## 🚀 Configuración en Chatwoot

### Paso 1: Crear Inbox de Voz

1. Ve a **Settings → Inboxes**
2. Click en **Add Inbox**
3. Selecciona **Voice**
4. Selecciona proveedor: **SIP Generic**

### Paso 2: Configurar Credenciales

```json
{
  "websocket_server": "wss://pbx.ivox.com:8089/ws",
  "sip_uri": "sip:agente@ivox.com",
  "password": "tu_password_sip",
  "display_name": "Agente Chatwoot"
}
```

**Campos obligatorios:**

- `websocket_server`: URL del servidor WebSocket SIP
- `sip_uri`: Tu identidad SIP completa
- `password`: Contraseña de autenticación

**Campos opcionales:**

- `display_name`: Nombre que se muestra en llamadas (default: "Chatwoot Agent")

### Paso 3: Número de Teléfono

- Ingresa un número en formato E.164: `+593999999999`
- Este es solo un identificador, no afecta las llamadas SIP

---

## 📞 Configuración Específica por Proveedor

### iVox

**1. Obtén tus credenciales:**

- Accede al panel de iVox
- Ve a **Extensiones** → Selecciona tu extensión
- Busca las credenciales SIP

**2. WebSocket Server:**

```
wss://pbx.ivox.com:8089/ws
```

_Nota: Verifica el puerto exacto con soporte de iVox_

**3. SIP URI:**

```
sip:TU_EXTENSION@ivox.com
```

**Ejemplo completo:**

```json
{
  "websocket_server": "wss://pbx.ivox.com:8089/ws",
  "sip_uri": "sip:2001@ivox.com",
  "password": "MiPassword123!",
  "display_name": "Agente Juan"
}
```

---

### Asterisk / FreePBX

**1. Habilitar WebRTC en Asterisk:**

Edita `/etc/asterisk/http.conf`:

```ini
[general]
enabled=yes
bindaddr=0.0.0.0
bindport=8088
tlsenable=yes
tlsbindaddr=0.0.0.0:8089
tlscertfile=/etc/asterisk/keys/asterisk.pem
tlsprivatekey=/etc/asterisk/keys/asterisk.key
```

**2. Configurar extensión WebRTC en `pjsip.conf`:**

```ini
[webrtc_user]
type=endpoint
context=from-internal
disallow=all
allow=ulaw,alaw,opus
webrtc=yes
dtls_auto_generate_cert=yes
transport=transport-wss

[webrtc_user]
type=auth
auth_type=userpass
username=chatwoot
password=TuPassword

[webrtc_user]
type=aor
max_contacts=1
```

**3. WebSocket Server:**

```
wss://tu-servidor.com:8089/ws
```

**4. SIP URI:**

```
sip:chatwoot@tu-servidor.com
```

---

### 3CX (Modo SIP Genérico)

En lugar de usar la API de 3CX, puedes conectarte vía SIP:

**1. Crear extensión en 3CX**
**2. Habilitar WebRTC** en la extensión
**3. Configuración:**

```json
{
  "websocket_server": "wss://tu-pbx.3cx.com:5001/ws",
  "sip_uri": "sip:EXTENSION@tu-pbx.3cx.com",
  "password": "password_de_extension",
  "display_name": "Agente 3CX"
}
```

---

## 🔧 Troubleshooting

### Error: "WebSocket connection failed"

**Causas comunes:**

1. **Puerto bloqueado**: Verifica firewall permite puerto 8089
2. **SSL inválido**: WebSocket seguro (WSS) requiere certificado válido
3. **URL incorrecta**: Verifica el endpoint exacto con tu proveedor

**Solución:**

```bash
# Probar conexión WebSocket
curl -i -N -H "Connection: Upgrade" \
  -H "Upgrade: websocket" \
  -H "Sec-WebSocket-Version: 13" \
  -H "Sec-WebSocket-Key: test" \
  wss://tu-servidor.com:8089/ws
```

---

### Error: "Registration failed (401 Unauthorized)"

**Causas:**

- Usuario o contraseña incorrectos
- SIP URI mal formateado
- Dominio incorrecto en SIP URI

**Verificar:**

1. Usuario existe en el PBX
2. Contraseña es correcta
3. SIP URI tiene formato: `sip:usuario@dominio`

---

### Error: "No audio in call"

**Causas:**

- Firewall bloqueando RTP (puertos UDP 10000-20000)
- NAT no configurado en PBX
- STUN server no alcanzable

**Solución:**

1. Configurar STUN server en PBX
2. Abrir puertos RTP en firewall
3. Verificar configuración WebRTC del PBX

---

## 🎓 Cómo Funciona

### Arquitectura

```
┌─────────────┐         WebSocket (WSS)        ┌──────────┐
│  Chatwoot   │◄──────────────────────────────►│   PBX    │
│  (Browser)  │         SIP over WS            │  (iVox)  │
│   JsSIP     │◄──────────────────────────────►│          │
└─────────────┘         WebRTC (Audio)         └──────────┘
```

1. **Registro SIP**: JsSIP se conecta al PBX vía WebSocket y se registra
2. **Señalización**: Los mensajes SIP (INVITE, ACK, BYE) viajan por WebSocket
3. **Media**: El audio se transmite directamente vía WebRTC (peer-to-peer cuando es posible)

### Flujo de Llamada

```
Usuario hace clic en "Call"
   ↓
JsSIP envía SIP INVITE vía WebSocket
   ↓
PBX procesa llamada y responde
   ↓
WebRTC negocia conexión de audio (ICE/STUN/TURN)
   ↓
Audio fluye directamente entre navegador y PBX
```

---

## 🔐 Seguridad

### Mejores Prácticas:

1. **Siempre usa WSS** (WebSocket Secure)
   - Requiere certificado SSL válido
   - Evita WS sin cifrar en producción

2. **Contraseñas fuertes**
   - Mínimo 12 caracteres
   - Combinar letras, números y símbolos

3. **Restringir por IP** (opcional)
   - Configura allowlist en tu PBX
   - Solo permite IPs conocidas

4. **Firewall**
   - Puerto 8089 (WSS) solo para IPs necesarias
   - Puertos RTP (10000-20000 UDP) protegidos

---

## 📱 Uso del WebPhone

### Interfaz

El WebPhone aparece como widget flotante en la esquina inferior derecha:

- **🟢 Verde**: Conectado y listo
- **🟡 Amarillo**: Conectando...
- **🔴 Rojo**: Desconectado
- **🔵 Azul**: En llamada

### Controles Durante Llamada:

- **🎤 Mute/Unmute**: Silenciar/activar micrófono
- **📞 Hangup**: Colgar llamada
- **➡️ Transfer**: Transferir llamada (próximamente)

### Iniciar Llamada:

1. Haz clic en el ícono de teléfono junto al contacto
2. O usa el botón "Call" en la vista de conversación
3. El WebPhone se expandirá automáticamente

---

## 🆘 Soporte

### Logs del Navegador

Abre DevTools (F12) → Console para ver logs de JsSIP:

```
SIP registered
SIP INVITE sent
WebRTC connection established
Call confirmed
```

### Verificar Estado

En la consola del navegador:

```javascript
// Ver estado de registro
window.webphone?.isRegistered;

// Ver configuración actual
window.webphone?.config;
```

---

## 📚 Referencias

- **JsSIP**: https://jssip.net/documentation/
- **WebRTC**: https://webrtc.org/
- **SIP RFC 3261**: https://tools.ietf.org/html/rfc3261
- **WebSocket RFC 7118**: https://tools.ietf.org/html/rfc7118

---

## ✅ Checklist de Configuración

- [ ] Obtener credenciales SIP de tu proveedor
- [ ] Verificar que PBX soporte WebSocket (puerto 8089)
- [ ] Verificar que PBX soporte WebRTC
- [ ] Certificado SSL válido en el servidor PBX
- [ ] Crear inbox en Chatwoot con provider "sip_generic"
- [ ] Configurar websocket_server, sip_uri y password
- [ ] Abrir firewall para puerto 8089 (WSS)
- [ ] Abrir firewall para puertos RTP 10000-20000 (UDP)
- [ ] Probar llamada de prueba
- [ ] Verificar audio bidireccional

---

**¿Necesitas ayuda?** Contacta al soporte de tu proveedor VoIP para obtener los datos exactos del WebSocket server.
