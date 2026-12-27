#pragma once

#include <QRect>
#include <QRectF>
#include <QVariantList>
#include <QVariantMap>
#include <cmath>

namespace NativeTilePreset {
// Geometry-only planner. A preset example is never an authorization to move
// windows, and its logical Qt screen coordinates are not native HWND frames.
inline QList<QRectF> slotFractions(const QString &preset)
{
    QList<QRectF> fractions;
    if (preset == "halves") fractions = {{0,0,.5,1}, {.5,0,.5,1}};
    else if (preset == "stacked") fractions = {{0,0,1,.5}, {0,.5,1,.5}};
    else if (preset == "wide") fractions = {{0,0,2./3,1}, {2./3,0,1./3,1}};
    else if (preset == "thirds") fractions = {{0,0,1./3,1}, {1./3,0,1./3,1}, {2./3,0,1./3,1}};
    else if (preset == "main") fractions = {{0,0,.5,1}, {.5,0,.5,.5}, {.5,.5,.5,.5}};
    else if (preset == "grid") fractions = {{0,0,.5,.5}, {.5,0,.5,.5}, {0,.5,.5,.5}, {.5,.5,.5,.5}};
    return fractions;
}

inline QVariantMap preview(const QRect &area, const QString &preset, int gap)
{
    const auto fractions = slotFractions(preset);
    if (fractions.isEmpty() || gap < 0 || gap > 32 || !area.isValid()) return {};
    const auto edge = [gap](int extent, qreal fraction) {
        // Work in local coordinates to avoid overflow and mixed-DPI rounding
        // differences at negative screen origins. Match the KWin gap formula.
        return std::floor(gap + fraction * (extent - gap) + .5);
    };
    QVariantList rows;
    for (const auto &slot : fractions) {
        const double x = edge(area.width(), slot.left());
        const double y = edge(area.height(), slot.top());
        const double width = edge(area.width(), slot.right()) - x - gap;
        const double height = edge(area.height(), slot.bottom()) - y - gap;
        if (width < 120 || height < 96 || x < gap || y < gap
            || x + width > area.width() - gap || y + height > area.height() - gap) return {};
        rows.append(QVariantMap{{"index", rows.size() + 1}, {"title", QString()},
            {"x", x / area.width()}, {"y", y / area.height()},
            {"width", width / area.width()}, {"height", height / area.height()}});
    }
    return {{"rows", rows}, {"aspect", double(area.width()) / area.height()},
            {"previewOnly", true}};
}
}
