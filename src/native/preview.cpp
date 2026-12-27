#include "hub.h"
// No system access when exercising the shared Qt shell on a Linux build host.
#include "platform.h"
namespace Platform {
void prepare() {}
bool loginSupported() { return false; }
bool startsAtLogin() { return false; }
bool setStartsAtLogin(bool) { return false; }
bool setMicMuted(bool) { return false; }
void configureTint(QQuickWindow *) {}
bool stayAwake(bool) { return true; }
int topInset(QQuickWindow *) { return 0; }
void configure(QQuickWindow *) {}
void activate(QQuickWindow *window) { window->requestActivate(); }
Windows windows() { return {}; }
bool showDesktopSupported() { return false; }
bool toggleDesktop() { return false; }
bool windowAction(const QVariantMap &, const QString &, const QString &) { return false; }
QVariantMap readings() { return {}; }
QVariantMap media(const QString &, qint64) { return {}; }
VolumeHook watchVolume(VolumeHook) { return {}; }
void setVolume(int, bool) {}
QVariantList displays() { return {}; }
bool setBrightness(const QVariantMap &) { return false; }
}

namespace Platform {
Work radioJob(const QString &, bool) { return [] { return QVariantMap{}; }; }
QVariantMap mixer(const QVariantMap &) { return {}; }
QStringList microphoneApps() { return {}; }
void stopMixer() {}
void notify(const QString &, const QString &) {}
bool listenerSupported() { return false; }
Work noticeJob(bool) { return [] { return QVariantMap{}; }; }
}
