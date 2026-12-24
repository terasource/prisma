#pragma once

#include <QObject>
#include <QSettings>
#include <QVariantList>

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
    Q_INVOKABLE bool addEvent(const QString &date, const QString &time, const QString &title);
    Q_INVOKABLE bool removeEvent(const QString &id);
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
};
