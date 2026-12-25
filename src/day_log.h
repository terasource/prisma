#pragma once

#include <QDate>
#include <QDateTime>
#include <QObject>
#include <QTimer>
#include <QVariantList>
#include <functional>

// How long each project or program was in front today. Names and durations only, kept in one local file.
class DayLog final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    Q_PROPERTY(QVariantList entries READ entries NOTIFY changed)
    Q_PROPERTY(int seconds READ seconds NOTIFY changed)

public:
    using Clock = std::function<QDateTime()>;
    // Without a file nothing is stored; the clock is replaced in tests.
    DayLog(const QString &file, bool enabled, QObject *parent = nullptr, Clock clock = {});
    ~DayLog() override;
    bool enabled() const { return m_enabled; }
    void setEnabled(bool enabled);
    QVariantList entries() const; // Longest first.
    int seconds() const;
    void setForeground(const QString &app, const QString &projectPath);
    void setIdle(bool idle);
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void clear();

public Q_SLOTS:
    void setLocked(bool locked);

Q_SIGNALS:
    void changed();
    void enabledChanged(bool enabled);

private:
    struct Entry { QString app, project; qint64 ms = 0; };
    void settle();
    void load();
    void save();
    QString m_file;
    Clock m_clock;
    QTimer m_timer;
    QDate m_day;
    QDateTime m_mark;
    QList<Entry> m_entries;
    QString m_app, m_project;
    bool m_enabled, m_idle = false, m_locked = false, m_unsaved = false;
};
