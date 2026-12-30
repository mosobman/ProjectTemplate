if(NOT ODIN_OUTPUT_KIND STREQUAL "executable")
    message(FATAL_ERROR "Windows.cmake expected ODIN_OUTPUT_KIND=executable")
endif()

set(ODIN_OUTPUT "${CACHE_ROOT}/${APP_EXECUTABLE}${ODIN_OUTPUT_EXTENSION}")
set(ODIN_PDB_OUTPUT "${CACHE_ROOT}/${APP_EXECUTABLE}.pdb")
set(ODIN_OUTPUTS "${ODIN_OUTPUT}")

set(WINDOWS_RESOURCE_ROOT "${GENERATED_INTERNAL_ROOT}/windows")
file(MAKE_DIRECTORY "${WINDOWS_RESOURCE_ROOT}")
set(WINDOWS_MANIFEST_OUTPUT "${WINDOWS_RESOURCE_ROOT}/${APP_SLUG}.manifest")
set(WINDOWS_RESOURCE_OUTPUT "${WINDOWS_RESOURCE_ROOT}/${APP_SLUG}.rc")
set(WINDOWS_ICON_OUTPUT "${GENERATED_DATA_ROOT}/AppIcon.ico")

# RC string paths use Windows separators and quoted resource strings.
string(REPLACE "/" "\\\\" WINDOWS_MANIFEST_OUTPUT_RC "${WINDOWS_MANIFEST_OUTPUT}")
string(REPLACE "/" "\\\\" WINDOWS_ICON_OUTPUT_RC "${WINDOWS_ICON_OUTPUT}")
configure_file(
    "${PROJECT_ROOT}/cmake/templates/windows.manifest.in"
    "${WINDOWS_MANIFEST_OUTPUT}"
    @ONLY
)
configure_file(
    "${PROJECT_ROOT}/cmake/templates/windows.rc.in"
    "${WINDOWS_RESOURCE_OUTPUT}"
    @ONLY
)

set(ODIN_WINDOWS_ARGS "-resource:${WINDOWS_RESOURCE_OUTPUT}")
if(BUILD_DEBUG)
    list(APPEND ODIN_WINDOWS_ARGS "-pdb-name:${ODIN_PDB_OUTPUT}" "-subsystem:console")
    list(APPEND ODIN_OUTPUTS "${ODIN_PDB_OUTPUT}")
else()
    list(APPEND ODIN_WINDOWS_ARGS "-subsystem:windows")
endif()

add_custom_command(
    OUTPUT ${ODIN_OUTPUTS}
    COMMAND "${CMAKE_COMMAND}" -E make_directory "${CACHE_ROOT}"
    COMMAND "${ODIN_EXECUTABLE}"
        ${ODIN_COMMON_ARGS}
        ${ODIN_PLATFORM_ARGS}
        ${ODIN_WINDOWS_ARGS}
        "-out:${ODIN_OUTPUT}"
    DEPENDS
        ${ODIN_DEPENDENCIES}
        "${ODIN_EXECUTABLE}"
        "${WINDOWS_RESOURCE_OUTPUT}"
        "${WINDOWS_MANIFEST_OUTPUT}"
        "${WINDOWS_ICON_OUTPUT}"
        "${PROJECT_ROOT}/cmake/templates/windows.rc.in"
        "${PROJECT_ROOT}/cmake/templates/windows.manifest.in"
    WORKING_DIRECTORY "${PROJECT_ROOT}"
    COMMENT "Compiling ${APP_NAME} Windows executable (${BUILD_MODE})"
    VERBATIM
)

set(ODIN_BUILD_OUTPUTS ${ODIN_OUTPUTS})
set(STAGE_EXECUTABLE "${STAGE_ROOT}/${APP_EXECUTABLE}.exe")
if(BUILD_DEBUG)
    set(STAGE_PDB "${STAGE_ROOT}/${APP_EXECUTABLE}.pdb")
endif()
