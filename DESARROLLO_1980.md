# Compilar y ejecutar la versión funcional de 1980 Tic Cloud

Repositorio: https://github.com/anhujuju/1980-chat

Rama de entrega: **`release/1980-funcional`**.

Esta rama parte de `release/webrtc-v117-source` (`c8d8bb42a`) y conserva los
cambios pendientes de la carpeta funcional `chatwoot`: navegación propia,
plantillas de WhatsApp/Gupshup, informes y ajustes de webhooks. No incluye los
cambios experimentales de `chatwoot-local-a0` ni de otras ramas de trabajo.

## Requisitos

- Git y acceso al repositorio.
- Docker Desktop con contenedores Linux y Docker Compose v2, o Docker Engine
  con Compose v2 en Linux. Docker debe estar iniciado.
- Puerto 3000 disponible y conexión a Internet para instalar las dependencias.
- Para compilar, recomendamos 6–8 GB para Docker si el equipo tiene al menos
  16 GB de RAM. Deja memoria libre para el sistema operativo. La memoria
  necesaria puede aumentar con otros contenedores.
- En Linux/macOS, Bash y `openssl` o `python3` para generar secretos locales.

Ruby, Node y pnpm se instalan dentro de la imagen. No necesitan instalarse
manualmente en el equipo. Se compila para `linux/amd64` por defecto; en Apple
Silicon se utiliza emulación.

## Clonar la rama correcta

```sh
git clone --branch release/1980-funcional --single-branch https://github.com/anhujuju/1980-chat.git
cd 1980-chat
```

## Windows — PowerShell

Compilar y arrancar todo:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\image-stack.ps1 start-source
```

Solo compilar la imagen, sin iniciar la aplicación:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\image-stack.ps1 build
```

## Linux/macOS — Bash

Compilar y arrancar todo:

```sh
bash ./scripts/image-stack.sh start-source
```

Solo compilar la imagen:

```sh
bash ./scripts/image-stack.sh build
```

## Qué hace `start-source`

1. Crea `.env.image` con secretos nuevos para este equipo si no existe.
2. Compila `docker/Dockerfile` desde el código actual y genera los assets del
   frontend. No necesita copiar `public/vite` desde otro equipo.
3. Guarda la imagen con el nombre **`chatwoot-1980:funcional`**.
4. Inicia PostgreSQL y Redis y prepara la base de datos local.
5. Arranca Rails y Sidekiq con esa misma imagen, sin descargar una imagen de la
   aplicación desde Docker Hub.

Abre **http://localhost:3000/app/login** y completa el alta inicial. La base de
datos de una instalación nueva empieza vacía; los datos y las credenciales de
producción no forman parte del código. Las nuevas instalaciones usan el nombre
`1980 Tic Cloud`. Para otro puerto, cambia `CHATWOOT_PORT` y `FRONTEND_URL` en
`.env.image`.

`docker-compose.source.yaml` fija la imagen local para Rails y Sidekiq, incluso
si `.env.image` contiene una etiqueta antigua. La acción `start` sin `-source`
es el flujo anterior para descargar una imagen publicada y no debe usarse para
probar modificaciones de código.

## Hacer cambios y verlos

Cada desarrollador debe crear su propia rama desde esta entrega:

```sh
git switch -c feat/descripcion-del-cambio
```

El frontend está en `app/javascript`; la barra propia está en
`app/javascript/dashboard/components-next/topbar/TicTopbar.vue` y los logos en
`public/brand-assets`. Después de modificar el código, repite `start-source` y
recarga el navegador con `Ctrl+F5`. El comando reconstruye la imagen y recrea los
servicios que la usan; los volúmenes de datos se conservan.

Para verificar la imagen en uso:

```sh
docker compose --env-file .env.image -f docker-compose.image.yaml -f docker-compose.source.yaml images
```

Rails y Sidekiq deben mostrar `chatwoot-1980:funcional`.

## Administración

En PowerShell:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\image-stack.ps1 logs
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\image-stack.ps1 stop
```

En Linux/macOS:

```sh
bash ./scripts/image-stack.sh logs
bash ./scripts/image-stack.sh stop
```

`stop` conserva los volúmenes. Para volver a arrancar con el código actual, usa
`start-source`. No uses `down -v` si quieres conservar los datos locales.

## Error `ResourceExhausted: cannot allocate memory`

Si aparece durante `assets:precompile` / `Build with Vite failed`, Docker no
dispone de memoria suficiente para completar la compilación. Esta rama limita
el heap de Node a 3072 MB, omite los mapas de código fuente de producción y el
cálculo del tamaño gzip en el informe de Vite. Ruby, esbuild y el propio Docker
necesitan memoria adicional: el límite de Node no es un límite del consumo total.

En Docker Desktop para Mac, abre **Settings → Resources**, aumenta la memoria
según la RAM disponible del equipo y aplica los cambios. Consulta la
[configuración oficial de Docker Desktop](https://docs.docker.com/desktop/settings-and-maintenance/settings/#resources).
Detén otros contenedores que no necesites durante la compilación.

Actualiza el clon existente y vuelve a intentar; no hace falta clonar de nuevo:

```sh
git pull --ff-only origin release/1980-funcional
bash ./scripts/image-stack.sh start-source
```

En Windows, sustituye la última línea por el comando PowerShell de esta guía.
No es necesario borrar volúmenes ni usar `--no-cache`.

El error `JavaScript heap out of memory` indica específicamente que Node agotó
su heap. Si ocurre y Docker tiene suficiente RAM, puedes aumentar
`CHATWOOT_BUILD_HEAP_MB=4096` en `.env.image` y repetir `start-source`.
Aumentar ese valor sin memoria disponible en Docker puede empeorar el error
`cannot allocate memory`.

Para generar mapas de código fuente en una compilación manual de Vite, establece
`VITE_BUILD_SOURCEMAPS=true` antes de ejecutarla; los mapas son opcionales y no
cambian el aspecto ni las funciones del frontend.
