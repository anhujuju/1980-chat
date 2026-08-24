# Configuración de Wazo Voice en Chatwoot

## Descripción

Este documento describe cómo configurar un canal de voz usando Wazo como proveedor con troncal propia en Chatwoot.

## Requisitos Previos

1. **Servidor Wazo instalado y configurado**
   - Wazo Platform instalado
   - API REST habilitada
   - Usuario con permisos de administración

2. **Troncal SIP configurada**
   - Troncal SIP funcional en Wazo
   - Extensiones configuradas
   - Contextos de llamadas definidos

3. **Chatwoot Enterprise**
   - Versión enterprise de Chatwoot instalada
   - Variable `FRONTEND_URL` configurada

## Pasos de Configuración

### 1. Crear Canal de Voz en Chatwoot

1. Ve a **Settings** → **Inboxes** → **Add Inbox**
2. Selecciona **Voice** como canal
3. Elige **Wazo** como proveedor
4. Introduce el número de teléfono en formato E.164 (ej: +593987654321)

### 2. Configurar Credenciales de Wazo

En la página de configuración del inbox, completa:

#### API Settings

- **Wazo API URL**: URL completa de tu servidor Wazo
  - Formato: `https://tu-servidor-wazo.com:9497`
  - Puerto por defecto: 9497

- **Username**: Usuario de Wazo con permisos de API
  - Usuario con acceso al tenant y contexto necesario

- **Password**: Contraseña del usuario

#### Trunk Settings (Configuración de Troncal)

- **Extension**: Extensión desde la cual se realizarán las llamadas
  - Ejemplo: `1001`

- **Line ID** (Opcional): ID de la línea específica a usar
  - Deja vacío para usar la línea por defecto

- **Context**: Contexto de marcación en Wazo
  - Por defecto: `default`
  - Debe coincidir con tu configuración de Wazo

#### Webhook Settings

- **Call Webhook URL**: URL generada automáticamente
  - Formato: `https://tu-chatwoot.com/wazo/voice/call/593987654321`
  - Copiar y configurar en Wazo

- **Status Webhook URL**: URL para actualizaciones de estado
  - Formato: `https://tu-chatwoot.com/wazo/voice/status/593987654321`
  - Copiar y configurar en Wazo

- **Custom Webhook URL** (Opcional): URL adicional para eventos
  - Configura si necesitas recibir eventos en otro sistema

### 3. Configurar Webhooks en Wazo

En tu servidor Wazo, configura los webhooks para que apunten a Chatwoot:

```bash
# Ejemplo de configuración de webhook en Wazo
# Usando wazo-webhookd

# 1. Crear subscription de webhook
POST /api/webhookd/1.0/subscriptions

{
  "name": "chatwoot-calls",
  "service": "http",
  "events": ["call_created", "call_updated", "call_ended"],
  "config": {
    "url": "https://tu-chatwoot.com/wazo/voice/call/593987654321",
    "method": "post",
    "content_type": "application/json"
  }
}
```

### 4. Configurar Variables de Canal en Wazo (Opcional)

Para pasar información adicional a Chatwoot:

```python
# En tu dialplan de Wazo
exten => _X.,1,Set(CHATWOOT_INBOX=${INBOX_ID})
exten => _X.,n,Set(CHATWOOT_ACCOUNT=${ACCOUNT_ID})
exten => _X.,n,Dial(...)
```

## Flujo de Llamadas

### Llamadas Salientes (Outbound)

1. Agente hace clic en botón de llamada en contacto
2. Chatwoot crea conversación
3. Chatwoot llama a API de Wazo: `POST /calls`
4. Wazo inicia la llamada al destino
5. Webhooks actualizan estado en tiempo real
6. UI muestra burbuja con estado de llamada

### Llamadas Entrantes (Inbound)

1. Llamada llega a troncal Wazo
2. Wazo envía webhook a Chatwoot
3. Chatwoot crea conversación
4. Sistema asigna conversación a agente
5. Agente ve notificación de llamada entrante

## Estructura de Datos

### Payload de Webhook de Wazo a Chatwoot

```json
{
  "call_id": "1234567890.123",
  "from": "+593987654321",
  "to": "+593998765432",
  "direction": "incoming",
  "status": "ringing",
  "event": "call_created",
  "variables": {
    "CHATWOOT_INBOX": "123",
    "CHATWOOT_ACCOUNT": "1"
  }
}
```

### Mapeo de Estados

| Estado Wazo                | Estado Chatwoot | Descripción        |
| -------------------------- | --------------- | ------------------ |
| `ringing`, `ring`          | `ringing`       | Llamada timbrando  |
| `answered`, `up`           | `in-progress`   | Llamada en curso   |
| `hangup`, `completed`      | `completed`     | Llamada finalizada |
| `no-answer`, `noanswer`    | `no-answer`     | Sin respuesta      |
| `busy`, `failed`, `cancel` | `failed`        | Llamada fallida    |

## Autenticación con Wazo

El adaptador de Wazo usa autenticación basada en tokens:

1. Se genera un token usando credenciales (usuario/contraseña)
2. Token se almacena en `provider_config`
3. Token se renueva automáticamente antes de expirar (buffer de 5 min)
4. Duración del token: 3600 segundos (1 hora)

## Troubleshooting

### Error: "Error al iniciar llamada Wazo"

**Solución**: Verificar:

- Credenciales de API correctas
- URL de API accesible desde Chatwoot
- Usuario con permisos necesarios

### Error: "Error de autenticación con Wazo"

**Solución**:

- Verificar usuario y contraseña
- Confirmar que el usuario tiene acceso al tenant correcto

### Llamadas no se registran en Chatwoot

**Solución**:

- Verificar que webhooks estén configurados en Wazo
- Confirmar que URL de webhook es accesible
- Revisar logs de Rails: `tail -f log/production.log | grep WAZO`

### Número de teléfono inválido

**Solución**:

- Usar formato E.164: `+[código país][número]`
- Ejemplo: `+593987654321` (Ecuador)

## Logs y Debugging

### Backend (Rails)

```bash
# Ver logs de Wazo
tail -f log/production.log | grep WAZO

# Errores específicos
grep "WAZO_.*_ERROR" log/production.log
```

### Frontend (Browser Console)

```javascript
// Ver llamadas realizadas
localStorage.debug = 'chatwoot:*';
```

## Seguridad

1. **SSL/TLS**: Usar HTTPS para API de Wazo
2. **Autenticación**: Credenciales seguras en `provider_config`
3. **Webhooks**: Validar origen de webhooks
4. **Tokens**: Renovación automática para evitar exposición

## Ejemplo Completo

```ruby
# Crear inbox de voz con Wazo via Rails console
account = Account.first
inbox = account.inboxes.create!(
  name: 'Wazo Voice - Principal',
  channel_type: 'Channel::Voice'
)

channel = Channel::Voice.create!(
  account: account,
  phone_number: '+593987654321',
  provider: 'wazo',
  provider_config: {
    api_url: 'https://wazo.miempresa.com:9497',
    username: 'chatwoot-api',
    password: 'password-seguro',
    extension: '1001',
    context: 'default'
  }
)

inbox.update!(channel: channel)
```

## Referencias

- [Documentación Wazo Platform](https://wazo-platform.org/documentation)
- [Wazo REST API](https://wazo-platform.org/documentation/api/application.html)
- [Chatwoot Voice Channel](https://www.chatwoot.com/docs/product/channels/voice)

## Soporte

Para problemas o preguntas:

1. Revisar logs de Rails y Wazo
2. Verificar configuración de red y firewall
3. Consultar documentación de Wazo
4. Contactar soporte técnico
