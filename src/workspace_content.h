#pragma once

#include <QHash>
#include <QSet>
#include <QJsonArray>
#include <QJsonObject>
#include <QString>
#include <QStringList>
#include <QVariantMap>
#include <QVariantList>
#include <utility>

struct WorkspaceCapture {
    QJsonArray windows;
    QStringList checkpointSources;
};

WorkspaceCapture captureWorkspaceAtSave(const QJsonArray &windows);
QJsonArray captureWorkspaceContent(const QJsonArray &windows);
QString workspaceContentSummary(const QJsonArray &windows);
QJsonObject launchWorkspaceWindow(const QJsonObject &window);

QVariantMap liveProjectTabSummary(const QStringList &checkpointUrls);


struct BrowserRestorePlan {
    QVariantList rows;
    QJsonArray windows;
    QList<std::pair<int, QString>> targets;
};

BrowserRestorePlan makeBrowserRestorePlan(const QJsonArray &windows, const QHash<QString, QSet<QString>> &alreadyOpen,
                                         const QSet<QString> &responded, const QHash<QString, QString> &soleProfile = {});
BrowserRestorePlan probeBrowserRestorePlan(const QJsonArray &windows);
QJsonArray selectedBrowserRestoreWindows(const BrowserRestorePlan &plan, const QVariantList &selected,
                                         const BrowserRestorePlan *refreshed = nullptr);
