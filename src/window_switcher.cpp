#include "window_switcher.h"

#include <KConfigGroup>
#include <KSharedConfig>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDir>
#include <QFile>
#include <QSaveFile>
#include <QSettings>
#include <QStandardPaths>

namespace {
const QString layout = QStringLiteral("prizma");
const QString previous = QStringLiteral("panel/switcherBefore");

QString place()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/kwin/tabbox/") + layout;
}
}

WindowSwitcher::WindowSwitcher(bool live, QObject *parent) : QObject(parent), m_live(live)
{
    // A new version brings its own drawing.
    if (live && enabled())
        install(place());
}

bool WindowSwitcher::install(const QString &folder)
{
    for (const auto *name : {"metadata.json", "contents/ui/main.qml"}) {
        QFile source(QStringLiteral(":/integration/switcher/") + QLatin1String(name));
        const auto path = folder + u'/' + QLatin1String(name);
        if (!source.open(QIODevice::ReadOnly) || !QDir().mkpath(QFileInfo(path).path()))
            return false;
        const auto content = source.readAll();
        if (QFile known(path); known.open(QIODevice::ReadOnly) && known.readAll() == content)
            continue;
        QSaveFile target(path);
        if (!target.open(QIODevice::WriteOnly) || target.write(content) != content.size() || !target.commit())
            return false;
    }
    return true;
}

bool WindowSwitcher::enabled() const
{
    if (!m_live)
        return false;
    const auto config = KSharedConfig::openConfig(QStringLiteral("kwinrc"), KConfig::NoGlobals);
    config->reparseConfiguration();
    return config->group(QStringLiteral("TabBox")).readEntry("LayoutName") == layout;
}

void WindowSwitcher::setEnabled(bool wanted)
{
    if (!m_live || wanted == enabled() || (wanted && !install(place())))
        return;
    auto group = KSharedConfig::openConfig(QStringLiteral("kwinrc"), KConfig::NoGlobals)->group(QStringLiteral("TabBox"));
    QSettings settings;
    if (wanted) {
        settings.setValue(previous, group.readEntry("LayoutName"));
        group.writeEntry("LayoutName", layout);
    } else {
        const auto before = settings.value(previous).toString();
        if (before.isEmpty())
            group.deleteEntry("LayoutName");
        else
            group.writeEntry("LayoutName", before);
        settings.remove(previous);
    }
    KSharedConfig::openConfig(QStringLiteral("kwinrc"), KConfig::NoGlobals)->syncNow();
    QDBusConnection::sessionBus().asyncCall(QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/KWin"),
        QStringLiteral("org.kde.KWin"), QStringLiteral("reconfigure")), 2000);
    Q_EMIT enabledChanged();
}
