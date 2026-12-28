#pragma once
#include <QVariantMap>
namespace LinuxSession {
QVariantMap readings();
QVariantMap media(const QString &command = {}, qint64 position = 0);
QVariantMap mediaFor(const QVariantMap &expected, const QString &command, qint64 position = 0);
void setVolume(int percent, bool muted);
bool setMicMuted(bool muted);
}
