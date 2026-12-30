# Compile Slang shaders to SPIR-V, then use SDL Shadercross to generate the
# runtime reflection JSON, MSL and DXIL products for every entrypoint.
set(GRAPHICS_SOURCE_ROOT "${PROJECT_ROOT}/src/shaders/graphics")
set(COMPUTE_SOURCE_ROOT "${PROJECT_ROOT}/src/shaders/compute")

set(SHADER_DATA_ROOT "${GENERATED_DATA_ROOT}/shaders")
set(GRAPHICS_OUTPUT_ROOT "${SHADER_DATA_ROOT}/graphics")
set(COMPUTE_OUTPUT_ROOT "${SHADER_DATA_ROOT}/compute")

find_program(SLANGC_EXECUTABLE NAMES slangc slangc.exe
    HINTS "${PROJECT_ROOT}/tools" REQUIRED)
find_program(SHADERCROSS_EXECUTABLE NAMES shadercross shadercross.exe
    HINTS "${PROJECT_ROOT}/tools" REQUIRED)
find_program(POWERSHELL_EXECUTABLE NAMES pwsh powershell powershell.exe REQUIRED)

file(MAKE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/shader-deps")

set(SHADER_OUTPUTS)
set(EXPECTED_SHADER_OUTPUTS)

# Slang include path: the shader root plus every nested directory, so shared
# `.slangh` helpers can be included by bare name from any entrypoint.
set(SHADER_INCLUDE_ARGS "-I" "${PROJECT_ROOT}/src/shaders")
file(GLOB_RECURSE _shader_include_directories
    LIST_DIRECTORIES TRUE
    CONFIGURE_DEPENDS
    "${PROJECT_ROOT}/src/shaders/*"
)
foreach(_directory IN LISTS _shader_include_directories)
    if(IS_DIRECTORY "${_directory}")
        list(APPEND SHADER_INCLUDE_ARGS "-I" "${_directory}")
    endif()
endforeach()

# Compile one entrypoint and declare all four products. The SPIR-V step tracks
# Slang includes through a depfile; the Shadercross step is skipped entirely
# whenever the SPIR-V output is unchanged.
function(add_combined_shader SOURCE_FILE STAGE OUTPUT_DIRECTORY SHADER_KEY)
    get_filename_component(_stem "${SOURCE_FILE}" NAME_WE)
    set(_spv "${OUTPUT_DIRECTORY}/${_stem}.spv")
    set(_json "${OUTPUT_DIRECTORY}/${_stem}.json")
    set(_msl "${OUTPUT_DIRECTORY}/${_stem}.msl")
    set(_dxil "${OUTPUT_DIRECTORY}/${_stem}.dxil")
    string(SHA256 _hash "${SHADER_KEY}|${SOURCE_FILE}|${STAGE}")
    string(SUBSTRING "${_hash}" 0 20 _hash)
    set(_depfile "${CMAKE_CURRENT_BINARY_DIR}/shader-deps/${_hash}.d")

    add_custom_command(
        OUTPUT "${_spv}"
        COMMAND "${CMAKE_COMMAND}" -E make_directory "${OUTPUT_DIRECTORY}"
        COMMAND "${CMAKE_COMMAND}" -E make_directory
            "${CMAKE_CURRENT_BINARY_DIR}/shader-deps"
        COMMAND "${SLANGC_EXECUTABLE}" "${SOURCE_FILE}"
            -profile glsl_450
            -target spirv
            -stage "${STAGE}"
            ${SHADER_INCLUDE_ARGS}
            -depfile "${_depfile}"
            -o "${_spv}"
        DEPENDS "${SOURCE_FILE}" "${SLANGC_EXECUTABLE}"
        DEPFILE "${_depfile}"
        WORKING_DIRECTORY "${PROJECT_ROOT}"
        COMMENT "Compiling ${STAGE} shader: ${SHADER_KEY}"
        VERBATIM
    )

    add_custom_command(
        OUTPUT "${_json}" "${_msl}" "${_dxil}"
        COMMAND "${SHADERCROSS_EXECUTABLE}" -t "${STAGE}" -e main
            "${_spv}" -o "${_json}"
        COMMAND "${POWERSHELL_EXECUTABLE}" -NoProfile -ExecutionPolicy Bypass
            -File "${PROJECT_ROOT}/cmake/PrettyJson.ps1" -Path "${_json}"
        COMMAND "${SHADERCROSS_EXECUTABLE}" -t "${STAGE}" -e main
            "${_spv}" -o "${_msl}"
        COMMAND "${SHADERCROSS_EXECUTABLE}" -t "${STAGE}" -e main
            "${_spv}" -o "${_dxil}"
        DEPENDS "${_spv}" "${SHADERCROSS_EXECUTABLE}"
            "${PROJECT_ROOT}/cmake/PrettyJson.ps1"
        WORKING_DIRECTORY "${PROJECT_ROOT}"
        COMMENT "Generating JSON, MSL and DXIL: ${SHADER_KEY}"
        VERBATIM
    )

    set(SHADER_OUTPUTS ${SHADER_OUTPUTS}
        "${_spv}" "${_json}" "${_msl}" "${_dxil}"
        PARENT_SCOPE
    )
    set(EXPECTED_SHADER_OUTPUTS ${EXPECTED_SHADER_OUTPUTS}
        "${_spv}" "${_json}" "${_msl}" "${_dxil}"
        PARENT_SCOPE
    )
endfunction()

# Graphics shaders are organised as src/shaders/graphics/<name>/vertex.slang
# and fragment.slang. Directories ending in '_' are intentionally ignored.
file(GLOB _graphics_entries LIST_DIRECTORIES TRUE
    CONFIGURE_DEPENDS "${GRAPHICS_SOURCE_ROOT}/*")
foreach(_entry IN LISTS _graphics_entries)
    if(NOT IS_DIRECTORY "${_entry}")
        continue()
    endif()
    get_filename_component(_shader_name "${_entry}" NAME)
    if(_shader_name MATCHES "_$")
        message(STATUS "Skipping hidden graphics shader directory: ${_shader_name}")
        continue()
    endif()
    foreach(_stage IN ITEMS vertex fragment)
        set(_source "${_entry}/${_stage}.slang")
        if(EXISTS "${_source}")
            add_combined_shader("${_source}" "${_stage}"
                "${GRAPHICS_OUTPUT_ROOT}/${_shader_name}"
                "graphics-${_shader_name}/${_stage}")
        endif()
    endforeach()
endforeach()

# Compute shaders are discovered recursively. Outputs mirror the directory
# layout and a source stem ending in '_' is treated as a disabled shader.
file(GLOB_RECURSE _compute_sources LIST_DIRECTORIES FALSE
    CONFIGURE_DEPENDS "${COMPUTE_SOURCE_ROOT}/*.slang")
foreach(_source IN LISTS _compute_sources)
    get_filename_component(_source_directory "${_source}" DIRECTORY)
    file(RELATIVE_PATH _relative_directory
        "${COMPUTE_SOURCE_ROOT}" "${_source_directory}")
    get_filename_component(_shader_name "${_source}" NAME_WE)
    if(_shader_name MATCHES "_$")
        message(STATUS "Skipping hidden compute shader: ${_shader_name}")
        continue()
    endif()
    if(_relative_directory MATCHES "(^|/)[^/]*_($|/)")
        message(STATUS
            "Skipping hidden compute shader directory: ${_relative_directory}")
        continue()
    endif()
    if(_relative_directory STREQUAL "")
        set(_output_directory "${COMPUTE_OUTPUT_ROOT}")
        set(_shader_key "compute/${_shader_name}")
    else()
        set(_output_directory "${COMPUTE_OUTPUT_ROOT}/${_relative_directory}")
        set(_shader_key "compute/${_relative_directory}/${_shader_name}")
    endif()
    add_combined_shader("${_source}" "compute"
        "${_output_directory}" "${_shader_key}")
endforeach()

if(NOT SHADER_OUTPUTS)
    message(FATAL_ERROR
        "No shader sources were found in ${PROJECT_ROOT}/src/shaders")
endif()

# Remove generated products whose source was deleted or disabled.
include("${PROJECT_ROOT}/cmake/PruneStaleShaders.cmake")
prune_generated_shader_outputs("${GRAPHICS_OUTPUT_ROOT}")
prune_generated_shader_outputs("${COMPUTE_OUTPUT_ROOT}")
