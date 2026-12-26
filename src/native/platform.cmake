find_package(Qt6 6.8 REQUIRED COMPONENTS Quick QuickControls2 Concurrent Network Multimedia Svg Widgets)
qt_standard_project_setup()

list(REMOVE_ITEM panel_files ui/PhoneShortcuts.qml ui/ShotEditor.qml)
if(APPLE)
    enable_language(OBJCXX)
    list(REMOVE_ITEM panel_files ui/BottomDock.qml ui/QuickCard.qml)
    set(platform_source src/native/mac.mm)
elseif(WIN32)
    set(platform_source src/native/windows.cpp)
else()
    set(platform_source src/native/preview.cpp)
endif()

qt_add_executable(prizma-preview WIN32 MACOSX_BUNDLE
    src/native/main.cpp src/native/comfort.h src/native/desktop.cpp src/native/desktop.h src/native/platform.h ${platform_source}
    src/notch_tools.cpp src/notes.cpp src/planner.cpp src/island_chat.cpp src/recent_folder.cpp
    src/usage_limits.cpp src/token_usage.cpp src/token_counts.cpp src/prompt_activity.cpp
    src/gemini_sessions.cpp src/cover_art.cpp src/exchange_rates.cpp)
target_compile_features(prizma-preview PRIVATE cxx_std_20)
target_include_directories(prizma-preview PRIVATE src)
target_compile_definitions(prizma-preview PRIVATE QT_NO_KEYWORDS)
target_link_libraries(prizma-preview PRIVATE Qt6::Quick Qt6::QuickControls2 Qt6::Network
    Qt6::Concurrent Qt6::Multimedia Qt6::Svg Qt6::Widgets)
if(APPLE)
    set_target_properties(prizma-preview PROPERTIES OBJCXX_STANDARD 20 OUTPUT_NAME Prizma
        MACOSX_BUNDLE_INFO_PLIST "${CMAKE_CURRENT_SOURCE_DIR}/packaging/macos/Info.plist")
    target_link_libraries(prizma-preview PRIVATE "-framework ServiceManagement" "-framework AppKit" "-framework IOKit" "-framework CoreAudio")
elseif(WIN32)
    target_compile_definitions(prizma-preview PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
    target_compile_options(prizma-preview PRIVATE $<$<CXX_COMPILER_ID:MSVC>:/utf-8>)
    target_link_libraries(prizma-preview PRIVATE user32 ole32 oleaut32 wbemuuid shell32 dwmapi dxva2 windowsapp)
endif()
qt_add_resources(prizma-preview panel PREFIX "/panel" BASE "ui" FILES ${panel_files})
install(TARGETS prizma-preview BUNDLE DESTINATION . RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
include(CTest)
if(BUILD_TESTING)
    add_test(NAME native-panel COMMAND prizma-preview --check-panels)
    set_tests_properties(native-panel PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;QT_FORCE_STDERR_LOGGING=1")
    if(NOT APPLE AND NOT WIN32)
        add_test(NAME native-island COMMAND prizma-preview --check-panels --island-only)
        set_tests_properties(native-island PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;QT_FORCE_STDERR_LOGGING=1")
    endif()
endif()
