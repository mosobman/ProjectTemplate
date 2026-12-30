This directory contains the Windows shadercross and resvg tools and the
runtime DLLs needed by shadercross.

Install the Slang SDK separately and make `slangc` available on `PATH`. CMake
compiles `.slang` sources to SPIR-V, then shadercross generates reflection
JSON, MSL, and DXIL files.
