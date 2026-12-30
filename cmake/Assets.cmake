find_program(RESVG_EXECUTABLE NAMES resvg.exe resvg
    HINTS "${PROJECT_ROOT}/tools" REQUIRED)

set(APP_ICON_SOURCE "${PROJECT_ROOT}/data/Common/AppIcon.svg")
if(NOT EXISTS "${APP_ICON_SOURCE}")
    message(FATAL_ERROR "Missing application icon source: ${APP_ICON_SOURCE}")
endif()

file(MAKE_DIRECTORY "${GENERATED_DATA_ROOT}")
set(ASSET_OUTPUTS)

# Runtime application icon.
set(APP_ICON_PNG "${GENERATED_DATA_ROOT}/AppIcon.png")
add_custom_command(
    OUTPUT "${APP_ICON_PNG}"
    COMMAND "${CMAKE_COMMAND}" -E make_directory "${GENERATED_DATA_ROOT}"
    COMMAND "${RESVG_EXECUTABLE}" -w 64 -h 64 "${APP_ICON_SOURCE}" "${APP_ICON_PNG}"
    DEPENDS "${APP_ICON_SOURCE}" "${RESVG_EXECUTABLE}"
    WORKING_DIRECTORY "${PROJECT_ROOT}"
    COMMENT "Generating application icon"
    VERBATIM
)
list(APPEND ASSET_OUTPUTS "${APP_ICON_PNG}")

if(TARGET_OS STREQUAL "Windows")
    find_program(POWERSHELL_EXECUTABLE NAMES pwsh powershell powershell.exe REQUIRED)
    set(WINDOWS_ICON_SOURCE_PNG "${GENERATED_INTERNAL_ROOT}/windows/AppIcon256.png")
    set(WINDOWS_ICON_OUTPUT "${GENERATED_DATA_ROOT}/AppIcon.ico")
    add_custom_command(
        OUTPUT "${WINDOWS_ICON_OUTPUT}"
        BYPRODUCTS "${WINDOWS_ICON_SOURCE_PNG}"
        COMMAND "${CMAKE_COMMAND}" -E make_directory "${GENERATED_INTERNAL_ROOT}/windows"
        COMMAND "${RESVG_EXECUTABLE}" -w 256 -h 256 "${APP_ICON_SOURCE}" "${WINDOWS_ICON_SOURCE_PNG}"
        COMMAND "${POWERSHELL_EXECUTABLE}" -NoProfile -ExecutionPolicy Bypass
            -File "${PROJECT_ROOT}/cmake/GenerateWindowsIco.ps1"
            -PngPath "${WINDOWS_ICON_SOURCE_PNG}" -IcoPath "${WINDOWS_ICON_OUTPUT}"
        DEPENDS "${APP_ICON_SOURCE}" "${RESVG_EXECUTABLE}" "${PROJECT_ROOT}/cmake/GenerateWindowsIco.ps1"
        WORKING_DIRECTORY "${PROJECT_ROOT}"
        COMMENT "Generating Windows application icon"
        VERBATIM
    )
    list(APPEND ASSET_OUTPUTS "${WINDOWS_ICON_OUTPUT}")

elseif(TARGET_OS STREQUAL "iOS")
    set(IOS_ICON_SPECS
        "AppIcon20x20.png=20"
        "AppIcon20x20@2x.png=40"
        "AppIcon20x20@3x.png=60"
        "AppIcon29x29.png=29"
        "AppIcon29x29@2x.png=58"
        "AppIcon29x29@3x.png=87"
        "AppIcon40x40.png=40"
        "AppIcon40x40@2x.png=80"
        "AppIcon40x40@3x.png=120"
        "AppIcon60x60@2x.png=120"
        "AppIcon60x60@3x.png=180"
        "AppIcon76x76.png=76"
        "AppIcon76x76@2x.png=152"
        "AppIcon83.5x83.5@2x.png=167"
        "AppIcon1024x1024.png=1024"
    )
    set(IOS_ICON_BASE_NAMES
        AppIcon20x20 AppIcon29x29 AppIcon40x40 AppIcon60x60
        AppIcon76x76 AppIcon83.5x83.5 AppIcon1024x1024
    )
    set(IOS_ICON_OUTPUTS)
    foreach(_spec IN LISTS IOS_ICON_SPECS)
        string(REPLACE "=" ";" _parts "${_spec}")
        list(GET _parts 0 _filename)
        list(APPEND IOS_ICON_OUTPUTS "${GENERATED_DATA_ROOT}/${_filename}")
    endforeach()
    string(JOIN "|" IOS_ICON_SPECS_ARGUMENT ${IOS_ICON_SPECS})
    add_custom_command(
        OUTPUT ${IOS_ICON_OUTPUTS}
        COMMAND "${CMAKE_COMMAND}"
            "-DRESVG_EXECUTABLE=${RESVG_EXECUTABLE}"
            "-DICON_SOURCE=${APP_ICON_SOURCE}"
            "-DICON_OUTPUT_ROOT=${GENERATED_DATA_ROOT}"
            "-DICON_SPECS=${IOS_ICON_SPECS_ARGUMENT}"
            -P "${PROJECT_ROOT}/cmake/GenerateIOSIcons.cmake"
        DEPENDS "${APP_ICON_SOURCE}" "${RESVG_EXECUTABLE}" "${PROJECT_ROOT}/cmake/GenerateIOSIcons.cmake"
        WORKING_DIRECTORY "${PROJECT_ROOT}"
        COMMENT "Generating iOS application icon variants"
        VERBATIM
    )
    list(APPEND ASSET_OUTPUTS ${IOS_ICON_OUTPUTS})
endif()
