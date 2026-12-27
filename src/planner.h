#pragma once

#include <QObject>
#include <QSettings>
#include <QVariantList>
#include <QUrl>

class Planner final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList tasks READ tasks NOTIFY tasksChanged)
    Q_PROPERTY(QVariantList events READ events NOTIFY eventsChanged)

public:
    explicit Planner(QObject *parent = nullptr);
    QVariantList tasks() const;
    QVariantList events() const;

    Q_INVOKABLE bool addTask(const QString &title);
    Q_INVOKABLE bool addProjectTask(const QString &title, const QString &projectPath);
    Q_INVOKABLE bool setCompleted(const QString &id, bool completed);
    Q_INVOKABLE bool removeTask(const QString &id);
    Q_INVOKABLE bool addEvent(const QString &date, const QString &time, const QString &title, const QString &link = {});
    // Unlike an event, a reminder has an exact moment and is announced then, not before.
    Q_INVOKABLE bool addReminder(double at, const QString &title);
    Q_INVOKABLE bool removeEvent(const QString &id);
    // Preview a selected local file. A one-use token binds the confirmed import
    // to these sanitized in-memory records, not a file that might later change.
    Q_INVOKABLE QVariantMap previewIcs(const QUrl &url);
    Q_INVOKABLE int confirmIcs(const QString &token);
    Q_INVOKABLE void cancelIcs(const QString &token);
    // Opens the meeting address stored with the event.
    Q_INVOKABLE bool joinEvent(const QString &id) const;
    // A web address typed with or without https://, or nothing if it is not one.
    static QString webLink(const QString &text);
    Q_INVOKABLE bool openInCalendar(const QString &id) const;

Q_SIGNALS:
    void tasksChanged();
    void eventsChanged();

private:
    bool saveTask(const QString &title, const QString &projectPath);
    QVariantList records(const QString &group) const;
    bool save(QString group, QVariantMap record);
    bool remove(QString group, const QString &id);
    QSettings m_settings;
    QVariantList m_importPreview;
    QString m_importToken;
};
