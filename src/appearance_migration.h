#pragma once

#include "glass_preferences.h"
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSettings>
#include <QSet>
#include <QVariantMap>

namespace AppearanceMigration {
enum class Result { Current, Migrated, Deferred };
constexpr qsizetype maxSavedThemeBytes = 128 * 1024;

// Preserve a malformed legacy store exactly as it was. Build the complete new
// snapshot before changing any settings; the marker is written last with the
// same atomic QSettings sync as the data. Only called during a normal startup.
inline Result adopt(QSettings &settings)
{
    if (settings.value("panel/look", 0).toInt() >= 2) return Result::Current;
    if (settings.status() != QSettings::NoError) return Result::Deferred;
    bool hasLegacy = settings.contains("notch/notchMode") || settings.contains("panel/appearance");
    for (const auto &preference : glassOptions)
        hasLegacy |= settings.contains(QStringLiteral("panel/glass/") + QLatin1String(preference.name));
    if (!hasLegacy) {
        settings.setValue("panel/look", 2);
        settings.sync();
        return settings.status() == QSettings::NoError ? Result::Migrated : Result::Deferred;
    }

    const auto raw = settings.value("notch/savedThemes", QStringLiteral("[]")).toString();
    if (raw.size() > maxSavedThemeBytes) return Result::Deferred;
    const auto bytes = raw.toUtf8();
    if (bytes.size() > maxSavedThemeBytes) return Result::Deferred;
    QJsonParseError error;
    const auto parsed = QJsonDocument::fromJson(bytes, &error);
    if (error.error != QJsonParseError::NoError || !parsed.isArray()) return Result::Deferred;
    auto themes = parsed.array();
    // Never evict an existing user's saved theme to make room for this migration.
    if (themes.size() >= 12) return Result::Deferred;
    QSet<QString> names;
    for (const auto &entry : themes) {
        if (!entry.isObject()) return Result::Deferred;
        const auto theme = entry.toObject();
        const auto name = theme.value("name").toString().trimmed();
        const int preset = theme.value("preset").toInt(-99);
        if (name.isEmpty() || preset < -1 || preset > 3 || !theme.value("values").isObject()) return Result::Deferred;
        names.insert(name);
    }
    bool ok = false;
    const int preset = settings.value("panel/appearance", -1).toInt(&ok);
    if (!ok || preset < -1 || preset > 3) return Result::Deferred;
    const QVariantMap legacyDefaults{{"cornerRoundness", 50}, {"glassTransparency", 7}, {"shadowStrength", 65}, {"glowStrength", 60},
                                     {"rimThickness", 36}, {"rimTransparency", 68}, {"rimColor", 0}, {"blurBehind", 1}, {"widgetSpacing", 8}};
    QJsonObject values;
    for (const auto &preference : glassOptions) {
        const auto name = QString::fromLatin1(preference.name);
        const auto key = QStringLiteral("panel/glass/") + name;
        const int value = settings.value(key, legacyDefaults.value(name, preference.defaultValue)).toInt(&ok);
        if (!ok || value < 0 || value > preference.maximum) return Result::Deferred;
        values.insert(name, value);
    }
    auto name = QStringLiteral("Eski görünüm");
    for (int suffix = 2; names.contains(name); ++suffix) name = QStringLiteral("Eski görünüm %1").arg(suffix);
    themes.append(QJsonObject{{"name", name}, {"preset", preset}, {"values", values}});
    const auto migrated = QJsonDocument(themes).toJson(QJsonDocument::Compact);
    if (migrated.size() > maxSavedThemeBytes) return Result::Deferred;

    settings.setAtomicSyncRequired(true);
    settings.setValue("notch/savedThemes", QString::fromUtf8(migrated));
    for (const auto &preference : glassOptions)
        settings.remove(QStringLiteral("panel/glass/") + QLatin1String(preference.name));
    settings.setValue("panel/appearance", 3);
    settings.setValue("panel/look", 2);
    settings.sync();
    return settings.status() == QSettings::NoError ? Result::Migrated : Result::Deferred;
}
}
