# Guía Rápida: 3CX v20 con Chatwoot

## ✅ Actualizado para 3CX v20 con OAuth2

La integración ahora usa el método de autenticación correcto para 3CX v20:

- **OAuth2** con `client_credentials` grant
- **API Key** en lugar de password tradicional
- Endpoint: `/connect/token`

---

## 📋 PASO 1: Obtener Credenciales de 3CX v20

### En tu Consola de Administración 3CX:

1. Ya creaste el usuario API ✅ (según tu captura)
2. El sistema te dio un **API Key** (Client Secret)
3. Anota estos datos:

```yaml
Client ID (Username): chatwoot
API Key (Client Secret): TU_CLIENT_SECRET
Extension: 100 # O la extensión que uses
API URL: https://tu-servidor-3cx.com:5001
```

⚠️ **Importante:**

- El API Key es el "Client Secret" en OAuth2
- El Username es el "Client ID" en OAuth2
- La API URL debe incluir el puerto **5001** (no el 5000 de la Web UI)

---

## 📋 PASO 2: Crear Voice Inbox en Chatwoot

### 2.1 Recargar Chatwoot:

```
Presiona Ctrl+Shift+R en http://localhost:3000
```

### 2.2 Ir al formulario:

```
Settings > Inboxes > Add Inbox > Voice
```

### 2.3 Completar el formulario:

**Seleccionar proveedor:** `3CX` (primera opción)

**Campos requeridos:**

| Campo                       | Valor de Ejemplo             | Tu Valor                |
| --------------------------- | ---------------------------- | ----------------------- |
| **Phone Number**            | `+573001234567`              | Tu número en E.164      |
| **3CX API URL**             | `https://192.168.1.100:5001` | URL de tu servidor      |
| **Client ID (Username)**    | `chatwoot`                   | El username que creaste |
| **API Key (Client Secret)** | `TU_CLIENT_SECRET`           | Tu API Key              |
| **Extension**               | `100`                        | Tu extensión            |

### 2.4 Crear el Inbox:

Click en **Create Voice Channel**

---

## 🔧 Cómo Funciona la Autenticación (3CX v20)

```
1. Chatwoot envía POST a /connect/token:
   {
     client_id: "chatwoot",
     client_secret: "TU_CLIENT_SECRET",
     grant_type: "client_credentials"
   }

2. 3CX responde con access_token:
   {
     access_token: "eyJhbGc...",
     token_type: "Bearer",
     expires_in: 3600
   }

3. Chatwoot usa el token para MakeCall:
   Authorization: Bearer eyJhbGc...
   POST /xapi/v1/MakeCall
   {
     OriginatorExtension: "100",
     DestinationNumber: "3001234567"
   }
```

---

## 🧪 Probar la Integración

### Desde Chatwoot:

1. Ve a **Contacts**
2. Abre un contacto con número telefónico
3. Click en el ícono de **teléfono**
4. Selecciona tu inbox de 3CX
5. Click **Call**

### ¿Qué debería pasar?

1. Tu extensión 100 suena
2. Al contestar, 3CX marca al número del contacto
3. Se crea una conversación en Chatwoot

---

## ❌ Troubleshooting

### Error: "3CX authentication failed"

**Posibles causas:**

- API Key incorrecto
- Client ID (username) incorrecto
- Usuario sin permisos de API

**Solución:**

1. Verifica el API Key en 3CX (Panel > Integraciones > API)
2. Confirma que el usuario tiene permisos habilitados
3. Revisa los logs: `docker compose logs -f rails`

### Error: "invalid_client"

**Causa:** El client_id o client_secret son incorrectos

**Solución:**

- Copia exactamente el API Key de 3CX (sin espacios)
- Verifica que el username coincida con el Client ID

### Error: "Extension not found"

**Causa:** La extensión no existe o no tiene permisos

**Solución:**

1. Verifica que la extensión existe en 3CX
2. Confirma que la extensión puede hacer llamadas salientes
3. Prueba con otra extensión

---

## 📊 Diferencias con Versiones Anteriores

| Aspecto             | 3CX v18/v19              | 3CX v20                     |
| ------------------- | ------------------------ | --------------------------- |
| **Autenticación**   | Username/Password        | OAuth2 (client_credentials) |
| **Endpoint Auth**   | `/xapi/v1/Login`         | `/connect/token`            |
| **Credencial**      | Password                 | API Key (Client Secret)     |
| **Header**          | `Cookie: session_id=...` | `Authorization: Bearer ...` |
| **Formato Request** | JSON                     | Form-urlencoded             |

---

## 📝 Configuración Actual

```yaml
Implementación: OAuth2 con API Key
Endpoints:
  - Auth: /connect/token (OAuth2)
  - Call: /xapi/v1/MakeCall
Grant Type: client_credentials
Token Type: Bearer
Headers: Authorization: Bearer {access_token}
```

---

## 🎯 Checklist

- [x] Backend: Adaptador OAuth2 actualizado
- [x] Frontend: Campo API Key agregado
- [x] Validaciones: api_key requerido
- [x] Traducciones: Actualizadas
- [ ] **Tu turno:** Crear inbox con tus credenciales
- [ ] Probar llamada saliente
- [ ] Verificar conversación creada

---

## 💡 Notas Importantes

1. **Puerto correcto:** Usa 5001 para la API, no 5000
2. **Formato E.164:** Número con `+` y código de país
3. **API Key:** Cópialo exactamente como aparece en 3CX
4. **Certificados SSL:** Ya manejados en desarrollo
5. **Logs útiles:** `docker compose logs -f rails` para debug

---

## 🔗 Referencias

- Documentación 3CX v20 XAPI
- OAuth2 client_credentials flow
- GitHub: luxzg/3CX-XAPI_examples
