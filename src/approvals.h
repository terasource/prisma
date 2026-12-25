#pragma once

#include <QObject>
#include <QTimer>
#include <QVariantList>

// Permission questions from Claude Code that can be answered in the island. The prompt hook writes a question
// to a private folder and waits; whichever of Prizma and the assistant's own dialog answers first decides.
class Approvals final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList pending READ pending NOTIFY pendingChanged)
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)

public:
    Approvals(const QString &directory, bool enabled, QObject *parent = nullptr);
    ~Approvals() override;
    QVariantList pending() const { return m_pending; }
    bool enabled() const { return m_enabled; }
    void setEnabled(bool enabled);
    // Only questions currently shown can be answered, and an incomplete one can only be refused.
    Q_INVOKABLE bool answer(const QString &id, bool allow);
    void refresh();
    // Control and direction characters could make a command read differently from what would run.
    static QString visibleText(const QString &text);

Q_SIGNALS:
    void pendingChanged();
    void enabledChanged(bool enabled);

private:
    void listen();
    void stop();
    QString m_directory;
    bool m_enabled = false;
    QTimer m_timer;
    QVariantList m_pending;
};
