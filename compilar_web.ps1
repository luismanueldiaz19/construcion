# Comando para ejecutar la compilacion:
# powershell -ExecutionPolicy Bypass -File .\compilar_web.ps1

$ErrorActionPreference = "Stop"
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

Write-Host "====================================================" -ForegroundColor Cyan
Write-Host "  Compilacion Flutter Web -> Laravel (Produccion)" -ForegroundColor Cyan
Write-Host "====================================================" -ForegroundColor Cyan

# Rutas principales
$frontendDir   = Join-Path $PSScriptRoot "frontend"
$constantsPath = Join-Path $frontendDir "lib\core\constants.dart"
$buildWebDir   = Join-Path $frontendDir "build\web"
$publicDir     = Join-Path $PSScriptRoot "backend\public"
$bladeViewPath = Join-Path $PSScriptRoot "backend\resources\views\app.blade.php"

# ------------------------------------------------------------------
# 1. Configurar constants.dart: comentar host local y activar produccion
# ------------------------------------------------------------------
Write-Host "`n[1/5] Verificando host en frontend\lib\core\constants.dart..." -ForegroundColor Yellow

if (-not (Test-Path $constantsPath)) {
    Write-Host "Error: No se encontro $constantsPath" -ForegroundColor Red
    exit 1
}

$lines = [System.IO.File]::ReadAllLines($constantsPath, [System.Text.Encoding]::UTF8)
$updatedLines = New-Object System.Collections.Generic.List[string]
$prodHostActivated = $false
$localHostCommented = $false
$activeProdHostValue = $null

foreach ($line in $lines) {
    # Detecta definicion de host local (127.0.0.1 o localhost)
    if ($line -match '^\s*(//\s*)?(const|final)?\s*(String\s+)?host\s*=\s*["'']https?://(127\.0\.0\.1|localhost)(:\d+)?["'']\s*;') {
        if ($line -notmatch '^\s*//') {
            $updatedLines.Add("// " + $line.TrimStart())
            $localHostCommented = $true
        } else {
            $updatedLines.Add($line)
        }
        continue
    }

    # Detecta definicion de host de produccion (http/https que NO es localhost ni 127.0.0.1)
    if ($line -match '^\s*(//\s*)?((const|final)?\s*(String\s+)?host\s*=\s*["''](https?://[^"'']+)["'']\s*;.*)$') {
        $declaration = $Matches[2]
        $urlValue    = $Matches[5]

        if ($urlValue -notmatch '^https?://(127\.0\.0\.1|localhost)(:\d+)?$') {
            if ($line -match '^\s*//') {
                $updatedLines.Add($declaration)
                $prodHostActivated = $true
            } else {
                $updatedLines.Add($line)
            }
            $activeProdHostValue = $urlValue
            continue
        }
    }

    $updatedLines.Add($line)
}

# Validacion de seguridad: garantizar exactamente 1 host activo y que sea de produccion
$activeHostLines = @($updatedLines | Where-Object {
    $_ -match '^\s*(const|final)?\s*(String\s+)?host\s*=' -and $_ -notmatch '^\s*//'
})

if ($activeHostLines.Count -ne 1 -or [string]::IsNullOrWhiteSpace($activeProdHostValue)) {
    Write-Host "Error: No se pudo validar un unico host de produccion activo en constants.dart." -ForegroundColor Red
    Write-Host "Revisa manualmente: $constantsPath" -ForegroundColor Red
    exit 1
}

$newConstantsContent = [string]::Join("`r`n", $updatedLines) + "`r`n"
[System.IO.File]::WriteAllText($constantsPath, $newConstantsContent, $utf8NoBom)

if ($localHostCommented -or $prodHostActivated) {
    Write-Host "  -> constants.dart actualizado: host local comentado y produccion activado ($activeProdHostValue)." -ForegroundColor Green
} else {
    Write-Host "  -> Host de produccion ya estaba activo ($activeProdHostValue)." -ForegroundColor Green
}

# ------------------------------------------------------------------
# 2. Flutter clean, flutter pub get y flutter build web --release
# ------------------------------------------------------------------
Push-Location $frontendDir
try {
    Write-Host "`n[2/5] Ejecutando flutter clean..." -ForegroundColor Yellow
    flutter clean
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Advertencia al ejecutar flutter clean (codigo $LASTEXITCODE), limpiando build\web manualmente..." -ForegroundColor DarkYellow
    }
    if (Test-Path $buildWebDir) {
        Remove-Item -Path $buildWebDir -Recurse -Force
    }

    Write-Host "`n[3/5] Ejecutando flutter pub get..." -ForegroundColor Yellow
    flutter pub get
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Error al obtener dependencias de Flutter." -ForegroundColor Red
        exit 1
    }

    Write-Host "`n[4/5] Compilando Flutter Web en modo Release..." -ForegroundColor Cyan
    flutter build web --release
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Error en la compilacion de Flutter Web." -ForegroundColor Red
        exit 1
    }
} finally {
    Pop-Location
}

if (-not (Test-Path (Join-Path $buildWebDir "index.html"))) {
    Write-Host "Error: No se encontro la compilacion en $buildWebDir." -ForegroundColor Red
    exit 1
}

# ------------------------------------------------------------------
# 3. Limpiar archivos viejos de Flutter Web en backend/public
#    (preservando index.php, .htaccess, robots.txt, storage, logo_ledhouse.png, favicon.ico)
# ------------------------------------------------------------------
Write-Host "`n[5/5] Limpiando archivos anteriores de Flutter Web en backend\public y copiando nuevos..." -ForegroundColor Cyan

if (-not (Test-Path $publicDir)) {
    New-Item -ItemType Directory -Path $publicDir -Force | Out-Null
}

$foldersToClean = @("assets", "canvaskit", "icons", "images")
foreach ($folder in $foldersToClean) {
    $targetFolder = Join-Path $publicDir $folder
    if (Test-Path $targetFolder) {
        Remove-Item -Path $targetFolder -Recurse -Force
    }
}

$filePatternsToClean = @(
    ".last_build_id",
    "favicon.png",
    "flutter.js",
    "flutter_bootstrap.js",
    "flutter_service_worker.js",
    "index.html",
    "main.dart.js",
    "main.dart.js.map",
    "main.dart.js_*.part.js",
    "main.dart.mjs",
    "main.dart.wasm",
    "manifest.json",
    "version.json",
    "skwasm.*"
)

foreach ($pattern in $filePatternsToClean) {
    $matchesToDelete = Get-ChildItem -Path $publicDir -Filter $pattern -File -Force -ErrorAction SilentlyContinue
    foreach ($file in $matchesToDelete) {
        Remove-Item -Path $file.FullName -Force
    }
}

# Copiar los archivos nuevos generados en build/web a backend/public
Copy-Item -Path "$buildWebDir\*" -Destination $publicDir -Recurse -Force

# Actualizar backend/resources/views/app.blade.php con base href dinamico de Laravel
$sourceIndexHtml = Join-Path $buildWebDir "index.html"
if (Test-Path $sourceIndexHtml) {
    $htmlContent = [System.IO.File]::ReadAllText($sourceIndexHtml, [System.Text.Encoding]::UTF8)
    $htmlContent = [regex]::Replace($htmlContent, '<base\s+href=["'']/["'']\s*/?>', '<base href="{{ asset(''/'') }}">')
    [System.IO.File]::WriteAllText($bladeViewPath, $htmlContent, $utf8NoBom)
    Write-Host "  -> app.blade.php actualizado con el nuevo index.html." -ForegroundColor Green
}

# Eliminar index.html de backend/public para que Laravel maneje las rutas
$publicIndexHtml = Join-Path $publicDir "index.html"
if (Test-Path $publicIndexHtml) {
    Remove-Item -Path $publicIndexHtml -Force
}

Write-Host "`n====================================================" -ForegroundColor Green
Write-Host "  Proceso completado con exito!" -ForegroundColor Green
Write-Host "  Host activo : $activeProdHostValue" -ForegroundColor Green
Write-Host "  Destino web : $publicDir" -ForegroundColor Green
Write-Host "  Listo para hacer git add, commit y push." -ForegroundColor Green
Write-Host "====================================================" -ForegroundColor Green
