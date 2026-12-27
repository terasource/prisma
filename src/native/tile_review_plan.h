#pragma once
#include "tile_preset.h"
#include <QByteArray>
#include <QSet>
#include <QList>
#include <QString>
#include <QUuid>
#include <QtGlobal>
#include <optional>

namespace NativeTileReview {
// Pure review-only Windows geometry contract. Nothing here queries or moves a window.
// Unknown observations must stay unknown; do not substitute Qt logical coordinates,
// a screen name, HWND/PID alone, or a guessed virtual desktop.
enum class Evidence { Unknown, No, Yes };
enum class State { Unknown, Normal, Maximized, Minimized, Fullscreen, Cloaked, Interactive, Tiled };
// All frames are physical screen-pixel rectangles, not client-area or Qt
// logical rectangles. Right/bottom are exclusive, as in a Win32 RECT.
struct PixelRect {
    qint64 left = 0, top = 0, right = 0, bottom = 0;
    bool operator==(const PixelRect &) const = default;
};
struct WindowIdentity {
    quint64 hwnd = 0;
    quint32 processId = 0, threadId = 0;
    quint64 processStart = 0; // exact observed process creation identity
    quint64 lifetime = 0; // unique window generation within the tracker epoch
    bool operator==(const WindowIdentity &) const = default;
};
struct Monitor {
    QByteArray identity; // observed output instance, not a display label
    quint64 topologyEpoch = 0;
    PixelRect bounds, workArea;
    int dpiX = 0, dpiY = 0;
    Evidence physicalCoordinates = Evidence::Unknown;
    bool operator==(const Monitor &) const = default;
};
struct Window {
    WindowIdentity identity;
    QByteArray monitor;
    QUuid desktop;
    PixelRect frame;
    Evidence visible = Evidence::Unknown;
    Evidence movable = Evidence::Unknown;
    Evidence resizable = Evidence::Unknown;
    Evidence onCurrentDesktop = Evidence::Unknown;
    // Normal means the backend verified absence of special window states,
    // including native tiling and interactive movement; otherwise Unknown.
    State state = State::Unknown;
    Evidence physicalFrame = Evidence::Unknown;
    bool operator==(const Window &) const = default;
};
struct Snapshot {
    quint64 trackerEpoch = 0; // change on tracking loss or restart
    QUuid currentDesktop;
    Monitor monitor;
    QList<Window> windows; // explicit, ordered selection only
    bool operator==(const Snapshot &) const = default;
};
struct Placement {
    WindowIdentity identity;
    PixelRect target, rollback;
    bool operator==(const Placement &) const = default;
};
struct Review {
    Snapshot observed;
    QString preset;
    int gap = 0;
    QList<Placement> placements;
    bool operator==(const Review &) const = default;
};

namespace Detail {
inline bool validRect(const PixelRect &r)
{
    // Cap the physical coordinate domain before subtracting or multiplying.
    // These limits allow multi-monitor virtual coordinates while rejecting
    // impossible/truncated observations. Bounds are exclusive on right/bottom.
    constexpr qint64 coordinateLimit = 1000000;
    constexpr qint64 dimensionLimit = 65536;
    return r.left >= -coordinateLimit && r.left <= coordinateLimit
        && r.top >= -coordinateLimit && r.top <= coordinateLimit
        && r.right >= -coordinateLimit && r.right <= coordinateLimit
        && r.bottom >= -coordinateLimit && r.bottom <= coordinateLimit
        && r.right > r.left && r.bottom > r.top
        && r.right - r.left <= dimensionLimit && r.bottom - r.top <= dimensionLimit;
}
inline bool inside(const PixelRect &inner, const PixelRect &outer)
{
    return validRect(inner) && validRect(outer)
        && inner.left >= outer.left && inner.top >= outer.top
        && inner.right <= outer.right && inner.bottom <= outer.bottom;
}
inline bool validObservation(const Snapshot &s)
{
    const auto &m = s.monitor;
    if (!s.trackerEpoch || s.currentDesktop.isNull() || m.identity.isEmpty() || m.identity.size() > 256
        || !m.topologyEpoch || m.physicalCoordinates != Evidence::Yes
        || m.dpiX < 48 || m.dpiX > 768 || m.dpiY < 48 || m.dpiY > 768
        || !inside(m.workArea, m.bounds) || s.windows.size() < 2 || s.windows.size() > 4)
        return false;

    QSet<quint64> handles, lifetimes;
    for (const auto &w : s.windows) {
        const auto &id = w.identity;
        if (!id.hwnd || !id.processId || !id.threadId || !id.processStart || !id.lifetime
            || handles.contains(id.hwnd) || lifetimes.contains(id.lifetime)
            || w.monitor != m.identity || w.desktop != s.currentDesktop
            || w.onCurrentDesktop != Evidence::Yes || w.visible != Evidence::Yes
            || w.movable != Evidence::Yes || w.resizable != Evidence::Yes
            || w.state != State::Normal || w.physicalFrame != Evidence::Yes
            || !inside(w.frame, m.bounds)) return false;
        handles.insert(id.hwnd);
        lifetimes.insert(id.lifetime);
    }
    return true;
}
inline qint64 scaleGap(int dip, int dpi) { return (qint64(dip) * dpi + 48) / 96; }
inline qint64 scaleMinimum(int dip, int dpi) { return (qint64(dip) * dpi + 95) / 96; }
inline qint64 edge(qint64 extent, qreal fraction, qint64 gap)
{
    return qint64(std::floor(gap + fraction * (extent - gap) + .5));
}
}

inline std::optional<Review> plan(const Snapshot &snapshot, const QString &preset, int gap)
{
    const auto fractions = NativeTilePreset::slotFractions(preset);
    if (gap < 0 || gap > 32 || !Detail::validObservation(snapshot)
        || fractions.size() != snapshot.windows.size()) return {};
    const auto &monitor = snapshot.monitor;
    const auto &area = monitor.workArea;
    const auto width = area.right - area.left, height = area.bottom - area.top;
    const auto gapX = Detail::scaleGap(gap, monitor.dpiX), gapY = Detail::scaleGap(gap, monitor.dpiY);
    if (width <= gapX || height <= gapY) return {};
    Review result{snapshot, preset, gap, {}};
    for (qsizetype i = 0; i < fractions.size(); ++i) {
        const auto &slot = fractions[i];
        PixelRect target{area.left + Detail::edge(width, slot.left(), gapX),
            area.top + Detail::edge(height, slot.top(), gapY),
            area.left + Detail::edge(width, slot.right(), gapX) - gapX,
            area.top + Detail::edge(height, slot.bottom(), gapY) - gapY};
        if (!Detail::inside(target, area)
            || target.right - target.left < Detail::scaleMinimum(120, monitor.dpiX)
            || target.bottom - target.top < Detail::scaleMinimum(96, monitor.dpiY)) return {};
        for (const auto &other : result.placements) {
            const auto &r = other.target;
            if (target.left < r.right && r.left < target.right
                && target.top < r.bottom && r.top < target.bottom) return {};
        }
        const auto &window = snapshot.windows[i];
        result.placements.append({window.identity, target, window.frame});
    }
    return result;
}

// This means only that an unchanged observation recomputes an identical
// review, not authorization to apply it. A future write backend must perform
// fresh preflight/postflight observations and its own expiration/undo checks.
inline bool matchesUnchangedReview(const Review &prior, const Snapshot &current)
{
    const auto fresh = plan(current, prior.preset, prior.gap);
    return fresh && *fresh == prior;
}
}
