#pragma once

#include "platform.h"

namespace LinuxX11 {
bool available();
Platform::Windows windows();
bool windowAction(const QVariantMap &window, const QString &operation, const QString &target = {});
}
