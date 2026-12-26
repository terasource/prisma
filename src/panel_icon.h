#pragma once

#include <QBuffer>
#include <QCryptographicHash>
#include <QDir>
#include <QFileInfo>
#include <QIcon>
#include <QImageReader>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>

inline QString storePanelIcon(const QUrl &source)
{
    const auto path = source.toLocalFile();
    if (path.isEmpty() || QFileInfo(path).size() > 30 * 1024 * 1024)
        return {};
    QImage image;
    if (path.endsWith(u".svg", Qt::CaseInsensitive) || path.endsWith(u".svgz", Qt::CaseInsensitive)) {
        image = QIcon(path).pixmap(256, 256).toImage();
    } else {
        QImageReader reader(path);
        reader.setAutoTransform(true);
        const auto size = reader.size();
        if (size.width() > 256 || size.height() > 256)
            reader.setScaledSize(size.scaled(256, 256, Qt::KeepAspectRatio));
        image = reader.read();
    }
    if (image.isNull())
        return {};
    QByteArray png;
    QBuffer buffer(&png);
    buffer.open(QIODevice::WriteOnly);
    const QDir folder(QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + QStringLiteral("/icons"));
    if (!image.save(&buffer, "PNG") || !folder.mkpath(QStringLiteral(".")))
        return {};
    const auto name = folder.filePath(QString::fromLatin1(QCryptographicHash::hash(png, QCryptographicHash::Sha256).toHex().left(20)) + QStringLiteral(".png"));
    QSaveFile target(name);
    return target.open(QIODevice::WriteOnly) && target.write(png) == png.size() && target.commit() ? name : QString();
}
