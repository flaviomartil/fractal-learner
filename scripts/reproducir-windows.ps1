# Reproduce la trayectoria publica de ATHENA en Windows x86_64 con el toolchain MSVC.
# Requiere rustc 1.97.1 y ejecutarse desde la raiz del repositorio.
# Uso: powershell -ExecutionPolicy Bypass -File scripts/reproducir-windows.ps1

$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$out = Join-Path $root "reportes/windows-x86_64-pc-windows-msvc"
New-Item -ItemType Directory -Force -Path $out | Out-Null

$rustupShow = (& rustup show 2>&1) -join "`n"
$rustcVersion = (& rustc --version 2>&1) -join "`n"
$cargoVersion = (& cargo --version 2>&1) -join "`n"
$windows = (& powershell -NoProfile -Command "(Get-CimInstance Win32_OperatingSystem).Caption + ' build ' + (Get-CimInstance Win32_OperatingSystem).BuildNumber" 2>&1) -join "`n"
$cpu = (& powershell -NoProfile -Command "(Get-CimInstance Win32_Processor | Select-Object -First 1).Name" 2>&1) -join "`n"

& cargo build --release
if ($LASTEXITCODE -ne 0) { throw "cargo build --release fallo con codigo $LASTEXITCODE" }

$selftest = (& .\target\release\fractal-learner.exe selftest 2>&1) -join "`n"
if ($LASTEXITCODE -ne 0) { throw "selftest fallo con codigo $LASTEXITCODE" }
$version = (& .\target\release\fractal-learner.exe --version 2>&1) -join "`n"
$corpus = Join-Path $root "data/dominio-publico.txt"
$corpusHash = (Get-FileHash -Algorithm SHA256 $corpus).Hash.ToLower()
$corpusEsperado = "82c8ae3da93f181d6be278d3aea7414d645f5141fdf471eb1bb3352a2242daa0"
if ($corpusHash -ne $corpusEsperado) { throw "el corpus no tiene el SHA-256 esperado: $corpusHash (posible conversion CRLF)" }
$ref = Join-Path $root "referencia-dominio-publico/athena/trayectoria.tsv"
$refHash = (Get-FileHash -Algorithm SHA256 $ref).Hash.ToLower()

foreach ($threads in @(1, 4)) {
    $dst = Join-Path $root "runs/athena-t$threads"
    if (Test-Path $dst) { Remove-Item -Recurse -Force $dst }

    $trainLog = (& .\target\release\fractal-learner.exe train --preset athena `
        --corpus data/dominio-publico.txt --holdout 30000 --eval-batches 2 `
        --steps 30 --threads $threads --out $dst 2>&1) -join "`n"
    if ($LASTEXITCODE -ne 0) { throw "train --threads $threads fallo con codigo $LASTEXITCODE" }

    $tr = Join-Path $dst "trayectoria.tsv"
    $co = Join-Path $dst "compromiso.txt"
    $trHash = (Get-FileHash -Algorithm SHA256 $tr).Hash.ToLower()
    $coHash = (Get-FileHash -Algorithm SHA256 $co).Hash.ToLower()
    $coincide = if ($trHash -eq $refHash) { "SI, identica byte a byte a referencia-dominio-publico/athena/trayectoria.tsv" } else { "NO, difiere de la referencia" }

    $report = @"
Reporte de re-ejecucion: Windows x86_64-pc-windows-msvc
========================================================
SO: $windows
CPU: $cpu
Herramientas:
$rustupShow
$rustcVersion
$cargoVersion
$version

Prueba de humo del entorno numerico (selftest):
$selftest

Comando:
cargo build --release
.\target\release\fractal-learner.exe train --preset athena --corpus data/dominio-publico.txt --holdout 30000 --eval-batches 2 --steps 30 --threads $threads --out runs/athena-t$threads

SHA256 de la salida (Get-FileHash -Algorithm SHA256):
$trHash  $tr
$coHash  $co

Corpus:
$corpusHash  $corpus (esperado, sin conversion CRLF)

Referencia:
$refHash  $ref

Coincidencia de trayectoria.tsv: $coincide

Salida de train:
$trainLog
"@
    $reportPath = Join-Path $out "reporte-threads-$threads.txt"
    Set-Content -Path $reportPath -Value $report -Encoding utf8
    Write-Output "reporte escrito en $reportPath"
}
