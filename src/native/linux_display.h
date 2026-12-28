#pragma once
#include <QVariantMap>
#include <QVariantList>
#include <functional>

namespace LinuxDisplay {
QVariantList displays();
bool setBrightness(const QVariantMap &display);
QVariantMap nightState();
QVariantMap setNight(const QVariantMap &expected, bool enabled, int warmth);

namespace Detail {
using BacklightWriter = std::function<bool(const QString &name, unsigned value)>;
QVariantList backlights(const QString &classRoot);
bool applyBacklight(const QString &classRoot, const QVariantMap &expected, const BacklightWriter &writer);
using NightRequest = std::function<QByteArray(const QByteArray &command)>;
QVariantMap readNight(const QString &identity, const NightRequest &request);
QVariantMap applyNight(const QVariantMap &expected, const QString &identity, bool enabled, int warmth,
                       const NightRequest &request);
}
}
