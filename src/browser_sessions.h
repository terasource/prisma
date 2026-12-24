#pragma once

#include <QByteArray>
#include <QList>
#include <QRectF>
#include <QStringList>

struct BrowserWindow {
    QRectF bounds;
    QString title;
    QStringList urls;
    QString profile;
};

QString webAddress(const QString &address);
QList<BrowserWindow> readFirefoxWindows(const QByteArray &session);
QList<BrowserWindow> readChromiumWindows(const QByteArray &session);
