#pragma once

#include <QVariantMap>
#include <QQuickWindow>

namespace Platform {
struct Windows {
    QVariantList rows;
    QString active;
    QStringList covered, fullscreen, dock;
};
void prepare();
bool loginSupported();
bool startsAtLogin();
bool setStartsAtLogin(bool enabled);
bool setMicMuted(bool muted);
void configureTint(QQuickWindow *window);
bool stayAwake(bool enabled);
int topInset(QQuickWindow *window);
void configure(QQuickWindow *window);
void activate(QQuickWindow *window);
Windows windows();
bool windowAction(const QVariantMap &window, const QString &operation, const QString &target = {});
QVariantMap readings();
QVariantMap media(const QString &command = {}, qint64 position = 0);
void setVolume(int percent, bool muted);
QVariantList displays();
void setBrightness(const QString &id, int percent);
}
