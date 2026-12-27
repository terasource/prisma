#pragma once
#include <optional>

namespace G733 {
constexpr std::optional<bool> muted(const unsigned char *report, int length)
{
    if (length != 2 || report[0] != 8) return {};
    if (report[1] == 0x10) return false;
    if (report[1] == 0x11) return true;
    return {};
}

constexpr unsigned char openReport[] = {8, 0x10}, closedReport[] = {8, 0x11}, press[] = {8, 0};
static_assert(muted(openReport, 2) == false && muted(closedReport, 2) == true);
static_assert(!muted(press, 2) && !muted(openReport, 1) && !muted(closedReport, -1));
}
