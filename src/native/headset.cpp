#include "g733.h"
#include "desktop.h"
#include <QThread>
#include <hidapi.h>
#ifdef Q_OS_MACOS
#include <hidapi_darwin.h>
#endif

void NativeSession::watchHeadset()
{
    m_headsetThread = QThread::create([this] {
        if (hid_init() != 0) return;
#ifdef Q_OS_MACOS
        hid_darwin_set_open_exclusive(0);
#endif
        auto stopping = [] { return QThread::currentThread()->isInterruptionRequested(); };
        auto publish = [this](bool muted, bool notify) {
            QMetaObject::invokeMethod(this, [this, muted, notify] {
                if (m_headsetMuted == muted) return;
                m_headsetMuted = muted;
                Q_EMIT headsetMutedChanged();
                if (notify) Q_EMIT microphoneFeedback(muted);
            }, Qt::QueuedConnection);
        };
        while (!stopping()) {
            auto *devices = hid_enumerate(0x046d, 0x0ab5);
            for (auto *d = devices; d && !stopping(); d = d->next) {
#ifdef Q_OS_WIN
                // Windows exposes the telephony collection as a separate path.
                if (d->usage_page != 0x0b || d->usage != 1) continue;
#endif
                auto *device = hid_open_path(d->path);
                if (!device) continue;
                auto refresh = [device, publish](bool notify) {
                    unsigned char state[] = {0x08, 0};
                    const auto muted = G733::muted(state, hid_get_input_report(device, state, sizeof state));
                    if (!muted) return false;
                    publish(*muted, notify);
                    return true;
                };
                if (!refresh(false)) {
                    hid_close(device);
                    continue;
                }
                int idle = 0;
                while (!stopping()) {
                    unsigned char report[128];
                    const int n = hid_read_timeout(device, report, sizeof report, 150);
                    if (n < 0) break;
                    // A press can arrive before the mute bit settles.
                    if (n >= 2 && report[0] == 8) {
                        refresh(true);
                        QThread::msleep(80);
                    } else if (++idle < 14) continue;
                    idle = 0;
                    if (!refresh(true) && !refresh(true)) break;
                }
                hid_close(device);
                publish(false, false);
                break;
            }
            hid_free_enumeration(devices);
            for (int i = 0; i < 30 && !stopping(); ++i) QThread::msleep(100);
        }
        hid_exit();
    });
    m_headsetThread->start();
}
