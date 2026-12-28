#pragma once
#include "platform.h"

namespace LinuxHyprland {
bool available();
Platform::Windows windows();
bool windowAction(const QVariantMap &row, const QString &operation, const QString &target = {});
}
