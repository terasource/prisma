#include "cover_art.h"

#include <QBuffer>
#include <QFile>
#include <QImageReader>
#include <QNetworkReply>
#include <QNetworkRequest>

#include <array>

namespace {
constexpr qint64 largest = 6 * 1024 * 1024;

QImage smallImage(QIODevice *device)
{
    QImageReader reader(device);
    const auto size = reader.size();
    if (size.width() > 6000 || size.height() > 6000)
        return {};
    if (size.isValid())
        reader.setScaledSize(size.scaled(160, 160, Qt::KeepAspectRatio));
    return reader.read();
}
}

void CoverArt::setSource(const QUrl &source)
{
    if (source == m_source)
        return;
    m_source = source;
    Q_EMIT sourceChanged();
    if (source.isLocalFile()) {
        QFile file(source.toLocalFile());
        use(file.open(QIODevice::ReadOnly) ? smallImage(&file) : QImage(), source);
        return;
    }
    use({}, {});
    if (source.scheme() != u"https")
        return;
    QNetworkRequest request(source);
    request.setTransferTimeout(8000);
    request.setHeader(QNetworkRequest::UserAgentHeader, QByteArrayLiteral("Mozilla/5.0"));
    auto *reply = m_network.get(request);
    connect(reply, &QNetworkReply::downloadProgress, reply, [reply](qint64 received) {
        if (received > largest)
            reply->abort();
    });
    connect(reply, &QNetworkReply::finished, this, [this, reply, source] {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError || source != m_source)
            return;
        auto bytes = reply->readAll();
        QBuffer buffer(&bytes);
        buffer.open(QIODevice::ReadOnly);
        const auto image = smallImage(&buffer);
        QByteArray png;
        QBuffer output(&png);
        output.open(QIODevice::WriteOnly);
        if (!image.isNull() && image.save(&output, "PNG"))
            use(image, QUrl(QStringLiteral("data:image/png;base64,") + QString::fromLatin1(png.toBase64())));
    });
}

void CoverArt::use(const QImage &image, const QUrl &file)
{
    m_image = image.isNull() ? QUrl() : file;
    m_tone = vividTone(image);
    Q_EMIT toneChanged();
}

QColor CoverArt::vividTone(const QImage &image)
{
    if (image.isNull())
        return {};
    const auto small = image.scaled(48, 48, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_RGB32);
    std::array<double, 24> weights{};
    double total = 0;
    for (int y = 0; y < small.height(); ++y) {
        for (int x = 0; x < small.width(); ++x) {
            const auto color = small.pixelColor(x, y);
            const double strength = color.hsvSaturationF() * color.valueF();
            if (color.hsvHueF() < 0 || strength < 0.12)
                continue;
            weights[int(color.hsvHueF() * 24) % 24] += strength * strength;
            total += strength * strength;
        }
    }
    if (total < 48 * 48 * 0.012)
        return {};
    // Neighbouring hues belong together, so score each with half of either side.
    int best = 0;
    double score = -1;
    for (int i = 0; i < 24; ++i) {
        const double sum = weights[i] + 0.5 * (weights[(i + 1) % 24] + weights[(i + 23) % 24]);
        if (sum > score) {
            score = sum;
            best = i;
        }
    }
    return QColor::fromHslF(float((best + 0.5) / 24), 0.82f, 0.68f);
}
