#pragma once

#include <QCryptographicHash>
#include <QSettings>

// One local entry per application, never window titles, documents or launch commands.
class ScreenMemory
{
public:
    bool enabled() const { return m_enabled; }
    void setEnabled(bool enabled)
    {
        m_enabled = enabled;
        QSettings().setValue("windows/rememberScreens", enabled);
    }
    QString lookup(const QString &app) const
    {
        return m_enabled && !app.isEmpty() ? QSettings().value(key(app)).toString() : QString();
    }
    void save(const QString &app, const QString &screen)
    {
        if (m_enabled && !app.isEmpty() && !screen.isEmpty() && screen.size() <= 2048)
            QSettings().setValue(key(app), screen);
    }
private:
    static QString key(const QString &app)
    {
        return "lastScreen/" + QString::fromLatin1(QCryptographicHash::hash(app.toCaseFolded().toUtf8(),
            QCryptographicHash::Sha256).toHex());
    }
    bool m_enabled = QSettings().value("windows/rememberScreens", false).toBool();
};
