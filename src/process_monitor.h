#pragma once

#include <QObject>
#include <QHash>
#include <QList>
#include <QTimer>
#include <QVariantList>
#include <atomic>
#include <memory>
#include <functional>

struct ProcessCounter {
    uint pid = 0;
    QString name;
    quint64 start = 0;
    quint64 ticks = 0;
    qint64 ramBytes = -1;
    bool ticksValid = false;
};
struct ProcessFrame {
    QList<ProcessCounter> processes;
    quint64 total = 0;
    bool available = false;
    bool totalValid = false;
    bool partial = false;
    // Optional per-component aggregate counters and unit size. Mac uses the
    // actual bounded per-CPU BSD counters, so a wrap/shape change cannot be
    // masked by another CPU's increasing counter. Linux/Windows are scalar.
    QList<quint32> aggregateCounters;
    quint64 aggregateQuantum = 0;
};

// Only the provided proc root and UID are examined. Tests supply a synthetic root.
ProcessFrame readProcessFrame(const QString &root, uint user, qint64 pageSize,
                              const std::atomic_bool *cancelled = nullptr);

class ProcessDelta final
{
public:
    QVariantList apply(const ProcessFrame &frame);
    void clear();
private:
    struct Baseline { quint64 start; quint64 ticks; bool ticksValid; };
    QHash<uint, Baseline> m_previous;
    quint64 m_total = 0;
    QList<quint32> m_aggregateCounters;
    quint64 m_aggregateQuantum = 0;
    bool m_valid = false;
};

// Explicit pane subscription. No persistent process history or modifying actions.
class ProcessMonitor final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool supported READ supported CONSTANT)
    Q_PROPERTY(bool cpuSupported READ cpuSupported CONSTANT)
    Q_PROPERTY(bool watching READ watching NOTIFY changed)
    Q_PROPERTY(bool blocked READ blocked NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(bool sampleAvailable READ sampleAvailable NOTIFY changed)
    Q_PROPERTY(bool partial READ partial NOTIFY changed)
    Q_PROPERTY(QVariantList rows READ rows NOTIFY changed)
public:
    using Reader = std::function<ProcessFrame(const std::atomic_bool *)>;
    explicit ProcessMonitor(bool enabled, Reader reader, int intervalMs = 2000, bool cpuSupported = true);
    explicit ProcessMonitor(bool enabled, QString root = QStringLiteral("/proc"),
                            uint user = uint(-1), qint64 pageSize = -1, int intervalMs = 2000);
    ~ProcessMonitor() override;
    bool supported() const { return m_supported; }
    bool cpuSupported() const { return m_cpuSupported; }
    bool watching() const { return m_watching; }
    bool blocked() const { return m_blocked; }
    bool busy() const { return m_busy; }
    bool sampleAvailable() const { return m_watching && !m_blocked && m_sampleAvailable; }
    bool partial() const { return m_watching && !m_blocked && m_partial; }
    QVariantList rows() const { return m_watching && !m_blocked ? m_rows : QVariantList{}; }
    Q_INVOKABLE void watch(bool active);
    void setBlocked(bool blocked);
Q_SIGNALS:
    void changed();
private:
    void request();
    void clear();
    Reader m_reader;
    bool m_supported, m_cpuSupported, m_watching = false, m_blocked = false, m_busy = false;
    bool m_sampleAvailable = false, m_partial = false;
    quint64 m_generation = 0;
    QTimer m_timer;
    QVariantList m_rows;
    ProcessDelta m_delta;
    std::shared_ptr<std::atomic_bool> m_cancel;
};
