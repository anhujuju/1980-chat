# 🧪 Prueba WebPhone Local → PBX Remoto

## Arquitectura de Prueba

```
Browser (localhost:3000)
    ↓ WebSocket WSS
PBX Remoto (demo.1980tic.cloud:443)
```

---

## ✅ Lo que ya tienes listo:

- VoiceWebPhone.vue creado
- Dashboard.vue actualizado
- JsSIP instalado (v3.10.1)
- Credenciales: TU_EXTENSION_SIP / TU_PASSWORD_SIP
- PBX remoto puerto 443 abierto

---

## 🚀 PASOS PARA PROBAR

### 1. Instalar dependencias (si no lo has hecho)

```powershell
cd c:\Users\Anhujuju\OneDrive\Documentos\1980-tic\chatwoot

# Instalar dependencias Ruby
bundle install

# Instalar dependencias Node
yarn install
```

### 2. Configurar base de datos local

```powershell
# Crear base de datos (solo primera vez)
bundle exec rails db:create

# Correr migraciones
bundle exec rails db:migrate

# Crear usuario admin (opcional, solo primera vez)
bundle exec rails db:seed
```

### 3. Iniciar Chatwoot en modo desarrollo

**Opción A - Con Foreman (recomendado):**

```powershell
yarn dev
```

**Opción B - Procesos separados:**

Terminal 1 - Rails:

```powershell
bundle exec rails server
```

Terminal 2 - Vite (frontend):

```powershell
yarn vite
```

Terminal 3 - Sidekiq (workers):

```powershell
bundle exec sidekiq
```

### 4. Abrir Chatwoot en navegador

```
http://localhost:3000
```

### 5. Login o crear usuario

Si es primera vez:

- Email: admin@example.com
- Password: (el que configuraste en seed)

### 6. Verificar WebPhone aparece

Deberías ver en la esquina inferior derecha:

- Widget de WebPhone
- Botón "Conectar Teléfono"

### 7. Conectar y probar

1. Click en "Conectar Teléfono"
2. Abre consola del navegador (F12)
3. Deberías ver:

   ```
   [timestamp] WebPhone component mounted
   [timestamp] Iniciando conexión SIP...
   [timestamp] ✅ WebSocket conectado
   [timestamp] ✅ SIP registrado exitosamente
   ```

4. Marcar un número de prueba
5. Hacer llamada

---

## 🔍 TROUBLESHOOTING

### Error: "Cannot find module 'jssip'"

```powershell
yarn add jssip
```

### Error: Database connection

Verificar que PostgreSQL esté corriendo localmente.

### WebSocket no conecta (CORS)

**Esto es NORMAL en desarrollo local → servidor remoto**

El navegador bloqueará WSS desde localhost a demo.1980tic.cloud por política CORS.

**Soluciones:**

#### A. Usar Chrome sin seguridad (SOLO PARA PRUEBAS):

```powershell
chrome.exe --disable-web-security --user-data-dir="C:\temp\chrome_dev"
```

#### B. Configurar proxy en vite.config.ts:

```javascript
// Agregar a vite.config.ts
export default defineConfig({
  server: {
    proxy: {
      '/ws': {
        target: 'wss://demo.1980tic.cloud:443',
        ws: true,
        changeOrigin: true,
      },
    },
  },
});
```

Luego en VoiceWebPhone.vue cambiar:

```javascript
websocketServer: 'ws://localhost:3000/ws';
```

#### C. Túnel inverso con ngrok (RECOMENDADO):

```powershell
# Instalar ngrok
choco install ngrok

# Exponer localhost:3000
ngrok http 3000 --host-header=localhost:3000
```

Obtendrás URL tipo: `https://abc123.ngrok.io`

Abrir esa URL en navegador (en vez de localhost:3000)
Ahora tendrás HTTPS → puede conectar a WSS sin problemas.

---

## ✅ VERIFICACIÓN EXITOSA

Si todo funciona deberías poder:

- ✅ Ver widget WebPhone
- ✅ Conectar a PBX remoto (demo.1980tic.cloud:443)
- ✅ Ver estado "Teléfono conectado"
- ✅ Marcar números
- ✅ Hacer llamadas
- ✅ Audio bidireccional

---

## 📋 SIGUIENTE PASO

Una vez funcione localmente:

- Desplegar a servidor de producción Chatwoot (separado del PBX)
- Configurar dominio con HTTPS
- WebPhone conectará igual a demo.1980tic.cloud:443
