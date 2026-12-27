#include "native/startup_recovery.h"
#include <QCoreApplication>
#include <QFile>
#include <QProcess>
#include <QSettings>
#include <QTemporaryDir>
#include <cstdlib>

using Request = StartupRecovery::Request;

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    const auto args = app.arguments();
    if (args.size() == 3 && args[1] == "--interrupt") {
        QSettings settings(args[2], QSettings::IniFormat);
        StartupRecovery startup(settings, Request::Normal);
        // Simulate abrupt exit between marking startup and the event loop.
        std::_Exit(startup.armed() && !startup.safeMode() ? 17 : 1);
    }
    QTemporaryDir root;
    if (!root.isValid()) return 2;
    const auto impossible = root.filePath("not-a-directory");
    QFile blocker(impossible);
    if (!blocker.open(QIODevice::WriteOnly) || blocker.write("fixture") != 7) return 13;
    blocker.close();
    {
        QSettings settings(impossible + "/settings.ini", QSettings::IniFormat);
        StartupRecovery unarmable(settings, Request::Normal);
        if (!unarmable.safeMode() || unarmable.armed()) return 14;
    }
    const auto file = root.filePath("fixture.ini");
    {
        QSettings settings(file, QSettings::IniFormat);
        settings.setValue("notch/custom", "keep this saved appearance");
        settings.sync();
    }
    QProcess child;
    child.start(app.applicationFilePath(), {"--interrupt", file});
    if (!child.waitForFinished(5000) || child.exitCode() != 17) return 3;
    {
        QSettings settings(file, QSettings::IniFormat);
        StartupRecovery recovered(settings, Request::Normal);
        if (!recovered.safeMode() || !recovered.recovering() || recovered.armed()) return 4;
        recovered.finish();
        // Finishing a safe launch must not pretend the failing theme was fixed.
        if (!settings.value(StartupRecovery::marker()).toBool()) return 5;
        StartupRecovery explicitSafe(settings, Request::Safe);
        if (!explicitSafe.safeMode() || explicitSafe.armed()) return 6;
        explicitSafe.finish();
        if (!settings.value(StartupRecovery::marker()).toBool()) return 7;
        StartupRecovery retry(settings, Request::Retry);
        if (retry.safeMode() || !retry.armed() || retry.recovering()) return 8;
        retry.finish();
        if (settings.contains(StartupRecovery::marker())) return 9;
        if (settings.value("notch/custom") != "keep this saved appearance") return 10;
    }
    {
        QSettings settings(file, QSettings::IniFormat);
        StartupRecovery normal(settings, Request::Normal);
        if (normal.safeMode() || !normal.armed()) return 11;
        normal.finish();
        normal.finish();
        if (settings.contains(StartupRecovery::marker())) return 12;
    }
    return 0;
}
