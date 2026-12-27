#include "wallpaper_palette.h"

#include <QColor>
#include <QDBusConnection>
#include <QDBusContext>
#include <QDBusMessage>
#include <QDir>
#include <QFile>
#include <QScreen>
#include <QGuiApplication>
#include <QImage>
#include <KConfig>
#include <KConfigGroup>
#include <kconfig_version.h>
#include <QTemporaryDir>
#include <QTest>

class FixtureShell final : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.PlasmaShell")

public:
    QList<QDBusMessage> pending;
    bool geometryExtension = false;

    bool replyMap(QDBusConnection bus, const QVariantMap &map)
    {
        if (pending.isEmpty()) return false;
        return bus.send(pending.takeFirst().createReply(QVariantList{map}));
    }
    bool reply(QDBusConnection bus, const QColor &color)
    {
        return replyMap(bus, {{QStringLiteral("Color"), color.name()}});
    }

Q_SIGNALS:
    void wallpaperChanged(uint screenNum);

public Q_SLOTS:
    QRect screenGeometry(uint index)
    {
        const auto screens = QGuiApplication::screens();
        if (!geometryExtension || index >= uint(screens.size())) {
            sendErrorReply(QStringLiteral("org.freedesktop.DBus.Error.UnknownMethod"), QStringLiteral("No public geometry extension"));
            return {};
        }
        // Deliberately reverse Qt ordering: geometry can look exact without
        // proving a connector or activity identity.
        return screens.at(screens.size() - 1 - index)->geometry();
    }

    QVariantMap wallpaper(uint)
    {
        if (!calledFromDBus()) return {};
        setDelayedReply(true);
        pending.append(message());
        return {};
    }
};

class WallpaperPaletteTest final : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void multiOutputNeverPromotesUnprovenSource()
    {
        // Indexed wallpaper and optional geometry cannot establish a
        // connector/activity identity, even with distinct reversed screens.
        QCOMPARE(QGuiApplication::screens().size(), 2);
        auto provider = QDBusConnection::connectToBus(QDBusConnection::SessionBus, "wallpaper-multi-fixture");
        QVERIFY(provider.registerService("org.kde.plasmashell"));
        FixtureShell shell;
        shell.geometryExtension = qEnvironmentVariable("PRIZMA_WALLPAPER_MULTI") != "missing";
        QVERIFY(provider.registerObject("/PlasmaShell", &shell, QDBusConnection::ExportAllSlots | QDBusConnection::ExportAllSignals));
        WallpaperPalette palette;
        palette.setScreen(QGuiApplication::screens().at(1));
        QTRY_COMPARE_WITH_TIMEOUT(shell.pending.size(), 1, 2000);
        QVERIFY(shell.reply(provider, QColor("#cc3300")));
        QTRY_VERIFY_WITH_TIMEOUT(palette.tones().contains("accent"), 2000);
        QVERIFY2(!palette.tones().contains("themeAccent"), "legacy index was promoted as an identified adaptive theme source");
        provider.unregisterObject("/PlasmaShell");
        provider.unregisterService("org.kde.plasmashell");
        QDBusConnection::disconnectFromBus("wallpaper-multi-fixture");
    }

    void configFallbackIsNotAdaptiveSource()
    {
        QCOMPARE(QGuiApplication::screens().size(), 1);
        const auto path = QDir(qEnvironmentVariable("XDG_CONFIG_HOME")).filePath("plasma-org.kde.plasma.desktop-appletsrc");
        const auto sourcePath = QDir(qEnvironmentVariable("XDG_CONFIG_HOME")).filePath("synthetic-wallpaper.png");
        QImage sample(16, 16, QImage::Format_RGB32);
        sample.fill(QColor("#be0f14"));
        QVERIFY(sample.save(sourcePath));
        {
            KConfig fixture(path, KConfig::SimpleConfig);
            const auto containments = fixture.group(QStringLiteral("Containments"));
            for (const auto &id : {QStringLiteral("1"), QStringLiteral("2")}) {
                auto desktop = containments.group(id);
                desktop.writeEntry("plugin", QStringLiteral("org.kde.plasma.folder"));
                desktop.writeEntry("lastScreen", 0);
                desktop.writeEntry("wallpaperplugin", QStringLiteral("org.kde.image"));
                desktop.writeEntry("activityId", QStringLiteral("fixture-activity-") + id);
                auto image = desktop.group(QStringLiteral("Wallpaper")).group(QStringLiteral("org.kde.image")).group(QStringLiteral("General"));
                image.writeEntry("Image", sourcePath);
            }
#if KCONFIG_VERSION >= QT_VERSION_CHECK(6, 33, 0)
            QVERIFY(fixture.syncNow());
#else
            QVERIFY(fixture.sync());
#endif
        }
        auto provider = QDBusConnection::connectToBus(QDBusConnection::SessionBus, "wallpaper-config-fixture");
        QVERIFY(provider.registerService("org.kde.plasmashell"));
        FixtureShell shell;
        QVERIFY(provider.registerObject("/PlasmaShell", &shell, QDBusConnection::ExportAllSlots | QDBusConnection::ExportAllSignals));
        WallpaperPalette palette;
        QTRY_COMPARE_WITH_TIMEOUT(shell.pending.size(), 1, 2000);
        QVERIFY(shell.replyMap(provider, {}));
        QTRY_VERIFY_WITH_TIMEOUT(palette.tones().contains("accent"), 2000);
        QVERIFY2(!palette.tones().contains("themeAccent"), "unverified activity containment was promoted as adaptive source");
        provider.unregisterObject("/PlasmaShell");
        provider.unregisterService("org.kde.plasmashell");
        QDBusConnection::disconnectFromBus("wallpaper-config-fixture");
    }

    void providerOwnerChangeRevokesAdaptiveSource()
    {
        auto provider = QDBusConnection::connectToBus(QDBusConnection::SessionBus, "wallpaper-owner-fixture");
        QVERIFY(provider.registerService("org.kde.plasmashell"));
        FixtureShell shell;
        QVERIFY(provider.registerObject("/PlasmaShell", &shell, QDBusConnection::ExportAllSlots | QDBusConnection::ExportAllSignals));
        WallpaperPalette palette;
        QTRY_COMPARE_WITH_TIMEOUT(shell.pending.size(), 1, 2000);
        QVERIFY(shell.reply(provider, QColor("#112233")));
        QTRY_COMPARE_WITH_TIMEOUT(palette.tones().value("themeAccent").value<QColor>(), QColor("#112233"), 2000);
        QVERIFY(provider.unregisterService("org.kde.plasmashell"));
        QTRY_VERIFY_WITH_TIMEOUT(!palette.tones().contains("themeAccent"), 2000);
        QVERIFY(provider.registerService("org.kde.plasmashell"));
        QTRY_COMPARE_WITH_TIMEOUT(shell.pending.size(), 1, 2000);
        QVERIFY(shell.reply(provider, QColor("#ffeecc")));
        QTRY_COMPARE_WITH_TIMEOUT(palette.tones().value("themeAccent").value<QColor>(), QColor("#ffeecc"), 2000);
        provider.unregisterObject("/PlasmaShell");
        provider.unregisterService("org.kde.plasmashell");
        QDBusConnection::disconnectFromBus("wallpaper-owner-fixture");
    }

    void obsoleteResultDoesNotReappearAfterInvalidation()
    {
        auto provider = QDBusConnection::connectToBus(QDBusConnection::SessionBus, "wallpaper-fixture");
        QVERIFY(provider.isConnected());
        FixtureShell shell;
        QVERIFY(provider.registerService("org.kde.plasmashell"));
        QVERIFY(provider.registerObject("/PlasmaShell", &shell, QDBusConnection::ExportAllSlots | QDBusConnection::ExportAllSignals));

        WallpaperPalette palette;
        QList<QVariantMap> published;
        connect(&palette, &WallpaperPalette::tonesChanged, this, [&] { published.append(palette.tones()); });
        // The fake shell responds only after the test has issued an exact
        // invalidation, making the order deterministic without arbitrary sleeps.
        QTRY_COMPARE_WITH_TIMEOUT(shell.pending.size(), 1, 2000);
        QVERIFY(shell.reply(provider, QColor("#cc3300")));
        QTRY_COMPARE_WITH_TIMEOUT(palette.tones().value("themeAccent").value<QColor>(), QColor("#cc3300"), 2000);
        Q_EMIT shell.wallpaperChanged(0);
        QTRY_VERIFY_WITH_TIMEOUT(!palette.tones().contains("themeAccent"), 2000);
        QTRY_COMPARE_WITH_TIMEOUT(shell.pending.size(), 1, 2000);
        // Roundtrip through a disconnected selection while the worker owns
        // the previous request. The same screen cannot revive that result.
        palette.setScreen(nullptr);
        palette.setScreen(QGuiApplication::primaryScreen());
        QVERIFY(shell.reply(provider, QColor("#00cc33")));
        QTRY_COMPARE_WITH_TIMEOUT(shell.pending.size(), 1, 2000);
        QVERIFY(shell.reply(provider, QColor("#0033cc")));
        QTRY_COMPARE_WITH_TIMEOUT(palette.tones().value("themeAccent").value<QColor>(), QColor("#0033cc"), 2000);
        for (const auto &tones : published)
            QVERIFY2(tones.value("themeAccent").value<QColor>() != QColor("#00cc33"), "obsolete source tone was emitted");

        provider.unregisterObject("/PlasmaShell");
        provider.unregisterService("org.kde.plasmashell");
        QDBusConnection::disconnectFromBus("wallpaper-fixture");
    }
};

int main(int argc, char **argv)
{
    if (qEnvironmentVariable("PRIZMA_WALLPAPER_TEST_BUS") != "1") return 2;
    QTemporaryDir profile;
    if (!profile.isValid()) return 2;
    const auto location = profile.path().toUtf8();
    for (const auto key : {"HOME", "XDG_CONFIG_HOME", "XDG_CONFIG_DIRS", "XDG_DATA_HOME",
                          "XDG_DATA_DIRS", "XDG_CACHE_HOME", "XDG_STATE_HOME", "XDG_RUNTIME_DIR"})
        qputenv(key, location);
    const auto multi = qEnvironmentVariable("PRIZMA_WALLPAPER_MULTI");
    if (!multi.isEmpty()) {
        QFile screens(profile.filePath("screens.json"));
        if (!screens.open(QIODevice::WriteOnly)) return 2;
        const QByteArray fixture = multi == "mirror"
            ? R"({"screens":[{"name":"DP-1","x":0,"y":0,"width":1000,"height":720},{"name":"DP-2","x":0,"y":0,"width":1000,"height":720}]})"
            : R"({"screens":[{"name":"DP-1","x":0,"y":0,"width":1000,"height":720},{"name":"DP-2","x":1000,"y":80,"width":1280,"height":600}]})";
        if (screens.write(fixture) != fixture.size()) return 2;
        screens.close();
        qputenv("QT_QPA_PLATFORM", "offscreen:configfile=" + screens.fileName().toUtf8());
    } else {
        qputenv("QT_QPA_PLATFORM", "offscreen");
    }
    QGuiApplication app(argc, argv);
    WallpaperPaletteTest test;
    return QTest::qExec(&test, argc, argv);
}

#include "wallpaper_palette_test.moc"
