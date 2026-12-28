#include "notes.h"
#include "steam_library.h"
#include "sensors.h"
#include <thread>
#include <unistd.h>
#include "project_tools.h"
#include "translator.h"
#include "lyrics.h"
#include "emoji_book.h"
#include "system_updates.h"
#include "live_wallpaper.h"
#include "wallpaper_weather.h"
#include "shot_editor.h"
#include "snap_zones.h"
#include "gif_recorder.h"
#include "dictation.h"
#include "disk_space.h"
#include "app_removal.h"
#include "app_match.h"
#include "window_icons.h"
#include "time_limits.h"
#include "icon_packs.h"
#include "tray_items.h"
#include "quick_actions.h"
#include <KTar>
#include "window_switcher.h"
#include <KConfigGroup>
#include <KSharedConfig>
#include <QStandardPaths>
#include "recent_folder.h"
#include "screen_recorder.h"
#include "screen_tools.h"
#include "clip_images.h"
#include "battery_info.h"
#include <QImage>
#include <QSqlDatabase>
#include <QSqlQuery>
#include <QTemporaryDir>
#include <QDir>
#include <QDBusObjectPath>
#include <QThread>
#include "approvals.h"
#include "cover_art.h"
#include "exchange_rates.h"
#include "file_search.h"
#include "game_mode.h"
#include "media_source.h"
#include "live_jobs.h"
#include "usage_limits.h"

#include "icon_shape.h"
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QPainter>
#include <QTemporaryDir>
#include <QThread>

#include <cstdio>

namespace {
int failures = 0;
void check(bool passed, const char *label)
{
    if (!passed) {
        std::fprintf(stderr, "failed: %s\n", label);
        ++failures;
    }
}

void write(const QString &path, const QByteArray &data)
{
    QFile file(path);
    if (file.open(QIODevice::WriteOnly))
        file.write(data);
}
}

int main(int argc, char *argv[])
{
    {
        // The dock's icons: margins go, sharp squares are rounded, circles are left alone.
        QImage padded(100, 100, QImage::Format_ARGB32);
        padded.fill(Qt::transparent);
        for (int y = 30; y < 70; ++y)
            for (int x = 30; x < 70; ++x)
                padded.setPixelColor(x, y, Qt::red);
        const auto square = evenIcon(padded, 96);
        check(square.size() == QSize(96, 96) && qAlpha(square.pixel(48, 9)) > 200, "a small square fills its place");
        check(qAlpha(square.pixel(8, 8)) < 40, "a sharp square gets round corners");
        QImage wide(80, 20, QImage::Format_ARGB32);
        wide.fill(Qt::blue);
        const auto bar = evenIcon(wide, 96);
        check(qAlpha(bar.pixel(4, 48)) > 200 && qAlpha(bar.pixel(48, 20)) == 0, "proportions are kept");
        QImage nothing(10, 10, QImage::Format_ARGB32);
        nothing.fill(Qt::transparent);
        check(evenIcon(nothing, 96).isNull(), "an empty picture is no icon");
    }

    QCoreApplication app(argc, argv);
    LiveJobs jobs(false);
    QVariantList ended;
    QObject::connect(&jobs, &LiveJobs::finished, [&](const QVariantMap &job) { ended.append(job); });
    const QByteArray view = R"("path":"/org/kde/notificationmanager/jobs/JobView_1","interface":"org.kde.JobViewV3")";
    jobs.readMessage("{\"type\":\"method_call\"," + view + R"(,"member":"update","payload":{"type":"a{sv}","data":[{"title":{"type":"s","data":"Kopyalanıyor"},"percent":{"type":"u","data":42},"destUrl":{"type":"s","data":"file:///home/x/film.mkv"}}]}})");
    auto row = jobs.jobs().value(0).toMap();
    check(row.value("title") == QStringLiteral("Kopyalanıyor") && row.value("progress") == 42
          && row.value("detail") == QStringLiteral("film.mkv"), "a copy reports its progress");
    jobs.readMessage("not json");
    check(jobs.jobs().size() == 1, "noise is ignored");
    jobs.readMessage("{\"type\":\"method_call\"," + view + R"(,"member":"terminate","payload":{"type":"usa{sv}","data":[1,"No space",{}]}})");
    check(jobs.jobs().isEmpty() && ended.size() == 1 && !ended.first().toMap().value("success").toBool(), "a failed copy is announced");
    const auto launcher = [](const char *values) {
        return QByteArray(R"({"type":"signal","interface":"com.canonical.Unity.LauncherEntry","member":"Update","payload":{"type":"sa{sv}","data":["application://org.example.Browser.desktop",)")
            + values + "]}}";
    };
    jobs.readMessage(launcher(R"({"progress":{"type":"d","data":0.5},"progress-visible":{"type":"b","data":true}})"));
    check(jobs.jobs().value(0).toMap().value("progress") == 50 && jobs.jobs().value(0).toMap().value("title") == QStringLiteral("Browser"), "a download reports its progress");
    jobs.readMessage(launcher(R"({"progress":{"type":"d","data":1.0},"progress-visible":{"type":"b","data":false}})"));
    check(jobs.jobs().isEmpty(), "a finished download leaves the list");
    const auto unread = [&jobs] { return jobs.counts().value("org.example.browser", -1).toInt(); };
    check(unread() == -1, "progress alone is no count");
    jobs.readMessage(launcher(R"({"count":{"type":"x","data":4},"count-visible":{"type":"b","data":true}})"));
    check(unread() == 4, "a program announces its unread messages");
    jobs.readMessage(launcher(R"({"count-visible":{"type":"b","data":false}})"));
    jobs.readMessage(launcher(R"({"count":{"type":"x","data":6}})"));
    check(unread() == 0, "a hidden count stays hidden");
    jobs.readMessage(launcher(R"({"count-visible":{"type":"b","data":true}})"));
    check(unread() == 6, "and returns with its latest value");

    check(LiveJobs::describeCommand({"/usr/bin/blender", "-b", "/a/scene.blend", "-a"}).endsWith("scene.blend"), "background render");
    check(LiveJobs::describeCommand({"godot", "--headless", "--export-release", "Android"}).endsWith("Android"), "Godot export");
    check(LiveJobs::describeCommand({"godot", "--editor"}).isEmpty() && LiveJobs::describeCommand({"blender"}).isEmpty()
          && LiveJobs::describeCommand({}).isEmpty(), "interactive programs are not jobs");

    {
        QTemporaryDir root;
        const QString apps = root.filePath("steamapps");
        QDir().mkpath(apps);
        write(apps + "/appmanifest_42.acf", R"("AppState" { "name" "Planet" })");
        write(apps + "/appmanifest_bad.acf", R"("name" "Ignored")");
        const auto games = SteamLibrary::scan({root.path(), root.path()});
        check(games.size() == 1 && games.first().toMap().value("steamId") == "42"
            && games.first().toMap().value("name") == "Planet", "local Steam manifests");
    }
    QTemporaryDir temp;
    const auto state = temp.filePath(QStringLiteral("blender-%1.json").arg(QCoreApplication::applicationPid()));
    write(state, R"({"state":"running","progress":30,"file":"scene.blend"})");
    jobs.readAddonStates(temp.path());
    check(jobs.jobs().value(0).toMap().value("progress") == 30, "Blender render progress");
    write(state, R"({"state":"done","progress":100,"file":"scene.blend"})");
    jobs.readAddonStates(temp.path());
    check(jobs.jobs().isEmpty() && !QFile::exists(state), "Blender render ends");
    QVariantMap lastJob;
    QObject::connect(&jobs, &LiveJobs::finished, [&lastJob](const QVariantMap &job) { lastJob = job; });
    const auto game = temp.filePath(QStringLiteral("godot-%1.json").arg(QCoreApplication::applicationPid()));
    write(game, R"({"state":"running","file":"oyun.apk","error":""})");
    jobs.readAddonStates(temp.path());
    check(jobs.jobs().value(0).toMap().value("title").toString().endsWith("oyun.apk"), "Godot export is followed");
    write(game, R"({"state":"failed","file":"oyun.apk","error":"res://a.gd:3 - Parse error"})");
    jobs.readAddonStates(temp.path());
    check(lastJob.value("success") == false && lastJob.value("error").toString().contains("a.gd:3") && !QFile::exists(game), "a failed export brings its first error");
    write(game, R"({"state":"done","file":"oyun.pck","error":""})");
    jobs.readAddonStates(temp.path());
    check(lastJob.value("success") == true && lastJob.value("title").toString().endsWith("oyun.pck"), "a quick export is announced too");

    {
        const auto folder = temp.filePath("oyun");
        QDir().mkpath(folder);
        write(folder + "/project.godot", "config_version=5\n");
        ProjectTools tools;
        check(tools.installGodotAddon(folder) && QFile::exists(folder + "/addons/prizma/plugin.gd"), "the add-on is copied");
        QFile before(folder + "/project.godot.prizma-yedek"), after(folder + "/project.godot");
        check(before.open(QIODevice::ReadOnly) && before.readAll() == "config_version=5\n", "the project file is backed up");
        check(after.open(QIODevice::ReadOnly) && after.readAll().contains("addons/prizma"), "and changed");
        check(!tools.installGodotAddon(temp.path()), "only Godot projects take the add-on");
    }
    {
        QStandardPaths::setTestModeEnabled(true); // Never the user's own window manager settings.
        const auto layout = [] {
            const auto config = KSharedConfig::openConfig("kwinrc", KConfig::NoGlobals);
            config->reparseConfiguration();
            return config->group("TabBox").readEntry("LayoutName");
        };
        KSharedConfig::openConfig("kwinrc", KConfig::NoGlobals)->group("TabBox").writeEntry("LayoutName", "compact");
        KSharedConfig::openConfig("kwinrc", KConfig::NoGlobals)->syncNow();
        WindowSwitcher switcher(true);
        check(!switcher.enabled(), "the switcher starts off");
        switcher.setEnabled(true);
        check(switcher.enabled() && layout() == WindowSwitcher::layoutName() && QFile::exists(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
              + "/kwin/tabbox/" + layout() + "/contents/ui/main.qml"), "the switcher is installed and chosen");
        // As left behind by an earlier version.
        const auto shelf = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/kwin/tabbox/";
        QDir().mkpath(shelf + "prizma");
        KSharedConfig::openConfig("kwinrc", KConfig::NoGlobals)->group("TabBox").writeEntry("LayoutName", "prizma");
        KSharedConfig::openConfig("kwinrc", KConfig::NoGlobals)->syncNow();
        WindowSwitcher newer(true);
        check(layout() == WindowSwitcher::layoutName() && !QFile::exists(shelf + "prizma"), "a new drawing gets a new name");
        const auto plain = layout();
        switcher.dress(R"({"ground":"#123456","tones":["#222222"]})");
        QFile dressed(shelf + layout() + "/contents/ui/main.qml");
        check(layout() != plain && dressed.open(QIODevice::ReadOnly) && dressed.readAll().contains(R"(look: ({"ground":"#123456","tones":["#222222"]}))")
                  && !QFile::exists(shelf + plain), "Alt+Tab wears the theme under a new name");
        check(WindowSwitcher(true).enabled() && WindowSwitcher::drawing("}); Qt.quit(); ({") == WindowSwitcher::drawing({}), "only data gets into the drawing");
        QFile defaultSwitcher(QStringLiteral(":/integration/switcher/contents/ui/main.qml"));
        check(defaultSwitcher.open(QIODevice::ReadOnly) && WindowSwitcher::drawing({}) == defaultSwitcher.readAll(),
              "default switcher drawing is exactly the old resource");
        check(!WindowSwitcher::drawing(R"({"carousel":false})").contains("readonly property bool carousel:")
                && !WindowSwitcher::drawing(R"({"carousel":"true"})").contains("readonly property bool carousel:")
                && WindowSwitcher::drawing(R"({"carousel":true})").contains("readonly property bool carousel:"),
              "only a literal true selects the carousel resource");
        switcher.dress({});
        switcher.setEnabled(false);
        check(layout() == "compact", "the earlier switcher comes back");
        const auto highlight = [] { return KSharedConfig::openConfig("kwinrc", KConfig::NoGlobals)->group("TabBox").readEntry("HighlightWindows", true); };
        check(highlight(), "and so does the highlighting of windows");
        switcher.setEnabled(true);
        check(!highlight(), "other windows stay visible while choosing");
        switcher.setEnabled(false);
        QStandardPaths::setTestModeEnabled(false);
    }
    {
        const auto own = temp.filePath("packs"), archive = temp.filePath("Tema.tar.gz");
        KTar tar(archive);
        check(tar.open(QIODevice::WriteOnly), "the archive opens");
        tar.writeFile("Tema/index.theme", "[Icon Theme]\nName=Tema\nDirectories=apps/scalable\n[apps/scalable]\nSize=64\nType=Scalable\nMinSize=16\nMaxSize=256\nContext=Applications\n");
        tar.writeFile("Tema/apps/scalable/firefox.svg", "<svg xmlns='http://www.w3.org/2000/svg' width='8' height='8'/>");
        tar.writeFile("Tema/apps/scalable/run.sh", "x");
        tar.writeSymLink("Tema/apps/scalable/web.svg", "firefox.svg");
        tar.writeSymLink("Tema/apps/scalable/passwd.svg", "../../../../../../../etc/passwd");
        tar.close();
        check(IconPacks::unpack(archive, own) == QStringList{"Tema"}, "a pack is unpacked under its name");
        check(!QFile::exists(own + "/Tema/apps/scalable/run.sh") && !QFileInfo(own + "/Tema/apps/scalable/passwd.svg").isSymLink(), "only pictures inside the pack are taken");
        QDir().mkpath(temp.filePath("cizimlerim"));
        write(temp.filePath("cizimlerim/Notes.png"), "x");
        check(IconPacks::unpack(temp.filePath("cizimlerim"), own) == QStringList{"cizimlerim"}, "a folder of pictures is a pack as well");
        IconPacks packs({}, own);
        check(IconPacks::list({}, own).size() == 2, "brought packs are listed");
        check(packs.path("own:Tema", {"x", "org.mozilla.Firefox"}).endsWith("firefox.svg") && packs.path("own:Tema", {"web"}).endsWith("web.svg"), "programs are found by any of their names");
        check(packs.path("own:cizimlerim", {"notes"}).endsWith("Notes.png") && packs.path("own:../x", {"notes"}).isEmpty(), "loose pictures are found by name");
        check(QDir(own).entryList(QDir::Dirs | QDir::Hidden | QDir::NoDotAndDotDot).size() == 2, "nothing is left behind");
        check(!IconPacks::safeLink("a", "b/../../c") && !IconPacks::safeLink("a", "../../c") && IconPacks::safeLink("a/b", "../../c"), "links stay inside");
    }
    {
        const auto networks = QuickActions::parseNetworks(" :40:WPA2:Ev\n*:70:WPA2:Ev\n :90::Kafe\\: açık\n :95:WPA2:Komşu\n :60:WPA2:\n", {"Ev"});
        check(networks.size() == 3 && networks.at(0).toMap().value("name") == "Ev" && networks.at(0).toMap().value("active").toBool()
              && networks.at(1).toMap().value("name") == "Komşu" && networks.at(2).toMap().value("name") == QString::fromUtf8("Kafe: açık")
              && !networks.at(2).toMap().value("secure").toBool(), "networks are listed once, the one in use first");
        const auto devices = QuickActions::parseDevices("Device AA:BB:CC:DD:EE:01 Fare\nDevice AA:BB:CC:DD:EE:02 Kulaklık X\nnoise", "Device AA:BB:CC:DD:EE:02 Kulaklık X\n");
        check(devices.size() == 2 && devices.first().toMap().value("connected").toBool() && devices.first().toMap().value("name") == QString::fromUtf8("Kulaklık X"), "connected devices come first");
    }
    check(TrayItems::programName("Notion_status_icon_1", "") == u"Notion" && TrayItems::programName("spotify-client", "spotify") == u"spotify"
          && TrayItems::programName("ghelper", "CPU: 70°C GPU: 65°C and much more") == u"ghelper", "a waiting program is named");
    check(ProjectTools::parseStatus("## main...origin/main [ahead 1]\n M a\n?? b\n") == QVariantMap{{"branch", "main"}, {"changes", 2}}, "git status");
    check(ProjectTools::parseStatus("## No commits yet on ilk\n") == QVariantMap{{"branch", "ilk"}, {"changes", 0}}, "a repository without commits");
    check(ProjectTools::parseStatus("").isEmpty(), "a folder without git");
    const QString plugin = QStringLiteral("res://addons/prizma/plugin.cfg"), plain = QStringLiteral("config_version=5\n\n[application]\n\nconfig/name=\"X\"\n");
    const auto enabled = ProjectTools::enableAddon(plain);
    check(enabled.startsWith(plain) && enabled.contains("[editor_plugins]\n\nenabled=PackedStringArray(\"" + plugin + "\")"), "the add-on is switched on");
    check(ProjectTools::enableAddon(enabled) == enabled, "switching on twice changes nothing");
    const auto other = ProjectTools::enableAddon(plain + "\n[editor_plugins]\n\nenabled=PackedStringArray(\"res://addons/b/plugin.cfg\")\n\n[input]\n");
    check(other.contains("PackedStringArray(\"res://addons/b/plugin.cfg\", \"" + plugin + "\")\n\n[input]"), "other add-ons stay on");
    check(ProjectTools::enableAddon(plain + "\n[editor_plugins]\n\nenabled=[\"x\"]\n").isEmpty() && ProjectTools::enableAddon("x").isEmpty(), "an unknown file is left alone");
    check(Translator::languageCode("Türkçe\nName                  Turkish\nCode                  tr\nISO 639-3             tur") == u"tr"
          && Translator::languageCode("").isEmpty(), "the service names the language");
    check(mediaPicture("https://www.youtube.com/watch?list=a&v=VgIwbQw4X2o&t=3") == QUrl("https://i.ytimg.com/vi/VgIwbQw4X2o/mqdefault.jpg")
          && mediaPicture("https://evil.example/watch?v=VgIwbQw4X2o").isEmpty() && mediaPicture("https://www.youtube.com/").isEmpty(), "a video's picture is found from its address");
    check(Translator::turkish(QString::fromUtf8("Işığı kapat")) && Translator::turkish("bu ne") && !Translator::turkish("How are you doing today?"), "the language of a text");

    write(temp.filePath("codex.json"), R"({"usageLimits":{"checkedAt":"2026-12-01T00:00:00.000Z","windows":[{"usedPercent":10,"windowDurationMins":300,"resetsAt":"2030-01-01T00:00:00.000Z"}]}})");
    write(temp.filePath("codex_2.json"), R"({"usageLimits":{"checkedAt":"2026-12-02T00:00:00.000Z","windows":[{"usedPercent":81.6,"windowDurationMins":300,"resetsAt":"2030-01-01T00:00:00.000Z"},{"usedPercent":99,"resetsAt":"2020-01-01T00:00:00.000Z"}]}})");
    write(temp.filePath("claudeAgent.json"), R"({"usageLimits":{"checkedAt":"2026-12-02T00:00:00.000Z","windows":[],"unavailable":{"reason":"probeFailed"}}})");
    write(temp.filePath("other.json"), "{}");
    const auto limits = UsageLimits::read(temp.path(), 1800000000000);
    check(limits.size() == 2 && limits.at(0).toMap().value("unavailable").toBool(), "an unreadable limit says so");
    const auto windows = limits.value(1).toMap().value("windows").toList();
    check(windows.size() == 1 && windows.first().toMap().value("used") == 82, "the latest account and only current windows count");

    QImage red(64, 64, QImage::Format_RGB32);
    red.fill(QColor(200, 30, 30));
    const auto tone = CoverArt::vividTone(red);
    check(tone.isValid() && (tone.hslHueF() < 0.06 || tone.hslHueF() > 0.94), "a red cover glows red");
    QImage gray(64, 64, QImage::Format_RGB32);
    gray.fill(QColor(90, 90, 90));
    check(!CoverArt::vividTone(gray).isValid(), "a grey cover has no tone");

    check(mediaLine(QStringLiteral(" bir\n\niki\tüç ")) == QStringLiteral("bir iki üç") && mediaLine(QString(5000, u'a')).size() == 200, "a post used as a title becomes one line");
    {
        check(GameMode::isGame("waydroid.com.burstgame.ymhx.gp", {"X-WayDroid-App"}) && !GameMode::isGame("waydroid.com.android.gallery3d", {})
              && !GameMode::isGame("waydroid.com.google.android.youtube", {}) && !GameMode::isGame("waydroid.com.instagram.android", {}), "Android games");
        const auto battery = BatteryInfo::describe({{"State", 2u}, {"Percentage", 61.6}, {"EnergyRate", 14.2}, {"TimeToEmpty", qint64(7200)},
            {"EnergyFull", 65.9}, {"EnergyFullDesign", 90.0}, {"ChargeThresholdSupported", true}, {"ChargeEndThreshold", 80u}});
        check(battery.value("state").toString() == u"discharging" && battery.value("percent") == 62 && battery.value("health") == 73
              && battery.value("seconds") == 7200 && battery.value("limitable").toBool() && !battery.value("limited").toBool(), "battery details");
        QTemporaryDir folder;
        QDir(folder.path()).mkpath("data/entry-0001");
        QImage picture(30, 20, QImage::Format_RGB32);
        picture.fill(Qt::red);
        picture.save(folder.filePath("data/entry-0001/image-0001"), "PNG");
        {
            auto store = QSqlDatabase::addDatabase("QSQLITE", "fixture");
            store.setDatabaseName(folder.filePath("history3.sqlite"));
            store.open();
            QSqlQuery query(store);
            query.exec("CREATE TABLE main (uuid, added_time, last_used_time, mimetypes, text, starred)");
            query.exec("CREATE TABLE aux (uuid, mimetype, data_uuid)");
            query.exec("INSERT INTO main VALUES ('entry-0001', 1, NULL, 'image/png', '', 0), ('../../../etc', 2, NULL, 'image/png', '', 0)");
            query.exec("INSERT INTO aux VALUES ('entry-0001', 'image/png', 'image-0001'), ('../../../etc', 'image/png', 'passwd-01')");
        }
        QSqlDatabase::removeDatabase("fixture");
        const auto images = klipperImages(folder.path(), 5);
        check(images.size() == 1 && images.first().toMap().value("width") == 30 && klipperImages("/nonexistent", 5).isEmpty(), "clipboard pictures");
    }
    {
        QTemporaryDir folder;
        const auto file = folder.filePath("sub/notes.json");
        {
            Notes notes(file);
            check(!notes.add("  \n ") && notes.add("ilk") && notes.add("ikinci\nsatır"), "notes are added");
            const auto first = notes.entries().last().toMap().value("id").toString();
            check(notes.pin(first, true) && notes.entries().first().toMap().value("text") == QStringLiteral("ilk"), "a pinned note comes first");
            check(notes.edit(first, "değişti") && !notes.edit("yok", "x"), "notes are edited");
            check(notes.remove(first) && notes.canRestore() && notes.restore() && !notes.canRestore(), "a deleted note comes back");
        }
        Notes again(file);
        check(again.entries().size() == 2 && again.entries().first().toMap().value("text") == QStringLiteral("değişti")
              && !(QFile::permissions(file) & (QFile::ReadGroup | QFile::ReadOther)), "notes survive a restart");
        QFile broken(file);
        check(broken.open(QIODevice::WriteOnly) && broken.write("{oops") > 0, "fixture");
        broken.close();
        Notes empty(file);
        check(empty.entries().isEmpty() && QDir(folder.filePath("sub")).entryList({"notes.json.broken-*"}).size() == 1, "unreadable notes are set aside");

        QDir(folder.path()).mkpath("down/klasor");
        const auto write = [&folder](const char *name) {
            QFile data(folder.filePath(QStringLiteral("down/") + QString::fromUtf8(name)));
            check(data.open(QIODevice::WriteOnly) && data.write("x") == 1, "fixture");
        };
        write("eski.png");
        QThread::msleep(30);
        write("yeni & güzel.zip");
        write("yarım.crdownload");
        const auto recent = RecentFolder::read(folder.filePath("down"), 2);
        check(recent.size() == 2 && recent.first().toMap().value("name") == QStringLiteral("yeni & güzel.zip")
              && recent.last().toMap().value("picture").toBool(), "newest downloads first, unfinished ones left out");
        RecentFolder downloads(folder.filePath("down"));
        check(!downloads.trash(folder.filePath("down/eski.png")) && QFile::exists(folder.filePath("down/eski.png")), "only listed files can be trashed");
        check(ScreenRecorder::arguments("DP-1", true, true, "/v/a.mp4") == QStringList({"-w", "DP-1", "-f", "60", "-a", "default_output|default_input", "-o", "/v/a.mp4"})
              && !ScreenRecorder::arguments("DP-1", false, false, "/v/a.mp4").contains("-a"), "recording sources");
        check(ScreenRecorder::memoryArguments("DP-1", false, false, 30, "/v") == QStringList({"-w", "DP-1", "-f", "60", "-c", "mp4", "-r", "30", "-o", "/v"}), "the last moments");
        const auto tuned = ScreenRecorder::arguments("DP-1", false, false, "/v/a.mp4", 120, "ultra");
        check(tuned.contains("120") && tuned.indexOf("ultra") == tuned.indexOf("-q") + 1, "frames and quality can be chosen");
        QDir(folder.path()).mkpath("a");
        QDir(folder.path()).mkpath("b");
        for (const auto *name : {"a/eng.traineddata", "b/eng.traineddata", "b/tur.traineddata"}) {
            QFile data(folder.filePath(name));
            check(data.open(QIODevice::WriteOnly), "fixture");
        }
        check(ScreenTools::languages({folder.filePath("a"), folder.filePath("b")}).second == QStringLiteral("tur+eng")
              && ScreenTools::languages({folder.path()}).second.isEmpty(), "the folder with both languages is used");
        check(ScreenTools::tidy("\n bir  \n\n\niki\n\f\n") == QStringLiteral(" bir\n\niki"), "recognised text is tidied");
        check(ScreenTools::readable(QImage(100, 40, QImage::Format_RGB32)).size() == QSize(200, 80), "small text is enlarged");
    }
    {
        const auto zones = SnapZones::zones();
        const auto box = SnapZones::box();
        bool inside = zones.size() == 14;
        for (const auto &value : zones) {
            const auto zone = value.toMap();
            const QRectF place(zone.value("x").toDouble(), zone.value("y").toDouble(), zone.value("width").toDouble(), zone.value("height").toDouble());
            inside = inside && QRectF(0, 0, box.width(), box.height()).contains(place) && place.width() > 20;
        }
        check(SnapZones::zones({0, 4}).size() == 8 && SnapZones::box({0, 4}).width() < box.width(), "layouts can be left out");
        check(inside, "every layout zone lies within its box");
        check(GifRecorder::desktopArea({10, 20, 101, 51.5}, {1920, 0}, 1.5) == QRect(1935, 30, 150, 76), "areas in whole pixels with even sides");
        check(GifRecorder::recordArguments({1935, 30, 150, 76}, "/a.mp4").contains("150x76+1935+30"), "the area for the recorder");
        check(Dictation::tidy("  [Müzik] Merhaba,  nasılsın?\n") == QStringLiteral("Merhaba, nasılsın?") && Dictation::tidy("Altyazı M.K.").isEmpty()
              && Dictation::tidy("İzlediğiniz için teşekkür ederim.").isEmpty() && Dictation::tidy("Altyazı ekle") == QStringLiteral("Altyazı ekle"), "invented words are left out");
        check(!Dictation({}).available(), "no folder, no recording");
        auto now = QDateTime(QDate(2026, 3, 4), QTime(10, 0));
        QTemporaryDir folder;
        QStringList told;
        {
            TimeLimits limits(folder.filePath("limits.json"), nullptr, [&now] { return now; });
            QObject::connect(&limits, &TimeLimits::reached, [&told](const QString &name, int, int left) { told.append(name + QString::number(left)); });
            limits.set("YouTube", {}, 15);
            const auto spend = [&](int minutes) { for (int i = 0; i < minutes * 2; ++i) { now = now.addSecs(30); limits.refresh(); } };
            limits.setForeground("firefox", "Kedi - YouTube");
            spend(9);
            limits.setForeground("org.kde.kate", "YouTube notları");
            spend(30);
            check(told.isEmpty() && limits.rules().first().toMap().value("seconds").toInt() == 540, "only a browser's title counts as a site");
            limits.setForeground("firefox", "Kedi - YouTube");
            spend(2);
            check(told == QStringList{"YouTube5"}, "five minutes before the end");
            spend(4);
            limits.setIdle(true);
            spend(30);
            limits.setIdle(false);
            check(told == QStringList({"YouTube5", "YouTube0"}), "once when the time is up, and nothing while idle");
        }
        {
            TimeLimits limits(folder.filePath("limits.json"), nullptr, [&now] { return now; });
            QObject::connect(&limits, &TimeLimits::reached, [&told](const QString &name, int, int left) { told.append(name + QString::number(left)); });
            limits.setForeground("firefox", "Kedi - YouTube");
            now = now.addSecs(30);
            limits.refresh();
            check(told.size() == 2 && limits.rules().first().toMap().value("seconds").toInt() == 930, "a restart does not tell it again");
            now = QDateTime(QDate(2026, 3, 5), QTime(9, 0));
            limits.refresh();
            check(limits.rules().first().toMap().value("seconds").toInt() == 0, "a new day begins at nothing");
            limits.set("youtube", {}, 0);
            check(limits.rules().isEmpty(), "limits can be removed");
        }
        QTemporaryDir home;
        const auto fill = [&home](const QString &name, int bytes) {
            QDir(home.path()).mkpath(QFileInfo(name).path());
            QFile file(home.filePath(name));
            return file.open(QIODevice::WriteOnly) && file.write(QByteArray(bytes, 'x')) == bytes && file.flush();
        };
        check(fill("video/film.mkv", 900000) && fill(".gizli/film.mkv", 900000) && fill("indirilen/eski.zip", 50000) && fill("indirilen/yeni.zip", 50000)
              && fill("onbellek/tarayici/a", 300000) && fill("cop/b", 40000), "fixture");
        QFile old(home.filePath("indirilen/eski.zip"));
        const auto past = QDateTime::currentDateTime().addDays(-200);
        check(old.open(QIODevice::ReadWrite) && old.setFileTime(past, QFileDevice::FileModificationTime) && old.setFileTime(past, QFileDevice::FileAccessTime), "fixture");
        old.close();
        const std::atomic_bool stop{false};
        const auto state = DiskSpace::measure({home.path(), home.filePath("indirilen"), home.filePath("onbellek"), home.filePath("cop"), home.filePath("yok")}, stop, 500000);
        check(state.value("large").toList().size() == 1 && state.value("large").toList().first().toMap().value("place") == QStringLiteral("~/video"), "large files outside hidden folders");
        check(state.value("old").toList().size() == 1 && state.value("old").toList().first().toMap().value("name") == QStringLiteral("eski.zip"), "old downloads");
        check(state.value("caches").toList().size() == 1 && state.value("trash").toDouble() >= 40000 && state.value("packages").toDouble() == 0, "caches and trash");
        check(!DiskSpace({}).discard(home.filePath("video/film.mkv")) && QFile::exists(home.filePath("video/film.mkv")), "only listed files can go");
    }
    {
        using AppMatch::better;
        const auto entry = [](const char *id, const QString &name, const char *exec) { return AppMatch::Program{QLatin1String(id), name, AppMatch::words(QLatin1String(exec))}; };
        const QList<AppMatch::Program> programs{
            entry("twin.desktop", "TwinDesk", "/opt/t/twindesk %U"), entry("wa.desktop", QStringLiteral("\u200eWhatsApp"), "/opt/t/twindesk --mac-app=net.wa"),
            entry("notes.desktop", "Notes", "/opt/t/twindesk --mac-app=notes"), entry("chrome.desktop", "Google Chrome", "/usr/bin/chrome %U"),
            entry("pwa.desktop", "WhatsApp Web", "/usr/bin/chrome --app-id=x"), entry("desk.desktop", "WhatsApp Desktop", "env A=1 /usr/bin/electron /opt/w/app.asar"),
            entry("tool.desktop", "Tool", "/opt/tool/tool")};
        const QStringList started{"/opt/t/twindesk", "--mac-app=net.wa"};
        check(better(programs, "twin.desktop", "WhatsApp", {}) == u"wa.desktop" && better(programs, "twin.desktop", QStringLiteral("(3) \u200eWhatsApp"), {}) == u"wa.desktop", "a hosted window by its title");
        check(better(programs, "twin.desktop", "Ali", started) == u"wa.desktop" && better(programs, "twin.desktop", "Notes", started) == u"notes.desktop", "by its command, the title first");
        check(better(programs, "twin.desktop", "TwinDesk", started) == u"twin.desktop" && better(programs, "twin.desktop", "Ali", {"/opt/t/twindesk"}) == u"twin.desktop", "the host itself stays");
        check(better(programs, "chrome.desktop", "WhatsApp Web - Google Chrome", {"/usr/bin/chrome", "--app-id=x"}) == u"chrome.desktop"
              && better(programs, "chrome.desktop", "whatsapp web nedir", {"/usr/bin/chrome"}) == u"chrome.desktop", "a page about a program is not the program");
        check(better(programs, {}, "Sohbet", {"/usr/lib/electron39/electron", "--flag", "/opt/w/app.asar"}) == u"desk.desktop"
              && better(programs, {}, "x", {"/usr/lib/electron39/electron", "/opt/other.asar"}).isEmpty() && better(programs, {}, "x", {"/opt/tool/tool", "-a"}) == u"tool.desktop"
              && better(programs, {}, "x", {}).isEmpty() && better(programs, "gone.desktop", "x", started) == u"gone.desktop", "unknown classes by their command");
        check(better({entry("py.desktop", "Python", "python3")}, {}, "x", {"/usr/bin/python3", "/opt/app.py"}).isEmpty(), "an interpreter is not the program it runs");
        QTemporaryDir kept;
        WindowIcons icons(kept.filePath("icons"));
        QImage red(64, 64, QImage::Format_RGBA8888);
        red.fill(Qt::red);
        check(!icons.keep("a/../b", "{1}", {QVariantMap{{"id", "0_{2}"}, {"picture", red}}}) && icons.path("a/../b").isEmpty(), "only the asked window's picture");
        check(icons.keep("a/../b", "{1}", {QVariantMap{{"id", "0_{1}"}, {"picture", red}}}) && QImage(icons.path("A/../B")).size() == red.size()
              && QFileInfo(icons.path("a/../b")).path() == kept.filePath("icons"), "a window's picture is kept");
    }
    {
        // Fake tools: nothing here can reach the real package manager.
        QTemporaryDir box(QDir::homePath() + QStringLiteral("/prizma-removal-XXXXXX"));
        const auto write = [&box](const QString &name, const QByteArray &text, bool runs = false) {
            QDir(box.path()).mkpath(QFileInfo(name).path());
            QFile file(box.filePath(name));
            const bool worked = file.open(QIODevice::WriteOnly) && file.write(text) == text.size();
            return worked && (!runs || file.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));
        };
        QTemporaryDir system(QStringLiteral("/tmp/prizma-system-XXXXXX"));
        const auto packaged = system.filePath("suite.desktop");
        const auto second = system.path() + QStringLiteral("/share/applications/draw.desktop");
        QDir(system.path()).mkpath("share/applications");
        for (const auto &path : {packaged, second}) {
            QFile file(path);
            check(file.open(QIODevice::WriteOnly) && file.write("[Desktop Entry]\nName=Draw\nExec=suite\n") > 0, "fixture");
        }
        const auto log = box.filePath("log").toUtf8();
        check(write("bin/pacman", "#!/bin/sh\ncase \"$1 $2\" in\n'-Qqo '*) case $2 in *needed*) echo needed;; *) echo suite;; esac;;\n"
                    "'-R --print') if [ $5 = needed ]; then echo \":: removing needed breaks dependency 'needed' required by shell\" >&2; exit 1; fi; echo 'suite|1000';;\n"
                    "'-Rs --print') echo 'suite|1000'; echo 'libdraw|50';;\n'-Qlq suite') echo " + second.toUtf8() + ";;\n"
                    "'-R --noconfirm') echo \"$@\" >> " + log + "; [ -e " + box.path().toUtf8() + "/locked ] && { echo 'error: unable to lock database' >&2; exit 1; }; exit 0;;\n*) exit 9;; esac\n", true)
              && write("bin/pkexec", "#!/bin/sh\n[ -e " + box.path().toUtf8() + "/no ] && exit 126\nexec \"$@\"\n", true)
              && write("bin/systemd-run", "#!/bin/sh\nwhile [ \"${1#--}\" != \"$1\" ]; do shift; done\nexec \"$@\"\n", true)
              && write("own.desktop", "[Desktop Entry]\nName=Own\nExec=/usr/bin/true\n")
              && write("needed.desktop", "[Desktop Entry]\nName=N\nExec=n\n"), "fixture");
        AppRemoval removal(true, box.filePath("bin"));
        QString gone, trouble;
        QObject::connect(&removal, &AppRemoval::removed, [&](const QString &id) { gone = id; });
        QObject::connect(&removal, &AppRemoval::failed, [&](const QString &, const QString &why) { trouble = why; });
        const auto settle = [&](const auto &done) {
            for (int i = 0; i < 300 && !done(); ++i) { QCoreApplication::processEvents(); QThread::msleep(10); }
        };
        const auto look = [&](const QString &id, const QString &file) {
            removal.lookAt(id, file);
            settle([&] { return removal.stage() == u"ready"; });
            return removal.plan();
        };
        auto plan = look("suite.desktop", packaged);
        check(plan.value("kind") == QStringLiteral("package") && plan.value("package") == QStringLiteral("suite") && plan.value("size").toDouble() == 1000
              && plan.value("extras").toList().size() == 1 && plan.value("extraSize").toDouble() == 50 && plan.value("others").toStringList() == QStringList{"Draw"}, "what a package takes along");
        const auto attempt = [&](bool extras) {
            gone.clear(); trouble.clear();
            const bool begun = removal.remove(extras);
            settle([&] { return !gone.isEmpty() || !trouble.isEmpty(); });
            return begun;
        };
        write("no", "x");
        check(attempt(false) && trouble == u"cancelled" && removal.stage() == u"ready" && !QFile::exists(box.filePath("log")), "no password, no removal");
        QFile::remove(box.filePath("no"));
        write("locked", "x");
        check(attempt(false) && trouble == u"busy", "a busy package manager is told");
        QFile::remove(box.filePath("locked"));
        QFile::remove(box.filePath("log"));
        check(attempt(false) && gone == u"suite.desktop" && removal.stage().isEmpty() && !removal.remove(false), "removed once");
        look("suite.desktop", packaged);
        check(attempt(true), "removed with extras");
        QFile written(box.filePath("log"));
        check(written.open(QIODevice::ReadOnly) && written.readAll() == "-R --noconfirm -- suite\n-R --noconfirm -- suite libdraw\n", "only what was listed goes");
        const auto needed = system.filePath("needed.desktop");
        QFile::copy(box.filePath("needed.desktop"), needed);
        plan = look("needed.desktop", needed);
        check(plan.value("kind") == QStringLiteral("none") && plan.value("neededBy").toStringList() == QStringList{"shell"} && !removal.remove(true), "a needed package stays");
        check(look("prizma-preview.desktop", packaged).value("kind") == QStringLiteral("none"), "never itself");
        plan = look("own.desktop", box.filePath("own.desktop"));
        check(plan.value("kind") == QStringLiteral("shortcut") && !plan.contains("program"), "an own entry is a shortcut");
        check(attempt(false) && gone == u"own.desktop" && !QFile::exists(box.filePath("own.desktop")) && QFile::exists("/usr/bin/true"), "only the shortcut goes");
        write("Tool.AppImage", "abc");
        write("tool.desktop", "[Desktop Entry]\nName=Tool\nExec=env A=1 \"" + box.filePath("Tool.AppImage").toUtf8() + "\" %U\n");
        check(look("tool.desktop", box.filePath("tool.desktop")).value("program").toString().endsWith("Tool.AppImage") && attempt(false)
              && !QFile::exists(box.filePath("Tool.AppImage")), "an AppImage goes with its shortcut");
        write("game.desktop", "[Desktop Entry]\nName=G\nExec=steam steam://rungameid/570\n");
        check(look("game.desktop", box.filePath("game.desktop")).value("package") == QStringLiteral("570"), "Steam games are left to Steam");
        check(!AppRemoval(false).remove(true), "off means off");
    }
    check(mediaTrackPath(QStringLiteral("/com/spotify/track/2RMyIcHiOcNMLGTjHwkQH2")).endsWith("QH2")
          && mediaTrackPath(QVariant::fromValue(QDBusObjectPath("/org/kde/a/1"))) == u"/org/kde/a/1"
          && mediaTrackPath(QStringLiteral("spotify:track:1")).isEmpty() && mediaTrackPath({}).isEmpty(), "tracks named by text or path can be seeked");
    check(mediaBrand("blob:https://www.youtube.com/1234", "Video") == u"youtube" && mediaBrand("https://music.youtube.com/watch", {}) == u"youtubemusic"
          && mediaBrand({}, "Video - YouTube") == u"youtube" && mediaBrand("https://notyoutube.com/", "x").isEmpty(), "the playing site is recognised");
    check(GameMode::isGame("Minecraft* 1.21.1", {}) && GameMode::isGame("steam_app_570", {}) && GameMode::isGame("0ad", {"Game", "StrategyGame"}) && GameMode::isGame("game.exe", {})
          && !GameMode::isGame("steam", {"Game"}) && !GameMode::isGame("firefox", {"Network"}) && !GameMode::isGame({}, {"Game"}), "games are told from launchers and programs");
    const auto found = FileSearch::rank({"/home/x/deep/er/old rapor eski.txt", "/home/x/rapor.pdf", "/home/x/belgeler/raporlar/"}, "rapor", "/home/x");
    check(found.size() == 3 && found.at(0).toMap().value("name") == QStringLiteral("rapor.pdf") && found.at(0).toMap().value("detail") == QStringLiteral("~")
          && found.at(1).toMap().value("name") == QStringLiteral("raporlar"), "closer names come first");
    {
        QTemporaryDir home;
        QDir(home.path()).mkpath("alt");
        write(home.filePath("alt/Yaz Tatili (2).txt"), "x");
        write(home.filePath("alt/baska.txt"), "x");
        const bool finderAvailable = !QStandardPaths::findExecutable(QStringLiteral("fd")).isEmpty()
            || !QStandardPaths::findExecutable(QStringLiteral("fdfind")).isEmpty();
        check(finderAvailable, "file-search integration requires fd or fdfind on PATH");
        if (finderAvailable) {
            FileSearch search(home.path());
            search.search("(2) yaz");
            for (int i = 0; i < 200 && search.results().isEmpty(); ++i) {
                QCoreApplication::processEvents(QEventLoop::AllEvents, 10);
                QThread::msleep(10);
            }
            check(search.results().size() == 1
                  && search.results().first().toMap().value("name").toString() == u"Yaz Tatili (2).txt",
                  "words are matched literally, in any order");
            check(!search.open("/etc/passwd", false), "only offered files open");
        }
    }
    ExchangeRates rates(false);
    check(rates.read(R"(<e><Cube><Cube time='2026-12-24'><Cube currency='USD' rate='1.2'/><Cube currency='TRY' rate='50'/><Cube currency='GBP' rate='0.8'/><Cube currency='JPY' rate='170'/></Cube></Cube></e>)")
          && rates.day() == u"2026-12-24" && rates.rates().value("TRY") == 50.0 && !rates.read("<html>"), "daily rates are read");

    QTemporaryDir runtime;
    const auto folder = runtime.filePath("approvals");
    {
        Approvals approvals(folder, true);
        check(QFile::exists(folder + "/listener"), "the hook can see that someone listens");
        const auto request = [&folder](const QByteArray &id, bool complete, qint64 pid) {
            write(folder + "/request-" + id + ".json", "{\"pid\":" + QByteArray::number(pid)
                + ",\"tool\":\"Bash\",\"detail\":\"rm x\",\"complete\":" + (complete ? "true" : "false") + "}");
        };
        const QByteArray whole(32, 'a'), cut(32, 'b'), gone(32, 'c');
        request(whole, true, QCoreApplication::applicationPid());
        request(cut, false, QCoreApplication::applicationPid());
        request(gone, true, 999999999);
        approvals.refresh();
        check(approvals.pending().size() == 2 && !QFile::exists(folder + "/request-" + gone + ".json"), "a settled question disappears");
        check(!approvals.answer(QString::fromLatin1(cut), true), "a shortened command cannot be allowed");
        check(!approvals.answer(QString::fromLatin1(gone), true), "an unknown question cannot be answered");
        check(approvals.answer(QString::fromLatin1(whole), true) && approvals.pending().size() == 1, "an answer settles its question");
        check(approvals.answer(QString::fromLatin1(cut), false), "a shortened command can be refused");
        QFile answer(folder + "/answer-" + whole + ".json");
        check(answer.open(QIODevice::ReadOnly) && answer.readAll().contains("true"), "the answer reaches the hook");
    }
    check(!QFile::exists(folder + "/listener"), "nobody listens after closing");
    check(Approvals::visibleText(QString::fromUtf8("a\u202eb\nc")) == QString::fromUtf8("a⟨U+202E⟩b\nc"), "hidden characters are shown");
    {
        const auto lines = Lyrics::parse(QStringLiteral("[ar:Biri]\n[00:12.50]Bir\n[01:02.345][00:05]İki <00:06.10>kelime\n[00:20.1]"));
        check(lines.size() == 4 && lines.at(0).toMap().value("at") == 5000 && lines.at(0).toMap().value("text") == QStringLiteral("İki kelime"), "a line sung twice stands at both times");
        check(lines.at(1).toMap().value("at") == 12500 && lines.at(2).toMap().value("at") == 20100 && lines.at(3).toMap().value("at") == 62345, "fractions of a second of any length");
        using Pair = QPair<QString, QString>;
        check(Lyrics::bare("Tarkan - Dudu (Official Video)", "Tarkan") == Pair("Dudu", "Tarkan"), "a video's title becomes a song");
        check(Lyrics::bare("Yağmurlar", "lon3ly - Topic") == Pair("Yağmurlar", "lon3ly"), "a channel becomes an artist");
        check(Lyrics::bare("Africa - 2008 Remastered", "TOTO").first == u"Africa", "an edition is no artist");
        const QByteArray answer = R"([{"duration":263,"syncedLyrics":"[00:01.00] uzak","plainLyrics":"uzak"},{"duration":201,"syncedLyrics":"[00:01.00] yakın","plainLyrics":"yakın"}])";
        check(Lyrics::pick(answer, 200000).value("timed").toString().contains(u"yakın"), "the recording of the same length");
        check(Lyrics::pick(answer, 100000).value("plain") == QStringLiteral("yakın"), "times of another recording are not used");
        check(Lyrics::pick("[]", 1).isEmpty() && Lyrics::pick("nonsense", 1).isEmpty(), "no answer, no words");
    }
    {
        // Laid out as Plasma's dictionaries are.
        QByteArray raw;
        const auto number = [&raw](quint32 value) { raw.append(reinterpret_cast<const char *>(&value), 4); };
        const auto word = [&](const QString &text) { const auto bytes = text.toUtf8(); number(bytes.size()); raw.append(bytes); };
        number(2);
        word(QString::fromUtf8("😀")); word(QStringLiteral("sırıtan yüz")); number(1); number(1); word(QStringLiteral("gülen"));
        word(QString::fromUtf8("👋🏽")); word(QStringLiteral("orta ten")); number(2); number(0);
        const auto entries = EmojiBook::read(qCompress(raw));
        check(entries.size() == 1 && entries.at(0).group == 1, "skin colours are left out");
        check(EmojiBook::read(qCompress(raw.left(30))).isEmpty() && EmojiBook::read("x").isEmpty(), "a damaged dictionary is no trouble");
        QTemporaryDir folder;
        write(folder.filePath("tr.dict"), qCompress(raw));
        EmojiBook book({folder.filePath("tr.dict"), folder.filePath("missing.dict")});
        check(book.find("gulen", 0).size() == 1 && book.find("SIRITAN yuz", 0).size() == 1, "found without Turkish letters");
        check(book.find("lira", 0).value(0).toMap().value("text") == QStringLiteral("₺"), "signs are found by name");
        check(!book.find("", 10).isEmpty() && book.find("yokboyle", 0).isEmpty(), "groups and nothing");
    }
    {
        const auto rows = SystemUpdates::read("linux 6.1-1 -> 6.2-1\n\x1b[1mfoo\x1b[0m 1 -> 2\n:: Synchronizing\nheld 1 -> 2 [ignored]\n", true);
        check(rows.size() == 2 && rows.at(0).toMap().value("to") == QStringLiteral("6.2-1") && rows.at(1).toMap().value("name") == QStringLiteral("foo"), "updates are read");
    }
    {
        QTemporaryDir folder;
        const auto place = folder.filePath("app.prizma.live");
        check(LiveWallpaper::install(place) && QFile::exists(place + "/contents/shaders/waves.frag.qsb") && QFile::exists(place + "/metadata.json"), "the moving wallpaper is unpacked");
        const auto script = LiveWallpaper::applyScript("video", "file:///a\"); evil(); (\"");
        check(script.contains(R"("file:///a\"); evil(); (\"")"), "a file's name stays a name");
        check(QFile::exists(place + "/contents/ui/AmbientTint.qml") && QFile::exists(place + "/contents/ui/AmbientTime.js"),
              "ambient tint is installed alongside existing scenes");
        check(script.contains("writeConfig(\"AmbientTint\", false)"), "ambient tint defaults off");
        const auto ambient = LiveWallpaper::ambientScript(true);
        check(ambient.contains("wallpaperPlugin !== \"app.prizma.live\"") && ambient.contains("writeConfig(\"AmbientTint\", true)")
              && !ambient.contains("wallpaperPlugin ="), "ambient setting only updates the active Prizma wallpaper");
        check(QFile::exists(place + "/contents/ui/WeatherOverlay.qml"), "weather layer is installed");
        check(WallpaperWeather::precipitationEffect(61) == u"rain" && WallpaperWeather::precipitationEffect(86) == u"snow"
              && WallpaperWeather::precipitationEffect(45) == u"off" && WallpaperWeather::precipitationEffect(-1) == u"off"
              && WallpaperWeather::precipitationEffect(100) == u"off", "weather code classification is explicit and unknown is off");
        check(script.contains(R"(writeConfig("AmbientEffect", "off"))"), "weather effect defaults off");
        const auto effect = LiveWallpaper::effectScript("rain", 1720000000000LL);
        check(effect.contains(R"(wallpaperPlugin !== "app.prizma.live")") && effect.contains(R"(writeConfig("AmbientEffect", "rain"))")
              && effect.contains(R"(writeConfig("AmbientEffectUntil", "1720000000000"))")
              && !effect.contains("wallpaperPlugin ="), "weather effect only changes the active Prizma wallpaper and includes bounded expiry");
        check(LiveWallpaper::effectScript("bad input").contains(R"(writeConfig("AmbientEffect", "off"))"),
              "unknown effect cannot become script content");
        check(LiveWallpaper::applyScript("waves", "", true, "snow").contains(R"(writeConfig("AmbientEffect", "snow"))"),
              "explicit scene carries weather preference");
        check(LiveWallpaper::pauseScript({"0,0"}, false).contains(R"(["0,0"], everywhere = false)"), "displays are paused one by one");
    }
    {
        QImage shot(200, 100, QImage::Format_ARGB32_Premultiplied);
        for (int y = 0; y < 100; ++y)
            for (int x = 0; x < 200; ++x)
                shot.setPixelColor(x, y, (x / 2 + y / 2) % 2 ? Qt::white : Qt::black);
        const auto area = QVariantList{10, 10, 90, 90};
        const auto hidden = ShotCanvas::draw(shot, {QVariantMap{{"kind", "blur"}, {"color", "#ff0000"}, {"size", 5}, {"points", area}}});
        check(hidden.pixel(40, 40) == hidden.pixel(41, 41) && hidden.pixel(42, 42) == hidden.pixel(43, 43) && qAbs(qRed(hidden.pixel(40, 40)) - 127) < 40, "hidden parts become plain squares");
        check(hidden.pixel(150, 50) == shot.pixel(150, 50) && shot.pixel(40, 40) != shot.pixel(42, 40), "the rest and the original stay");
        const auto framed = ShotCanvas::draw(shot, {QVariantMap{{"kind", "box"}, {"color", "#ff0000"}, {"size", 6}, {"points", area}}});
        check(framed.pixelColor(50, 10).red() > 240 && framed.pixelColor(50, 10).green() < 20 && framed.pixel(50, 50) == shot.pixel(50, 50), "a frame has an empty middle");
        const auto arrow = ShotCanvas::draw(shot, {QVariantMap{{"kind", "arrow"}, {"color", "#00ff00"}, {"size", 6}, {"points", QVariantList{20, 50, 180, 50}}}});
        check(arrow.pixelColor(60, 50) == QColor("#00ff00") && arrow.pixelColor(170, 50) == QColor("#00ff00"), "an arrow");
    }
    {
        const auto card = GameMode::readGraphics("NVIDIA GeForce RTX 4070, 97, 71, 5120, 8188, [N/A]\n");
        check(card.value("use") == 97 && card.value("memoryTotal") == 8188 && card.value("watts") == -1, "the graphics card's readings");
        check(GameMode::readGraphics("No devices were found").isEmpty(), "no card, no readings");
        GameMode game(false);
        game.setFullscreenApp("steam_app_10");
        game.hold(true);
        game.setFullscreenApp({});
        check(game.active(), "the game goes on behind Prizma's page");
        game.hold(false);
        for (int i = 0; i < 60 && game.active(); ++i) { QCoreApplication::processEvents(); QThread::msleep(25); }
        check(!game.active(), "and ends when it really has");
    }
    {
        QTemporaryDir machine;
        const auto root = machine.path();
        const auto put = [&root](const QString &path, const QByteArray &data) {
            QDir().mkpath(QFileInfo(root + path).path());
            write(root + path, data);
        };
        put("/proc/cpuinfo", "processor\t: 0\nmodel name\t: AMD Ryzen 9 w/ Radeon 780M Graphics\n");
        put("/proc/stat", "cpu 100 0 0 100 0 0 0 0\ncpu0 50 0 0 50 0 0 0 0\ncpu1 50 0 0 50 0 0 0 0\nintr 1\n");
        put("/proc/loadavg", "1.50 1.00 0.50 2/900 77\n");
        put("/sys/devices/system/cpu/cpu1/cpufreq/scaling_cur_freq", "4690867\n");
        Sensors::Memory memory;
        check(!Sensors::processor(root, memory, 0).contains("load"), "one look gives no load");
        put("/proc/stat", "cpu 175 0 0 125 0 0 0 0\ncpu0 100 0 0 50 0 0 0 0\ncpu1 75 0 0 75 0 0 0 0\nintr 1\n");
        const auto cpu = Sensors::processor(root, memory, 0);
        const auto cores = cpu.value("cores").toList();
        check(cpu.value("load").toInt() == 75 && cores.size() == 2 && cores[0].toMap().value("load").toInt() == 100
                  && cores[1].toMap().value("load").toInt() == 50 && qRound(cores[1].toMap().value("mhz").toDouble()) == 4691
                  && cpu.value("threads") == 900, "every core has its own load and clock");
        const QString chip = "/sys/class/hwmon/hwmon3/";
        put(chip + "name", "nvme\n");
        put(chip + "temp1_input", "54850\n"); put(chip + "temp1_label", "Composite\n"); put(chip + "temp1_crit", "88850\n");
        put(chip + "temp2_input", "51000\n"); put(chip + "temp2_max", "65261850\n");
        put(chip + "temp3_input", "0\n");
        put(chip + "fan1_input", "0\n"); put(chip + "fan1_label", "cpu_fan\n");
        const auto found = Sensors::chips(root).value(0).toMap();
        const auto temps = found.value("temps").toList();
        check(temps.size() == 2 && temps[0].toMap().value("limit").toDouble() == 88.85 && !temps[1].toMap().contains("limit"),
              "a missing sensor and a senseless limit are left out");
        check(found.value("fans").toList().value(0).toMap().value("rpm") == 0, "a standing fan is still a fan");
        put("/sys/class/drm/card2/device/vendor", "0x1002\n"); put("/sys/class/drm/card2/device/gpu_busy_percent", "12\n");
        put("/sys/class/drm/card2/device/hwmon/hwmon5/temp1_input", "69000\n"); put("/sys/class/drm/card2/device/hwmon/hwmon5/temp1_label", "edge\n");
        put("/sys/class/drm/card2-DP-1/status", "connected\n"); put("/sys/class/drm/card1/device/vendor", "0x10de\n");
        const auto cards = Sensors::cards(root, memory.cpuName);
        check(cards.size() == 1 && cards[0].toMap().value("name") == "AMD Radeon 780M" && cards[0].toMap().value("temp") == 69
                  && cards[0].toMap().value("load") == 12, "the card inside the processor");
        const auto card = Sensors::nvidia("NVIDIA GeForce RTX 4070 Laptop GPU, P8, 64.84, N/A, 22, 6, 163, 8188, 8.00, [N/A], 210, 3105, 405, [N/A]");
        check(card.value("temp").toDouble() == 64.84 && !card.contains("fan") && !card.contains("wattsLimit") && !card.contains("memoryTemp")
                  && card.value("temps").toList().value(0).toMap().value("limit") == 87, "what the card does not tell is not made up");
        check(Sensors::nvidia("No devices were found").isEmpty(), "no card, no readings");
        put("/sys/block/nvme0n1/size", "2000000\n"); put("/sys/block/nvme0n1/stat", "1 0 1000 0 1 0 2000 0 0 100 0\n"); put("/sys/block/zram0/size", "99\n");
        memory.at = 1000;
        check(Sensors::disks(root, memory, 1000).size() == 1, "compressed memory is no disk");
        put("/sys/block/nvme0n1/stat", "1 0 3000 0 1 0 2000 0 0 600 0\n");
        const auto disk = Sensors::disks(root, memory, 2000).value(0).toMap();
        check(disk.value("read") == 1024000 && disk.value("write") == 0 && disk.value("busy") == 50, "how fast a disk is read");
        const auto sticks = Sensors::modules("MEMORY_DEVICE_0_SIZE=34359738368\nMEMORY_DEVICE_0_MANUFACTURER=Unknown\nMEMORY_DEVICE_0_PART_NUMBER=CT32\nMEMORY_DEVICE_1_SIZE=0\n");
        check(sticks.size() == 1 && sticks[0].toMap().value("model") == "CT32", "empty slots hold no module");
        Sensors::Memory work;
        const auto process = [&put](const QString &pid, const QByteArray &name, const QByteArray &ticks, const QByteArray &group) {
            put("/proc/" + pid + "/stat", pid.toLatin1() + " (" + name + ") S 1 1 1 0 -1 0 0 0 0 0 " + ticks + " 0 0 0 20 0 1 0 5\n");
            put("/proc/" + pid + "/cgroup", "0::/user.slice/app.slice/" + group + "\n");
        };
        process("11", "web (one)", "100", "app-browser-1234.scope"); process("12", "web", "0", "app-browser-1234.scope"); process("13", "idle", "7", "app-idle-9.scope");
        check(Sensors::heaviest(root, work, 1000).isEmpty(), "one look tells no work");
        process("11", "web (one)", "300", "app-browser-1234.scope"); process("12", "web", "100", "app-browser-1234.scope");
        const auto heavy = Sensors::heaviest(root, work, 3000, Sensors::nvidiaShares("# gpu pid type sm\n 0 12 G 30 -\n 0 13 G - -\n"));
        const double share = 300.0 * 100 / sysconf(_SC_CLK_TCK) / std::thread::hardware_concurrency() / 2;
        check(heavy.size() == 1 && heavy[0].toMap().value("name") == "browser" && qAbs(heavy[0].toMap().value("cpu").toDouble() - std::min(100.0, share)) < 0.1
                  && heavy[0].toMap().value("gpu") == 30 && heavy[0].toMap().value("processes") == 2, "a program's processes count together");
        check(Sensors::wear({{"percent_used", QVariant::fromValue(uchar(14))}}).value("worn") == 14, "wear comes as a byte");
    }
    return failures;
}
