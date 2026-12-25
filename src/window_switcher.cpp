#include "window_switcher.h"

#include <KConfigGroup>
#include <KSharedConfig>
#include <QCryptographicHash>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDir>
#include <QFile>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSettings>
#include <QStandardPaths>

namespace {
const QString previous = QStringLiteral("panel/switcherBefore");
const QString highlightBefore = QStringLiteral("panel/switcherHighlightBefore");

QString shelf()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/kwin/tabbox/");
}

QString chosen()
{
    const auto config = KSharedConfig::openConfig(QStringLiteral("kwinrc"), KConfig::NoGlobals);
    config->reparseConfiguration();
    return config->group(QStringLiteral("TabBox")).readEntry("LayoutName");
}

void announce()
{
    KSharedConfig::openConfig(QStringLiteral("kwinrc"), KConfig::NoGlobals)->syncNow();
    QDBusConnection::sessionBus().asyncCall(QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/KWin"),
        QStringLiteral("org.kde.KWin"), QStringLiteral("reconfigure")), 2000);
}

bool ours(const QString &name)
{
    static const QRegularExpression pattern(QStringLiteral("^prizma(?:_[0-9a-f]{8})?$"));
    return pattern.match(name).hasMatch();
}
}

QString WindowSwitcher::layoutName()
{
    QFile drawing(QStringLiteral(":/integration/switcher/contents/ui/main.qml"));
    const auto content = drawing.open(QIODevice::ReadOnly) ? drawing.readAll() : QByteArray();
    return QStringLiteral("prizma_") + QString::fromLatin1(QCryptographicHash::hash(content, QCryptographicHash::Sha256).toHex().left(8));
}

WindowSwitcher::WindowSwitcher(bool live, QObject *parent) : QObject(parent), m_live(live)
{
    // A new version brings its own drawing.
    if (live && enabled() && chosen() != layoutName() && install(shelf() + layoutName()))
        choose();
    if (live && enabled() && !QSettings().contains(highlightBefore)) {
        keepWindowsVisible();
        announce();
    }
}

// KWin would fade every window but the chosen one, and a display without it would show the bare desktop.
void WindowSwitcher::keepWindowsVisible()
{
    auto group = KSharedConfig::openConfig(QStringLiteral("kwinrc"), KConfig::NoGlobals)->group(QStringLiteral("TabBox"));
    QSettings().setValue(highlightBefore, group.readEntry("HighlightWindows", true));
    group.writeEntry("HighlightWindows", false);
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
    return ours(chosen());
}

void WindowSwitcher::setEnabled(bool wanted)
{
    if (!m_live || wanted == enabled() || (wanted && !install(shelf() + layoutName())))
        return;
    auto group = KSharedConfig::openConfig(QStringLiteral("kwinrc"), KConfig::NoGlobals)->group(QStringLiteral("TabBox"));
    QSettings settings;
    if (wanted) {
        settings.setValue(previous, group.readEntry("LayoutName"));
        keepWindowsVisible();
        choose();
        Q_EMIT enabledChanged();
        return;
    } else {
        const auto before = settings.value(previous).toString();
        if (before.isEmpty())
            group.deleteEntry("LayoutName");
        else
            group.writeEntry("LayoutName", before);
        group.writeEntry("HighlightWindows", settings.value(highlightBefore, true).toBool());
        settings.remove(previous);
        settings.remove(highlightBefore);
    }
    announce();
    Q_EMIT enabledChanged();
}

void WindowSwitcher::choose()
{
    KSharedConfig::openConfig(QStringLiteral("kwinrc"), KConfig::NoGlobals)->group(QStringLiteral("TabBox")).writeEntry("LayoutName", layoutName());
    announce();
    // Earlier drawings are of no use to anyone.
    const auto known = QDir(shelf()).entryList({QStringLiteral("prizma*")}, QDir::Dirs | QDir::NoSymLinks);
    for (const auto &name : known) {
        if (ours(name) && name != layoutName())
            QDir(shelf() + name).removeRecursively();
    }
}
