#pragma once

#include <QImage>
#include <QPainter>
#include <QPainterPath>
#include <algorithm>
#include <cstdlib>

// Icons come with different margins and shapes. In a row they should look equally large and share one corner:
// the empty border is cut away, sharp squares are rounded, and squares sit a little smaller than circles.
inline QImage evenIcon(const QImage &source, int side)
{
    const auto image = source.convertToFormat(QImage::Format_ARGB32);
    int left = image.width(), top = image.height(), right = -1, bottom = -1;
    for (int y = 0; y < image.height(); ++y) {
        const auto *line = reinterpret_cast<const QRgb *>(image.constScanLine(y));
        for (int x = 0; x < image.width(); ++x) {
            if (qAlpha(line[x]) > 40) {
                left = std::min(left, x);
                right = std::max(right, x);
                top = std::min(top, y);
                bottom = std::max(bottom, y);
            }
        }
    }
    if (right < left || side <= 0)
        return {};
    const QRect content(QPoint(left, top), QPoint(right, bottom));
    const int longest = std::max(content.width(), content.height());
    const bool square = std::abs(content.width() - content.height()) * 8 <= longest;
    // How deep into each corner the picture reaches: near for squares, far for circles.
    const auto filled = [&](qreal inset) {
        const int dx = qRound(content.width() * inset), dy = qRound(content.height() * inset);
        const QPoint corners[] = {content.topLeft() + QPoint(dx, dy), content.topRight() + QPoint(-dx, dy),
                                  content.bottomLeft() + QPoint(dx, -dy), content.bottomRight() + QPoint(-dx, -dy)};
        return std::all_of(std::begin(corners), std::end(corners), [&](const QPoint &p) { return qAlpha(image.pixel(p)) > 200; });
    };
    const bool tile = square && filled(0.1);
    const bool sharp = tile && filled(0.03);
    const qreal size = side * (tile ? 0.88 : 0.96);
    const QSizeF scaled = QSizeF(content.size()).scaled(size, size, Qt::KeepAspectRatio);
    const QRectF target(QPointF((side - scaled.width()) / 2, (side - scaled.height()) / 2), scaled);
    QImage result(side, side, QImage::Format_ARGB32_Premultiplied);
    result.fill(Qt::transparent);
    QPainter painter(&result);
    painter.setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
    if (sharp) {
        QPainterPath shape;
        shape.addRoundedRect(target, size * 0.23, size * 0.23);
        painter.setClipPath(shape);
    }
    // Scaled beforehand: the painter alone would skip pixels when shrinking a large picture.
    painter.drawImage(target, image.copy(content).scaled(target.size().toSize(), Qt::IgnoreAspectRatio, Qt::SmoothTransformation));
    return result;
}
