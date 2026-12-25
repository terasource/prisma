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

Q_SIGNALS:
    void enabledChanged();

private:
    bool m_live;
};
