#include "window_previews.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDBusUnixFileDescriptor>
#include <QDeadlineTimer>
#include <QImage>
#include <QUrl>
#include <QUuid>
#include <cerrno>
#include <fcntl.h>
#include <poll.h>
#include <unistd.h>

namespace
{
constexpr int captureTimeout = 1200;
constexpr int maxDimension = 8192;
constexpr int maxFrameBytes = 64 * 1024 * 1024;
const QSize thumbnailSize(256, 160);

QByteArray readFrame(int fd, qsizetype length, const QDeadlineTimer &deadline)
{
    QByteArray bytes(length, Qt::Uninitialized);
    qsizetype offset = 0;
    while (offset < length) {
        pollfd pipe{fd, POLLIN, 0};
        const int ready = poll(&pipe, 1, int(deadline.remainingTime()));
        if (ready < 0 && errno == EINTR && !deadline.hasExpired()) {
            continue;
        }
        if (ready <= 0 || !(pipe.revents & POLLIN)) {
            return {};
        }
        const auto count = read(fd, bytes.data() + offset, size_t(length - offset));
        if (count < 0 && errno == EINTR && !deadline.hasExpired()) {
            continue;
        }
        if (count <= 0) {
            return {};
        }
        offset += count;
    }
    return bytes;
}

QImage captureWindow(const QUuid &id, const QSize &bounds)
{
    int pipe[2];
    if (pipe2(pipe, O_CLOEXEC) != 0) {
        return {};
    }
    QDBusUnixFileDescriptor readEnd;
    readEnd.giveFileDescriptor(pipe[0]);

    const auto bus = QDBusConnection::sessionBus();
    const QDeadlineTimer deadline(captureTimeout);
    QDBusReply<QVariantMap> reply;
    {
        QDBusUnixFileDescriptor writeEnd;
        writeEnd.giveFileDescriptor(pipe[1]);
        const QString interface = QStringLiteral("org.kde.KWin.ScreenShot2");
        auto request = QDBusMessage::createMethodCall(interface, QStringLiteral("/org/kde/KWin/ScreenShot2"),
                                                       interface, QStringLiteral("CaptureWindow"));
        request.setAutoStartService(false);
        const QVariantMap options{{QStringLiteral("include-cursor"), false},
                                  {QStringLiteral("include-shadow"), false}};
        request << id.toString(QUuid::WithoutBraces) << options << QVariant::fromValue(writeEnd);
        reply = bus.call(request, QDBus::Block, captureTimeout);
    }
    if (!reply.isValid()) {
        return {};
    }

    const QVariantMap metadata = reply.value();
    const auto windowId = metadata.constFind(QStringLiteral("windowId"));
    if (metadata.value(QStringLiteral("type")).toString() != QStringLiteral("raw")
        || (windowId != metadata.cend() && QUuid(windowId->toString()) != id)) {
        return {};
    }

    const auto width = metadata.value(QStringLiteral("width")).toUInt();
    const auto height = metadata.value(QStringLiteral("height")).toUInt();
    const auto stride = metadata.value(QStringLiteral("stride")).toUInt();
    const auto format = QImage::Format(metadata.value(QStringLiteral("format")).toUInt());
    const auto frameBytes = quint64(stride) * height;
    const bool is32BitFormat = format == QImage::Format_RGB32 || format == QImage::Format_ARGB32
        || format == QImage::Format_ARGB32_Premultiplied || format == QImage::Format_RGBX8888
        || format == QImage::Format_RGBA8888 || format == QImage::Format_RGBA8888_Premultiplied;
    if (!is32BitFormat || width == 0 || height == 0 || width > maxDimension || height > maxDimension
        || stride < width * 4 || stride % 4 != 0 || frameBytes > maxFrameBytes) {
        return {};
    }

    const auto pixels = readFrame(readEnd.fileDescriptor(), qsizetype(frameBytes), deadline);
    if (pixels.isEmpty()) {
        return {};
    }
    const QImage frame(reinterpret_cast<const uchar *>(pixels.constData()), int(width), int(height), stride, format);
    auto thumbnail = frame.scaled(bounds, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    // If no rescaling was needed, Qt can share the wrapper around the pipe bytes.
    if (thumbnail.constBits() == frame.constBits()) {
        thumbnail = frame.copy();
    }
    return thumbnail;
}
}

WindowPreviews::WindowPreviews(bool enabled)
    : QQuickImageProvider(QQuickImageProvider::Image, QQuickImageProvider::ForceAsynchronousImageLoading)
    , m_enabled(enabled)
{
}

QImage WindowPreviews::requestImage(const QString &id, QSize *size, const QSize &requestedSize)
{
    const QUuid windowId(QUrl::fromPercentEncoding(id.toUtf8()).section(u'?', 0, 0)); // What follows only asks for a fresh picture.
    QImage image;
    if (m_enabled && !windowId.isNull()) {
        const auto bounds = requestedSize.isValid() ? requestedSize.boundedTo(thumbnailSize) : thumbnailSize;
        image = captureWindow(windowId, bounds);
    }
    if (image.isNull()) {
        // The delegate keeps its app icon when capture is unavailable.
        image = QImage(1, 1, QImage::Format_ARGB32_Premultiplied);
        image.fill(Qt::transparent);
    }
    if (size) {
        *size = image.size();
    }
    return image;
}
