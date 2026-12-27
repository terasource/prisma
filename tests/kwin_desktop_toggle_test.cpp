#include "kwin_desktop_toggle.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QEventLoop>
#include <QTimer>
#include <cstdlib>
#include <iostream>

namespace {
void require(bool condition, const char *message)
{
    if (!condition) {
        std::cerr << message << '\n';
        std::exit(1);
    }
}

class FakeKWin final : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.KWin")
    Q_PROPERTY(bool showingDesktop READ showingDesktop)
public:
    bool state = true;
    int calls = 0;
    bool showingDesktop() const { return state; }
public Q_SLOTS:
    void showDesktop(bool show) { state = show; ++calls; }
};
}

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    auto fakeBus = QDBusConnection::connectToBus(QDBusConnection::SessionBus, QStringLiteral("prizma-fake-kwin"));
    require(fakeBus.isConnected(), "isolated fixture bus");
    FakeKWin fake;
    require(fakeBus.registerObject(QStringLiteral("/KWin"), &fake, QDBusConnection::ExportAllSlots | QDBusConnection::ExportAllProperties), "fake endpoint");
    KWinDesktopToggle request;
    require(!request.request(QStringLiteral("org.kde.KWin"), {}), "well-known name must not bypass owner check");
    auto run = [&](const QString &owner, bool expectSuccess, bool expectState) {
        QEventLoop loop;
        bool completed = false;
        require(request.request(owner, [&](bool success, bool state) {
            require(success == expectSuccess, "request result matches fixture");
            if (success) require(state == expectState, "verified the exact desired state");
            completed = true;
            loop.quit();
        }), "request accepted");
        require(request.pending(), "pending");
        require(!request.request(owner, {}), "no overlapping toggle");
        QTimer::singleShot(5000, &loop, &QEventLoop::quit);
        loop.exec();
        require(completed && !request.pending(), "request completed");
    };
    run(fakeBus.baseService(), true, false);
    require(fake.calls == 1 && !fake.state, "reads current true state, requests false exactly once");
    run(fakeBus.baseService(), true, true);
    require(fake.calls == 2 && fake.state, "second click restores exact inverse");
    run(QStringLiteral(":1.999999"), false, false);
    require(fake.calls == 2, "unavailable service does not call real desktop or fake");
}

#include "kwin_desktop_toggle_test.moc"
