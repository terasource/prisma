#pragma once

#include "prompt_focus_policy.h"

#include <QHash>
#include <QObject>
#include <QString>
#include <QVariantList>

class LayoutProfiles;
class TokenUsage;

class PromptNotifications final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList activities READ activities NOTIFY activitiesChanged)
    Q_PROPERTY(QVariantList history READ history NOTIFY historyChanged)
    Q_PROPERTY(bool focusQuiet READ focusQuiet WRITE setFocusQuiet NOTIFY focusPolicyChanged)
    Q_PROPERTY(bool completionPopups READ completionPopups WRITE setCompletionPopups NOTIFY focusPolicyChanged)
    Q_PROPERTY(bool focusAllowApprovals READ focusAllowApprovals WRITE setFocusAllowApprovals NOTIFY focusPolicyChanged)
    Q_PROPERTY(bool focusAllowCompletions READ focusAllowCompletions WRITE setFocusAllowCompletions NOTIFY focusPolicyChanged)

public:
    PromptNotifications(TokenUsage &tokens, LayoutProfiles &layouts, bool enabled);
    QVariantList activities() const { return m_activities; }
    QVariantList history() const;
    bool focusQuiet() const { return m_focusPolicy.quiet; }
    bool completionPopups() const { return m_focusPolicy.completionPopups; }
    void setCompletionPopups(bool value);
    bool focusAllowApprovals() const { return m_focusPolicy.focusAllowApprovals; }
    bool focusAllowCompletions() const { return m_focusPolicy.focusAllowCompletions; }
    void setFocusQuiet(bool value);
    void setFocusAllowApprovals(bool value);
    void setFocusAllowCompletions(bool value);
    Q_INVOKABLE bool openSession(const QString &source, const QString &session, const QString &cwd);
    Q_INVOKABLE bool openHistory(const QString &id);

Q_SIGNALS:
    void activitiesChanged();
    void historyChanged();
    void focusPolicyChanged();

private Q_SLOTS:
    void openAction(uint id, const QString &action);
    void closed(uint id, uint reason);

private:
    struct Destination {
        QString provider;
        QString session;
        QString cwd;
        QString service;
        QString tab;
        qint64 at = 0;

        static Destination fromJson(const QJsonObject &object);
        QJsonObject toJson() const;
        bool valid() const;
        bool hasTerminal() const;
    };
    struct Notice {
        Destination destination;
        QString id;
        bool approval = false;
        qint64 expires = 0;
    };

    void readEvents();
    void checkFinished(const QVariantList &activities);
    void refreshActivities(qint64 now);
    void loadHistory();
    void saveHistory();
    void record(const Destination &destination, const QString &id, bool approval, bool popup);
    void notify(const Notice &notice);
    bool open(const Destination &destination);
    bool focusKonsole(const Destination &destination);
    bool openOwner(const Destination &destination);
    bool reopen(const Destination &destination);

    LayoutProfiles &m_layouts;
    QString m_eventDirectory;
    QString m_historyPath;
    QString m_busId;
    const qint64 m_started;
    bool m_dirty = false;
    PromptFocusPolicy m_focusPolicy;
    QHash<QString, Destination> m_routes;
    QHash<QString, Notice> m_hookActivities;
    QHash<QString, qint64> m_completedTurns;
    QHash<QString, qint64> m_lastFinished;
    QHash<uint, Notice> m_notices;
    QList<Notice> m_history;
    QVariantList m_scannedActivities;
    QVariantList m_activities;
};
