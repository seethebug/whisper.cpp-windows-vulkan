<#
.SYNOPSIS
  Builds whisper.cpp for Windows x64 with the Vulkan backend (and CPU fallback) and packs whisper-cli
  with its DLLs and licenses into whisper-win-x64-vulkan-<tag>.zip.

.DESCRIPTION
  The source is the official ggml-org/whisper.cpp, unmodified; only build options are chosen here:
    GGML_VULKAN=ON            GPU through Vulkan (Intel, AMD, NVIDIA). Runtime needs only the driver's vulkan-1.dll.
    GGML_BACKEND_DL=ON        backends are DLLs loaded at run time, so a machine without a usable Vulkan
                              driver still runs on the CPU.
    GGML_CPU_ALL_VARIANTS=ON  one CPU DLL per instruction-set level; the best one is picked at run time.
    GGML_NATIVE=OFF           don't tune for the build machine.
    static CRT                no Visual C++ runtime needs to be installed on the user's machine.

  Needs: the Vulkan SDK (VULKAN_SDK set, glslc on PATH), Visual Studio 2022+ with C++, CMake.
  The SDK is needed to build only, never to run.

.PARAMETER Source
  A checkout of ggml-org/whisper.cpp at the tag in pins.json.

.PARAMETER OutDir
  Where the zip is written.

.PARAMETER BuildDir
  A SHORT path. The Vulkan shader generator nests several CMake builds, and a long path breaks the
  260-character limit with "FileTracker : error FTK1011".
#>
param(
  [Parameter(Mandatory)] [string] $Source,
  [Parameter(Mandatory)] [string] $OutDir,
  [string] $BuildDir = 'C:\wvb'
)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$pins = Get-Content (Join-Path $here 'pins.json') -Raw | ConvertFrom-Json
$tag = $pins.whisperCppTag

if (-not $env:VULKAN_SDK -or -not (Test-Path (Join-Path $env:VULKAN_SDK 'Include\vulkan\vulkan.h'))) {
  throw 'VULKAN_SDK is not set to a Vulkan SDK folder.'
}
$env:PATH = "$(Join-Path $env:VULKAN_SDK 'Bin');$env:PATH"

$cmake = (Get-Command cmake -ErrorAction SilentlyContinue).Source
if (-not $cmake) {
  $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
  $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
  $cmake = Join-Path $vs 'Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe'
}
if (-not (Test-Path $cmake)) { throw 'CMake not found.' }

if (Test-Path $BuildDir) { Remove-Item -Recurse -Force $BuildDir }
& $cmake -S $Source -B $BuildDir -A x64 `
  -DCMAKE_BUILD_TYPE=Release `
  -DGGML_VULKAN=ON -DGGML_BACKEND_DL=ON -DGGML_CPU_ALL_VARIANTS=ON -DGGML_NATIVE=OFF `
  -DCMAKE_POLICY_DEFAULT_CMP0091=NEW -DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreaded `
  -DWHISPER_BUILD_TESTS=OFF -DWHISPER_SDL2=OFF
if ($LASTEXITCODE) { throw "cmake configure failed ($LASTEXITCODE)" }
& $cmake --build $BuildDir --config Release -j ([Environment]::ProcessorCount)
if ($LASTEXITCODE) { throw "cmake build failed ($LASTEXITCODE)" }

$bin = Join-Path $BuildDir 'bin\Release'
$name = "whisper-win-x64-vulkan-$tag"
$stage = Join-Path $BuildDir $name
New-Item -ItemType Directory -Force $stage | Out-Null
Copy-Item (Join-Path $bin 'whisper-cli.exe'), (Join-Path $bin 'whisper.dll'), (Join-Path $bin 'ggml*.dll') $stage
Copy-Item (Join-Path $here 'licenses\*') $stage

# A static CRT means no VCRUNTIME140/MSVCP140 imports. Check it, because the cmake policy that enables
# CMAKE_MSVC_RUNTIME_LIBRARY is easy to lose on a whisper.cpp update.
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$dumpbin = if (Test-Path $vswhere) {
  $vs = & $vswhere -latest -products * -property installationPath
  Get-ChildItem (Join-Path $vs 'VC\Tools\MSVC') -Recurse -Filter dumpbin.exe | Where-Object FullName -match 'Hostx64\\x64' | Select-Object -First 1 -ExpandProperty FullName
}
if ($dumpbin) {
  $crt = Get-ChildItem $stage -Include *.exe, *.dll -Recurse | ForEach-Object {
    & $dumpbin /dependents $_.FullName | Select-String -Pattern 'VCRUNTIME|MSVCP' | ForEach-Object { "$($_.Line.Trim()) <- $(Split-Path -Leaf $_.Path)" }
  }
  if ($crt) { throw "Dynamic Visual C++ runtime imports found:`n$($crt -join "`n")" }
} else {
  Write-Warning 'dumpbin not found: the static-CRT check was skipped.'
}

@"
whisper.cpp $tag ($($pins.whisperCppCommit)), official source, unmodified.
Built $(Get-Date -Format 'yyyy-MM-dd') with Vulkan SDK $(Split-Path -Leaf $env:VULKAN_SDK).
Options: GGML_VULKAN=ON GGML_BACKEND_DL=ON GGML_CPU_ALL_VARIANTS=ON GGML_NATIVE=OFF, static CRT.
"@ | Set-Content (Join-Path $stage 'BUILDINFO.txt')

New-Item -ItemType Directory -Force $OutDir | Out-Null
$zip = Join-Path $OutDir "$name.zip"
if (Test-Path $zip) { Remove-Item $zip }
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip
Write-Output $zip
