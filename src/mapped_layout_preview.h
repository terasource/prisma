#pragma once

#include <QDeadlineTimer>
#include <QJsonArray>
#include <QJsonObject>
#include <QString>

// A monitor-mapping review is only valid for the exact saved snapshot that
// produced it. KWin independently guards live output/window identities.
struct MappedLayoutPreview {
    QString id;
    QJsonArray windows;
    QJsonObject plan, mapping;
    QDeadlineTimer deadline;

    bool validFor(const QString &profile, const QJsonArray &currentWindows) const
    {
        return !profile.isEmpty() && profile == id && !deadline.hasExpired()
            && !windows.isEmpty() && windows == currentWindows && !plan.isEmpty() && !mapping.isEmpty();
    }
};

// Exactly one in-flight read-only mapping review. A canceled operation cannot
// repopulate the prepared plan when KWin replies asynchronously.
struct MappedLayoutReview {
    MappedLayoutPreview prepared;
    bool pending = false;

    void begin() { prepared = {}; pending = true; }
    void cancel() { prepared = {}; pending = false; }
    bool complete(const MappedLayoutPreview &preview, bool hasMatches)
    {
        if (!pending) return false;
        pending = false;
        if (hasMatches) prepared = preview;
        return true;
    }
};
