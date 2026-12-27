function(prizma_organizer_folder_sources target)
    target_sources(${target} PRIVATE
        "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/organizer_folder_listing.cpp"
        "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/organizer_folder_listing.h"
        "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/local_folder_guard.h")
endfunction()

function(prizma_organizer_folder_tests)
    find_package(Qt6 REQUIRED COMPONENTS Test Concurrent)
    add_executable(organizer-folder-test "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/../tests/organizer_folder_listing_test.cpp")
    prizma_organizer_folder_sources(organizer-folder-test)
    target_include_directories(organizer-folder-test PRIVATE "${CMAKE_CURRENT_FUNCTION_LIST_DIR}")
    target_compile_features(organizer-folder-test PRIVATE cxx_std_17)
    target_link_libraries(organizer-folder-test PRIVATE Qt6::Core Qt6::Concurrent Qt6::Test)
    add_test(NAME organizer-folder COMMAND organizer-folder-test)
endfunction()
