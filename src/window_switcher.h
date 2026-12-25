#pragma once

#include <QObject>

// Prizma's look for KWin's Alt+Tab. Switching it off brings back the layout that was chosen before.
class WindowSwitcher final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)

public:
    explicit WindowSwitcher(bool live, QObject *parent = nullptr);
    bool enabled() const;
    void setEnabled(bool enabled);
    static bool install(const QString &folder);
    // Changes with the drawing: KWin keeps what it once loaded under a name until the session ends.
    static QString layoutName();

Q_SIGNALS:
    void enabledChanged();

private:
    void choose();
    void keepWindowsVisible();
    bool m_live;
};
