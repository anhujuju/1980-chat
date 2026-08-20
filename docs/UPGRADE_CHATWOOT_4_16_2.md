# Actualizacion controlada de Chatwoot 4.8.0 a 4.16.2

## Objetivo

Actualizar la base oficial de Chatwoot sin perder las funciones y el diseno de
19 80 Tic Cloud. La actualizacion se prepara y valida fuera de produccion. La
imagen final solo se publica cuando las migraciones, pruebas e integraciones
criticas hayan pasado.

## Motivo de la actualizacion

Chatwoot 4.8.0 solicita permisos de Instagram durante el alta de una bandeja de
Facebook Messenger. Meta rechaza ese flujo con `Invalid Scopes`. Chatwoot
4.16.2 ya separa los permisos de Messenger y de Instagram para las bandejas
nuevas.

## Punto de retorno obligatorio

Antes de integrar el codigo oficial:

1. Crear un commit local con el estado funcional actual.
2. Etiquetar ese commit como punto de retorno previo a 4.16.2.
3. Crear una rama de migracion independiente.
4. Generar un respaldo de PostgreSQL antes de ejecutar migraciones.
5. Registrar la imagen Docker que esta actualmente en produccion.

No se debe actualizar directamente la imagen de produccion sin estos pasos.

## Matriz de compatibilidad

Cada modulo debe conservar su comportamiento y tener una prueba antes de
publicar la nueva imagen.

| Modulo | Comprobacion minima |
| --- | --- |
| Marca blanca | Nombre, logos, manifest y textos de 19 80 Tic Cloud |
| Inicio de sesion | Escritorio, responsive y transferencia de sesion unica |
| Navegacion y permisos | Menu de administrador y menu limitado de agente |
| Conversaciones | Lista, filtros, asignacion, respuesta y nota privada |
| WhatsApp Cloud | Webhook, texto, multimedia, plantillas y estados |
| Gupshup | Texto, multimedia, plantillas y estados |
| Facebook Messenger | OAuth sin permisos de Instagram y recepcion/envio |
| Instagram | OAuth independiente y recepcion/envio |
| SIP/WebRTC | Registro, llamada, ring, ringback, audio y BYE |
| Campanas | Live chat, SMS, email, WhatsApp y analitica |
| Automatizaciones | Conversacion, mensaje, contacto y asignacion aleatoria |
| Exportacion | PDF, rango de fechas, imagenes y transcripcion de audio |
| Informes | Vista completa, filtros, descarga y responsive |
| Vite | Manifest correcto y recursos sin rutas `/vite//vite/` |

## Fases de ejecucion

### 1. Consolidar el estado actual

- Excluir credenciales, scripts administrativos y artefactos de compilacion.
- Guardar en Git todo el codigo de aplicacion que aun no esta versionado.
- Ejecutar las pruebas actuales antes de mezclar cambios oficiales.

### 2. Integrar Chatwoot 4.16.2

- Trabajar en una rama y directorio de trabajo independientes.
- Integrar la etiqueta oficial `v4.16.2`.
- Resolver conflictos por modulo, no aceptando archivos completos a ciegas.
- Mantener las APIs y migraciones oficiales nuevas.
- Reaplicar las personalizaciones sobre los componentes oficiales actualizados.

### 3. Validar base de datos

- Crear una copia de la base local.
- Ejecutar `bundle exec rails db:chatwoot_prepare`.
- Revisar migraciones pendientes y el esquema generado.
- Probar una restauracion con el respaldo antes del despliegue.

### 4. Validar frontend

- Compilar Vite desde cero.
- Confirmar que no existan recursos 404 ni rutas duplicadas.
- Revisar modo claro y oscuro en escritorio, tableta y movil.
- Comprobar modales, menus, filtros, tablas, formularios e informes con scroll.

### 5. Validar integraciones

- Crear una bandeja nueva de Messenger y revisar los permisos OAuth.
- Probar WhatsApp Cloud y Gupshup con texto y multimedia.
- Probar una llamada SIP completa y confirmar que Asterisk recibe `BYE`.
- Ejecutar una campana de prueba y comprobar sus metricas.

### 6. Publicar

- Construir una unica imagen versionada.
- Ejecutar la imagen contra una copia de la base de produccion.
- Publicar la imagen solo cuando todas las comprobaciones sean correctas.
- Actualizar Rails y Sidekiq con exactamente la misma etiqueta.

## Despliegue en EasyPanel

1. Detener tareas programadas que puedan modificar datos durante el respaldo.
2. Respaldar PostgreSQL y el almacenamiento de adjuntos.
3. Cambiar Rails y Sidekiq a la nueva etiqueta de imagen.
4. Ejecutar una sola vez `bundle exec rails db:chatwoot_prepare`.
5. Reiniciar Rails y Sidekiq.
6. Confirmar salud, version, colas y logs.
7. Ejecutar las pruebas funcionales de la matriz de compatibilidad.

## Reversion

Si falla una migracion o una integracion critica:

1. Detener Rails y Sidekiq nuevos.
2. Restaurar el respaldo de PostgreSQL si ya se ejecutaron migraciones.
3. Volver Rails y Sidekiq a la etiqueta Docker anterior.
4. Reiniciar y verificar conversaciones, webhooks y colas.

Cambiar solamente la imagen hacia atras sin restaurar la base no es una
reversion completa cuando ya se ejecutaron migraciones.
