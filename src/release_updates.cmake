# All three intentionally empty in source builds. A release builder chooses the
# actual public metadata origin and official landing page at packaging time.
set(PRIZMA_RELEASE_VERSION "" CACHE STRING "Stable Prizma release version (major.minor.patch)")
set(PRIZMA_RELEASE_MANIFEST "" CACHE STRING "Public HTTPS release manifest URL")
set(PRIZMA_RELEASE_PAGE "" CACHE STRING "Official HTTPS release landing page")
if(NOT PRIZMA_RELEASE_VERSION STREQUAL "" OR NOT PRIZMA_RELEASE_MANIFEST STREQUAL "" OR NOT PRIZMA_RELEASE_PAGE STREQUAL "")
    if(NOT PRIZMA_RELEASE_VERSION MATCHES "^(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)$"
       OR NOT PRIZMA_RELEASE_MANIFEST MATCHES "^https://[A-Za-z0-9.-]+/[A-Za-z0-9._~/-]*$"
       OR NOT PRIZMA_RELEASE_PAGE MATCHES "^https://[A-Za-z0-9.-]+/[A-Za-z0-9._~/-]*$")
        message(FATAL_ERROR "Release configuration requires stable version and both public HTTPS URLs without credentials, query or fragment")
    endif()
endif()
configure_file(${CMAKE_CURRENT_SOURCE_DIR}/src/prizma_release_config.h.in ${CMAKE_CURRENT_BINARY_DIR}/prizma_release_config.h @ONLY)
function(prizma_release_sources target)
    target_sources(${target} PRIVATE src/release_updates.cpp src/release_updates.h)
    target_include_directories(${target} PRIVATE ${CMAKE_CURRENT_BINARY_DIR} src)
endfunction()
function(prizma_release_tests)
    add_executable(release-updates-test tests/release_updates_test.cpp)
    prizma_release_sources(release-updates-test)
    target_link_libraries(release-updates-test PRIVATE Qt6::Network Qt6::Gui)
    add_test(NAME release-updates COMMAND release-updates-test)
endfunction()
