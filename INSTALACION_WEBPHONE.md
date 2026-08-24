# 🎯 Instalación WebPhone en Chatwoot

## ✅ Lo que ya está listo:

- ✅ Servidor SIP funcionando (demo.1980tic.cloud:443)
- ✅ Registro WebRTC exitoso (3336025219)
- ✅ Puerto 443 WSS abierto y funcional
- ✅ JsSIP ya instalado en Chatwoot (v3.10.1)
- ✅ Componente VoiceWebPhone.vue creado
- ✅ Dashboard.vue actualizado

---

## 🚀 PASOS DE INSTALACIÓN

### PASO 1: Subir archivos al servidor

```bash
# Conectar al servidor de Chatwoot
ssh root@demo.1980tic.cloud

# Navegar a la carpeta de Chatwoot
cd /home/chatwoot/chatwoot
```

### PASO 2: Copiar el componente VoiceWebPhone.vue

El archivo ya está creado localmente en:

```
c:\Users\Anhujuju\OneDrive\Documentos\1980-tic\chatwoot\app\javascript\dashboard\components\widgets\VoiceWebPhone.vue
```

**Opciones para subirlo:**

#### Opción A: Con SCP (desde Windows)

```powershell
# Desde tu máquina Windows
scp "c:\Users\Anhujuju\OneDrive\Documentos\1980-tic\chatwoot\app\javascript\dashboard\components\widgets\VoiceWebPhone.vue" root@demo.1980tic.cloud:/home/chatwoot/chatwoot/app/javascript/dashboard/components/widgets/VoiceWebPhone.vue
```

#### Opción B: Crear manualmente en servidor

```bash
# En el servidor
nano /home/chatwoot/chatwoot/app/javascript/dashboard/components/widgets/VoiceWebPhone.vue

# Copiar y pegar todo el contenido del archivo local
# Guardar: Ctrl+O, Enter, Ctrl+X
```

### PASO 3: Actualizar Dashboard.vue

El archivo ya está modificado localmente en:

```
c:\Users\Anhujuju\OneDrive\Documentos\1980-tic\chatwoot\app\javascript\dashboard\routes\dashboard\Dashboard.vue
```

**Subir al servidor:**

#### Opción A: Con SCP

```powershell
scp "c:\Users\Anhujuju\OneDrive\Documentos\1980-tic\chatwoot\app\javascript\dashboard\routes\dashboard\Dashboard.vue" root@demo.1980tic.cloud:/home/chatwoot/chatwoot/app/javascript/dashboard/routes/dashboard/Dashboard.vue
```

#### Opción B: Editar manualmente

```bash
# En el servidor
nano /home/chatwoot/chatwoot/app/javascript/dashboard/routes/dashboard/Dashboard.vue

# Cambiar línea 24:
# DE: import WebPhone from 'dashboard/components/widgets/WebPhone.vue';
# A:  import VoiceWebPhone from 'dashboard/components/widgets/VoiceWebPhone.vue';

# Cambiar línea 36:
# DE: WebPhone,
# A:  VoiceWebPhone,

# Cambiar línea 167:
# DE: <WebPhone v-if="currentInbox && currentInbox.channel_type === 'Channel::Voice'" :inbox-config="currentInbox" />
# A:  <VoiceWebPhone />
```

### PASO 4: Recompilar assets de Chatwoot

```bash
# En el servidor
cd /home/chatwoot/chatwoot

# Establecer entorno de producción
export RAILS_ENV=production
export NODE_ENV=production

# Instalar dependencias (por si acaso)
yarn install

# Compilar assets
bundle exec rails assets:precompile

# O si usas Vite (Chatwoot moderno)
yarn build
```

### PASO 5: Reiniciar servicios de Chatwoot

```bash
# Reiniciar web server
sudo systemctl restart chatwoot-web.1.service

# Reiniciar worker (opcional pero recomendado)
sudo systemctl restart chatwoot-worker.1.service

# Verificar que estén corriendo
sudo systemctl status chatwoot-web.1.service
```

### PASO 6: Verificar instalación

1. **Abrir Chatwoot en navegador:**

   ```
   https://demo.1980tic.cloud
   ```

2. **Login con tu usuario**

3. **Deberías ver el widget de WebPhone:**
   - En la esquina inferior derecha
   - Con botón "Conectar Teléfono"

4. **Click en "Conectar Teléfono"**
   - Debería mostrar "Conectando..."
   - Luego "✅ Teléfono conectado"

---

## 🔍 TROUBLESHOOTING

### Error: "JsSIP is not defined"

```bash
# Verificar que JsSIP esté en package.json
grep "jssip" /home/chatwoot/chatwoot/package.json

# Si no está, agregar:
cd /home/chatwoot/chatwoot
yarn add jssip
yarn build
sudo systemctl restart chatwoot-web.1.service
```

### El widget no aparece

```bash
# Ver logs del servidor web
sudo journalctl -u chatwoot-web.1.service -f

# Ver logs de compilación
tail -f /home/chatwoot/chatwoot/log/production.log
```

### Error de compilación de assets

```bash
# Limpiar cache y recompilar
cd /home/chatwoot/chatwoot
rm -rf public/packs
rm -rf public/vite
yarn build
sudo systemctl restart chatwoot-web.1.service
```

### WebSocket no conecta

**Verificar en navegador (F12 Console):**

- Debería ver logs: `[timestamp] Iniciando conexión SIP...`
- Luego: `✅ WebSocket conectado`
- Finalmente: `✅ SIP registrado exitosamente`

**Si falla:**

- Verificar que puerto 443 esté abierto
- Verificar credenciales en VoiceWebPhone.vue líneas 229-235
- Verificar servidor Asterisk está corriendo

---

## 📊 VERIFICACIÓN COMPLETA

### 1. Verificar archivos existen

```bash
# En el servidor
ls -la /home/chatwoot/chatwoot/app/javascript/dashboard/components/widgets/VoiceWebPhone.vue
ls -la /home/chatwoot/chatwoot/app/javascript/dashboard/routes/dashboard/Dashboard.vue
```

### 2. Verificar servicios corriendo

```bash
sudo systemctl status chatwoot-web.1.service
sudo systemctl status chatwoot-worker.1.service
sudo systemctl status asterisk  # Si aplica
```

### 3. Verificar puerto 443

```bash
# En el servidor
ss -tulpn | grep :443
```

### 4. Probar desde navegador

**Consola del navegador (F12):**

```javascript
// Debería ver estos logs:
[timestamp] WebPhone component mounted
[timestamp] Iniciando conexión SIP...
[timestamp] ✅ WebSocket conectado
[timestamp] ✅ SIP registrado exitosamente
```

---

## 🎉 FUNCIONALIDADES DISPONIBLES

Una vez instalado y conectado:

### ✅ Llamadas Salientes

1. Ingresar número en el campo (ej: +573001234567)
2. Click en botón "Llamar" o usar teclado numérico
3. Esperar conexión
4. Audio bidireccional funcional

### ✅ Llamadas Entrantes

1. Cuando llegue llamada, aparecerá popup
2. Aceptar o rechazar
3. Si acepta, se crea llamada activa automáticamente

### ✅ Controles Durante Llamada

- 🎤 Mute/Unmute (silenciar micrófono)
- ⏸️ Hold/Unhold (poner en espera)
- ❌ Colgar llamada

---

## 🔧 CONFIGURACIÓN AVANZADA

### Cambiar credenciales SIP

Editar archivo `VoiceWebPhone.vue` líneas 229-235:

```javascript
sipConfig: {
  websocketServer: 'wss://demo.1980tic.cloud:443/ws',
  sipUri: 'sip:3336025219@demo.1980tic.cloud',
  password: 'TU_PASSWORD_SIP',
  displayName: 'Chatwoot Agent',
  domain: 'demo.1980tic.cloud'
}
```

### Deshabilitar logs de debug

Cambiar línea 224 a:

```javascript
showLogs: false,
```

### Ocultar widget por defecto

Cambiar línea 217 a:

```javascript
isVisible: false,
```

Y agregar botón para mostrarlo cuando sea necesario.

---

## 📚 PRÓXIMOS PASOS

- [ ] Probar llamada saliente
- [ ] Probar llamada entrante
- [ ] Configurar integración con conversaciones de Chatwoot
- [ ] Agregar grabación de llamadas (opcional)
- [ ] Configurar IVR o menú de opciones

---

## ⚠️ NOTAS IMPORTANTES

- **Credenciales hardcoded**: Por simplicidad, las credenciales están en el código. Para producción, considerar usar API endpoint.
- **Permisos de micrófono**: El navegador pedirá permisos la primera vez que se haga una llamada.
- **HTTPS requerido**: WebRTC solo funciona en HTTPS, por eso usamos puerto 443 WSS.
- **Firewall**: El puerto 443 debe estar abierto (ya está confirmado que funciona).

---

¿Necesitas ayuda con algún paso? 🚀
