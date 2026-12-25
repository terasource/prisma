#include "window_icons.h"

#include <QCryptographicHash>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDir>
#include <QFile>
#include <QIcon>
#include <QImage>
#include <QSaveFile>

#include <cstdlib>

namespace {
QImage picture(const QVariant &value)
{
    if (!value.canConvert<QDBusArgument>())
        return {};
    const auto argument = value.value<QDBusArgument>();
    if (argument.currentSignature() != u"(iiibiiay)")
        return {};
    int width = 0, height = 0, stride = 0, bits = 0, channels = 0;
    bool alpha = false;
    QByteArray data;
    argument.beginStructure();
    argument >> width >> height >> stride >> alpha >> bits >> channels >> data;
    argument.endStructure();
    if (width < 16 || height < 16 || width > 512 || height > 512 || bits != 8 || channels != 4 || stride < width * 4 || data.size() < qsizetype(stride) * height)
        return {};
    return QImage(reinterpret_cast<const uchar *>(data.constData()), width, height, stride, alpha ? QImage::Format_RGBA8888 : QImage::Format_RGBX8888).copy();
}

// KWin draws its own stand-in for a window without a picture. That one says nothing about the program.
bool standIn(const QImage &image)
{
    const auto small = image.scaled(24, 24, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_ARGB32);
    for (const auto *name : {"wayland", "xorg", "application-x-executable", "unknown"}) {
        const auto icon = QIcon::fromTheme(QLatin1String(name));
        if (icon.isNull())
            continue;
        const auto other = icon.pixmap(64, 64).toImage().scaled(24, 24, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_ARGB32);
        qint64 apart = 0;
        for (int y = 0; y < 24; ++y) {
            for (int x = 0; x < 24; ++x) {
                const auto a = small.pixel(x, y), b = other.pixel(x, y);
                apart += std::abs(qAlpha(a) - qAlpha(b)) + (std::abs(qRed(a) - qRed(b)) + std::abs(qGreen(a) - qGreen(b)) + std::abs(qBlue(a) - qBlue(b))) * std::min(qAlpha(a), qAlpha(b)) / 255;
            }
        }
        if (apart < 24 * 24 * 40)
            return true;
    }
    return false;
}
}

WindowIcons::WindowIcons(const QString &folder, QObject *parent) : QObject(parent), m_folder(folder) {}

QString WindowIcons::file(const QString &app) const
{
    // Window classes come from other programs and are no file names.
    return m_folder + u'/' + QString::fromLatin1(QCryptographicHash::hash(app.toCaseFolded().toUtf8(), QCryptographicHash::Sha1).toHex()) + QStringLiteral(".png");
}

QString WindowIcons::path(const QString &app) const
{
    if (m_folder.isEmpty() || app.isEmpty())
        return {};
    const auto kept = file(app);
    return QFile::exists(kept) ? kept : QString();
}

void WindowIcons::learn(const QString &app, const QString &window, const QString &title)
{
    if (m_folder.isEmpty() || app.isEmpty() || window.isEmpty() || title.isEmpty() || m_asked.contains(window))
        return;
    m_asked.insert(window);
    auto ask = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/WindowsRunner"), QStringLiteral("org.kde.krunner1"), QStringLiteral("Match"));
    ask << title;
    ask.setAutoStartService(false);
    auto *call = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(ask, 3000), this);
    connect(call, &QDBusPendingCallWatcher::finished, this, [this, app, window](QDBusPendingCallWatcher *answer) {
        answer->deleteLater();
        const auto first = answer->reply().arguments().value(0);
        if (answer->isError() || !first.canConvert<QDBusArgument>())
            return;
        const auto list = first.value<QDBusArgument>();
        if (list.currentSignature() != u"a(sssida{sv})")
            return;
        QVariantList rows;
        list.beginArray();
        while (!list.atEnd()) {
            QString id, text, icon;
            int type = 0;
            double relevance = 0;
            QVariantMap extra;
            list.beginStructure();
            list >> id >> text >> icon >> type >> relevance >> extra;
            list.endStructure();
            rows.append(QVariantMap{{"id", id}, {"picture", picture(extra.value(QStringLiteral("icon-data")))}});
        }
        list.endArray();
        if (keep(app, window, rows))
            Q_EMIT learned();
    });
}

bool WindowIcons::keep(const QString &app, const QString &window, const QVariantList &rows)
{
    for (const auto &value : rows) {
        const auto row = value.toMap();
        if (!row.value("id").toString().contains(window, Qt::CaseInsensitive))
            continue;
        const auto image = row.value("picture").value<QImage>();
        if (image.isNull() || standIn(image) || !QDir().mkpath(m_folder))
            return false;
        QSaveFile kept(file(app));
        return kept.open(QIODevice::WriteOnly) && image.save(&kept, "PNG") && kept.commit();
    }
    return false;
}
