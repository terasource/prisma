#include "output_meter.h"
#include "hub.h"
#include "comfort.h"
#include "desktop.h"
#include "cover_art.h"
#include "exchange_rates.h"
#include "steam_library.h"
#include "island_chat.h"
#include "notch_tools.h"
#include "file_suggestions.h"
#include "organizer_folder_listing.h"
#include "shot_editor.h"
#include "notes.h"
#include "planner.h"
#include "recent_folder.h"
#include "video_download.h"
#include "token_usage.h"
#include "usage_limits.h"
#include "theme_pack_files.h"
#include "startup_recovery.h"
#include "linux_host_policy.h"
#ifdef PRIZMA_LINUX_SHELL
#include "linux_shell.h"
#endif
#include "panel_performance_scenario.h"
#include "release_updates.h"
#include "remote_theme_catalog.h"
#ifdef Q_OS_WIN
#include "windows_process_monitor.h"
#elif defined(Q_OS_MACOS)
#include "mac_process_monitor.h"
#endif

#include <QtConcurrentRun>
#include <QDir>
#include <QLockFile>
#include <QFileIconProvider>
#include <QFileInfo>
#include <QFile>
#include <QApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQmlComponent>
#include <QQuickImageProvider>
#include <QQuickStyle>
#include <QScreen>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QCommandLineParser>

class Icons final : public QQuickImageProvider
{
public:
    Icons() : QQuickImageProvider(Pixmap) {}
    QPixmap requestPixmap(const QString &key, QSize *size, const QSize &requested) override
    {
        const auto id = QUrl::fromPercentEncoding(key.section('/', 1).toUtf8());
        QFileIconProvider provider;
        const auto icon = QFileInfo(id).isAbsolute() && id.endsWith(".png", Qt::CaseInsensitive) ? QIcon(id)
            : QFileInfo(id).isAbsolute() ? provider.icon(QFileInfo(id))
            : QIcon::fromTheme(id, provider.icon(QAbstractFileIconProvider::File));
        const auto image = icon.pixmap(requested.isValid() ? requested : QSize(48, 48));
        if (size) *size = image.size();
        return image;
    }
};

#ifndef Q_OS_MACOS
class Docks final : public QObject
{
    Q_OBJECT
public:
    Docks(QQmlEngine &engine, QQuickWindow *panel)
        : m_component(&engine, QUrl("qrc:/panel/BottomDock.qml")), m_panel(panel)
    {
        connect(qGuiApp, &QGuiApplication::screenAdded, this, &Docks::rebuild);
        connect(qGuiApp, &QGuiApplication::screenRemoved, this, &Docks::rebuild);
        connect(panel, &QWindow::screenChanged, this, &Docks::rebuild);
        connect(panel, SIGNAL(dockOnAllOutputsChanged()), this, SLOT(rebuild()));
        rebuild();
    }
    bool valid() const { return !m_docks.isEmpty(); }
private Q_SLOTS:
    void rebuild()
    {
        const auto screens = m_panel->property("dockOnAllOutputs").toBool()
            ? qGuiApp->screens() : QList<QScreen *>{m_panel->screen()};
        for (auto *screen : m_docks.keys())
            if (!screens.contains(screen)) delete m_docks.take(screen);
        for (auto *screen : screens) {
            if (!screen || m_docks.contains(screen)) continue;
            auto *object = m_component.createWithInitialProperties({{"island", QVariant::fromValue(m_panel)}});
            auto *dock = qobject_cast<QQuickWindow *>(object);
            if (!dock) {
                qWarning() << m_component.errors();
                delete object;
                continue;
            }
            dock->QObject::setParent(this);
            dock->setScreen(screen);
            m_docks[screen] = dock;
#ifdef PRIZMA_LINUX_SHELL
            if (LinuxShell::host() != LinuxHostPolicy::ExtraHost::Unsupported) {
                LinuxShell::configureSurface(dock, true);
                connect(dock, SIGNAL(atTopChanged()), this, SLOT(sync()));
                connect(dock, SIGNAL(placeChanged()), this, SLOT(sync()));
            }
#endif
            connect(dock, SIGNAL(fullscreenHiddenChanged()), this, SLOT(sync()));
            connect(dock, SIGNAL(outputHiddenChanged()), this, SLOT(sync()));
            connect(dock, SIGNAL(inputAreaChanged()), this, SLOT(sync()));
            connect(screen, &QScreen::availableGeometryChanged, dock, [this] { sync(); });
        }
        sync();
    }
    void sync()
    {
        for (auto *dock : std::as_const(m_docks)) {
#ifdef PRIZMA_LINUX_SHELL
            LinuxShell::updateSurface(dock, true);
#endif
            dock->setMask(dock->property("inputArea").toRectF().toAlignedRect());
            dock->setVisible(!dock->property("fullscreenHidden").toBool() && !dock->property("outputHidden").toBool());
        }
    }
private:
    QQmlComponent m_component;
    QQuickWindow *m_panel;
    QHash<QScreen *, QQuickWindow *> m_docks;
};
#endif

namespace {
int runTry(QApplication &app, bool island, bool checkPreview)
{
    // This preview uses only QML-owned fixtures. Do not construct a native
    // Desktop, Session, Hub, Comfort, token reader or any service context.
    app.setQuitOnLastWindowClosed(true);
    bool failed = false;
    QQmlApplicationEngine engine;
    if (checkPreview) QObject::connect(&engine, &QQmlEngine::warnings, &engine, [&failed](const QList<QQmlError> &rows) {
        for (const auto &row : rows) qWarning() << row.toString();
        failed = true;
    });
    engine.setInitialProperties({{"islandOnly", island}});
    engine.load(QUrl("qrc:/panel/NativeTry.qml"));
    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().value(0));
    if (!window) return 1;
    if (checkPreview) {
        QTimer::singleShot(100, &app, [window] { window->setProperty("themeId", "buzlu"); });
        QTimer::singleShot(250, &app, [&, window] {
            auto *volume = window->findChild<QObject *>("volumeSlider");
            if (!volume || volume->property("dialStyle").toBool()) { app.exit(3); return; }
            window->setProperty("themeId", "hale");
            // Exercise the real shared slider signal and its fixture callback.
            if (!QMetaObject::invokeMethod(volume, "adjusted", Q_ARG(int, 73))) { app.exit(3); return; }
            window->setProperty("mode", "activity");
        });
        QTimer::singleShot(400, &app, [&, window] {
            auto *media = window->findChild<QObject *>("mediaToggle");
            if (!media || !QMetaObject::invokeMethod(media, "clicked")) { app.exit(3); return; }
            window->setProperty("mode", "controls");
        });
        QTimer::singleShot(550, &app, [&, window] {
            if (!QMetaObject::invokeMethod(window, "openSampleBoard")) { app.exit(3); return; }
        });
        QTimer::singleShot(950, &app, [&, window] {
            auto *board = window->findChild<QObject *>("desktopOrganizerBoard");
            auto *volume = window->findChild<QObject *>("volumeSlider");
            auto *theme = window->findChild<QObject *>("tryThemePicker");
            const bool ready = board && board->property("visible").toBool() && window->property("organizerPreviewOnly").toBool()
                && volume && volume->property("dialStyle").toBool()
                && volume->property("reading").toInt() == 73 && !window->property("demoPlaying").toBool()
                && theme && theme->property("currentIndex").toInt() > 0 && window->property("islandOnly").toBool() == island
                && !engine.rootContext()->contextProperty("desktop").isValid()
                && !engine.rootContext()->contextProperty("prizmaSession").isValid()
                && !engine.rootContext()->contextProperty("prizmaQuick").isValid();
            QMetaObject::invokeMethod(window, "closeSampleBoard");
            app.exit(!failed && ready ? 0 : 3);
        });
    }
    return app.exec();
}
}

int main(int argc, char **argv)
{
    QElapsedTimer startupClock; startupClock.start();
#ifdef PRIZMA_LINUX_SHELL
    // Capture before Qt/libwayland may consume and unset the inherited fd.
    const bool inheritedWaylandSocket = qEnvironmentVariableIsSet("WAYLAND_SOCKET");
#endif
    QApplication app(argc, argv);
    app.setOrganizationName("Prizma"); // Stable settings identity.
    app.setApplicationDisplayName("Prisma");
    QCommandLineParser parser;
    parser.setApplicationDescription("Prisma native panel and non-invasive visual preview");
    parser.addHelpOption();
    const QCommandLineOption trial("try", "Open a visual-only sandbox with sample data; no desktop services or saved settings.");
    const QCommandLineOption tryCheck("check-try", "Exercise the sandbox and exit (requires --try).");
    const QCommandLineOption performanceScenario("perf-scenario", "Run isolated synthetic startup, idle and hover measurements on Linux.");
    const QCommandLineOption performanceLight("perf-light", "Light appearance in the performance scenario.");
    const QCommandLineOption checks("check-panels", "Exercise native panel layouts and exit.");
    const QCommandLineOption devices("check-devices", "Read available devices during panel checks.");
    const QCommandLineOption checkLog("check-log", "Write panel check errors to prizma-check.log.");
    const QCommandLineOption islandOption("island-only", "Use the island-only layout in the Linux native fixture.");
    const QCommandLineOption safe({"safe-mode", "restore"}, "Start with simple appearance without changing saved preferences.");
    const QCommandLineOption retry("normal-mode", "Explicitly retry the normal appearance after interrupted startup.");
    parser.addOptions({trial, tryCheck, performanceScenario, performanceLight, checks, devices, checkLog, islandOption, safe, retry});
    parser.process(app);
    const bool benchmarking = parser.isSet(performanceScenario);
    const bool check = parser.isSet(checks) || benchmarking;
#ifdef PRIZMA_LINUX_SHELL
    const bool liveLinux = !check && !parser.isSet(trial) && LinuxShell::selectHost(inheritedWaylandSocket);
    const bool qtOnlyLinux = !liveLinux;
#elif defined(Q_OS_LINUX)
    constexpr bool qtOnlyLinux = true;
#else
    constexpr bool qtOnlyLinux = false;
#endif
    const auto launch = LinuxHostPolicy::portableLaunch(qtOnlyLinux, check, parser.isSet(trial),
        parser.isSet(tryCheck), parser.isSet(safe) || parser.isSet(retry));
    const bool trying = launch == LinuxHostPolicy::PortableLaunch::Preview;
    if ((parser.isSet(performanceLight) && !benchmarking) || (benchmarking && (parser.isSet(checks)
        || parser.isSet(devices) || parser.isSet(checkLog) || QGuiApplication::platformName() != "offscreen"
        || !PanelPerformanceScenario::isolatedProfile()))) return 2;
#ifndef Q_OS_LINUX
    // RSS and process CPU measurement in this fixture are Linux-specific.
    if (benchmarking) return 2;
#endif
    if (launch == LinuxHostPolicy::PortableLaunch::Invalid || (check && trying) || (parser.isSet(tryCheck) && !trying)
        || ((parser.isSet(devices) || parser.isSet(checkLog)) && !check)
        || ((check || trying) && (parser.isSet(safe) || parser.isSet(retry)))
        || (parser.isSet(safe) && parser.isSet(retry))) {
        qWarning() << "Conflicting or unsupported launch modes. On Qt-only Linux use --try or --check-panels.";
        return 2;
    }
    if (qtOnlyLinux && trying && !parser.isSet(trial))
        qInfo() << "Linux: no verified supported live host; visual trial only, no desktop integration or saved settings.";
#ifdef PRIZMA_LINUX_SHELL
    app.setApplicationName(check ? "PrizmaTest" : trying ? "PrizmaTry" : "PrismaLinuxShell");
#else
    app.setApplicationName(check ? "PrizmaTest" : trying ? "PrizmaTry" : "Prizma");
#endif
    app.setQuitOnLastWindowClosed(false);
    QQuickStyle::setStyle("Basic");
    QQuickWindow::setDefaultAlphaBuffer(true);
#ifdef Q_OS_MACOS
    constexpr bool island = true;
#elif defined(Q_OS_WIN)
    constexpr bool island = false;
#else
    const bool island = parser.isSet(islandOption);
#endif
    std::unique_ptr<QLockFile> instance;
    std::unique_ptr<QSettings> recoverySettings;
    std::unique_ptr<StartupRecovery> recovery;
    // Native checks and visual trials never reuse the live profile or persist
    // a QML cache in the caller's home, even when another instance is running.
    std::unique_ptr<QTemporaryDir> checkProfile;
    if (check || trying) {
        checkProfile = std::make_unique<QTemporaryDir>();
        if (!checkProfile->isValid()) return 5;
        QSettings::setDefaultFormat(QSettings::IniFormat);
        QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, checkProfile->filePath("user"));
        QSettings::setPath(QSettings::IniFormat, QSettings::SystemScope, checkProfile->filePath("system"));
        QStandardPaths::setTestModeEnabled(true);
        qunsetenv("QML_FORCE_DISK_CACHE");
        qputenv("QML_DISABLE_DISK_CACHE", "1");
        if (trying) return runTry(app, island, parser.isSet(tryCheck));
    } else {
        const auto folder = QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation);
        if (folder.isEmpty() || !QDir().mkpath(folder)) return 5;
        instance = std::make_unique<QLockFile>(folder + "/panel.lock");
        instance->setStaleLockTime(0);
        if (!instance->tryLock()) return instance->error() == QLockFile::LockFailedError ? 0 : 5;
        recoverySettings = std::make_unique<QSettings>();
        recovery = std::make_unique<StartupRecovery>(*recoverySettings, parser.isSet(safe) ? StartupRecovery::Request::Safe
            : parser.isSet(retry) ? StartupRecovery::Request::Retry : StartupRecovery::Request::Normal);
        if (recovery->recovering()) qWarning() << "Startup interrupted; using safe mode. Run --normal-mode to retry.";
        if (recovery->safeMode() || recoverySettings->value("notch/softwareRendering", false).toBool())
            QQuickWindow::setGraphicsApi(QSGRendererInterface::Software);
        Platform::prepare();
    }
    const bool safeMode = recovery && recovery->safeMode();
    if (check && app.arguments().contains("--check-devices")) {
        // Read-only probes on the packaged app. Headless machines may have no endpoints.
        const auto metrics = Platform::readings();
        for (const auto key : {"volume", "battery", "memory"}) {
            if (!metrics.contains(key)) continue;
            const int value = metrics.value(key).toInt();
            if (value < 0 || value > 100) return 6;
        }
        const auto microphoneUsers = QtConcurrent::run(Platform::microphoneApps).result();
        qInfo() << "Active microphone clients" << microphoneUsers.size();
        const auto audio = QtConcurrent::run([] { return Platform::mixer({}); }).result();
        for (const auto &entry : audio.value("players").toList()) {
            const auto player = entry.toMap();
            const int value = player.value("volume", -1).toInt();
            if (player.value("indexes").toStringList().isEmpty() || value < 0 || value > 100) return 8;
        }
        const auto rows = QtConcurrent::run(Platform::displays).result();
        QSet<QString> ids;
        for (const auto &entry : rows) {
            const auto row = entry.toMap();
            const auto id = row.value("id").toString();
            const int value = row.value("value", -1).toInt();
            if (id.isEmpty() || ids.contains(id) || value < 0 || value > 100) return 7;
            ids.insert(id);
        }
        qInfo() << "Hardware probe: displays" << ids.size() << "metrics" << metrics.keys();
    }
    RemoteThemeCatalog remoteThemeCatalog(RemoteThemeCatalog::buildConfig(!check && !safeMode && !trying));
    ReleaseUpdates releaseUpdates(ReleaseUpdates::buildConfig(!check));
    NativeDesktop desktop(island, check);
    NativeSession session(check);
    Comfort comfort(check);
    NativeHub hub(check);
    NotchTools tools;
#ifdef Q_OS_WIN
    ProcessMonitor processes(!check && !safeMode && !trying && windowsProcessMonitorSupported(), readWindowsProcessFrame);
#elif defined(Q_OS_MACOS)
    const bool processAvailable = !check && !safeMode && !trying && macProcessMonitorSupported();
    ProcessMonitor processes(processAvailable, readMacProcessFrame, 2000, processAvailable && macProcessCpuSupported());
#endif
#if defined(Q_OS_WIN) || defined(Q_OS_MACOS)
    const auto processPrivacy = [&] { processes.setBlocked(tools.clipboardPrivate() || tools.presentationMode()); };
    QObject::connect(&tools, &NotchTools::clipboardPrivacyChanged, &processes, processPrivacy);
    processPrivacy();
#endif
    std::unique_ptr<FileSuggestions> fileSuggestions;
#if defined(Q_OS_WIN) || defined(Q_OS_MACOS)
    // Linux Qt-only previews are not regular native desktop hosts.
    if (!check && !safeMode && !trying)
        fileSuggestions = std::make_unique<FileSuggestions>();
#endif
    std::unique_ptr<OrganizerFolderListing> organizerFolderListing;
    if (fileSuggestions) {
        organizerFolderListing = std::make_unique<OrganizerFolderListing>();
        const auto folderGuard = [&tools, listing = organizerFolderListing.get()] {
            listing->setBlocked(tools.clipboardPrivate() || tools.presentationMode());
        };
        QObject::connect(&tools, &NotchTools::clipboardPrivacyChanged, organizerFolderListing.get(), folderGuard);
        folderGuard();
    }
    if (fileSuggestions) {
        const auto guard = [&tools, watcher = fileSuggestions.get()] {
            watcher->setPresentationMode(tools.clipboardPrivate() || tools.presentationMode());
        };
        QObject::connect(&tools, &NotchTools::clipboardPrivacyChanged, fileSuggestions.get(), guard);
        guard();
    }
    Planner planner;
    IslandChat chat;
    Notes notes(check ? QString() : QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + "/notes.json");
    RecentFolder downloads(check ? QString() : QStandardPaths::writableLocation(QStandardPaths::DownloadLocation));
#if defined(Q_OS_WIN) || defined(Q_OS_MACOS) || defined(PRIZMA_LINUX_SHELL)
    constexpr bool realVideoHost = true;
#else
    constexpr bool realVideoHost = false;
#endif
    VideoDownload videoDownload(QStandardPaths::writableLocation(QStandardPaths::DownloadLocation), realVideoHost && !check && !safeMode && !trying);
    const auto videoPrivacy = [&] { videoDownload.setBlocked(tools.clipboardPrivate() || tools.presentationMode()); };
    QObject::connect(&tools, &NotchTools::clipboardPrivacyChanged, &videoDownload, videoPrivacy);
    videoPrivacy();
    TokenUsage tokens(!check, false);
    UsageLimits limits(!check);
    ThemePackFiles themePackFiles;
    ExchangeRates rates(!check);
    CoverArt cover;
    bool failed = false;
    QFile diagnostics("prizma-check.log");
    if (check && app.arguments().contains("--check-log")
        && !diagnostics.open(QIODevice::WriteOnly | QIODevice::Truncate)) return 4;
    auto fail = [&](const QString &message) {
        failed = true;
        if (diagnostics.isOpen()) diagnostics.write(message.toUtf8() + '\n');
        else fprintf(stderr, "%s\n", qPrintable(message));
    };
    SteamLibrary steam(!check);
    OutputMeter outputMeter(!check);
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty("prizmaOutputMeter", &outputMeter);
    engine.rootContext()->setContextProperty("prizmaSteam", &steam);
    if (check) QObject::connect(&engine, &QQmlEngine::warnings, &engine, [&fail](const QList<QQmlError> &errors) {
        for (const auto &error : errors)
            fail(error.toString());
    });
    auto *ctx = engine.rootContext();
    ctx->setContextProperty("prizmaSafeMode", safeMode);
    ctx->setContextProperty("prizmaReleaseUpdates", &releaseUpdates);
    ctx->setContextProperty("prizmaRemoteThemeCatalog", &remoteThemeCatalog);
#if defined(Q_OS_WIN) || defined(Q_OS_MACOS)
    ctx->setContextProperty("prizmaProcesses", &processes);
#endif
    ctx->setContextProperty("desktop", &desktop);
    ctx->setContextProperty("prizmaNative", &hub);
    ctx->setContextProperty("prizmaDesktopFeed", &hub);
    ctx->setContextProperty("prizmaLayouts", &desktop);
    ctx->setContextProperty("prizmaSession", &session);
    ctx->setContextProperty("prizmaQuick", &comfort);
    ctx->setContextProperty("prizmaClips", &session);
    ctx->setContextProperty("prizmaShots", nullptr);
    ctx->setContextProperty("notchTools", &tools);
    ctx->setContextProperty("prizmaFileSuggestions", fileSuggestions.get());
    ctx->setContextProperty("prizmaOrganizerFolderListing", organizerFolderListing.get());
    ctx->setContextProperty("prizmaPlanner", &planner);
    ctx->setContextProperty("prizmaChat", &chat);
    ctx->setContextProperty("prizmaNotes", &notes);
    ctx->setContextProperty("prizmaDownloads", &downloads);
    ctx->setContextProperty("prizmaVideoDownload", &videoDownload);
    ctx->setContextProperty("prizmaTokens", &tokens);
    ctx->setContextProperty("prizmaLimits", &limits);
    ctx->setContextProperty("prizmaThemePackFiles", &themePackFiles);
    ctx->setContextProperty("prizmaRates", &rates);
    ctx->setContextProperty("prizmaCover", &cover);
    engine.addImageProvider("desktop-icons", new Icons);
    engine.load(QUrl("qrc:/panel/Main.qml"));
    const auto qmlReadyMs = startupClock.elapsed();
    auto *panel = qobject_cast<QQuickWindow *>(engine.rootObjects().value(0));
    if (!panel) return 1;
    desktop.attach(panel);
    auto *shots = new ShotEditor(engine, panel, 1.0, panel);
    shots->setBlocked(!tools.stashAvailable());
    QObject::connect(&tools, &NotchTools::clipboardPrivacyChanged, shots,
                     [&tools, shots] { shots->setBlocked(!tools.stashAvailable()); });
    ctx->setContextProperty("prizmaShots", shots);
#ifndef Q_OS_MACOS
    std::unique_ptr<Docks> docks;
    if (!island) {
        docks = std::make_unique<Docks>(engine, panel);
        if (!docks->valid()) return 2;
    }
#endif
    // Leave the marker armed if QML or dock creation failed above. A crashed
    // safe launch cannot accidentally clear the original interrupted startup.
    if (recovery && recovery->armed()) {
        auto finish = [&recovery] { if (!recovery->finish()) qWarning() << "Could not clear startup marker"; };
        QObject::connect(&app, &QCoreApplication::aboutToQuit, &app, finish);
        QTimer::singleShot(15000, &app, finish);
    }
    QTimer step;
    if (benchmarking) {
        panel->setProperty("lowEffects", parser.isSet(performanceLight));
        new PanelPerformanceScenario(*panel, startupClock, qmlReadyMs);
    } else if (check) {
        panel->setProperty("reducedMotion", true);
        QTemporaryDir screenshotFixture;
        QImage synthetic(100, 80, QImage::Format_ARGB32);
        synthetic.fill(Qt::darkCyan);
        const auto fixtureFile = screenshotFixture.filePath("fixture.png");
        if (!screenshotFixture.isValid() || !synthetic.save(fixtureFile)
            || !shots->preview(QUrl::fromLocalFile(fixtureFile)) || !shots->edit(QUrl::fromLocalFile(fixtureFile)))
            fail("Portable screenshot preview/editor unavailable");
        shots->setBlocked(true);
        if (shots->preview(QUrl::fromLocalFile(fixtureFile)) || shots->copy(QUrl::fromLocalFile(fixtureFile))
            || shots->discard(QUrl::fromLocalFile(fixtureFile)))
            fail("Screenshot private-mode guard is unavailable");
        shots->setBlocked(!tools.stashAvailable());
        if (QGuiApplication::platformName() == u"offscreen") {
            // Offscreen runs cannot and must not attempt to capture the real desktop.
            if (shots->nativeCaptureAvailable()) fail("Native screen capture enabled in offscreen test");
            QString failure;
            const auto connection = QObject::connect(shots, &ShotEditor::captureFailed, &app,
                [&failure](const QString &reason) { failure = reason; });
            shots->captureCurrentScreen();
            QObject::disconnect(connection);
            if (!shots->blocked() && (failure != u"unsupported" || shots->hasTemporaryCaptures()))
                fail("Unsupported capture must not create any image");
        }
        if (NativeSession::brightnessStep(36, {0, 10, 25, 50, 100}) != 25
            || NativeSession::brightnessStep(40, {0, 25, 50, 100}) != 50
            || NativeSession::brightnessStep(-1, {}) != 1
            || NativeSession::brightnessStep(200, {}) != 100)
            fail("Unexpected hardware brightness step");
#ifdef PRIZMA_LINUX_SHELL
        comfort.setBrightness(35);
        comfort.toggleNightLight();
        comfort.setWarmth(100);
        if (!comfort.valid() || comfort.softwareDimmer()) fail("Portable Linux must not create display tint layers");
#else
        comfort.setBrightness(35);
        if (!comfort.valid()) fail("Invalid dimming layer");
        comfort.toggleNightLight();
        comfort.setWarmth(120);
        if (!comfort.valid() || comfort.warmth() != 100) fail("Invalid display tint");
        comfort.toggleNightLight();
        if (!comfort.valid()) fail("Dimming lost after disabling warm filter");
        comfort.setBrightness(100);
        if (!comfort.valid()) fail("Display tint did not close");
#endif
        hub.post("Timer", "Finished", "focus");
        if (hub.history().size() != 1 || !hub.history().first().toMap().value("actionable").toBool())
            fail("Notification history is unavailable");
        QStringList modes{"battery", "mixer", "overview", "dashboard", "notes", "calendar", "tools", "clipboard", "focus", "activity",
                          "sessions", "mail", "tokens", "downloads", "chat", "appearance", "updates", "controls"};
        if (!island) modes << "windows" << "search";
        QObject::connect(&step, &QTimer::timeout, &app, [&, modes]() mutable {
            if (modes.isEmpty()) {
                if (island && (panel->property("wingsShown").toBool() || !panel->property("islandShown").toBool()))
                    fail("Expected a visible island without side widgets");
                if (!panel->mask().contains(QPoint(panel->width() / 2, 18)) || panel->mask().contains(QPoint(0, 100)))
                    fail("Invalid panel input mask");
                app.exit(failed ? 3 : 0);
                return;
            }
            if (panel->property("mode").toString() == "updates") {
                auto *card = panel->findChild<QObject *>("prizmaReleaseCard");
                auto *button = panel->findChild<QObject *>("prizmaReleaseCheck");
                if (!card || !button || button->property("visible").toBool() || releaseUpdates.state() != "disabled")
                    fail("Release metadata card must be present and disabled in native checks");
            }
            panel->setProperty("mode", modes.takeFirst());
        });
        step.start(140);
    }
    const int result = app.exec();
    return benchmarking && failed ? 3 : result;
}
#ifndef Q_OS_MACOS
#include "main.moc"
#endif
