#pragma once

#include <QVariantMap>
#include <functional>
#include <QQuickWindow>

namespace Platform {
struct Windows {
    QVariantList rows;
    QString active;
    QStringList covered, fullscreen, dock;
    bool backendReady = false; // Additional Linux host: a verified snapshot, including empty lists.
};
void prepare();
bool loginSupported();
bool startsAtLogin();
bool setStartsAtLogin(bool enabled);
#ifdef Q_OS_MACOS
bool openSystemSettings(const QString &route);
#endif
bool setMicMuted(bool muted);
void configureTint(QQuickWindow *window);
bool stayAwake(bool enabled);
int topInset(QQuickWindow *window);
void configure(QQuickWindow *window);
void activate(QQuickWindow *window);
Windows windows();
bool showDesktopSupported();
bool toggleDesktop();
bool windowAction(const QVariantMap &window, const QString &operation, const QString &target = {});
QVariantMap readings();
QVariantMap media(const QString &command = {}, qint64 position = 0);
using VolumeHook = std::function<void()>;
VolumeHook watchVolume(VolumeHook changed);
void setVolume(int percent, bool muted);
QVariantList displays();
bool setBrightness(const QVariantMap &display);
}
