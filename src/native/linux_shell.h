#pragma once
#include "linux_host_policy.h"
#include <QQuickWindow>

namespace LinuxShell {
// Called before creating settings, services or any user-visible surface.
// Subsequent backend reads use the selected immutable host.
bool selectHost(bool inheritedWaylandSocket);
LinuxHostPolicy::ExtraHost host();
void configureSurface(QQuickWindow *window, bool dock);
void updateSurface(QQuickWindow *window, bool dock);
void setKeyboardWanted(QQuickWindow *window, bool wanted);
}
