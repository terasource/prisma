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
