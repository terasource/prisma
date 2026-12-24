#pragma once

#include <gio/gdesktopappinfo.h>

#include <QJsonObject>
#include <QString>

bool launchDesktopApplication(GDesktopAppInfo *application, const QString &activationToken);
QJsonObject launchProfileApplication(const QString &desktopId, const QString &app, bool anotherWindow);
