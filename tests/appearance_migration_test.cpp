#include "appearance_migration.h"
#include <QCoreApplication>
#include <QSettings>
#include <QTemporaryDir>

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    QTemporaryDir root;
    if (!root.isValid()) return 1;
    const auto sameAfterRejected = [&](const QString &name, const QString &raw) {
        QSettings fixture(root.filePath(name + ".ini"), QSettings::IniFormat);
        fixture.setValue("notch/savedThemes", raw);
        fixture.setValue("notch/notchMode", true);
        fixture.setValue("panel/appearance", 1);
        fixture.setValue("panel/glass/cornerRoundness", 35);
        fixture.sync();
        if (AppearanceMigration::adopt(fixture) != AppearanceMigration::Result::Deferred) return false;
        QSettings reopened(fixture.fileName(), QSettings::IniFormat);
        return reopened.value("notch/savedThemes").toString() == raw
            && reopened.value("panel/appearance").toInt() == 1
            && reopened.value("panel/glass/cornerRoundness").toInt() == 35
            && !reopened.contains("panel/look");
    };
    if (!sameAfterRejected("broken", "[{")) return 2;
    if (!sameAfterRejected("wrong-root", "{}")) return 3;
    if (!sameAfterRejected("oversize", QString(131073, 'x'))) return 4;
    if (!sameAfterRejected("bad-row", "[null]")) return 5;
    QSettings valid(root.filePath("valid.ini"), QSettings::IniFormat);
    valid.setValue("notch/savedThemes", "[{\"name\":\"Past\",\"preset\":0,\"values\":{\"cornerRoundness\":10}}]");
    valid.setValue("panel/appearance", 1);
    valid.setValue("panel/glass/cornerRoundness", 35);
    valid.sync();
    if (AppearanceMigration::adopt(valid) != AppearanceMigration::Result::Migrated) return 6;
    const auto written = valid.value("notch/savedThemes").toString();
    const auto entries = QJsonDocument::fromJson(written.toUtf8()).array();
    if (entries.size() != 2 || entries.first().toObject().value("name").toString() != u"Past"
        || entries.last().toObject().value("values").toObject().value("cornerRoundness").toInt() != 35
        || valid.contains("panel/glass/cornerRoundness") || valid.value("panel/appearance").toInt() != 3) return 7;
    if (AppearanceMigration::adopt(valid) != AppearanceMigration::Result::Current || valid.value("notch/savedThemes").toString() != written) return 8;
    QSettings fresh(root.filePath("fresh.ini"), QSettings::IniFormat);
    if (AppearanceMigration::adopt(fresh) != AppearanceMigration::Result::Migrated || fresh.contains("notch/savedThemes")) return 9;
    return 0;
}
