This directory contains the static archives used by the iOS link step:

- `libSDL3.a`
- `libSDL3_image.a`
- `libSDL3_ttf.a`
- `libSDL3_mixer.a`
- `libogg.a`
- `libopus.a`
- `libopusfile.a`
- `libclang_rt.ios.a`

The iOS CMake target also requires a matching iPhoneOS SDK, Clang and `ldid`.

The demo uses ImGui, and the Odin `shared:imgui` package only ships a Windows
library. The required `libimgui.a` is included here. CMake passes the archives
from this directory to the iOS linker; keep codec dependencies available after
the archives that reference them.
