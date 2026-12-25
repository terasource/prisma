#pragma once

#include <QDate>
#include <QDateTime>
#include <QObject>
#include <QTimer>
#include <QVariantList>
#include <functional>

// How long a program or a site may be in front each day. It only tells when the time is up; nothing is closed.
class TimeLimits final : public QObject
{
    Q_OBJECT
    // { name, app, minutes, seconds }; without a program the name is looked for in the titles of browsers.
    Q_PROPERTY(QVariantList rules READ rules NOTIFY changed)

public:
    using Clock = std::function<QDateTime()>;
    TimeLimits(const QString &file, QObject *parent = nullptr, Clock clock = {});
    ~TimeLimits() override;
    QVariantList rules() const;
    void setForeground(const QString &app, const QString &title);
    void setIdle(bool idle);
    // A new name or an old one with other minutes; none or fewer takes it away.
    Q_INVOKABLE void set(const QString &name, const QString &app, int minutes);
    Q_INVOKABLE void refresh();
    static bool matches(const QString &name, const QString &wanted, const QString &app, const QString &title);

public Q_SLOTS:
    void setLocked(bool locked);

Q_SIGNALS:
    void changed();
    // Minutes left: five before the end, then none, then how far beyond, as a negative number.
    void reached(const QString &name, int minutes, int left);

private:
    struct Rule { QString name, app; int minutes = 0; qint64 ms = 0; int told = 0; };
    void settle();
    void load();
    void save();
    QString m_file;
    Clock m_clock;
    QTimer m_timer;
    QDate m_day;
    QDateTime m_mark;
    QList<Rule> m_rules;
    QString m_app, m_title;
    bool m_idle = false, m_locked = false;
};
