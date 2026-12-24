#pragma once

#include "panel_performance.h"

#include <QCoreApplication>
#include <QMouseEvent>
#include <QQuickItem>

// Isolated benchmark; sends the same local Qt events without moving the desktop pointer.
class PanelPerformanceScenario final : public QObject
{
public:
    explicit PanelPerformanceScenario(QQuickWindow &window)
        : QObject(&window), m_window(window), m_performance(window, false, nullptr)
    {
        m_move.setTimerType(Qt::PreciseTimer);
        m_move.setInterval(160);
        QObject::connect(&m_move, &QTimer::timeout, this, &PanelPerformanceScenario::movePointer);
        QTimer::singleShot(1250, Qt::PreciseTimer, this, [this] {
            m_target = m_window.findChild<QQuickItem *>(QStringLiteral("activityButton"));
            if (!m_target || !m_target->isVisible() || m_target->width() <= 0) {
                std::fputs("Prizma: no visible hover target in performance scenario.\n", stderr);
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
    bool m_hover = false;
};
