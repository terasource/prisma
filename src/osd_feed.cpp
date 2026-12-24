#include "osd_feed.h"

#include <KConfig>
#include <KConfigGroup>
#include <QDBusConnection>

namespace {
const auto file = QStringLiteral("plasmarc");
const auto group = QStringLiteral("OSD");
const auto choice = QStringLiteral("panel/replaceOsd");
const auto borrowed = QStringLiteral("runtime/hidOsd");
}

OsdFeed::OsdFeed(bool live, QObject *parent) : QObject(parent), m_live(live)
{
    if (!live)
        return;
    auto bus = QDBusConnection::sessionBus();
    const auto service = QStringLiteral("org.kde.plasmashell");
    const auto path = QStringLiteral("/org/kde/osdService");
    const auto interface = QStringLiteral("org.kde.osdService");
    bus.connect(service, path, interface, QStringLiteral("osdProgress"), this, SIGNAL(progress(QString,int,int,QString)));
    bus.connect(service, path, interface, QStringLiteral("osdText"), this, SIGNAL(message(QString,QString)));
    m_replaces = m_settings.value(choice, true).toBool();
    // An earlier run that was killed may have left Plasma's box off; that is still ours to undo.
    m_hidden = m_settings.value(borrowed, false).toBool();
    applyDesktopSetting(m_replaces);
}

OsdFeed::~OsdFeed()
{
    if (m_live)
        applyDesktopSetting(false);
}

void OsdFeed::setReplacesDesktop(bool value)
{
    if (value == m_replaces)
        return;
    m_replaces = value;
    m_settings.setValue(choice, value);
    if (m_live)
        applyDesktopSetting(value);
    Q_EMIT replacesDesktopChanged();
}

void OsdFeed::applyDesktopSetting(bool hidden)
{
    KConfig config(file, KConfig::SimpleConfig);
    auto settings = config.group(group);
    if (hidden && !m_hidden) {
        // Someone who had already turned the box off keeps it that way when Prizma ends.
        if (!settings.readEntry("Enabled", true))
            return;
        settings.writeEntry("Enabled", false);
    } else if (!hidden && m_hidden) {
        settings.deleteEntry("Enabled");
    } else {
        return;
    }
    config.sync();
    m_hidden = hidden;
    m_settings.setValue(borrowed, hidden);
    m_settings.sync();
}
