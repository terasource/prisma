#pragma once

#include <QObject>
#include <QTimer>
#include <QVariantList>

// Packages waiting to be updated. Looking needs no rights; updating opens a terminal and asks there.
class SystemUpdates final : public QObject
{
    Q_OBJECT
    // Each { name, from, to, aur }.
    Q_PROPERTY(QVariantList packages READ packages NOTIFY changed)
    Q_PROPERTY(int count READ count NOTIFY changed)
    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(bool failed READ failed NOTIFY changed)
    Q_PROPERTY(bool restartNeeded READ restartNeeded NOTIFY changed)
    Q_PROPERTY(qint64 checkedAt READ checkedAt NOTIFY changed)

public:
    explicit SystemUpdates(bool live, QObject *parent = nullptr);
    QVariantList packages() const { return m_packages; }
    int count() const { return int(m_packages.size()); }
    bool available() const { return !m_checker.isEmpty(); }
    bool busy() const { return m_busy; }
    bool failed() const { return m_failed; }
    bool restartNeeded() const { return m_restart; }
    qint64 checkedAt() const { return m_checkedAt; }
    // Unless forced, a look within the last quarter of an hour still counts.
    Q_INVOKABLE void check(bool force);
    Q_INVOKABLE bool upgrade();
    static QVariantList read(const QString &output, bool aur);

Q_SIGNALS:
    void changed();

private:
    void askHelper(const QVariantList &found);
    void finish(const QVariantList &found, bool failed);
    QString m_checker, m_helper;
    QVariantList m_packages;
    QTimer m_timer;
    bool m_busy = false, m_failed = false, m_restart = false;
    qint64 m_checkedAt = 0;
};
