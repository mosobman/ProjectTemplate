# Removes shader outputs whose input source no longer exists or is disabled.
function(prune_generated_shader_outputs OUTPUT_ROOT)
    if(NOT IS_DIRECTORY "${OUTPUT_ROOT}")
        return()
    endif()

    file(GLOB_RECURSE _existing_outputs LIST_DIRECTORIES FALSE
      "${OUTPUT_ROOT}/*")
    foreach(_output IN LISTS _existing_outputs)
        list(FIND EXPECTED_SHADER_OUTPUTS "${_output}" _expected_index)
        if(_expected_index EQUAL -1)
            message(STATUS "Removing orphaned shader output: ${_output}")
            file(REMOVE "${_output}")
        endif()
    endforeach()
endfunction()
