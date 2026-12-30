find_program(ODIN_EXECUTABLE NAMES odin odin.exe REQUIRED)

if(BUILD_MODE STREQUAL "Default")
    set(ODIN_OPTIMIZATION "-o:minimal")
elseif(BUILD_MODE STREQUAL "Release")
    set(ODIN_OPTIMIZATION "-o:speed")
elseif(BUILD_MODE STREQUAL "Smol")
    set(ODIN_OPTIMIZATION "-o:size")
elseif(BUILD_MODE STREQUAL "Production")
    set(ODIN_OPTIMIZATION "-o:aggressive")
endif()

set(ODIN_COMMON_ARGS
    build
    "${PROJECT_ROOT}/src"
    "${ODIN_OPTIMIZATION}"
    "-error-pos-style:unix"
)

if(BUILD_DEBUG)
    list(APPEND ODIN_COMMON_ARGS "-debug")
endif()
if(BUILD_VET)
    list(APPEND ODIN_COMMON_ARGS
        "-vet"
        "-vet-tabs"
        "-strict-style"
    )
endif()

file(GLOB_RECURSE ODIN_DEPENDENCIES
    LIST_DIRECTORIES FALSE
    CONFIGURE_DEPENDS
    "${PROJECT_ROOT}/src/*.odin"
)
