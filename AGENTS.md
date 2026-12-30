# AGENTS.md - ProjectTemplate repository guide

Structured reference for agents working in this repository. Read this before
editing anything. It describes what the project is, how it builds and runs,
what every file does, and the conventions and traps that matter.

Last analysed: 2026-12-30.

---

## 1. What this project is

ProjectTemplate is an **Odin + SDL3 GPU boilerplate** for Windows (primary)
with cross-compilation support for iOS. It provides a metadata-driven CMake/Ninja
build system, a Slang → shadercross shader pipeline, iOS app packaging, Windows
installer generation, and a minimal graphics demo. Use it as the foundation
for new games, demos, or tools.

The application itself is ProjectTemplate, defined by `project.json`. All
build configuration flows from `project.json` → CMake → `src/cfg.gen.odin`.

---

## 2. Quick start

```powershell
.\build.ps1 -Vet -Stage          # vet/style-checked build, then stage
.\build.ps1 -Mode Release -Stage # optimised build
.\build.ps1 -Stage -Run          # build, stage, launch (Windows only)
.\build.ps1 -Package            # Windows installer (Inno Setup) / iOS IPA
.\build.ps1 -Clean              # remove dist/
.\build.ps1 -Help              # all options
```

Requirements: Odin on `PATH`, CMake >= 3.29, Ninja, `slangc` (Slang SDK) on
`PATH`, PowerShell 7, and on Windows the MSVC build tools/Windows SDK.
Shadercross and `resvg` Windows binaries are vendored in `tools/`.

Build outputs:

| path | contents |
| --- | --- |
| `dist/build/cache/<variant>/generated` | generated data (icons, EULA, platform resources) |
| `dist/build/cmake/<variant>` | CMake/Ninja build tree |
| `dist/build/stage` | staged Windows runtime (exe + assets + DLLs) |
| `dist/packages` | installer or IPA |

Variant naming: `<os>-<mode>[-debug][-vet]`, e.g. `windows-default-vet`.

There is no test suite. Verification is `.\build.ps1 -Vet -Stage` plus a
runtime run whose success is judged by the log/exit code.

---

## 3. Repository map

```
build.ps1              build entry point (CLI over CMake/Ninja)
CMakeLists.txt         top-level build orchestration
project.json           application metadata (single source of truth)
  -> src/cfg.gen.odin  GENERATED compile-time constants - do not edit
README.md              human-facing overview
EULA.txt.in            EULA template, personalised from project.json
.editorconfig          tabs (width 4), CRLF, UTF-8
.gitignore             ignores dist/, data/Generated/, src/cfg.gen.odin, root artifacts

cmake/                 CMake modules and templates
data/Common/           runtime assets shared by all platforms
  AppIcon.svg          icon source
  audio/               demo background music and user-added audio assets
data/Windows/          Windows runtime DLLs (SDL3, mixer, image, ttf, FastNoise)
data/iOS/              iOS assets (entitlements.plist, launch storyboard)
installer/setup.iss    Inno Setup installer script
lib/iOS/               iOS static archives (+ README)
src/                   Odin sources and Slang shaders
tools/                 vendored Windows build tools (shadercross, resvg, DLLs)
dist/                  build output (gitignored, may not exist before a build)
.cache/                local CMake/tool cache
```

---

## 4. Odin source reference (`src/`)

The root package is flat (`package main`); only `camera`, `utils` and `fn2`
(package name `fn`) are separate packages.

### Entry and lifecycle

| file | role |
| --- | --- |
| `main.odin` | Process entry. Sets `utils.ORGANISATION`/`utils.TITLE` from `cfg.gen.odin`, rebuilds `os.args` as cstrings, calls `sdl.RunApp` -> `sdl.EnterAppMainCallbacks(argc, argv, AppInit, AppIterate, AppEvent, AppQuit)`. |
| `app.odin` | `AppContext` (window, graphics, input, timing), `app_init`, `app_event`, `app_iterate`, `app_quit`, `app_request_quit`. Loads `settings.ini` and applies window size/fullscreen/vsync/driver preferences. |
| `driver.odin` | Enumerates SDL GPU drivers and selects supported Vulkan, Direct3D 12, or Metal backends using a platform priority or saved choice. |
| `graphics.odin` | Owns the minimal GPU clear pass and renderer lifecycle. |
| `audio.odin` | SDL3_mixer music/SFX playback, cached effects, smoothed gain updates, and cleanup on Windows and iOS. |
| `shaders.odin` | Shader asset loading and pipeline creation driven by shadercross reflection JSON. |
| `settings.odin` | Settings system: `load_settings()` / `save_settings()` for `settings.ini` (video, graphics, audio) at the OS preference path. |

### CPU utilities

| file | role |
| --- | --- |
| `utils/utils.odin` | Package `utils`. Asset/pref path resolution, `load_asset`, `load_image`, `create_gpu`, `rgb` helpers. |
| `cfg.gen.odin` | GENERATED from `project.json` by CMake. Never edit by hand. |

---

## 5. Shader reference (`src/shaders/`)

Slang include resolution: every directory under `src/shaders` is passed to
`slangc` as `-I`, so both relative imports and bare includes work.

| file | stage / role |
| --- | --- |
| `buffers.slang` | Shared GPU struct declarations (empty by default; add your own GPU-facing structures here). |
| `graphics/present/vertex.slang` | Fullscreen triangle vertex shader for tone-mapped presentation. |
| `graphics/present/fragment.slang` | ACES tone mapping and linear→sRGB output. |
| `vfx/vs.slang` | Full-screen triangle vertex shader include. |
| `vfx/io.slang` | VS/FS input/output struct aliases. |
| `vfx/linear.slang` | Linear → sRGB conversion. |
| `vfx/aces.slang` | ACES-fitted tonemapping. |

SDL GPU binding convention: vertex resources use set 0 and vertex uniforms use set 1; fragment samplers/storage use set 2 and fragment uniforms use set 3. SDL `first_slot`/uniform `slot_index` is the binding slot, not the descriptor set number. Vertex and index fetch use 4-byte scalar components; all GPU-facing Odin layouts have compile-time size assertions.

A shader directory or source stem ending in `_` is **disabled** and skipped.

---

## 6. Build system (`cmake/`)

`build.ps1` -> `cmake -S . -B dist/build/cmake/<variant> -G Ninja` with
`TARGET_OS`, `BUILD_MODE`, `BUILD_VET`, `BUILD_DEBUG`, `BUILD_VARIANT` ->
`cmake --build` -> optional `stage` target -> optional packaging.

| module | role |
| --- | --- |
| `ProjectMetadata.cmake` | Reads and validates `project.json`; generates `src/cfg.gen.odin`, `EULA.txt`, and (Windows) installer defines. |
| `Odin.cmake` | Maps `BUILD_MODE` to Odin optimisation flags; assembles `odin build src` args. |
| `Assets.cmake` | Procedural assets: icon variants from `AppIcon.svg`, generated files. |
| `Shaders.cmake` | Discovers graphics Slang entrypoints; compiles via slangc → shadercross (.spv/.json/.msl/.dxil). |
| `PruneStaleShaders.cmake` | Deletes generated shader products whose source was removed or disabled. |
| `Windows.cmake` | Windows Odin executable build, `.rc` resource compilation, link. |
| `iOS.cmake` | iOS arm64 object build, Xcode link into `.app`, `Info.plist`, `ldid` signing, entitlements. |
| `Stage.cmake` | Declares the `stage` target: copy executable + assets + generated files. |
| `StageWindows.cmake` / `StageIOS.cmake` | Platform staging scripts. |
| `GenerateWindowsIco.ps1` / `GenerateIOSIcons.cmake` | Icon generation from SVG (resvg). |
| `PrettyJson.ps1` | Pretty-prints shadercross reflection JSON. |
| `templates/` | `cfg.odin.in`, `windows.rc.in`, `windows.manifest.in`, `ios-Info.plist.in`, `installer-defines.iss.in`. |

Conventions:

- Shader products are generated beneath `dist/build/cache/<variant>/generated/data/shaders` and staged with runtime assets.
- `data/Common/audio` is staged wholesale. The demo loops `demo-background.ogg`; preload short SFX with `audio_preload_sfx()` before playback, then use `audio_play_sfx()`. Gain smoothing is updated in the app frame loop.
- `data/Common` is staged wholesale (minus `.gitkeep`/`README.md`/`AppIcon.svg`).
- `src/cfg.gen.odin` is generated at configure time; it is gitignored.
- iOS links static archives from `lib/iOS/`.

---

## 7. Data and ABI contracts

If you add shared GPU structs to `buffers.slang`, they must match exactly
(`#align(16)` in Odin, mirrored in `buffers.slang`, with a comment pointing at
the other side). Changing one requires changing the other and rebuilding shaders
(`.\build.ps1 -Vet -Stage`).

---

## 8. Conventions

- **Style**: tabs, 4-wide, CRLF, UTF-8 (`.editorconfig`). Odin vet style is
  enforced with `-Vet` (`-vet -vet-tabs -strict-style`).
- **Package layout**: flat `package main` in `src/`; subpackages only for
  `camera`, `utils`, and `fn2` (`package fn`).
- **Struct mirroring**: shared Odin/Slang structs use `#align(16)` and exact
  field order/padding.
- **Logging**: `sdl.Log` / `sdl.LogError(c.int(sdl.LogCategory.CUSTOM), ...)`.
- **Memory**: the temp allocator is freed at the end of every frame; long
  lived data uses `context.allocator` and is explicitly freed.
- **Odin keywords as identifiers**: `matrix`, `context`, `type`, `map` are
  reserved; do not use them as variable names.
- **SDL file APIs**: `SDL_GlobDirectory` returns an SDL-owned, NULL-terminated
  array of file names (free with `sdl.free`); join with the base path.
- **Shader naming**: graphics entrypoints are `graphics/<name>/vertex.slang`
  and `fragment.slang`; compute entrypoints anywhere under `compute/`;
  include-only helpers live in `vfx/`. Entry point is always `main`.
- **Platform**: `-Run` is rejected for iOS.

---

## 9. Agent checklist

1. Read this file and the relevant source file before editing.
2. Do not edit generated files: `src/cfg.gen.odin` or anything under `dist/`.
3. Changing a GPU struct requires changing both the Odin and Slang sides,
   then rebuilding shaders (`.\build.ps1 -Vet -Stage`).
4. New shader? Put it under `src/shaders/...` with an explicit binding
   convention; the build compiles every entrypoint automatically.
5. New asset? `data/Common/` is staged wholesale; platform-specific files go
   in `data/Windows/` or `data/iOS/`.
6. Verify with `.\build.ps1 -Vet -Stage`. For runtime checks rely on logs and
   exit codes, not on screenshots of the window.
7. To capture a `screenshot.webp` for the README, first stage the build
   (`.\build.ps1 -OS Windows -Mode Release -Vet -Stage`), then run
   `.\build.ps1 -CaptureScreenshot`. This flag is exclusive and requires
   ffmpeg on `PATH`. The app launches, waits 5 seconds, captures the window,
   and converts the result to WebP.
8. Settings live in `src/settings.odin`. `load_settings()` reads `settings.ini`
   from the OS preference path (falls back to defaults if missing). Changes are
   saved immediately. Window size, fullscreen, borderless, VSync, frame cap,
   GPU driver preference, and audio values are persisted here. GPU driver
   changes take effect after restart.
