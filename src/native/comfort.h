#pragma once

#include "platform.h"
#include <QGuiApplication>
#include <QScreen>
#include <QSettings>

// A separate tint per output leaves the system colour profile and schedule intact.
class Comfort final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool nightAvailable READ available CONSTANT)
    Q_PROPERTY(bool nightLight READ enabled NOTIFY changed)
    Q_PROPERTY(int warmth READ warmth WRITE setWarmth NOTIFY changed)
    Q_PROPERTY(bool awake READ awake WRITE setAwake NOTIFY changed)
public:
    explicit Comfort(bool testing) : m_testing(testing)
    {
        if (!testing) m_warmth = qBound(1, QSettings().value("comfort/warmth", 45).toInt(), 100);
        connect(qGuiApp, &QGuiApplication::screenAdded, this, &Comfort::add);
        connect(qGuiApp, &QGuiApplication::screenRemoved, this, [this](QScreen *screen) {
            delete m_layers.take(screen);
        });
    }
    ~Comfort() override
    {
        if (m_awake && !m_testing) Platform::stayAwake(false);
        qDeleteAll(m_layers);
    }
    bool available() const { return true; }
    bool enabled() const { return m_enabled; }
    bool awake() const { return m_awake; }
    int warmth() const { return m_warmth; }
    void setWarmth(int value)
    {
        value = qBound(1, value, 100);
        if (m_warmth == value) return;
        m_warmth = value;
        if (!m_testing) QSettings().setValue("comfort/warmth", value);
        for (auto *layer : std::as_const(m_layers)) layer->setColor(tint());
        Q_EMIT changed();
    }
    void setAwake(bool value)
    {
        if (value == m_awake || (!m_testing && !Platform::stayAwake(value))) return;
        m_awake = value;
        Q_EMIT changed();
    }
    Q_INVOKABLE void refresh() {}
    Q_INVOKABLE void toggleNightLight()
    {
        m_enabled = !m_enabled;
        if (m_enabled) {
            for (auto *screen : qGuiApp->screens()) add(screen);
        } else {
            qDeleteAll(m_layers);
            m_layers.clear();
        }
        Q_EMIT changed();
    }
    bool valid() const
    {
        if (!m_enabled) return m_layers.isEmpty();
        for (auto *screen : qGuiApp->screens()) {
            auto *layer = m_layers.value(screen);
            if (!layer || layer->geometry() != screen->geometry() || layer->color() != tint()
                || !layer->flags().testFlag(Qt::WindowTransparentForInput)
                || !layer->flags().testFlag(Qt::WindowDoesNotAcceptFocus)) return false;
        }
        return true;
    }
Q_SIGNALS:
    void changed();
private:
    QColor tint() const { return QColor(255, 115, 12, 6 + m_warmth * 70 / 100); }
    void add(QScreen *screen)
    {
        if (!m_enabled || m_layers.contains(screen)) return;
        auto *layer = new QQuickWindow;
        m_layers.insert(screen, layer);
        layer->setFlags(Qt::Tool | Qt::FramelessWindowHint | Qt::WindowStaysOnTopHint
                        | Qt::WindowTransparentForInput | Qt::WindowDoesNotAcceptFocus | Qt::NoDropShadowWindowHint);
        layer->setScreen(screen);
        layer->setColor(tint());
        layer->setGeometry(screen->geometry());
        connect(screen, &QScreen::geometryChanged, layer, [layer](QRect rect) { layer->setGeometry(rect); });
        if (!m_testing) {
            Platform::configureTint(layer);
            layer->show();
        }
    }
    QHash<QScreen *, QQuickWindow *> m_layers;
    bool m_testing, m_enabled = false, m_awake = false;
    int m_warmth = 45;
};
