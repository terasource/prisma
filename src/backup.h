#pragma once

#include <QObject>
#include <QUrl>
#include <QVariantMap>

// Settings, notes, reminders and window profiles in one file, for another computer or a bad day.
class Backup final : public QObject
{
    Q_OBJECT

public:
    // The folders hold window-profiles.json and notes.json; backups are written to `target`.
    Backup(const QString &configFolder, const QString &dataFolder, const QString &target, QObject *parent = nullptr);
    // The new file, or an empty address.
    Q_INVOKABLE QUrl create(const QString &prefix = QStringLiteral("Prizma-yedek"));
    // {valid, created, notes, profiles} without changing anything.
    Q_INVOKABLE QVariantMap inspect(const QUrl &file) const;
    // Backs up what is there now, then puts the file's content in its place. The panel must start again afterwards.
    Q_INVOKABLE bool restore(const QUrl &file);
    // Leaves and starts a new instance once this one is gone.
    Q_INVOKABLE void restart();

private:
    QString m_config, m_data, m_target;
};
