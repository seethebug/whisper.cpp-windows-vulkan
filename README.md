# whisper.cpp for Windows x64 with Vulkan

Prebuilt [whisper.cpp](https://github.com/ggml-org/whisper.cpp) for Windows x64 with the Vulkan GPU
backend. The official releases have CPU and CUDA builds for Windows, but none with Vulkan, which runs on
Intel, AMD and NVIDIA GPUs alike.

It exists for the optional speech transcription in the
[SeeTheBug](https://seethebug.com) skill for AI coding agents. The skill downloads it, checks every file
against hashes pinned in the skill, and runs it locally. Audio is never uploaded.

## What a release contains

| File | What it is |
|---|---|
| `whisper-win-x64-vulkan-<tag>.zip` | `whisper-cli.exe`, `whisper.dll`, `ggml*.dll`, licenses, `BUILDINFO.txt` |
| `ggml-large-v3-turbo-q5_0.bin` | OpenAI Whisper large-v3-turbo, 5-bit quantized for whisper.cpp. A mirror of the Hugging Face file pinned in `pins.json`. |
| `ggml-silero-v5.1.2.bin` | Silero VAD v5.1.2 for whisper.cpp. A mirror of the Hugging Face file pinned in `pins.json`. |
| `LICENSE-*.txt` | the licenses of the above |
| `SHA256SUMS` | hashes of every file |

## How it is built

[`.github/workflows/release.yml`](.github/workflows/release.yml) builds from the **official, unmodified**
source at the tag and commit pinned in [`pins.json`](pins.json), with [`build.ps1`](build.ps1):

- `GGML_VULKAN=ON`: GPU through Vulkan. Running it needs only the `vulkan-1.dll` that GPU drivers install, no
  SDK and no admin rights.
- `GGML_BACKEND_DL=ON` and `GGML_CPU_ALL_VARIANTS=ON`: without a usable Vulkan driver it runs on the CPU,
  with the best instruction set the CPU supports.
- A static C runtime, so no Visual C++ redistributable is needed.

The workflow checks the source is the pinned tag and the models match their pinned hashes. It
transcribes the whisper.cpp sample with the build, and also with the official Linux build that the skill
uses on Linux.

To reproduce a build locally, install the [Vulkan SDK](https://vulkan.lunarg.com/sdk/home), Visual Studio
2022 or later with C++, and run:

```powershell
git clone https://github.com/ggml-org/whisper.cpp src; git -C src checkout <whisperCppCommit from pins.json>
./build.ps1 -Source src -OutDir out
```

The binaries are not code-signed: they are upstream code we only compiled. Sites that allow only signed
executables (AppLocker, WDAC) block them.

## Licenses

- whisper.cpp and ggml: MIT, Copyright (c) 2023-2026 The ggml authors
- Whisper model weights: MIT, Copyright (c) 2022 OpenAI
- Silero VAD: MIT, Copyright (c) 2020-present Silero Team
- The build scripts in this repository: MIT, see [LICENSE](LICENSE)
