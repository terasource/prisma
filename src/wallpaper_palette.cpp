#include "wallpaper_palette.h"

#include <KConfig>
#include <KConfigGroup>
#include <QColor>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImageReader>
#include <QScreen>
#include <QStandardPaths>
#include <QtConcurrent/QtConcurrentRun>
#include <QUrl>

#include <array>
#include <cmath>
#include <limits>

namespace {
constexpr auto shellService = "org.kde.plasmashell";
constexpr auto shellObject = "/PlasmaShell";
const auto configName = QStringLiteral("plasma-org.kde.plasma.desktop-appletsrc");

QDBusMessage plasmaCall(const QString &method, uint screen)
{
    auto call = QDBusMessage::createMethodCall(QString::fromLatin1(shellService), QString::fromLatin1(shellObject),
                                               QStringLiteral("org.kde.PlasmaShell"), method);
    call << screen;
    return QDBusConnection::sessionBus().call(call, QDBus::Block, 250);
}

QString localPath(const QString &value)
{
    const auto url = QUrl(value);
    const auto path = url.isLocalFile() ? url.toLocalFile() : value;
    return QFileInfo(path).isAbsolute() ? path : QString();
}

QString chooseImage(const QString &path, qreal aspect)
{
    if (!QFileInfo(path).isDir()) {
        return path;
    }
    const QDir folder(path);
    const QDir dark(folder.filePath(QStringLiteral("contents/images_dark")));
    const QDir light(folder.filePath(QStringLiteral("contents/images")));
    const QDir images = dark.exists() ? dark : light.exists() ? light : folder;
    QString closest;
    qreal distance = std::numeric_limits<qreal>::max();
    for (const auto &filename : images.entryList(QDir::Files | QDir::Readable, QDir::Size)) {
        const auto image = images.filePath(filename);
        const auto size = QImageReader(image).size();
        if (size.isEmpty()) {
            continue;
        }
        const auto difference = std::abs(std::log((qreal(size.width()) / size.height()) / aspect));
        if (difference < distance) {
            distance = difference;
            closest = image;
        }
    }
    return closest;
}

QColor mix(const QColor &base, const QColor &color, qreal weight)
{
    return QColor::fromRgbF(base.redF() + (color.redF() - base.redF()) * weight,
                            base.greenF() + (color.greenF() - base.greenF()) * weight,
                            base.blueF() + (color.blueF() - base.blueF()) * weight);
}

QColor glassShade(const QColor &color)
{
    const auto shade = mix(QColor("#131313"), color, 0.48);
    const auto lightness = 0.2126 * shade.redF() + 0.7152 * shade.greenF() + 0.0722 * shade.blueF();
    return lightness > 0.23 ? mix(QColor(Qt::black), shade, 0.23 / lightness) : shade;
}

QColor sample(const QImage &image, qreal start, qreal end)
{
    std::array<double, 3> channels{};
    int count = 0;
    for (int y = 0; y < qMax(1, image.height() / 5); ++y) {
        for (int x = qRound(start * image.width()); x < qMax(1, qRound(end * image.width())); ++x) {
            const auto pixel = image.pixelColor(x, y);
            channels[0] += pixel.redF();
            channels[1] += pixel.greenF();
            channels[2] += pixel.blueF();
            ++count;
        }
    }
    return count ? QColor::fromRgbF(channels[0] / count, channels[1] / count, channels[2] / count) : QColor("#343331");
}

QVariantMap computePalette(QRect screen, int screenIndex, int screenCount)
{
    const auto aspect = screen.isEmpty() ? 16.0 / 9 : qreal(screen.width()) / screen.height();
    uint plasmaIndex = screenIndex;
    for (int index = 0; screenCount > 1 && index < screenCount; ++index) {
        const QDBusReply<QRect> geometry = plasmaCall(QStringLiteral("screenGeometry"), uint(index));
        if (geometry.isValid() && geometry.value() == screen) {
            plasmaIndex = index;
            break;
        }
    }
    const QDBusReply<QVariantMap> wallpaper = plasmaCall(QStringLiteral("wallpaper"), plasmaIndex);
    const auto parameters = wallpaper.value();
    QString image = localPath(parameters.value(QStringLiteral("Image")).toString());
    QColor solid = parameters.value(QStringLiteral("Color")).value<QColor>();
    if (parameters.isEmpty()) {
        const KConfig config(configName, KConfig::SimpleConfig);
        const auto desktops = config.group(QStringLiteral("Containments"));
        for (const auto &id : desktops.groupList()) {
            const auto desktop = desktops.group(id);
            const auto plugin = desktop.readEntry("plugin", QString());
            if ((plugin != u"org.kde.plasma.folder" && plugin != u"org.kde.desktopcontainment")
                || desktop.readEntry("lastScreen", -1) != int(plasmaIndex)) {
                continue;
            }
            const auto background = desktop.group(QStringLiteral("Wallpaper")).group(desktop.readEntry("wallpaperplugin", QString()))
                .group(QStringLiteral("General"));
            image = localPath(background.readEntry("Image", QString()));
            solid = background.readEntry("Color", QColor());
            break;
        }
    }
    const bool knownWallpaper = !image.isEmpty() || solid.isValid();
    if (!knownWallpaper) {
        image = QStandardPaths::locate(QStandardPaths::GenericDataLocation, QStringLiteral("wallpapers/Next"),
                                       QStandardPaths::LocateDirectory);
    }

    QImageReader reader(chooseImage(image, aspect));
    reader.setAutoTransform(true);
    const auto size = reader.size();
    if (!size.isEmpty()) {
        reader.setScaledSize(size.scaled(320, 240, Qt::KeepAspectRatio));
    }
    auto thumbnail = reader.read();
    if (!thumbnail.isNull()) {
        const auto width = qBound(1, qRound(thumbnail.height() * aspect), thumbnail.width());
        const auto height = qBound(1, qRound(thumbnail.width() / aspect), thumbnail.height());
        thumbnail = thumbnail.copy((thumbnail.width() - width) / 2, (thumbnail.height() - height) / 2, width, height);
    }
    const auto fallback = solid.isValid() ? solid : QColor("#514b45");
    const auto color = [&thumbnail, fallback](qreal start, qreal end) {
        return thumbnail.isNull() ? fallback : sample(thumbnail, start, end);
    };
    QVariantMap tones {
        {QStringLiteral("left"), glassShade(color(0.00, 0.22))},
        {QStringLiteral("center"), glassShade(color(0.36, 0.64))},
        {QStringLiteral("right"), glassShade(color(0.78, 1.0))},
        {QStringLiteral("accent"), mix(QColor("#f5f0eb"), color(0.14, 0.86), 0.34)},
    };
    // Keep the historical soft preset accent above. Adaptive themes use the
    // actual wallpaper colour, never the generic readability fallback.
    if (knownWallpaper && (!thumbnail.isNull() || solid.isValid()))
        tones.insert(QStringLiteral("themeAccent"), color(0.14, 0.86));
    return tones;
}
}

WallpaperPalette::WallpaperPalette(QObject *parent)
    : QObject(parent)
{
    m_reload.setInterval(120);
    m_reload.setSingleShot(true);
    connect(&m_reload, &QTimer::timeout, this, &WallpaperPalette::refresh);
    connect(&m_files, &QFileSystemWatcher::fileChanged, this, &WallpaperPalette::scheduleRefresh);
    connect(&m_read, &QFutureWatcher<QVariantMap>::finished, this, [this] {
        const auto tones = m_read.result();
        if (tones != m_tones) {
            m_tones = tones;
            Q_EMIT tonesChanged();
        }
    });
    auto bus = QDBusConnection::sessionBus();
    bus.connect(QString::fromLatin1(shellService), QString::fromLatin1(shellObject), QStringLiteral("org.kde.PlasmaShell"),
                QStringLiteral("wallpaperChanged"), this, SLOT(scheduleRefresh()));
    bus.connect(QStringLiteral("org.kde.ActivityManager"), QStringLiteral("/ActivityManager/Activities"),
                QStringLiteral("org.kde.ActivityManager.Activities"), QStringLiteral("CurrentActivityChanged"),
                this, SLOT(scheduleRefresh()));
    setScreen(QGuiApplication::primaryScreen());
}

void WallpaperPalette::setScreen(QScreen *screen)
{
    const auto screens = QGuiApplication::screens();
    m_screenGeometry = screen ? screen->geometry() : QRect();
    m_screenIndex = qMax(0, screens.indexOf(screen));
    m_screenCount = screens.size();
    scheduleRefresh();
}

void WallpaperPalette::scheduleRefresh()
{
    m_reload.start();
}

void WallpaperPalette::refresh()
{
    if (m_read.isRunning()) {
        scheduleRefresh();
        return;
    }
    const auto path = QStandardPaths::locate(QStandardPaths::GenericConfigLocation, configName);
    if (!path.isEmpty() && !m_files.files().contains(path)) {
        m_files.addPath(path);
    }
    m_read.setFuture(QtConcurrent::run(computePalette, m_screenGeometry, m_screenIndex, m_screenCount));
}
