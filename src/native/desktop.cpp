#include "hub.h"
#include "panel_icon.h"
#include "desktop.h"
#include "tile_preset.h"
#include "system_settings_routes.h"
#include "glass_preferences.h"
#ifdef PRIZMA_LINUX_SHELL
#include "linux_shell.h"
#include "linux_session.h"
#include <gio/gdesktopappinfo.h>
#endif

#include <QClipboard>
#include <algorithm>
#include <QDesktopServices>
#include <QDirIterator>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QGuiApplication>
#include <QPainterPath>
#include <QProcess>
#include <QScreen>
#include <QMediaDevices>
#include <QThread>
#include <QStandardPaths>
#include <QtConcurrentRun>

namespace {
QVariantMap app(const QString &id, const QString &label)
{
    const auto icon = QString::fromLatin1(QUrl::toPercentEncoding(id));
    return {{"id", id}, {"name", label}, {"icon", icon}};
}

QVariantList installedApps()
{
    QMap<QString, QVariantMap> items;
#ifdef PRIZMA_LINUX_SHELL
    GList *applications = g_app_info_get_all();
    for (auto *node = applications; node && items.size() < 4096; node = node->next) {
        auto *info = G_APP_INFO(node->data);
        if (!G_IS_DESKTOP_APP_INFO(info) || !g_app_info_should_show(info)) continue;
        const auto id = QString::fromUtf8(g_app_info_get_id(info));
        if (id.isEmpty() || !id.endsWith(u".desktop")) continue;
        auto entry = app(id, QString::fromUtf8(g_app_info_get_display_name(info)));
        auto *icon = g_app_info_get_icon(info);
        if (icon && G_IS_THEMED_ICON(icon)) {
            const auto names = g_themed_icon_get_names(G_THEMED_ICON(icon));
            if (names && names[0]) entry["icon"] = QString::fromLatin1(QUrl::toPercentEncoding(QString::fromUtf8(names[0])));
        }
        entry["wmClass"] = QString::fromUtf8(g_desktop_app_info_get_startup_wm_class(G_DESKTOP_APP_INFO(info)));
        items.insert(id, entry);
    }
    g_list_free_full(applications, g_object_unref);
#else
    for (const auto &root : QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation)) {
        QDirIterator it(root, {"*.lnk"}, QDir::Files, QDirIterator::Subdirectories);
        while (it.hasNext()) {
            const QFileInfo shortcut(it.next());
            const QString target = shortcut.symLinkTarget();
            if (!target.endsWith(".exe", Qt::CaseInsensitive) || !QFileInfo::exists(target)) continue;
            const auto name = shortcut.completeBaseName();
            auto entry = app(QDir::fromNativeSeparators(target), name);
            entry["shortcut"] = shortcut.absoluteFilePath();
            items.insert(name.toCaseFolded(), entry);
        }
    }
    #endif
    QVariantList result;
    for (const auto &entry : std::as_const(items)) result.append(entry);
    return result;
}
}

NativeDesktop::NativeDesktop(bool island, bool testing) : m_island(island), m_testing(testing)
{
    if (!island && !testing) {
        auto *watcher = new QFutureWatcher<QVariantList>(this);
        connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher] {
            m_apps = watcher->result();
            watcher->deleteLater();
            ++m_revision;
            Q_EMIT appsChanged();
            Q_EMIT pinsChanged();
        });
        watcher->setFuture(QtConcurrent::run(installedApps));
        auto *timer = new QTimer(this);
        connect(timer, &QTimer::timeout, this, [this] { refreshWindows(); });
#ifdef PRIZMA_LINUX_SHELL
        timer->start(1250);
#else
        timer->start(650);
#endif
        refreshWindows();
    }
    auto changed = [this] { place(); Q_EMIT panelOutputsChanged(); };
    auto observe = [this, changed](QScreen *screen) {
        connect(screen, &QScreen::geometryChanged, this, changed);
        connect(screen, &QScreen::availableGeometryChanged, this, changed);
    };
    for (auto *screen : qGuiApp->screens()) observe(screen);
    connect(qGuiApp, &QGuiApplication::screenAdded, this, [changed, observe](QScreen *s) { observe(s); changed(); });
    connect(qGuiApp, &QGuiApplication::screenRemoved, this, changed);
    connect(qGuiApp, &QGuiApplication::primaryScreenChanged, this, changed);
}

QString NativeDesktop::accountName() const { return qEnvironmentVariable("USERNAME", qEnvironmentVariable("USER")); }
QStringList NativeDesktop::panelOutputs() const
{
    QStringList names;
    for (auto *s : qGuiApp->screens()) names << s->name();
    return names;
}
QString NativeDesktop::panelOutputChoice() const { return m_settings.value("panel/output").toString(); }
void NativeDesktop::movePanel(const QString &name)
{
    m_settings.setValue("panel/output", name);
    place();
    Q_EMIT panelOutputsChanged();
}

void NativeDesktop::attach(QQuickWindow *window)
{
    m_window = window;
    window->setFlag(Qt::WindowStaysOnTopHint);
    window->setFlag(Qt::WindowDoesNotAcceptFocus, false);
    window->setMask(QRegion(-20, -20, 1, 1));
    place();
#ifdef PRIZMA_LINUX_SHELL
    if (!m_testing) Platform::configure(window);
    window->show();
#else
    window->show();
    if (!m_testing) Platform::configure(window);
#endif
    place();
    QMetaObject::invokeMethod(window, "refreshRegions");
}

void NativeDesktop::place()
{
    if (!m_window || !qGuiApp->primaryScreen()) return;
    auto *target = qGuiApp->primaryScreen();
    for (auto *s : qGuiApp->screens())
        if (s->name() == panelOutputChoice()) target = s;
    m_window->setScreen(target);
    const auto rect = target->geometry();
    const int inset = m_testing ? 0 : Platform::topInset(m_window);
    m_window->setGeometry(rect.x(), rect.y() + inset, rect.width(), qMax(1, qMin(700, rect.height() - inset - 10)));
#ifdef PRIZMA_LINUX_SHELL
    if (!m_testing && m_window->isVisible()) LinuxShell::updateSurface(m_window, false);
#endif
}

void NativeDesktop::updateSurfaces(const QVariantList &surfaces)
{
    if (!m_window) return;
    QRegion region;
    for (const auto &entry : surfaces) {
        const auto surface = entry.toMap();
        const auto r = surface.value("radius").toDouble();
        QPainterPath path;
        path.addRoundedRect({surface.value("x").toDouble(), surface.value("y").toDouble(),
                             surface.value("width").toDouble(), surface.value("height").toDouble()}, r, r);
        region += QRegion(path.toFillPolygon().toPolygon());
    }
    if (region.isEmpty()) region = QRegion(-20, -20, 1, 1);
    if (m_window->mask() != region) m_window->setMask(region);
}

void NativeDesktop::setKeyboardWanted(bool wanted)
{
#ifdef PRIZMA_LINUX_SHELL
    if (m_window && !m_testing) LinuxShell::setKeyboardWanted(m_window, wanted);
#else
    if (m_window && wanted && !m_testing) Platform::activate(m_window);
#endif
}
void NativeDesktop::quitPanel() { qGuiApp->quit(); }
int NativeDesktop::appearance() const { return qBound(-1, m_settings.value("panel/appearance", 3).toInt(), 3); }
void NativeDesktop::saveAppearance(int index) { m_settings.setValue("panel/appearance", index); }
QVariantMap NativeDesktop::glassPreferences() const
{
    auto prefs = m_settings.value("panel/glass").toMap();
    for (const auto &option : glassOptions) {
        const auto key = QString::fromLatin1(option.name);
        prefs[key] = qBound(0, prefs.value(key, option.defaultValue).toInt(), option.maximum);
    }
    return prefs;
}
void NativeDesktop::saveGlassPreference(const QString &key, int value)
{
    auto prefs = glassPreferences();
    prefs[key] = value;
    m_settings.setValue("panel/glass", prefs);
}
QVariantMap NativeDesktop::widgetArrangement(const QString &key) const { return m_settings.value("widgets/" + key).toMap(); }
void NativeDesktop::saveWidgetArrangement(const QString &key, const QVariantMap &value) { m_settings.setValue("widgets/" + key, value); }

QVariantList NativeDesktop::search(const QString &text) const
{
    QVariantList result;
    for (const auto &item : m_apps)
        if (item.toMap().value("name").toString().contains(text.trimmed(), Qt::CaseInsensitive)) result.append(item);
    return result;
}

QVariantMap NativeDesktop::windowApp(const QString &id, const QString &name) const
{
    if (id.isEmpty()) return {{"name", name}, {"id", ""}, {"icon", ""}};
    for (const auto &item : m_apps) {
        const auto entry = item.toMap();
        if (!entry.value("id").toString().compare(id, Qt::CaseInsensitive)) return entry;
#ifdef PRIZMA_LINUX_SHELL
        if (!entry.value("wmClass").toString().isEmpty()
            && !entry.value("wmClass").toString().compare(id, Qt::CaseInsensitive)) return entry;
        if (!id.endsWith(u".desktop") && !entry.value("id").toString().compare(id + u".desktop", Qt::CaseInsensitive)) return entry;
#endif
    }
    return app(id, name.isEmpty() ? QFileInfo(id).completeBaseName() : name);
}
QVariantList NativeDesktop::favorites() const
{
    QVariantList result;
    for (const auto &id : m_settings.value("dock/pins").toStringList()) {
#ifdef PRIZMA_LINUX_SHELL
        for (const auto &entry : m_apps)
            if (entry.toMap().value("id") == id) { result.append(entry); break; }
#else
        if (QFileInfo::exists(id)) result.append(windowApp(id, {}));
#endif
    }
    return result;
}
void NativeDesktop::setLauncherPinned(const QString &id, bool pinned)
{
    auto ids = m_settings.value("dock/pins").toStringList();
    ids.removeAll(id);
    if (pinned) ids.append(id);
    setLauncherPinOrder(ids);
}
void NativeDesktop::setLauncherPinOrder(const QStringList &ids)
{
    m_settings.setValue("dock/pins", ids);
    Q_EMIT pinsChanged();
}
bool NativeDesktop::launch(const QString &id)
{
    if (m_testing) return false;
#ifdef Q_OS_WIN
    if (id == "systemsettings.desktop") return QDesktopServices::openUrl(QUrl("ms-settings:"));
    if (id == "sound") return QDesktopServices::openUrl(QUrl("ms-settings:sound"));
#endif
#ifdef PRIZMA_LINUX_SHELL
    if (std::none_of(m_apps.cbegin(), m_apps.cend(), [&id](const QVariant &entry) { return entry.toMap().value("id") == id; })) return false;
    auto *info = g_desktop_app_info_new(id.toUtf8().constData());
    if (!info) return false;
    const bool ok = g_app_info_launch(G_APP_INFO(info), nullptr, nullptr, nullptr);
    g_object_unref(info);
    return ok;
#else
    if (!id.endsWith(".exe", Qt::CaseInsensitive) || !QFileInfo(id).isAbsolute()) return false;
    const auto path = windowApp(id, {}).value("shortcut", id).toString();
    return QDesktopServices::openUrl(QUrl::fromLocalFile(path));
#endif
}
QVariantList NativeDesktop::systemSettingsCommands() const
{
    if (m_testing) return {};
#ifdef Q_OS_WIN
    return SystemSettings::commands(SystemSettings::Host::Windows, [](const auto &, const auto &) { return true; });
#elif defined(Q_OS_MACOS)
    return SystemSettings::commands(SystemSettings::Host::Mac, [](const auto &, const auto &target) {
        return target != "startup" || Platform::loginSupported();
    });
#else
    return {};
#endif
}
bool NativeDesktop::openSystemSettings(const QString &id) const
{
    if (m_testing) return false;
#ifdef Q_OS_WIN
    const auto *route = SystemSettings::find(id, SystemSettings::Host::Windows);
    return route && QDesktopServices::openUrl(QUrl(SystemSettings::target(*route, SystemSettings::Host::Windows)));
#elif defined(Q_OS_MACOS)
    const auto *route = SystemSettings::find(id, SystemSettings::Host::Mac);
    return route && Platform::openSystemSettings(SystemSettings::target(*route, SystemSettings::Host::Mac));
#else
    Q_UNUSED(id)
    return false;
#endif
}
bool NativeDesktop::openWith(const QString &id, const QList<QUrl> &urls)
{
#ifdef PRIZMA_LINUX_SHELL
    if (m_testing || urls.isEmpty() || urls.size() > 64 || std::none_of(m_apps.cbegin(), m_apps.cend(),
        [&id](const QVariant &entry) { return entry.toMap().value("id") == id; })) return false;
    auto *info = g_desktop_app_info_new(id.toUtf8().constData());
    if (!info) return false;
    GList *files = nullptr;
    for (const auto &url : urls) if (url.isLocalFile()) files = g_list_append(files, g_file_new_for_uri(url.toEncoded().constData()));
    const bool ok = files && g_app_info_launch(G_APP_INFO(info), files, nullptr, nullptr);
    g_list_free_full(files, g_object_unref);
    g_object_unref(info);
    return ok;
#else
    if (m_testing || !id.endsWith(".exe", Qt::CaseInsensitive) || !QFileInfo(id).isAbsolute()) return false;
    QStringList files;
    for (const auto &url : urls)
        if (url.isLocalFile()) files.append(QDir::toNativeSeparators(url.toLocalFile()));
    return !files.isEmpty() && QProcess::startDetached(id, files);
#endif
}

QVariantMap NativeDesktop::windowMenu() const
{
    QVariantList outputs;
    for (const auto &name : panelOutputs()) outputs.append(QVariantMap{{"id", name}, {"name", name}});
    return {{"windows", m_windows.rows}, {"outputs", outputs}};
}
QVariantMap NativeDesktop::previewTilePreset(const QString &preset, const QString &output, int gap) const
{
    if (m_island || output.isEmpty()) return {};
    QScreen *target = nullptr;
    for (auto *screen : QGuiApplication::screens()) {
        if (screen->name() != output) continue;
        if (target) return {}; // Ambiguous display identity.
        target = screen;
    }
    if (!target) return {};
    auto result = NativeTilePreset::preview(target->availableGeometry(), preset, gap);
    if (!result.isEmpty()) result["output"] = output;
    return result;
}

void NativeDesktop::setRememberScreens(bool enabled)
{
    if (enabled == rememberScreens() || !rememberScreensSupported() || m_testing) return;
    m_memory.setEnabled(enabled);
    m_initialWindows = true;
    m_tracked.clear();
    refreshWindows();
    Q_EMIT rememberScreensChanged();
}

void NativeDesktop::rememberWindows(const QVariantList &windows)
{
    QHash<QString, QString> monitors;
    for (auto *screen : QGuiApplication::screens()) {
        const auto serial = screen->serialNumber();
        monitors.insert(screen->name(), screen->manufacturer() + "/" + screen->model()
            + "/" + (serial.isEmpty() ? screen->name() : serial));
    }
    QSet<QString> visible, running;
    for (const auto &entry : windows) {
        const auto row = entry.toMap();
        visible.insert(row.value("id").toString() + ":" + row.value("pid").toString());
    }
    // A window on another virtual desktop is cloaked, not closed.
    for (auto it = m_tracked.begin(); it != m_tracked.end();) {
        const auto app = it->value("desktopId").toString();
        if (!visible.contains(it.key()) && !Platform::windowAction(*it, "exists")) {
            m_memory.save(app, it->value("monitor").toString());
            it = m_tracked.erase(it);
        } else {
            running.insert(app);
            ++it;
        }
    }
    for (const auto &entry : windows) {
        auto row = entry.toMap();
        const auto app = row.value("desktopId").toString();
        if (app.isEmpty() || !row.value("mainWindow").toBool()) continue;
        const auto id = row.value("id").toString() + ":" + row.value("pid").toString();
        const auto output = row.value("output").toString();
        const bool first = !m_initialWindows && !running.contains(app);
        running.insert(app);
        row["monitor"] = monitors.value(output);
        m_tracked.insert(id, row);
        if (!first || monitors.size() < 2 || row.value("fullscreen").toBool() || row.value("minimized").toBool()) continue;
        const auto saved = m_memory.lookup(app);
        const auto matches = monitors.keys(saved);
        if (!saved.isEmpty() && matches.size() == 1 && matches.first() != output)
            Platform::windowAction(row, "reopen", matches.first());
    }
    m_initialWindows = false;
}

void NativeDesktop::refreshWindows(const QString &)
{
    if (m_testing || m_island) return;
#ifdef PRIZMA_LINUX_SHELL
    if (m_pollingWindows) return;
    m_pollingWindows = true;
    auto *watcher = new QFutureWatcher<Platform::Windows>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher] {
        m_pollingWindows = false;
        publishWindows(watcher->result());
        watcher->deleteLater();
    });
    watcher->setFuture(QtConcurrent::run(Platform::windows));
#else
    publishWindows(Platform::windows());
#endif
}
void NativeDesktop::publishWindows(Platform::Windows next)
{
    if (rememberScreens()) rememberWindows(next.rows);
    if (next.backendReady == m_windows.backendReady && next.rows == m_windows.rows && next.active == m_windows.active && next.fullscreen == m_windows.fullscreen
        && next.covered == m_windows.covered && next.dock == m_windows.dock) return;
    m_windows = next;
    Q_EMIT windowsChanged();
}
bool NativeDesktop::toggleDesktop()
{
    if (!showDesktopSupported() || m_desktopPending) return false;
    m_desktopPending = true;
    Q_EMIT showDesktopPendingChanged();
    auto *watcher = new QFutureWatcher<bool>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher] {
        const bool success = watcher->result();
        watcher->deleteLater();
        m_desktopPending = false;
        Q_EMIT showDesktopPendingChanged();
        Q_EMIT showDesktopFinished(success);
    });
    watcher->setFuture(QtConcurrent::run(Platform::toggleDesktop));
    return true;
}

void NativeDesktop::action(const QString &id, const QString &kind, const QString &target)
{
    for (const auto &entry : std::as_const(m_windows.rows)) {
        const auto row = entry.toMap();
        if (row.value("id") == id) {
            const bool done = Platform::windowAction(row, kind, target);
            if (kind == "focus") Q_EMIT windowNavigationCompleted("focus-window", done);
            return;
        }
    }
}
void NativeDesktop::focusWindow(const QString &id, const QString &) { action(id, "focus"); }
void NativeDesktop::minimizeWindow(const QString &id, const QString &) { action(id, "minimize"); }
void NativeDesktop::closeWindow(const QString &id, const QString &) { action(id, "close"); }
void NativeDesktop::closeWindows(const QStringList &ids, const QString &) { for (const auto &id : ids) action(id, "close"); }
void NativeDesktop::moveWindow(const QString &id, const QString &kind, const QString &target) { action(id, kind, target); }

NativeSession::NativeSession(bool testing) : m_testing(testing)
{
    if (testing) {
        m_devices = {{"micReady", true}, {"micMuted", false}, {"micApps", QStringList{"Test"}}};
        return;
    }
#if defined(Q_OS_WIN) || defined(Q_OS_MACOS)
    watchHeadset();
#endif
    auto *changes = new QTimer(this);
    changes->setSingleShot(true);
    changes->setInterval(20);
    connect(changes, &QTimer::timeout, this, &NativeSession::refreshAudioAndPower);
    auto subscribe = [this, changes] {
        if (m_stopVolume) m_stopVolume();
        m_stopVolume = Platform::watchVolume([timer = QPointer<QTimer>(changes)] {
            QMetaObject::invokeMethod(qApp, [timer] {
                if (timer && !timer->isActive()) timer->start();
            }, Qt::QueuedConnection);
        });
    };
    connect(new QMediaDevices(this), &QMediaDevices::audioOutputsChanged, this, subscribe);
    subscribe();
    m_player.setMaxThreadCount(1);
    m_displays.setMaxThreadCount(1);
    auto rescan = [this] {
        ++m_revision;
        QTimer::singleShot(400, this, &NativeSession::refreshDevices);
    };
    connect(qGuiApp, &QGuiApplication::screenAdded, this, rescan);
    connect(qGuiApp, &QGuiApplication::screenRemoved, this, rescan);
    auto *timer = new QTimer(this);
    auto tick = [this] {
        refreshAudioAndPower();
        refreshMedia();
        if (m_checkingMic) return;
        m_checkingMic = true;
        auto *watch = new QFutureWatcher<QStringList>(this);
        connect(watch, &QFutureWatcherBase::finished, this, [this, watch] {
            m_checkingMic = false;
            auto apps = watch->result();
            watch->deleteLater();
            apps.removeDuplicates();
            apps.sort(Qt::CaseInsensitive);
            if (m_devices.value("micApps").toStringList() == apps) return;
            m_devices["micApps"] = apps;
            Q_EMIT devicesChanged();
        });
        watch->setFuture(QtConcurrent::run(Platform::microphoneApps));
    };
    connect(timer, &QTimer::timeout, this, tick);
    timer->start(2000);
    tick();
}
NativeSession::~NativeSession()
{
    // QThread::create workers are interrupted and joined on deletion.
    delete m_headsetThread;
    if (m_stopVolume) m_stopVolume();
}
void NativeSession::copy(const QString &text) { if (!m_testing) QGuiApplication::clipboard()->setText(text); }
void NativeSession::refreshAudioAndPower()
{
#ifdef PRIZMA_LINUX_SHELL
    if (m_linuxAudioReading) { m_linuxAudioAgain = true; return; }
    m_linuxAudioReading = true;
    auto *watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher] {
        m_linuxAudioReading = false;
        applyAudioAndPower(watcher->result());
        watcher->deleteLater();
        if (std::exchange(m_linuxAudioAgain, false)) refreshAudioAndPower();
    });
    watcher->setFuture(QtConcurrent::run(Platform::readings));
#else
    applyAudioAndPower(Platform::readings());
#endif
}
void NativeSession::applyAudioAndPower(QVariantMap metrics)
{
    const auto muted = metrics.take("micMuted");
    if (m_devices.value("micMuted") != muted || !m_devices.contains("micReady")) {
        m_devices["micReady"] = muted.isValid();
        m_devices["micMuted"] = muted;
        Q_EMIT devicesChanged();
    }
    const bool changed = audioReady() && metrics.contains("volume")
        && (volume() != metrics.value("volume").toInt() || this->muted() != metrics.value("muted").toBool());
    if (m_metrics != metrics) { m_metrics = metrics; Q_EMIT metricsChanged(); }
    if (changed) Q_EMIT volumeFeedback(volume(), this->muted());
}

void NativeSession::updateRadios(const QString &device)
{
    if (m_testing || (m_radioBusy && device.isEmpty()) || m_devices.value("radioBusy").toBool()) return;
    const bool writing = !device.isEmpty();
    if (writing && !m_devices.value(device + "Ready").toBool()) return;
    const bool wanted = !m_devices.value(device + "On").toBool();
    m_radioBusy = true;
    if (writing) { m_devices["radioBusy"] = true; Q_EMIT devicesChanged(); }
    auto *watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher, device, wanted, writing, revision = ++m_radioRevision] {
        auto state = watcher->result();
        watcher->deleteLater();
        if (revision != m_radioRevision) return;
        m_radioBusy = false;
        auto next = m_devices;
        next["radioBusy"] = false;
        for (const auto key : {"wifiReady", "bluetoothReady", "wifiOn", "bluetoothOn"})
            next[key] = state.value(key, false);
        if (next != m_devices) { m_devices = next; Q_EMIT devicesChanged(); }
        if (writing && (!state.value(device + "Ready").toBool() || state.value(device + "On").toBool() != wanted))
            Q_EMIT radioFailed(device);
    });
    watcher->setFuture(QtConcurrent::run(Platform::radioJob(device, wanted)));
}

void NativeSession::toggleDevice(const QString &device)
{
    if (device == "wifi" || device == "bluetooth") { updateRadios(device); return; }
    if (m_testing || device != "microphone" || !m_devices.value("micReady").toBool()) return;
    const bool wanted = !m_devices.value("micMuted").toBool();
    const bool success = Platform::setMicMuted(wanted);
    refreshAudioAndPower();
#ifdef PRIZMA_LINUX_SHELL
    if (!success)
#else
    if (!success || !m_devices.value("micReady").toBool() || m_devices.value("micMuted").toBool() != wanted)
#endif
        Q_EMIT actionFailed(tr("Microphone state could not be changed."));
}

void NativeSession::setVolume(int value)
{
    if (m_testing || !audioReady()) return;
    Platform::setVolume(qBound(0, value, 100), false);
    refreshAudioAndPower();
}
void NativeSession::toggleMute()
{
    if (m_testing || !audioReady()) return;
    Platform::setVolume(volume(), !muted());
    refreshAudioAndPower();
}
void NativeSession::mediaCommand(const QString &command) { refreshMedia(command); }
void NativeSession::seekMedia(qint64 position) { refreshMedia("Seek", position); }
void NativeSession::refreshMedia(const QString &command, qint64 position)
{
    if (m_testing || (command.isEmpty() && m_mediaRequests > 0)) return;
    ++m_mediaRequests;
    auto *watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher] {
        --m_mediaRequests;
        const auto info = watcher->result();
        watcher->deleteLater();
        if (m_media != info) { m_media = info; Q_EMIT mediaChanged(); }
    });
#ifdef PRIZMA_LINUX_SHELL
    const auto expected = m_media;
    watcher->setFuture(QtConcurrent::run(&m_player, [expected, command, position] {
        return command.isEmpty() ? LinuxSession::media() : LinuxSession::mediaFor(expected, command, position);
    }));
#else
    watcher->setFuture(QtConcurrent::run(&m_player, [command, position] { return Platform::media(command, position); }));
#endif
}
void NativeSession::refreshDevices()
{
    updateRadios();
    if (m_testing || m_sending) return;
    if (m_reading) { m_refreshAfterRead = true; return; }
    m_reading = true;
    auto *watcher = new QFutureWatcher<QVariantList>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher, revision = m_revision] {
        m_reading = false;
        if (std::exchange(m_refreshAfterRead, false)) QTimer::singleShot(0, this, &NativeSession::refreshDevices);
        const auto rows = watcher->result();
        watcher->deleteLater();
        if (revision != m_revision || rows == m_devices.value("brightnessDisplays").toList()) return;
        m_devices["brightnessDisplays"] = rows;
        Q_EMIT devicesChanged();
    });
    watcher->setFuture(QtConcurrent::run(&m_displays, Platform::displays));
}
void NativeSession::setBrightness(int value, const QString &id)
{
    if (m_testing) return;
    auto rows = m_devices.value("brightnessDisplays").toList();
    for (auto &entry : rows) {
        auto row = entry.toMap();
        const auto key = row.value("id").toString();
        if (!id.isEmpty() && key != id) continue;
        row["value"] = brightnessStep(value, row.value("steps").toList());
        m_pending.insert(key, row);
        entry = row;
    }
    ++m_revision;
    m_devices["brightnessDisplays"] = rows;
    Q_EMIT devicesChanged();
    flushBrightness();
}
void NativeSession::flushBrightness()
{
    if (m_sending || m_pending.isEmpty()) return;
    m_sending = true;
    auto *watcher = new QFutureWatcher<QHash<QString, bool>>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher] {
        const auto results = watcher->result();
        for (auto i = results.cbegin(); i != results.cend(); ++i) {
            if (i.value()) m_failedDisplays.remove(i.key());
            else m_failedDisplays.insert(i.key());
        }
        watcher->deleteLater();
        m_sending = false;
        if (!m_pending.isEmpty()) flushBrightness();
        else QTimer::singleShot(500, this, [this, revision = m_revision] {
            if (revision != m_revision) return;
            if (!m_failedDisplays.isEmpty()) {
                m_failedDisplays.clear();
                Q_EMIT brightnessFailed();
            }
            refreshDevices();
        });
    });
    const auto pending = std::exchange(m_pending, {});
    watcher->setFuture(QtConcurrent::run(&m_displays, [pending] {
        QHash<QString, bool> results;
        for (auto it = pending.cbegin(); it != pending.cend(); ++it)
            results.insert(it.key(), Platform::setBrightness(it.value()));
        return results;
    }));
}

QString NativeDesktop::keepIcon(const QUrl &source) const
{
    return m_testing ? QString() : storePanelIcon(source);
}
