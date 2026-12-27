#pragma once
#include <QByteArray>
#include <QtGlobal>

// Binary SID copied from the OS token; never exposed or persisted.
struct WindowsProcessScope {
    QByteArray sid;
    quint32 session = 0;
    bool verified = false;
    bool elevated = false;
    bool lowOrMediumIntegrity = false;
    bool uiAccess = false;

    bool allowed() const {
        return verified && !sid.isEmpty() && session != 0 && !elevated && lowOrMediumIntegrity && !uiAccess;
    }
};
inline bool sameWindowsProcessScope(const WindowsProcessScope &a, const WindowsProcessScope &b) {
    return a.allowed() && b.allowed() && a.session == b.session && a.sid == b.sid;
}
