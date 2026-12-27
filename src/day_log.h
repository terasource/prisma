#pragma once

#include <QDate>
#include <QDateTime>
#include <QMap>
#include <QObject>
#include <QTimer>
#include <QVariantList>
#include <functional>

// How long each project or program was in front, for today and the six days before. Names and durations only,
// kept in one local file; older days are dropped.
class DayLog final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(QVariantList entries READ entries NOTIFY changed)
    Q_PROPERTY(int seconds READ seconds NOTIFY changed)
    // Seven rows, oldest first: {date, seconds}.
    Q_PROPERTY(QVariantList week READ week NOTIFY changed)
    Q_PROPERTY(QVariantList weekEntries READ weekEntries NOTIFY changed)

public:
    using Clock = std::function<QDateTime()>;
    // Without a file nothing is stored; the clock is replaced in tests.
    DayLog(const QString &file, bool enabled, QObject *parent = nullptr, Clock clock = {});
    ~DayLog() override;
    bool enabled() const { return m_enabled; }
    bool available() const { return !m_file.isEmpty(); }
    void setEnabled(bool enabled);
    QVariantList entries() const; // Longest first.
    int seconds() const;
    QVariantList week() const;
    QVariantList weekEntries() const;
    void setForeground(const QString &app, const QString &projectPath);
    void setIdle(bool idle);
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void clear(bool wholeWeek = false);

public Q_SLOTS:
    void setLocked(bool locked);

Q_SIGNALS:
    void changed();
    void enabledChanged(bool enabled);

private:
    struct Entry { QString app, project; qint64 ms = 0; };
    using Entries = QList<Entry>;
    static QVariantList rows(Entries entries);
    static void count(Entries &entries, const QString &app, const QString &project, qint64 ms);
    static qint64 total(const Entries &entries);
    void turnTo(const QDate &day);
    void settle();
    void load();
    void save();
    QString m_file;
    Clock m_clock;
    QTimer m_timer;
    QDate m_day;
    QDateTime m_mark;
    Entries m_entries;
    QMap<QDate, Entries> m_past;
    QString m_app, m_project;
    bool m_enabled, m_idle = false, m_locked = false, m_unsaved = false;
};
