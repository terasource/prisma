// Test-only executable: explicitly synthetic board and isolated Wayland.
#include <LayerShellQt/Window>
#include <QApplication>
#include <QDir>
#include <QFileInfo>
#include <QJSValue>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QScreen>
#include <QTimer>
#include <memory>
#include <cstdio>

namespace {
bool isolatedProfile()
{
    // This fixture intentionally accepts only the test wrapper's private
    // virtual compositor socket and freshly-created profile directories.
    const QFileInfo root(qEnvironmentVariable("PRIZMA_DESKTOP_LAYER_TEST_ROOT"));
    const auto base = root.canonicalFilePath();
    if (base.isEmpty() || root.isSymLink() || !root.isDir()
        || !root.fileName().startsWith("prizma-dock-smoke-")
        || root.absolutePath() != QDir::tempPath()
        || qEnvironmentVariableIsSet("DISPLAY")
        || qEnvironmentVariableIsSet("WAYLAND_SOCKET")
        || qEnvironmentVariable("WAYLAND_DISPLAY") != "prizma-board-smoke"
        || qEnvironmentVariable("QT_QPA_PLATFORM") != "wayland") return false;
    for (const auto &[key, dir] : {
             std::pair{"HOME", "home"}, {"XDG_CONFIG_HOME", "config"}, {"XDG_DATA_HOME", "data"},
             {"XDG_CACHE_HOME", "cache"}, {"XDG_STATE_HOME", "state"}, {"XDG_RUNTIME_DIR", "runtime"}}) {
        const QFileInfo path(qEnvironmentVariable(key));
        if (!path.isDir() || path.isSymLink() || path.canonicalFilePath() != base + '/' + dir) return false;
    }
    return true;
}
}

int main(int argc, char **argv)
{
    if (argc != 2 || QByteArray(argv[1]) != "--private-desktop-fixture" || !isolatedProfile()) {
        qWarning("Desktop layer probe requires the isolated KWin smoke wrapper.");
        return 2;
    }
    QApplication app(argc, argv);
    app.setApplicationName("PrizmaDesktopLayerTest");
    app.setDesktopFileName("prizma-board-layer-fixture");
    app.setQuitOnLastWindowClosed(false);
    QQuickStyle::setStyle("Basic");
    QQuickWindow::setDefaultAlphaBuffer(true);
    QScreen *target = nullptr;
    for (auto *screen : app.screens()) {
        if (screen->name() == "Virtual-1") {
            if (target) return 2;
            target = screen;
        }
    }
    if (!target || app.screens().size() != 2 || !app.platformName().startsWith("wayland")) return 2;

    QQmlEngine engine;
    bool failed = false;
    QObject::connect(&engine, &QQmlEngine::warnings, &app, [&failed](const QList<QQmlError> &rows) {
        for (const auto &row : rows) qWarning() << row.toString();
        failed = true;
    });
    // Reuse the actual sample board and Today UI. Its provider is purely QML
    // and exposes neither real files, device services nor persistent settings.
    QQmlComponent component(&engine, QUrl::fromLocalFile(QStringLiteral(PRIZMA_TEST_TRIAL_QML)));
    std::unique_ptr<QObject> fixture(component.createWithInitialProperties({{"islandOnly", false}, {"visible", false}}));
    auto *sample = qobject_cast<QQuickWindow *>(fixture.get());
    if (!sample) {
        qWarning() << component.errors();
        return 1;
    }
    auto *board = sample->findChild<QQuickWindow *>("desktopOrganizerBoard");
    if (!board || sample->isVisible() || board->isVisible() || !sample->property("organizerPreviewOnly").toBool())
        return 1;
    board->setScreen(target);
    board->setFlags(Qt::FramelessWindowHint);
    board->resize(880, 600);
    auto *surface = LayerShellQt::Window::get(board);
    // A distinct scope: never impersonate the system desktop or a dock.
    surface->setScope("prizma-board-layer-fixture");
    surface->setScreen(target);
    surface->setLayer(LayerShellQt::Window::LayerBottom);
    surface->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop) | LayerShellQt::Window::AnchorRight);
    surface->setMargins(QMargins(0, 20, 20, 0));
    surface->setExclusiveZone(0);
    surface->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
    surface->setActivateOnShow(false);
    surface->setCloseOnDismissed(true);
    QObject::connect(&app, &QGuiApplication::screenRemoved, board, [board, target](QScreen *removed) {
        // Never migrate this fixture to an unrequested output.
        if (removed == target) board->close();
    });
    bool ready = false;
    QTimer probe;
    probe.setInterval(80);
    QObject::connect(&probe, &QTimer::timeout, &app, [&] {
        if (!board->isExposed()) return;
        probe.stop();
        auto *today = board->findChild<QObject *>("boardToday");
        const auto groups = board->property("groups");
        const auto list = groups.canConvert<QJSValue>() ? groups.value<QJSValue>().toVariant().toList() : groups.toList();
        if (failed || list.size() != 3 || !board->property("todayVisible").toBool()
            || !today || !QMetaObject::invokeMethod(today, "clicked")
            || sample->property("organizerTodaySide").toString() != "left") {
            std::fprintf(stderr, "BOARD_FAILED warning=%d groups=%lld today=%d actual=%s\n", failed,
                         static_cast<long long>(list.size()), board->property("todayVisible").toBool(),
                         qPrintable(sample->property("organizerTodaySide").toString()));
            app.exit(1);
            return;
        }
        ready = true;
        std::fputs("BOARD_READY synthetic groups=3 Today moved locally\n", stderr);
    });
    QObject::connect(board, &QQuickWindow::visibleChanged, &app, [&] {
        if (!board->isVisible() && ready) {
            std::fputs("BOARD_CLOSED\n", stderr);
            app.exit(failed ? 1 : 0);
        }
    });
    probe.start();
    QTimer::singleShot(40000, &app, [&] { app.exit(3); });
    board->show(); // never raise/requestActivate()
    const int result = app.exec();
    return failed ? 1 : result;
}
