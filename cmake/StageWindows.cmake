if(NOT DEFINED PROJECT_ROOT OR NOT DEFINED PLATFORM_DATA_ROOT OR
   NOT DEFINED STAGE_ROOT OR NOT DEFINED ODIN_OUTPUT OR NOT DEFINED STAGE_EXECUTABLE OR
   NOT DEFINED GENERATED_DATA_ROOT)
    message(FATAL_ERROR "StageWindows.cmake received incomplete configuration")
endif()

if(NOT EXISTS "${ODIN_OUTPUT}")
    message(FATAL_ERROR "Windows executable does not exist: ${ODIN_OUTPUT}")
endif()
if(NOT IS_DIRECTORY "${PROJECT_ROOT}/data/Common")
    message(FATAL_ERROR "Missing runtime data directory: ${PROJECT_ROOT}/data/Common")
endif()
if(NOT IS_DIRECTORY "${GENERATED_DATA_ROOT}")
    message(FATAL_ERROR "Generated data directory does not exist: ${GENERATED_DATA_ROOT}")
endif()
if(NOT EXISTS "${GENERATED_DATA_ROOT}/EULA.txt")
    message(FATAL_ERROR "Generated EULA is missing: ${GENERATED_DATA_ROOT}/EULA.txt")
endif()

if(DEFINED ODIN_PDB_OUTPUT)
    if(NOT DEFINED STAGE_PDB OR NOT EXISTS "${ODIN_PDB_OUTPUT}")
        message(FATAL_ERROR "Debug PDB missing or STAGE_PDB is not configured")
    endif()
endif()

file(REMOVE_RECURSE "${STAGE_ROOT}")
file(MAKE_DIRECTORY "${STAGE_ROOT}")
file(COPY_FILE "${ODIN_OUTPUT}" "${STAGE_EXECUTABLE}")

if(DEFINED ODIN_PDB_OUTPUT)
    file(COPY_FILE "${ODIN_PDB_OUTPUT}" "${STAGE_PDB}")
endif()

file(COPY "${PROJECT_ROOT}/data/Common/" DESTINATION "${STAGE_ROOT}"
    PATTERN ".gitkeep" EXCLUDE
    PATTERN "README.md" EXCLUDE
    PATTERN "AppIcon.svg" EXCLUDE
    PATTERN "shader-sources.sha256" EXCLUDE
)
if(IS_DIRECTORY "${PLATFORM_DATA_ROOT}")
    file(COPY "${PLATFORM_DATA_ROOT}/" DESTINATION "${STAGE_ROOT}"
        PATTERN ".gitkeep" EXCLUDE
        PATTERN "README.md" EXCLUDE
    )
endif()
file(COPY "${GENERATED_DATA_ROOT}/" DESTINATION "${STAGE_ROOT}")
file(WRITE "${STAGE_ROOT}/.stage-stamp" "staged\n")
