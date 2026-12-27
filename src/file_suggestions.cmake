# Shared Qt-only metadata watcher, independent of desktop platform APIs.
function(prizma_file_suggestions_sources target)
    target_sources(${target} PRIVATE
        "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/file_suggestions.cpp"
        "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/file_suggestions.h"
        "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/local_folder_guard.h")
endfunction()

function(prizma_file_suggestions_tests)
    find_package(Qt6 REQUIRED COMPONENTS Test)
    add_executable(file-suggestions-test "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/../tests/file_suggestions_test.cpp")
    prizma_file_suggestions_sources(file-suggestions-test)
    target_include_directories(file-suggestions-test PRIVATE "${CMAKE_CURRENT_FUNCTION_LIST_DIR}")
    target_compile_features(file-suggestions-test PRIVATE cxx_std_17)
    target_link_libraries(file-suggestions-test PRIVATE Qt6::Core Qt6::Test)
    add_test(NAME file-suggestions COMMAND file-suggestions-test)
endfunction()
