find_package(Qt6 6.8 REQUIRED COMPONENTS Quick QuickControls2 Concurrent Network Multimedia Svg Widgets)
qt_standard_project_setup()

list(REMOVE_ITEM panel_files ui/PhoneShortcuts.qml)
if(APPLE)
    enable_language(OBJCXX)
    set_source_files_properties(src/native/mac_hub.mm PROPERTIES COMPILE_OPTIONS "-fobjc-arc")
    list(REMOVE_ITEM panel_files ui/BottomDock.qml ui/QuickCard.qml)
    set(platform_source src/native/mac.mm src/native/mac_brightness.mm src/native/mac_hub.mm)
elseif(WIN32)
    set(platform_source src/native/windows.cpp src/native/windows_hub.cpp)
else()
    set(platform_source src/native/preview.cpp)
endif()

qt_add_executable(prizma-preview WIN32 MACOSX_BUNDLE
    src/native/main.cpp src/output_meter.cpp src/output_meter.h src/steam_library.h src/native/hub.h src/native/hub.cpp src/native/comfort.h src/native/desktop.cpp src/native/desktop.h src/native/platform.h ${platform_source}
    src/shot_editor.cpp src/shot_editor.h src/notch_tools.cpp src/notes.cpp src/planner.cpp src/planner_ics.cpp src/island_chat.cpp src/recent_folder.cpp
    src/usage_limits.cpp src/limit_feed_transport.cpp src/limit_feed_transport.h src/theme_pack_files.h src/token_usage.cpp src/token_counts.cpp src/prompt_activity.cpp
    src/gemini_sessions.cpp src/cover_art.cpp src/exchange_rates.cpp)
prizma_release_sources(prizma-preview)
prizma_catalog_sources(prizma-preview)
prizma_file_suggestions_sources(prizma-preview)
prizma_organizer_folder_sources(prizma-preview)
prizma_stash_pdf(prizma-preview)
target_compile_features(prizma-preview PRIVATE cxx_std_20)
target_include_directories(prizma-preview PRIVATE src)
target_compile_definitions(prizma-preview PRIVATE QT_NO_KEYWORDS PRIZMA_PORTABLE_SHOTS)
target_link_libraries(prizma-preview PRIVATE Qt6::Quick Qt6::QuickControls2 Qt6::Network
    Qt6::Concurrent Qt6::Multimedia Qt6::Svg Qt6::Widgets)
if(APPLE)
    set_target_properties(prizma-preview PROPERTIES OBJCXX_STANDARD 20 OUTPUT_NAME Prizma
        MACOSX_BUNDLE_INFO_PLIST "${CMAKE_CURRENT_SOURCE_DIR}/packaging/macos/Info.plist")
    target_sources(prizma-preview PRIVATE src/process_monitor.cpp src/process_monitor.h
        src/native/mac_process_monitor.cpp src/native/mac_process_monitor.h src/native/mac_process_scope.h src/native/mac_cpu_clock.h)
    target_link_libraries(prizma-preview PRIVATE "-framework CoreGraphics" "-framework CoreFoundation" proc)
    option(PRIZMA_MAC_DDC "Bundle the m1ddc display helper on Apple Silicon" ON)
    if(PRIZMA_MAC_DDC AND CMAKE_SYSTEM_PROCESSOR STREQUAL "arm64")
        enable_language(OBJC)
        include(FetchContent)
        FetchContent_Declare(m1ddc_src
            URL https://codeload.github.com/waydabber/m1ddc/tar.gz/13d3c78010cf0d6e04cbfd5875cf55c2eaa2d5c7
            URL_HASH SHA256=1f2740682580ff4403fa38e3140ea7fa624e9292d44eacbdaa1508a12eae589a)
        FetchContent_MakeAvailable(m1ddc_src)
        add_executable(m1ddc
            ${m1ddc_src_SOURCE_DIR}/sources/m1ddc.m ${m1ddc_src_SOURCE_DIR}/sources/ioregistry.m
            ${m1ddc_src_SOURCE_DIR}/sources/i2c.m ${m1ddc_src_SOURCE_DIR}/sources/avservice.m)
        set_target_properties(m1ddc PROPERTIES AUTOMOC OFF AUTOUIC OFF MACOSX_BUNDLE OFF)
        target_compile_options(m1ddc PRIVATE -fmodules)
        target_include_directories(m1ddc PRIVATE ${m1ddc_src_SOURCE_DIR}/headers)
        target_link_libraries(m1ddc PRIVATE "-framework CoreDisplay" "-framework IOKit"
            "-framework Foundation" "-framework CoreGraphics")
        add_dependencies(prizma-preview m1ddc)
        target_compile_definitions(prizma-preview PRIVATE PRIZMA_MAC_DDC)
        add_custom_command(TARGET prizma-preview POST_BUILD
            COMMAND ${CMAKE_COMMAND} -E copy_if_different "$<TARGET_FILE:m1ddc>" "$<TARGET_FILE_DIR:prizma-preview>/m1ddc"
            COMMAND ${CMAKE_COMMAND} -E make_directory "$<TARGET_BUNDLE_CONTENT_DIR:prizma-preview>/Resources"
            COMMAND ${CMAKE_COMMAND} -E copy_if_different "${m1ddc_src_SOURCE_DIR}/LICENSE"
                "$<TARGET_BUNDLE_CONTENT_DIR:prizma-preview>/Resources/m1ddc-LICENSE.txt"
            VERBATIM)
    endif()
    target_link_libraries(prizma-preview PRIVATE "-framework CoreWLAN" "-framework UserNotifications" "-framework ServiceManagement" "-framework AppKit" "-framework IOKit" "-framework CoreAudio")
elseif(WIN32)
    target_compile_definitions(prizma-preview PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
    target_compile_options(prizma-preview PRIVATE $<$<CXX_COMPILER_ID:MSVC>:/utf-8>)
    target_sources(prizma-preview PRIVATE src/process_monitor.cpp src/process_monitor.h
        src/native/windows_process_monitor.cpp src/native/windows_process_monitor.h src/native/windows_process_scope.h)
    target_compile_definitions(prizma-preview PRIVATE PSAPI_VERSION=1)
    target_link_libraries(prizma-preview PRIVATE user32 ole32 oleaut32 wbemuuid shell32 dwmapi dxva2 windowsapp psapi advapi32)
endif()
qt_add_resources(prizma-preview panel PREFIX "/panel" BASE "ui" FILES ${panel_files})
qt_add_resources(prizma-preview native_try PREFIX "/panel" BASE "ui" FILES ui/NativeTry.qml)
install(TARGETS prizma-preview BUNDLE DESTINATION . RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
include(CTest)
if(BUILD_TESTING)
    prizma_release_tests()
    prizma_catalog_tests()
    prizma_file_suggestions_tests()
    prizma_organizer_folder_tests()
    prizma_notes_tests()
    add_executable(native-recovery-test tests/native_recovery_test.cpp src/native/startup_recovery.h)
    target_include_directories(native-recovery-test PRIVATE src)
    target_link_libraries(native-recovery-test PRIVATE Qt6::Core)
    add_test(NAME native-recovery COMMAND native-recovery-test)
    add_test(NAME native-try COMMAND prizma-preview --try --check-try)
    set_tests_properties(native-try PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;QT_FORCE_STDERR_LOGGING=1")
    add_executable(shot-portable-test tests/shot_portable_test.cpp src/shot_editor.cpp src/shot_editor.h)
    target_include_directories(shot-portable-test PRIVATE src)
    target_compile_definitions(shot-portable-test PRIVATE PRIZMA_PORTABLE_SHOTS QT_NO_KEYWORDS PRIZMA_TEST_UI_DIR="${CMAKE_CURRENT_SOURCE_DIR}/ui")
    find_package(Qt6 REQUIRED COMPONENTS Test)
    if(WIN32)
        add_executable(windows-process-monitor-test tests/windows_process_monitor_test.cpp src/process_monitor.cpp src/process_monitor.h
            src/native/windows_process_monitor.cpp src/native/windows_process_monitor.h src/native/windows_process_scope.h)
        target_include_directories(windows-process-monitor-test PRIVATE src)
        target_compile_features(windows-process-monitor-test PRIVATE cxx_std_20)
        target_compile_definitions(windows-process-monitor-test PRIVATE QT_NO_KEYWORDS NOMINMAX WIN32_LEAN_AND_MEAN PSAPI_VERSION=1)
        target_link_libraries(windows-process-monitor-test PRIVATE Qt6::Core Qt6::Concurrent Qt6::Test psapi advapi32)
        add_test(NAME windows-process-monitor COMMAND windows-process-monitor-test)
    elseif(APPLE)
        add_executable(mac-process-monitor-test tests/mac_process_monitor_test.cpp src/process_monitor.cpp src/process_monitor.h
            src/native/mac_process_monitor.cpp src/native/mac_process_monitor.h src/native/mac_process_scope.h src/native/mac_cpu_clock.h)
        target_include_directories(mac-process-monitor-test PRIVATE src)
        target_compile_features(mac-process-monitor-test PRIVATE cxx_std_20)
        target_compile_definitions(mac-process-monitor-test PRIVATE QT_NO_KEYWORDS)
        target_link_libraries(mac-process-monitor-test PRIVATE Qt6::Core Qt6::Concurrent Qt6::Test "-framework CoreGraphics" "-framework CoreFoundation" proc)
        add_test(NAME mac-process-monitor COMMAND mac-process-monitor-test)
    endif()
    prizma_linux_host_tests()
    target_link_libraries(shot-portable-test PRIVATE Qt6::Quick Qt6::QuickControls2 Qt6::Test)
    if(APPLE)
        target_link_libraries(shot-portable-test PRIVATE "-framework CoreGraphics")
    endif()
    add_test(NAME shot-portable COMMAND shot-portable-test)
    set_tests_properties(shot-portable PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;QT_FORCE_STDERR_LOGGING=1")
    add_executable(system-settings-routes-test tests/system_settings_routes_test.cpp src/system_settings_routes.h)
    target_compile_features(system-settings-routes-test PRIVATE cxx_std_20)
    target_include_directories(system-settings-routes-test PRIVATE src)
    target_link_libraries(system-settings-routes-test PRIVATE Qt6::Core)
    add_test(NAME system-settings-routes COMMAND system-settings-routes-test)
    add_executable(native-tile-preset-test tests/native_tile_preset_test.cpp src/native/tile_preset.h)
    target_compile_features(native-tile-preset-test PRIVATE cxx_std_20)
    target_include_directories(native-tile-preset-test PRIVATE src)
    target_link_libraries(native-tile-preset-test PRIVATE Qt6::Core)
    add_test(NAME native-tile-preset COMMAND native-tile-preset-test)
    add_executable(native-tile-review-test tests/native_tile_review_test.cpp src/native/tile_review_plan.h src/native/tile_preset.h)
    target_compile_features(native-tile-review-test PRIVATE cxx_std_20)
    target_include_directories(native-tile-review-test PRIVATE src)
    target_link_libraries(native-tile-review-test PRIVATE Qt6::Core)
    add_test(NAME native-tile-review COMMAND native-tile-review-test)
    add_test(NAME native-panel COMMAND prizma-preview --check-panels)
    set_tests_properties(native-panel PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;QT_FORCE_STDERR_LOGGING=1")
    if(NOT APPLE AND NOT WIN32)
        add_test(NAME native-try-island COMMAND prizma-preview --try --check-try --island-only)
        set_tests_properties(native-try-island PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;QT_FORCE_STDERR_LOGGING=1")
        add_test(NAME native-island COMMAND prizma-preview --check-panels --island-only)
        set_tests_properties(native-island PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;QT_FORCE_STDERR_LOGGING=1")
    endif()
endif()

if(APPLE OR WIN32)
    enable_language(C)
    include(FetchContent)
    function(prizma_headset)
        set(BUILD_SHARED_LIBS OFF)
        FetchContent_Declare(prizma_hid
            URL https://codeload.github.com/libusb/hidapi/tar.gz/refs/tags/hidapi-0.15.0
            URL_HASH SHA256=5d84dec684c27b97b921d2f3b73218cb773cf4ea915caee317ac8fc73cef8136)
        FetchContent_MakeAvailable(prizma_hid)
        target_sources(prizma-preview PRIVATE src/native/headset.cpp)
        target_include_directories(prizma-preview PRIVATE "${prizma_hid_SOURCE_DIR}/mac")
        target_link_libraries(prizma-preview PRIVATE hidapi)
        # Native artifacts contain a statically linked HIDAPI. Stage the
        # pinned upstream file bytes alongside the executable/bundle; do not
        # synthesize notices or choose a licensing alternative here.
        if(APPLE)
            set(notice_destination "$<TARGET_BUNDLE_CONTENT_DIR:prizma-preview>/Resources/licenses/hidapi")
        else()
            set(notice_destination "$<TARGET_FILE_DIR:prizma-preview>/licenses/hidapi")
            install(DIRECTORY "$<TARGET_FILE_DIR:prizma-preview>/licenses/hidapi"
                DESTINATION "${CMAKE_INSTALL_BINDIR}/licenses")
        endif()
        add_custom_command(TARGET prizma-preview POST_BUILD
            COMMAND "${CMAKE_COMMAND}" "-DSOURCE_DIR=${prizma_hid_SOURCE_DIR}"
                "-DDEST_DIR=${notice_destination}"
                -P "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/stage_hidapi_notices.cmake"
            VERBATIM)
    endfunction()
    prizma_headset()
endif()
