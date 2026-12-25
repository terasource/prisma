#pragma once

#include <gio/gdesktopappinfo.h>

#include <QJsonObject>
#include <QList>
#include <QString>
#include <QUrl>

bool launchDesktopApplication(GDesktopAppInfo *application, const QString &activationToken);
// Starts the application with files, or hands them to it if it is already running.
bool openWithDesktopApplication(GDesktopAppInfo *application, const QString &activationToken, const QList<QUrl> &files);
QJsonObject launchProfileApplication(const QString &desktopId, const QString &app, bool anotherWindow);
