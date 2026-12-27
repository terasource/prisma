#include "output_meter.h"
#include "hub.h"
#include "comfort.h"
#include "desktop.h"
#include "cover_art.h"
#include "exchange_rates.h"
#include "steam_library.h"
#include "island_chat.h"
#include "notch_tools.h"
#include "notes.h"
#include "planner.h"
#include "recent_folder.h"
#include "token_usage.h"
#include "usage_limits.h"
#include "theme_pack_files.h"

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
            connect(dock, SIGNAL(fullscreenHiddenChanged()), this, SLOT(sync()));
            connect(dock, SIGNAL(inputAreaChanged()), this, SLOT(sync()));
            connect(screen, &QScreen::availableGeometryChanged, dock, [this] { sync(); });
        }
        sync();
    }
    void sync()
    {
        for (auto *dock : std::as_const(m_docks)) {
            dock->setMask(dock->property("inputArea").toRectF().toAlignedRect());
            dock->setVisible(!dock->property("fullscreenHidden").toBool());
        }
    }
private:
    QQmlComponent m_component;
    QQuickWindow *m_panel;
    QHash<QScreen *, QQuickWindow *> m_docks;
};
#endif

int main(int argc, char **argv)
{
    QApplication app(argc, argv);
    app.setOrganizationName("Prizma");
    const bool check = app.arguments().contains("--check-panels");
    app.setApplicationName(check ? "PrizmaTest" : "Prizma");
    app.setQuitOnLastWindowClosed(false);
    QQuickStyle::setStyle("Basic");
    QQuickWindow::setDefaultAlphaBuffer(true);
    std::unique_ptr<QLockFile> instance;
    // Native checks should never pick up stale PrizmaTest data from an earlier
    // run or write the user's registry/preferences. Use a fresh INI profile.
    std::unique_ptr<QTemporaryDir> checkProfile;
    if (check) {
        checkProfile = std::make_unique<QTemporaryDir>();
        if (!checkProfile->isValid()) return 5;
        QSettings::setDefaultFormat(QSettings::IniFormat);
        QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, checkProfile->filePath("user"));
        QSettings::setPath(QSettings::IniFormat, QSettings::SystemScope, checkProfile->filePath("system"));
        QStandardPaths::setTestModeEnabled(true);
        // Even test-mode cache locations are in the caller's home on Qt.
        // A check does not need to persist compiled QML between runs.
        qunsetenv("QML_FORCE_DISK_CACHE");
        qputenv("QML_DISABLE_DISK_CACHE", "1");
    } else {
        const auto folder = QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation);
        if (folder.isEmpty() || !QDir().mkpath(folder)) return 5;
        instance = std::make_unique<QLockFile>(folder + "/panel.lock");
        instance->setStaleLockTime(0);
        if (!instance->tryLock()) return instance->error() == QLockFile::LockFailedError ? 0 : 5;
        if (QSettings().value("notch/softwareRendering", false).toBool())
            QQuickWindow::setGraphicsApi(QSGRendererInterface::Software);
        Platform::prepare();
    }
#ifdef Q_OS_MACOS
    constexpr bool island = true;
#elif defined(Q_OS_WIN)
    constexpr bool island = false;
#else
    const bool island = app.arguments().contains("--island-only");
#endif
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
    NativeDesktop desktop(island, check);
    NativeSession session(check);
    Comfort comfort(check);
    NativeHub hub(check);
    NotchTools tools;
    Planner planner;
    IslandChat chat;
    Notes notes(check ? QString() : QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + "/notes.json");
    RecentFolder downloads(check ? QString() : QStandardPaths::writableLocation(QStandardPaths::DownloadLocation));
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
    ctx->setContextProperty("desktop", &desktop);
    ctx->setContextProperty("prizmaNative", &hub);
    ctx->setContextProperty("prizmaDesktopFeed", &hub);
    ctx->setContextProperty("prizmaLayouts", &desktop);
    ctx->setContextProperty("prizmaSession", &session);
    ctx->setContextProperty("prizmaQuick", &comfort);
    ctx->setContextProperty("prizmaClips", &session);
    ctx->setContextProperty("notchTools", &tools);
    ctx->setContextProperty("prizmaPlanner", &planner);
    ctx->setContextProperty("prizmaChat", &chat);
    ctx->setContextProperty("prizmaNotes", &notes);
    ctx->setContextProperty("prizmaDownloads", &downloads);
    ctx->setContextProperty("prizmaTokens", &tokens);
    ctx->setContextProperty("prizmaLimits", &limits);
    ctx->setContextProperty("prizmaThemePackFiles", &themePackFiles);
    ctx->setContextProperty("prizmaRates", &rates);
    ctx->setContextProperty("prizmaCover", &cover);
    engine.addImageProvider("desktop-icons", new Icons);
    engine.load(QUrl("qrc:/panel/Main.qml"));
    auto *panel = qobject_cast<QQuickWindow *>(engine.rootObjects().value(0));
    if (!panel) return 1;
    desktop.attach(panel);
#ifndef Q_OS_MACOS
    std::unique_ptr<Docks> docks;
    if (!island) {
        docks = std::make_unique<Docks>(engine, panel);
        if (!docks->valid()) return 2;
    }
#endif
    QTimer step;
    if (check) {
        panel->setProperty("reducedMotion", true);
        if (NativeSession::brightnessStep(36, {0, 10, 25, 50, 100}) != 25
            || NativeSession::brightnessStep(40, {0, 25, 50, 100}) != 50
            || NativeSession::brightnessStep(-1, {}) != 1
            || NativeSession::brightnessStep(200, {}) != 100)
            fail("Unexpected hardware brightness step");
        comfort.setBrightness(35);
        if (!comfort.valid()) fail("Invalid dimming layer");
        comfort.toggleNightLight();
        comfort.setWarmth(120);
        if (!comfort.valid() || comfort.warmth() != 100) fail("Invalid display tint");
        comfort.toggleNightLight();
        if (!comfort.valid()) fail("Dimming lost after disabling warm filter");
        comfort.setBrightness(100);
        if (!comfort.valid()) fail("Display tint did not close");
        hub.post("Timer", "Finished", "focus");
        if (hub.history().size() != 1 || !hub.history().first().toMap().value("actionable").toBool())
            fail("Notification history is unavailable");
        QStringList modes{"battery", "mixer", "overview", "dashboard", "notes", "calendar", "tools", "clipboard", "focus", "activity",
                          "sessions", "tokens", "downloads", "chat", "appearance", "controls"};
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
            panel->setProperty("mode", modes.takeFirst());
        });
        step.start(140);
    }
    return app.exec();
}
#ifndef Q_OS_MACOS
#include "main.moc"
#endif
