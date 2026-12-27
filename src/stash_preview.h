#pragma once

#include <QBuffer>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QPainter>
#include <QVariantMap>
#include <atomic>

#ifdef Q_OS_UNIX
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#endif

// Only explicitly chosen stash image references are read. No thumbnail cache,
// document renderer, network resource, or source-path exposure.
namespace StashPreview {
inline constexpr qint64 maxInputBytes = 4 * 1024 * 1024;
inline constexpr qint64 maxPixels = 8 * 1024 * 1024;

inline bool eligible(const QFileInfo &file)
{
    const auto suffix = file.suffix().toLower();
    return file.isAbsolute() && !file.absoluteFilePath().startsWith(QStringLiteral("//"))
        && file.isFile() && !file.isSymLink() && file.isReadable()
        && file.size() > 0 && file.size() <= maxInputBytes
        && (suffix == QStringLiteral("png") || suffix == QStringLiteral("jpg") || suffix == QStringLiteral("jpeg"));
}

inline QVariantMap read(const QString &path, const std::atomic_bool &cancelled)
{
    if (cancelled.load()) return {};
    const QFileInfo info(path);
    if (!eligible(info)) return {{"state", QStringLiteral("unavailable")}};
    QFile input(path);
#ifdef Q_OS_UNIX
    // Fail closed on a leaf changed to a symlink, FIFO or other special file.
    int flags = O_RDONLY | O_NONBLOCK;
#ifdef O_NOFOLLOW
    flags |= O_NOFOLLOW;
#endif
#ifdef O_CLOEXEC
    flags |= O_CLOEXEC;
#endif
    const int descriptor = ::open(QFile::encodeName(path).constData(), flags);
    if (descriptor < 0) return {{"state", QStringLiteral("unavailable")}};
    struct stat status {};
    if (::fstat(descriptor, &status) != 0 || !S_ISREG(status.st_mode)
        || status.st_size <= 0 || status.st_size > maxInputBytes
        || !input.open(descriptor, QIODevice::ReadOnly, QFileDevice::AutoCloseHandle)) {
        ::close(descriptor);
        return {{"state", QStringLiteral("unavailable")}};
    }
#else
    if (!input.open(QIODevice::ReadOnly)) return {{"state", QStringLiteral("unavailable")}};
#endif
    if (cancelled.load()) return {};
    // Re-check the selected file, and read no more than the bounded buffer.
    if (!eligible(QFileInfo(path)) || input.size() <= 0 || input.size() > maxInputBytes)
        return {{"state", QStringLiteral("unavailable")}};
    const auto data = input.read(maxInputBytes + 1);
    if (cancelled.load()) return {};
    if (data.isEmpty() || data.size() > maxInputBytes || data.size() != input.size())
        return {{"state", QStringLiteral("unavailable")}};

    // Only these two raster formats, and only their own decoder. Do not invoke
    // a generic sniffing cascade, PDF/SVG parser or external helper.
    const bool png = info.suffix().compare(QStringLiteral("png"), Qt::CaseInsensitive) == 0;
    const bool signature = png ? data.startsWith(QByteArray::fromHex("89504e470d0a1a0a"))
                               : data.startsWith(QByteArray::fromHex("ffd8ff"));
    if (!signature) return {{"state", QStringLiteral("unsupported")}};
    QBuffer buffer;
    buffer.setData(data);
    if (!buffer.open(QIODevice::ReadOnly)) return {{"state", QStringLiteral("unavailable")}};
    QImageReader reader(&buffer, png ? QByteArray("png") : QByteArray("jpeg"));
    reader.setAutoTransform(true);
    const auto size = reader.size();
    if (!size.isValid() || size.width() > 8192 || size.height() > 8192
        || qint64(size.width()) * size.height() > maxPixels)
        return {{"state", QStringLiteral("unsupported")}};
    if (cancelled.load()) return {};
    const QSize bound(320, 200);
    if (size.width() > bound.width() || size.height() > bound.height())
        reader.setScaledSize(size.scaled(bound, Qt::KeepAspectRatio));
    auto image = reader.read();
    if (cancelled.load()) return {};
    if (image.isNull()) return {{"state", QStringLiteral("unsupported")}};
    if (image.width() > bound.width() || image.height() > bound.height())
        image = image.scaled(bound, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    // Re-encode pixels only, never attach original metadata or bytes.
    QImage thumbnail(image.size(), QImage::Format_ARGB32_Premultiplied);
    thumbnail.fill(Qt::transparent);
    {
        QPainter painter(&thumbnail);
        painter.drawImage(0, 0, image);
    }
    QByteArray encoded;
    QBuffer output(&encoded);
    if (!output.open(QIODevice::WriteOnly) || !thumbnail.save(&output, "PNG"))
        return {{"state", QStringLiteral("unavailable")}};
    if (cancelled.load()) return {};
    return {{"state", QStringLiteral("ready")},
            {"image", QStringLiteral("data:image/png;base64,") + QString::fromLatin1(encoded.toBase64())},
            {"width", thumbnail.width()}, {"height", thumbnail.height()},
            {"originalWidth", size.width()}, {"originalHeight", size.height()}};
}
}
