#pragma once
#include <QString>
#include <QRect>
#include <QList>
#include <QVariantMap>

namespace LinuxX11Policy {
inline bool nativeSession(const QString &qpa, const QString &session)
{
    return qpa == u"xcb" && session == u"x11";
}

struct Output { QString name; QRect area; };
inline QString outputFor(const QRect &window, const QList<Output> &outputs)
{
    qint64 bestArea = 0;
    QString best;
    for (const auto &output : outputs) {
        const QRect overlap = window.intersected(output.area);
        const qint64 area = qint64(overlap.width()) * overlap.height();
        if (area > bestArea) { bestArea = area; best = output.name; }
        else if (area > 0 && area == bestArea) best.clear();
    }
    return best;
}

// A persisted XID alone is never the same live window; verify the backend
// generation, WM generation, class and process identity as well.
inline bool exactIdentity(const QVariantMap &old, const QVariantMap &now)
{
    for (const auto *key : {"id","x11Xid","x11Generation","x11WmGeneration","x11Class","pid"}) {
        if (!old.contains(key) || !now.contains(key)) return false;
        const auto a = old.value(key), b = now.value(key);
        if (a.metaType() != b.metaType() || a != b) return false;
    }
    return true;
}

inline bool operationSupported(const QString &kind, bool focus, bool minimize, bool close)
{
    return kind == u"exists" || (kind == u"focus" && focus)
        || (kind == u"minimize" && minimize) || (kind == u"close" && close);
}
}
