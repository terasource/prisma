#pragma once

#include <QBuffer>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QPainter>
#include <QVariantMap>
#include <atomic>
#include <cmath>
#ifdef PRIZMA_STASH_PDF
#include <QPdfDocument>
#endif

#ifdef Q_OS_UNIX
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#endif

// Only explicitly chosen local stash references are read. No thumbnail cache,
// interactive document viewer, external resource, or source-path exposure.
namespace StashPreview {
inline constexpr qint64 maxInputBytes = 4 * 1024 * 1024;
inline constexpr qint64 maxPixels = 8 * 1024 * 1024;
inline constexpr int maxPdfPages = 100;
inline constexpr bool pdfAvailable()
{
#ifdef PRIZMA_STASH_PDF
    return true;
#else
    return false;
#endif
}

inline bool eligible(const QFileInfo &file)
{
    const auto suffix = file.suffix().toLower();
    return file.isAbsolute() && !file.absoluteFilePath().startsWith(QStringLiteral("//"))
        && file.isFile() && !file.isSymLink() && file.isReadable()
        && file.size() > 0 && file.size() <= maxInputBytes
        && (suffix == QStringLiteral("png") || suffix == QStringLiteral("jpg") || suffix == QStringLiteral("jpeg")
            || (pdfAvailable() && suffix == QStringLiteral("pdf")));
}

// A conservative PDF trailer-name preflight, including PDF name #xx escapes.
// It can reject harmless occurrences as well; no password prompt or attempt
// to unlock a restricted file is made.
inline bool encryptionMarker(const QByteArray &data)
{
    const auto hex = [](char c) -> int {
        if (c >= '0' && c <= '9') return c - '0';
        if (c >= 'a' && c <= 'f') return c - 'a' + 10;
        if (c >= 'A' && c <= 'F') return c - 'A' + 10;
        return -1;
    };
    const QByteArray expected("Encrypt");
    for (qsizetype i = 0; i < data.size(); ++i) {
        if (data.at(i) != '/') continue;
        auto pos = i + 1;
        bool matches = true;
        for (char letter : expected) {
            if (pos >= data.size()) { matches = false; break; }
            char next = data.at(pos++);
            if (next == '#' && pos + 1 < data.size()) {
                const int high = hex(data.at(pos)), low = hex(data.at(pos + 1));
                if (high >= 0 && low >= 0) { next = char(high * 16 + low); pos += 2; }
            }
            if (next != letter) { matches = false; break; }
        }
        if (matches && (pos == data.size() || data.at(pos) == '\0'
            || QByteArray(" \t\n\r\f()<>[]{}/%").contains(data.at(pos)))) return true;
    }
    return false;
}

inline QVariantMap encodeThumbnail(QImage image, bool pdf, const std::atomic_bool &cancelled, QVariantMap details)
{
    if (cancelled.load()) return {};
    if (image.isNull()) return {{"state", QStringLiteral("unsupported")}};
    const QSize bound(320, 200);
    if (image.width() > bound.width() || image.height() > bound.height())
        image = image.scaled(bound, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    // Fresh pixels only: original image metadata and PDF data are never exposed.
    QImage thumbnail(image.size(), QImage::Format_ARGB32_Premultiplied);
    thumbnail.fill(pdf ? Qt::white : Qt::transparent);
    {
        QPainter painter(&thumbnail);
        painter.drawImage(0, 0, image);
    }
    QByteArray encoded;
    QBuffer output(&encoded);
    if (!output.open(QIODevice::WriteOnly) || !thumbnail.save(&output, "PNG"))
        return {{"state", QStringLiteral("unavailable")}};
    if (cancelled.load()) return {};
    details.insert("state", QStringLiteral("ready"));
    details.insert("image", QStringLiteral("data:image/png;base64,") + QString::fromLatin1(encoded.toBase64()));
    details.insert("width", thumbnail.width());
    details.insert("height", thumbnail.height());
    return details;
}

#ifdef PRIZMA_STASH_PDF
inline QVariantMap renderPdf(QBuffer &buffer, const QByteArray &data, const std::atomic_bool &cancelled)
{
    if (cancelled.load()) return {};
    if (!data.startsWith("%PDF-")) return {{"state", QStringLiteral("unsupported")}};
    if (encryptionMarker(data)) return {{"state", QStringLiteral("protected")}};
    QPdfDocument document;
    // The random-access, in-memory buffer has no path or network URL.
    document.load(&buffer);
    if (cancelled.load()) return {};
    if (document.error() == QPdfDocument::Error::IncorrectPassword
        || document.error() == QPdfDocument::Error::UnsupportedSecurityScheme)
        return {{"state", QStringLiteral("protected")}};
    const int pages = document.pageCount();
    if (document.status() != QPdfDocument::Status::Ready || pages < 1 || pages > maxPdfPages)
        return {{"state", QStringLiteral("unsupported")}};
    const auto points = document.pagePointSize(0);
    if (!std::isfinite(points.width()) || !std::isfinite(points.height())
        || points.width() < 1 || points.height() < 1 || points.width() > 8192 || points.height() > 8192)
        return {{"state", QStringLiteral("unsupported")}};
    if (cancelled.load()) return {};
    auto size = points.toSize().scaled(QSize(320, 200), Qt::KeepAspectRatio);
    size.setWidth(qMax(1, size.width()));
    size.setHeight(qMax(1, size.height()));
    // Default render flags: no interactive link/action UI or annotation overlay.
    const auto image = document.render(0, size);
    if (cancelled.load()) return {};
    return encodeThumbnail(image, true, cancelled, {{"kind", QStringLiteral("pdf")}, {"pageCount", pages}});
}
#endif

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

    QBuffer buffer;
    buffer.setData(data);
    if (!buffer.open(QIODevice::ReadOnly)) return {{"state", QStringLiteral("unavailable")}};
#ifdef PRIZMA_STASH_PDF
    if (info.suffix().compare(QStringLiteral("pdf"), Qt::CaseInsensitive) == 0)
        return renderPdf(buffer, data, cancelled);
#endif
    // Raster formats use only their own decoder, not a generic sniffing cascade.
    const bool png = info.suffix().compare(QStringLiteral("png"), Qt::CaseInsensitive) == 0;
    const bool signature = png ? data.startsWith(QByteArray::fromHex("89504e470d0a1a0a"))
                               : data.startsWith(QByteArray::fromHex("ffd8ff"));
    if (!signature) return {{"state", QStringLiteral("unsupported")}};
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
    const auto image = reader.read();
    return encodeThumbnail(image, false, cancelled,
                           {{"kind", QStringLiteral("image")}, {"originalWidth", size.width()}, {"originalHeight", size.height()}});
}
}
