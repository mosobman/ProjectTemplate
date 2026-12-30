cmake_minimum_required(VERSION 3.29)
project(ProjectTemplate_Build NONE)

if(NOT CMAKE_GENERATOR MATCHES "Ninja")
	message(FATAL_ERROR
		"ProjectTemplate uses Ninja. "
		"Run build.ps1, which configures CMake with -G Ninja."
	)
endif()

# -----------------------------------------------------------------------------
# Configuration supplied by build.ps1
# -----------------------------------------------------------------------------
set(TARGET_OS "Windows" CACHE STRING "Target operating system: Windows or iOS")
set_property(CACHE TARGET_OS PROPERTY STRINGS Windows iOS)

set(BUILD_MODE "Default" CACHE STRING
	"Odin optimisation profile: Default, Release, Smol, Production")
set_property(CACHE BUILD_MODE PROPERTY STRINGS Default Release Smol Production)
option(BUILD_VET "Enable Odin vet and strict style checks" OFF)
option(BUILD_DEBUG "Enable Odin debug information and ODIN_DEBUG" OFF)
set(BUILD_VARIANT "" CACHE STRING
	"Build output/cache variant; normally supplied by build.ps1"
)

if(NOT TARGET_OS MATCHES "^(Windows|iOS)$")
	message(FATAL_ERROR
		"Unsupported TARGET_OS '${TARGET_OS}'. Use Windows or iOS."
	)
endif()
if(NOT BUILD_MODE MATCHES "^(Default|Release|Smol|Production)$")
	message(FATAL_ERROR
		"Invalid BUILD_MODE '${BUILD_MODE}'. "
		"Use Default, Release, Smol, or Production."
	)
endif()

if(BUILD_VARIANT STREQUAL "")
	string(TOLOWER "${TARGET_OS}" _target_os_lower)
	string(TOLOWER "${BUILD_MODE}" _mode_lower)
	set(BUILD_VARIANT "${_target_os_lower}-${_mode_lower}")
	if(BUILD_DEBUG)
		string(APPEND BUILD_VARIANT "-debug")
	endif()
	if(BUILD_VET)
		string(APPEND BUILD_VARIANT "-vet")
	endif()
endif()

# -----------------------------------------------------------------------------
# Shared paths and project metadata
# -----------------------------------------------------------------------------
set(PROJECT_ROOT "${CMAKE_CURRENT_SOURCE_DIR}")
set(DIST_ROOT "${PROJECT_ROOT}/dist")
set(CACHE_ROOT "${DIST_ROOT}/build/cache/${BUILD_VARIANT}")
set(GENERATED_ROOT "${CACHE_ROOT}/generated")
set(GENERATED_DATA_ROOT "${GENERATED_ROOT}/data")
set(GENERATED_INTERNAL_ROOT "${GENERATED_ROOT}/internal")
set(INSTALLER_ASSET_ROOT "${GENERATED_ROOT}/installer")
set(STAGE_ROOT "${DIST_ROOT}/build/stage")

include("${PROJECT_ROOT}/cmake/ProjectMetadata.cmake")
include("${PROJECT_ROOT}/cmake/Odin.cmake")

# -----------------------------------------------------------------------------
# Platform presets. Platform files consume these values; they do not duplicate
# the common selection logic or decide which Odin output mode to use.
# -----------------------------------------------------------------------------
if(TARGET_OS STREQUAL "Windows")
	set(ODIN_OUTPUT_KIND "executable")
	set(ODIN_OUTPUT_EXTENSION ".exe")
	set(ODIN_PLATFORM_ARGS)
	set(PLATFORM_DATA_ROOT "${PROJECT_ROOT}/data/Windows")
	set(PLATFORM_STAGE_KIND "directory")
	set(PLATFORM_STAGE_ROOT "${STAGE_ROOT}")
elseif(TARGET_OS STREQUAL "iOS")
	set(ODIN_OUTPUT_KIND "object")
	set(ODIN_OUTPUT_EXTENSION ".o")
	set(_odin_ios_minimum_version "${IOS_MINIMUM_OS_VERSION}")
	if(_odin_ios_minimum_version MATCHES "^[0-9]+\\.[0-9]+$")
		string(APPEND _odin_ios_minimum_version ".0")
	endif()
	set(ODIN_PLATFORM_ARGS
		"-build-mode:obj"
		"-minimum-os-version:${_odin_ios_minimum_version}"
		"-target:darwin_arm64"
		"-subtarget:iphone"
		"-use-single-module"
	)
	set(PLATFORM_DATA_ROOT "${PROJECT_ROOT}/data/iOS")
	set(PLATFORM_STAGE_KIND "app-bundle")
	set(PLATFORM_STAGE_ROOT "${STAGE_ROOT}/iOS/${APP_EXECUTABLE}.app")
endif()

# Common procedural assets: app icon variants and metadata-derived files.
set(LEGACY_SHADER_ROOT "${PROJECT_ROOT}/data/Common/shaders")
if(IS_DIRECTORY "${LEGACY_SHADER_ROOT}")
	file(GLOB_RECURSE LEGACY_SHADER_PRODUCTS LIST_DIRECTORIES FALSE
		"${LEGACY_SHADER_ROOT}/*.spv"
		"${LEGACY_SHADER_ROOT}/*.json"
		"${LEGACY_SHADER_ROOT}/*.msl"
		"${LEGACY_SHADER_ROOT}/*.dxil"
	)
	if(LEGACY_SHADER_PRODUCTS)
		message(FATAL_ERROR
			"Generated shader products must not live under data/Common/shaders. "
			"Remove the stale products and build them under dist generated data."
		)
	endif()
endif()

include("${PROJECT_ROOT}/cmake/Assets.cmake")
include("${PROJECT_ROOT}/cmake/Shaders.cmake")
list(APPEND ASSET_OUTPUTS ${SHADER_OUTPUTS})
list(APPEND ASSET_OUTPUTS "${GENERATED_DATA_ROOT}/EULA.txt")

# The selected platform module defines its Odin compile/link outputs.
if(TARGET_OS STREQUAL "Windows")
	include("${PROJECT_ROOT}/cmake/Windows.cmake")
else()
	include("${PROJECT_ROOT}/cmake/iOS.cmake")
endif()

include("${PROJECT_ROOT}/cmake/Stage.cmake")

add_custom_target(projecttemplate_build ALL DEPENDS
	${ODIN_BUILD_OUTPUTS}
	${ASSET_OUTPUTS}
)

message(STATUS "${APP_NAME} target OS: ${TARGET_OS}")
message(STATUS "Odin output kind: ${ODIN_OUTPUT_KIND}")
message(STATUS "Build mode: ${BUILD_MODE} (${ODIN_OPTIMIZATION})")
message(STATUS "Odin vet: ${BUILD_VET}; debug: ${BUILD_DEBUG}")
message(STATUS "Build variant: ${BUILD_VARIANT}")
message(STATUS "Odin output: ${ODIN_OUTPUT}")
message(STATUS "Stage root: ${PLATFORM_STAGE_ROOT}")
message(STATUS "Generated data: ${GENERATED_DATA_ROOT}")
