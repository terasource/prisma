#pragma once

#include "platform.h"
#include <QGuiApplication>
#include <QScreen>
#include <QSettings>

#ifdef PRIZMA_LINUX_SHELL
#include "linux_display.h"
#include "linux_shell.h"
#include "linux_hyprland.h"
#include <QFutureWatcher>
#include <QtConcurrentRun>

// Portable Linux never substitutes a click-through overlay for hardware
// brightness or compositor night light. NativeSession owns real brightness.
class Comfort final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool nightAvailable READ available NOTIFY changed)
    Q_PROPERTY(bool nightLight READ enabled NOTIFY changed)
    Q_PROPERTY(int warmth READ warmth WRITE setWarmth NOTIFY changed)
    Q_PROPERTY(bool softwareDimmer READ softwareDimmer CONSTANT)
    Q_PROPERTY(QVariantMap devices READ devices NOTIFY devicesChanged)
    Q_PROPERTY(bool awake READ awake WRITE setAwake NOTIFY changed)
public:
    explicit Comfort(bool testing) : m_testing(testing) {}
    bool softwareDimmer() const { return false; }
    bool available() const { return !m_busy && m_state.value("available").toBool(); }
    bool enabled() const { return m_state.value("enabled").toBool(); }
    bool awake() const { return false; }
    int warmth() const { return m_state.value("warmth", 45).toInt(); }
    QVariantMap devices() const { return {}; }
    void setAwake(bool) {}
    void setWarmth(int value) {
        if (available() && enabled() && value != warmth())
            run(true, true, qBound(1, value, 100));
    }
    Q_INVOKABLE void refresh() { run(false, false, 45); }
    Q_INVOKABLE void toggleNightLight() {
        if (available()) run(true, !enabled(), warmth());
    }
    Q_INVOKABLE void setBrightness(int, const QString & = {}) {}
    bool valid() const { return devices().isEmpty() && !available() && !enabled(); }
Q_SIGNALS:
    void changed();
    void devicesChanged();
private:
    void run(bool writing, bool enabled, int warmth) {
        if (m_testing || m_busy || LinuxShell::host() != LinuxHostPolicy::ExtraHost::Hyprland) return;
        m_busy = true;
        Q_EMIT changed();
        const auto expected = m_state;
        auto *watcher = new QFutureWatcher<QVariantMap>(this);
        connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher] {
            m_busy = false;
            m_state = watcher->result();
            watcher->deleteLater();
            Q_EMIT changed();
        });
        watcher->setFuture(QtConcurrent::run([expected, writing, enabled, warmth] {
            if (!LinuxHyprland::available()) return QVariantMap();
            if (!writing) return LinuxDisplay::nightState();
            const auto result = LinuxDisplay::setNight(expected, enabled, warmth);
            // A stale review or failed command must not leave an optimistic
            // toggle. Refresh the observed native state, without retrying.
            return result.isEmpty() ? LinuxDisplay::nightState() : result;
        }));
    }
    QVariantMap m_state;
    bool m_testing = false, m_busy = false;
};
#else
// A separate tint per output leaves the system colour profile and schedule intact.
class Comfort final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool nightAvailable READ available CONSTANT)
    Q_PROPERTY(bool nightLight READ enabled NOTIFY changed)
    Q_PROPERTY(int warmth READ warmth WRITE setWarmth NOTIFY changed)
    Q_PROPERTY(QVariantMap devices READ devices NOTIFY devicesChanged)
    Q_PROPERTY(bool awake READ awake WRITE setAwake NOTIFY changed)
public:
    explicit Comfort(bool testing) : m_testing(testing)
    {
        if (!testing) m_warmth = qBound(1, QSettings().value("comfort/warmth", 45).toInt(), 100);
        for (auto *screen : qGuiApp->screens()) add(screen);
        connect(qGuiApp, &QGuiApplication::screenAdded, this, &Comfort::add);
        connect(qGuiApp, &QGuiApplication::screenRemoved, this, [this](QScreen *screen) {
            m_ids.remove(screen);
            m_levels.remove(screen);
            delete m_layers.take(screen);
            Q_EMIT devicesChanged();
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
        for (auto *screen : m_ids.keys()) update(screen);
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
        for (auto *screen : m_ids.keys()) update(screen);
        Q_EMIT changed();
    }
    QVariantMap devices() const
    {
        QVariantList rows;
        for (auto *screen : qGuiApp->screens()) {
            if (!m_ids.contains(screen)) continue;
            rows.append(QVariantMap{{"id", m_ids.value(screen)}, {"label", screen->name()},
                                    {"value", m_levels.value(screen, 100)}});
        }
        return {{"brightnessDisplays", rows}};
    }
    Q_INVOKABLE void setBrightness(int value, const QString &id = {})
    {
        for (auto *screen : m_ids.keys()) {
            if (!id.isEmpty() && id != m_ids.value(screen)) continue;
            m_levels[screen] = qBound(1, value, 100);
            update(screen);
        }
        Q_EMIT devicesChanged();
    }
    bool valid() const
    {

        for (auto *screen : qGuiApp->screens()) {
            auto *layer = m_layers.value(screen);
            if (!m_enabled && m_levels.value(screen, 100) == 100) {
                if (layer) return false;
                continue;
            }
            if (!layer || layer->geometry() != screen->geometry() || layer->color() != tint(screen)
                || !layer->flags().testFlag(Qt::WindowTransparentForInput)
                || !layer->flags().testFlag(Qt::WindowDoesNotAcceptFocus)) return false;
        }
        return true;
    }
Q_SIGNALS:
    void changed();
    void devicesChanged();
private:
    // Compose the warm tint and black dimmer in a single click-through window.
    // Keep at least 25% transmission even at minimum software brightness.
    QColor tint(QScreen *screen) const
    {
        const double light = 0.25 + 0.0075 * m_levels.value(screen, 100);
        const double warm = m_enabled ? (6 + m_warmth * 70 / 100) / 255.0 : 0;
        const double alpha = 1 - light * (1 - warm);
        if (alpha <= 0) return Qt::transparent;
        const double scale = warm * light / alpha;
        return QColor(qRound(255 * scale), qRound(115 * scale), qRound(12 * scale), qRound(255 * alpha));
    }
    void add(QScreen *screen)
    {
        m_ids.insert(screen, QString::number(++m_nextId));
        update(screen);
        Q_EMIT devicesChanged();
    }
    void update(QScreen *screen)
    {
        const QColor color = tint(screen);
        if (color.alpha() == 0) {
            delete m_layers.take(screen);
            return;
        }
        if (auto *existing = m_layers.value(screen)) {
            existing->setColor(color);
            return;
        }
        auto *layer = new QQuickWindow;
        m_layers.insert(screen, layer);
        layer->setFlags(Qt::Tool | Qt::FramelessWindowHint | Qt::WindowStaysOnTopHint
                        | Qt::WindowTransparentForInput | Qt::WindowDoesNotAcceptFocus | Qt::NoDropShadowWindowHint);
        layer->setScreen(screen);
        layer->setColor(color);
        layer->setGeometry(screen->geometry());
        connect(screen, &QScreen::geometryChanged, layer, [layer](QRect rect) { layer->setGeometry(rect); });
        if (!m_testing) {
            Platform::configureTint(layer);
            layer->show();
        }
    }
    int m_nextId = 0;
    QHash<QScreen *, QString> m_ids;
    QHash<QScreen *, int> m_levels;
    QHash<QScreen *, QQuickWindow *> m_layers;
    bool m_testing, m_enabled = false, m_awake = false;
    int m_warmth = 45;
};

#endif
