#include "layout_profiles.h"
#include "mapped_layout_preview.h"
#include "layout_history_diff.h"
#include "layout_profile_store.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QStandardPaths>
#include <QSettings>
#include <QTemporaryDir>

#include <cstdlib>
#include <iostream>
#ifdef Q_OS_UNIX
#include <sys/stat.h>
#include <unistd.h>
#endif

namespace {
void require(bool condition, const char *message)
{
    if (!condition) {
        std::cerr << message << '\n';
        std::exit(1);
    }
}

void mappedPreviewBoundary()
{
    const QJsonArray windows{QJsonObject{{"id", "window-a"}}};
    const QJsonObject plan{{"windows", windows}};
    const QJsonObject mapping{{"DP-1", "HDMI-1"}};
    MappedLayoutPreview preview{QStringLiteral("work"), windows, plan, mapping, QDeadlineTimer(60000)};
    require(preview.validFor(QStringLiteral("work"), windows), "exact fresh mapped preview accepted");
    require(!preview.validFor(QStringLiteral("other"), windows), "different profile refused");
    require(!preview.validFor(QStringLiteral("work"), {}), "deleted profile refused");
    require(!preview.validFor(QStringLiteral("work"), QJsonArray{QJsonObject{{"id", "window-b"}}}), "modified profile refused");
    preview.deadline = QDeadlineTimer(0);
    require(!preview.validFor(QStringLiteral("work"), windows), "expired preview refused");
    preview = {};
    require(!preview.validFor(QStringLiteral("work"), windows), "consumed or canceled plan refused");
    MappedLayoutReview review;
    const MappedLayoutPreview fresh{QStringLiteral("work"), windows, plan, mapping, QDeadlineTimer(60000)};
    review.begin();
    review.cancel();
    require(!review.complete(fresh, true) && !review.prepared.validFor(QStringLiteral("work"), windows), "late reply after cancellation cannot rearm review");
    review.begin();
    require(review.complete(fresh, true) && review.prepared.validFor(QStringLiteral("work"), windows), "fresh explicit review accepts reply");
    require(!review.complete(fresh, true), "duplicate completion cannot rearm a review");
    review.begin();
    require(review.complete(fresh, false) && !review.prepared.validFor(QStringLiteral("work"), windows), "no matches must not produce applicable plan");
}

void profileStoreBoundary()
{
    using namespace LayoutProfileStore;
    QTemporaryDir root;
    require(root.isValid(), "profile-store fixture directory");
    const auto path = root.filePath("profiles.json");
    const QJsonArray legacy = QJsonDocument::fromJson(R"([{"id":"work","name":"Work","windows":[],"extraLegacy":{"keep":true}},{"id":"other","name":"Other","windows":[],"history":[{"time":"2026-12-01T12:00:00Z","windows":[]}]}])").array();
    QJsonArray rows = legacy;
    require(read(path, rows) == Error::None && rows.isEmpty(), "absent profile store initializes empty");
    require(write(path, legacy) == Error::None && read(path, rows) == Error::None && rows == legacy,
            "legacy ids, history and unknown fields survive atomic round trip");
    auto overwriteFixture = [](const QString &filePath, const QByteArray &bytes) {
        QFile file(filePath);
        require(file.open(QIODevice::WriteOnly | QIODevice::Truncate) && file.write(bytes) == bytes.size(), "write synthetic damaged profile fixture");
    };
    auto fixtureBytes = [](const QString &filePath) {
        QFile file(filePath);
        require(file.open(QIODevice::ReadOnly), "read synthetic damaged profile fixture");
        return file.readAll();
    };
    overwriteFixture(path, QJsonDocument(QJsonObject{{"version", 1}, {"profiles", legacy}, {"extension", QJsonObject{{"keep", true}}}}).toJson());
    require(write(path, legacy) == Error::None
            && QJsonDocument::fromJson(fixtureBytes(path)).object().value("extension").toObject().value("keep").toBool(),
            "unknown root metadata survives the local store write");
    for (const QByteArray &broken : {QByteArray("{invalid"), QByteArray(R"({"version":2,"profiles":[]})"),
                                  QByteArray(R"({"version":1,"profiles":[null]})"),
                                  QByteArray(R"({"version":1,"profiles":[{"id":"work","name":"Work","windows":null}]})"),
                                  QByteArray(R"({"version":1,"profiles":[{"id":"work","name":"Work","windows":[]},{"id":"work","name":"Duplicate","windows":[]}]})")}) {
        overwriteFixture(path, broken);
        rows = legacy;
        require(read(path, rows) == Error::Invalid && rows == legacy, "invalid store does not replace in-memory profiles");
        require(write(path, legacy) == Error::Invalid && fixtureBytes(path) == broken, "invalid original is never overwritten");
    }
    {
        QFile large(path);
        require(large.open(QIODevice::WriteOnly | QIODevice::Truncate) && large.resize(maxStoreBytes + 1), "sparse oversized synthetic profile fixture");
    }
    require(read(path, rows) == Error::TooLarge && write(path, legacy) == Error::TooLarge
            && QFileInfo(path).size() == maxStoreBytes + 1, "oversized original preserved without allocating its contents");
    require(QFile::remove(path) && write(path, legacy) == Error::None, "fixture resets with explicit removal only");
    const auto before = fixtureBytes(path);
    QJsonArray tooMany;
    for (int i = 0; i <= maxProfiles; ++i) tooMany.append(QJsonObject{{"id", QString::number(i)}, {"name", "Synthetic"}, {"windows", QJsonArray{}}});
    require(write(path, tooMany) == Error::TooLarge && fixtureBytes(path) == before, "over-cap profile count preserves current store");
    QJsonObject huge = legacy.first().toObject();
    huge.insert("extraLegacy", QString(maxStoreBytes, QLatin1Char('x')));
    require(write(path, QJsonArray{huge}) == Error::TooLarge && fixtureBytes(path) == before, "oversized serialized update leaves original intact");
    const auto lock = path + ".lock";
    require(safeLockPath(lock), "missing lock accepted");
    overwriteFixture(lock, QByteArray("1234\nprizma-test\nlocal-host\n"));
    require(safeLockPath(lock), "ordinary lock file leaves arbitration to QLockFile");
    overwriteFixture(lock, QByteArray(maxLockBytes + 1, 'x'));
    require(!safeLockPath(lock), "oversized lock rejected before QLockFile parses it");
    require(QFile::remove(lock), "remove synthetic lock");
#ifdef Q_OS_UNIX
    const auto link = root.filePath("link.json");
    require(::symlink(QFile::encodeName(path).constData(), QFile::encodeName(link).constData()) == 0
            && read(link, rows) == Error::UnsafePath && write(link, legacy) == Error::UnsafePath
            && write(link, legacy, WriteMode::ExplicitExport) == Error::UnsafePath
            && fixtureBytes(path) == before, "symlink store or export does not follow or replace target");
    const auto dangling = root.filePath("dangling.json");
    require(::symlink(QFile::encodeName(root.filePath("missing-target")).constData(), QFile::encodeName(dangling).constData()) == 0
            && read(dangling, rows) == Error::UnsafePath
            && write(dangling, legacy) == Error::UnsafePath, "dangling symlink not treated as absent");
    const auto fifo = root.filePath("fifo.json");
    require(::mkfifo(QFile::encodeName(fifo).constData(), 0600) == 0 && read(fifo, rows) == Error::UnsafePath
            && write(fifo, legacy) == Error::UnsafePath, "FIFO profile does not block or get replaced");
    require(::mkfifo(QFile::encodeName(lock).constData(), 0600) == 0 && !safeLockPath(lock), "FIFO lock rejected before QLockFile opens it");
#endif
    const auto output = root.filePath("explicit-export.json");
    overwriteFixture(output, "previous export contents");
    require(write(output, legacy, WriteMode::ExplicitExport) == Error::None && read(output, rows) == Error::None,
            "explicit export retains regular-file overwrite behavior");
}

QVariantList activity(const QString &cwd, qint64 updated = QDateTime::currentMSecsSinceEpoch())
{
    return {QVariantMap{{"cwd", cwd}, {"active", true}, {"updated", updated}}};
}
}

int main(int argc, char **argv)
{
    const auto older = QJsonDocument::fromJson(R"([
      {"id":"stable", "app":"editor", "title":"Notes", "output":{"name":"DP-1"}},
      {"id":"removed", "app":"terminal", "title":"Shell", "output":{"name":"DP-1"}},
      {"id":"one", "app":"browser", "title":"Earlier", "output":{"name":"DP-1"}}
    ])").array();
    const auto current = QJsonDocument::fromJson(R"([
      {"id":"stable", "app":"editor", "title":"Renamed", "output":{"name":"DP-2"}},
      {"id":"new", "app":"files", "title":"Files", "output":{"name":"DP-1"}},
      {"id":"two", "app":"browser", "title":"Later", "output":{"name":"DP-2"}}
    ])").array();
    const auto changes = compareWorkspaceVersions(older, current);
    require(changes.size() == 4, "history shows four changes without guessing browser identity");
    require(changes.at(0).toMap().value("kind") == QStringLiteral("monitor")
        && changes.at(0).toMap().value("from") == QStringLiteral("DP-1")
        && changes.at(0).toMap().value("to") == QStringLiteral("DP-2"), "monitor change follows the exact window");
    require(changes.at(1).toMap().value("kind") == QStringLiteral("removed")
        && changes.at(2).toMap().value("kind") == QStringLiteral("added")
        && changes.at(3).toMap().value("kind") == QStringLiteral("uncertain"), "history reports additions, removals and ambiguity");
    const QTemporaryDir fixture;
    require(fixture.isValid(), "temporary fixture directory");
    qputenv("XDG_CONFIG_HOME", fixture.path().toUtf8());
    QCoreApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("prizma-layout-project-test"));
    mappedPreviewBoundary();
    profileStoreBoundary();
    const QDir config(QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation));
    require(QDir().mkpath(config.path()), "create isolated config directory");
    const QDir paths(fixture.path());
    require(paths.mkpath(QStringLiteral("app/src")) && paths.mkpath(QStringLiteral("app-extra")), "create project folders");

    QFile saved(config.filePath(QStringLiteral("window-profiles.json")));
    require(saved.open(QIODevice::WriteOnly), "write existing profile fixture");
    const QByteArray profileData = R"({"version":1,"profiles":[{"id":"work","name":"Work","windows":[]},{"id":"notes","name":"Notes","windows":[],"history":[{"time":"2026-12-01T12:00:00Z","windows":[]}]},{"id":"debug","name":"Debug workspace","mode":"Debug","windows":[{"id":"live-window","app":"org.browser","desktopId":"org.browser.desktop","title":"private-title","content":{"kind":"chrome","items":["https://private.example/","https://private.example/","https://secret@bad.example/","file:///private"]},"output":{"name":"DP-1","serial":"secret-serial"},"geometry":{"x":-4.6,"y":0.2,"width":300.4,"height":200.6},"workSize":{"width":500.2,"height":350.7}}]}]})";
    require(saved.write(profileData) == profileData.size(), "write profile data");
    saved.close();

    const auto project = paths.filePath(QStringLiteral("app"));
    const auto nested = paths.filePath(QStringLiteral("app/src"));
    LayoutProfiles profiles(false);
    require(profiles.profiles().size() == 3, "read legacy profiles without project metadata");
    require(!profiles.resumeEnabled() && profiles.resumeSuggestion().isEmpty(), "resume is disabled until opted in");
    require(profiles.tilePreview().isEmpty() && !profiles.canUndoTile(), "tile has no initial state");
    require(!profiles.previewTile({QStringLiteral("a"), QStringLiteral("b")}, QStringLiteral("halves"), QStringLiteral("DP-1"), 8)
        && !profiles.applyPreviewedTile(QStringLiteral("forged")) && !profiles.undoLastTile(), "no disconnected or unpreviewed tile mutation");
    QSettings settings;
    settings.setValue("workspaceResume/enabled", true);
    settings.setValue("workspaceResume/profile", QStringLiteral("debug"));
    {
        LayoutProfiles nextLogin(false);
        require(nextLogin.resumeEnabled(), "explicit opt-in persists across sessions");
        const auto suggestion = nextLogin.resumeSuggestion();
        require(suggestion.value("id") == QStringLiteral("debug") && suggestion.value("windows") == 1
            && !suggestion.contains("content"), "only a saved profile identity and count are offered");
        require(!nextLogin.previewResume(QStringLiteral("debug")), "no KWin connection cannot preview or move windows");
        nextLogin.dismissResumeSuggestion();
        require(nextLogin.resumeSuggestion().isEmpty() && settings.value("workspaceResume/profile") == QStringLiteral("debug"),
            "dismiss is for this run only");
        nextLogin.setResumeEnabled(false);
        settings.sync();
        require(!settings.value("workspaceResume/enabled").toBool() && !settings.contains("workspaceResume/profile"),
            "opting out is persistent and forgets the last profile");
    }
    settings.setValue("workspaceResume/enabled", true);
    settings.setValue("workspaceResume/profile", QStringLiteral("missing-profile"));
    {
        LayoutProfiles missing(false);
        require(missing.resumeSuggestion().isEmpty(), "never fall back to a different profile");
        missing.setResumeEnabled(false);
    }
    require(profiles.profiles().at(0).toMap().value("versions").toList().isEmpty(), "legacy profile has no history entries");
    require(profiles.profiles().at(1).toMap().value("versions").toList()
        == QVariantList{QStringLiteral("2026-12-01T12:00:00Z")}, "surface timestamps but not historical payloads");
    profiles.setPromptActivities(activity(project));
    require(profiles.projectContext().value("path") == project, "detect the recent active project directory");
    require(profiles.projectSuggestion().isEmpty(), "an unbound project must never be suggested");
    require(!profiles.bindProject(QStringLiteral("work"), paths.filePath(QStringLiteral("missing"))), "reject nonexistent folders");
    require(profiles.bindProject(QStringLiteral("work"), project), "link an existing folder to a profile");
    profiles.setPromptActivities(activity(nested));
    require(profiles.projectSuggestion().value("id") == QStringLiteral("work"), "show the profile for a nested path");
    profiles.setPromptActivities(activity(paths.filePath(QStringLiteral("app-extra"))));
    require(profiles.projectSuggestion().isEmpty(), "a sibling path sharing the same prefix must not match");
    profiles.setPromptActivities(activity(project, 1));
    require(profiles.projectSuggestion().isEmpty(), "do not suggest profiles for stale activity");

    LayoutProfiles reloaded(false);
    reloaded.setPromptActivities(activity(project));
    require(reloaded.projectSuggestion().value("id") == QStringLiteral("work"), "persist the link across instances");
    require(reloaded.bindProject(QStringLiteral("notes"), project), "reassign the same folder explicitly");
    require(reloaded.projectSuggestion().value("id") == QStringLiteral("notes"), "show the explicitly reassigned profile");
    require(reloaded.bindProject(QStringLiteral("debug"), project), "bind a distinct mode to the same project");
    require(reloaded.projectSuggestion().isEmpty(), "do not choose implicitly when project has multiple modes");
    require(reloaded.projectContext().value("variants").toList().size() == 2, "expose both project modes");
    require(reloaded.projectBrowserUrls().isEmpty(), "do not expose browser references for ambiguous projects");
    require(reloaded.unbindProject(QStringLiteral("debug"), project), "remove distinct mode link");
    require(reloaded.projectSuggestion().value("id") == QStringLiteral("notes"), "restore unambiguous suggestion");
    require(reloaded.unbindProject(QStringLiteral("notes"), project), "remove an explicit link");
    require(reloaded.projectSuggestion().isEmpty(), "removing the link clears the suggestion");
    require(reloaded.bindProject(QStringLiteral("debug"), project), "bind one browser-bearing mode");
    require(reloaded.projectBrowserUrls() == QVariantList{QStringLiteral("https://private.example/")},
        "provide only deduplicated HTTP references of the exact unambiguous project without credentials");
    reloaded.setPromptActivities(activity(paths.filePath(QStringLiteral("app-extra"))));
    require(reloaded.projectBrowserUrls().isEmpty(), "do not expose references to an unrelated project");
    const auto destination = paths.filePath(QStringLiteral("export.json"));
    require(reloaded.exportProfile(QStringLiteral("debug"), QUrl::fromLocalFile(destination),
        {{"preset", -1}, {"glassTransparency", 42}, {"blurBehind", 1}, {"widgetSpacing", 8}, {"rimThickness", QStringLiteral("/private/path")}, {"unexpected", 1}}),
        "export window layout and whitelisted appearance");
    QFile exported(destination);
    require(exported.open(QIODevice::ReadOnly), "read export");
    const auto exportData = exported.readAll();
    require(exportData.contains("glassTransparency") && exportData.contains("blurBehind") && exportData.contains("widgetSpacing") && exportData.contains("org.browser"), "export expected fields");
    require(!exportData.contains("private") && !exportData.contains("secret-serial") && !exportData.contains("unexpected")
        && !exportData.contains("live-window"), "export strips private and unsupported fields");
    const auto exportWindows = QJsonDocument::fromJson(exportData).object().value("profiles").toArray()
        .first().toObject().value("windows").toArray();
    const auto entry = exportWindows.first().toObject();
    require(entry.value("geometry").toObject() == QJsonObject{{"x", -5}, {"y", 0}, {"width", 300}, {"height", 201}}
        && entry.value("workSize").toObject() == QJsonObject{{"width", 500}, {"height", 351}},
        "fractional layouts round to the nearest logical pixel for portable profiles");
    exported.close();
    const auto portableUrl = QUrl::fromLocalFile(destination);
    auto staged = reloaded.previewImport(portableUrl);
    const auto canceled = staged.value("token").toString();
    require(!canceled.isEmpty() && staged.value("windows").toInt() == 1
        && staged.value("appearance").toMap().value("widgetSpacing").toInt() == 8, "preview portable metadata");
    require(reloaded.profiles().size() == 3, "preview does not persist a profile");
    reloaded.cancelImport(canceled);
    require(!reloaded.confirmImport(canceled), "canceled preview cannot be imported");
    staged = reloaded.previewImport(portableUrl);
    const auto token = staged.value("token").toString();
    require(!token.isEmpty() && !reloaded.confirmImport(QStringLiteral("wrong-token")), "wrong token cannot be imported");
    QFile substitution(destination);
    require(substitution.open(QIODevice::WriteOnly | QIODevice::Truncate), "change source after preview");
    auto invalid = exportData;
    invalid.replace("\"name\": \"Debug workspace\"", "\"content\": {\"url\": \"https://private.example/\"}, \"name\": \"Debug workspace\"");
    require(invalid != exportData && substitution.write(invalid) == invalid.size(), "substitute unsupported private fields");
    substitution.close();
    require(reloaded.confirmImport(token), "confirm consumes the validated snapshot, not changed disk data");
    require(!reloaded.confirmImport(token) && reloaded.profiles().size() == 4, "token is single-use");
    const auto imported = reloaded.profiles().last().toMap();
    require(imported.value("id") != QStringLiteral("debug") && imported.value("name") == QStringLiteral("Debug workspace (2)"),
        "import creates a new ID and resolves duplicate names without replacing anything");
    require(imported.value("projects").toList().isEmpty() && reloaded.activeProfileId().isEmpty(),
        "import neither links nor activates a profile");
    const auto importedAppearance = imported.value("appearance").toMap();
    require(importedAppearance.contains("preset") && importedAppearance.value("preset").toInt() == -1
        && importedAppearance.value("widgetSpacing").toInt() == 8,
        "imported appearance remains available for explicit preview, including the automatic preset");
    require(reloaded.previewImport(portableUrl).isEmpty(), "reject extra private or unsupported keys");
}
