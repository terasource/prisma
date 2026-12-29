#include "layout_profiles.h"
#include "layout_profile_store.h"
#include "layout_history_diff.h"

#include "app_launcher.h"
#include "workspace_content.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QDateTime>
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLockFile>
#include <QMap>
#include <QRegularExpression>
#include <QSet>
#include <QSettings>
#include <QStandardPaths>
#include <QUrl>
#include <QUuid>
#include <QtConcurrentRun>

#include <algorithm>
#include <cmath>
#include <utility>

namespace {
const auto kwinService = QStringLiteral("org.kde.KWin");
const auto scriptPath = QStringLiteral("/Scripting");
const auto scriptInterface = QStringLiteral("org.kde.kwin.Scripting");
const auto callbackPath = QStringLiteral("/Prizma/Layouts");
constexpr auto promptFreshness = 120000;
constexpr auto resumeEnabledKey = "workspaceResume/enabled";
constexpr auto resumeProfileKey = "workspaceResume/profile";
constexpr int resumePreviewLifetime = 60000;

// Keep foreground observation separate from the short-lived restore and navigation scripts.
constexpr auto projectObserver = R"JS(
    let watched = null;
    function publish() {
        if (!watched)
            return;
        const app = String(watched.desktopFileName || watched.resourceClass || "").split("/").pop().replace(/\.desktop$/i, "").toLowerCase();
        callDBus(request.service, "/Prizma/Layouts", "app.prizma.Layouts", "activeProjectWindow", request.token,
                 JSON.stringify({ maxOutput: (watched.fullScreen || watched.maximizeMode === 3 || (watched.frameGeometry.width >= watched.output.geometry.width && watched.frameGeometry.height >= watched.output.geometry.height - 80)) ? watched.output.name : "", app, id: String(watched.internalId || ""), title: String(watched.caption || ""), pid: Number(watched.pid) || 0 }));
    }
    function activate(window) {
        if (window && (!window.normalWindow || window.skipTaskbar || window.lockScreen))
            return;
        // Focus passes through "no window" on its way to a panel; the project has not changed.
        if (!window && watched && !watched.deleted && workspace.windowList().includes(watched))
            return;
        if (watched && watched.captionChanged)
            watched.captionChanged.disconnect(publish);
        if (watched && watched.frameGeometryChanged)
            watched.frameGeometryChanged.disconnect(publish);
        watched = window;
        if (watched && watched.frameGeometryChanged)
            watched.frameGeometryChanged.connect(publish);
        if (watched && watched.captionChanged)
            watched.captionChanged.connect(publish);
        if (watched)
            publish();
        else
            callDBus(request.service, "/Prizma/Layouts", "app.prizma.Layouts", "activeProjectWindow", request.token, "{}");
    }
    workspace.windowActivated.connect(activate);
    activate(workspace.activeWindow);

    // Outputs whose top edge, where the rail sits, is behind an ordinary window.
    const railHeight = 56;
    let covered = null;
    let coveredDock = null;
    let fullscreen = null;
    let lastFocus = null;
    // Focus is announced before the stacking order follows, so every look is repeated once things have settled.
    const settled = new QTimer();
    settled.singleShot = true;
    settled.interval = 120;
    settled.timeout.connect(() => look());
    function survey() {
        look();
        settled.start();
    }
    function look() {
        const names = new Set();
        const below = new Set();
        const activity = workspace.currentActivity;
        for (const window of workspace.windowList()) {
            if (window.deleted || !window.managed || window.minimized || window.hidden || !window.output
                || !(window.normalWindow || window.dialog) || window.skipTaskbar || String(window.resourceClass) === "prizma-preview")
                continue;
            if (activity && window.activities.length && !window.activities.includes(activity))
                continue;
            const frame = window.frameGeometry;
            for (const output of workspace.screens) {
                const desktop = typeof workspace.currentDesktopForScreen === "function"
                    ? workspace.currentDesktopForScreen(output) : workspace.currentDesktop;
                if (window.desktops.length && !window.desktops.some(entry => entry.id === desktop.id))
                    continue;
                const area = output.geometry;
                if (frame.x < area.x + area.width && frame.x + frame.width > area.x
                    && frame.y < area.y + railHeight && frame.y + frame.height > area.y)
                    names.add(String(output.name));
                // The dock stands in the middle of the lower edge.
                const centre = area.x + area.width / 2;
                const reach = Math.min(620, area.width * 0.4);
                if (frame.x < centre + reach && frame.x + frame.width > centre - reach
                    && frame.y < area.y + area.height && frame.y + frame.height > area.y + area.height - 60)
                    below.add(String(output.name));
                // It can also stand at one of the ends.
                if (frame.y < area.y + area.height && frame.y + frame.height > area.y + area.height - 60) {
                    if (frame.x < area.x + 2 * reach && frame.x + frame.width > area.x)
                        below.add(String(output.name) + ":left");
                    if (frame.x < area.x + area.width && frame.x + frame.width > area.x + area.width - 2 * reach)
                        below.add(String(output.name) + ":right");
                }
            }
        }
        // A game left with Alt+Tab usually stays full screen underneath, so it counts only while it has the focus.
        // A video is watched while working elsewhere: it counts until something covers it.
        const present = window => window.managed && !window.minimized && !window.hidden
            && !window.deleted && window.output && (window.normalWindow || window.dialog) && (!window.desktops.length
                || window.desktops.some(entry => entry.id === workspace.currentDesktop.id));
        const ours = window => String(window.resourceClass) === "prizma-preview";
        // While one of our pages has the keyboard, the window used before it still decides.
        const active = workspace.activeWindow;
        if (active && !ours(active))
            lastFocus = active;
        const focus = active && !ours(active) ? active
            : active && lastFocus && !lastFocus.deleted && workspace.windowList().includes(lastFocus) ? lastFocus : null;
        const video = window => /chrom|firefox|librewolf|brave|vivaldi|opera|edge|zen|mpv|vlc|haruna|dragon|smplayer|celluloid|totem|kodi|jellyfin|stremio|plex|gwenview|okular/i
            .test(String(window.resourceClass) + " " + String(window.desktopFileName));
        const stacked = Array.from(workspace.stackingOrder || workspace.windowList());
        const filled = stacked.filter((window, index) => window.fullScreen && present(window)
            && (!focus || focus === window || focus.pid === window.pid || video(window)
                && !(focus.output === window.output && present(focus)) && !(focus.desktopWindow && focus.output === window.output)
                && !stacked.slice(index + 1).some(other => present(other) && !other.skipTaskbar && !ours(other)
                    && other.output === window.output && other.pid !== window.pid)));
        // A windowed game needs its keys too, without hiding the dock as fullscreen.
        const front = active && present(active) ? active : null;
        const gameClass = front && /^minecraft(?:\*|\s|$)/i.test(String(front.resourceClass));
        const screens = JSON.stringify({ outputs: filled.map(window => String(window.output.name)).sort(),
            app: gameClass ? "minecraft" : front ? String(front.desktopFileName || front.resourceClass || "").split("/").pop().replace(/\.desktop$/i, "") : "" });
        if (screens !== fullscreen) {
            fullscreen = screens;
            callDBus(request.service, "/Prizma/Layouts", "app.prizma.Layouts", "fullscreenWindows", request.token, screens);
        }
        const next = JSON.stringify([...names].sort());
        if (next !== covered) {
            covered = next;
            callDBus(request.service, "/Prizma/Layouts", "app.prizma.Layouts", "windowsUnderRail", request.token, next);
        }
        const lower = JSON.stringify([...below].sort());
        if (lower !== coveredDock) {
            coveredDock = lower;
            callDBus(request.service, "/Prizma/Layouts", "app.prizma.Layouts", "windowsOverDock", request.token, lower);
        }
    }
    function follow(window) {
        for (const name of ["frameGeometryChanged", "fullScreenChanged", "minimizedChanged", "hiddenChanged", "desktopsChanged",
                            "activitiesChanged", "outputChanged"]) {
            if (window[name] && window[name].connect)
                window[name].connect(survey);
        }
    }
    { // Only the panel persists or returns a screen, and only when explicitly enabled.
        const tracked = new Map();
        const key = w => String(w.desktopFileName || w.resourceClass || "").split("/").pop().replace(/\.desktop$/i, "").toLowerCase();
        const identity = screen => ({ name: String(screen.name), serial: String(screen.serialNumber || ""),
            model: String(screen.manufacturer || "") + "/" + String(screen.model || "") });
        function observe(w, newlyOpened) {
            if (!w || !w.normalWindow || !w.managed || w.transient || w.dialog || w.skipTaskbar || w.popupWindow
                || w.lockScreen || !w.output || !key(w) || key(w) === "prizma-preview") return;
            const id = String(w.internalId);
            const row = { app: key(w), output: identity(w.output) };
            const first = !Array.from(tracked.values()).some(old => old.app === row.app);
            tracked.set(id, row);
            if (w.outputChanged) w.outputChanged.connect(() => {
                if (w.output && !w.deleted) row.output = identity(w.output);
            });
            if (!newlyOpened || !first || workspace.screens.length < 2 || w.fullScreen || !w.moveableAcrossScreens) return;
            const initial = row.output.name;
            callDBus(request.service, "/Prizma/Layouts", "app.prizma.Layouts", "applicationScreen", request.token, row.app, "", saved => {
                if (!saved || !tracked.has(id) || !w || w.deleted || !w.output || w.output.name !== initial
                    || w.fullScreen || !w.moveableAcrossScreens || w.move || w.resize) return;
                const target = JSON.parse(saved);
                const candidates = workspace.screens.filter(screen => {
                    const current = identity(screen);
                    return target.serial ? current.serial === target.serial && current.model === target.model
                        : current.name === target.name && current.model === target.model;
                });
                const screen = candidates.find(s => s.name === target.name) || (candidates.length === 1 ? candidates[0] : null);
                if (screen && screen.name !== initial) workspace.sendClientToScreen(w, screen);
            });
        }
        workspace.windowList().forEach(w => observe(w, false));
        workspace.windowAdded.connect(w => observe(w, true));
        workspace.windowRemoved.connect(w => {
            const id = String(w.internalId);
            const row = tracked.get(id);
            tracked.delete(id);
            if (!row || Array.from(tracked.values()).some(old => old.app === row.app)) return;
            callDBus(request.service, "/Prizma/Layouts", "app.prizma.Layouts", "applicationScreen", request.token,
                row.app, JSON.stringify(row.output));
        });
    }
    workspace.windowList().forEach(follow);
    function tasksChanged(w) {
        if (w && w.normalWindow && !w.skipTaskbar)
            callDBus(request.service, "/Prizma/Layouts", "app.prizma.Layouts", "taskListChanged", request.token);
    }
    workspace.windowAdded.connect(window => { follow(window); survey(); tasksChanged(window); });
    workspace.windowRemoved.connect(tasksChanged);
    for (const name of ["windowRemoved", "windowActivated", "currentDesktopChanged", "currentActivityChanged",
                        "screensChanged"]) {
        if (workspace[name] && workspace[name].connect)
            workspace[name].connect(survey);
    }
    survey();

    // The compositor sees moves that Qt can miss while a surface input mask
    // unfolds. Send a bounded, output-local cursor cell along with its zone.
    // Normalized coordinates survive Qt/compositor scale differences. Only
    // changed cells near possible panel geometry reach the local D-Bus;
    // the remainder of the desktop generates a single "away" transition.
    let pointerKey = "";
    function locate() {
        const pointer = workspace.cursorPos;
        let state = {zone: "away"}, key = "away";
        const step = 16;
        for (const output of workspace.screens) {
            const area = output.geometry;
            const localX = pointer.x - area.x, localY = pointer.y - area.y;
            const distance = Math.abs(localX - area.width / 2);
            if (area.width <= 0 || area.height <= 0
                || localX < 0 || localX >= area.width || localY < 0 || localY >= area.height
                || distance > Math.min(1024, area.width / 2) || localY > 1400)
                continue;
            const zone = (localY <= 84 && distance <= 300 ? "notch:" : "page:") + output.name;
            const cellX = Math.min(area.width, Math.round(localX / step) * step);
            const cellY = Math.min(area.height, Math.round(localY / step) * step);
            key = JSON.stringify([zone, cellX, cellY, area.width, area.height]);
            state = {zone, output: output.name, x: cellX / area.width, y: cellY / area.height};
            break;
        }
        if (key !== pointerKey) {
            pointerKey = key;
            callDBus(request.service, "/Prizma/Layouts", "app.prizma.Layouts", "pointerMoved",
                request.token, JSON.stringify(state));
        }
    }
    if (workspace.cursorPosChanged && workspace.cursorPosChanged.connect) {
        workspace.cursorPosChanged.connect(locate);
        locate();
    }
)JS";

bool windowOperation(const QString &action)
{
    if (action == u"move-window" || action == u"focus-window-group"
        || action == u"preview-tile" || action == u"apply-tile" || action == u"undo-tile") {
        return true;
    }
    return action == u"list-windows" || action == u"focus-window" || action == u"switch-desktop"
        || action == u"focus-konsole" || action == u"focus-application" || action == u"close-window" || action == u"minimize-window"
        || action == u"return-focus";
}

QString identifier()
{
    return QUuid::createUuid().toString(QUuid::WithoutBraces);
}

QString profileStoreError(LayoutProfileStore::Error error, bool writing = false)
{
    switch (error) {
    case LayoutProfileStore::Error::None: return {};
    case LayoutProfileStore::Error::UnsafePath:
        return LayoutProfiles::tr("Profil dosyası normal bir dosya değil; değiştirilmedi.");
    case LayoutProfileStore::Error::TooLarge:
        return LayoutProfiles::tr("Profil dosyası desteklenen boyut veya kayıt sınırını aşıyor; değiştirilmedi.");
    case LayoutProfileStore::Error::Invalid:
        return LayoutProfiles::tr("Profil dosyası geçersiz.");
    case LayoutProfileStore::Error::Io:
        return writing ? LayoutProfiles::tr("Profil diske yazılamadı.") : LayoutProfiles::tr("Kayıtlı profiller okunamadı.");
    }
    return LayoutProfiles::tr("Profil dosyası geçersiz.");
}

QString readProfiles(const QString &path, QJsonArray &profiles)
{
    return profileStoreError(LayoutProfileStore::read(path, profiles));
}

QString writeProfiles(const QString &path, const QJsonArray &profiles)
{
    return profileStoreError(LayoutProfileStore::write(path, profiles), true);
}

QString projectDirectory(const QString &input, bool allowFile = false)
{
    const auto path = input.startsWith(u"file:") ? QUrl(input).toLocalFile() : input;
    const QFileInfo info(path);
    if (!info.isAbsolute() || (!info.isDir() && !(allowFile && info.isFile()))) {
        return {};
    }
    const auto directory = info.isFile() ? info.dir().canonicalPath() : info.canonicalFilePath();
    return directory == QDir::rootPath() || directory == QDir::homePath() ? QString() : directory;
}

QString repositoryRoot(const QString &directory)
{
    if (directory.isEmpty()) {
        return {};
    }
    QDir location(directory);
    while (!location.isRoot() && location.path() != QDir::homePath()) {
        const QFileInfo git(location.filePath(QStringLiteral(".git")));
        QFile gitLink(git.filePath());
        const bool gitWorktree = git.isFile() && gitLink.open(QIODevice::ReadOnly)
            && gitLink.read(7) == "gitdir:";
        if (gitWorktree || location.exists(QStringLiteral(".git/HEAD"))
            || QFileInfo(location.filePath(QStringLiteral(".hg"))).isDir()
            || QFileInfo(location.filePath(QStringLiteral(".project"))).isFile()) {
            return location.path();
        }
        if (!location.cdUp()) {
            break;
        }
    }
    return {};
}

bool projectApp(const QString &app)
{
    static const QRegularExpression editors(QStringLiteral(
        R"(^(?:org\.kde\.)?(?:kate|konsole|dolphin)$|^(?:com\.visualstudio\.)?code(?:-oss|-insiders)?$|^(?:com\.(?:vscodium|cursor|zed)\.)?(?:vscodium|codium|cursor|zed)$|^jetbrains-|^dev\.zed\.zed$|^app\.openai\.codex$|^codex$)"));
    return editors.match(app).hasMatch();
}

bool titleNamesProject(const QString &title, const QString &name)
{
    if (name.isEmpty()) {
        return false;
    }
    const QRegularExpression nameToken(QStringLiteral(R"((?:^|[\s\[\]()—–:/])%1(?:$|[\s\[\]()—–:/]))")
        .arg(QRegularExpression::escape(name)));
    return nameToken.match(title).hasMatch();
}

QString resolveWindowDirectory(const QJsonObject &window)
{
    const auto title = window.value("title").toString();
    const auto direct = projectDirectory(title, true);
    if (!direct.isEmpty()) {
        return direct;
    }

    const auto app = window.value("app").toString();
    const bool editor = app == u"kate" || app == u"org.kde.kate";
    const bool terminal = app == u"konsole" || app == u"org.kde.konsole";
    if (editor || terminal) {
        const auto entries = captureWorkspaceContent(QJsonArray{window});
        const auto items = entries.at(0).toObject().value("content").toObject().value("items").toArray();
        QSet<QString> directories;
        for (const auto &item : items) {
            const auto file = item.toString();
            if (editor && !titleNamesProject(title, QFileInfo(file).fileName())) {
                continue;
            }
            const auto directory = projectDirectory(file, editor);
            if (!directory.isEmpty()) {
                directories.insert(directory);
            }
        }
        if (directories.size() == 1) {
            return *directories.cbegin();
        }
    }

    const auto pid = window.value("pid").toInt();
    const auto processDirectory = projectDirectory(QFileInfo(QStringLiteral("/proc/%1/cwd").arg(pid)).symLinkTarget());
    if (!processDirectory.isEmpty() && !repositoryRoot(processDirectory).isEmpty()) {
        return processDirectory;
    }
    return {};
}

int profileIndex(const QJsonArray &profiles, const QString &id)
{
    for (int i = 0; i < profiles.size(); ++i) {
        if (profiles.at(i).toObject().value("id").toString() == id) {
            return i;
        }
    }
    return -1;
}

QString revisionKey(const QJsonObject &revision)
{
    const auto data = QJsonDocument(revision).toJson(QJsonDocument::Compact);
    return QString::fromLatin1(QCryptographicHash::hash(data, QCryptographicHash::Sha256).toHex());
}

QJsonArray revisionWindows(const QJsonObject &profile, const QString &version)
{
    if (version.isEmpty())
        return profile.value("windows").toArray();
    const auto history = profile.value("history").toArray();
    const auto found = std::find_if(history.cbegin(), history.cend(), [&version](const auto &entry) {
        return revisionKey(entry.toObject()) == version;
    });
    return found != history.cend() ? (*found).toObject().value("windows").toArray() : QJsonArray{};
}

qsizetype outputCount(const QJsonArray &windows)
{
    QSet<QString> outputs;
    for (const auto &window : windows) {
        const auto output = window.toObject().value("output").toObject().value("name").toString();
        if (!output.isEmpty())
            outputs.insert(output);
    }
    return outputs.size();
}

bool validSnapshot(const QJsonArray &windows)
{
    return std::all_of(windows.cbegin(), windows.cend(), [](const QJsonValue &value) {
        const auto window = value.toObject();
        const auto frame = window.value("geometry").toObject();
        const auto workSize = window.value("workSize").toObject();
        const auto output = window.value("output").toObject();
        return !output.value("name").toString().isEmpty() && frame.value("x").isDouble() && frame.value("y").isDouble()
            && frame.value("width").toDouble() > 0 && frame.value("height").toDouble() > 0
            && workSize.value("width").toDouble() > 0 && workSize.value("height").toDouble() > 0;
    });
}

bool hasOnlyKeys(const QJsonObject &object, std::initializer_list<const char *> allowed)
{
    for (auto it = object.constBegin(); it != object.constEnd(); ++it) {
        if (std::none_of(allowed.begin(), allowed.end(), [&it](const char *key) { return it.key() == QLatin1String(key); })) {
            return false;
        }
    }
    return true;
}

bool boundedInteger(const QJsonValue &value, int lower, int upper)
{
    return value.isDouble() && value.toDouble() == value.toInt() && value.toInt() >= lower && value.toInt() <= upper;
}

QJsonValue roundPortableRectangle(const QJsonValue &value)
{
    if (!value.isObject()) {
        return value;
    }
    auto rectangle = value.toObject();
    for (const auto *key : {"x", "y", "width", "height"}) {
        if (const auto coordinate = rectangle.value(key); coordinate.isDouble()) {
            rectangle.insert(key, std::round(coordinate.toDouble()));
        }
    }
    return rectangle;
}

bool portableAppearanceValue(QLatin1String key, const QJsonValue &value)
{
    if (key == u"preset") return boundedInteger(value, -1, 2);
    if (key == u"glassTransparency") return boundedInteger(value, 0, 65);
    if (key == u"rimColor") return boundedInteger(value, 0, 5);
    if (key == u"blurBehind") return boundedInteger(value, 0, 1);
    if (key == u"widgetSpacing") return boundedInteger(value, 0, 20);
    if (key == u"cornerRoundness" || key == u"shadowStrength" || key == u"glowStrength"
        || key == u"rimThickness" || key == u"rimTransparency")
        return boundedInteger(value, 0, 100);
    return false;
}

bool portableLayout(const QJsonObject &profile)
{
    const auto name = profile.value("name").toString();
    const auto id = profile.value("id").toString();
    const QRegularExpression uuid(QStringLiteral("^[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{12}$"));
    const QRegularExpression appId(QStringLiteral("^[A-Za-z0-9][A-Za-z0-9_+.@-]{0,159}$"));
    const QRegularExpression outputName(QStringLiteral("^[A-Za-z0-9][A-Za-z0-9_.:-]{0,79}$"));
    const QRegularExpression unsafeName(QStringLiteral("[/\\\\:\\x00-\\x1f\\x7f]"));
    if (!hasOnlyKeys(profile, {"id", "name", "windows", "appearance"}) || !uuid.match(id).hasMatch()
        || name.isEmpty() || name.size() > 48 || name.trimmed() != name || unsafeName.match(name).hasMatch()
        || !profile.value("windows").isArray()) {
        return false;
    }
    const auto windows = profile.value("windows").toArray();
    if (windows.isEmpty() || windows.size() > 128 || !validSnapshot(windows)) {
        return false;
    }
    for (const auto &value : windows) {
        const auto window = value.toObject();
        if (!value.isObject() || !hasOnlyKeys(window, {"app", "desktopId", "absolute", "workSize", "geometry",
                                                      "maximize", "fullscreen", "output"})) {
            return false;
        }
        for (const auto *key : {"app", "desktopId"}) {
            const auto identifier = window.value(key);
            if (window.contains(key) && (!identifier.isString()
                || (!identifier.toString().isEmpty() && !appId.match(identifier.toString()).hasMatch()))) {
                return false;
            }
        }
        const auto output = window.value("output").toObject();
        if (!hasOnlyKeys(output, {"name"}) || !outputName.match(output.value("name").toString()).hasMatch()) {
            return false;
        }
        for (const auto *key : {"workSize", "geometry", "absolute"}) {
            if (!window.contains(key) && QLatin1String(key) == u"absolute") {
                continue;
            }
            const auto rectangle = window.value(key).toObject();
            if (!boundedInteger(rectangle.value("width"), 1, 32768)
                || !boundedInteger(rectangle.value("height"), 1, 32768)) {
                return false;
            }
            if (QLatin1String(key) == u"workSize") {
                if (!hasOnlyKeys(rectangle, {"width", "height"})) {
                    return false;
                }
            } else if (!hasOnlyKeys(rectangle, {"x", "y", "width", "height"})
                || !boundedInteger(rectangle.value("x"), -131072, 131072)
                || !boundedInteger(rectangle.value("y"), -131072, 131072)) {
                return false;
            }
        }
        if ((window.contains("maximize") && !boundedInteger(window.value("maximize"), 0, 3))
            || (window.contains("fullscreen") && !window.value("fullscreen").isBool())) {
            return false;
        }
    }
    if (profile.contains("appearance")) {
        const auto value = profile.value("appearance");
        const auto appearance = value.toObject();
        if (!value.isObject() || !hasOnlyKeys(appearance, {"preset", "cornerRoundness", "glassTransparency", "shadowStrength", "glowStrength",
                     "rimThickness", "rimTransparency", "rimColor", "blurBehind", "widgetSpacing"})) {
            return false;
        }
        for (auto it = appearance.constBegin(); it != appearance.constEnd(); ++it) {
            if (!portableAppearanceValue(QLatin1String(it.key().toLatin1()), it.value()))
                return false;
        }
    }
    return true;
}
}

LayoutProfiles::LayoutProfiles(bool connectToKwin)
    : m_path(QDir(QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation))
                 .filePath(QStringLiteral("window-profiles.json")))
{
    m_timeout.setSingleShot(true);
    m_taskRefresh.setSingleShot(true);
    connect(&m_taskRefresh, &QTimer::timeout, this, [this] {
        if (busy()) m_taskRefresh.start(80);
        else refreshWindows(m_taskOutput);
    });
    connect(&m_timeout, &QTimer::timeout, this, [this] {
        finish(tr("KWin zamanında yanıt vermedi."));
    });
    m_promptExpiry.setSingleShot(true);
    connect(&m_promptExpiry, &QTimer::timeout, this, [this] {
        m_promptProject.clear();
        updateProject();
    });
    const QSettings settings;
    m_resumeEnabled = settings.value(resumeEnabledKey, false).toBool();
    if (m_resumeEnabled)
        m_resumeCandidate = settings.value(resumeProfileKey).toString();
    loadProfiles();
    if (!connectToKwin) {
        return;
    }
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        return;
    }
    m_exported = bus.registerObject(callbackPath, this, QDBusConnection::ExportScriptableSlots);
    m_kwinOwner = bus.interface()->serviceOwner(kwinService).value();
    startProjectObserver();
    bus.connect(kwinService, QStringLiteral("/KWin"), QStringLiteral("org.kde.KWin"), QStringLiteral("showingDesktopChanged"),
                this, SLOT(setShowingDesktop(bool)));
    auto *ownerWatcher = new QDBusServiceWatcher(kwinService, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(ownerWatcher, &QDBusServiceWatcher::serviceOwnerChanged, this,
            [this](const QString &, const QString &, const QString &owner) {
        stopProjectObserver();
        m_kwinOwner = owner;
        m_preparedPreview = {};
        m_preparedResume = {};
        clearTilePreview();
        replaceTileUndo({});
        m_mappedReview.cancel();
        if (!m_restoreReport.isEmpty()) {
            m_reportSource = {};
            replaceReport({});
        }
        if (canUndo()) {
            m_undoWindows = {};
            Q_EMIT canUndoChanged();
        }
        startProjectObserver();
        if (!m_windowMenu.isEmpty()) {
            m_windowMenu.clear();
            Q_EMIT windowMenuChanged();
        }
        Q_EMIT availableChanged();
        if (busy() && owner != m_activeOwner) {
            finish(tr("KWin bağlantısı kesildi."));
        }
    });
}

LayoutProfiles::~LayoutProfiles()
{
    stopProjectObserver();
    unloadScript();
    if (m_exported) {
        QDBusConnection::sessionBus().unregisterObject(callbackPath);
    }
}

QVariantList LayoutProfiles::profiles() const
{
    QVariantList result;
    for (const auto &value : m_profiles) {
        const auto profile = value.toObject();
        const auto windows = profile.value("windows").toArray();
        QVariantList versions;
        QVariantList versionDetails;
        for (const auto &value : profile.value("history").toArray()) {
            const auto version = value.toObject();
            const auto time = version.value("time").toString();
            versions.append(time);
            const auto saved = version.value("windows").toArray();
            if (!saved.isEmpty() && validSnapshot(saved)) {
                versionDetails.append(QVariantMap{{"key", revisionKey(version)}, {"time", time},
                    {"windows", saved.size()}, {"monitors", outputCount(saved)}});
            }
        }
        auto currentRevision = profile;
        currentRevision.remove(QStringLiteral("history"));
        result.append(QVariantMap{
            {QStringLiteral("revision"), revisionKey(currentRevision)},
            {QStringLiteral("versions"), versions},
            {QStringLiteral("versionDetails"), versionDetails},
            {QStringLiteral("id"), profile.value("id").toString()},
            {QStringLiteral("name"), profile.value("name").toString()},
            {QStringLiteral("mode"), profile.value("mode").toString()},
            {QStringLiteral("windows"), windows.size()},
            {QStringLiteral("monitors"), outputCount(windows)},
            {QStringLiteral("content"), workspaceContentSummary(windows)},
            {QStringLiteral("projects"), profile.value("projects").toArray().toVariantList()},
            {QStringLiteral("appearance"), profile.value("appearance").toObject().toVariantMap()},
        });
    }
    return result;
}

bool LayoutProfiles::loadProfiles()
{
    QJsonArray latest;
    const auto error = readProfiles(m_path, latest);
    if (!error.isEmpty()) {
        setStatus(error);
        return false;
    }
    replaceProfiles(latest);
    return true;
}

void LayoutProfiles::replaceProfiles(const QJsonArray &profiles)
{
    if (profiles != m_profiles) {
        m_profiles = profiles;
        updateProject();
        Q_EMIT profilesChanged();
        Q_EMIT resumeChanged();
    }
}

void LayoutProfiles::refresh()
{
    if (!busy()) {
        loadProfiles();
    }
}

bool LayoutProfiles::save(const QString &name)
{
    return saveMode(name, {});
}

bool LayoutProfiles::saveMode(const QString &name, const QString &mode)
{
    if (busy() || !available() || !loadProfiles()) {
        return false;
    }
    const auto clean = name.trimmed();
    if (clean.isEmpty() || clean.size() > 48) {
        setStatus(tr("1–48 karakterlik bir profil adı gir."));
        return false;
    }
    for (const auto &entry : m_profiles) {
        if (entry.toObject().value("name").toString().compare(clean, Qt::CaseInsensitive) == 0) {
            setStatus(tr("Bu ad kullanılıyor. Başka bir ad gir veya mevcut profili güncelle."));
            return false;
        }
    }
    if (mode.size() > 32) {
        setStatus(tr("Mod adı en fazla 32 karakter olabilir."));
        return false;
    }
    return start(QStringLiteral("capture"), QString(), clean, {}, {{"profileMode", mode.trimmed()}});
}

void LayoutProfiles::update(const QString &id)
{
    if (busy() || !available() || !loadProfiles()) {
        return;
    }
    if (profileIndex(m_profiles, id) < 0) {
        setStatus(tr("Profil bulunamadı."));
        return;
    }
    start(QStringLiteral("capture"), id, QString(), {});
}

bool LayoutProfiles::apply(const QString &id)
{
    return applyProfile(id, QStringLiteral("restore"));
}

bool LayoutProfiles::preview(const QString &id)
{
    return applyProfile(id, QStringLiteral("preview"));
}

// The continuation preference contains only a profile ID. Do not probe content,
// launch applications or capture a new private snapshot when the panel starts.
void LayoutProfiles::setResumeEnabled(bool enabled)
{
    if (m_resumeEnabled == enabled) return;
    m_resumeEnabled = enabled;
    QSettings settings;
    settings.setValue(resumeEnabledKey, enabled);
    if (!enabled) {
        settings.remove(resumeProfileKey);
        m_resumeCandidate.clear();
        m_preparedResume = {};
    } else if (!m_activeProfileId.isEmpty() && !resumeWindows(m_activeProfileId).isEmpty()) {
        settings.setValue(resumeProfileKey, m_activeProfileId);
    } else {
        settings.remove(resumeProfileKey);
    }
    Q_EMIT resumeChanged();
}

QJsonArray LayoutProfiles::resumeWindows(const QString &id) const
{
    const int index = profileIndex(m_profiles, id);
    if (id.isEmpty() || index < 0) return {};
    const auto windows = m_profiles.at(index).toObject().value("windows").toArray();
    if (windows.isEmpty() || windows.size() > 128 || !validSnapshot(windows)) return {};
    QJsonArray geometry;
    for (const auto &value : windows) {
        const auto window = value.toObject();
        QJsonObject entry;
        // Only the existing window identity and rectangle are sent to KWin.
        for (const auto *key : {"id", "app", "title", "tag"}) entry.insert(key, window.value(key).toString());
        const auto frame = window.value("geometry").toObject();
        const auto size = window.value("workSize").toObject();
        const auto output = window.value("output").toObject();
        entry.insert("geometry", QJsonObject{{"x", frame.value("x")}, {"y", frame.value("y")},
            {"width", frame.value("width")}, {"height", frame.value("height")}});
        entry.insert("workSize", QJsonObject{{"width", size.value("width")}, {"height", size.value("height")}});
        entry.insert("output", QJsonObject{{"name", output.value("name").toString()},
            {"serial", output.value("serial").toString()}, {"model", output.value("model").toString()}});
        entry.insert("maximize", qBound(0, window.value("maximize").toInt(), 3));
        entry.insert("fullscreen", window.value("fullscreen").toBool());
        geometry.append(entry);
    }
    return geometry;
}

QVariantMap LayoutProfiles::resumeSuggestion() const
{
    if (!m_resumeEnabled || m_resumeCandidate.isEmpty()) return {};
    const auto windows = resumeWindows(m_resumeCandidate);
    if (windows.isEmpty()) return {};
    const auto profile = m_profiles.at(profileIndex(m_profiles, m_resumeCandidate)).toObject();
    return {{"id", m_resumeCandidate}, {"name", profile.value("name").toString()}, {"windows", windows.size()}};
}

void LayoutProfiles::dismissResumeSuggestion()
{
    if (m_resumeCandidate.isEmpty()) return;
    m_resumeCandidate.clear();
    m_preparedResume = {};
    Q_EMIT resumeChanged();
}

void LayoutProfiles::cancelResumePreview()
{
    m_resumePreviewCanceled = true;
    m_preparedResume = {};
}

void LayoutProfiles::rememberResumeProfile()
{
    if (!m_resumeEnabled) return;
    QSettings settings;
    if (m_activeProfileId.isEmpty() || resumeWindows(m_activeProfileId).isEmpty()) settings.remove(resumeProfileKey);
    else settings.setValue(resumeProfileKey, m_activeProfileId);
    dismissResumeSuggestion();
}

bool LayoutProfiles::previewResume(const QString &id)
{
    if (busy() || !available() || !m_resumeEnabled || id.isEmpty() || id != m_resumeCandidate || !loadProfiles()) return false;
    const auto windows = resumeWindows(id);
    if (windows.isEmpty()) {
        setStatus(tr("Oturuma devam etmek için geçerli bir profil bulunamadı."));
        return false;
    }
    m_preparedResume = {};
    m_resumePreviewCanceled = false;
    const auto profile = m_profiles.at(profileIndex(m_profiles, id)).toObject();
    return start(QStringLiteral("preview-resume"), id, profile.value("name").toString(), windows);
}

bool LayoutProfiles::applyPreviewedResume(const QString &id)
{
    if (busy() || !available() || !m_resumeEnabled || id.isEmpty() || id != m_resumeCandidate || !loadProfiles()) return false;
    if (id != m_preparedResume.id || m_preparedResume.deadline.hasExpired() || m_preparedResume.plan.isEmpty()
        || resumeWindows(id) != m_preparedResume.windows) {
        m_preparedResume = {};
        setStatus(tr("Devam önizlemesi artık geçerli değil. Yeniden önizle."));
        return false;
    }
    const auto profile = m_profiles.at(profileIndex(m_profiles, id)).toObject();
    const bool started = start(QStringLiteral("apply-resume"), id, profile.value("name").toString(), m_preparedResume.windows,
                               {{"resumePlan", m_preparedResume.plan}});
    if (started) m_preparedResume = {};
    return started;
}

void LayoutProfiles::clearTilePreview()
{
    m_tileRequest = {};
    m_tilePlan = {};
    if (!m_tilePreview.isEmpty()) {
        m_tilePreview.clear();
        Q_EMIT tilePreviewChanged();
    }
}

void LayoutProfiles::replaceTileUndo(const QJsonObject &undo)
{
    const bool hadUndo = canUndoTile();
    m_tileUndo = undo;
    if (hadUndo != canUndoTile()) Q_EMIT tileUndoChanged();
}

bool LayoutProfiles::previewTile(const QStringList &ids, const QString &preset, const QString &output, int gap)
{
    if (busy() || !available() || m_showingDesktop) return false;
    const QMap<QString, int> counts{{"halves", 2}, {"stacked", 2}, {"wide", 2}, {"thirds", 3}, {"main", 3}, {"grid", 4}};
    const QSet<QString> unique(ids.cbegin(), ids.cend());
    if (ids.size() < 2 || ids.size() > 4 || unique.size() != ids.size() || counts.value(preset) != ids.size()
        || std::any_of(ids.cbegin(), ids.cend(), [](const QString &id) { return id.isEmpty() || id.size() > 160; })
        || output.isEmpty() || output.size() > 80 || gap < 0 || gap > 32) {
        setWindowStatus(tr("Geçerli bir ekran, düzen ve 2–4 farklı açık pencere seç."));
        return false;
    }
    clearTilePreview();
    m_tilePreviewCanceled = false;
    const QJsonObject request{{"ids", QJsonArray::fromStringList(ids)}, {"preset", preset}, {"output", output}, {"gap", gap}};
    if (!start(QStringLiteral("preview-tile"), {}, {}, {}, {{"tileRequest", request}})) return false;
    m_tileRequest = request;
    return true;
}

bool LayoutProfiles::applyPreviewedTile(const QString &token)
{
    if (busy() || !available() || m_showingDesktop) return false;
    if (token.isEmpty() || token != m_tilePreview.value("token").toString() || m_tileDeadline.hasExpired() || m_tilePlan.isEmpty()) {
        clearTilePreview();
        setWindowStatus(tr("Döşeme önizlemesi artık geçerli değil. Yeniden önizle."));
        return false;
    }
    const bool started = start(QStringLiteral("apply-tile"), {}, {}, {}, {{"tileRequest", m_tileRequest}, {"tilePlan", m_tilePlan}});
    if (started) clearTilePreview();
    return started;
}

void LayoutProfiles::cancelTilePreview()
{
    m_tilePreviewCanceled = true;
    clearTilePreview();
}

bool LayoutProfiles::undoLastTile()
{
    if (busy() || !available() || m_showingDesktop || !canUndoTile()) return false;
    if (!start(QStringLiteral("undo-tile"), {}, {}, {}, {{"tileUndo", m_tileUndo}})) return false;
    replaceTileUndo({});
    return true;
}

QVariantMap LayoutProfiles::previewImport(const QUrl &source)
{
    m_stagedImport = {};
    m_importToken.clear();
    QFile file(source.toLocalFile());
    constexpr int maxBytes = 256 * 1024;
    QJsonParseError error;
    if (busy() || !source.isLocalFile() || !QFileInfo(file.fileName()).isFile()
        || !file.open(QIODevice::ReadOnly) || file.size() > maxBytes) {
        setStatus(tr("İçe aktarma için geçerli, en fazla 256 KB bir JSON dosyası seç."));
        return {};
    }
    const auto bytes = file.read(maxBytes + 1);
    const auto doc = QJsonDocument::fromJson(bytes, &error);
    const auto root = doc.object();
    const auto profiles = root.value("profiles").toArray();
    if (bytes.size() > maxBytes || error.error != QJsonParseError::NoError
        || !hasOnlyKeys(root, {"version", "profiles"}) || !boundedInteger(root.value("version"), 1, 1)
        || profiles.size() != 1 || !portableLayout(profiles.first().toObject())) {
        setStatus(tr("Bu dosya geçerli bir taşınabilir Prizma profili değil."));
        return {};
    }
    m_stagedImport = profiles.first().toObject();
    m_importToken = identifier();
    const auto windows = m_stagedImport.value("windows").toArray();
    QSet<QString> outputs;
    for (const auto &window : windows) {
        outputs.insert(window.toObject().value("output").toObject().value("name").toString());
    }
    return {{"token", m_importToken}, {"name", m_stagedImport.value("name").toString()},
            {"windows", windows.size()}, {"monitors", outputs.size()},
            {"appearance", m_stagedImport.value("appearance").toObject().toVariantMap()}};
}

void LayoutProfiles::cancelImport(const QString &token)
{
    if (!token.isEmpty() && token == m_importToken) {
        m_importToken.clear();
        m_stagedImport = {};
    }
}

bool LayoutProfiles::confirmImport(const QString &token)
{
    if (busy() || token.isEmpty() || token != m_importToken || m_stagedImport.isEmpty()) {
        return false;
    }
    if (!QDir().mkpath(QFileInfo(m_path).absolutePath())) {
        setStatus(tr("Profil klasörü oluşturulamadı."));
        return false;
    }
    const auto lockPath = m_path + QStringLiteral(".lock");
    if (!LayoutProfileStore::safeLockPath(lockPath)) {
        setStatus(tr("Profil kilit dosyası geçersiz; değiştirilmedi."));
        return false;
    }
    QLockFile lock(lockPath);
    if (!lock.tryLock()) {
        setStatus(tr("Profil dosyası kullanımda. Tekrar dene."));
        return false;
    }
    QJsonArray latest;
    const auto error = readProfiles(m_path, latest);
    if (!error.isEmpty()) {
        setStatus(error);
        return false;
    }
    QString id;
    do {
        id = identifier();
    } while (profileIndex(latest, id) >= 0);
    const auto name = m_stagedImport.value("name").toString();
    auto candidate = name;
    QSet<QString> taken;
    for (const auto &existing : latest) {
        taken.insert(existing.toObject().value("name").toString().toCaseFolded());
    }
    for (int i = 2; taken.contains(candidate.toCaseFolded()); ++i) {
        const auto suffix = QStringLiteral(" (%1)").arg(i);
        candidate = name.left(48 - suffix.size()) + suffix;
    }
    auto profile = m_stagedImport;
    profile.insert("id", id);
    profile.insert("name", candidate);
    latest.append(profile);
    if (const auto error = writeProfiles(m_path, latest); !error.isEmpty()) {
        setStatus(error);
        return false;
    }
    cancelImport(token);
    replaceProfiles(latest);
    setStatus(tr("%1 içe aktarıldı; uygulanmadı.").arg(candidate));
    return true;
}

bool LayoutProfiles::exportProfile(const QString &id, const QUrl &destination, const QVariantMap &appearance)
{
    if (!destination.isLocalFile() || !loadProfiles()) {
        return false;
    }
    const int index = profileIndex(m_profiles, id);
    const auto path = destination.toLocalFile();
    const QFileInfo destinationInfo(path), storeInfo(m_path);
    const auto canonicalDestination = destinationInfo.canonicalFilePath();
    if (index < 0 || destinationInfo.absoluteFilePath() == storeInfo.absoluteFilePath()
        || (!canonicalDestination.isEmpty() && canonicalDestination == storeInfo.canonicalFilePath())) {
        setStatus(tr("Profil için başka bir dışa aktarma dosyası seç."));
        return false;
    }
    const auto source = m_profiles.at(index).toObject();
    QJsonArray windows;
    for (const auto &value : source.value("windows").toArray()) {
        QJsonObject clean;
        const auto original = value.toObject();
        for (const auto *key : {"app", "desktopId", "maximize", "fullscreen"}) {
            if (original.contains(key)) {
                clean.insert(key, original.value(key));
            }
        }
        for (const auto *key : {"absolute", "workSize", "geometry"}) {
            if (original.contains(key)) {
                clean.insert(key, roundPortableRectangle(original.value(key)));
            }
        }
        clean.insert("output", QJsonObject{{"name", original.value("output").toObject().value("name")}});
        windows.append(clean);
    }
    QJsonObject appearanceExport;
    const auto values = QJsonObject::fromVariantMap(appearance);
    for (const auto *key : {"preset", "cornerRoundness", "glassTransparency", "shadowStrength", "glowStrength",
                            "rimThickness", "rimTransparency", "rimColor", "blurBehind", "widgetSpacing"}) {
        const auto value = values.value(key);
        if (portableAppearanceValue(QLatin1String(key), value))
            appearanceExport.insert(key, value);
    }
    QJsonObject profile{{"id", identifier()}, {"name", source.value("name")}, {"windows", windows}};
    if (!appearanceExport.isEmpty()) {
        profile.insert("appearance", appearanceExport);
    }
    const bool ok = portableLayout(profile) && LayoutProfileStore::write(path, QJsonArray{profile},
        LayoutProfileStore::WriteMode::ExplicitExport) == LayoutProfileStore::Error::None;
    setStatus(ok ? tr("Pencere düzeni dışa aktarıldı.") : tr("Profil dışa aktarılamadı."));
    return ok;
}

QString LayoutProfiles::previewBrowser(const QString &id)
{
    if (busy() || m_browserProbeRunning || !loadProfiles())
        return {};
    const int index = profileIndex(m_profiles, id);
    if (index < 0)
        return {};
    const auto windows = m_profiles.at(index).toObject().value("windows").toArray();
    if (!validSnapshot(windows))
        return {};
    const auto token = identifier();
    m_browserPreview = {token, id, windows, {}, QDeadlineTimer(0)};
    m_browserProbeRunning = true;
    auto *watcher = new QFutureWatcher<BrowserRestorePlan>(this);
    connect(watcher, &QFutureWatcher<BrowserRestorePlan>::finished, this, [this, watcher, token] {
        m_browserProbeRunning = false;
        const auto result = watcher->result();
        watcher->deleteLater();
        if (m_browserPreview.token != token)
            return;
        m_browserPreview.plan = result;
        m_browserPreview.deadline = QDeadlineTimer(45000);
        Q_EMIT browserPreviewReady(token, result.rows);
    });
    watcher->setFuture(QtConcurrent::run(probeBrowserRestorePlan, windows));
    return token;
}

void LayoutProfiles::cancelBrowserPreview(const QString &token)
{
    if (m_browserPreview.token == token)
        m_browserPreview = {};
}

bool LayoutProfiles::applyBrowserSelection(const QString &token, const QVariantList &selection)
{
    if (token.isEmpty() || token != m_browserPreview.token || m_browserProbeRunning || busy())
        return false;
    if (m_browserPreview.deadline.hasExpired() || !loadProfiles()) {
        setStatus(tr("Sekme önizlemesi güncel değil; yeniden aç."));
        return false;
    }
    if (selectedBrowserRestoreWindows(m_browserPreview.plan, selection).isEmpty())
        return false;
    m_browserProbeRunning = true;
    auto *watcher = new QFutureWatcher<BrowserRestorePlan>(this);
    connect(watcher, &QFutureWatcher<BrowserRestorePlan>::finished, this, [this, watcher, token, selection] {
        m_browserProbeRunning = false;
        const auto refreshed = watcher->result();
        watcher->deleteLater();
        if (m_browserPreview.token != token)
            return;
        const auto preview = std::exchange(m_browserPreview, {});
        const int index = loadProfiles() ? profileIndex(m_profiles, preview.profile) : -1;
        if (index < 0 || m_profiles.at(index).toObject().value("windows").toArray() != preview.windows) {
            setStatus(tr("Profil değişti; sekme önizlemesini yeniden aç."));
            Q_EMIT browserPreviewApplied(token, false);
            return;
        }
        const auto windows = selectedBrowserRestoreWindows(preview.plan, selection, &refreshed);
        if (windows.isEmpty()) {
            setStatus(tr("Sekme açılmadı: seçilenler zaten açık veya artık doğrulanamıyor."));
            Q_EMIT browserPreviewApplied(token, false);
            return;
        }
        int started = 0;
        for (const auto &window : windows)
            started += launchWorkspaceWindow(window.toObject()).value("started").toBool();
        setStatus(started == windows.size() ? tr("Seçili ve uygun sekmeler tarayıcıya gönderildi.")
            : started ? tr("Bazı seçili sekmeler tarayıcıya gönderilemedi.") : tr("Seçili sekmeler açılamadı."));
        Q_EMIT browserPreviewApplied(token, started > 0);
    });
    watcher->setFuture(QtConcurrent::run(probeBrowserRestorePlan, m_browserPreview.windows));
    return true;
}

QVariantList LayoutProfiles::projectBrowserUrls() const
{
    QVariantList urls;
    const auto project = m_projectContext.value("path").toString();
    const auto linkedProject = m_projectSuggestion.value("path").toString();
    if (project.isEmpty() || linkedProject != project || m_projectContext.value("variants").toList().size() != 1) {
        return urls;
    }
    const int index = profileIndex(m_profiles, m_projectSuggestion.value("id").toString());
    if (index < 0) {
        return urls;
    }
    QSet<QString> seen;
    for (const auto &window : m_profiles.at(index).toObject().value("windows").toArray()) {
        const auto content = window.toObject().value("content").toObject();
        const auto kind = content.value("kind").toString();
        if (kind != u"chrome" && kind != u"chromium" && kind != u"firefox") {
            continue;
        }
        for (const auto &item : content.value("items").toArray()) {
            const auto raw = item.toString();
            const QUrl url(raw, QUrl::StrictMode);
            if (!url.isValid() || url.host().isEmpty() || !url.userInfo().isEmpty()
                || (url.scheme() != u"http" && url.scheme() != u"https") || seen.contains(raw)) {
                continue;
            }
            urls.append(raw);
            seen.insert(raw);
            if (urls.size() >= 512) {
                return urls;
            }
        }
    }
    return urls;
}

QStringList LayoutProfiles::savedOutputs(const QString &id) const
{
    QStringList outputs;
    const int index = profileIndex(m_profiles, id);
    if (index < 0) {
        return outputs;
    }
    for (const auto &window : m_profiles.at(index).toObject().value("windows").toArray()) {
        const auto output = window.toObject().value("output").toObject().value("name").toString();
        if (!output.isEmpty() && !outputs.contains(output)) {
            outputs.append(output);
        }
    }
    return outputs;
}

bool LayoutProfiles::previewMappedGeometry(const QString &id, const QVariantMap &mapping)
{
    if (busy() || !available() || !loadProfiles()) {
        return false;
    }
    m_mappedReview.cancel();
    const auto outputs = savedOutputs(id);
    if (outputs.isEmpty() || outputs.size() > 16 || outputs.size() != mapping.size()) {
        setStatus(tr("Her kayıtlı monitör için bir bağlı monitör seç."));
        return false;
    }
    const auto mapped = QJsonObject::fromVariantMap(mapping);
    for (const auto &source : outputs) {
        const auto target = mapped.value(source).toString();
        if (target.isEmpty() || target.size() > 80) {
            setStatus(tr("Her kayıtlı monitör için bir bağlı monitör seç."));
            return false;
        }
    }
    const int index = profileIndex(m_profiles, id);
    const auto windows = m_profiles.at(index).toObject().value("windows").toArray();
    if (windows.isEmpty() || windows.size() > 128 || !validSnapshot(windows)) {
        return false;
    }
    m_mappedReview.begin();
    const bool started = start(QStringLiteral("preview-mapping"), id, tr("Monitör eşleştirme önizlemesi"), windows, {{"mapping", mapped}});
    if (!started) m_mappedReview.cancel();
    return started;
}

bool LayoutProfiles::applyMappedGeometry(const QString &id)
{
    if (busy() || !available()) return false;
    const int index = loadProfiles() ? profileIndex(m_profiles, id) : -1;
    const auto current = index < 0 ? QJsonArray{} : m_profiles.at(index).toObject().value("windows").toArray();
    if (!m_mappedReview.prepared.validFor(id, current)) {
        m_mappedReview.cancel();
        setStatus(tr("Monitör eşleştirme önizlemesi artık geçerli değil. Yeniden önizle."));
        return false;
    }
    const auto reviewed = std::exchange(m_mappedReview.prepared, {});
    return start(QStringLiteral("apply-mapping"), id, tr("Eşlenen pencere düzeni"), reviewed.windows,
                 {{"mapping", reviewed.mapping}, {"mappedPlan", reviewed.plan}});
}

bool LayoutProfiles::applyAdaptedGeometry(const QString &id)
{
    return applyProfile(id, QStringLiteral("geometry-only"), {}, true);
}

bool LayoutProfiles::applyAdapted(const QString &id)
{
    return applyProfile(id, QStringLiteral("restore"), {}, true);
}

bool LayoutProfiles::applyGeometry(const QString &id)
{
    return applyProfile(id, QStringLiteral("geometry-only"));
}

bool LayoutProfiles::previewReport()
{
    if (busy() || !available() || m_reportSource.isEmpty() || !validSnapshot(m_reportSource)) {
        return false;
    }
    return start(QStringLiteral("preview"), {}, tr("Rapor önizlemesi"), m_reportSource);
}

bool LayoutProfiles::retryWindow(int row)
{
    if (busy() || !available() || row < 0 || row >= m_reportRetry.size()) {
        return false;
    }
    const auto target = m_reportRetry.at(row).toObject();
    const QJsonArray windows{target};
    if (target.value("id").toString().isEmpty() || !validSnapshot(windows)) {
        return false;
    }
    return start(QStringLiteral("retry"), {}, tr("Pencereyi yeniden dene"), windows, {{"retryRow", row}});
}

bool LayoutProfiles::undo()
{
    if (busy() || !available() || !canUndo()) {
        return false;
    }
    return start(QStringLiteral("undo"), {}, tr("Geri al"), m_undoWindows);
}

QVariantList LayoutProfiles::compareVersion(const QString &id, const QString &version) const
{
    const int index = profileIndex(m_profiles, id);
    if (index < 0 || version.isEmpty())
        return {};
    const auto profile = m_profiles.at(index).toObject();
    const auto earlier = revisionWindows(profile, version);
    if (earlier.isEmpty())
        return {};
    return compareWorkspaceVersions(earlier, profile.value("windows").toArray());
}

bool LayoutProfiles::previewVersion(const QString &id, const QString &version)
{
    return !version.isEmpty() && applyProfile(id, QStringLiteral("preview"), version);
}

bool LayoutProfiles::applyPreviewedProfile(const QString &id, const QString &version)
{
    if (id.isEmpty() || id != m_preparedPreview.id || version != m_preparedPreview.version || m_preparedPreview.plan.isEmpty()) {
        setStatus(tr("Önizleme artık geçerli değil. Yeniden önizle."));
        return false;
    }
    return applyProfile(id, QStringLiteral("restore"), version, false, true);
}

bool LayoutProfiles::applyProfile(const QString &id, const QString &action, const QString &version, bool adapt, bool guarded)
{
    if (busy() || !available() || !loadProfiles()) {
        return false;
    }
    const int index = profileIndex(m_profiles, id);
    if (index < 0) {
        setStatus(tr("Profil bulunamadı."));
        return false;
    }
    const auto profile = m_profiles.at(index).toObject();
    auto windows = revisionWindows(profile, version);
    if (!version.isEmpty() && windows.isEmpty()) {
        setStatus(tr("Bu profil sürümü artık yok. Geçmişi yeniden aç."));
        return false;
    }
    if (windows.isEmpty() || !validSnapshot(windows)) {
        setStatus(tr("Bu profilin pencere kayıtları geçersiz."));
        return false;
    }
    if (action == u"browser-only") {
        QJsonArray browserWindows;
        for (const auto &window : windows) {
            const auto content = window.toObject().value("content").toObject();
            const auto kind = content.value("kind").toString();
            if ((kind == u"chrome" || kind == u"chromium" || kind == u"firefox")
                && !content.value("items").toArray().isEmpty()) {
                browserWindows.append(window);
            }
        }
        if (browserWindows.isEmpty()) {
            setStatus(tr("Profilde kaydedilmiş tarayıcı oturumu yok."));
            return false;
        }
        windows = browserWindows;
    }
    QJsonObject options{{"adapt", adapt}};
    if (guarded) {
        if (windows != m_preparedPreview.windows) {
            m_preparedPreview = {};
            setStatus(tr("Profil değişti. Pencereler değiştirilmedi; yeniden önizle."));
            return false;
        }
        options.insert("previewPlan", m_preparedPreview.plan);
    } else if (action == u"preview") {
        m_preparedPreview = {};
        options.insert("previewVersion", version);
    }
    const bool started = start(action, id, profile.value("name").toString(), windows, options);
    if (started && guarded)
        m_preparedPreview = {};
    return started;
}

bool LayoutProfiles::bindProject(const QString &id, const QString &path)
{
    return changeProjectLink(id, path, true);
}

bool LayoutProfiles::unbindProject(const QString &id, const QString &path)
{
    return changeProjectLink(id, path, false);
}

bool LayoutProfiles::changeProjectLink(const QString &id, const QString &path, bool bind)
{
    if (busy() || !loadProfiles()) {
        return false;
    }
    const auto directory = bind ? projectDirectory(path) : path;
    if (directory.isEmpty()) {
        setStatus(tr("Mevcut bir proje klasörü seç."));
        return false;
    }
    if (profileIndex(m_profiles, id) < 0) {
        setStatus(tr("Profil bulunamadı."));
        return false;
    }
    const auto lockPath = m_path + QStringLiteral(".lock");
    if (!LayoutProfileStore::safeLockPath(lockPath)) {
        setStatus(tr("Profil kilit dosyası geçersiz; değiştirilmedi."));
        return false;
    }
    QLockFile lock(lockPath);
    if (!lock.tryLock()) {
        setStatus(tr("Profil dosyası kullanımda. Tekrar dene."));
        return false;
    }
    QJsonArray latest;
    const auto error = readProfiles(m_path, latest);
    if (!error.isEmpty()) {
        setStatus(error);
        return false;
    }
    if (profileIndex(latest, id) < 0) {
        setStatus(tr("Profil bulunamadı."));
        return false;
    }

    const auto selectedMode = latest.at(profileIndex(latest, id)).toObject().value("mode").toString();
    for (int i = 0; i < latest.size(); ++i) {
        auto profile = latest.at(i).toObject();
        const bool selected = profile.value("id").toString() == id;
        if (!selected && (!bind || profile.value("mode").toString().compare(selectedMode, Qt::CaseInsensitive) != 0)) {
            continue;
        }
        const auto previous = profile.value("projects").toArray();
        QJsonArray projects;
        for (const auto &entry : previous) {
            if (entry.toString() != directory) {
                projects.append(entry);
            }
        }
        if (bind && selected) {
            projects.append(directory);
        }
        if (projects != previous) {
            profile.insert("projects", projects);
            latest.replace(i, profile);
        }
    }
    if (const auto error = writeProfiles(m_path, latest); !error.isEmpty()) {
        setStatus(error);
        return false;
    }
    replaceProfiles(latest);
    setStatus(bind ? tr("%1 profili projeye bağlandı.").arg(latest.at(profileIndex(latest, id)).toObject().value("name").toString())
                   : tr("Proje bağlantısı kaldırıldı."));
    return true;
}

void LayoutProfiles::setPromptActivities(const QVariantList &activities)
{
    const auto now = QDateTime::currentMSecsSinceEpoch();
    qint64 newest = now - promptFreshness;
    QString project;
    for (const auto &entry : activities) {
        const auto activity = entry.toMap();
        const auto updated = activity.value("updated").toLongLong();
        if (!activity.value("active").toBool() || updated <= newest || updated > now) {
            continue;
        }
        const auto path = projectDirectory(activity.value("cwd").toString());
        if (!path.isEmpty()) {
            project = path;
            newest = updated;
        }
    }
    m_promptProject = project;
    if (project.isEmpty()) {
        m_promptExpiry.stop();
    } else {
        m_promptExpiry.start(int(newest + promptFreshness - now));
    }
    updateProject();
}

void LayoutProfiles::setRememberScreens(bool enabled)
{
    if (enabled == rememberScreens()) return;
    m_memory.setEnabled(enabled);
    Q_EMIT rememberScreensChanged();
}

QString LayoutProfiles::applicationScreen(const QString &token, const QString &app, const QString &closedOn)
{
    if (!rememberScreens() || token.isEmpty() || token != m_projectToken || !calledFromDBus()
        || message().service() != m_kwinOwner || app.isEmpty() || app.size() > 512) return {};
    if (!closedOn.isEmpty()) {
        m_memory.save(app, closedOn);
        return {};
    }
    if (busy() && !windowOperation(m_action)) return {};
    const auto saved = m_memory.lookup(app);
    return QJsonDocument::fromJson(saved.toUtf8()).isObject() ? saved : QString();
}

void LayoutProfiles::startProjectObserver()
{
    if (!available()) {
        return;
    }
    const auto runtime = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    const auto path = QDir(runtime.isEmpty() ? QDir::tempPath() : runtime).filePath(QStringLiteral("prizma-projects-XXXXXX.js"));
    auto script = std::make_unique<QTemporaryFile>(path);
    const auto bus = QDBusConnection::sessionBus();
    const auto token = identifier();
    const QJsonDocument request(QJsonObject{{"token", token}, {"service", bus.baseService()}});
    const auto bytes = QByteArray("const request = ") + request.toJson(QJsonDocument::Compact) + ";\n" + projectObserver;
    if (!script->open() || script->write(bytes) != bytes.size() || !script->flush()) {
        return;
    }
    script->close();
    m_projectScript = std::move(script);
    m_projectToken = token;
    auto load = QDBusMessage::createMethodCall(m_kwinOwner, scriptPath, scriptInterface, QStringLiteral("loadScript"));
    load << m_projectScript->fileName() << (QStringLiteral("prizma-projects-") + token);
    auto *pending = new QDBusPendingCallWatcher(bus.asyncCall(load, 2000), this);
    connect(pending, &QDBusPendingCallWatcher::finished, this, [this, bus, token](QDBusPendingCallWatcher *call) {
        const QDBusPendingReply<int> reply = *call;
        call->deleteLater();
        if (m_projectToken != token) {
            return;
        }
        if (reply.isError() || reply.value() < 0) {
            stopProjectObserver();
            return;
        }
        const auto path = QStringLiteral("/Scripting/Script") + QString::number(reply.value());
        auto run = QDBusMessage::createMethodCall(m_kwinOwner, path, QStringLiteral("org.kde.kwin.Script"), QStringLiteral("run"));
        auto *starting = new QDBusPendingCallWatcher(bus.asyncCall(run, 2400), this);
        connect(starting, &QDBusPendingCallWatcher::finished, this, [this, token](QDBusPendingCallWatcher *call) {
            const QDBusPendingReply<> reply = *call;
            call->deleteLater();
            if (m_projectToken == token && reply.isError()) {
                stopProjectObserver();
            }
        });
    });
}

void LayoutProfiles::stopProjectObserver()
{
    if (!m_projectToken.isEmpty()) {
        auto unload = QDBusMessage::createMethodCall(m_kwinOwner, scriptPath, scriptInterface, QStringLiteral("unloadScript"));
        unload << (QStringLiteral("prizma-projects-") + m_projectToken);
        QDBusConnection::sessionBus().asyncCall(unload, 1500);
        m_projectToken.clear();
        m_projectScript.reset();
    }
    setCoveredOutputs({});
    m_dockOutputs.clear();
    Q_EMIT dockOutputsChanged();
    setPointerZone({});
    setFullscreen({}, {});
    if (!m_projectWindow.isEmpty() || !m_foregroundProject.isEmpty()) {
        m_projectWindow = {};
        m_foregroundProject.clear();
        updateProject();
    }
}

void LayoutProfiles::setShowingDesktop(bool showing)
{
    if (showing == m_showingDesktop)
        return;
    m_showingDesktop = showing;
    Q_EMIT coveredOutputsChanged();
    Q_EMIT dockOutputsChanged();
    Q_EMIT fullscreenChanged();
}

void LayoutProfiles::setCoveredOutputs(const QStringList &outputs)
{
    if (outputs != m_coveredOutputs) {
        m_coveredOutputs = outputs;
        Q_EMIT coveredOutputsChanged();
    }
}

void LayoutProfiles::setFullscreen(const QStringList &outputs, const QString &app)
{
    if (outputs != m_fullscreenOutputs || app != m_fullscreenApp) {
        m_fullscreenOutputs = outputs;
        m_fullscreenApp = app;
        Q_EMIT fullscreenChanged();
    }
}

void LayoutProfiles::taskListChanged(const QString &token)
{
    if (!m_projectToken.isEmpty() && token == m_projectToken && calledFromDBus() && message().service() == m_kwinOwner)
        m_taskRefresh.start(60);
}

void LayoutProfiles::fullscreenWindows(const QString &token, const QString &json)
{
    if (m_projectToken.isEmpty() || token != m_projectToken || !calledFromDBus() || message().service() != m_kwinOwner)
        return;
    const auto state = QJsonDocument::fromJson(json.toUtf8()).object();
    setFullscreen(state.value("outputs").toVariant().toStringList(), state.value("app").toString());
}

void LayoutProfiles::setPointerZone(const QString &zone, const QVariantMap &snapshot)
{
    const bool zoneChanged = zone != m_pointerZone;
    const bool snapshotChanged = snapshot != m_pointerSnapshot;
    m_pointerZone = zone;
    m_pointerSnapshot = snapshot;
    if (snapshotChanged)
        Q_EMIT pointerSnapshotChanged();
    if (zoneChanged)
        Q_EMIT pointerZoneChanged();
}

void LayoutProfiles::pointerMoved(const QString &token, const QString &wire)
{
    if (m_projectToken.isEmpty() || token != m_projectToken || !calledFromDBus() || message().service() != m_kwinOwner
        || wire.size() > 1024)
        return;
    // An older observer may still deliver a zone during an update. Do not
    // pretend it contains an exact coordinate.
    if (!wire.startsWith(u'{')) {
        if (wire == u"away" || wire.startsWith(u"notch:") || wire.startsWith(u"page:"))
            setPointerZone(wire);
        return;
    }
    const auto row = QJsonDocument::fromJson(wire.toUtf8()).object();
    const auto zone = row.value("zone").toString();
    if (zone == u"away") {
        setPointerZone(zone);
        return;
    }
    const auto output = row.value("output").toString();
    const auto xValue = row.value("x"), yValue = row.value("y");
    const auto x = xValue.toDouble(-1), y = yValue.toDouble(-1);
    if (output.isEmpty() || output.size() > 128
        || (zone != QStringLiteral("notch:") + output && zone != QStringLiteral("page:") + output)
        || !xValue.isDouble() || !yValue.isDouble() || !std::isfinite(x) || !std::isfinite(y)
        || x < 0 || x > 1 || y < 0 || y > 1)
        return;
    setPointerZone(zone, {{QStringLiteral("output"), output}, {QStringLiteral("x"), x}, {QStringLiteral("y"), y}});
}

void LayoutProfiles::windowsUnderRail(const QString &token, const QString &json)
{
    if (m_projectToken.isEmpty() || token != m_projectToken || !calledFromDBus() || message().service() != m_kwinOwner)
        return;
    setCoveredOutputs(QJsonDocument::fromJson(json.toUtf8()).toVariant().toStringList());
}

void LayoutProfiles::windowsOverDock(const QString &token, const QString &json)
{
    if (m_projectToken.isEmpty() || token != m_projectToken || !calledFromDBus() || message().service() != m_kwinOwner)
        return;
    m_dockOutputs = QJsonDocument::fromJson(json.toUtf8()).toVariant().toStringList();
    Q_EMIT dockOutputsChanged();
}

void LayoutProfiles::activeProjectWindow(const QString &token, const QString &json)
{
    if (m_projectToken.isEmpty() || token != m_projectToken || !calledFromDBus() || message().service() != m_kwinOwner) {
        return;
    }
    const auto window = QJsonDocument::fromJson(json.toUtf8()).object();
    auto details = window;
    const auto output = details.take("maxOutput").toString();
    if (output != m_maximizedOutput) { m_maximizedOutput = output; Q_EMIT maximizedOutputChanged(); }
    if (details == m_projectWindow || window.value("app").toString() == u"prizma-preview") {
        return;
    }
    m_projectWindow = details;
    m_foregroundProject.clear();
    updateProject();
    resolveProjectWindow();
}

void LayoutProfiles::resolveProjectWindow()
{
    if (m_resolvingProject || !projectApp(m_projectWindow.value("app").toString())) {
        return;
    }
    m_resolvingProject = true;
    const auto window = m_projectWindow;
    auto *watcher = new QFutureWatcher<QString>(this);
    connect(watcher, &QFutureWatcher<QString>::finished, this, [this, watcher, window] {
        m_resolvingProject = false;
        if (m_projectWindow == window) {
            m_foregroundProject = watcher->result();
            updateProject();
        } else {
            resolveProjectWindow();
        }
        watcher->deleteLater();
    });
    watcher->setFuture(QtConcurrent::run(resolveWindowDirectory, window));
}

void LayoutProfiles::updateProject()
{
    QString current = m_foregroundProject;
    if (current.isEmpty() && projectApp(m_projectWindow.value("app").toString())) {
        const auto title = m_projectWindow.value("title").toString();
        QSet<QString> candidates;
        for (const auto &entry : m_profiles) {
            const auto links = entry.toObject().value("projects").toArray();
            for (const auto &link : links) {
                const auto path = link.toString();
                if (titleNamesProject(title, QFileInfo(path).fileName()) && QFileInfo(path).isDir()) {
                    candidates.insert(path);
                }
            }
        }
        if (candidates.size() == 1) {
            current = *candidates.cbegin();
        }
    }
    // An assistant's window has no folder of its own: the project of its latest session is what is worked on.
    static const QRegularExpression assistants(QStringLiteral("^(?:com\\.t3tools\\.T3Code|t3code|com\\.anthropic\\.Claude|app\\.openai\\.codex|codex)$"),
        QRegularExpression::CaseInsensitiveOption);
    m_projectInFront = !current.isEmpty() || assistants.match(m_projectWindow.value("app").toString()).hasMatch();
    if (current.isEmpty()) {
        current = m_promptProject;
    }

    QVariantMap context;
    QVariantMap suggestion;
    if (!current.isEmpty()) {
        QString matched;
        QVariantList variants;
        for (const auto &entry : m_profiles) {
            const auto profile = entry.toObject();
            const auto links = profile.value("projects").toArray();
            for (const auto &link : links) {
                const auto path = link.toString();
                if (path.size() < matched.size() || !(current == path || current.startsWith(path + u'/'))) {
                    continue;
                }
                if (path.size() > matched.size()) {
                    matched = path;
                    variants.clear();
                }
                variants.append(QVariantMap{{"path", path}, {"project", QFileInfo(path).fileName()},
                    {"id", profile.value("id").toString()}, {"name", profile.value("name").toString()},
                    {"mode", profile.value("mode").toString()}});
            }
        }
        const auto root = matched.isEmpty() ? repositoryRoot(current) : matched;
        const auto directory = root.isEmpty() ? current : root;
        context = {{"path", directory}, {"name", QFileInfo(directory).fileName()}, {"variants", variants}};
        if (variants.size() == 1) {
            suggestion = variants.first().toMap();
        }
    }
    if (context != m_projectContext || suggestion != m_projectSuggestion) {
        m_projectContext = context;
        m_projectSuggestion = suggestion;
        Q_EMIT projectChanged();
    }
    Q_EMIT foregroundChanged();
}

QString LayoutProfiles::foregroundProject() const
{
    return m_projectInFront ? m_projectContext.value("path").toString() : QString();
}

void LayoutProfiles::refreshWindows(const QString &output)
{
    m_taskOutput = output;
    if (!busy() && available()) {
        start(QStringLiteral("list-windows"), {}, {}, {}, {{QStringLiteral("output"), output}});
    }
}

bool LayoutProfiles::toggleDesktop()
{
    if (!available() || showDesktopPending()) return false;
    const auto owner = m_kwinOwner;
    if (!m_desktopToggle.request(owner, [this, owner](bool success, bool showing) {
        const bool verified = success && owner == m_kwinOwner;
        if (verified) setShowingDesktop(showing);
        Q_EMIT showDesktopPendingChanged();
        Q_EMIT showDesktopFinished(verified);
    })) return false;
    Q_EMIT showDesktopPendingChanged();
    return true;
}

void LayoutProfiles::focusWindow(const QString &id, const QString &output)
{
    if (!id.isEmpty()) {
        whenIdle([this, id, output] {
            start(QStringLiteral("focus-window"), {}, {}, {},
                  {{QStringLiteral("target"), id}, {QStringLiteral("output"), output}});
        });
    }
}

void LayoutProfiles::returnFocus()
{
    const auto id = m_projectWindow.value("id").toString();
    if (!id.isEmpty())
        whenIdle([this, id] { start(QStringLiteral("return-focus"), {}, {}, {}, {{"target", id}}); });
}

void LayoutProfiles::minimizeWindow(const QString &id, const QString &output)
{
    if (id.isEmpty())
        return;
    whenIdle([this, id, output] {
        start(QStringLiteral("minimize-window"), {}, {}, {}, {{"target", id}, {"output", output}});
    });
}

void LayoutProfiles::closeWindow(const QString &id, const QString &output)
{
    closeWindows({id}, output);
}

void LayoutProfiles::closeWindows(const QStringList &ids, const QString &output)
{
    whenIdle([this, ids, output] {
        start(QStringLiteral("close-window"), {}, {}, {}, {{"group", QJsonArray::fromStringList(ids)}, {"output", output}});
    });
}

bool LayoutProfiles::canFocusApplication(const QStringList &names) const
{
    const auto windows = m_windowMenu.value("windows").toList();
    return std::any_of(windows.cbegin(), windows.cend(), [&names](const QVariant &window) {
        return names.contains(window.toMap().value("app").toString(), Qt::CaseInsensitive);
    });
}

void LayoutProfiles::focusApplication(const QStringList &names)
{
    whenIdle([this, names] {
        start(QStringLiteral("focus-application"), {}, {}, {}, {{"names", QJsonArray::fromStringList(names)}});
    });
}

// The dock's periodic window query must not swallow a click that lands while it runs.
void LayoutProfiles::whenIdle(std::function<void()> action)
{
    if (!available())
        return;
    if (!busy())
        action();
    else if (windowOperation(m_action))
        m_queued = std::move(action);
}

void LayoutProfiles::moveWindow(const QString &id, const QString &kind, const QString &destination)
{
    if (!id.isEmpty() && !destination.isEmpty()
        && (kind == u"output" || kind == u"desktop" || kind == u"half" || kind == u"full" || kind == u"point")) {
        whenIdle([this, id, kind, destination] {
            start(QStringLiteral("move-window"), {}, {}, {}, {{"target", id}, {"kind", kind}, {"destination", destination}});
        });
    }
}

void LayoutProfiles::focusWindowGroup(const QStringList &ids, const QString &output)
{
    if (ids.size() >= 2 && ids.size() <= 20 && !busy() && available()) {
        start(QStringLiteral("focus-window-group"), {}, {}, {}, {{"group", QJsonArray::fromStringList(ids)}, {"output", output}});
    }
}

void LayoutProfiles::switchDesktop(const QString &id, const QString &output)
{
    if (!id.isEmpty() && !busy() && available()) {
        start(QStringLiteral("switch-desktop"), {}, {}, {},
              {{QStringLiteral("target"), id}, {QStringLiteral("output"), output}});
    }
}

bool LayoutProfiles::focusKonsole(uint pid, const QString &title)
{
    return pid && !busy() && available() && start(QStringLiteral("focus-konsole"), {}, {}, {},
        {{"pid", qint64(pid)}, {"title", title}});
}

bool LayoutProfiles::start(const QString &action, const QString &profileId, const QString &name,
                           const QJsonArray &windows, const QJsonObject &options)
{
    if (!windowOperation(action) && action != u"apply-resume") m_preparedResume = {};
    if (!windowOperation(action) && action != u"apply-mapping" && action != u"preview-mapping") m_mappedReview.cancel();
    QFile source(QStringLiteral(":/kwin/window_layout.js"));
    const auto runtime = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    const auto pattern = QDir(runtime.isEmpty() ? QDir::tempPath() : runtime).filePath(QStringLiteral("prizma-layout-XXXXXX.js"));
    auto script = std::make_unique<QTemporaryFile>(pattern);
    if (!source.open(QIODevice::ReadOnly) || !script->open()) {
        const auto error = tr("KWin betiği hazırlanamadı.");
        windowOperation(action) ? setWindowStatus(error) : setStatus(error);
        return false;
    }

    const auto bus = QDBusConnection::sessionBus();
    const auto token = identifier();
    auto data = options;
    data.insert(QStringLiteral("token"), token);
    data.insert(QStringLiteral("service"), bus.baseService());
    data.insert(QStringLiteral("action"), action);
    data.insert(QStringLiteral("windows"), windows);
    const QJsonDocument request(data);
    const auto contents = source.readAll() + "\nrunLayout(" + request.toJson(QJsonDocument::Compact) + ");\n";
    if (script->write(contents) != contents.size() || !script->flush()) {
        const auto error = tr("KWin betiği yazılamadı.");
        windowOperation(action) ? setWindowStatus(error) : setStatus(error);
        return false;
    }
    script->close();
    m_script = std::move(script);
    m_token = token;
    m_activeOwner = m_kwinOwner;
    m_action = action;
    m_profileId = profileId;
    m_pendingMapping = options.value("mapping").toObject();
    m_pendingPreviewVersion = options.value("previewVersion").toString();
    m_retryRow = options.value("retryRow").toInt(-1);
    m_captureMode = options.value("profileMode").toString();
    m_name = name;
    m_restoreWindows = windows;
    if (windowOperation(action)) {
        m_timeout.start(4500);
    } else {
        const bool capturing = action == u"capture";
        setStatus(capturing ? tr("Açık pencereler okunuyor…") : tr("Uygulamalar hazırlanıyor ve pencereler yerleştiriliyor…"));
        m_timeout.start(capturing ? 28000 : 40000);
    }
    Q_EMIT busyChanged();

    auto load = QDBusMessage::createMethodCall(m_activeOwner, scriptPath, scriptInterface, QStringLiteral("loadScript"));
    load << m_script->fileName() << (QStringLiteral("prizma-layout-") + token);
    auto *watchLoad = new QDBusPendingCallWatcher(bus.asyncCall(load, 2000), this);
    connect(watchLoad, &QDBusPendingCallWatcher::finished, this, [this, bus, token](QDBusPendingCallWatcher *call) {
        const QDBusPendingReply<int> reply = *call;
        call->deleteLater();
        if (m_token != token) {
            return;
        }
        if (reply.isError() || reply.value() < 0) {
            finish(tr("KWin pencere betiği yüklenemedi."));
            return;
        }
        const auto path = QStringLiteral("/Scripting/Script") + QString::number(reply.value());
        auto run = QDBusMessage::createMethodCall(m_activeOwner, path, QStringLiteral("org.kde.kwin.Script"), QStringLiteral("run"));
        auto *watchRun = new QDBusPendingCallWatcher(bus.asyncCall(run, 2400), this);
        connect(watchRun, &QDBusPendingCallWatcher::finished, this, [this, token](QDBusPendingCallWatcher *result) {
            const QDBusPendingReply<> reply = *result;
            result->deleteLater();
            if (m_token == token && reply.isError()) {
                finish(tr("KWin pencere betiği çalıştırılamadı."));
            }
        });
    });
    return true;
}

QString LayoutProfiles::storeProfile(const QJsonArray &windows)
{
    if (windows.isEmpty()) {
        return tr("Kaydedilecek açık uygulama penceresi bulunamadı.");
    }
    if (!validSnapshot(windows)) {
        return tr("KWin geçerli pencere ölçüleri döndürmedi.");
    }
    if (!QDir().mkpath(QFileInfo(m_path).absolutePath())) {
        return tr("Profil klasörü oluşturulamadı.");
    }
    const auto lockPath = m_path + QStringLiteral(".lock");
    if (!LayoutProfileStore::safeLockPath(lockPath)) return tr("Profil kilit dosyası geçersiz; değiştirilmedi.");
    QLockFile lock(lockPath);
    if (!lock.tryLock()) {
        return tr("Profil dosyası kullanımda. Tekrar dene.");
    }
    QJsonArray latest;
    const auto error = readProfiles(m_path, latest);
    if (!error.isEmpty()) {
        return error;
    }

    QString name = m_name;
    if (m_profileId.isEmpty()) {
        for (const auto &entry : latest) {
            if (entry.toObject().value("name").toString().compare(name, Qt::CaseInsensitive) == 0) {
                return tr("Bu ad kullanılıyor. Başka bir ad gir veya mevcut profili güncelle.");
            }
        }
        QJsonObject profile{{"id", identifier()}, {"name", name}, {"windows", windows}};
        if (!m_captureMode.isEmpty()) {
            profile.insert("mode", m_captureMode);
        }
        latest.append(profile);
    } else {
        const int index = profileIndex(latest, m_profileId);
        if (index < 0) {
            return tr("Güncellenecek profil bulunamadı.");
        }
        auto profile = latest.at(index).toObject();
        name = profile.value("name").toString();
        const auto previous = profile.value("windows").toArray();
        if (previous != windows && !previous.isEmpty() && validSnapshot(previous)) {
            auto history = profile.value("history").toArray();
            history.prepend(QJsonObject{{"time", QDateTime::currentDateTime().toString(Qt::ISODate)}, {"windows", previous}});
            while (history.size() > 8) {
                history.removeLast();
            }
            profile.insert("history", history);
        }
        profile.insert("windows", windows);
        latest.replace(index, profile);
    }

    if (const auto error = writeProfiles(m_path, latest); !error.isEmpty()) {
        return error;
    }
    replaceProfiles(latest);
    const auto content = workspaceContentSummary(windows);
    const auto status = tr("%1 kaydedildi · %2 pencere").arg(name).arg(windows.size());
    return content.isEmpty() ? status : status + QStringLiteral(" · ") + content;
}

bool LayoutProfiles::fromActiveScript(const QString &token) const
{
    return busy() && token == m_token && calledFromDBus() && message().service() == m_activeOwner;
}

QString LayoutProfiles::requestLaunch(const QString &token, int index, bool anotherWindow)
{
    if (!fromActiveScript(token) || (m_action != u"restore" && m_action != u"browser-only")
        || index < 0 || index >= m_restoreWindows.size()) {
        return QStringLiteral("{\"started\":false}");
    }
    const auto window = m_restoreWindows.at(index).toObject();
    auto result = launchWorkspaceWindow(window);
    if (!result.value("started").toBool() && m_action != u"browser-only") {
        const auto missingContent = result.value("missingContent").toInt();
        result = launchProfileApplication(window.value("desktopId").toString(), window.value("app").toString(), anotherWindow);
        if (missingContent) {
            result.insert("missingContent", missingContent);
        }
    }
    return QString::fromUtf8(QJsonDocument(result).toJson(QJsonDocument::Compact));
}

QString LayoutProfiles::inspectContent(const QString &token, const QString &json)
{
    if (!fromActiveScript(token) || (m_action != u"restore" && m_action != u"preview" && m_action != u"browser-only")) {
        return QStringLiteral("[]");
    }
    const auto call = message();
    const auto bus = connection();
    setDelayedReply(true);
    const auto windows = QJsonDocument::fromJson(json.toUtf8()).array();
    auto *watcher = new QFutureWatcher<QJsonArray>(this);
    connect(watcher, &QFutureWatcher<QJsonArray>::finished, this, [watcher, bus, call] {
        const auto bytes = QJsonDocument(watcher->result()).toJson(QJsonDocument::Compact);
        bus.send(call.createReply(QString::fromUtf8(bytes)));
        watcher->deleteLater();
    });
    watcher->setFuture(QtConcurrent::run(captureWorkspaceContent, windows));
    return {};
}

void LayoutProfiles::replaceReport(const QJsonArray &rows, int replaceAt)
{
    if (replaceAt < 0) {
        m_resumeReport = m_action == u"preview-resume" || m_action == u"apply-resume";
        m_restoreReport.clear();
        m_reportRetry = {};
    } else if (rows.size() != 1 || replaceAt >= m_restoreReport.size()) {
        return;
    }
    for (const auto &value : rows) {
        auto row = value.toObject();
        const auto target = row.take("retry").toObject();
        row.insert("retryable", !target.value("id").toString().isEmpty());
        if (replaceAt < 0) {
            m_reportRetry.append(target);
            m_restoreReport.append(row.toVariantMap());
        } else {
            m_reportRetry.replace(replaceAt, target);
            m_restoreReport[replaceAt] = row.toVariantMap();
        }
    }
    Q_EMIT restoreReportChanged();
}

void LayoutProfiles::complete(const QString &token, const QString &json)
{
    if (!fromActiveScript(token)) {
        return;
    }
    const auto result = QJsonDocument::fromJson(json.toUtf8()).object();
    if (m_action == u"preview-tile") {
        const auto rows = result.value("rows").toArray();
        const auto plan = result.value("plan").toObject();
        const auto aspect = result.value("aspect").toDouble();
        const bool success = !m_tilePreviewCanceled && result.value("success").toBool() && !plan.isEmpty()
            && rows.size() == m_tileRequest.value("ids").toArray().size() && rows.size() >= 2 && aspect > 0 && std::isfinite(aspect);
        if (success) {
            m_tilePlan = plan;
            m_tilePreview = {{"token", identifier()}, {"rows", rows.toVariantList()}, {"aspect", aspect},
                {"output", m_tileRequest.value("output").toString()}};
            m_tileDeadline = QDeadlineTimer(60000);
            Q_EMIT tilePreviewChanged();
        }
        finish(success || m_tilePreviewCanceled ? QString() : tr("Pencereler bu ekranda güvenle döşenemiyor. Seçimi, boyutları ve görünürlüğü kontrol et."), success);
        return;
    }
    if (m_action == u"apply-tile" || m_action == u"undo-tile") {
        if (result.value("stalePreview").toBool()) {
            finish(tr("Pencereler, masaüstü veya ekran değişti. Hiçbir pencere değiştirilmedi."));
            return;
        }
        if (m_action == u"apply-tile" && result.value("changed").toInt() > 0)
            replaceTileUndo(result.value("undoPlan").toObject());
        const bool success = result.value("success").toBool();
        QString status;
        if (m_action == u"apply-tile" && result.contains("placed"))
            status = tr("%1 pencere döşendi").arg(result.value("placed").toInt());
        else if (m_action == u"undo-tile" && result.contains("restored"))
            status = tr("%1 pencere eski yerine döndü").arg(result.value("restored").toInt());
        else
            status = tr("Pencere döşeme işlemi tamamlanamadı.");
        if (const int count = result.value("constrained").toInt()) status += tr(" · %1 pencere tam yerleştirilemedi").arg(count);
        finish(status, success);
        return;
    }
    if (windowOperation(m_action)) {
        auto menu = result.value("menu").toObject().toVariantMap();
        if (m_naming && !menu.isEmpty()) {
            auto windows = menu.value("windows").toList();
            for (auto &window : windows)
                window = m_naming(window.toMap());
            menu.insert("windows", windows);
        }
        if (!menu.isEmpty() && menu != m_windowMenu) {
            m_windowMenu = menu;
            Q_EMIT windowMenuChanged();
        }
        const bool success = result.value("success").toBool();
        finish(success || m_action == u"return-focus" ? QString() : m_action == u"move-window" ? tr("Pencere taşınamadı.")
                       : m_action == u"focus-window-group" ? tr("Grup pencereleri açık ve görünür masaüstlerinde olmalı.")
                       : (m_action == u"focus-window" || m_action == u"focus-konsole" || m_action == u"focus-application") ? tr("Pencere öne getirilemedi.")
                       : m_action == u"close-window" ? tr("Pencere kapatılamadı.")
                       : m_action == u"switch-desktop" ? tr("Masaüstü değiştirilemedi.") : tr("Açık pencereler okunamadı."),
               success);
        return;
    }
    if (result.isEmpty() || result.value("failed").toBool()) {
        finish(tr("KWin pencere düzenini işleyemedi."));
    } else if (result.value("noAdaptation").toBool()) {
        finish(tr("Tek ekran uyarlaması için yeterli sanal masaüstü bulunamadı."));
    } else if (result.value("stalePreview").toBool()) {
        m_reportSource = {};
        replaceReport({});
        finish(tr("Pencereler veya ekran düzeni değişti. Hiçbir pencere değiştirilmedi; yeniden önizle."));
        Q_EMIT previewInvalidated();
    } else if (result.value("invalidMapping").toBool()) {
        const bool mappedApply = m_action == u"apply-mapping";
        if (mappedApply) {
            m_reportSource = {};
            replaceReport({});
        }
        finish(tr("Monitör düzeni değişti veya eşleştirme geçersiz. Pencereler değiştirilmedi; yeniden önizle."));
        if (mappedApply) Q_EMIT previewInvalidated();
    } else if (m_action == u"preview-resume") {
        if (result.value("move").toInt() > 0 && !m_resumePreviewCanceled && m_resumeEnabled && m_resumeCandidate == m_profileId)
            m_preparedResume = {m_profileId, m_restoreWindows, result.value("plan").toObject(), QDeadlineTimer(resumePreviewLifetime)};
        m_reportSource = {};
        replaceReport(result.value("report").toArray());
        finish(tr("Devam planı hazır; hiçbir uygulama ya da dosya açılmayacak."));
        Q_EMIT resumePreviewReady();
    } else if (m_action == u"preview-mapping") {
        if (!m_mappedReview.complete({m_profileId, m_restoreWindows, result.value("mappedPlan").toObject(),
                                      m_pendingMapping, QDeadlineTimer(60000)}, result.value("move").toInt() > 0)) {
            finish(QString());
            return;
        }
        m_reportSource = {};
        replaceReport(result.value("report").toArray());
        finish(tr("Eşleştirme önizlendi; pencere düzeni değiştirilmedi."));
        Q_EMIT mappedPreviewReady();
    } else if (m_action == u"preview") {
        m_preparedPreview = {m_profileId, m_pendingPreviewVersion, m_restoreWindows, result.value("plan").toObject()};
        m_reportSource = m_restoreWindows;
        replaceReport(result.value("report").toArray());
        finish(tr("Önizleme hazır; pencere düzeni değiştirilmedi."));
        Q_EMIT previewReady();
    } else if (m_action == QStringLiteral("capture")) {
        setStatus(tr("Açık sekmeler ve dosyalar alınıyor…"));
        auto *watcher = new QFutureWatcher<WorkspaceCapture>(this);
        connect(watcher, &QFutureWatcher<WorkspaceCapture>::finished, this, [this, watcher, token] {
            const auto capture = watcher->result();
            watcher->deleteLater();
            if (m_token == token) {
                auto status = storeProfile(capture.windows);
                if (!capture.checkpointSources.isEmpty()) {
                    status += tr(" · Oturum kaydından: %1").arg(capture.checkpointSources.join(QStringLiteral(", ")));
                }
                finish(status);
            }
        });
        watcher->setFuture(QtConcurrent::run(captureWorkspaceAtSave, result.value("windows").toArray()));
    } else {
        if (m_action == u"restore" || m_action == u"geometry-only" || m_action == u"undo" || m_action == u"apply-mapping" || m_action == u"apply-resume") {
            const auto oldActiveId = m_activeProfileId;
            const auto oldActiveMode = m_activeProfileMode;
            if (result.value("restored").toInt() > 0) {
                if (m_action == u"undo") {
                    m_activeProfileId = m_undoProfileId;
                    m_activeProfileMode = m_undoProfileMode;
                } else {
                    const int index = profileIndex(m_profiles, m_profileId);
                    if (index >= 0) {
                        m_activeProfileId = m_profileId;
                        m_activeProfileMode = m_profiles.at(index).toObject().value("mode").toString();
                    }
                }
            }
            if (m_action != u"undo") {
                m_undoProfileId = oldActiveId;
                m_undoProfileMode = oldActiveMode;
            }
            if (oldActiveId != m_activeProfileId || oldActiveMode != m_activeProfileMode) {
                Q_EMIT activeProfileChanged();
            }
            if (result.value("restored").toInt() > 0) rememberResumeProfile();
            const auto before = result.value("before").toArray();
            const auto nextUndo = m_action != u"undo" && !before.isEmpty() && validSnapshot(before)
                ? before : QJsonArray{};
            const bool couldUndo = canUndo();
            m_undoWindows = nextUndo;
            if (couldUndo != canUndo()) {
                Q_EMIT canUndoChanged();
            }
            m_reportSource = m_action == u"apply-mapping" || m_action == u"apply-resume" ? QJsonArray{} : m_restoreWindows;
            replaceReport(result.value("report").toArray());
        }
        if (m_action == u"browser-only") {
            m_reportSource = {};
            replaceReport(result.value("report").toArray());
        }
        if (m_action == u"retry") {
            replaceReport(result.value("report").toArray(), m_retryRow);
        }
        QStringList outcome{m_action == u"browser-only"
            ? tr("%1: %2 tarayıcı penceresi hazır").arg(m_name).arg(result.value("ready").toInt())
            : tr("%1: %2 pencere yerleştirildi").arg(m_name).arg(result.value("restored").toInt())};
        if (const int count = result.value("unmatched").toInt()) {
            outcome.append(tr("%1 pencere eşleşmedi").arg(count));
        }
        if (const int count = result.value("missingOutput").toInt()) {
            outcome.append(tr("%1 pencerenin monitörü bağlı değil").arg(count));
        }
        if (const int count = result.value("constrained").toInt()) {
            outcome.append(tr("%1 pencere tam yerleştirilemedi").arg(count));
        }
        if (const int count = result.value("notOpened").toInt()) {
            outcome.append(tr("%1 pencere açılamadı").arg(count));
        }
        if (const int count = result.value("missingContent").toInt()) {
            outcome.append(tr("%1 içerik öğesi açılamadı").arg(count));
        }
        finish(outcome.join(QStringLiteral(" · ")));
    }
}

void LayoutProfiles::unloadScript()
{
    if (busy()) {
        auto unload = QDBusMessage::createMethodCall(m_activeOwner, scriptPath, scriptInterface, QStringLiteral("unloadScript"));
        unload << (QStringLiteral("prizma-layout-") + m_token);
        QDBusConnection::sessionBus().asyncCall(unload, 1500);
    }
}

void LayoutProfiles::finish(const QString &status, bool success)
{
    const auto action = m_action;
    if (action == u"preview-mapping" && m_mappedReview.pending) m_mappedReview.cancel();
    unloadScript();
    m_timeout.stop();
    m_script.reset();
    m_token.clear();
    m_action.clear();
    m_activeOwner.clear();
    m_restoreWindows = {};
    if (windowOperation(action)) {
        setWindowStatus(status);
    } else {
        setStatus(status);
    }
    Q_EMIT busyChanged();
    if (action == u"focus-window" || action == u"switch-desktop" || action == u"move-window" || action == u"focus-window-group"
        || action == u"apply-tile" || action == u"undo-tile") {
        Q_EMIT windowNavigationCompleted(action, success);
    }
    if (m_queued && !busy())
        std::exchange(m_queued, {})();
}

void LayoutProfiles::setStatus(const QString &status)
{
    if (m_status != status) {
        m_status = status;
        Q_EMIT statusChanged();
    }
}

void LayoutProfiles::setWindowStatus(const QString &status)
{
    if (m_windowStatus != status) {
        m_windowStatus = status;
        Q_EMIT windowStatusChanged();
    }
}
