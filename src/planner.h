#pragma once

#include <QObject>
#include <QSettings>
#include <QVariantList>
#include <QVariantMap>
#include <QUrl>

class Planner final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList tasks READ tasks NOTIFY tasksChanged)
    Q_PROPERTY(QVariantList events READ events NOTIFY eventsChanged)
    Q_PROPERTY(int checklistLimit READ checklistLimit CONSTANT)
    Q_PROPERTY(QVariantMap taskUndo READ taskUndo NOTIFY tasksChanged)

public:
    explicit Planner(QObject *parent = nullptr);
    QVariantList tasks() const;
    QVariantList events() const;
    int checklistLimit() const;
    QVariantMap taskUndo() const;

    Q_INVOKABLE bool addTask(const QString &title);
    // Optional local date only. An empty string clears or omits the date.
    Q_INVOKABLE bool addTaskWithDueDate(const QString &title, const QString &date);
    Q_INVOKABLE bool setTaskDueDate(const QString &id, const QString &date, const QString &expected);
    Q_INVOKABLE bool renameTask(const QString &id, const QString &title, const QString &expected);
    Q_INVOKABLE bool addProjectTask(const QString &title, const QString &projectPath);
    Q_INVOKABLE bool setCompleted(const QString &id, bool completed);
    Q_INVOKABLE bool removeTask(const QString &id);
    // Optional flat checklist, keyed by the existing task UUID and a distinct
    // local item UUID. Parent task completion remains independent.
    Q_INVOKABLE bool addChecklistItem(const QString &taskId, const QString &title);
    Q_INVOKABLE bool setChecklistItemCompleted(const QString &taskId, const QString &itemId, bool completed);
    Q_INVOKABLE bool renameChecklistItem(const QString &taskId, const QString &itemId,
                                         const QString &title, const QString &expected);
    // Move one exact item by a single step, only if the reviewed ID order is current.
    Q_INVOKABLE bool moveChecklistItem(const QString &taskId, const QString &itemId, int delta,
                                       const QVariantList &expectedOrder);
    Q_INVOKABLE bool removeChecklistItem(const QString &taskId, const QString &itemId);
    // Only the last deletion, session-local, with an exact reviewed token.
    Q_INVOKABLE bool undoTaskDeletion(const QString &token);
    Q_INVOKABLE bool addEvent(const QString &date, const QString &time, const QString &title, const QString &link = {});
    Q_INVOKABLE QString timedEventTimeError(const QString &date, const QString &time, const QString &endTime) const;
    Q_INVOKABLE bool addTimedEvent(const QString &date, const QString &time, const QString &endTime,
                                   const QString &title, const QString &link = {});
    // Unlike an event, a reminder has an exact moment and is announced then, not before.
    Q_INVOKABLE bool addReminder(double at, const QString &title);
    Q_INVOKABLE bool removeEvent(const QString &id);
    // One reviewed local appointment. The token binds all persisted fields.
    Q_INVOKABLE QVariantMap reviewLocalEvent(const QString &id);
    Q_INVOKABLE QString updateLocalEvent(const QString &token, const QString &date, const QString &time,
                                         const QString &endTime, const QString &title, const QString &link);
    Q_INVOKABLE void cancelLocalEventEdit(const QString &token);
    // Preview a selected local file. A one-use token binds the confirmed import
    // to these sanitized in-memory records, not a file that might later change.
    Q_INVOKABLE QVariantMap previewIcs(const QUrl &url);
    Q_INVOKABLE QVariantMap previewLabeledIcs(const QUrl &url, const QString &calendarLabel);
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
    bool saveTask(const QString &title, const QString &projectPath, const QString &dueDate = {});
    bool saveEvent(const QString &date, const QString &time, const QString &title, const QString &link,
                   const QVariantMap &interval = {});
    QVariantMap storedTask(const QString &id) const;
    bool saveTaskChange(const QVariantMap &before, const QVariantMap &after);
    void invalidateTaskUndo(const QString &id);
    bool taskUndoMatches() const;
    struct TaskDeletion {
        QString token, taskId;
        QVariantMap before, expected;
        bool wholeTask = false;
    };
    TaskDeletion m_taskDeletion;
    QVariantList records(const QString &group) const;
    bool save(QString group, QVariantMap record);
    bool remove(QString group, const QString &id);
    QSettings m_settings;
    struct EventEdit {
        QString token, id;
        QVariantMap expected, draft;
    };
    EventEdit m_eventEdit;
    QVariantList m_importPreview;
    QString m_importToken;
};
