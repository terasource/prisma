#pragma once
#include <QString>
#include <QVariantList>

namespace BuildStatus {
struct Snapshot { QVariantList latest, running, history; };
Snapshot read(const QString &directory, const QString &projectPath, qint64 now);
// Return a path only for an exact completed run in the currently viewed scope.
// No log content is read, and the caller must still require an explicit click.
QString logPath(const QString &directory, const QString &name, const Snapshot &snapshot);
}
