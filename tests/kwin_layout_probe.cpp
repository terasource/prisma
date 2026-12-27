#include "layout_profiles.h"

#include <QApplication>
#include <QCoreApplication>
#include <QElapsedTimer>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QProcess>
#include <QEventLoop>
#include <QLabel>
#include <QFile>
#include <QJsonDocument>
#include <QSaveFile>
#include <QStandardPaths>
#include <QScreen>
#include <QThread>

#include <cstdio>
#include <functional>

namespace {
const QString title = QStringLiteral("Prizma isolated layout fixture");

bool waitFor(const std::function<bool()> &condition, int timeout = 8000)
{
    QElapsedTimer elapsed;
    elapsed.start();
    while (elapsed.elapsed() < timeout) {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 30);
        if (condition()) {
            return true;
        }
        QThread::msleep(15);
    }
    return false;
}

QVariantMap fixtureWindow(const LayoutProfiles &layouts, const QString &caption = title)
{
    for (const auto &value : layouts.windowMenu().value("windows").toList()) {
        const auto window = value.toMap();
        if (window.value("title").toString() == caption) {
            return window;
        }
    }
    return {};
}

int fail(const char *stage, const LayoutProfiles &layouts)
{
    QString detail;
    {
        QDebug debug(&detail);
        debug << "FAIL:" << stage << "| layout:" << layouts.status()
              << "| window:" << layouts.windowStatus() << "| menu:" << layouts.windowMenu()
              << "| report:" << layouts.restoreReport();
    }
    std::fprintf(stderr, "%s\n", qPrintable(detail));
    return 1;
}
}

int main(int argc, char **argv)
{
    if (qEnvironmentVariable("PRIZMA_KWIN_LAYOUT_SMOKE") != QStringLiteral("private")
        || qEnvironmentVariable("WAYLAND_DISPLAY") != QStringLiteral("prizma-layout-smoke")
        || !qEnvironmentVariableIsEmpty("DISPLAY")
        || !qEnvironmentVariable("XDG_RUNTIME_DIR").contains(QStringLiteral("prizma-dock-smoke-"))
        || qEnvironmentVariableIsEmpty("DBUS_SESSION_BUS_ADDRESS")) {
        qCritical("Refusing to run outside the private Wayland smoke runner.");
        return 2;
    }
    QApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("prizma-layout-smoke"));
    app.setDesktopFileName(QStringLiteral("prizma-layout-fixture"));
    if (app.screens().size() != 2) {
        qCritical() << "Expected two private virtual screens, got" << app.screens().size();
        return 2;
    }
    LayoutProfiles layouts(true);
    if (!waitFor([&] { return layouts.available(); })) {
        return fail("KWin D-Bus unavailable", layouts);
    }

    if (layouts.rememberScreens()) return fail("screen memory should default to off", layouts);
    layouts.setRememberScreens(true);
    app.setQuitOnLastWindowClosed(false);
    QLabel window(QStringLiteral("Private native KWin test"));
    window.setWindowTitle(title);
    window.resize(420, 270);
    window.show();

    QElapsedTimer query;
    query.start();
    const auto observed = [&] {
        if (query.elapsed() >= 180 && !layouts.busy()) {
            layouts.refreshWindows({});
            query.restart();
        }
        return fixtureWindow(layouts);
    };
    if (!waitFor([&] { return !observed().isEmpty(); }) || !waitFor([&] { return !layouts.busy(); })) {
        return fail("fixture did not map", layouts);
    }
    const auto original = fixtureWindow(layouts);
    const auto originalOutput = original.value("output").toString();
    auto id = original.value("id").toString();
    if (id.isEmpty() || originalOutput.isEmpty()) {
        return fail("fixture identity or output missing", layouts);
    }
    QString otherOutput;
    for (const auto *screen : app.screens()) {
        if (screen->name() != originalOutput) {
            otherOutput = screen->name();
        }
    }
    if (otherOutput.isEmpty() || !layouts.save(QStringLiteral("Native test"))
        || !waitFor([&] { return !layouts.busy() && layouts.profiles().size() == 1; }, 35000)) {
        return fail("profile capture did not complete", layouts);
    }
    const auto profile = layouts.profiles().first().toMap().value("id").toString();

    layouts.moveWindow(id, QStringLiteral("output"), otherOutput);
    if (!waitFor([&] { return observed().value("output").toString() == otherOutput; })
        || !waitFor([&] { return !layouts.busy(); })) {
        return fail("quick move did not change native output", layouts);
    }
    window.close();
    const auto savedScreen = [&] { return ScreenMemory().lookup("prizma-layout-fixture"); };
    if (!waitFor([&] { return observed().isEmpty() && !layouts.busy(); }))
        return fail("fixture did not close", layouts);
    if (!waitFor([&] { return savedScreen().contains(otherOutput); }))
        return fail("screen not saved for closed app", layouts);
    window.show();
    if (!waitFor([&] { return observed().value("output").toString() == otherOutput; })
        || !waitFor([&] { return !layouts.busy(); }))
        return fail("application did not reopen on remembered output", layouts);
    std::puts("PASS: application reopened on remembered output");
    id = fixtureWindow(layouts).value("id").toString();
    layouts.setRememberScreens(false);
    bool previewReady = false;
    QObject::connect(&layouts, &LayoutProfiles::previewReady, &app, [&] { previewReady = true; });
    if (!layouts.preview(profile) || !waitFor([&] { return previewReady; })) {
        return fail("profile preview did not complete", layouts);
    }
    if (layouts.restoreReport().size() != 1
        || layouts.restoreReport().first().toMap().value("status").toString() != QStringLiteral("move")) {
        return fail("preview failed to identify the existing window", layouts);
    }
    layouts.refreshWindows({});
    if (!waitFor([&] { return !layouts.busy(); }) || fixtureWindow(layouts).value("output").toString() != otherOutput) {
        return fail("read-only preview moved the window", layouts);
    }

    if (!layouts.applyGeometry(profile) || !waitFor([&] { return !layouts.busy(); }, 15000)
        || !layouts.canUndo() || layouts.restoreReport().size() != 1
        || layouts.restoreReport().first().toMap().value("status").toString() != QStringLiteral("restored")) {
        return fail("geometry restore failed", layouts);
    }
    if (!waitFor([&] { return observed().value("output").toString() == originalOutput; })
        || !waitFor([&] { return !layouts.busy(); })) {
        return fail("geometry restore did not return window to original output", layouts);
    }
    if (!layouts.undo() || !waitFor([&] { return !layouts.busy(); }, 15000)
        || layouts.canUndo() || layouts.restoreReport().size() != 1
        || layouts.restoreReport().first().toMap().value("status").toString() != QStringLiteral("restored")) {
        return fail("geometry undo did not complete", layouts);
    }
    if (!waitFor([&] { return observed().value("output").toString() == otherOutput; })) {
        return fail("undo did not return window to pre-restore output", layouts);
    }
    if (!waitFor([&] { return !layouts.busy(); })) {
        return fail("window refresh did not finish", layouts);
    }
    layouts.moveWindow(id, QStringLiteral("output"), originalOutput);
    if (!waitFor([&] { return observed().value("output").toString() == originalOutput; })
        || !waitFor([&] { return !layouts.busy(); })) {
        return fail("fixture preparation for mapped restore failed", layouts);
    }
    bool mappingReady = false;
    QObject::connect(&layouts, &LayoutProfiles::mappedPreviewReady, &app, [&] { mappingReady = true; });
    if (layouts.savedOutputs(profile) != QStringList{originalOutput}
        || !layouts.previewMappedGeometry(profile, {{originalOutput, otherOutput}})
        || !waitFor([&] { return mappingReady; })
        || layouts.restoreReport().size() != 1
        || layouts.restoreReport().first().toMap().value("output").toString() != otherOutput) {
        return fail("portable output mapping preview failed", layouts);
    }
    layouts.refreshWindows({});
    if (!waitFor([&] { return !layouts.busy(); }) || fixtureWindow(layouts).value("output").toString() != originalOutput) {
        return fail("portable mapping preview moved the window", layouts);
    }
    if (!otherOutput.startsWith(u"Virtual-")) {
        return fail("scale fixture must target a private virtual output", layouts);
    }
    previewReady = false;
    if (!layouts.preview(profile) || !waitFor([&] { return previewReady; })) {
        return fail("standard preview before scale change failed", layouts);
    }
    QProcess scaleTool;
    scaleTool.start(QStringLiteral("kscreen-doctor"), {QStringLiteral("output.%1.scale.1.25").arg(otherOutput)});
    if (!scaleTool.waitForFinished(6000) || scaleTool.exitStatus() != QProcess::NormalExit || scaleTool.exitCode() != 0) {
        qCritical() << scaleTool.readAllStandardError();
        return fail("could not scale the private virtual output", layouts);
    }
    if (!waitFor([&] {
            for (const auto *screen : app.screens()) {
                if (screen->name() == otherOutput) {
                    return screen->geometry().width() < 1100;
                }
            }
            return false;
        })) {
        return fail("output scale did not change its logical geometry", layouts);
    }
    bool rejected = false;
    QObject::connect(&layouts, &LayoutProfiles::previewInvalidated, &app, [&] { rejected = true; });
    if (!layouts.applyPreviewedProfile(profile, {}) || !waitFor([&] { return rejected; })
        || !layouts.restoreReport().isEmpty()) {
        return fail("standard preview accepted a stale output layout", layouts);
    }
    // The unrelated standard preview consumed the previous mapping review.
    // It must now fail synchronously, before starting a new KWin action.
    if (layouts.applyMappedGeometry(profile) || layouts.busy()
        || !layouts.status().contains(u"yeniden önizle", Qt::CaseInsensitive)
        || !layouts.restoreReport().isEmpty()) {
        return fail("changed output and intervening review must invalidate previous mapping preview", layouts);
    }
    layouts.refreshWindows({});
    if (!waitFor([&] { return !layouts.busy(); }) || fixtureWindow(layouts).value("output").toString() != originalOutput) {
        return fail("stale mapping preview moved the native window", layouts);
    }
    mappingReady = false;
    if (!layouts.previewMappedGeometry(profile, {{originalOutput, otherOutput}})
        || !waitFor([&] { return mappingReady; }) || !layouts.applyMappedGeometry(profile)
        || !waitFor([&] { return !layouts.busy(); }, 15000)
        || layouts.restoreReport().size() != 1
        || layouts.restoreReport().first().toMap().value("status").toString() != QStringLiteral("restored")
        || !waitFor([&] { return observed().value("output").toString() == otherOutput; })) {
        return fail("updated mapping did not restore the native window on the scaled output", layouts);
    }
    std::puts("PASS: native scale change invalidated the portable preview; fresh preview restored the window");
    if (!waitFor([&] { return !layouts.busy(); })) {
        return fail("pending window refresh before disconnect scenario", layouts);
    }
    layouts.update(profile);
    const auto versionDetails = [&] {
        return layouts.profiles().first().toMap().value("versionDetails").toList();
    };
    if (!waitFor([&] { return !layouts.busy() && versionDetails().size() == 1; }, 35000)) {
        return fail("previous profile revision was not captured", layouts);
    }
    const auto prior = versionDetails().first().toMap();
    const auto oldKey = prior.value("key").toString();
    previewReady = false;
    if (oldKey.isEmpty() || prior.value("windows").toInt() != 1 || prior.value("monitors").toInt() != 1
        || !layouts.previewVersion(profile, oldKey) || !waitFor([&] { return previewReady; })) {
        return fail("saved version did not provide a read-only preview", layouts);
    }
    const auto configFile = QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation)
        + QStringLiteral("/window-profiles.json");
    QFile fixtureProfile(configFile);
    if (!fixtureProfile.open(QIODevice::ReadOnly)) {
        return fail("could not read the isolated profile fixture", layouts);
    }
    auto document = QJsonDocument::fromJson(fixtureProfile.readAll()).object();
    fixtureProfile.close();
    auto storedProfiles = document.value("profiles").toArray();
    auto stored = storedProfiles.first().toObject();
    auto history = stored.value("history").toArray();
    history.prepend(QJsonObject{{"time", "2026-12-15T07:00:00Z"}, {"windows", stored.value("windows")}});
    const auto writeHistory = [&] {
        stored.insert("history", history);
        storedProfiles.replace(0, stored);
        document.insert("profiles", storedProfiles);
        const auto bytes = QJsonDocument(document).toJson(QJsonDocument::Compact);
        QSaveFile file(configFile);
        return file.open(QIODevice::WriteOnly) && file.write(bytes) == bytes.size() && file.commit();
    };
    if (!writeHistory() || !layouts.applyPreviewedProfile(profile, oldKey)
        || !waitFor([&] { return !layouts.busy(); }, 15000)
        || !waitFor([&] { return observed().value("output").toString() == originalOutput; })
        || !waitFor([&] { return !layouts.busy(); })) {
        return fail("newer history entry displaced the selected older version", layouts);
    }
    previewReady = false;
    if (!layouts.previewVersion(profile, oldKey) || !waitFor([&] { return previewReady; })) {
        return fail("could not preview the revision before simulating removal", layouts);
    }
    history.removeLast();
    if (!writeHistory() || layouts.applyPreviewedProfile(profile, oldKey)) {
        return fail("deleted revision must not apply a different layout", layouts);
    }
    layouts.moveWindow(id, QStringLiteral("output"), otherOutput);
    if (!waitFor([&] { return observed().value("output").toString() == otherOutput; })
        || !waitFor([&] { return !layouts.busy(); })) {
        return fail("could not restore the fixture position before disconnect scenario", layouts);
    }
    std::puts("PASS: native profile history applies the selected revision after reordering and rejects deletion");
    QDBusInterface desktopManager(QStringLiteral("org.kde.KWin"), QStringLiteral("/VirtualDesktopManager"),
                                  QStringLiteral("org.kde.KWin.VirtualDesktopManager"));
    const auto desktopsBefore = desktopManager.property("count").toUInt();
    if (desktopsBefore < 2) {
        const auto response = desktopManager.call(QStringLiteral("createDesktop"), desktopsBefore,
                                                  QStringLiteral("Prizma test second desktop"));
        if (response.type() == QDBusMessage::ErrorMessage) {
            qCritical() << "Virtual desktop setup failed:" << response.errorMessage();
            return fail("could not add private virtual desktop", layouts);
        }
    }
    if (!waitFor([&] { return desktopManager.property("count").toUInt() >= 2; })) {
        return fail("two virtual desktops are required for disconnect scenario", layouts);
    }
    const auto secondTitle = QStringLiteral("Prizma isolated second-output fixture");
    QLabel second(QStringLiteral("Private native KWin test #2"));
    second.setWindowTitle(secondTitle);
    second.resize(360, 230);
    second.show();

    if (!waitFor([&] { observed(); return !fixtureWindow(layouts, secondTitle).isEmpty(); })
        || !waitFor([&] { return !layouts.busy(); })) {
        return fail("second disconnect fixture did not map", layouts);
    }
    const auto savedSecondId = fixtureWindow(layouts, secondTitle).value("id").toString();
    layouts.moveWindow(savedSecondId, QStringLiteral("output"), originalOutput);
    if (!waitFor([&] {
            observed();
            return fixtureWindow(layouts, secondTitle).value("output").toString() == originalOutput;
        }) || !waitFor([&] { return !layouts.busy(); })) {
        return fail("could not place second fixture on other physical output", layouts);
    }
    if (!layouts.save(QStringLiteral("Native disconnect test"))
        || !waitFor([&] { return !layouts.busy() && layouts.profiles().size() == 2; }, 35000)) {
        return fail("two-output layout capture did not complete", layouts);
    }
    const auto unplugProfile = layouts.profiles().last().toMap().value("id").toString();
    if (layouts.savedOutputs(unplugProfile).size() != 2 || !originalOutput.startsWith(u"Virtual-") || !otherOutput.startsWith(u"Virtual-")) {
        return fail("disconnect fixture expected exactly two private outputs", layouts);
    }
    const int initialCount = layouts.windowMenu().value("windows").toList().size();
    QProcess screenTools;
    screenTools.start(QStringLiteral("kscreen-doctor"), {QStringLiteral("output.%1.disable").arg(originalOutput)});
    if (!screenTools.waitForFinished(6000) || screenTools.exitStatus() != QProcess::NormalExit || screenTools.exitCode() != 0) {
        qCritical() << screenTools.readAllStandardError();
        return fail("could not disable one private virtual output", layouts);
    }
    if (!waitFor([&] {
            observed();
            const auto outputs = layouts.windowMenu().value("outputs").toList();
            return app.screens().size() == 1 && outputs.size() == 1
                && outputs.first().toMap().value("id").toString() == otherOutput;
        }) || !waitFor([&] { return !layouts.busy(); })) {
        return fail("virtual output remained active after kscreen-doctor", layouts);
    }
    if (!layouts.applyAdaptedGeometry(unplugProfile) || !waitFor([&] { return !layouts.busy(); }, 15000)
        || layouts.restoreReport().size() != 2) {
        return fail("single-screen no-launch adaptation did not complete", layouts);
    }
    for (const auto &value : layouts.restoreReport()) {
        const auto row = value.toMap();
        if (row.value("status").toString() != QStringLiteral("restored") || row.value("output").toString() != otherOutput) {
            return fail("adaptation failed to verify native geometry on remaining output", layouts);
        }
    }
    const auto correctlyAdapted = [&] {
        const auto a = observed();
        const auto b = fixtureWindow(layouts, secondTitle);
        return a.value("id").toString() == id && b.value("id").toString() == savedSecondId
            && a.value("output").toString() == otherOutput && b.value("output").toString() == otherOutput
            && !a.value("desktop").toString().isEmpty() && !b.value("desktop").toString().isEmpty()
            && a.value("desktop").toString() != b.value("desktop").toString()
            && layouts.windowMenu().value("windows").toList().size() == initialCount;
    };
    if (!waitFor(correctlyAdapted)) {
        return fail("disconnect did not preserve both window IDs on separate desktops without extra windows", layouts);
    }
    std::puts("PASS: native fixture moved between outputs; preview did not move it; geometry restore, undo and portable mapping verified");
    std::puts("PASS: private virtual output disabled; both original window IDs adapted to verified geometry on separate desktops; no extra windows");
    return 0;
}
