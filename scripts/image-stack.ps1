param(
  [ValidateSet('build', 'start-source', 'start', 'pull', 'stop', 'restart', 'status', 'logs')]
  [string]$Action = 'start'
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$composeFile = Join-Path $projectRoot 'docker-compose.image.yaml'
$envFile = Join-Path $projectRoot '.env.image'
$envExample = Join-Path $projectRoot '.env.image.example'

function New-RandomHex([int]$byteLength) {
  $bytes = New-Object byte[] $byteLength
  $generator = [System.Security.Cryptography.RandomNumberGenerator]::Create()
  try {
    $generator.GetBytes($bytes)
  } finally {
    $generator.Dispose()
  }
  return -join ($bytes | ForEach-Object { $_.ToString('x2') })
}

function Initialize-Environment {
  if (Test-Path $envFile) {
    return
  }

  $content = Get-Content -Raw $envExample
  $content = $content.Replace('CHANGE_ME_SECRET_KEY_BASE', (New-RandomHex 64))
  $content = $content.Replace('CHANGE_ME_ENCRYPTION_PRIMARY_KEY', (New-RandomHex 32))
  $content = $content.Replace('CHANGE_ME_ENCRYPTION_DETERMINISTIC_KEY', (New-RandomHex 32))
  $content = $content.Replace('CHANGE_ME_ENCRYPTION_SALT', (New-RandomHex 32))
  $content = $content.Replace('CHANGE_ME_POSTGRES_PASSWORD', (New-RandomHex 24))
  $content = $content.Replace('CHANGE_ME_REDIS_PASSWORD', (New-RandomHex 24))
  Set-Content -Path $envFile -Value $content -Encoding utf8
  Write-Host 'Se creo .env.image con secretos unicos para esta instalacion.' -ForegroundColor Green
}

function Get-ConfiguredPort {
  if ($env:CHATWOOT_PORT) {
    return $env:CHATWOOT_PORT
  }

  $portLine = Get-Content $envFile | Where-Object { $_ -match '^CHATWOOT_PORT=' } | Select-Object -First 1
  if ($portLine) {
    return ($portLine -split '=', 2)[1].Trim().Trim('"').Trim("'")
  }

  return '3000'
}

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
  throw 'Docker no está instalado o no está disponible en PATH.'
}

docker info *> $null
if ($LASTEXITCODE -ne 0) {
  throw 'Docker Desktop no está iniciado.'
}

Initialize-Environment
$compose = @('compose', '--env-file', $envFile, '-f', $composeFile)
$fromSource = $Action -in @('build', 'start-source')
if ($fromSource) {
  $sourceCommit = & git -C $projectRoot rev-parse HEAD
  if ($LASTEXITCODE -ne 0) { throw 'Ejecuta este comando desde un clon Git de release/1980-funcional.' }
  $env:CHATWOOT_SOURCE_COMMIT = $sourceCommit.Trim()
  $compose += @('-f', (Join-Path $projectRoot 'docker-compose.source.yaml'))
}

switch ($Action) {
  'build' {
    & docker @compose build rails
  }
  'pull' {
    & docker @compose pull
  }
  { $_ -in @('start', 'start-source') } {
    if ($fromSource) {
      & docker @compose build rails
      if ($LASTEXITCODE -ne 0) { throw 'No se pudo compilar la imagen funcional.' }
    } else {
      & docker @compose pull
      if ($LASTEXITCODE -ne 0) { throw 'No se pudieron descargar las imágenes.' }
    }

    & docker @compose up -d --wait postgres redis
    if ($LASTEXITCODE -ne 0) { throw 'No se pudieron iniciar PostgreSQL y Redis.' }

    $localOptions = @()
    if ($fromSource) { $localOptions = @('--pull', 'never') }
    & docker @compose run --rm --no-deps @localOptions rails bundle exec rails db:chatwoot_prepare
    if ($LASTEXITCODE -ne 0) { throw 'Falló la preparación de la base de datos.' }

    & docker @compose up -d --no-build @localOptions rails sidekiq
    if ($LASTEXITCODE -ne 0) { throw 'No se pudieron iniciar Rails y Sidekiq.' }

    & docker @compose ps
    $port = Get-ConfiguredPort
    Write-Host "Aplicacion disponible en http://localhost:$port/app/login" -ForegroundColor Cyan
  }
  'stop' {
    & docker @compose down
  }
  'restart' {
    & docker @compose restart rails sidekiq
  }
  'status' {
    & docker @compose ps
  }
  'logs' {
    & docker @compose logs --tail 200 -f rails sidekiq
  }
}
if ($LASTEXITCODE -ne 0) { throw "La accion $Action fallo (exit $LASTEXITCODE)." }
