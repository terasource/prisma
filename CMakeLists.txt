cmake_minimum_required(VERSION 3.22)
project(prizma_preview LANGUAGES C CXX)
include(GNUInstallDirs)
include(src/release_updates.cmake)
include(src/remote_theme_catalog.cmake)
include(src/file_suggestions.cmake)
include(src/organizer_folder_listing.cmake)
include(src/notes_tests.cmake)
include(src/linux_host_policy.cmake)
include(src/video_download.cmake)

option(PRIZMA_STASH_PDF "Enable optional QtPdf first-page stash preview when available" OFF)
function(prizma_stash_pdf target)
    if(PRIZMA_STASH_PDF)
        find_package(Qt6Pdf 6.8 QUIET)
        if(TARGET Qt6::Pdf)
            target_link_libraries(${target} PRIVATE Qt6::Pdf)
            target_compile_definitions(${target} PRIVATE PRIZMA_STASH_PDF)
        endif()
    endif()
endfunction()

set(panel_files
        ui/CalendarMonthView.qml
        ui/ViewPresence.js
        ui/qmldir ui/Look.qml ui/DeviceStudioPane.qml ui/PhoneShortcuts.qml ui/SitesPane.qml ui/IslandChatPane.qml
        ui/Language.js ui/LayoutProfiles.js ui/ProfilePalette.js ui/IslandAttention.js ui/AgentObservation.js ui/SettingsSearch.js ui/AgentCommandPolicy.js ui/NoticePrivacy.js ui/PreferenceData.js ui/CapabilityStatus.js ui/PerformancePolicy.js ui/NotificationFilters.js ui/CompletionQuietHours.qml ui/WorkspaceRules.js ui/WorkspaceRulesPane.qml ui/ContextSuggestions.qml ui/Main.qml ui/PanelWidgetSurface.qml ui/RailWidget.qml ui/CompactCheckBox.qml ui/PanelComboBox.qml ui/PanelToolTip.qml ui/Halo.qml ui/GlowMath.js ui/PanelCard.qml ui/CutCorner.qml ui/GlowBar.qml ui/PanelSlider.qml ui/MediaSeekSlider.qml ui/PanelTextField.qml ui/PanelSwitch.qml ui/EditorMenu.qml ui/PanelMenu.qml ui/PanelMenuItem.qml ui/IconBadge.qml ui/EmptyState.qml ui/WaveBars.qml ui/PointerLight.qml ui/ApprovalPane.qml ui/ClipboardPane.qml ui/DayPane.qml ui/AppIcon.qml ui/ListFade.qml ui/MixerPane.qml ui/BatteryPane.qml ui/NotesPane.qml ui/NotesSearch.js ui/RecordPane.qml ui/DownloadsPane.qml ui/VideoDownloadPane.qml ui/Reminders.js ui/AppBadge.qml ui/QuickAnswers.js
        ui/assets/brands/youtube.svg ui/assets/brands/youtubemusic.svg ui/assets/brands/twitch.svg ui/assets/brands/soundcloud.svg ui/assets/brands/netflix.svg ui/BottomDock.qml ui/DockReadings.js ui/DockTray.js ui/DockOutputProfiles.js ui/DockOutputSettings.qml ui/DockGroupOrderEditor.qml ui/GlassSurface.qml ui/GlassShadow.qml ui/GlassTrialSwatch.qml
        ui/assets/live-aurora.jpg ui/assets/live-waves.jpg ui/assets/live-stars.jpg ui/assets/live-silk.jpg ui/assets/glass-sample.png ui/assets/glass-sample-blur.png ui/PanelButton.qml ui/PrismMark.qml ui/SectionHeading.qml
        ui/LauncherPane.qml ui/ActivityPane.qml ui/FocusPane.qml ui/CoverBackdrop.qml ui/BrightnessTarget.qml ui/LevelInput.qml ui/LevelColumn.qml ui/LevelRing.qml ui/SegmentRow.qml ui/DashedBox.qml ui/OverviewCards.js ui/WidgetGrid.qml ui/CallPane.qml ui/PhonePane.qml ui/EmojiPane.qml ui/EmojiFavorites.js ui/QrPane.qml ui/DiskPane.qml ui/AppRemovalPane.qml ui/LimitsPane.qml ui/SnapOverlay.qml ui/RegionPicker.qml ui/UpdatesPane.qml ui/GamePane.qml ui/LyricsView.qml ui/ShotCard.qml ui/ShotEditor.qml ui/ProjectPane.qml ui/Tones.js ui/Themes.js ui/ThemePacks.js ui/ThemeCatalog.js ui/ThemePacksPane.qml ui/ThemePreview.qml ui/AppearanceIntent.js ui/AppearanceIntentPane.qml ui/TodayPlacementPreview.qml ui/ThemePackDraftPane.qml ui/DesktopOrganizer.js ui/DesktopGrouping.js ui/DesktopOrganizerPane.qml ui/MiniExplorerPane.qml ui/MiniExplorer.js ui/DesktopBoardLayout.js ui/DesktopOrganizerBoard.qml ui/FileSuggestionsPane.qml ui/Packs.js ui/QuickCard.qml ui/Glyph.qml ui/CoverStandIn.qml ui/WeatherArt.qml ui/IconsPane.qml ui/TranslatePane.qml ui/TourPane.qml ui/ActivityIsland.qml ui/ControlsPane.qml ui/CalendarPane.qml ui/ManualEventEditDialog.qml ui/CalendarIntervals.js ui/TaskExport.js ui/TaskDates.js ui/ChecklistOrder.js ui/TaskTitles.js ui/AppearancePane.qml ui/ShortcutReport.js ui/CapabilitiesPane.qml ui/IntegrationSummaryPane.qml ui/DiagnosticSummary.js
        ui/ProfilesPane.qml ui/WindowsPane.qml ui/SessionsPane.qml ui/WidgetArrangementPane.qml
        ui/NotchNavigation.qml ui/NavCapsule.qml ui/MailActivityState.qml ui/MailPane.qml ui/DashboardPane.qml ui/DesktopTodayPane.qml ui/TodayData.js ui/StashPane.qml ui/NotchOverviewPane.qml ui/NotchToolsPane.qml ui/WallpapersPane.qml
        ui/SymbolIcon.qml ui/MetricReading.qml ui/WidgetPacks.js ui/WidgetPacksPane.qml ui/ManifestMetricCard.qml ui/MetricsPane.qml ui/SystemPane.qml ui/ProcessPane.qml ui/TokensPane.qml
)

# On Linux the optional Qt-only build exercises both native window layouts
# without requiring a Windows or macOS desktop.
option(PRIZMA_NATIVE_PREVIEW "Build the Qt-only platform host on Linux for testing" OFF)
option(PRIZMA_LINUX_SHELL "Build the experimental non-KDE Linux shell host" OFF)
if(PRIZMA_LINUX_SHELL AND (NOT CMAKE_SYSTEM_NAME STREQUAL "Linux" OR PRIZMA_NATIVE_PREVIEW))
    message(FATAL_ERROR "PRIZMA_LINUX_SHELL requires Linux and is separate from PRIZMA_NATIVE_PREVIEW")
endif()
if(APPLE OR WIN32 OR PRIZMA_NATIVE_PREVIEW OR PRIZMA_LINUX_SHELL)
    include(src/native/platform.cmake)
    return()
endif()

find_package(Qt6 6.8 REQUIRED COMPONENTS Quick QuickControls2 DBus Concurrent Network Multimedia WebSockets WaylandClient Sql)
find_package(LayerShellQt REQUIRED)
find_package(LibKWorkspace REQUIRED)
find_package(KF6WindowSystem 6.19 REQUIRED)
find_package(KF6GlobalAccel REQUIRED)
find_package(KF6Config REQUIRED)
find_package(KF6TextEditor REQUIRED)
find_package(KF6CoreAddons REQUIRED)
find_package(KF6IdleTime REQUIRED)
find_package(KF6GuiAddons REQUIRED)
find_package(KF6Archive REQUIRED)
find_package(KF6IconThemes REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(GIO REQUIRED IMPORTED_TARGET gio-unix-2.0)
pkg_check_modules(WAYLAND_CLIENT REQUIRED IMPORTED_TARGET wayland-client)
pkg_check_modules(LZ4 REQUIRED IMPORTED_TARGET liblz4)

qt_standard_project_setup()
qt_add_executable(prizma-preview
    src/agent/local_command_server.cpp src/agent/local_command_server.h src/agent/panel_agent_control.cpp src/agent/panel_agent_control.h
    src/desktop_feed.cpp src/desktop_feed.h
    src/dock_manager.h
    src/output_order.h
    src/device_studio.cpp src/device_studio.h
    src/planner.cpp src/planner.h src/planner_ics.cpp src/planner_ics.h
    src/island_chat.cpp src/island_chat.h
    src/main.cpp src/output_meter.cpp src/output_meter.h src/session.cpp src/session.h
    src/keyboard_layout.cpp src/keyboard_layout.h
    src/layout_profiles.cpp src/layout_profiles.h
    src/app_launcher.cpp src/app_launcher.h
    src/browser_sessions.cpp src/browser_sessions.h
    src/workspace_content.cpp src/workspace_content.h
    src/wallpaper_palette.cpp src/wallpaper_palette.h
    src/system_readings.cpp src/system_readings.h
    src/process_monitor.cpp src/process_monitor_linux.cpp src/process_monitor.h
    src/sensors.cpp src/sensors.h src/process_app.h
    src/token_counts.cpp src/token_counts.h
    src/token_usage.cpp src/token_usage.h
    src/prompt_activity.cpp src/prompt_activity.h
    src/gemini_sessions.cpp src/gemini_sessions.h
    src/session_origin.cpp src/session_origin.h
    src/live_jobs.cpp src/live_jobs.h
    src/usage_limits.cpp src/usage_limits.h src/limit_feed_transport.cpp src/limit_feed_transport.h src/theme_pack_files.h
    src/osd_feed.cpp src/osd_feed.h
    src/approvals.cpp src/approvals.h
    src/clipboard_history.cpp src/clipboard_history.h
    src/clip_images.cpp src/clip_images.h
    src/battery_info.cpp src/battery_info.h
    src/screen_tools.cpp src/screen_tools.h
    src/notes.cpp src/notes.h
    src/screen_recorder.cpp src/screen_recorder.h
    src/recent_folder.cpp src/recent_folder.h
    src/backup.cpp src/backup.h
    src/project_tools.cpp src/project_tools.h
    src/icon_packs.cpp src/icon_packs.h
    src/tray_items.cpp src/tray_items.h
    src/quick_actions.cpp src/quick_actions.h
    src/translator.cpp src/translator.h
    src/lyrics.cpp src/lyrics.h
    src/emoji_book.cpp src/emoji_book.h
    src/system_updates.cpp src/system_updates.h
    src/live_wallpaper.cpp src/live_wallpaper.h
    src/shot_editor.cpp src/shot_editor.h
    src/snap_zones.cpp src/snap_zones.h
    src/gif_recorder.cpp src/gif_recorder.h
    src/dictation.cpp src/dictation.h
    src/disk_space.cpp src/disk_space.h
    src/app_removal.cpp src/app_removal.h
    src/app_match.cpp src/app_match.h src/window_icons.cpp src/window_icons.h
    src/time_limits.cpp src/time_limits.h
    src/window_switcher.cpp src/window_switcher.h
    src/file_search.cpp src/file_search.h
    src/steam_library.h
    src/exchange_rates.cpp src/exchange_rates.h
    src/game_mode.cpp src/game_mode.h
    src/day_log.cpp src/day_log.h
    src/media_source.cpp src/media_source.h
    src/cover_art.cpp src/cover_art.h
    src/prompt_notifications.cpp src/prompt_notifications.h
    src/window_previews.cpp src/window_previews.h
    src/notch_overview.cpp src/notch_overview.h src/build_status.cpp src/build_status.h
    src/notch_tools.cpp src/notch_tools.h
    src/workspace_library.cpp src/workspace_library.h
)
prizma_video_download_sources(prizma-preview)
prizma_release_sources(prizma-preview)
prizma_catalog_sources(prizma-preview)
prizma_file_suggestions_sources(prizma-preview)
prizma_organizer_folder_sources(prizma-preview)
prizma_stash_pdf(prizma-preview)
qt_generate_wayland_protocol_client_sources(prizma-preview
    FILES ${CMAKE_CURRENT_SOURCE_DIR}/src/protocols/kde-output-order-v1.xml
        ${CMAKE_CURRENT_SOURCE_DIR}/src/protocols/fake-input.xml)
target_compile_features(prizma-preview PRIVATE cxx_std_17)
target_compile_definitions(prizma-preview PRIVATE QT_NO_KEYWORDS)
target_link_libraries(prizma-preview PRIVATE
    Qt6::WebSockets
    Qt6::Multimedia
    Qt6::WaylandClient
    Qt6::Sql
    PkgConfig::WAYLAND_CLIENT
    Qt6::Quick
    Qt6::QuickControls2
    Qt6::DBus
    Qt6::Concurrent
    Qt6::Network
    PW::KWorkspace
    LayerShellQt::Interface
    KF6::ConfigCore
    KF6::CoreAddons
    KF6::WindowSystem
    KF6::GlobalAccel
    KF6::IdleTime
    KF6::GuiAddons
    KF6::Archive
    KF6::IconThemes
    PkgConfig::GIO
    PkgConfig::LZ4
)
# The shaders are kept compiled: "qsb --glsl '100 es,120,150' --hlsl 50 --msl 12 -o x.frag.qsb x.frag".
set(LIVE_WALLPAPER integration/wallpaper/metadata.json integration/wallpaper/contents/config/main.xml
    integration/wallpaper/contents/ui/main.qml integration/wallpaper/contents/ui/Scene.qml integration/wallpaper/contents/ui/Film.qml
    integration/wallpaper/contents/ui/AmbientTint.qml integration/wallpaper/contents/ui/AmbientTime.js integration/wallpaper/contents/ui/WeatherOverlay.qml
    integration/wallpaper/contents/ui/LockFace.qml integration/wallpaper/contents/ui/LockSong.qml
    integration/wallpaper/contents/shaders/aurora.frag.qsb integration/wallpaper/contents/shaders/waves.frag.qsb
    integration/wallpaper/contents/shaders/stars.frag.qsb integration/wallpaper/contents/shaders/silk.frag.qsb)
qt_add_resources(prizma-preview panel PREFIX "/panel" BASE "ui" FILES ${panel_files})
qt_add_resources(prizma-preview kwin_layout
    PREFIX "/kwin"
    BASE "src/kwin"
    FILES src/kwin/window_layout.js
)

qt_add_resources(prizma-preview integration PREFIX "/integration" BASE "integration/blender"
    FILES integration/blender/prizma_render.py)
qt_add_resources(prizma-preview addons PREFIX "/integration" BASE "integration"
    FILES integration/godot/plugin.cfg integration/godot/plugin.gd
        integration/switcher/metadata.json integration/switcher/contents/ui/main.qml integration/switcher/contents/ui/carousel.qml)

qt_add_resources(prizma-preview wallpaper PREFIX "/integration" BASE "integration" FILES ${LIVE_WALLPAPER})

configure_file(integration/prizma-preview.desktop.in prizma-preview.desktop @ONLY)
install(DIRECTORY integration/plasma-panel/ DESTINATION ${CMAKE_INSTALL_DATADIR}/plasma/plasmoids/app.prizma.panelbridge)
install(TARGETS prizma-preview RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
# Linux-generated KDE protocol bindings need their matching original notices.
# Install only the two upstream texts and their scope-specific attribution,
# not an inferred Prizma license or a system-dependency license collection.
install(FILES
    packaging/kde-protocol-notices/ATTRIBUTIONS.txt
    packaging/kde-protocol-notices/LGPL-2.1-or-later.txt
    packaging/kde-protocol-notices/MIT-CMU.txt
    DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/prizma/kde-wayland-protocols
    COMPONENT kde-protocol-notices)

install(FILES ${CMAKE_CURRENT_BINARY_DIR}/prizma-preview.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
add_library(prizma_kate MODULE integration/kate/prizma_kate.cpp)
set_target_properties(prizma_kate PROPERTIES PREFIX "")
target_link_libraries(prizma_kate PRIVATE KF6::TextEditor KF6::CoreAddons Qt6::DBus)
install(TARGETS prizma_kate LIBRARY DESTINATION share/prizma/qt-plugins/kf6/ktexteditor)
install(PROGRAMS integration/browser_host.py DESTINATION bin RENAME prizma-browser-host)
install(PROGRAMS integration/prompt_hook.py DESTINATION bin RENAME prizma-prompt-hook)
install(PROGRAMS scripts/local-agent-mcp.js DESTINATION ${CMAKE_INSTALL_BINDIR} RENAME prizma-local-mcp)
install(PROGRAMS integration/prizma_build_status.py DESTINATION bin RENAME prizma-build-status)
install(PROGRAMS integration/kate/prizma-kate DESTINATION bin)
install(FILES integration/blender/prizma_render.py DESTINATION share/prizma/blender)
foreach(browser IN ITEMS chrome firefox)
    install(FILES integration/browser/background.js DESTINATION share/prizma/browser/${browser})
    install(FILES integration/browser/${browser}.json DESTINATION share/prizma/browser/${browser} RENAME manifest.json)
endforeach()

include(CTest)
if(BUILD_TESTING)
    prizma_release_tests()
    prizma_catalog_tests()
    prizma_file_suggestions_tests()
    prizma_organizer_folder_tests()
    prizma_notes_tests()
    find_package(Qt6 REQUIRED COMPONENTS Test Widgets)
    prizma_video_download_tests()
    add_executable(emoji-book-test tests/emoji_book_test.cpp src/emoji_book.cpp src/emoji_book.h)
    target_include_directories(emoji-book-test PRIVATE src)
    target_link_libraries(emoji-book-test PRIVATE Qt6::Core Qt6::Test)
    add_test(NAME emoji-book COMMAND emoji-book-test)
    prizma_linux_host_tests()
    add_executable(build-status-test tests/build_status_test.cpp src/build_status.cpp src/build_status.h)
    target_include_directories(build-status-test PRIVATE src)
    target_link_libraries(build-status-test PRIVATE Qt6::Test)
    add_test(NAME build-status COMMAND build-status-test)
    add_executable(panel-agent-control-test tests/panel_agent_control_test.cpp src/agent/local_command_server.cpp src/agent/local_command_server.h src/agent/panel_agent_control.cpp src/agent/panel_agent_control.h)
    target_include_directories(panel-agent-control-test PRIVATE src)
    target_link_libraries(panel-agent-control-test PRIVATE Qt6::Test Qt6::Network)
    add_test(NAME panel-agent-control COMMAND panel-agent-control-test)
    add_executable(local-command-server-test tests/local_command_server_test.cpp src/agent/local_command_server.cpp src/agent/local_command_server.h)
    target_include_directories(local-command-server-test PRIVATE src)
    target_link_libraries(local-command-server-test PRIVATE Qt6::Test Qt6::Network)
    add_test(NAME local-command-server COMMAND local-command-server-test)
    add_executable(startup-recovery-test tests/native_recovery_test.cpp src/native/startup_recovery.h)
    target_include_directories(startup-recovery-test PRIVATE src)
    target_link_libraries(startup-recovery-test PRIVATE Qt6::Core)
    add_test(NAME startup-recovery COMMAND startup-recovery-test)
    add_executable(appearance-migration-test tests/appearance_migration_test.cpp src/appearance_migration.h)
    target_include_directories(appearance-migration-test PRIVATE src)
    target_link_libraries(appearance-migration-test PRIVATE Qt6::Core)
    add_test(NAME appearance-migration COMMAND appearance-migration-test)
    add_executable(agent-status-feed-test tests/agent_status_feed_test.cpp src/agent_status_feed.h)
    target_include_directories(agent-status-feed-test PRIVATE src)
    target_link_libraries(agent-status-feed-test PRIVATE Qt6::Test)
    add_test(NAME agent-status-feed COMMAND agent-status-feed-test)
    add_executable(planner-ics-test tests/planner_ics_test.cpp src/planner.cpp src/planner.h src/planner_ics.cpp src/planner_ics.h)
    target_include_directories(planner-ics-test PRIVATE src)
    target_link_libraries(planner-ics-test PRIVATE Qt6::Test Qt6::Gui)
    add_test(NAME planner-ics COMMAND planner-ics-test)
    # Exercise the local conversion independently of the CI image's host zone.
    # POSIX TZ uses the opposite offset sign from an ISO fixed-offset name.
    if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
        add_test(NAME planner-ics-local-zone COMMAND planner-ics-test)
        set_tests_properties(planner-ics-local-zone PROPERTIES ENVIRONMENT "TZ=UTC+0:00:01")
        add_test(NAME planner-ics-local-dst COMMAND planner-ics-test)
        set_tests_properties(planner-ics-local-dst PROPERTIES ENVIRONMENT "TZ=Europe/Warsaw")
    endif()
    add_executable(planner-tasks-test tests/planner_tasks_test.cpp src/planner.cpp src/planner.h src/planner_ics.cpp src/planner_ics.h)
    target_include_directories(planner-tasks-test PRIVATE src)
    target_link_libraries(planner-tasks-test PRIVATE Qt6::Test Qt6::Gui)
    add_test(NAME planner-tasks COMMAND planner-tasks-test)
    add_executable(usage-limits-test tests/usage_limits_test.cpp src/usage_limits.cpp src/usage_limits.h src/limit_feed_transport.cpp src/limit_feed_transport.h)
    target_include_directories(usage-limits-test PRIVATE src)
    target_link_libraries(usage-limits-test PRIVATE Qt6::Test Qt6::Network)
    add_test(NAME usage-limits COMMAND usage-limits-test)
    add_executable(system-settings-routes-test tests/system_settings_routes_test.cpp src/system_settings_routes.h)
    target_compile_features(system-settings-routes-test PRIVATE cxx_std_20)
    target_include_directories(system-settings-routes-test PRIVATE src)
    target_link_libraries(system-settings-routes-test PRIVATE Qt6::Core)
    add_test(NAME system-settings-routes COMMAND system-settings-routes-test)
    add_executable(theme-pack-files-test tests/theme_pack_files_test.cpp src/theme_pack_files.h)
    target_include_directories(theme-pack-files-test PRIVATE src)
    target_link_libraries(theme-pack-files-test PRIVATE Qt6::Core)
    add_test(NAME theme-pack-files COMMAND theme-pack-files-test)
    add_executable(output-meter-test tests/output_meter_test.cpp src/output_meter.cpp src/output_meter.h)
    target_include_directories(output-meter-test PRIVATE src)
    target_link_libraries(output-meter-test PRIVATE Qt6::Test)
    add_test(NAME output-meter COMMAND output-meter-test)

    add_executable(prompt-focus-policy-test tests/prompt_focus_policy_test.cpp)
    target_include_directories(prompt-focus-policy-test PRIVATE src)
    add_test(NAME prompt-focus-policy COMMAND prompt-focus-policy-test)

    add_executable(notch-privacy-shelf-test tests/notch_privacy_shelf_test.cpp src/notch_tools.cpp)
    target_include_directories(notch-privacy-shelf-test PRIVATE src)
    target_compile_definitions(notch-privacy-shelf-test PRIVATE QT_NO_KEYWORDS)
    target_link_libraries(notch-privacy-shelf-test PRIVATE Qt6::Core Qt6::Gui Qt6::Concurrent Qt6::Test)
    prizma_stash_pdf(notch-privacy-shelf-test)
    add_test(NAME notch-privacy-shelf COMMAND notch-privacy-shelf-test)
    set_tests_properties(notch-privacy-shelf PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen")

    add_executable(screen-tools-privacy-test tests/screen_tools_privacy_test.cpp src/screen_tools.cpp src/screen_tools.h)
    target_include_directories(screen-tools-privacy-test PRIVATE src)
    target_link_libraries(screen-tools-privacy-test PRIVATE Qt6::Core Qt6::Gui Qt6::DBus Qt6::Test KF6::GuiAddons)
    add_test(NAME screen-tools-privacy COMMAND screen-tools-privacy-test)
    set_tests_properties(screen-tools-privacy PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen" TIMEOUT 20)

    find_program(DBUS_RUN_SESSION dbus-run-session)
    if(DBUS_RUN_SESSION)
        add_executable(wallpaper-palette-test tests/wallpaper_palette_test.cpp src/wallpaper_palette.cpp src/wallpaper_palette.h)
        target_include_directories(wallpaper-palette-test PRIVATE src)
        target_link_libraries(wallpaper-palette-test PRIVATE Qt6::Test Qt6::Gui Qt6::DBus Qt6::Concurrent KF6::ConfigCore)
        add_test(NAME wallpaper-palette COMMAND ${DBUS_RUN_SESSION} -- $<TARGET_FILE:wallpaper-palette-test> obsoleteResultDoesNotReappearAfterInvalidation)
        add_test(NAME wallpaper-palette-ambiguous COMMAND ${DBUS_RUN_SESSION} -- $<TARGET_FILE:wallpaper-palette-test> multiOutputNeverPromotesUnprovenSource)
        add_test(NAME wallpaper-palette-mirrored COMMAND ${DBUS_RUN_SESSION} -- $<TARGET_FILE:wallpaper-palette-test> multiOutputNeverPromotesUnprovenSource)
        add_test(NAME wallpaper-palette-no-geometry COMMAND ${DBUS_RUN_SESSION} -- $<TARGET_FILE:wallpaper-palette-test> multiOutputNeverPromotesUnprovenSource)
        add_test(NAME wallpaper-palette-config COMMAND ${DBUS_RUN_SESSION} -- $<TARGET_FILE:wallpaper-palette-test> configFallbackIsNotAdaptiveSource)
        add_test(NAME wallpaper-palette-owner COMMAND ${DBUS_RUN_SESSION} -- $<TARGET_FILE:wallpaper-palette-test> providerOwnerChangeRevokesAdaptiveSource)
        set_tests_properties(wallpaper-palette wallpaper-palette-config wallpaper-palette-owner PROPERTIES ENVIRONMENT "PRIZMA_WALLPAPER_TEST_BUS=1" TIMEOUT 20)
        set_tests_properties(wallpaper-palette-ambiguous PROPERTIES ENVIRONMENT "PRIZMA_WALLPAPER_TEST_BUS=1;PRIZMA_WALLPAPER_MULTI=1" TIMEOUT 20)
        set_tests_properties(wallpaper-palette-mirrored PROPERTIES ENVIRONMENT "PRIZMA_WALLPAPER_TEST_BUS=1;PRIZMA_WALLPAPER_MULTI=mirror" TIMEOUT 20)
        set_tests_properties(wallpaper-palette-no-geometry PROPERTIES ENVIRONMENT "PRIZMA_WALLPAPER_TEST_BUS=1;PRIZMA_WALLPAPER_MULTI=missing" TIMEOUT 20)
        add_executable(media-session-choice-test tests/media_session_choice_test.cpp src/media_source.cpp)
        target_include_directories(media-session-choice-test PRIVATE src)
        target_compile_features(media-session-choice-test PRIVATE cxx_std_17)
        target_link_libraries(media-session-choice-test PRIVATE Qt6::Test Qt6::DBus)
        add_test(NAME media-session-choice COMMAND ${DBUS_RUN_SESSION} -- $<TARGET_FILE:media-session-choice-test>)
        # Reuse the existing protocol generation rather than register a second
        # custom command for the same scanner outputs.
        add_executable(clipboard-privacy-test tests/clipboard_privacy_test.cpp src/clipboard_history.cpp src/clipboard_history.h src/clip_images.cpp
            ${CMAKE_CURRENT_BINARY_DIR}/qwayland-fake-input.cpp
            ${CMAKE_CURRENT_BINARY_DIR}/qwayland-fake-input.h
            ${CMAKE_CURRENT_BINARY_DIR}/wayland-fake-input-protocol.c
            ${CMAKE_CURRENT_BINARY_DIR}/wayland-fake-input-client-protocol.h)
        target_include_directories(clipboard-privacy-test PRIVATE src ${CMAKE_CURRENT_BINARY_DIR})
        target_compile_definitions(clipboard-privacy-test PRIVATE QT_NO_KEYWORDS)
        target_link_libraries(clipboard-privacy-test PRIVATE Qt6::Test Qt6::Gui Qt6::DBus Qt6::Sql Qt6::WaylandClient KF6::GuiAddons PkgConfig::WAYLAND_CLIENT)
        add_test(NAME clipboard-privacy COMMAND ${DBUS_RUN_SESSION} -- $<TARGET_FILE:clipboard-privacy-test>)
        add_executable(keyboard-layout-test tests/keyboard_layout_test.cpp src/keyboard_layout.cpp src/keyboard_layout.h)
        target_include_directories(keyboard-layout-test PRIVATE src)
        target_link_libraries(keyboard-layout-test PRIVATE Qt6::Test Qt6::DBus)
        add_test(NAME keyboard-layout COMMAND ${DBUS_RUN_SESSION} -- $<TARGET_FILE:keyboard-layout-test>)
        add_executable(display-controls-test tests/display_controls_test.cpp src/session.cpp src/media_source.cpp
            src/system_readings.cpp src/quick_actions.cpp)
        target_include_directories(display-controls-test PRIVATE src)
        target_link_libraries(display-controls-test PRIVATE Qt6::Test Qt6::DBus Qt6::Concurrent KF6::ConfigCore)
        add_test(NAME display-controls COMMAND ${DBUS_RUN_SESSION} -- $<TARGET_FILE:display-controls-test>)
        add_executable(desktop-feed-test tests/desktop_feed_test.cpp src/desktop_feed.cpp)
        target_include_directories(desktop-feed-test PRIVATE src)
        target_link_libraries(desktop-feed-test PRIVATE Qt6::Test Qt6::DBus Qt6::Gui)
        add_test(NAME desktop-feed COMMAND ${DBUS_RUN_SESSION} -- $<TARGET_FILE:desktop-feed-test>)
        add_executable(workspace-integrations-test tests/workspace_integrations_test.cpp
            src/notch_overview.cpp src/build_status.cpp src/workspace_content.cpp src/browser_sessions.cpp src/app_launcher.cpp)
        target_include_directories(workspace-integrations-test PRIVATE src)
        target_compile_definitions(workspace-integrations-test PRIVATE QT_NO_KEYWORDS)
        target_link_libraries(workspace-integrations-test PRIVATE Qt6::Test Qt6::Gui Qt6::DBus Qt6::Concurrent
            Qt6::Network KF6::ConfigCore PkgConfig::GIO PkgConfig::LZ4)
        add_test(NAME workspace-integrations COMMAND ${DBUS_RUN_SESSION} -- $<TARGET_FILE:workspace-integrations-test>)
        set_tests_properties(workspace-integrations PROPERTIES TIMEOUT 20)
    endif()
    add_executable(island-services-test tests/island_services_test.cpp
        src/device_studio.cpp src/island_chat.cpp src/planner.cpp src/planner_ics.cpp src/day_log.cpp src/backup.cpp)
    target_include_directories(island-services-test PRIVATE src)
    target_link_libraries(island-services-test PRIVATE Qt6::Test Qt6::DBus Qt6::WebSockets Qt6::Gui Qt6::Concurrent)
    add_test(NAME island-services COMMAND island-services-test)
    add_executable(project-tab-health-test tests/project_tab_health_test.cpp
        src/workspace_content.cpp src/browser_sessions.cpp src/app_launcher.cpp)
    target_include_directories(project-tab-health-test PRIVATE src)
    target_compile_definitions(project-tab-health-test PRIVATE QT_NO_KEYWORDS)
    target_link_libraries(project-tab-health-test PRIVATE Qt6::Test Qt6::DBus Qt6::Concurrent
        Qt6::Network KF6::ConfigCore PkgConfig::GIO PkgConfig::LZ4)
    add_test(NAME project-tab-health COMMAND project-tab-health-test)
    set_tests_properties(project-tab-health PROPERTIES TIMEOUT 20)

    add_executable(profile-content-test tests/profile_content_test.cpp src/browser_sessions.cpp)
    target_include_directories(profile-content-test PRIVATE src)
    target_link_libraries(profile-content-test PRIVATE Qt6::Core PkgConfig::LZ4)
    add_test(NAME profile-content COMMAND profile-content-test)
    add_executable(file-search-lifecycle-test tests/file_search_lifecycle_test.cpp src/file_search.cpp src/file_search.h)
    target_include_directories(file-search-lifecycle-test PRIVATE src)
    target_link_libraries(file-search-lifecycle-test PRIVATE Qt6::Core Qt6::Gui Qt6::Test)
    add_test(NAME file-search-lifecycle COMMAND file-search-lifecycle-test)
    add_executable(process-mini-test tests/process_mini_test.cpp src/process_monitor.cpp src/process_monitor_linux.cpp src/process_monitor.h)
    target_include_directories(process-mini-test PRIVATE src)
    target_compile_definitions(process-mini-test PRIVATE QT_NO_KEYWORDS)
    target_link_libraries(process-mini-test PRIVATE Qt6::Core Qt6::Concurrent Qt6::Test)
    add_test(NAME process-mini COMMAND process-mini-test)

    add_executable(system-readings-test tests/system_readings_test.cpp src/system_readings.cpp)
    target_include_directories(system-readings-test PRIVATE src)
    target_link_libraries(system-readings-test PRIVATE Qt6::Core)
    add_test(NAME system-readings COMMAND system-readings-test)
    add_executable(session-origin-test tests/session_origin_test.cpp src/session_origin.cpp)
    target_include_directories(session-origin-test PRIVATE src)
    target_link_libraries(session-origin-test PRIVATE Qt6::Core Qt6::Sql)
    add_test(NAME session-origin COMMAND session-origin-test)
    add_executable(live-sources-test tests/live_sources_test.cpp
        src/live_jobs.cpp src/usage_limits.cpp src/limit_feed_transport.cpp src/limit_feed_transport.h src/cover_art.cpp src/approvals.cpp
        src/file_search.cpp src/exchange_rates.cpp src/game_mode.cpp src/media_source.cpp
        src/clip_images.cpp src/battery_info.cpp src/screen_tools.cpp src/notes.cpp src/screen_recorder.cpp src/recent_folder.cpp
        src/project_tools.cpp src/translator.cpp src/window_switcher.cpp src/icon_packs.cpp src/tray_items.cpp src/quick_actions.cpp
        src/lyrics.cpp src/emoji_book.cpp src/system_updates.cpp src/live_wallpaper.cpp src/shot_editor.cpp src/snap_zones.cpp src/gif_recorder.cpp
        src/dictation.cpp src/disk_space.cpp src/app_removal.cpp src/app_match.cpp src/window_icons.cpp src/time_limits.cpp src/sensors.cpp)
    qt_add_resources(live-sources-test test_addons PREFIX "/integration" BASE "integration"
        FILES integration/godot/plugin.cfg integration/godot/plugin.gd
            integration/switcher/metadata.json integration/switcher/contents/ui/main.qml integration/switcher/contents/ui/carousel.qml)
    qt_add_resources(live-sources-test test_wallpaper PREFIX "/integration" BASE "integration" FILES ${LIVE_WALLPAPER})
    target_include_directories(live-sources-test PRIVATE src)
    target_link_libraries(live-sources-test PRIVATE Qt6::Quick LayerShellQt::Interface KF6::GuiAddons KF6::Archive KF6::IconThemes KF6::ConfigCore Qt6::Concurrent Qt6::Sql Qt6::Gui Qt6::Network Qt6::DBus PkgConfig::GIO)
    add_test(NAME live-sources COMMAND live-sources-test)
    add_executable(token-counts-test tests/token_counts_test.cpp src/token_counts.cpp)
    target_include_directories(token-counts-test PRIVATE src)
    target_link_libraries(token-counts-test PRIVATE Qt6::Core)
    add_test(NAME token-counts COMMAND token-counts-test)
    add_executable(prompt-activity-test tests/prompt_activity_test.cpp
        src/prompt_activity.cpp src/gemini_sessions.cpp src/token_counts.cpp)
    target_include_directories(prompt-activity-test PRIVATE src)
    target_link_libraries(prompt-activity-test PRIVATE Qt6::Core)
    add_test(NAME prompt-activity COMMAND prompt-activity-test)
    add_executable(layout-projects-test tests/layout_projects_test.cpp
        src/layout_profiles.cpp src/workspace_content.cpp src/browser_sessions.cpp src/app_launcher.cpp)
    target_include_directories(layout-projects-test PRIVATE src)
    target_compile_definitions(layout-projects-test PRIVATE QT_NO_KEYWORDS)
    target_link_libraries(layout-projects-test PRIVATE Qt6::DBus Qt6::Concurrent Qt6::Network
        KF6::ConfigCore PkgConfig::GIO PkgConfig::LZ4)
    add_test(NAME layout-projects COMMAND layout-projects-test)

    find_program(PRIZMA_DBUS_RUN_SESSION dbus-run-session)
    if(PRIZMA_DBUS_RUN_SESSION)
        add_executable(kwin-desktop-toggle-test tests/kwin_desktop_toggle_test.cpp)
        target_include_directories(kwin-desktop-toggle-test PRIVATE src)
        target_compile_definitions(kwin-desktop-toggle-test PRIVATE QT_NO_KEYWORDS)
        target_link_libraries(kwin-desktop-toggle-test PRIVATE Qt6::DBus)
        add_test(NAME kwin-desktop-toggle COMMAND ${PRIZMA_DBUS_RUN_SESSION} -- $<TARGET_FILE:kwin-desktop-toggle-test>)
    endif()

    # Experiment only: explicitly build this target, never normal packages.
    add_executable(desktop-layer-probe EXCLUDE_FROM_ALL tests/desktop_layer_probe.cpp)
    target_compile_definitions(desktop-layer-probe PRIVATE
        PRIZMA_TEST_TRIAL_QML="${CMAKE_CURRENT_SOURCE_DIR}/ui/NativeTry.qml")
    target_link_libraries(desktop-layer-probe PRIVATE Qt6::Widgets Qt6::Quick Qt6::QuickControls2 LayerShellQt::Interface)

    add_executable(kwin-layout-probe tests/kwin_layout_probe.cpp src/layout_profiles.cpp
        src/workspace_content.cpp src/browser_sessions.cpp src/app_launcher.cpp)
    target_include_directories(kwin-layout-probe PRIVATE src)
    target_compile_definitions(kwin-layout-probe PRIVATE QT_NO_KEYWORDS)
    target_link_libraries(kwin-layout-probe PRIVATE Qt6::Widgets Qt6::DBus Qt6::Concurrent Qt6::Network
        KF6::ConfigCore PkgConfig::GIO PkgConfig::LZ4)
    qt_add_resources(kwin-layout-probe kwin_layout_probe PREFIX "/kwin"
        BASE "${CMAKE_CURRENT_SOURCE_DIR}/src/kwin" FILES src/kwin/window_layout.js)

    add_executable(session-route-probe tests/session_route_probe.cpp src/prompt_notifications.cpp src/session_origin.cpp
        src/layout_profiles.cpp src/workspace_content.cpp src/browser_sessions.cpp src/app_launcher.cpp
        src/token_usage.cpp src/token_counts.cpp src/prompt_activity.cpp src/gemini_sessions.cpp)
    target_include_directories(session-route-probe PRIVATE src)
    target_compile_definitions(session-route-probe PRIVATE QT_NO_KEYWORDS)
    target_link_libraries(session-route-probe PRIVATE Qt6::Gui Qt6::DBus Qt6::Concurrent Qt6::Network Qt6::Sql
        Qt6::WaylandClient PkgConfig::WAYLAND_CLIENT LayerShellQt::Interface KF6::ConfigCore KF6::WindowSystem PkgConfig::GIO PkgConfig::LZ4)
    qt_generate_wayland_protocol_client_sources(session-route-probe
        FILES ${CMAKE_CURRENT_SOURCE_DIR}/tests/fake-pointer.xml)
    qt_add_resources(session-route-probe session_route_probe PREFIX "/kwin"
        BASE "${CMAKE_CURRENT_SOURCE_DIR}/src/kwin" FILES src/kwin/window_layout.js)

endif()
