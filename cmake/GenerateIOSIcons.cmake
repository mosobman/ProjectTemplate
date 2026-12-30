if(NOT DEFINED RESVG_EXECUTABLE OR NOT DEFINED ICON_SOURCE OR
   NOT DEFINED ICON_OUTPUT_ROOT OR NOT DEFINED ICON_SPECS)
    message(FATAL_ERROR "GenerateIOSIcons.cmake requires RESVG_EXECUTABLE, ICON_SOURCE, ICON_OUTPUT_ROOT and ICON_SPECS")
endif()

file(MAKE_DIRECTORY "${ICON_OUTPUT_ROOT}")
string(REPLACE "|" ";" _icon_specs "${ICON_SPECS}")
foreach(_spec IN LISTS _icon_specs)
    string(REPLACE "=" ";" _parts "${_spec}")
    list(LENGTH _parts _part_count)
    if(NOT _part_count EQUAL 2)
        message(FATAL_ERROR "Invalid iOS icon specification '${_spec}'")
    endif()
    list(GET _parts 0 _filename)
    list(GET _parts 1 _size)
    set(_output "${ICON_OUTPUT_ROOT}/${_filename}")
    execute_process(
        COMMAND "${RESVG_EXECUTABLE}" -w "${_size}" -h "${_size}"
            "${ICON_SOURCE}" "${_output}"
        RESULT_VARIABLE _result
        OUTPUT_VARIABLE _stdout
        ERROR_VARIABLE _stderr
    )
    if(NOT _result EQUAL 0)
        message(FATAL_ERROR
            "resvg failed generating ${_filename} (${_size}x${_size}): ${_stderr}")
    endif()
endforeach()
