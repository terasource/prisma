#include "cover_art.h"
#include "live_jobs.h"
#include "usage_limits.h"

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

    check(LiveJobs::describeCommand({"/usr/bin/blender", "-b", "/a/scene.blend", "-a"}).endsWith("scene.blend"), "background render");
    check(LiveJobs::describeCommand({"godot", "--headless", "--export-release", "Android"}).endsWith("Android"), "Godot export");
    check(LiveJobs::describeCommand({"godot", "--editor"}).isEmpty() && LiveJobs::describeCommand({"blender"}).isEmpty()
          && LiveJobs::describeCommand({}).isEmpty(), "interactive programs are not jobs");

    QTemporaryDir temp;
    const auto state = temp.filePath(QStringLiteral("blender-%1.json").arg(QCoreApplication::applicationPid()));
    write(state, R"({"state":"running","progress":30,"file":"scene.blend"})");
    jobs.readBlenderState(temp.path());
    check(jobs.jobs().value(0).toMap().value("progress") == 30, "Blender render progress");
    write(state, R"({"state":"done","progress":100,"file":"scene.blend"})");
    jobs.readBlenderState(temp.path());
    check(jobs.jobs().isEmpty() && !QFile::exists(state), "Blender render ends");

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
    return failures;
}
