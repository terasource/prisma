#include "linux_host_policy.h"
#include <QCoreApplication>
#include <QTest>

class LinuxHostPolicyTest final : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void onlyNativeWaylandWithKWinOwner()
    {
        using namespace LinuxHostPolicy;
        QCOMPARE(kdeHost("wayland", "KDE", true, true), Host::KdeWayland);
        QCOMPARE(kdeHost("wayland-egl", "Plasma", true, true), Host::KdeWayland);
        QCOMPARE(kdeHost("wayland", "", true, true), Host::KdeWayland);
        QCOMPARE(kdeHost("wayland", "Unknown", true, true), Host::KdeWayland);
        QCOMPARE(kdeHost("wayland", "GNOME:Hyprland", true, true), Host::OtherDesktop);
        QCOMPARE(kdeHost("wayland", "KDE", true, false), Host::NoKWin);
        QCOMPARE(kdeHost("wayland", "KDE", false, false), Host::NoSessionBus);
        QCOMPARE(kdeHost("xcb", "KDE", true, true), Host::NotWayland);
        QCOMPARE(kdeHost("offscreen", "KDE", true, true), Host::NotWayland);
        QCOMPARE(kdeHost("fake-wayland", "KDE", true, true), Host::NotWayland);
    }
    void contradictoryDesktopClaimsFailClosed()
    {
        using namespace LinuxHostPolicy;
        // A KDE token cannot erase a competing compositor identity, even
        // when a KWin owner exists on the (possibly shared) session bus.
        QCOMPARE(kdeHost("wayland", "KDE:GNOME", true, true), Host::OtherDesktop);
        QCOMPARE(kdeHost("wayland", "Hyprland:KDE", true, true), Host::OtherDesktop);
        QCOMPARE(kdeHost("wayland-egl", "Plasma:SWAY", true, true), Host::OtherDesktop);
        QCOMPARE(kdeHost("wayland", " KDE : Gnome ", true, true), Host::OtherDesktop);
        QCOMPARE(kdeHost("wayland", "KDE:Plasma", true, true), Host::KdeWayland);
        QCOMPARE(kdeHost("wayland", "custom:KDE", true, true), Host::KdeWayland);
        QCOMPARE(kdeHost("wayland", "KDE-custom", true, true), Host::KdeWayland);
    }
    void exactQtPlatformKeys()
    {
        using namespace LinuxHostPolicy;
        QCOMPARE(kdeHost("wayland-brcm", "KDE", true, true), Host::KdeWayland);
        QCOMPARE(kdeHost("wayland-", "KDE", true, true), Host::NotWayland);
        QCOMPARE(kdeHost("wayland-fake", "KDE", true, true), Host::NotWayland);
        QCOMPARE(kdeHost("wayland-egl-wrapper", "KDE", true, true), Host::NotWayland);
    }
    void staticRejectedHostDiagnostics()
    {
        using namespace LinuxHostPolicy;
        QCOMPARE(QString::fromLatin1(description(Host::NotWayland)), QStringLiteral("Qt is not using a recognized native Wayland backend"));
        QCOMPARE(QString::fromLatin1(description(Host::NoSessionBus)), QStringLiteral("no connected session bus"));
        QCOMPARE(QString::fromLatin1(description(Host::NoKWin)), QStringLiteral("no existing KWin owner on the session bus"));
        QCOMPARE(QString::fromLatin1(description(Host::OtherDesktop)), QStringLiteral("desktop identity explicitly conflicts with KDE"));
        // Untrusted desktop text is not reflected in any diagnostic.
        QCOMPARE(QString::fromLatin1(description(kdeHost("wayland", "KDE:GNOME:some-secret-label", true, true))),
                 QStringLiteral("desktop identity explicitly conflicts with KDE"));
    }
    void qtOnlyLinuxDoesNotStartNormalHost()
    {
        using namespace LinuxHostPolicy;
        QCOMPARE(portableLaunch(true, false, false, false, false), PortableLaunch::Preview);
        QCOMPARE(portableLaunch(true, true, false, false, false), PortableLaunch::Check);
        QCOMPARE(portableLaunch(true, false, true, false, false), PortableLaunch::Preview);
        QCOMPARE(portableLaunch(true, false, false, false, true), PortableLaunch::Invalid);
        QCOMPARE(portableLaunch(true, false, false, true, false), PortableLaunch::Invalid);
        QCOMPARE(portableLaunch(false, false, false, false, false), PortableLaunch::Native);
        QCOMPARE(portableLaunch(false, false, false, false, true), PortableLaunch::Native);
    }
};
QTEST_GUILESS_MAIN(LinuxHostPolicyTest)
#include "linux_host_policy_test.moc"
