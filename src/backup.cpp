#include "backup.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QProcess>
#include <QSaveFile>
#include <QSettings>
#include <QTemporaryDir>

namespace {
constexpr qint64 largest = 32 * 1024 * 1024;

// Belongs to this computer or this moment.
bool travels(const QString &key)
{
    return !key.startsWith(QStringLiteral("runtime/")) && key != u"panel/output" && key != u"notch/recordOutput";
}

QJsonDocument readJson(const QString &path)
{
    QFile file(path);
    return file.size() <= largest && file.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(file.readAll()) : QJsonDocument();
}

bool writeFile(const QString &path, const QByteArray &bytes)
{
    QDir().mkpath(QFileInfo(path).path());
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly))
        return false;
    file.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
    return file.write(bytes) == bytes.size() && file.commit();
}

QJsonObject readBackup(const QUrl &file)
{
    const auto content = file.isLocalFile() ? readJson(file.toLocalFile()).object() : QJsonObject();
    return content.value("format") == QStringLiteral("prizma-backup") && content.value("version").toInt() == 1
            && content.value("settings").isString() ? content : QJsonObject();
}
}

Backup::Backup(const QString &configFolder, const QString &dataFolder, const QString &target, QObject *parent)
    : QObject(parent), m_config(configFolder), m_data(dataFolder), m_target(target)
{
}

QUrl Backup::create(const QString &prefix)
{
    QTemporaryDir folder;
    if (!folder.isValid() || m_target.isEmpty())
        return {};
    // Written by QSettings itself, so every kind of value survives the way back.
    const auto copy = folder.filePath(QStringLiteral("settings.ini"));
    {
        const QSettings current;
        QSettings out(copy, QSettings::IniFormat);
        for (const auto &key : current.allKeys()) {
            if (travels(key))
                out.setValue(key, current.value(key));
        }
        out.sync();
        if (out.status() != QSettings::NoError)
            return {};
    }
    QFile settings(copy);
    if (!settings.open(QIODevice::ReadOnly))
        return {};
    const QJsonObject content{{"format", "prizma-backup"}, {"version", 1}, {"created", QDateTime::currentDateTime().toString(Qt::ISODate)},
        {"settings", QString::fromUtf8(settings.readAll())}, {"notes", readJson(m_data + QStringLiteral("/notes.json")).array()},
        {"profiles", QString::fromUtf8(readJson(m_config + QStringLiteral("/window-profiles.json")).toJson(QJsonDocument::Compact))}};
    const auto name = m_target + u'/' + prefix + QDateTime::currentDateTime().toString(QStringLiteral("-yyyyMMdd-HHmmss")) + QStringLiteral(".json");
    return writeFile(name, QJsonDocument(content).toJson()) ? QUrl::fromLocalFile(name) : QUrl();
}

QVariantMap Backup::inspect(const QUrl &file) const
{
    const auto content = readBackup(file);
    if (content.isEmpty())
        return {{"valid", false}};
    const auto profiles = QJsonDocument::fromJson(content.value("profiles").toString().toUtf8());
    const auto list = profiles.isArray() ? profiles.array() : profiles.object().value("profiles").toArray();
    return {{"valid", true}, {"created", content.value("created").toString()}, {"notes", content.value("notes").toArray().size()},
            {"profiles", list.size()}};
}

bool Backup::restore(const QUrl &file)
{
    const auto content = readBackup(file);
    QTemporaryDir folder;
    if (content.isEmpty() || !folder.isValid())
        return false;
    const auto copy = folder.filePath(QStringLiteral("settings.ini"));
    if (!writeFile(copy, content.value("settings").toString().toUtf8()))
        return false;
    const QSettings wanted(copy, QSettings::IniFormat);
    if (wanted.status() != QSettings::NoError || wanted.allKeys().isEmpty()
        || create(QStringLiteral("Prizma-geri-yuklemeden-once")).isEmpty())
        return false;
    const auto notes = content.value("notes").toArray();
    if (!notes.isEmpty() && !writeFile(m_data + QStringLiteral("/notes.json"), QJsonDocument(notes).toJson()))
        return false;
    const auto profiles = QJsonDocument::fromJson(content.value("profiles").toString().toUtf8());
    if (!profiles.isNull() && !writeFile(m_config + QStringLiteral("/window-profiles.json"), profiles.toJson()))
        return false;
    QSettings current;
    for (const auto &key : current.allKeys()) {
        if (travels(key))
            current.remove(key);
    }
    for (const auto &key : wanted.allKeys()) {
        if (travels(key))
            current.setValue(key, wanted.value(key));
    }
    current.sync();
    return current.status() == QSettings::NoError;
}

void Backup::restart()
{
    // The name on the bus is free only once this process has ended.
    QProcess::startDetached(QStringLiteral("/bin/sh"), {QStringLiteral("-c"),
        QStringLiteral("n=0; while kill -0 \"$1\" 2>/dev/null && [ $n -lt 100 ]; do sleep 0.1; n=$((n+1)); done; exec \"$2\""),
        QStringLiteral("prizma-restart"), QString::number(QCoreApplication::applicationPid()), QCoreApplication::applicationFilePath()});
    QCoreApplication::quit();
}
