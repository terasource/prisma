#pragma once
#include <QString>
#include <QStringList>

// Pure startup policy, intentionally independent of compositor and DBus APIs.
namespace LinuxHostPolicy {
enum class Host { KdeWayland, NotWayland, NoSessionBus, NoKWin, OtherDesktop };
inline bool wayland(const QString &qpa)
{
    return qpa == u"wayland" || qpa.startsWith(u"wayland-");
}
inline bool explicitlyOtherDesktop(const QString &desktop)
{
    const auto names = desktop.toLower().split(u':', Qt::SkipEmptyParts);
    if (names.contains(QStringLiteral("kde")) || names.contains(QStringLiteral("plasma")))
        return false;
    // Unknown/empty identity is not sufficient to reject real KWin (nested
    // test sessions and custom session launchers often omit this variable).
    for (const auto &name : names) {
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
