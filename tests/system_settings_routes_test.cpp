#include "system_settings_routes.h"
#include <QDebug>
#include <QSet>

int main()
{
    using namespace SystemSettings;
    bool ok = true;
    const auto check = [&](bool result, const char *message) { if (!result) { qCritical() << message; ok = false; } };
    const auto all = [](const auto &, const auto &) { return true; };
    const auto *display = find("display", Host::Kde);
    check(display && target(*display, Host::Kde) == "kcm_kscreen", "fixed KDE module");
    const auto *sound = find("sound", Host::Windows);
    check(sound && target(*sound, Host::Windows) == "ms-settings:sound", "fixed Windows URI");
    check(!find("display", Host::Mac) && find("startup", Host::Mac) && find("general", Host::Mac), "macOS only documented routes");
    check(!find("update", Host::Kde) && !find("desktops", Host::Windows), "host unsupported routes rejected");
    for (const auto host : {Host::Kde, Host::Windows, Host::Mac}) {
        QSet<QString> ids;
        for (const auto &entry : commands(host, all)) {
            const auto row = entry.toMap();
            const auto id = row.value("id").toString();
            check(!ids.contains(id) && !id.isEmpty() && !row.value("aliases").toStringList().isEmpty(), "route id and aliases unique");
            check(!row.contains("target") && !row.contains("uri") && !row.contains("args"), "UI never receives raw destinations");
            check(find(id, host), "advertised route resolves on correct host");
            ids.insert(id);
        }
        for (const auto &bad : {"", "../display", "display ", "Display", "display;calc", "ms-settings:display",
                                "ms-settings:sound?device=evil", "kcm_kscreen", "file:///tmp/script", "https://example.com"}) {
            check(!find(QString::fromLatin1(bad), host), "arbitrary destination and malformed ID rejected");
        }
    }
    const auto filtered = commands(Host::Kde, [](const auto &, const auto &target) { return target == "general"; });
    check(filtered.size() == 1 && filtered.first().toMap().value("id") == "general", "missing platform capabilities excluded");
    return ok ? 0 : 1;
}
