#pragma once
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

namespace SystemSettings {
enum class Host { Kde, Windows, Mac };
struct Route {
    QString id, label, icon;
    QStringList aliases;
    QString kde, windows, mac;
};

// Fixed identifiers only. Search input and user-provided URLs never become
// executable names, arguments, module IDs, or URI components.
inline const QList<Route> &routes()
{
    static const QList<Route> items{
        {"general", "Sistem Ayarları", "gear", {"system settings","sistem ayarlari","os settings","isletim sistemi ayarlari"}, "", "ms-settings:", "general"},
        {"display", "Ekran ayarları", "windows", {"display settings","monitor settings","ekran ayarlari","monitor ayarlari"}, "kcm_kscreen", "ms-settings:display", {}},
        {"sound", "Ses ayarları", "volume", {"sound settings","audio settings","ses ayarlari"}, "kcm_pulseaudio", "ms-settings:sound", {}},
        {"network", "Ağ ayarları", "wifi", {"network settings","internet settings","ag ayarlari","internet ayarlari"}, "kcm_networkmanagement", "ms-settings:network-status", {}},
        {"bluetooth", "Bluetooth ayarları", "bluetooth", {"bluetooth","bluetooth settings","bluetooth ayarlari"}, "kcm_bluetooth", "ms-settings:bluetooth", {}},
        {"power", "Güç ayarları", "battery", {"power settings","sleep settings","guc ayarlari","uyku ayarlari"}, "kcm_powerdevilprofilesconfig", "ms-settings:powersleep", {}},
        {"startup", "Başlangıç uygulamaları", "apps", {"startup apps","startup settings","login items","autostart","baslangic uygulamalari","giris ogeleri","otomatik baslat"}, "kcm_autostart", "ms-settings:startupapps", "startup"},
        {"notifications", "Bildirim ayarları", "bell", {"notification settings","notifications settings","bildirim ayarlari"}, "kcm_notifications", "ms-settings:notifications", {}},
        {"appearance", "Masaüstü görünümü", "appearance", {"desktop appearance","personalization settings","desktop theme","masaustu gorunumu","kisilestirme ayarlari"}, "kcm_lookandfeel", "ms-settings:personalization", {}},
        {"keyboard", "Klavye ayarları", "gear", {"keyboard settings","klavye ayarlari"}, "kcm_keyboard", {}, {}},
        {"shortcuts", "Klavye kısayolları", "gear", {"keyboard shortcuts","shortcut settings","klavye kisayollari","kisayol ayarlari"}, "kcm_keys", {}, {}},
        {"mouse", "Fare ayarları", "gear", {"mouse settings","fare ayarlari"}, "kcm_mouse", "ms-settings:mousetouchpad", {}},
        {"desktops", "Sanal masaüstü ayarları", "layouts", {"virtual desktop settings","sanal masaustu ayarlari"}, "kcm_kwin_virtualdesktops", {}, {}},
        {"update", "Windows Update", "refresh", {"windows update","windows updates","windows guncelleme"}, {}, "ms-settings:windowsupdate", {}}
    };
    return items;
}
inline QString target(const Route &route, Host host)
{
    switch(host) {
    case Host::Kde: return route.id == "general" ? QStringLiteral("general") : route.kde;
    case Host::Windows: return route.windows;
    case Host::Mac: return route.mac;
    }
    return {};
}
inline const Route *find(const QString &exactId, Host host)
{
    for (const auto &route : routes())
        if (route.id == exactId && !target(route, host).isEmpty()) return &route;
    return nullptr;
}
template<class Available> QVariantList commands(Host host, Available available)
{
    QVariantList result;
    for (const auto &route : routes()) {
        if (const auto destination = target(route, host); !destination.isEmpty() && available(route, destination))
            result.append(QVariantMap{{"id", route.id}, {"label", route.label}, {"icon", route.icon}, {"aliases", route.aliases}});
    }
    return result;
}
}
