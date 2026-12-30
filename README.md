# ProjectTemplate

A boilerplate project written in Odin. Cross-platform CMake/Ninja build with Slang shader pipeline for Windows and iOS. By SOBMAN.

## What it is

ProjectTemplate is a reusable Odin + SDL3 GPU boilerplate for starting new projects. It provides a metadata-driven CMake/Ninja build system, a Slang → shadercross shader pipeline, iOS cross-compilation, Windows installer packaging, and a minimal graphics demo. Use it as the foundation for games, demos, or tools.

## What it does

- Builds for Windows (native executable) and iOS (app bundle) from a single `project.json`
- Compiles Slang shaders to SPIR-V, DXIL, MSL, and reflection JSON via shadercross
- Generates app icons from SVG, EULA, Windows resources, and installer defines at build time
- Stages runtime assets and DLLs next to the executable
- Packages Windows installers (Inno Setup) or iOS IPAs
- Includes a minimal window with ImGui debug UI
- Includes looping Ogg background music and reusable music/SFX playback helpers

## How it works

The project is written in Odin and uses SDL3 for windowing, input, and audio, with SDL3_GPU for cross-platform graphics. Build configuration lives in `project.json` (name, slug, executable, identifier, version, website, copyright) and is compiled into generated Odin config (`src/cfg.gen.odin`) at build time. The build is driven by CMake + Ninja through `build.ps1`, which targets Windows or iOS, generates assets (app icon, EULA, installer defines), compiles shaders, and can package the result as a Windows installer or iOS IPA. Shader sources live under `src/shaders/` and are automatically discovered and compiled.

## Build

Requires Odin, CMake 3.29+, Ninja, Slang SDK (`slangc`), and PowerShell. For iOS, also clang, ldid, and the iPhoneOS SDK (`IOS_SDK_ROOT`). Vendored tools (`shadercross`, `resvg`) live in `tools/`.

```pwsh
./build.ps1
```

Targets: `Windows`, `iOS`. Build modes: `Default`, `Release`, `Smol`, `Production`.

```pwsh
./build.ps1 -OS Windows -Mode Release
./build.ps1 -OS iOS -Mode Release -Package
./build.ps1 -OS Windows -Mode Default -Run
./build.ps1 -Clean -OS Windows -Mode Release -Stage -Package
```

Flags: `-OS`, `-Mode`, `-Vet`, `-Debug`, `-Clean`, `-Stage`, `-Run`, `-Package`, `-Help`, `-CaptureScreenshot`.

`-Run` is not supported for `-OS iOS`. On Windows, `-Run` builds and stages
the app, then runs it in the current console until the app exits. Output is
shown as the process writes it.

`-CaptureScreenshot` is exclusive and cannot be combined with any other flag. It launches the staged Windows app, waits 5 seconds for the first frame to render, captures the window as a PNG, converts it to WebP with ffmpeg, and saves `screenshot.webp` in the project root. Requires a prior `-Stage` build and ffmpeg on `PATH`.

```pwsh
.\build.ps1 -OS Windows -Mode Release -Vet -Stage
.\build.ps1 -CaptureScreenshot
```

Build outputs:

- `dist/build/cache/<variant>/generated` — generated data (icons, EULA, platform resources)
- `dist/build/cmake/<variant>` — CMake/Ninja build tree
- `dist/build/stage` — staged Windows runtime (exe + assets + DLLs)
- `dist/packages` — installer or IPA output

Variant naming: `<os>-<mode>[-debug][-vet]`, e.g. `windows-default-vet`.

## Project metadata

`project.json` is the single source of truth. CMake validates it and generates `src/cfg.gen.odin`, the Windows manifest/resource script, the personalised EULA, and Inno Setup installer defines.

## Settings

User settings are stored in `settings.ini` at the OS preference path
(e.g. `%APPDATA%\SOBMAN\ProjectTemplate\settings.ini` on Windows). Missing
keys fall back to built-in defaults. The file is written when settings change.

```ini
[video]
width = 1280
height = 720
fullscreen = false
borderless = false
vsync = false
fps_cap = 0

[graphics]
driver =

[audio]
master_volume = 1.00
music_volume = 1.00
sfx_volume = 1.00
```

Window size, fullscreen, borderless, VSync, frame cap, and audio values are
saved as changes are made. Window options, frame pacing, and audio gain changes
apply immediately. ImGui stores its `config.ini` beside `settings.ini` at the
same OS preference path.
The GPU menu lists detected Vulkan, Direct3D 12, and Metal drivers plus Auto;
changing the GPU driver takes effect after restarting the app.

## Shaders

Sources live under `src/shaders/`:

```
graphics/present/                tone-mapped present pass
vfx/*.slang                      shared post-processing helpers
buffers.slang                    shared GPU struct declarations
```

For every entrypoint the build produces `.spv` (SPIR-V), `.json` (reflection), `.msl` (Metal), and `.dxil` (DXIL) products. Shader products are generated under `dist/build/cache/<variant>/generated/data/shaders` and copied into the staged app. The source asset tree remains free of generated shader outputs.

## Audio

The demo streams `data/Common/audio/demo-background.ogg` through SDL3_mixer
and fades it in. Call `audio_preload_sfx(app, path)` during a loading step,
then `audio_play_sfx(app, path)` to play a cached short effect on a reusable
track pool. Master, music, and SFX gains are smoothed over time and saved with
the other preferences. Add your own audio files under `data/Common/audio/`.
Windows uses the SDL3 DLLs in `data/Windows`; iOS links SDL3_mixer and its
codec archives from `lib/iOS`.

## Layout

```
build.ps1              build entry point (CLI over CMake/Ninja)
CMakeLists.txt         build orchestration
project.json           application metadata (single source of truth)
cmake/                 CMake modules and templates
data/Common            shared runtime assets and the source app icon
data/Windows           Windows runtime DLLs
data/iOS               iOS runtime assets (entitlements, launch screen)
installer/             Inno Setup installer script
lib/iOS                iOS static archives
src/                   Odin sources and Slang shader sources
tools/                 vendored build tools (shadercross, resvg, DLLs)
```

Compiled shader products are generated under `dist/build/cache/<variant>/`
and copied into the staged app; they are not stored in `data/Common`.

## License

See `EULA.txt.in` (EULA is generated at build time). ProjectTemplate is provided by SOBMAN.
