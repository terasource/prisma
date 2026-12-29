// Runs only inside tests/kwin_session_route_smoke.py's private compositor.
#include "layout_profiles.h"
#include "prompt_notifications.h"
#include "token_usage.h"
#include "qwayland-fake-pointer.h"

#include <LayerShellQt/Window>

#include <QElapsedTimer>
#include <QDateTime>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusVariant>
#include <QDBusVirtualObject>
#include <QSettings>
#include <QTemporaryDir>
#include <QTimer>
#include <QFile>
#include <QGuiApplication>
#include <QRasterWindow>
#include <QPainter>
#include <QThread>
#include <QtWaylandClient/QWaylandClientExtension>

#include <cstdio>
#include <functional>

namespace {
class Fixture final : public QRasterWindow
{
public:
    std::function<void()> clicked;

protected:
    void mouseReleaseEvent(QMouseEvent *) override { if (clicked) clicked(); }
    void paintEvent(QPaintEvent *) override { QPainter(this).fillRect(QRect(QPoint(), size()), Qt::darkBlue); }
};

// A silent, synthetic MPRIS session for the private compositor tests.
class MediaFixture final : public QDBusVirtualObject
{
public:
    explicit MediaFixture(QString marker) : m_marker(std::move(marker)) {}
    QString introspect(const QString &) const override { return {}; }
    bool handleMessage(const QDBusMessage &message, const QDBusConnection &bus) override {
        if (message.member() == u"Get" && message.interface() == u"org.freedesktop.DBus.Properties") {
            bus.send(message.createReply(QVariant::fromValue(QDBusVariant(QStringLiteral("prisma-fixture")))));
            return true;
        }
        if (message.member() == u"GetAll" && message.interface() == u"org.freedesktop.DBus.Properties") {
            const bool changed = QFile::exists(m_marker);
            const QVariantMap metadata{{"xesam:title", changed ? "Second fixture" : "First fixture"},
                {"xesam:artist", QStringList{"Fixture artist"}}, {"mpris:length", qint64(120000000)},
                {"mpris:trackid", QVariant::fromValue(QDBusObjectPath(changed ? "/track/two" : "/track/one"))}};
            const QVariantMap state{{"Metadata", metadata}, {"Position", qint64(30000000)},
                {"PlaybackStatus", "Playing"}, {"CanControl", true}, {"CanPlay", true}, {"CanPause", true},
                {"CanSeek", true}, {"CanGoNext", true}, {"CanGoPrevious", true}};
            bus.send(message.createReply(QVariant::fromValue(state)));
            return true;
        }
        if (message.interface() == u"org.mpris.MediaPlayer2.Player") {
            std::fputs("UNEXPECTED COMMAND\n", stdout);
            std::fflush(stdout);
            bus.send(message.createReply());
            return true;
        }
        return false;
    }
private:
    QString m_marker;
};

class FakeInput final : public QWaylandClientExtensionTemplate<FakeInput>, public QtWayland::org_kde_kwin_fake_input
{
public:
    FakeInput() : QWaylandClientExtensionTemplate(4) { initialize(); }
};

bool waitFor(const std::function<bool()> &condition, int timeout = 6000)
{
    QElapsedTimer elapsed;
    elapsed.start();
    while (elapsed.elapsed() < timeout) {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 30);
        if (condition())
            return true;
        QThread::msleep(10);
    }
    return false;
}

QString activeApp(LayoutProfiles &layouts)
{
    // A fresh query, so the result is KWin's current state and not the action's own answer.
    waitFor([&] { return !layouts.busy(); });
    layouts.refreshWindows({});
    waitFor([&] { return !layouts.busy(); });
    for (const auto &value : layouts.windowMenu().value("windows").toList()) {
        if (value.toMap().value("active").toBool())
            return value.toMap().value("app").toString();
    }
    return {};
}
bool verifyAgentFeed(TokenUsage &tokens, LayoutProfiles &layouts)
{
    QSettings().remove(QStringLiteral("panel/agentStatusFile"));
    PromptNotifications optionalFeed(tokens, layouts, true);
    const auto *poll = optionalFeed.findChild<QTimer *>(QStringLiteral("agentFeedPoll"));
    if (!poll || poll->isActive() || optionalFeed.agentFeedEnabled()) return false;
    QTemporaryDir fixture;
    QFile data(fixture.filePath(QStringLiteral("agents.json")));
    const auto now = QDateTime::currentMSecsSinceEpoch();
    const auto body = QString(R"({"version":1,"agents":[{"id":"fixture","label":"Worker","state":"running","updatedAt":%1,"provider":"codex","task":"Tests"}]})").arg(now).toUtf8();
    if (!fixture.isValid() || !data.open(QIODevice::WriteOnly) || data.write(body) != body.size()) return false;
    data.close();
    if (!optionalFeed.chooseAgentFeed(QUrl::fromLocalFile(data.fileName())) || !poll->isActive()
        || optionalFeed.agentFeedStatus() != u"ready" || optionalFeed.activities().size() != 1) return false;
    optionalFeed.setAgentFeedBlocked(true);
    if (poll->isActive() || !optionalFeed.agentFeedEnabled() || optionalFeed.agentFeedStatus() != u"blocked"
        || !optionalFeed.activities().isEmpty() || optionalFeed.chooseAgentFeed(QUrl::fromLocalFile(data.fileName()))) return false;
    // A fresh controller created while privacy is already active must not read the saved source.
    {
        PromptNotifications blocked(tokens, layouts, true, true);
        const auto *blockedPoll = blocked.findChild<QTimer *>(QStringLiteral("agentFeedPoll"));
        if (!blockedPoll || blockedPoll->isActive() || blocked.agentFeedStatus() != u"blocked" || !blocked.activities().isEmpty()) return false;
    }
    optionalFeed.setAgentFeedBlocked(false);
    if (!poll->isActive() || optionalFeed.agentFeedStatus() != u"ready" || optionalFeed.activities().size() != 1) return false;
    optionalFeed.removeAgentFeed();
    return !poll->isActive() && !optionalFeed.agentFeedEnabled() && optionalFeed.agentFeedStatus() == u"disabled";
}

}

int main(int argc, char **argv)
{
    if (qEnvironmentVariable("PRIZMA_KWIN_LAYOUT_SMOKE") != u"private"
        || !qEnvironmentVariable("XDG_RUNTIME_DIR").contains(QStringLiteral("prizma-dock-smoke-")))
        return 2;
    QGuiApplication app(argc, argv);
    if (argc == 2 && qstrcmp(argv[1], "--agent-feed-only") == 0) {
        LayoutProfiles layouts(false);
        TokenUsage tokens(false, false);
        const bool ok = verifyAgentFeed(tokens, layouts);
        std::fputs(ok ? "Agent feed lifecycle/privacy PASS\n" : "Agent feed lifecycle/privacy FAIL\n", stderr);
        return ok ? 0 : 3;
    }
    if (argc == 3 && qstrcmp(argv[1], "--media-fixture") == 0) {
        auto bus = QDBusConnection::sessionBus();
        MediaFixture fixture(QString::fromLocal8Bit(argv[2]));
        if (!bus.registerVirtualObject("/org/mpris/MediaPlayer2", &fixture)
            || !bus.registerService("org.mpris.MediaPlayer2.prismaFixture")) return 3;
        std::fputs("ready\n", stdout);
        std::fflush(stdout);
        return app.exec();
    }
    if (argc == 3) {
        app.setDesktopFileName(QString::fromLocal8Bit(argv[2]));
        Fixture window;
        window.setTitle(app.desktopFileName());
        window.resize(500, 350);
        if (app.desktopFileName() == u"maximized")
            window.showMaximized();
        else
            window.show();
        return app.exec();
    }
    if (argc > 3 && qstrcmp(argv[1], "--pointer") == 0) {
        // Steps: "left x y", "right x y", "shaky x y" (a right click that drifts) "hover x y" "glide x y", "tap x y" (glide, then click), "flick x ms", "key code state" or "wait ms 0".
        FakeInput input;
        if (!waitFor([&] { return input.isActive(); }))
            return 3;
        input.authenticate(QStringLiteral("prizma-pointer-test"), QStringLiteral("private smoke test"));
        const auto pause = [](int time) { waitFor([] { return false; }, time); };
        // Start from a known corner; an earlier run may have left the pointer anywhere.
        input.pointer_motion(wl_fixed_from_int(-9000), wl_fixed_from_int(-9000));
        QPoint position;
        for (int i = 2; i + 2 < argc; i += 3) {
            const QByteArray step(argv[i]);
            const QPoint target(atoi(argv[i + 1]), atoi(argv[i + 2]));
            if (step == "wait") {
                pause(target.x());
                continue;
            }
            if (step == "key") { // "key code 1" holds a key down, "key code 0" lets it go.
                input.keyboard_key(target.x(), target.y());
                pause(120);
                continue;
            }
            if (step == "flick") { // Touches the top edge at x for y milliseconds, then leaves at once.
                input.pointer_motion(wl_fixed_from_int(-9000), wl_fixed_from_int(-9000));
                input.pointer_motion(wl_fixed_from_int(target.x()), wl_fixed_from_int(300));
                pause(60);
                input.pointer_motion(0, wl_fixed_from_int(-300));
                pause(target.y());
                input.pointer_motion(0, wl_fixed_from_int(300));
                position = {target.x(), 300};
                pause(1300);
                continue;
            }
            if (step == "press" || step == "release") { // Holds the button over the steps in between.
                input.button(0x110, step == "press" ? 1 : 0);
                pause(200);
                continue;
            }
            if (step == "drag") { // From wherever the pointer is, with the button held.
                input.button(0x110, 1);
                pause(450); // A hand settles before it pulls, and a busy computer needs the time.
                const auto from = position;
                for (int part = 1; part <= 20; ++part) {
                    const QPoint next = from + (target - from) * part / 20;
                    input.pointer_motion(wl_fixed_from_int(next.x() - position.x()), wl_fixed_from_int(next.y() - position.y()));
                    position = next;
                    pause(25);
                }
                pause(250);
                input.button(0x110, 0);
                pause(400);
                continue;
            }
            if (step == "glide" || step == "tap") { // Moves there the way a hand does, from wherever the pointer is.
                const auto from = position;
                for (int part = 1; part <= 24; ++part) {
                    const QPoint next = from + (target - from) * part / 24;
                    input.pointer_motion(wl_fixed_from_int(next.x() - position.x()), wl_fixed_from_int(next.y() - position.y()));
                    position = next;
                    pause(12);
                }
                if (step == "tap") {
                    input.button(0x110, 1);
                    pause(50);
                    input.button(0x110, 0);
                }
                pause(500);
                continue;
            }
            position = target;
            input.pointer_motion(wl_fixed_from_int(-9000), wl_fixed_from_int(-9000));
            input.pointer_motion(wl_fixed_from_int(atoi(argv[i + 1])), wl_fixed_from_int(atoi(argv[i + 2])));
            pause(step == "hover" ? 900 : 150);
            if (step != "hover") {
                const uint button = step == "left" ? 0x110 : 0x111;
                input.button(button, 1);
                pause(50);
                if (step == "shaky")
                    input.pointer_motion(wl_fixed_from_int(14), 0);
                pause(20);
                input.button(button, 0);
                pause(350);
            }
        }
        return 0;
    }
    const auto link = qEnvironmentVariable("PRIZMA_LINK_LOG");
    const auto session = QStringLiteral("11111111-2222-4333-8444-555555555555");
    LayoutProfiles layouts(true);
    TokenUsage tokens(false, false);
    if (!verifyAgentFeed(tokens, layouts)) return 3;
    PromptNotifications notifications(tokens, layouts, false);
    if (!waitFor([&] { return layouts.available(); }))
        return 3;
    // Like the real panel, this surface takes the keyboard when it is clicked.
    Fixture panel;
    panel.resize(300, 120);
    auto *layer = LayerShellQt::Window::get(&panel);
    layer->setLayer(LayerShellQt::Window::LayerTop);
    layer->setAnchors({LayerShellQt::Window::AnchorTop, LayerShellQt::Window::AnchorLeft});
    layer->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityOnDemand);
    panel.show();
    FakeInput input;
    if (!waitFor([&] { return input.isActive() && panel.isExposed(); })) {
        std::fputs("FAIL: no private input device\n", stderr);
        return 3;
    }
    input.authenticate(QStringLiteral("prizma-route-test"), QStringLiteral("private smoke test"));
    int opened = 0;
    int clicks = 0;
    panel.clicked = [&] {
        ++clicks;
        opened += notifications.openSession("Claude Code", session, {});
    };
    const auto click = [&] {
        input.pointer_motion(wl_fixed_from_int(-9000), wl_fixed_from_int(-9000));
        input.pointer_motion(wl_fixed_from_int(60), wl_fixed_from_int(50));
        waitFor([] { return false; }, 150);
        input.button(0x110, 1);
        input.button(0x110, 0);
        const int before = clicks;
        return waitFor([&] { return clicks > before; }, 2000);
    };
    const auto browserInFront = [&] {
        // Asked again until it is there: on a busy computer the window may not be listed yet the first time.
        for (int attempt = 0; attempt < 6; ++attempt) {
            activeApp(layouts);
            for (const auto &value : layouts.windowMenu().value("windows").toList()) {
                if (value.toMap().value("app").toString() == u"browser")
                    layouts.focusWindow(value.toMap().value("id").toString(), {});
            }
            if (waitFor([&] { return activeApp(layouts) == u"browser"; }, 1500))
                return true;
        }
        return false;
    };
    if (!browserInFront()) {
        std::fputs("FAIL: the browser fixture is not in front\n", stderr);
        return 1;
    }
    for (int attempt = 0; attempt < 2; ++attempt) {
        QFile::remove(link);
        if (attempt)
            layouts.refreshWindows({}); // The dock's poll is running when the button is clicked.
        const int before = opened;
        if (!click() || opened == before) {
            std::fprintf(stderr, "FAIL: the session was not opened after %d clicks\n", clicks);
            return 1;
        }
        QFile log(link);
        if (!waitFor([&] { return log.exists() && log.size() > 0; }) || !log.open(QIODevice::ReadOnly)
            || log.readAll().trimmed() != "t3code://threads/env-1/thread-1") {
            std::fputs("FAIL: the thread link did not reach T3 Code\n", stderr);
            return 1;
        }
        waitFor([] { return false; }, 2500);
        const auto active = activeApp(layouts);
        if (active != u"com.t3tools.t3code") {
            std::fprintf(stderr, "FAIL: attempt %d left %s in front (%s)\n", attempt + 1, qPrintable(active),
                         qPrintable(layouts.windowStatus()));
            return 1;
        }
        if (!browserInFront())
            return 1;
    }
    std::puts("PASS: opening a T3 Code session sends its thread link and raises the window");
    return 0;
}
