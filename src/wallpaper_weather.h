#pragma once
#include <QString>

namespace WallpaperWeather {
// Only explicit WMO precipitation codes decorate the wallpaper. Unknown and
// non-precipitation codes remain off; translated labels are never parsed.
inline QString precipitationEffect(int code)
{
    switch (code) {
    case 71: case 73: case 75: case 77: case 85: case 86: return QStringLiteral("snow");
    case 51: case 53: case 55: case 56: case 57: case 61: case 63: case 65:
    case 66: case 67: case 80: case 81: case 82: case 95: case 96: case 99: return QStringLiteral("rain");
    default: return QStringLiteral("off");
    }
}

}
