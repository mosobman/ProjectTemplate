if(NOT DEFINED PROJECT_ROOT OR NOT DEFINED PLATFORM_DATA_ROOT OR
   NOT DEFINED APP_BUNDLE_ROOT OR NOT DEFINED STAGE_STAMP OR NOT DEFINED ODIN_OUTPUT OR
   NOT DEFINED GENERATED_DATA_ROOT)
    message(FATAL_ERROR "StageIOS.cmake received incomplete configuration")
endif()

if(NOT EXISTS "${ODIN_OUTPUT}")
    message(FATAL_ERROR "Signed iOS executable does not exist: ${ODIN_OUTPUT}")
endif()
if(NOT IS_DIRECTORY "${PROJECT_ROOT}/data/Common")
    message(FATAL_ERROR "Missing runtime data directory: ${PROJECT_ROOT}/data/Common")
endif()
if(NOT IS_DIRECTORY "${PLATFORM_DATA_ROOT}")
    message(FATAL_ERROR "Missing iOS data directory: ${PLATFORM_DATA_ROOT}")
endif()
if(NOT EXISTS "${GENERATED_DATA_ROOT}/Info.plist")
    message(FATAL_ERROR "Generated Info.plist is missing")
endif()
if(NOT EXISTS "${GENERATED_DATA_ROOT}/EULA.txt")
    message(FATAL_ERROR "Generated EULA is missing: ${GENERATED_DATA_ROOT}/EULA.txt")
endif()

file(REMOVE_RECURSE "${APP_BUNDLE_ROOT}")
file(MAKE_DIRECTORY "${APP_BUNDLE_ROOT}")
file(COPY_FILE "${ODIN_OUTPUT}" "${APP_BUNDLE_ROOT}/${APP_EXECUTABLE}")
file(COPY "${PROJECT_ROOT}/data/Common/" DESTINATION "${APP_BUNDLE_ROOT}"
    PATTERN ".gitkeep" EXCLUDE
    PATTERN "README.md" EXCLUDE
    PATTERN "AppIcon.svg" EXCLUDE
    PATTERN "shader-sources.sha256" EXCLUDE
)

# Copy iOS runtime resources, but do not put the signing entitlements file in
# the installed app bundle.
file(GLOB_RECURSE _ios_runtime_files LIST_DIRECTORIES FALSE
    "${PLATFORM_DATA_ROOT}/*")
foreach(_file IN LISTS _ios_runtime_files)
    if(_file STREQUAL "${IOS_ENTITLEMENTS_FILE}" OR
       _file MATCHES "/(\\.gitkeep|README\\.md)$")
        continue()
    endif()
    file(RELATIVE_PATH _relative "${PLATFORM_DATA_ROOT}" "${_file}")
    get_filename_component(_destination_dir "${APP_BUNDLE_ROOT}/${_relative}" DIRECTORY)
    file(MAKE_DIRECTORY "${_destination_dir}")
    file(COPY_FILE "${_file}" "${APP_BUNDLE_ROOT}/${_relative}")
endforeach()

# Generated iOS icons, Info.plist and application metadata are bundle-root files.
file(COPY "${GENERATED_DATA_ROOT}/" DESTINATION "${APP_BUNDLE_ROOT}")
file(WRITE "${APP_BUNDLE_ROOT}/PkgInfo" "APPL????")
get_filename_component(_stage_stamp_dir "${STAGE_STAMP}" DIRECTORY)
file(MAKE_DIRECTORY "${_stage_stamp_dir}")
file(WRITE "${STAGE_STAMP}" "staged\n")
