# Guía de Integración 3CX con Chatwoot

## ✅ Implementación Completada

Se ha agregado soporte completo para 3CX como proveedor de voz en Chatwoot:

- ✅ Adaptador backend para API de 3CX
- ✅ Formulario frontend con campos de 3CX
- ✅ Webhooks para eventos de llamadas
- ✅ Validaciones y manejo de errores

---

## 📋 Paso 1: Obtener Credenciales de 3CX

### En la Consola de Administración de 3CX:

1. **Accede a la consola:** `https://tu-servidor-3cx.com:5001`
2. **Ve a:** `Panel > Integraciones > API`
3. Ya creaste el usuario API ✅ (según tu captura)

### Datos que necesitas anotar:

```yaml
API URL: https://tu-servidor-3cx.com:5001
Username: chatwoot # El usuario que creaste
Password: [tu contraseña del usuario API]
Extension: 100 # La extensión que usarás para llamadas salientes
```

### ⚠️ Importante sobre la URL:

- La **API URL de 3CX** usa el puerto **5001** (no el 5000 de la Web UI)
- Debe incluir el protocolo: `https://`
- Ejemplo completo: `https://192.168.1.100:5001`

---

## 📋 Paso 2: Configurar Extensión en 3CX

La extensión debe estar configurada para aceptar llamadas API:

1. Ve a **Usuarios** en 3CX
2. Selecciona o crea una extensión (ej: 100)
3. En **Derechos**:
   - ✅ Habilita "Hacer llamadas salientes"
   - ✅ Habilita "Acceso vía API" (si está disponible)
4. Guarda cambios

---

## 📋 Paso 3: Crear Voice Inbox en Chatwoot

### 3.1 Accede a Chatwoot:

```
URL: http://localhost:3000
Email: admin@example.com
Password: CAMBIA_ESTA_PASSWORD
```

### 3.2 Recarga la página:

- Presiona `Ctrl+Shift+R` para recargar sin cache
- Los cambios del formulario ya deberían estar activos

### 3.3 Crea el Inbox:

1. **Settings > Inboxes > Add Inbox**
2. Selecciona **Voice**
3. **Selecciona el proveedor: 3CX** (debe aparecer primero)

### 3.4 Completa el formulario:

```yaml
Provider: 3CX (seleccionado)
Phone Number: +573001234567 # Tu número en formato E.164
3CX API URL: https://192.168.1.100:5001 # URL de tu servidor 3CX
Username: chatwoot # Usuario API de 3CX
Password: [tu contraseña]
Extension: 100 # La extensión configurada
```

4. Click **Create Voice Channel**

---

## 📋 Paso 4: Verificar Webhooks (Opcional)

Después de crear el inbox, Chatwoot te mostrará las URLs de webhook:

```
Call Webhook: http://localhost:3000/3cx/voice/call/573001234567
Status Webhook: http://localhost:3000/3cx/voice/status/573001234567
```

### Para configurar webhooks en 3CX:

1. Ve a **Panel > Integraciones > API** en 3CX
2. En **Webhooks** o **URL de notificaciones**
3. Agrega las URLs de Chatwoot para recibir eventos

**Nota:** Los webhooks son opcionales. Las llamadas salientes funcionarán sin webhooks.

---

## 📋 Paso 5: Probar Llamada Saliente

### Desde Chatwoot:

1. Ve a **Contacts** en Chatwoot
2. Abre un contacto con número de teléfono
3. Click en el botón de **llamada** (ícono de teléfono)
4. Selecciona el inbox de voz 3CX
5. Click **Call**

### ¿Qué debería pasar?

1. Chatwoot envía petición a 3CX vía API
2. 3CX marca a la extensión 100 (la configurada)
3. Cuando contestas en la extensión, 3CX llama al número del contacto
4. Se crea una conversación en Chatwoot

---

## 🔧 Troubleshooting

### Error: "3CX authentication failed"

**Causa:** Credenciales incorrectas o usuario sin permisos API

**Solución:**

1. Verifica username y password en 3CX
2. Confirma que el usuario tiene "Enable web services access" habilitado
3. Prueba las credenciales manualmente:

```powershell
$base64Auth = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("chatwoot:TU_PASSWORD"))
Invoke-RestMethod -Uri "https://tu-servidor:5001/xapi/v1/Login" `
  -Method Post `
  -Headers @{"Authorization" = "Basic $base64Auth"; "Content-Type" = "application/json"} `
  -Body '{"Username":"chatwoot","Password":"TU_PASSWORD"}' `
  -SkipCertificateCheck
```

### Error: "3CX call request failed"

**Causa:** Extensión no válida o sin permisos

**Solución:**

1. Verifica que la extensión existe en 3CX
2. Confirma que la extensión puede hacer llamadas salientes
3. Revisa los logs de Rails: `docker compose logs rails`

### Error: "SSL certificate error"

**Causa:** Certificado autofirmado en desarrollo

**Solución:**

- Ya está manejado en el adaptador para desarrollo
- En producción, configura un certificado SSL válido en 3CX

---

## 📊 Arquitectura de la Integración

```
Chatwoot                          3CX
=========                        =======

[Agent clicks Call]
    |
    v
[Voice::Provider::ThreeCxAdapter]
    |
    | POST /xapi/v1/Login
    |-------------------------->  [3CX API]
    |                                 |
    | <-- SessionId                   |
    |                                 |
    | POST /xapi/v1/MakeCall          |
    |-------------------------->  [Initiate Call]
    |                                 |
    | <-- CallId                      v
    |                           [Extension 100 rings]
    v                                 |
[Create Conversation]                 v
                              [Calls destination number]
```

---

## 🎯 Siguientes Pasos

1. ✅ Crear Voice inbox con credenciales 3CX
2. ⏳ Probar llamada saliente desde Chatwoot
3. ⏳ (Opcional) Configurar webhooks para llamadas entrantes
4. ⏳ Verificar que las conversaciones se crean correctamente

---

## 📝 Datos de Referencia Rápida

| Campo              | Valor                 | Notas                          |
| ------------------ | --------------------- | ------------------------------ |
| **Chatwoot URL**   | http://localhost:3000 |                                |
| **Chatwoot Admin** | admin@example.com     | Password: CAMBIA_ESTA_PASSWORD |
| **3CX Web UI**     | https://servidor:5000 | Puerto interfaz web            |
| **3CX API URL**    | https://servidor:5001 | **Puerto API (importante)**    |
| **Phone Format**   | +573001234567         | Formato E.164 requerido        |

---

## 💡 Consejos

- **Formato E.164:** Siempre usa `+` seguido del código de país (ej: +57 para Colombia)
- **Puerto correcto:** API es **5001**, no 5000
- **Certificados:** En desarrollo, los certificados autofirmados ya están manejados
- **Logs:** Usa `docker compose logs -f rails` para ver errores en tiempo real
