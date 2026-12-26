#pragma once

struct GlassPreference {
    const char *name;
    int defaultValue;
    int maximum;
};

constexpr GlassPreference glassOptions[] = {
    {"cornerRoundness", 100, 100},
    {"glassTransparency", 7, 65},
    {"shadowStrength", 45, 100},
    {"glowStrength", 0, 100},
    {"rimThickness", 0, 100},
    {"rimTransparency", 100, 100},
    {"rimColor", 0, 5},
    {"blurBehind", 1, 1},
    {"widgetSpacing", 8, 20},
};
