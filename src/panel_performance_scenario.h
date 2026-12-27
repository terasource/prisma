#pragma once

#include "panel_performance.h"

#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#include <atomic>
#include <utility>
#include <QMouseEvent>
#include <QQuickItem>

// Isolated benchmark; sends the same local Qt events without moving the desktop pointer.
class PanelPerformanceScenario final : public QObject
{
public:
    // Require the wrapper's dedicated profile for the real Linux host. This
    // prevents a casual direct command from reusing a live profile.
    static bool isolatedProfile()
    {
        const QFileInfo root(QString::fromUtf8(qgetenv("PRIZMA_PERF_ISOLATED_ROOT")));
        const auto base = root.canonicalFilePath();
        if (base.isEmpty() || !root.isDir() || root.isSymLink() || base == QDir::rootPath()) return false;
        const std::pair<const char *, const char *> paths[] = {
            {"HOME", "home"}, {"XDG_CONFIG_HOME", "config"}, {"XDG_DATA_HOME", "data"},
            {"XDG_CACHE_HOME", "cache"}, {"XDG_STATE_HOME", "state"}, {"XDG_RUNTIME_DIR", "runtime"}};
        for (const auto &[key, child] : paths) {
            const QFileInfo path(QString::fromUtf8(qgetenv(key)));
            if (!path.isDir() || path.isSymLink() || path.canonicalFilePath() != base + '/' + QString::fromLatin1(child)) return false;
        }
        return true;
    }

    explicit PanelPerformanceScenario(QQuickWindow &window, QElapsedTimer started, qint64 qmlReadyMs)
        : QObject(&window), m_window(window), m_performance(window, false, nullptr)
    {
        QObject::connect(&window, &QQuickWindow::frameSwapped, this, [this, started, qmlReadyMs] {
            if (m_firstFrame.exchange(true)) return;
            const auto first = started.elapsed();
            std::fprintf(stderr, "Prizma startup | qml_ready_ms=%lld first_frame_ms=%lld rss_kib=%lld\n",
                static_cast<long long>(qmlReadyMs), static_cast<long long>(first),
                static_cast<long long>(PanelPerformance::currentRssKiB()));
            std::fflush(stderr);
        }, Qt::DirectConnection);
        m_move.setTimerType(Qt::PreciseTimer);
        m_move.setInterval(160);
        QObject::connect(&m_move, &QTimer::timeout, this, &PanelPerformanceScenario::movePointer);
        QTimer::singleShot(1250, Qt::PreciseTimer, this, [this] {
            m_target = m_window.findChild<QQuickItem *>(QStringLiteral("activityButton"));
            if (!m_firstFrame.load() || !m_target || !m_target->isVisible() || m_target->width() <= 0) {
                std::fputs("Prizma: no initial frame or visible hover target in performance scenario.\n", stderr);
                QCoreApplication::exit(1);
                return;
            }
            m_performance.reset();
            QTimer::singleShot(5000, Qt::PreciseTimer, this, [this] {
                report(QLatin1String("idle"));
                m_move.start();
                movePointer();
                QTimer::singleShot(5000, Qt::PreciseTimer, this, [this] {
                    m_move.stop();
                    report(QLatin1String("hover"));
                    QCoreApplication::quit();
                });
            });
        });
    }

private:
    void report(QLatin1String phase)
    {
        m_performance.report(phase, m_window.property("lightAppearance").toBool());
    }

    void movePointer()
    {
        m_hover = !m_hover;
        const auto position = m_hover
            ? m_target->mapToScene(QPointF(m_target->width() / 2, m_target->height() / 2))
            : QPointF(m_window.width() / 2, m_window.height() - 4);
        QMouseEvent event(QEvent::MouseMove, position, m_window.mapToGlobal(position.toPoint()),
                          Qt::NoButton, Qt::NoButton, Qt::NoModifier);
        QCoreApplication::sendEvent(&m_window, &event);
    }

    QQuickWindow &m_window;
    PanelPerformance m_performance;
    QTimer m_move;
    QQuickItem *m_target = nullptr;
    std::atomic_bool m_firstFrame = false;
    bool m_hover = false;
};
