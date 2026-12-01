# Membangun runtime LiteRT/TFLite C (tensorflowlite_c.dll) untuk Windows x64
# dari sumber resmi TensorFlow, lalu menyalinnya ke
# windows/blobs/libtensorflowlite_c-win.dll (nama yang dibuka tflite_flutter).
#
# Prasyarat: Visual Studio Build Tools (C++ + CMake), Git, koneksi internet.
# Lama: 20–60 menit (CMake mengunduh abseil, eigen, flatbuffers, XNNPACK, dll.).
#
# Pemakaian (dari root proyek):
#   powershell -ExecutionPolicy Bypass -File tool\build_tflite_windows.ps1
#   powershell -ExecutionPolicy Bypass -File tool\build_tflite_windows.ps1 -Version 2.20.0 -WorkDir C:\tflb
#
# WorkDir harus berpath pendek dan BUKAN di folder %TEMP% (MSBuild menolak
# folder Temp dan path Windows > 260 karakter memutus build).

param(
  [string]$Version = '2.20.0',
  [string]$WorkDir = 'C:\tflb'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$dest = Join-Path $root 'windows\blobs\libtensorflowlite_c-win.dll'

$cmake = (Get-Command cmake -ErrorAction SilentlyContinue).Source
if (-not $cmake) {
  $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
  $vs = & $vswhere -latest -products * -property installationPath
  $cmake = Join-Path $vs 'Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe'
}
if (-not (Test-Path $cmake)) { throw 'cmake tidak ditemukan (pasang komponen "C++ CMake tools" Visual Studio).' }

New-Item -ItemType Directory -Force $WorkDir | Out-Null
$src = Join-Path $WorkDir "tensorflow-$Version"
if (-not (Test-Path "$src\tensorflow\lite\c\CMakeLists.txt")) {
  $tgz = Join-Path $WorkDir "tf-$Version.tar.gz"
  Write-Host "Mengunduh TensorFlow v$Version ..."
  Invoke-WebRequest "https://github.com/tensorflow/tensorflow/archive/refs/tags/v$Version.tar.gz" -OutFile $tgz
  # Satu symlink (.pylintrc) gagal dibuat di Windows; tidak dipakai build.
  tar -xzf $tgz -C $WorkDir 2>$null
}

$build = Join-Path $WorkDir 'b'
& $cmake -S "$src\tensorflow\lite\c" -B $build -A x64 `
  -DCMAKE_BUILD_TYPE=Release -DTFLITE_ENABLE_XNNPACK=ON -DCMAKE_POLICY_VERSION_MINIMUM=3.5
if ($LASTEXITCODE -ne 0) { throw 'cmake configure gagal' }
& $cmake --build $build --config Release -j $env:NUMBER_OF_PROCESSORS
if ($LASTEXITCODE -ne 0) { throw 'cmake build gagal' }

$dll = Get-ChildItem -Recurse -Filter tensorflowlite_c.dll $build | Where-Object { $_.FullName -match '\\Release\\' } | Select-Object -First 1
if (-not $dll) { throw 'tensorflowlite_c.dll tidak ditemukan di hasil build' }
New-Item -ItemType Directory -Force (Split-Path $dest) | Out-Null
Copy-Item $dll.FullName $dest -Force
$hash = (Get-FileHash $dest -Algorithm SHA256).Hash
Write-Host "Selesai: $dest"
Write-Host "SHA256: $hash  (TensorFlow v$Version, tensorflow/lite/c)"
