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
    void supportedExperimentalShellsRequireProtocolAndHostProof()
    {
        using namespace LinuxHostPolicy;
        QCOMPARE(additionalHost("wayland", "Hyprland", "wayland", true, true, false, false), ExtraHost::Hyprland);
        QCOMPARE(additionalHost("wayland-egl", "Sway", "wayland", true, false, true, false), ExtraHost::Sway);
        QCOMPARE(additionalHost("xcb", "XFCE", "x11", false, false, false, true), ExtraHost::X11);
        QCOMPARE(additionalHost("xcb", "X-Cinnamon", "x11", false, false, false, true), ExtraHost::X11);
        QCOMPARE(additionalHost("xcb", "ubuntu:GNOME", "x11", false, false, false, true), ExtraHost::X11);
        QCOMPARE(additionalHost("wayland", "GNOME", "wayland", true, true, true, true), ExtraHost::Unsupported);
        QCOMPARE(additionalHost("wayland", "Hyprland:KDE", "wayland", true, true, false, false), ExtraHost::Unsupported);
        QCOMPARE(additionalHost("wayland", "Sway:Hyprland", "wayland", true, true, true, false), ExtraHost::Unsupported);
        QCOMPARE(additionalHost("wayland", "Hyprland", "wayland", false, true, false, false), ExtraHost::Unsupported);
        QCOMPARE(additionalHost("wayland", "Hyprland", "wayland", true, false, false, false), ExtraHost::Unsupported);
        QCOMPARE(additionalHost("xcb", "XFCE", "wayland", false, false, false, true), ExtraHost::Unsupported);
        QCOMPARE(additionalHost("xcb", "XFCE", "x11", false, false, false, false), ExtraHost::Unsupported);
        QCOMPARE(additionalHost("offscreen", "Hyprland", "wayland", true, true, false, false), ExtraHost::Unsupported);
    }
    void inheritedWaylandSocketDisablesIndependentProbe()
    {
        using namespace LinuxHostPolicy;
        // The environment may be consumed by Qt before host selection. Both
        // startup-captured and currently-present flags must prohibit the probe.
        QVERIFY(independentWaylandProbeAllowed(false, false));
        QVERIFY(!independentWaylandProbeAllowed(true, false));
        QVERIFY(!independentWaylandProbeAllowed(false, true));
        QVERIFY(!independentWaylandProbeAllowed(true, true));
        QCOMPARE(additionalHost("wayland", "Hyprland", "wayland", true, true, false, false, false), ExtraHost::Unsupported);
        QCOMPARE(additionalHost("wayland", "Sway", "wayland", true, false, true, false, false), ExtraHost::Unsupported);
        QCOMPARE(additionalHost("xcb", "XFCE", "x11", false, false, false, true, false), ExtraHost::X11);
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
