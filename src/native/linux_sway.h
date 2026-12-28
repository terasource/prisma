#pragma once
#include "platform.h"

namespace LinuxSway {
bool available();
Platform::Windows windows();
bool windowAction(const QVariantMap &row, const QString &operation, const QString &target = {});
}
