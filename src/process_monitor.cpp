#include "process_monitor.h"

#include <QFutureWatcher>
#include <QtConcurrentRun>
#include <utility>

void ProcessDelta::clear()
{
    m_previous.clear();
    m_total = 0;
    m_aggregateCounters.clear();
    m_aggregateQuantum = 0;
    m_valid = false;
}

QVariantList ProcessDelta::apply(const ProcessFrame &frame)
{
    if (!frame.available) { clear(); return {}; }
    QVariantList rows;
    QHash<uint, Baseline> next;
    bool aggregateComparable = frame.aggregateQuantum == m_aggregateQuantum
        && frame.aggregateCounters.size() == m_aggregateCounters.size();
    if (aggregateComparable) {
        for (qsizetype i = 0; i < frame.aggregateCounters.size(); ++i)
            if (frame.aggregateCounters.at(i) < m_aggregateCounters.at(i)) {
                aggregateComparable = false;
                break;
            }
    }
    const auto totalDelta = m_valid && frame.totalValid && aggregateComparable && frame.total > m_total
        ? frame.total - m_total : 0;
    for (const auto &process : frame.processes) {
        double cpu = -1.0;
        const auto old = m_previous.constFind(process.pid);
        if (totalDelta && process.ticksValid && old != m_previous.cend() && old->ticksValid
            && old->start == process.start && process.ticks >= old->ticks && process.ticks - old->ticks <= totalDelta)
            cpu = 100.0 * double(process.ticks - old->ticks) / double(totalDelta);
        rows.append(QVariantMap{{"pid", process.pid}, {"name", process.name}, {"cpu", cpu}, {"ramBytes", process.ramBytes}});
        next.insert(process.pid, {process.start, process.ticks, process.ticksValid});
    }
    m_previous = std::move(next);
    m_total = frame.total;
    m_aggregateCounters = frame.aggregateCounters;
    m_aggregateQuantum = frame.aggregateQuantum;
    m_valid = frame.totalValid;
    return rows;
}

ProcessMonitor::ProcessMonitor(bool enabled, Reader reader, int intervalMs, bool cpuSupported)
    : m_reader(std::move(reader)), m_supported(enabled && bool(m_reader)), m_cpuSupported(cpuSupported)
{
    m_timer.setInterval(qMax(50, intervalMs));
    connect(&m_timer, &QTimer::timeout, this, &ProcessMonitor::request);
}

ProcessMonitor::~ProcessMonitor()
{
    if (m_cancel) m_cancel->store(true);
}

void ProcessMonitor::clear()
{
    if (m_cancel) m_cancel->store(true);
    m_rows.clear();
    m_delta.clear();
    m_sampleAvailable = false;
    m_partial = false;
}

void ProcessMonitor::watch(bool active)
{
    active = active && m_supported && !m_blocked;
    if (active == m_watching) return;
    m_watching = active;
    ++m_generation;
    if (!active) { m_timer.stop(); clear(); }
    else m_timer.start();
    Q_EMIT changed();
    if (active) request();
}

void ProcessMonitor::setBlocked(bool blocked)
{
    if (m_blocked == blocked) return;
    m_blocked = blocked;
    if (blocked) watch(false);
    Q_EMIT changed();
}

void ProcessMonitor::request()
{
    if (!m_watching || m_blocked || m_busy || !m_supported) return;
    m_busy = true;
    const auto generation = m_generation;
    const auto token = std::make_shared<std::atomic_bool>(false);
    m_cancel = token;
    Q_EMIT changed();
    auto *watcher = new QFutureWatcher<ProcessFrame>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher, generation, token] {
        m_busy = false;
        const bool current = m_watching && !m_blocked && generation == m_generation && !token->load();
        if (current) {
            auto frame = watcher->result();
            if (!m_cpuSupported) frame.totalValid = false;
            m_rows = m_delta.apply(frame);
            m_sampleAvailable = frame.available;
            m_partial = frame.partial;
        }
        m_cancel.reset();
        watcher->deleteLater();
        Q_EMIT changed();
        // Reopening while an old sample was winding down gets fresh data.
        if (!current && m_watching && !m_blocked) request();
    });
    watcher->setFuture(QtConcurrent::run([reader = m_reader, token] {
        return token->load() ? ProcessFrame{} : reader(token.get());
    }));
}
