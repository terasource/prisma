#pragma once

#include <QElapsedTimer>
#include <QFile>
#include <QObject>
#include <QQuickWindow>
#include <QTimer>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <ctime>
#include <cstdio>
#include <vector>

// Opt-in diagnostics. Measures frame cadence, not GPU execution time.
class PanelPerformance final : public QObject
{
public:
    PanelPerformance(QQuickWindow &window, bool periodic, QObject *parent) : QObject(parent)
    {
        m_sampleTime.start();
        QObject::connect(&window, &QQuickWindow::frameSwapped, this, [this] {
            const auto time = std::chrono::steady_clock::now().time_since_epoch();
            const auto ns = std::chrono::duration_cast<std::chrono::nanoseconds>(time).count();
            QMetaObject::invokeMethod(this, [this, ns] { recordFrame(ns); }, Qt::QueuedConnection);
        }, Qt::DirectConnection);
        if (periodic) {
            QObject::connect(&m_report, &QTimer::timeout, this, [this] { report(); });
            m_report.start(5000);
        }
    }

    static qint64 currentRssKiB()
    {
#ifdef Q_OS_LINUX
        // Current resident set of this process, not peak RSS or GPU memory.
        QFile status(QStringLiteral("/proc/self/status"));
        if (status.open(QIODevice::ReadOnly)) {
            while (true) {
                const auto line = status.readLine();
                if (line.isEmpty()) break;
                if (line.startsWith("VmRSS:")) {
                    bool valid = false;
                    const auto value = line.mid(6).simplified().split(' ').value(0).toLongLong(&valid);
                    if (valid && value > 0) return value;
                    break;
                }
            }
        }
#endif
        return -1;
    }

    void reset()
    {
        m_sampleTime.restart();
        m_cpu = std::clock();
        clearFrames();
    }

    void report(QLatin1String phase = {}, bool light = false)
    {
        const auto cpu = std::clock();
        const auto elapsedMs = m_sampleTime.restart();
        const auto cpuValid = cpu != std::clock_t(-1) && m_cpu != std::clock_t(-1) && elapsedMs > 0;
        const auto percent = cpuValid ? (cpu - m_cpu) * 100000.0 / (CLOCKS_PER_SEC * elapsedMs) : -1.0;
        m_cpu = cpu;
        std::sort(m_intervals.begin(), m_intervals.end());
        const auto value = [this](double q) -> QString {
            if (m_intervals.empty())
                return QStringLiteral("n/a");
            const auto rank = size_t(std::ceil(q * m_intervals.size()));
            return QString::number(m_intervals[rank - 1], 'f', 2);
        };
        QString line = QStringLiteral("Prizma perf | sample_ms=%1 frames=%2 intervals=%3 cpu_pct=%4 frame_interval_ms_p50=%5 frame_interval_ms_p95=%6 rss_kib=%7")
            .arg(elapsedMs).arg(m_frames).arg(m_intervals.size())
            .arg(cpuValid ? QString::number(percent, 'f', 2) : QStringLiteral("n/a"))
            .arg(value(.50), value(.95)).arg(currentRssKiB());
        if (!phase.isEmpty())
            line += QStringLiteral(" phase=%1 appearance=%2").arg(phase, light ? QStringLiteral("light") : QStringLiteral("normal"));
        std::fprintf(stderr, "%s\n", qPrintable(line));
        std::fflush(stderr);
        clearFrames();
    }

private:
    void recordFrame(qint64 ns)
    {
        ++m_frames;
        if (m_lastFrame > 0 && ns > m_lastFrame && m_intervals.size() < 4096)
            m_intervals.push_back(double(ns - m_lastFrame) / 1000000.0);
        m_lastFrame = ns;
    }

    void clearFrames()
    {
        m_intervals.clear();
        m_frames = 0;
        m_lastFrame = 0;
    }

    QTimer m_report;
    QElapsedTimer m_sampleTime;
    std::clock_t m_cpu = std::clock();
    qint64 m_lastFrame = 0;
    int m_frames = 0;
    std::vector<double> m_intervals;
};
