# project.json is the one source of truth for app identity and version data.
set(PROJECT_METADATA_FILE "${PROJECT_ROOT}/project.json")
if(NOT EXISTS "${PROJECT_METADATA_FILE}")
    message(FATAL_ERROR "Missing project metadata file: ${PROJECT_METADATA_FILE}")
endif()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${PROJECT_METADATA_FILE}")
file(READ "${PROJECT_METADATA_FILE}" PROJECT_METADATA_JSON)

function(read_project_string OUT_VAR)
    string(JSON _value ERROR_VARIABLE _error GET "${PROJECT_METADATA_JSON}" ${ARGN})
    if(NOT _error STREQUAL "NOTFOUND")
        message(FATAL_ERROR "Failed to read project.json key '${ARGN}': ${_error}")
    endif()
    if(_value STREQUAL "")
        message(FATAL_ERROR "project.json key '${ARGN}' must not be empty.")
    endif()
    string(FIND "${_value}" ";" _semicolon_position)
    string(FIND "${_value}" "\n" _newline_position)
    string(FIND "${_value}" "\r" _carriage_return_position)
    if(NOT _semicolon_position EQUAL -1 OR
       NOT _newline_position EQUAL -1 OR
       NOT _carriage_return_position EQUAL -1)
        message(FATAL_ERROR "project.json key '${ARGN}' cannot contain newlines or semicolons.")
    endif()
    set(${OUT_VAR} "${_value}" PARENT_SCOPE)
endfunction()

function(xml_escape INPUT_VALUE OUTPUT_VAR)
    set(_escaped "${INPUT_VALUE}")
    string(REPLACE "&" "&amp;" _escaped "${_escaped}")
    string(REPLACE "<" "&lt;" _escaped "${_escaped}")
    string(REPLACE ">" "&gt;" _escaped "${_escaped}")
    string(REPLACE "\"" "&quot;" _escaped "${_escaped}")
    string(REPLACE "'" "&apos;" _escaped "${_escaped}")
    set(${OUTPUT_VAR} "${_escaped}" PARENT_SCOPE)
endfunction()

function(odin_escape INPUT_VALUE OUTPUT_VAR)
    set(_escaped "${INPUT_VALUE}")
    string(REPLACE "\\" "\\\\" _escaped "${_escaped}")
    string(REPLACE "\"" "\\\"" _escaped "${_escaped}")
    set(${OUTPUT_VAR} "${_escaped}" PARENT_SCOPE)
endfunction()

function(inno_escape INPUT_VALUE OUTPUT_VAR)
    set(_escaped "${INPUT_VALUE}")
    string(REPLACE "\"" "\"\"" _escaped "${_escaped}")
    set(${OUTPUT_VAR} "${_escaped}" PARENT_SCOPE)
endfunction()


function(rc_escape INPUT_VALUE OUTPUT_VAR)
    set(_escaped "${INPUT_VALUE}")
    string(REPLACE "\\" "\\\\" _escaped "${_escaped}")
    string(REPLACE "\"" "\\\"" _escaped "${_escaped}")
    set(${OUTPUT_VAR} "${_escaped}" PARENT_SCOPE)
endfunction()

read_project_string(APP_NAME name)
read_project_string(APP_SLUG slug)
read_project_string(APP_EXECUTABLE executable)
read_project_string(APP_ODIN_PACKAGE odinPackage)
read_project_string(APP_ORGANISATION organisation)
read_project_string(APP_IDENTIFIER identifier)
read_project_string(APP_VERSION version)
read_project_string(APP_WEBSITE website)
read_project_string(APP_COPYRIGHT copyright)
read_project_string(WINDOWS_FILE_VERSION windows fileVersion)
read_project_string(WINDOWS_INSTALLER_GUID windows installerGuid)
read_project_string(IOS_MINIMUM_OS_VERSION ios minimumOSVersion)

if(NOT APP_SLUG MATCHES "^[a-z0-9]+(-[a-z0-9]+)*$")
    message(FATAL_ERROR "project.json slug must be lowercase alphanumeric groups separated by hyphens.")
endif()
if(NOT APP_EXECUTABLE MATCHES "^[A-Za-z0-9_.-]+$")
    message(FATAL_ERROR "project.json executable must contain only letters, digits, '.', '_' or '-'.")
endif()
if(NOT APP_IDENTIFIER MATCHES "^[A-Za-z0-9-]+(\\.[A-Za-z0-9-]+)+$")
    message(FATAL_ERROR "project.json identifier must be a reverse-DNS identifier, e.g. org.example.app.")
endif()
if(NOT APP_ODIN_PACKAGE MATCHES "^[A-Za-z_][A-Za-z0-9_]*$")
    message(FATAL_ERROR "project.json odinPackage must be a valid Odin package identifier.")
endif()
if(NOT APP_VERSION MATCHES "^[0-9]+\\.[0-9]+\\.[0-9]+([.-][A-Za-z0-9.-]+)?$")
    message(FATAL_ERROR "project.json version must be a numeric dotted version, optionally with a prerelease/build suffix.")
endif()
if(NOT WINDOWS_FILE_VERSION MATCHES "^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+$")
    message(FATAL_ERROR "project.json windows.fileVersion must have four numeric components.")
endif()
# CMake's regex engine does not consistently support {N} repetition on all
# supported hosts, so validate the canonical GUID layout explicitly.
string(LENGTH "${WINDOWS_INSTALLER_GUID}" _guid_length)
if(NOT _guid_length EQUAL 38 OR
   NOT WINDOWS_INSTALLER_GUID MATCHES "^\\{[0-9A-Fa-f-]+\\}$")
    message(FATAL_ERROR "project.json windows.installerGuid must be a braced GUID.")
endif()
string(SUBSTRING "${WINDOWS_INSTALLER_GUID}" 1 36 _guid_body)
foreach(_separator_position IN ITEMS 8 13 18 23)
    string(SUBSTRING "${_guid_body}" ${_separator_position} 1 _separator)
    if(NOT _separator STREQUAL "-")
        message(FATAL_ERROR "project.json windows.installerGuid must use canonical GUID formatting.")
    endif()
endforeach()
string(REPLACE "-" "" _guid_hex "${_guid_body}")
if(NOT _guid_hex MATCHES "^[0-9A-Fa-f]+$")
    message(FATAL_ERROR "project.json windows.installerGuid must contain hexadecimal digits.")
endif()
if(NOT IOS_MINIMUM_OS_VERSION MATCHES "^[0-9]+\\.[0-9]+(\\.[0-9]+)?$")
    message(FATAL_ERROR "project.json ios.minimumOSVersion must be numeric, e.g. 15.0 or 15.0.0.")
endif()
if(NOT APP_WEBSITE MATCHES "^https?://")
    message(FATAL_ERROR "project.json website must be an http(s) URL.")
endif()

string(JSON APP_BUILD_NUMBER ERROR_VARIABLE _build_number_error GET "${PROJECT_METADATA_JSON}" buildNumber)
if(NOT _build_number_error STREQUAL "NOTFOUND" OR NOT APP_BUILD_NUMBER MATCHES "^[1-9][0-9]*$")
    message(FATAL_ERROR "project.json buildNumber must be a positive integer.")
endif()

# Per-format escaped strings. XML files use XML entities; Odin and Inno use
# their respective string-literal escaping rules.
foreach(_name IN ITEMS APP_NAME APP_SLUG APP_EXECUTABLE APP_ORGANISATION APP_IDENTIFIER APP_VERSION APP_WEBSITE APP_COPYRIGHT)
    xml_escape("${${_name}}" "${_name}_XML")
    odin_escape("${${_name}}" "${_name}_ODIN")
    inno_escape("${${_name}}" "${_name}_INNO")
    rc_escape("${${_name}}" "${_name}_RC")
endforeach()
string(REPLACE "." "," WINDOWS_FILE_VERSION_COMMA "${WINDOWS_FILE_VERSION}")

# Odin configuration is generated into the project package, so source code can
# use these as compile-time constants without runtime JSON parsing.
set(ODIN_GENERATED_CONFIG "${PROJECT_ROOT}/src/cfg.gen.odin")
file(MAKE_DIRECTORY "${PROJECT_ROOT}/src")
configure_file(
    "${PROJECT_ROOT}/cmake/templates/cfg.odin.in"
    "${ODIN_GENERATED_CONFIG}"
    @ONLY
)

# Generate a metadata-personalised EULA in the generated data tree. Staging
# copies it to the Windows runtime root or the iOS .app bundle root.
file(MAKE_DIRECTORY "${GENERATED_DATA_ROOT}")
set(GENERATED_EULA "${GENERATED_DATA_ROOT}/EULA.txt")
configure_file(
    "${PROJECT_ROOT}/EULA.txt.in"
    "${GENERATED_EULA}"
    @ONLY
)

# Inno Setup's preprocessor include points to per-build generated icon assets.
if(TARGET_OS STREQUAL "Windows")
    file(MAKE_DIRECTORY "${DIST_ROOT}/build/generated")
    set(INNO_APP_ID "${WINDOWS_INSTALLER_GUID}")
    set(INNO_APP_ICON_PATH "..\\dist\\build\\cache\\${BUILD_VARIANT}\\generated\\data\\AppIcon.ico")
    configure_file(
        "${PROJECT_ROOT}/cmake/templates/installer-defines.iss.in"
        "${DIST_ROOT}/build/generated/installer-defines.iss"
        @ONLY
    )
endif()
