# Shared local-note persistence fixture, independent of platform desktop APIs.
function(prizma_notes_tests)
    find_package(Qt6 REQUIRED COMPONENTS Test)
    add_executable(notes-tags-test
        "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/../tests/notes_tags_test.cpp"
        "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/notes.cpp"
        "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/notes.h")
    target_include_directories(notes-tags-test PRIVATE "${CMAKE_CURRENT_FUNCTION_LIST_DIR}")
    target_compile_features(notes-tags-test PRIVATE cxx_std_17)
    target_link_libraries(notes-tags-test PRIVATE Qt6::Core Qt6::Test)
    add_test(NAME notes-tags COMMAND notes-tags-test)
endfunction()
