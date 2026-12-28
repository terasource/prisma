#pragma once
#include <QString>
#include <QStringList>
#include <QSet>

// Pure startup policy, intentionally independent of compositor and DBus APIs.
namespace LinuxHostPolicy {
enum class Host { KdeWayland, NotWayland, NoSessionBus, NoKWin, OtherDesktop };
inline bool wayland(const QString &qpa)
{
    // Qt's native Wayland platform plugin advertises these exact keys.
    // Unknown prefixed plugins must not be treated as a verified host.
    return qpa == u"wayland" || qpa == u"wayland-egl" || qpa == u"wayland-brcm";
}
inline bool explicitlyOtherDesktop(const QString &desktop)
{
    const auto names = desktop.toLower().split(u':', Qt::SkipEmptyParts);
    // Unknown/empty identity is not sufficient to reject real KWin (nested
    // test sessions and custom session launchers often omit this variable).
    // But a known contradictory token wins even alongside KDE/Plasma: the
    // bus may also be shared by nested or unrelated desktop sessions.
    for (const auto &rawName : names) {
        const auto name = rawName.trimmed();
        if (name == u"gnome" || name == u"hyprland" || name == u"sway" || name == u"xfce"
                || name == u"cinnamon" || name == u"mate" || name == u"cosmic" || name == u"lxqt"
                || name == u"budgie" || name == u"niri" || name == u"weston" || name == u"wayfire")
            return true;
    }
    return false;
}
inline Host kdeHost(const QString &qpa, const QString &desktop, bool connected, bool kwinOwner)
{
    if (!wayland(qpa)) return Host::NotWayland;
    if (explicitlyOtherDesktop(desktop)) return Host::OtherDesktop;
    if (!connected) return Host::NoSessionBus;
    if (!kwinOwner) return Host::NoKWin;
    return Host::KdeWayland;
}

// Static, bounded diagnostics; never include session names or bus details.
inline const char *description(Host host)
{
    switch (host) {
    case Host::KdeWayland: return "KDE Wayland startup checks passed";
    case Host::NotWayland: return "Qt is not using a recognized native Wayland backend";
    case Host::NoSessionBus: return "no connected session bus";
    case Host::NoKWin: return "no existing KWin owner on the session bus";
    case Host::OtherDesktop: return "desktop identity explicitly conflicts with KDE";
    }
    return "unsupported Linux host";
}

// Additional backends are explicit and independent of the KDE host.
// A compositor identity without the matching protocol is not sufficient.
enum class ExtraHost { Unsupported, Hyprland, Sway, X11 };
inline bool independentWaylandProbeAllowed(bool inheritedSocket, bool currentSocket)
{
    // libwayland consumes WAYLAND_SOCKET during connection. A later probe
    // cannot prove it has the same display as Qt if an inherited fd was used.
    return !inheritedSocket && !currentSocket;
}
inline ExtraHost additionalHost(const QString &qpa, const QString &desktop, const QString &sessionType,
                                bool layerShell, bool hyprland, bool sway, bool ewmh,
                                bool independentWaylandConnection = true)
{
    QSet<QString> identities;
    for (const auto &token : desktop.toLower().split(u':', Qt::SkipEmptyParts)) {
        const auto name = token.trimmed();
        if (name == u"hyprland" || name == u"sway" || name == u"gnome" || name == u"xfce")
            identities.insert(name);
        else if (name == u"cinnamon" || name == u"x-cinnamon") identities.insert(QStringLiteral("cinnamon"));
        else if (name == u"kde" || name == u"plasma") identities.insert(QStringLiteral("kde"));
        else if (name == u"mate" || name == u"cosmic" || name == u"lxqt" || name == u"budgie"
                 || name == u"niri" || name == u"weston" || name == u"wayfire")
            identities.insert(name);
    }
    if (identities.size() != 1) return ExtraHost::Unsupported;
    const auto name = *identities.cbegin();
    if (wayland(qpa) && sessionType == u"wayland" && layerShell && independentWaylandConnection) {
        if (name == u"hyprland" && hyprland) return ExtraHost::Hyprland;
        if (name == u"sway" && sway) return ExtraHost::Sway;
    }
    if (qpa == u"xcb" && sessionType == u"x11" && ewmh
        && (name == u"gnome" || name == u"xfce" || name == u"cinnamon"))
        return ExtraHost::X11;
    return ExtraHost::Unsupported;
}

enum class PortableLaunch { Native, Preview, Check, Invalid };
inline PortableLaunch portableLaunch(bool qtOnlyLinux, bool check, bool trial, bool tryCheck, bool recoveryFlag)
{
    if ((check && trial) || (tryCheck && !trial) || ((check || trial) && recoveryFlag))
        return PortableLaunch::Invalid;
    if (check) return PortableLaunch::Check;
    if (trial) return PortableLaunch::Preview;
    // The Qt-only Linux backend contains intentional stubs. It may never
    // create a normal persisted native host, even with a recovery flag.
    if (qtOnlyLinux) return recoveryFlag ? PortableLaunch::Invalid : PortableLaunch::Preview;
    return PortableLaunch::Native;
}
}
