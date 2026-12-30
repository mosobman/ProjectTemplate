file(GLOB_RECURSE COMMON_ASSET_FILES LIST_DIRECTORIES FALSE
    CONFIGURE_DEPENDS "${PROJECT_ROOT}/data/Common/*")
list(FILTER COMMON_ASSET_FILES EXCLUDE REGEX "/(\\.gitkeep|README\\.md|AppIcon\\.svg|shader-sources\\.sha256)$")

set(STAGE_DEPENDENCIES
    ${ODIN_BUILD_OUTPUTS}
    ${ASSET_OUTPUTS}
    ${COMMON_ASSET_FILES}
)

set(STAGE_SCRIPT_ARGS
    "-DPROJECT_ROOT=${PROJECT_ROOT}"
    "-DODIN_OUTPUT=${ODIN_OUTPUT}"
    "-DGENERATED_DATA_ROOT=${GENERATED_DATA_ROOT}"
    "-DAPP_EXECUTABLE=${APP_EXECUTABLE}"
)

if(PLATFORM_STAGE_KIND STREQUAL "directory")
    file(GLOB_RECURSE PLATFORM_ASSET_FILES LIST_DIRECTORIES FALSE
        CONFIGURE_DEPENDS "${PLATFORM_DATA_ROOT}/*")
    list(FILTER PLATFORM_ASSET_FILES EXCLUDE REGEX "/(\\.gitkeep|README\\.md)$")
    list(APPEND STAGE_DEPENDENCIES ${PLATFORM_ASSET_FILES})

    set(STAGE_STAMP "${STAGE_ROOT}/.stage-stamp")
    set(STAGE_SCRIPT "${PROJECT_ROOT}/cmake/StageWindows.cmake")
    list(APPEND STAGE_SCRIPT_ARGS "-DPLATFORM_DATA_ROOT=${PLATFORM_DATA_ROOT}")
    set(STAGE_EXECUTABLE "${STAGE_ROOT}/${APP_EXECUTABLE}.exe")
    list(APPEND STAGE_SCRIPT_ARGS
        "-DSTAGE_ROOT=${STAGE_ROOT}"
        "-DSTAGE_EXECUTABLE=${STAGE_EXECUTABLE}"
    )

    set(STAGE_BYPRODUCTS "${STAGE_EXECUTABLE}")
    if(BUILD_DEBUG)
        list(APPEND STAGE_SCRIPT_ARGS
            "-DODIN_PDB_OUTPUT=${ODIN_PDB_OUTPUT}"
            "-DSTAGE_PDB=${STAGE_ROOT}/${APP_EXECUTABLE}.pdb"
        )
        list(APPEND STAGE_BYPRODUCTS "${STAGE_ROOT}/${APP_EXECUTABLE}.pdb")
    endif()

    foreach(_asset IN LISTS COMMON_ASSET_FILES PLATFORM_ASSET_FILES)
        if(_asset MATCHES "^${PROJECT_ROOT}/data/Common/")
            file(RELATIVE_PATH _relative "${PROJECT_ROOT}/data/Common" "${_asset}")
        else()
            file(RELATIVE_PATH _relative "${PLATFORM_DATA_ROOT}" "${_asset}")
        endif()
        list(APPEND STAGE_BYPRODUCTS "${STAGE_ROOT}/${_relative}")
    endforeach()
    foreach(_asset IN LISTS ASSET_OUTPUTS)
        if(_asset MATCHES "^${INSTALLER_ASSET_ROOT}/")
            continue()
        endif()
        file(RELATIVE_PATH _relative "${GENERATED_DATA_ROOT}" "${_asset}")
        if(NOT _relative MATCHES "^\.\./")
            list(APPEND STAGE_BYPRODUCTS "${STAGE_ROOT}/${_relative}")
        endif()
    endforeach()

elseif(PLATFORM_STAGE_KIND STREQUAL "app-bundle")
    file(GLOB_RECURSE PLATFORM_ASSET_FILES LIST_DIRECTORIES FALSE
        CONFIGURE_DEPENDS "${PLATFORM_DATA_ROOT}/*")
    list(FILTER PLATFORM_ASSET_FILES EXCLUDE REGEX "/\\.gitkeep$")
    list(FILTER PLATFORM_ASSET_FILES EXCLUDE REGEX "/README\\.md$")
    list(FILTER PLATFORM_ASSET_FILES EXCLUDE REGEX "/entitlements\\.plist$")
    list(APPEND STAGE_DEPENDENCIES ${PLATFORM_ASSET_FILES})

    set(APP_BUNDLE_ROOT "${PLATFORM_STAGE_ROOT}")
    # Keep the stamp outside the .app bundle so it is not accidentally
    # included in the packaged IPA.
    set(STAGE_STAMP "${STAGE_ROOT}/iOS/.${APP_EXECUTABLE}.app.stage-stamp")
    set(STAGE_SCRIPT "${PROJECT_ROOT}/cmake/StageIOS.cmake")
    list(APPEND STAGE_SCRIPT_ARGS
        "-DAPP_BUNDLE_ROOT=${APP_BUNDLE_ROOT}"
        "-DPLATFORM_DATA_ROOT=${PLATFORM_DATA_ROOT}"
        "-DSTAGE_STAMP=${STAGE_STAMP}"
        "-DIOS_ENTITLEMENTS_FILE=${IOS_ENTITLEMENTS_FILE}"
    )

    set(STAGE_BYPRODUCTS
        "${APP_BUNDLE_ROOT}/${APP_EXECUTABLE}"
        "${APP_BUNDLE_ROOT}/Info.plist"
        "${APP_BUNDLE_ROOT}/PkgInfo"
    )
    foreach(_asset IN LISTS COMMON_ASSET_FILES)
        file(RELATIVE_PATH _relative "${PROJECT_ROOT}/data/Common" "${_asset}")
        list(APPEND STAGE_BYPRODUCTS "${APP_BUNDLE_ROOT}/${_relative}")
    endforeach()
    foreach(_asset IN LISTS PLATFORM_ASSET_FILES)
        file(RELATIVE_PATH _relative "${PLATFORM_DATA_ROOT}" "${_asset}")
        list(APPEND STAGE_BYPRODUCTS "${APP_BUNDLE_ROOT}/${_relative}")
    endforeach()
    foreach(_asset IN LISTS ASSET_OUTPUTS)
        if(_asset MATCHES "^${GENERATED_DATA_ROOT}/")
            file(RELATIVE_PATH _relative "${GENERATED_DATA_ROOT}" "${_asset}")
            list(APPEND STAGE_BYPRODUCTS "${APP_BUNDLE_ROOT}/${_relative}")
        endif()
    endforeach()
endif()

list(REMOVE_DUPLICATES STAGE_DEPENDENCIES)
list(REMOVE_DUPLICATES STAGE_BYPRODUCTS)

add_custom_command(
    OUTPUT "${STAGE_STAMP}"
    BYPRODUCTS ${STAGE_BYPRODUCTS}
    COMMAND "${CMAKE_COMMAND}" -E make_directory "${PLATFORM_STAGE_ROOT}"
    COMMAND "${CMAKE_COMMAND}" ${STAGE_SCRIPT_ARGS}
        -P "${STAGE_SCRIPT}"
    DEPENDS
        ${STAGE_DEPENDENCIES}
        "${STAGE_SCRIPT}"
    WORKING_DIRECTORY "${PROJECT_ROOT}"
    COMMENT "Staging ${TARGET_OS} application"
    VERBATIM
)
add_custom_target(stage DEPENDS "${STAGE_STAMP}")
