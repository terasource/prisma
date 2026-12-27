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
