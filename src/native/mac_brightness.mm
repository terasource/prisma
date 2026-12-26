#include "platform.h"

#import <CoreGraphics/CoreGraphics.h>
#include <QCoreApplication>
#include <QFileInfo>
#include <QProcess>
#include <QUuid>
#include <cmath>
#include <dlfcn.h>

namespace {
// These symbols are not part of the public SDK. Resolve both at runtime so an
// OS change cannot prevent the app from launching or disable DDC monitors.
struct AppleBrightness {
    using Read = int (*)(CGDirectDisplayID, float *);
    using Write = int (*)(CGDirectDisplayID, float);
    void *framework = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",
                             RTLD_LOCAL | RTLD_LAZY);
    Read read = framework ? reinterpret_cast<Read>(dlsym(framework, "DisplayServicesGetBrightness")) : nullptr;
    Write write = framework ? reinterpret_cast<Write>(dlsym(framework, "DisplayServicesSetBrightness")) : nullptr;
};
const AppleBrightness &apple()
{
    static const AppleBrightness api;
    return api;
}

QString identity(CGDirectDisplayID display)
{
    const auto uuid = CGDisplayCreateUUIDFromDisplayID(display);
    if (!uuid) return {};
    const auto id = QUuid::fromCFUUID(uuid).toString(QUuid::WithoutBraces);
    CFRelease(uuid);
    return id;
}

#ifdef PRIZMA_MAC_DDC
QByteArray ddc(CGDirectDisplayID display, const QString &operation, int value = -1)
{
    // Always address an explicit display. Never use the helper's default sink.
    const auto executable = QCoreApplication::applicationDirPath() + "/m1ddc";
    QStringList args{"display", "id=" + QString::number(display), operation, "luminance"};
    if (value >= 0) args << QString::number(value);
    QProcess process;
    process.start(executable, args);
    if (!process.waitForFinished(1800)) {
        process.kill();
        process.waitForFinished(300);
        return {};
    }
    if (process.exitStatus() != QProcess::NormalExit || process.exitCode()) return {};
    return process.readAllStandardOutput().trimmed();
}
#endif
}

namespace Platform {
QVariantList displays()
{
    @autoreleasepool {
        CGDirectDisplayID ids[32];
        uint32_t count = 0;
        if (CGGetOnlineDisplayList(32, ids, &count) != kCGErrorSuccess) return {};
        QVariantList rows;
        for (uint32_t i = 0; i < count; ++i) {
            const auto display = ids[i];
            if (!CGDisplayIsActive(display) || CGDisplayIsAsleep(display)) continue;
            const auto uuid = identity(display);
            if (uuid.isEmpty()) continue;
            const bool internal = CGDisplayIsBuiltin(display);
            QVariantMap row{{"id", "cg:" + uuid + ":" + QString::number(display)}, {"uuid", uuid},
                            {"display", uint(display)}, {"internal", internal},
                            {"label", QStringLiteral("%1 × %2").arg(CGDisplayPixelsWide(display)).arg(CGDisplayPixelsHigh(display))}};
            float level = -1;
            if (apple().read && apple().write && apple().read(display, &level) == 0
                && std::isfinite(level) && level >= 0 && level <= 1) {
                row["method"] = "Apple";
                row["value"] = qRound(level * 100);
                rows.append(row);
                continue;
            }
#ifdef PRIZMA_MAC_DDC
            if (internal) continue;
            bool ok = false;
            const int current = ddc(display, "get").toInt(&ok);
            if (!ok || current < 0) continue;
            const int maximum = ddc(display, "max").toInt(&ok);
            if (!ok || maximum <= 0 || maximum > 65535 || current > maximum) continue;
            row["method"] = "DDC/CI";
            row["maximum"] = maximum;
            row["value"] = qRound(current * 100.0 / maximum);
            rows.append(row);
#endif
        }
        return rows;
    }
}

bool setBrightness(const QVariantMap &row)
{
    @autoreleasepool {
        const auto display = row.value("display").toUInt();
        if (!display || !CGDisplayIsActive(display) || identity(display) != row.value("uuid").toString()) return false;
        const int level = qBound(1, row.value("value").toInt(), 100);
        if (row.value("method") == "Apple")
            return apple().write && apple().write(display, level / 100.f) == 0;
#ifdef PRIZMA_MAC_DDC
        const int maximum = row.value("maximum").toInt();
        if (maximum > 0 && maximum <= 65535 && !CGDisplayIsBuiltin(display)) {
            const int raw = qMax(1, qRound(maximum * level / 100.0));
            return ddc(display, "set", raw) == "Writing " + QByteArray::number(raw);
        }
#endif
        return false;
    }
}
}
