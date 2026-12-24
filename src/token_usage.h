#pragma once

#include "token_counts.h"
#include "prompt_activity.h"

#include <QElapsedTimer>
#include <QFutureWatcher>
#include <QNetworkAccessManager>
#include <QObject>
#include <QUrl>
#include <QVariantList>

#include <array>

struct LocalTokenReport
{
    QVariantList providers;
    QVariantList projects;
};

class TokenUsage final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList local READ local NOTIFY changed)
    Q_PROPERTY(QVariantList projects READ projects NOTIFY changed)
    Q_PROPERTY(QVariantList accounts READ accounts NOTIFY changed)
    Q_PROPERTY(bool refreshing READ refreshing NOTIFY changed)
    Q_PROPERTY(QVariantList activities READ activities NOTIFY activityChanged)

public:
    TokenUsage(bool readLocal, bool connectAccounts);
    QVariantList local() const { return m_local.providers; }
    QVariantList projects() const { return m_local.projects; }
    QVariantList accounts() const;
    bool refreshing() const;
    QVariantList activities() const { return m_activity.activities; }
    Q_INVOKABLE void refresh(bool forceAccounts);

Q_SIGNALS:
    void changed();
    void activityChanged();

private:
    struct Account {
        UsageProvider provider;
        QByteArray key;
        TokenCounts counts;
        QString error;
        QElapsedTimer checked;
        bool ready = false;
        bool pending = false;
    };

    void requestPage(size_t index, QUrl url, TokenCounts total, int page, const QDate &day);
    void refreshActivity();

    QNetworkAccessManager m_network;
    QFutureWatcher<LocalTokenReport> m_worker;
    QFutureWatcher<PromptScan> m_promptWorker;
    PromptScan m_activity;
    std::array<Account, 2> m_accounts;
    bool m_readLocal = false;
    QDate m_day;
    QDate m_workDay;
    LocalTokenReport m_local;
};
