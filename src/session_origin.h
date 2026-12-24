#pragma once

#include <QString>
#include <QUrl>

// The application that last wrote to a session's transcript, as the tool itself recorded it
// (for example "t3-code", "claude-desktop", "claude-vscode" or "cli"). Empty when unknown.
QString claudeSessionOrigin(const QString &projects, const QString &session);
QString codexSessionOrigin(const QString &sessions, const QString &session);
bool isT3Origin(const QString &origin);

// A t3code:// link to the thread that owns a provider session, or an empty URL.
QUrl t3ThreadUrl(const QString &userdata, const QString &provider, const QString &session);
