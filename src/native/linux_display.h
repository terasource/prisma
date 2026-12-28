#pragma once
#include <QVariantMap>
#include <QVariantList>
#include <functional>
#include <optional>

namespace LinuxDisplay {
QVariantList displays();
bool setBrightness(const QVariantMap &display);
QVariantMap nightState();
QVariantMap setNight(const QVariantMap &expected, bool enabled, int warmth);

namespace Detail {
using BacklightWriter = std::function<bool(const QString &name, unsigned value)>;
QVariantList backlights(const QString &classRoot);
bool applyBacklight(const QString &classRoot, const QVariantMap &expected, const BacklightWriter &writer);
using DdcDevice = std::function<QString(unsigned bus)>;
using DdcRequest = std::function<std::optional<QByteArray>(const QStringList &arguments)>;
QVariantList ddcDisplays(const QString &classRoot, const DdcDevice &device, const DdcRequest &request);
bool applyDdc(const QString &classRoot, const QVariantMap &expected, const DdcDevice &device, const DdcRequest &request);
using NightRequest = std::function<QByteArray(const QByteArray &command)>;
QVariantMap readNight(const QString &identity, const NightRequest &request);
QVariantMap applyNight(const QVariantMap &expected, const QString &identity, bool enabled, int warmth,
                       const NightRequest &request);
}
}
