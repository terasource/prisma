#pragma once

#include <QSettings>

// A startup marker covers only the vulnerable initial phase. Recovery changes
// the active appearance, never the saved theme, user files or OS taskbar.
class StartupRecovery final
{
public:
    enum class Request { Normal, Safe, Retry };
    static QString marker() { return QStringLiteral("runtime/startupInProgress"); }

    explicit StartupRecovery(QSettings &settings, Request request) : m_settings(settings)
    {
        m_recovering = request == Request::Normal && m_settings.value(marker(), false).toBool();
        m_safe = request == Request::Safe || m_recovering;
        if (!m_safe) {
            m_settings.setValue(marker(), true);
            m_settings.sync();
            m_armed = m_settings.status() == QSettings::NoError;
            // If we cannot durably arm recovery, use the simple appearance.
            m_safe = !m_armed;
        }
    }
    bool safeMode() const { return m_safe; }
    bool recovering() const { return m_recovering; }
    bool armed() const { return m_armed; }
    bool finish()
    {
        if (!m_armed) return true;
        m_settings.remove(marker());
        m_settings.sync();
        const bool cleared = m_settings.status() == QSettings::NoError;
        if (cleared) m_armed = false;
        return cleared;
    }
private:
    QSettings &m_settings;
    bool m_safe = false, m_recovering = false, m_armed = false;
};
