#include "cover_art.h"

#include <QBuffer>
#include <QFile>
#include <QImageReader>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QPainter>
#include <QPainterPath>
#include <QTimer>

#include <algorithm>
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
        readFile(5);
        return;
    }
    use({});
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
        use(smallImage(&buffer));
    });
}

void CoverArt::readFile(int tries)
{
    QFile file(m_source.toLocalFile());
    const auto image = file.open(QIODevice::ReadOnly) ? smallImage(&file) : QImage();
    use(image);
    // A browser announces the picture before it has written it.
    if (image.isNull() && tries > 1) {
        QTimer::singleShot(500, this, [this, tries, source = m_source] {
            if (source == m_source)
                readFile(tries - 1);
        });
    }
}

void CoverArt::use(const QImage &image)
{
    m_image.clear();
    if (!image.isNull()) {
        // Rounded here once, so the interface can draw it as a plain picture.
        const int side = qMin(image.width(), image.height());
        QImage cover(side, side, QImage::Format_ARGB32_Premultiplied);
        cover.fill(Qt::transparent);
        QPainter painter(&cover);
        painter.setRenderHint(QPainter::Antialiasing);
        QPainterPath shape;
        shape.addRoundedRect(cover.rect(), side * 0.17, side * 0.17);
        painter.setClipPath(shape);
        painter.drawImage((side - image.width()) / 2, (side - image.height()) / 2, image);
        painter.end();
        QByteArray png;
        QBuffer output(&png);
        output.open(QIODevice::WriteOnly);
        if (cover.save(&output, "PNG"))
            m_image = QUrl(QStringLiteral("data:image/png;base64,") + QString::fromLatin1(png.toBase64()));
    }
    m_tone = vividTone(image);
    m_colors = quarters(image);
    Q_EMIT toneChanged();
}

QVariantList CoverArt::quarters(const QImage &image)
{
    if (image.isNull())
        return {};
    const auto small = image.scaled(32, 32, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_RGB32);
    QVariantList colors;
    for (int quarter = 0; quarter < 4; ++quarter) {
        double red = 0, green = 0, blue = 0, total = 0;
        for (int y = 0; y < 16; ++y) {
            for (int x = 0; x < 16; ++x) {
                const auto pixel = small.pixelColor(x + (quarter % 2) * 16, y + (quarter / 2) * 16);
                // Lively pixels speak louder than grey ones.
                const double weight = 0.08 + pixel.hsvSaturationF() * pixel.valueF();
                red += pixel.redF() * weight;
                green += pixel.greenF() * weight;
                blue += pixel.blueF() * weight;
                total += weight;
            }
        }
        const auto mean = QColor::fromRgbF(float(red / total), float(green / total), float(blue / total));
        // Dark enough for white text wherever it falls.
        colors.append(QColor::fromHslF(std::max(0.0f, mean.hslHueF()), std::min(0.85f, mean.hslSaturationF() * 1.35f),
                                       std::clamp(mean.lightnessF() * 0.75f, 0.1f, 0.33f)));
    }
    return colors;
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
