# Iniciar 19 80 Tic Cloud desde la imagen Docker

> **Para trabajar sobre nuestra versión funcional y ver cambios de código, usa
> [DESARROLLO_1980.md](DESARROLLO_1980.md) y la acción `start-source`.**
> Esta página describe la descarga de una imagen publicada previamente; ese
> flujo no incorpora cambios realizados en el repositorio local.

Este método no compila el repositorio. Descarga la imagen publicada y crea una
instalación local independiente con Rails, Sidekiq, PostgreSQL y Redis.

## Requisitos

- Docker Desktop con Docker Compose v2.
- Puertos `3000` libres.
- En Windows, PowerShell 5.1 o superior.
- La imagen actual es `linux/amd64`. En Apple Silicon Docker usará emulación.

Si el repositorio de Docker Hub es privado, primero ejecuta `docker login`.

## Windows: arranque automático

Desde la carpeta que contiene estos archivos:

```powershell
cd "C:\ruta\al\proyecto\chatwoot"
powershell -ExecutionPolicy Bypass -File .\scripts\image-stack.ps1 start
```

El script realiza estas operaciones:

1. Crea `.env.image` con secretos únicos si todavía no existe.
2. Descarga `anhujuju/chatwoot-1980:webrtc-v116`.
3. Inicia PostgreSQL y Redis.
4. Prepara o migra la base de datos.
5. Inicia Rails y Sidekiq.

Abre `http://localhost:3000/app/login`. Como es una base nueva, crea la primera
cuenta y luego cambia `ENABLE_ACCOUNT_SIGNUP=false` en `.env.image`.

## Comandos de administración

```powershell
# Descargar una imagen actualizada
powershell -ExecutionPolicy Bypass -File .\scripts\image-stack.ps1 pull

# Ver estado
powershell -ExecutionPolicy Bypass -File .\scripts\image-stack.ps1 status

# Ver logs
powershell -ExecutionPolicy Bypass -File .\scripts\image-stack.ps1 logs

# Reiniciar aplicación y workers
powershell -ExecutionPolicy Bypass -File .\scripts\image-stack.ps1 restart

# Detener sin borrar datos
powershell -ExecutionPolicy Bypass -File .\scripts\image-stack.ps1 stop
```

No uses `docker compose down -v`: `-v` elimina PostgreSQL, Redis y los archivos
adjuntos de esa instalación.

## macOS o Linux: arranque automático

Desde la carpeta descomprimida ejecuta:

```bash
bash ./scripts/image-stack.sh start
```

El script genera `.env.image`, descarga las imágenes, prepara la base de datos e
inicia todos los servicios. Después abre `http://localhost:3000/app/login`.

Los comandos de administración son:

```bash
bash ./scripts/image-stack.sh pull
bash ./scripts/image-stack.sh status
bash ./scripts/image-stack.sh logs
bash ./scripts/image-stack.sh restart
bash ./scripts/image-stack.sh stop
```

## Arranque manual en Windows, Linux o macOS

Primero copia `.env.image.example` como `.env.image` y reemplaza todos los
valores `CHANGE_ME_*` por cadenas aleatorias. Después ejecuta:

```bash
docker compose --env-file .env.image -f docker-compose.image.yaml pull
docker compose --env-file .env.image -f docker-compose.image.yaml up -d postgres redis
docker compose --env-file .env.image -f docker-compose.image.yaml run --rm rails bundle exec rails db:chatwoot_prepare
docker compose --env-file .env.image -f docker-compose.image.yaml up -d rails sidekiq
docker compose --env-file .env.image -f docker-compose.image.yaml ps
```

Para detener sin eliminar datos:

```bash
docker compose --env-file .env.image -f docker-compose.image.yaml down
```

## Otro puerto

Si el puerto `3000` está ocupado, cambia ambos valores en `.env.image`:

```dotenv
CHATWOOT_PORT=3001
FRONTEND_URL=http://localhost:3001
```

## Actualizar la imagen

Después de que se publique una nueva versión del mismo tag:

```bash
docker compose --env-file .env.image -f docker-compose.image.yaml pull
docker compose --env-file .env.image -f docker-compose.image.yaml run --rm rails bundle exec rails db:chatwoot_prepare
docker compose --env-file .env.image -f docker-compose.image.yaml up -d --force-recreate rails sidekiq
```

Los datos permanecen en los volúmenes `postgres_data`, `redis_data` y
`storage_data`; no están dentro de la imagen Docker.
