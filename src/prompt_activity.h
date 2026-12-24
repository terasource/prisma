#pragma once

#include "token_counts.h"

#include <QSet>
#include <QVariantList>

enum class PromptPhase { Inactive, Working, Tools, Writing, Approval, Finished, Stopped, Failed };

struct PromptState
{
    PromptPhase phase = PromptPhase::Inactive;
    QDateTime started;
    QDateTime updated;
    QDateTime modified;
    QString turn;
    QString session;
    QString cwd;
    QString project;
    QString model;
    QSet<QString> tools;
    int completedTools = 0;
    int planDone = 0;
    int planTotal = 0;
    qint64 offset = 0;
};

struct PromptScan
{
    QHash<QString, PromptState> files;
    QVariantList activities;
};

void readPromptEvent(PromptState &state, UsageProvider provider, const QJsonObject &event);
PromptScan scanPrompts(const QString &codexSessions, const QString &claudeProjects, const QDateTime &now,
                       const QHash<QString, PromptState> &previous, const QString &gemini = {});
