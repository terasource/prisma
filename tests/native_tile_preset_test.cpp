#include "native/tile_preset.h"
#include <QDebug>

int main()
{
    const auto check = [](bool ok, const char *message) { if (!ok) qCritical() << message; return ok; };
    bool ok = true;
    const QRect area(-1920, 30, 1920, 1050);
    const QMap<QString, int> presets{{"halves", 2}, {"stacked", 2}, {"wide", 2}, {"thirds", 3}, {"main", 3}, {"grid", 4}};
    for (const auto &preset : presets.asKeyValueRange()) {
        const auto plan = NativeTilePreset::preview(area, preset.first, 16);
        const auto rows = plan.value("rows").toList();
        ok &= check(plan.value("previewOnly").toBool() && !plan.contains("token"), "example never yields authorization");
        ok &= check(rows.size() == preset.second, "exact preset cardinality");
        QList<QRectF> regions;
        for (const auto &row : rows) {
            const auto m = row.toMap();
            const QRectF slot(m.value("x").toDouble()*area.width(), m.value("y").toDouble()*area.height(),
                m.value("width").toDouble()*area.width(), m.value("height").toDouble()*area.height());
            ok &= check(slot.x() >= 15.99 && slot.y() >= 15.99 && slot.right() <= area.width()-15.99
                && slot.bottom() <= area.height()-15.99 && slot.width() >= 120 && slot.height() >= 96, "bounded gaps and minimums");
            for (const auto &other : regions) ok &= check(!other.intersects(slot), "slots do not overlap");
            regions.append(slot);
        }
        ok &= check(plan == NativeTilePreset::preview(QRect(0,0,1920,1050), preset.first, 16), "negative monitor origin does not distort preview");
    }
    ok &= check(NativeTilePreset::preview(area, "invalid", 16).isEmpty(), "reject unknown preset");
    ok &= check(NativeTilePreset::preview(area, "halves", -1).isEmpty(), "reject negative gap");
    ok &= check(NativeTilePreset::preview(area, "halves", 33).isEmpty(), "reject excessive gap");
    ok &= check(NativeTilePreset::preview(QRect(0,0,200,100), "grid", 0).isEmpty(), "reject insufficient work area");
    ok &= check(NativeTilePreset::preview(QRect(), "grid", 0).isEmpty(), "reject invalid work area");
    const auto zero = NativeTilePreset::preview(QRect(0,0,1919,1049), "grid", 0).value("rows").toList();
    ok &= check(zero.size() == 4, "odd-sized zero-gap work area");
    const auto third = NativeTilePreset::preview(area, "thirds", 16).value("rows").toList().first().toMap();
    ok &= check(qAbs(third.value("width").toDouble()*1920 - 619) < .001, "geometry matches KWin formula");
    return ok ? 0 : 1;
}
