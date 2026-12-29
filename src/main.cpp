#include "output_meter.h"
#include "agent/panel_agent_control.h"
#include "glass_preferences.h"
#include "appearance_migration.h"
#include "native/startup_recovery.h"
#include "linux_host_policy.h"
#include <QJsonObject>
#include <QJsonDocument>
#include <QJsonArray>
#include <QQmlComponent>
#include <gio/gdesktopappinfo.h>

#include "system_settings_routes.h"
#include "app_launcher.h"
#include "layout_profiles.h"
#include "notch_overview.h"
#include "notch_tools.h"
#include "file_suggestions.h"
#include "organizer_folder_listing.h"
#include "session.h"
#include "keyboard_layout.h"
#include "token_usage.h"
#include "prompt_notifications.h"
#include "wallpaper_palette.h"
#include "window_previews.h"
#include "workspace_library.h"
#include "island_chat.h"
#include "device_studio.h"
#include "planner.h"
#include "project_tools.h"
#include "icon_packs.h"
#include "tray_items.h"
#include "quick_actions.h"
#include "translator.h"
#include "lyrics.h"
#include "emoji_book.h"
#include "system_updates.h"
#include "release_updates.h"
#include "remote_theme_catalog.h"
#include "live_wallpaper.h"
#include "shot_editor.h"
#include "snap_zones.h"
#include "gif_recorder.h"
#include "dictation.h"
#include "disk_space.h"
#include "app_removal.h"
#include "app_match.h"
#include "window_icons.h"
#include "time_limits.h"
#include "window_switcher.h"
#include "panel_performance_scenario.h"
#include "desktop_feed.h"
#include "dock_manager.h"
#include "output_order.h"
#include "live_jobs.h"
#include "usage_limits.h"
#include "theme_pack_files.h"
#include "osd_feed.h"
#include "cover_art.h"
#include "approvals.h"
#include "clipboard_history.h"
#include "file_search.h"
#include "exchange_rates.h"
#include "steam_library.h"
#include "game_mode.h"
#include "icon_shape.h"
#include "day_log.h"
#include "battery_info.h"
#include "notes.h"
#include "sensors.h"
#include "process_monitor.h"
#include "screen_tools.h"
#include "screen_recorder.h"
#include "recent_folder.h"
#include "video_download.h"
#include "backup.h"

#include <sessionmanagement.h>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusReply>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QPalette>
#include <QQuickStyle>
#include <KIdleTime>
#include <KGlobalAccel>
#include <KWaylandExtras>
#include <KSignalHandler>
#include <KWindowEffects>
#include <csignal>
#include <LayerShellQt/Window>
#include <QAction>
#include <QCommandLineParser>
#include <QGuiApplication>
#include <QFont>
#include <QIcon>
#include <QPainter>
#include <QPainterPath>
#include <QMouseEvent>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickImageProvider>
#include <QQuickItem>
#include <QQuickWindow>
#include <QScreen>
#include <QSettings>
#include <QDir>
#include <QImage>
#include "panel_icon.h"
#include <QSaveFile>
#include <QStandardPaths>
#include <QTimer>
#include <QPointer>

#include <algorithm>
#include <cstdio>
#include <functional>
#include <memory>
#include <utility>

namespace {
// Preserve invalid legacy settings instead of destroying the user's saved theme.
void adoptNewLook()
{
    QSettings settings;
    if (AppearanceMigration::adopt(settings) == AppearanceMigration::Result::Deferred)
        std::fputs("Prizma: legacy appearance migration deferred; saved settings retained.\n", stderr);
}

void attachPanelBridges()
{
    auto request = QDBusMessage::createMethodCall("org.kde.plasmashell", "/PlasmaShell",
        "org.kde.PlasmaShell", "evaluateScript");
    request << QStringLiteral(R"JS(
        var bridgeId = "app.prizma.panelbridge";
        for (const panel of panels()) {
            if (!panel.widgetIds.some(id => panel.widgetById(id).type === bridgeId))
                panel.addWidget(bridgeId);
        }
    )JS");
    request.setAutoStartService(false);
    auto *reply = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(request), qApp);
    QObject::connect(reply, &QDBusPendingCallWatcher::finished, reply, [reply] {
        QDBusPendingReply<QString> result = *reply;
        if (result.isError()) qWarning() << "Prizma panel integration:" << result.error().message();
        reply->deleteLater();
    });
}

void usePrizmaTheme(QGuiApplication &app)
{
    QQuickStyle::setStyle("Basic");
    QPalette palette;
    palette.setColor(QPalette::Window, QColor("#18181c"));
    palette.setColor(QPalette::Base, QColor("#202024"));
    palette.setColor(QPalette::AlternateBase, QColor("#29292f"));
    palette.setColor(QPalette::Button, QColor("#303037"));
    palette.setColor(QPalette::Light, QColor("#3d3e49"));
    palette.setColor(QPalette::Midlight, QColor("#474957"));
    palette.setColor(QPalette::Mid, QColor("#565766"));
    palette.setColor(QPalette::Dark, QColor("#5d6076"));
    palette.setColor(QPalette::Shadow, Qt::black);
    palette.setColor(QPalette::BrightText, Qt::white);
    palette.setColor(QPalette::PlaceholderText, QColor("#99959f"));
    palette.setColor(QPalette::Highlight, QColor("#515976"));
    palette.setColor(QPalette::HighlightedText, Qt::white);
    palette.setColor(QPalette::ToolTipBase, QColor("#222228"));
    for (auto role : {QPalette::Text, QPalette::WindowText, QPalette::ButtonText, QPalette::ToolTipText}) {
        palette.setColor(role, QColor("#f2eeea"));
        palette.setColor(QPalette::Disabled, role, QColor("#949198"));
    }
    app.setPalette(palette);
    auto font = app.font();
    font.setFamilies({QStringLiteral("Inter Variable"), QStringLiteral("Inter"), font.family()});
    app.setFont(font);
}
}

class DesktopIcons final : public QQuickImageProvider
{
public:
    DesktopIcons() : QQuickImageProvider(QQuickImageProvider::Pixmap) {}

    QPixmap requestPixmap(const QString &id, QSize *size, const QSize &requested) override
    {
        const bool monochrome = id.startsWith(QStringLiteral("symbol/"));
        const QString name = id.mid(id.indexOf(QLatin1Char('/')) + 1);
        if (id.startsWith(QStringLiteral("dock/"))) {
            const int side = qBound(16, requested.isValid() ? requested.width() : 96, 256);
            const auto pixmap = QPixmap::fromImage(evenIcon(dockSource(name), side));
            if (size)
                *size = pixmap.size();
            return pixmap; // Empty for unknown programs; the dock then draws their initial.
        }
        QIcon icon = name.startsWith(QLatin1Char('/')) ? QIcon(name) : QIcon::fromTheme(name);
        if (icon.isNull()) {
            icon = QIcon::fromTheme(QStringLiteral("application-x-executable"));
        }
        QPixmap pixmap = icon.pixmap(requested.isValid() ? requested : QSize(48, 48));
        if (monochrome && !pixmap.isNull()) {
            QPainter painter(&pixmap);
            painter.setCompositionMode(QPainter::CompositionMode_SourceIn);
            painter.fillRect(pixmap.rect(), QColor(QStringLiteral("#e9efff")));
        }
        if (size) {
            *size = pixmap.size();
        }
        return pixmap;
    }

private:
    static QImage dockSource(const QString &name);
};

QImage DesktopIcons::dockSource(const QString &name)
{
    if (name.startsWith(QLatin1Char('/')))
        return QIcon(name).pixmap(256, 256).toImage();
    static const QStringList placeholders{QStringLiteral("application-x-executable"), QStringLiteral("application-default-icon"),
                                          QStringLiteral("wayland"), QStringLiteral("xorg"), QStringLiteral("unknown")};
    if (name.isEmpty() || placeholders.contains(name) || name.contains(QStringLiteral("..")))
        return {};
    // A program's own large picture is safer than its SVG, whose clips and masks Qt cannot draw.
    for (const auto *size : {"256x256", "512x512", "128x128"}) {
        const auto file = QStandardPaths::locate(QStandardPaths::GenericDataLocation,
            QStringLiteral("icons/hicolor/%1/apps/%2.png").arg(QLatin1String(size), name));
        if (!file.isEmpty())
            return QImage(file);
    }
    return QIcon::hasThemeIcon(name) ? QIcon::fromTheme(name).pixmap(256, 256).toImage() : QImage();
}

class PropertyObserver final : public QObject
{
    Q_OBJECT

public:
    PropertyObserver(std::function<void()> action, QObject *parent) : QObject(parent), m_action(std::move(action)) {}

public Q_SLOTS:
    void notify() { m_action(); }

private:
    std::function<void()> m_action;
};

class Desktop final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList launcherPins READ launcherPins NOTIFY launcherPinsChanged)
    // Goes up whenever a program was installed or removed.
    Q_PROPERTY(int appsRevision READ appsRevision NOTIFY appsChanged)
    Q_PROPERTY(QString accountName READ accountName CONSTANT)
    Q_PROPERTY(QObject *sessionActions READ sessionActions CONSTANT)
    Q_PROPERTY(QStringList panelOutputs READ panelOutputs NOTIFY panelOutputsChanged)
    Q_PROPERTY(QString panelOutputChoice READ panelOutputChoice NOTIFY panelOutputChoiceChanged)

public:
    Desktop(bool native, qreal scale) : m_native(native), m_scale(scale)
    {
        connect(qGuiApp, &QGuiApplication::screenAdded, this, &Desktop::panelOutputsChanged);
        connect(qGuiApp, &QGuiApplication::screenRemoved, this, &Desktop::panelOutputsChanged);
        // Programs come and go in bursts while packages are changed.
        m_appSettle.setSingleShot(true);
        m_appSettle.setInterval(700);
        connect(&m_appSettle, &QTimer::timeout, this, [this] {
            readApps();
            ++m_appsRevision;
            Q_EMIT appsChanged();
            Q_EMIT launcherPinsChanged();
        });
        m_appMonitor = g_app_info_monitor_get();
        m_appSignal = g_signal_connect(m_appMonitor, "changed", G_CALLBACK(+[](GAppInfoMonitor *, gpointer self) {
            static_cast<Desktop *>(self)->m_appSettle.start();
        }), this);
        readApps();
    }

    ~Desktop() override
    {
        g_signal_handler_disconnect(m_appMonitor, m_appSignal);
        g_object_unref(m_appMonitor);
    }

    int appsRevision() const { return m_appsRevision; }

    void readApps()
    {
        m_apps.clear();
        m_hiddenApps.clear();
        m_windowClasses.clear();
        m_programs.clear();
        GList *applications = g_app_info_get_all();
        for (GList *item = applications; item; item = item->next) {
            auto *app = G_APP_INFO(item->data);
            const char *id = g_app_info_get_id(app);
            if (!id)
                continue;
            auto icon = iconName(g_app_info_get_icon(app));
            if (icon == u"application-x-executable") {
                if (const auto kept = windowIcon(QString::fromUtf8(id)); !kept.isEmpty())
                    icon = kept;
            }
            const QVariantMap entry{
                {QStringLiteral("id"), QString::fromUtf8(id)},
                {QStringLiteral("name"), QString::fromUtf8(g_app_info_get_display_name(app))},
                {QStringLiteral("icon"), icon},
            };
            const bool shown = g_app_info_should_show(app);
            (shown ? m_apps : m_hiddenApps).append(entry);
            if (shown)
                m_programs.append({QString::fromUtf8(id), entry.value(QStringLiteral("name")).toString(), AppMatch::words(QString::fromUtf8(g_app_info_get_commandline(app)))});
            const auto windowClass = G_IS_DESKTOP_APP_INFO(app)
                ? QString::fromUtf8(g_desktop_app_info_get_startup_wm_class(G_DESKTOP_APP_INFO(app))).toCaseFolded() : QString();
            if (!windowClass.isEmpty() && (shown || !m_windowClasses.contains(windowClass)))
                m_windowClasses.insert(windowClass, entry);
        }
        g_list_free_full(applications, g_object_unref);
        std::sort(m_apps.begin(), m_apps.end(), [](const QVariantMap &first, const QVariantMap &second) {
            return first.value(QStringLiteral("name")).toString().localeAwareCompare(
                       second.value(QStringLiteral("name")).toString()) < 0;
        });
    }

    void attach(QQuickWindow *window)
    {
        m_window = window;
        if (!m_native)
            return;
        window->installEventFilter(this);
        m_outputOrder = std::make_unique<OutputOrder>();
        if (auto *screen = preferredScreen())
            m_window->setScreen(screen);
        // Outputs come and go in bursts; follow the settled arrangement.
        m_outputSettle.setSingleShot(true);
        m_outputSettle.setInterval(400);
        connect(&m_outputSettle, &QTimer::timeout, this, [this] { placePanel(preferredScreen()); });
        const auto settle = [this] { m_outputSettle.start(); };
        connect(m_outputOrder.get(), &OutputOrder::changed, this, settle);
        connect(qGuiApp, &QGuiApplication::screenAdded, this, settle);
        connect(qGuiApp, &QGuiApplication::screenRemoved, this, settle);
    }

    // A second rail on another display. Choices made there are the same choices, so they go to the first.
    void mirror(QQuickWindow *window, Desktop *owner)
    {
        m_window = window;
        m_owner = owner;
        if (m_native)
            window->installEventFilter(this);
        if (owner->m_windowIcons)
            useWindowIcons(owner->m_windowIcons);
        connect(owner, &Desktop::launcherPinsChanged, this, &Desktop::launcherPinsChanged);
        connect(owner, &Desktop::panelOutputChoiceChanged, this, &Desktop::panelOutputChoiceChanged);
    }

    QStringList panelOutputs() const
    {
        QStringList names;
        for (const auto *screen : QGuiApplication::screens())
            names.append(screen->name());
        return names;
    }

    // Empty while the panel follows KDE's primary display.
    QString panelOutputChoice() const { return m_settings.value(QStringLiteral("panel/output")).toString(); }

    Q_INVOKABLE QString outputLabel(const QString &output) const
    {
        const auto *screen = screenNamed(output);
        return screen && !screen->model().isEmpty() ? output + QStringLiteral(" · ") + screen->model() : output;
    }

    Q_INVOKABLE bool movePanel(const QString &output)
    {
        if (m_owner)
            return m_owner->movePanel(output);
        if (!m_window || (!output.isEmpty() && !screenNamed(output)))
            return false;
        if (output.isEmpty())
            m_settings.remove(QStringLiteral("panel/output"));
        else
            m_settings.setValue(QStringLiteral("panel/output"), output);
        Q_EMIT panelOutputChoiceChanged();
        placePanel(preferredScreen());
        return true;
    }

    // An open page owns the keyboard and a closed rail never does. KWin only hands focus over when a
    // surface starts accepting it, so the two states have to be this far apart.
    Q_INVOKABLE void setKeyboardWanted(bool wanted)
    {
        if (!m_native || !m_window)
            return;
        LayerShellQt::Window::get(m_window)->setKeyboardInteractivity(wanted
            ? LayerShellQt::Window::KeyboardInteractivityExclusive : LayerShellQt::Window::KeyboardInteractivityNone);
        m_window->requestUpdate(); // The change takes effect with the next committed frame.
    }

    // Fullscreen windows cover the rail's usual layer; volume feedback has to rise above them for a moment.
    Q_INVOKABLE void riseAboveFullscreen(bool above)
    {
        if (m_native && m_window) {
            LayerShellQt::Window::get(m_window)->setLayer(above ? LayerShellQt::Window::LayerOverlay : LayerShellQt::Window::LayerTop);
            m_window->requestUpdate();
        }
    }

    // The icon of a program known only by some name: a desktop id, a window class or what it calls itself.
    Q_INVOKABLE QString appIcon(const QString &name) const
    {
        if (name.isEmpty())
            return {};
        auto app = findApp({}, name);
        if (app.isEmpty()) {
            for (const auto *list : {&m_apps, &m_hiddenApps}) {
                const auto match = std::find_if(list->cbegin(), list->cend(), [&name](const QVariantMap &entry) {
                    const auto id = entry.value(QStringLiteral("id")).toString().chopped(8);
                    return entry.value(QStringLiteral("name")).toString().compare(name, Qt::CaseInsensitive) == 0
                        || id.section(u'.', -1).compare(name, Qt::CaseInsensitive) == 0;
                });
                if (match != list->cend()) {
                    app = *match;
                    break;
                }
            }
        }
        const auto icon = app.value(QStringLiteral("icon")).toString();
        return !icon.isEmpty() ? icon : QIcon::hasThemeIcon(name.toLower()) ? name.toLower() : QString();
    }

    // Escape for a page that is open while another program has the keyboard. Taken from everyone only for that time;
    // should Prizma end meanwhile, KGlobalAccel gives it back by itself.
    Q_INVOKABLE void guardEscape(bool wanted)
    {
        auto *root = m_owner ? m_owner : this;
        if (!m_native || !m_window || root->m_strayed.contains(QPointer<QWindow>(m_window)) == wanted)
            return;
        if (wanted)
            root->m_strayed.append(QPointer<QWindow>(m_window));
        else
            root->m_strayed.removeAll(QPointer<QWindow>(m_window));
        if (!root->m_escape) {
            root->m_escape = new QAction(QCoreApplication::translate("Prizma", "Prizma açık sayfayı kapat"), root);
            root->m_escape->setObjectName(QStringLiteral("prizma-close-page"));
            connect(root->m_escape, &QAction::triggered, root, [root] {
                const auto pages = root->m_strayed;
                for (const auto &page : pages)
                    if (page)
                        QMetaObject::invokeMethod(page.data(), "escapePressed");
            });
        }
        root->m_strayed.removeAll(QPointer<QWindow>());
        if (root->m_strayed.isEmpty())
            KGlobalAccel::self()->removeAllShortcuts(root->m_escape);
        else
            KGlobalAccel::self()->setShortcut(root->m_escape, {QKeySequence(Qt::Key_Escape)}, KGlobalAccel::NoAutoloading);
    }

    // Once focused, let a click elsewhere take the keyboard away again.
    Q_INVOKABLE void shareKeyboard()
    {
        if (m_native && m_window) {
            LayerShellQt::Window::get(m_window)->setKeyboardInteractivity(
                LayerShellQt::Window::KeyboardInteractivityOnDemand);
            m_window->requestUpdate();
        }
    }

    void openClipboardShortcut()
    {
        if (!m_native || !m_window)
            return;
        const bool closing = m_window->property("mode").toString() == u"clipboard";
        m_window->setProperty("mode", closing ? QString() : QStringLiteral("clipboard"));
    }

    void openPaletteShortcut()
    {
        if (!m_native || !m_window)
            return;
        const bool closing = m_window->property("mode").toString() == u"search";
        m_window->setProperty("mode", closing ? QString() : QStringLiteral("search"));
        m_window->setProperty("statusText", QString());
    }

    Q_INVOKABLE QVariantMap widgetArrangement(const QString &output) const
    {
        return m_settings.value(widgetSettingsKey(output)).toMap();
    }

    Q_INVOKABLE void saveWidgetArrangement(const QString &output, const QVariantMap &arrangement)
    {
        m_settings.setValue(widgetSettingsKey(output), arrangement);
    }

    Q_INVOKABLE QVariantList search(const QString &input) const
    {
        const QString query = input.simplified();
        QVariantList matches;
        QVariantList partialMatches;
        for (const auto &app : m_apps) {
            const auto name = app.value(QStringLiteral("name")).toString();
            const auto id = app.value(QStringLiteral("id")).toString();
            if (name.startsWith(query, Qt::CaseInsensitive)) {
                matches.append(app);
                if (matches.size() == 60) {
                    break;
                }
            } else if (name.contains(query, Qt::CaseInsensitive) || id.contains(query, Qt::CaseInsensitive)) {
                partialMatches.append(app);
            }
        }
        return (matches + partialMatches).mid(0, 60);
    }

    Q_INVOKABLE QVariantList favorites() const
    {
        const QStringList preferred = {
            QStringLiteral("firefox.desktop"), QStringLiteral("org.kde.dolphin.desktop"),
            QStringLiteral("org.kde.konsole.desktop"), QStringLiteral("org.kde.kate.desktop"),
        };
        QVariantList result;
        for (const auto &id : preferred) {
            const auto match = std::find_if(m_apps.cbegin(), m_apps.cend(), [&id](const QVariantMap &app) {
                return app.value(QStringLiteral("id")).toString() == id;
            });
            if (match != m_apps.cend()) {
                result.append(*match);
            }
        }
        return result.isEmpty() ? search(QString()).mid(0, 4) : result;
    }

    QVariantList launcherPins() const
    {
        QVariantList pins;
        for (const auto &id : launcherPinIds()) {
            const auto app = findApp(id, {});
            if (!app.isEmpty())
                pins.append(app);
        }
        return pins;
    }

    Q_INVOKABLE void setLauncherPinned(const QString &id, bool pinned)
    {
        if (m_owner) {
            m_owner->setLauncherPinned(id, pinned);
            return;
        }
        if (findApp(id, {}).isEmpty())
            return;
        auto ids = launcherPinIds();
        if (ids.contains(id) == pinned)
            return;
        if (pinned)
            ids.append(id);
        else
            ids.removeAll(id);
        m_settings.setValue(QStringLiteral("launcher/pinnedApps"), ids);
        Q_EMIT launcherPinsChanged();
    }

    Q_INVOKABLE void setLauncherPinOrder(const QStringList &order)
    {
        const auto current = launcherPinIds();
        QStringList ids;
        for (const auto &id : order + current) {
            if (current.contains(id) && !ids.contains(id))
                ids.append(id);
        }
        if (ids == current)
            return;
        m_settings.setValue(QStringLiteral("launcher/pinnedApps"), ids);
        Q_EMIT launcherPinsChanged();
    }

    QString accountName() const
    {
        const auto name = QString::fromUtf8(g_get_real_name()).trimmed();
        return name.isEmpty() || name == u"Unknown" ? QString::fromUtf8(g_get_user_name()) : name;
    }

    QObject *sessionActions() { return &m_sessionManagement; }

    Q_INVOKABLE void shutdownComputer()
    {
        if (m_sessionManagement.canShutdown())
            m_sessionManagement.requestShutdown(SessionManagement::ConfirmationMode::ForcePrompt);
    }

    Q_INVOKABLE QVariantList allApps() const
    {
        QVariantList result;
        result.reserve(m_apps.size());
        for (const auto &app : m_apps)
            result.append(app);
        return result;
    }

    // What the programs have in common, as one of a few plain kinds, or nothing.
    Q_INVOKABLE QString sharedKind(const QStringList &ids) const
    {
        static const QList<QPair<QString, QStringList>> kinds{{"games", {"Game"}}, {"code", {"Development"}}, {"office", {"Office"}},
            {"pictures", {"Graphics", "Photography"}}, {"media", {"AudioVideo", "Audio", "Video"}}, {"internet", {"Network", "WebBrowser"}},
            {"system", {"System", "Settings", "Utility"}}};
        QList<QStringList> categories;
        for (const auto &id : ids) {
            GDesktopAppInfo *application = g_desktop_app_info_new(id.toUtf8().constData());
            if (!application)
                return {};
            categories.append(QString::fromUtf8(g_desktop_app_info_get_categories(application)).split(u';', Qt::SkipEmptyParts));
            g_object_unref(application);
        }
        for (const auto &[kind, names] : kinds) {
            if (!categories.isEmpty() && std::all_of(categories.cbegin(), categories.cend(), [&names](const QStringList &own) {
                    return std::any_of(names.cbegin(), names.cend(), [&own](const QString &name) { return own.contains(name); });
                }))
                return kind;
        }
        return {};
    }

    // The shortcuts as they are now; Plasma's settings may have changed them.
    Q_INVOKABLE QVariantList shortcuts() const
    {
        if (m_owner)
            return m_owner->shortcuts();
        QVariantList list;
        for (const auto *action : findChildren<QAction *>()) {
            if (!action->objectName().startsWith(u"prizma-"))
                continue;
            const auto *accel = KGlobalAccel::self();
            const auto keys = accel->shortcut(action);
            QVariantMap row{{"id", action->objectName().mid(7)}, {"keys", keys.isEmpty() ? QString() : keys.constFirst().toString(QKeySequence::PortableText)}};
            // Keep the legacy first-key field for the tour. The report only
            // uses active bindings for actions known to KGlobalAccel, not
            // saved preferences/defaults or the unregistered preview actions.
            if (accel->hasShortcut(action)) {
                QStringList sequences;
                bool canonical = true;
                for (const auto &key : keys) {
                    if (key.isEmpty())
                        continue;
                    const auto portable = key.toString(QKeySequence::PortableText);
                    if (portable.isEmpty() || QKeySequence::fromString(portable, QKeySequence::PortableText) != key) {
                        canonical = false;
                        break;
                    }
                    sequences.append(portable);
                }
                if (canonical)
                    row.insert(QStringLiteral("sequences"), sequences);
            }
            list.append(row);
        }
        return list;
    }
    bool systemSettingsRouteAvailable(const QString &destination) const
    {
        if (!m_native || QStandardPaths::findExecutable(QStringLiteral("systemsettings")).isEmpty()) return false;
        if (destination == "general") return true;
        for (const auto &directory : QCoreApplication::libraryPaths()) {
            for (const auto &group : {QStringLiteral("systemsettings"), QStringLiteral("systemsettings_qwidgets")}) {
                if (QFileInfo::exists(directory + "/plasma/kcms/" + group + "/" + destination + ".so")) return true;
            }
        }
        return false;
    }
    Q_INVOKABLE QVariantList systemSettingsCommands() const
    {
        return SystemSettings::commands(SystemSettings::Host::Kde, [this](const auto &, const auto &destination) {
            return systemSettingsRouteAvailable(destination);
        });
    }
    Q_INVOKABLE bool openSystemSettings(const QString &id) const
    {
        const auto *route = SystemSettings::find(id, SystemSettings::Host::Kde);
        if (!route) return false;
        const auto destination = SystemSettings::target(*route, SystemSettings::Host::Kde);
        if (!systemSettingsRouteAvailable(destination)) return false;
        const auto program = QStandardPaths::findExecutable(QStringLiteral("systemsettings"));
        return !program.isEmpty() && QProcess::startDetached(program,
            destination == "general" ? QStringList{} : QStringList{destination});
    }

    Q_INVOKABLE bool openShortcutSettings() const
    {
        return QProcess::startDetached(QStringLiteral("systemsettings"), {QStringLiteral("kcm_keys")});
    }

    Q_INVOKABLE QStringList knownIcons(const QStringList &names) const
    {
        QStringList known;
        std::copy_if(names.cbegin(), names.cend(), std::back_inserter(known), [](const QString &name) { return QIcon::hasThemeIcon(name); });
        return known;
    }
    // A copy of its own, so the icon stays when the picture is moved or deleted.
    Q_INVOKABLE QString keepIcon(const QUrl &source) const { return storePanelIcon(source); }

    Q_INVOKABLE bool startsAtLogin() const
    {
        return QFileInfo::exists(QStandardPaths::writableLocation(QStandardPaths::ConfigLocation)
                                 + "/autostart/prizma-preview.desktop");
    }

    Q_INVOKABLE bool setStartsAtLogin(bool enabled)
    {
        QDir dir(QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) + "/autostart");
        const auto path = dir.filePath("prizma-preview.desktop");
        if (!enabled)
            return !QFileInfo::exists(path) || QFile::remove(path);
        const auto installed = QStandardPaths::locate(QStandardPaths::ApplicationsLocation, "prizma-preview.desktop");
        QFile entry(installed);
        if (!entry.open(QIODevice::ReadOnly) || !dir.mkpath("."))
            return false;
        const auto data = entry.readAll();
        QSaveFile destination(path);
        return destination.open(QIODevice::WriteOnly) && destination.write(data) == data.size() && destination.commit();
    }

    // Blender loads scripts from this folder at startup; ours only reports render progress.
    Q_INVOKABLE bool blenderInstalled() const { return !blenderFolders().isEmpty(); }
    Q_INVOKABLE bool blenderWatched() const
    {
        const auto folders = blenderFolders();
        return std::any_of(folders.cbegin(), folders.cend(),
            [](const QString &folder) { return QFileInfo::exists(folder + QStringLiteral("/scripts/startup/prizma_render.py")); });
    }
    Q_INVOKABLE bool setBlenderWatched(bool watched)
    {
        QFile script(QStringLiteral(":/integration/prizma_render.py"));
        if (watched && !script.open(QIODevice::ReadOnly))
            return false;
        const auto contents = watched ? script.readAll() : QByteArray();
        bool done = true;
        for (const auto &folder : blenderFolders()) {
            const auto path = folder + QStringLiteral("/scripts/startup/prizma_render.py");
            if (!watched) {
                done &= !QFileInfo::exists(path) || QFile::remove(path);
                continue;
            }
            QSaveFile target(path);
            done &= QDir().mkpath(folder + QStringLiteral("/scripts/startup")) && target.open(QIODevice::WriteOnly)
                && target.write(contents) == contents.size() && target.commit();
        }
        return done;
    }

    Q_INVOKABLE void restartComputer()
    {
        if (m_sessionManagement.canReboot())
            m_sessionManagement.requestReboot(SessionManagement::ConfirmationMode::ForcePrompt);
        else
            Q_EMIT launchFailed(tr("Bu oturumda yeniden başlatma kullanılamıyor."));
    }

    Q_INVOKABLE void quitPanel()
    {
        QCoreApplication::quit();
    }

    Q_INVOKABLE QVariantMap windowApp(const QString &desktopId, const QString &app) const
    {
        const auto entry = findApp(desktopId, app);
        if (!entry.isEmpty())
            return entry;
        // Unknown to the menus, but its window may have shown a picture.
        const auto kept = windowIcon(app);
        return kept.isEmpty() ? QVariantMap() : QVariantMap{{QStringLiteral("icon"), kept}};
    }

    void useWindowIcons(WindowIcons *icons)
    {
        m_windowIcons = icons;
        connect(icons, &WindowIcons::learned, this, [this] { m_appSettle.start(); });
        readApps();
    }

    // The window with its real program, looked up once for every title it shows.
    QVariantMap nameWindow(QVariantMap window)
    {
        const auto app = window.value(QStringLiteral("app")).toString(), title = window.value(QStringLiteral("title")).toString();
        const auto own = findApp(window.value(QStringLiteral("desktopId")).toString(), app).value(QStringLiteral("id")).toString();
        const auto better = AppMatch::better(m_programs, own, title, AppMatch::running(window.take(QStringLiteral("pid")).toLongLong()));
        if (!better.isEmpty() && better != own)
            window.insert(QStringLiteral("desktopId"), better);
        if (m_windowIcons) {
            const auto id = better.isEmpty() ? app : better;
            const auto icon = findApp(better, app).value(QStringLiteral("icon")).toString();
            if ((icon.isEmpty() || icon == u"application-x-executable") && m_windowIcons->path(id).isEmpty())
                m_windowIcons->learn(id, window.value(QStringLiteral("id")).toString(), title);
        }
        return window;
    }

    QVariantMap findApp(const QString &desktopId, const QString &app) const
    {
        const auto id = desktopId.isEmpty() ? app + QStringLiteral(".desktop") : desktopId;
        const auto match = std::find_if(m_apps.cbegin(), m_apps.cend(), [&id](const QVariantMap &entry) {
            return entry.value(QStringLiteral("id")).toString().compare(id, Qt::CaseInsensitive) == 0;
        });
        if (match != m_apps.cend())
            return *match;
        // Windows often report their class instead of the launcher's file name.
        for (auto name : {desktopId, app}) {
            if (name.endsWith(u".desktop", Qt::CaseInsensitive))
                name.chop(8);
            const auto entry = m_windowClasses.constFind(name.toCaseFolded());
            if (!name.isEmpty() && entry != m_windowClasses.cend())
                return *entry;
        }
        const auto hidden = std::find_if(m_hiddenApps.cbegin(), m_hiddenApps.cend(), [&id](const QVariantMap &entry) {
            return entry.value(QStringLiteral("id")).toString().compare(id, Qt::CaseInsensitive) == 0;
        });
        return hidden == m_hiddenApps.cend() ? QVariantMap() : *hidden;
    }

    Q_INVOKABLE int appearance() const
    {
        return qBound(-1, m_settings.value(QStringLiteral("panel/appearance"), 3).toInt(), 3);
    }

    Q_INVOKABLE void saveAppearance(int index)
    {
        if (index >= -1 && index <= 3) {
            m_settings.setValue(QStringLiteral("panel/appearance"), index);
        }
    }

    Q_INVOKABLE QVariantMap glassPreferences() const
    {
        QVariantMap values;
        for (const auto &preference : glassOptions) {
            const auto name = QString::fromLatin1(preference.name);
            const auto stored = m_settings.value(QStringLiteral("panel/glass/") + name, preference.defaultValue);
            bool valid = false;
            const auto value = stored.toInt(&valid);
            values.insert(name, valid ? qBound(0, value, preference.maximum) : preference.defaultValue);
        }
        return values;
    }

    Q_INVOKABLE void saveGlassPreference(const QString &name, int value)
    {
        for (const auto &preference : glassOptions) {
            if (name == QLatin1String(preference.name)) {
                m_settings.setValue(QStringLiteral("panel/glass/") + name, qBound(0, value, preference.maximum));
                return;
            }
        }
    }

    Q_INVOKABLE bool launch(const QString &id)
    {
        const auto encoded = id.toUtf8();
        GDesktopAppInfo *application = g_desktop_app_info_new(encoded.constData());
        if (!application) {
            return false;
        }
        const std::shared_ptr<GDesktopAppInfo> entry(application, g_object_unref);
        if (m_native && m_window) {
            KWaylandExtras::xdgActivationToken(m_window, QStringLiteral("prizma-preview")).then(
                this, [this, entry](const QString &token) { launchEntry(entry.get(), token); });
            return true;
        }
        return launchEntry(entry.get(), QString());
    }

    // Files dropped on a program's icon.
    Q_INVOKABLE bool openWith(const QString &id, const QList<QUrl> &urls)
    {
        QList<QUrl> files;
        for (const auto &url : urls) {
            if (url.isLocalFile() && QFileInfo::exists(url.toLocalFile()) && files.size() < 50)
                files.append(url);
        }
        GDesktopAppInfo *application = files.isEmpty() ? nullptr : g_desktop_app_info_new(id.toUtf8().constData());
        if (!application)
            return false;
        const std::shared_ptr<GDesktopAppInfo> entry(application, g_object_unref);
        const auto start = [this, entry, files](const QString &token) {
            if (!openWithDesktopApplication(entry.get(), token, files))
                Q_EMIT launchFailed(tr("%1 açılamadı.").arg(QString::fromUtf8(g_app_info_get_display_name(G_APP_INFO(entry.get())))));
        };
        if (m_native && m_window)
            KWaylandExtras::xdgActivationToken(m_window, QStringLiteral("prizma-preview")).then(this, start);
        else
            start({});
        return true;
    }

    // A blur request is not evidence that the compositor implements it.
    // The liquid material uses an opaque fallback when support is absent.
    Q_INVOKABLE bool blurAvailable() const
    {
        return m_native && KWindowEffects::isEffectAvailable(KWindowEffects::BlurBehind);
    }

    // For windows beside the panel's own: the bar and the start card.
    Q_INVOKABLE void blurWindow(QObject *object, const QRectF &rectangle, qreal radius, bool wanted)
    {
        auto *window = qobject_cast<QWindow *>(object);
        if (!m_native || !window || !window->isVisible())
            return;
        QPainterPath path;
        path.addRoundedRect(rectangle.intersected(QRectF(0, 0, window->width(), window->height())), radius, radius);
        const QRegion region(path.toFillPolygon(QTransform::fromScale(m_scale, m_scale)).toPolygon());
        const bool enough = rectangle.width() >= 16 && rectangle.height() >= 16;
        KWindowEffects::enableBlurBehind(window, wanted && enough, region);
    }

    Q_INVOKABLE void updateSurfaces(const QVariantList &surfaces)
    {
        if (!m_native || !m_window) {
            return;
        }
        QRegion region;
        QRegion blurRegion;
        for (const auto &surface : surfaces) {
            const auto geometry = surface.toMap();
            const qreal radius = geometry.value(QStringLiteral("radius")).toReal();
            const QRectF rectangle(geometry.value(QStringLiteral("x")).toReal(),
                                   geometry.value(QStringLiteral("y")).toReal(),
                                   geometry.value(QStringLiteral("width")).toReal(),
                                   geometry.value(QStringLiteral("height")).toReal());
            QPainterPath path;
            path.addRoundedRect(rectangle, radius, radius);
            region += QRegion(path.toFillPolygon().toPolygon());
            // KWin shrinks what it blurs several times over; of a sliver nothing is left and it reports an error.
            const auto visible = rectangle.intersected(QRectF(0, 0, m_window->width(), m_window->height()));
            if (!geometry.value(QStringLiteral("inputOnly")).toBool() && visible.width() >= 16 && visible.height() >= 16)
                blurRegion += QRegion(path.toFillPolygon(QTransform::fromScale(m_scale, m_scale)).toPolygon());
        }
        if (!region.isEmpty()) {
            // Qt scales the mask itself; KWindowEffects expects surface coordinates.
            m_window->setMask(region);
            KWindowEffects::enableBlurBehind(m_window, !blurRegion.isEmpty() && m_window->property("blurEnabled").toBool(), blurRegion);
        }
    }

Q_SIGNALS:
    void launchFailed(const QString &message);
    void panelOutputsChanged();
    void panelOutputChoiceChanged();
    void launcherPinsChanged();
    void appsChanged();

private:
    bool eventFilter(QObject *watched, QEvent *event) override
    {
        // Observe only this rail's actual native mouse event, and never
        // consume it. Child handlers remain responsible for button actions.
        if (watched == m_window && event->type() == QEvent::MouseButtonPress
            && m_window->property("openedByPush").toBool()
            && !m_window->property("mode").toString().isEmpty()) {
            const auto *press = static_cast<QMouseEvent *>(event);
            if (m_window->mask().contains(press->position().toPoint()))
                QMetaObject::invokeMethod(m_window, "pinHoverPage", Qt::DirectConnection);
        }
        return QObject::eventFilter(watched, event);
    }

    static QStringList blenderFolders()
    {
        const QDir root(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/blender"));
        QStringList folders;
        for (const auto &entry : root.entryList({QStringLiteral("[0-9]*.[0-9]*")}, QDir::Dirs | QDir::NoDotAndDotDot))
            folders.append(root.filePath(entry));
        return folders;
    }

    static QScreen *screenNamed(const QString &name)
    {
        for (auto *screen : QGuiApplication::screens()) {
            if (screen->name() == name)
                return screen;
        }
        return nullptr;
    }

    QScreen *preferredScreen() const
    {
        if (auto *chosen = screenNamed(panelOutputChoice()))
            return chosen;
        if (m_outputOrder) {
            for (const auto &name : m_outputOrder->names()) {
                if (auto *screen = screenNamed(name))
                    return screen;
            }
        }
        return QGuiApplication::primaryScreen();
    }

    void placePanel(QScreen *screen)
    {
        // Losing its output also dismisses a layer surface, so it may need mapping again.
        if (!screen || (screen == m_window->screen() && m_window->isVisible()))
            return;
        m_window->hide();
        m_window->setScreen(screen);
        if (m_native)
            LayerShellQt::Window::get(m_window)->setScreen(screen);
        m_window->show();
    }

    QStringList launcherPinIds() const
    {
        const auto stored = m_settings.value(QStringLiteral("launcher/pinnedApps"));
        if (stored.isValid())
            return stored.toStringList();
        const QStringList candidates = {
            QStringLiteral("org.kde.dolphin.desktop"), QStringLiteral("firefox.desktop"),
            QStringLiteral("com.microsoft.VSCode.desktop"), QStringLiteral("org.kde.konsole.desktop"),
            QStringLiteral("org.kde.kate.desktop"), QStringLiteral("org.kde.okular.desktop"),
            QStringLiteral("blender.desktop"), QStringLiteral("org.kde.gwenview.desktop"),
            QStringLiteral("org.kde.ark.desktop"), QStringLiteral("org.kde.kcalc.desktop"),
            QStringLiteral("com.obsproject.Studio.desktop"), QStringLiteral("systemsettings.desktop"),
            QStringLiteral("org.kde.krita.desktop"), QStringLiteral("discord.desktop"),
            QStringLiteral("org.videolan.VLC.desktop"), QStringLiteral("libreoffice-writer.desktop"),
            QStringLiteral("org.kde.kolourpaint.desktop"), QStringLiteral("org.kde.spectacle.desktop"),
        };
        QStringList ids;
        for (const auto &id : candidates) {
            if (!findApp(id, {}).isEmpty())
                ids.append(id);
        }
        if (ids.isEmpty()) {
            for (const auto &app : favorites())
                ids.append(app.toMap().value(QStringLiteral("id")).toString());
        }
        return ids;
    }

    static QString widgetSettingsKey(const QString &output)
    {
        const auto key = output.isEmpty() ? QStringLiteral("default") : QString::fromLatin1(output.toUtf8().toHex());
        return QStringLiteral("panel/widgets/") + key;
    }

    bool launchEntry(GDesktopAppInfo *entry, const QString &token)
    {
        const bool launched = launchDesktopApplication(entry, token);
        if (!launched && m_native) {
            Q_EMIT launchFailed(tr("%1 açılamadı.").arg(QString::fromUtf8(g_app_info_get_display_name(G_APP_INFO(entry)))));
        }
        return launched;
    }

    // An icon outside the current theme: beside the programs, or drawn only by one of the other installed themes.
    static QString looseIcon(const QString &name)
    {
        if (name.isEmpty() || name.contains(u'/') || name.endsWith(u"-symbolic"))
            return {};
        static const QStringList places = [] {
            QStringList folders;
            for (const auto &data : QStandardPaths::standardLocations(QStandardPaths::GenericDataLocation)) {
                folders.append(data + QStringLiteral("/pixmaps"));
                const QDir icons(data + QStringLiteral("/icons"));
                folders.append(icons.path());
                auto themes = icons.entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name);
                themes.removeAll(QStringLiteral("hicolor"));
                themes.prepend(QStringLiteral("hicolor"));
                for (const auto &theme : std::as_const(themes)) {
                    for (const auto *size : {"apps/scalable", "scalable/apps", "256x256/apps", "128x128/apps", "64x64/apps", "48x48/apps", "apps/64", "apps/48"}) {
                        const auto folder = icons.filePath(theme + u'/' + QLatin1String(size));
                        if (QFileInfo(folder).isDir())
                            folders.append(folder);
                    }
                }
            }
            return folders;
        }();
        for (const auto &folder : places) {
            for (const auto *ending : {".png", ".svg", ".xpm"}) {
                const auto file = folder + u'/' + name + QLatin1String(ending);
                if (QFileInfo(file).isFile())
                    return file;
            }
        }
        return {};
    }

    static QString iconName(GIcon *icon)
    {
        if (G_IS_THEMED_ICON(icon)) {
            const auto names = g_themed_icon_get_names(G_THEMED_ICON(icon));
            for (auto name = names; *name; ++name) {
                const auto candidate = QString::fromUtf8(*name);
                if (QIcon::hasThemeIcon(candidate)) {
                    return candidate;
                }
            }
            for (auto name = names; *name; ++name) {
                if (const auto file = looseIcon(QString::fromUtf8(*name)); !file.isEmpty())
                    return file;
            }
        }
        if (G_IS_FILE_ICON(icon)) {
            char *path = g_file_get_path(g_file_icon_get_file(G_FILE_ICON(icon)));
            const auto result = QString::fromUtf8(path);
            g_free(path);
            if (!result.isEmpty()) {
                return result;
            }
        }
        return QStringLiteral("application-x-executable");
    }

    bool m_native;
    qreal m_scale;
    std::unique_ptr<OutputOrder> m_outputOrder;
    QTimer m_outputSettle;
    QQuickWindow *m_window = nullptr;
    Desktop *m_owner = nullptr;
    QList<QPointer<QWindow>> m_strayed;
    QAction *m_escape = nullptr;
    QList<QVariantMap> m_apps;
    QList<QVariantMap> m_hiddenApps;
    QString windowIcon(const QString &app) const { return m_windowIcons ? m_windowIcons->path(app) : QString(); }

    QList<AppMatch::Program> m_programs;
    QPointer<WindowIcons> m_windowIcons;
    QTimer m_appSettle;
    GAppInfoMonitor *m_appMonitor = nullptr;
    gulong m_appSignal = 0;
    int m_appsRevision = 0;
    QHash<QString, QVariantMap> m_windowClasses;
    QSettings m_settings;
    SessionManagement m_sessionManagement;
};

// Qt hands the compositor a popup's anchor without applying QT_SCALE_FACTOR, which pushes menus and labels
// away from their icon. Give the shell integration the intended place in surface coordinates instead.
class PopupPlacement final : public QObject
{
    Q_OBJECT

public:
    PopupPlacement(qreal scale, QObject *parent) : QObject(parent), m_scale(scale) { qGuiApp->installEventFilter(this); }

    bool eventFilter(QObject *object, QEvent *event) override
    {
        if (event->type() != QEvent::Show || !object->inherits("QQuickPopupWindow"))
            return false;
        auto *popup = static_cast<QQuickWindow *>(object);
        const auto place = placeOf(popup->contentItem());
        if (place.isValid()) {
            constexpr uint slide = 1 | 2;
            popup->setProperty("_q_waylandPopupAnchorRect", QRect((place.toPointF() * m_scale).toPoint(), QSize(1, 1)));
            popup->setProperty("_q_waylandPopupAnchor", QVariant::fromValue(Qt::Edges(Qt::TopEdge | Qt::LeftEdge)));
            popup->setProperty("_q_waylandPopupGravity", QVariant::fromValue(Qt::Edges(Qt::BottomEdge | Qt::RightEdge)));
            popup->setProperty("_q_waylandPopupConstraintAdjustment", slide);
        }
        return false;
    }

private:
    // The popup's background says where in the parent window it belongs.
    static QVariant placeOf(QQuickItem *item)
    {
        if (!item)
            return {};
        if (item->metaObject()->indexOfMethod("popupPlace()") >= 0) {
            QVariant place;
            QMetaObject::invokeMethod(item, "popupPlace", Q_RETURN_ARG(QVariant, place));
            return place;
        }
        for (auto *child : item->childItems()) {
            const auto place = placeOf(child);
            if (place.isValid())
                return place;
        }
        return {};
    }

    const qreal m_scale;
};

void placeRail(QQuickWindow *window, qreal scale)
{
    auto *layer = LayerShellQt::Window::get(window);
    layer->setScope(QStringLiteral("dock")); // KWin treats only this name as a panel.
    layer->setLayer(LayerShellQt::Window::LayerTop);
    layer->setAnchors(LayerShellQt::Window::AnchorTop);
    layer->setScreen(window->screen());
    const auto reserveSpace = [window, layer, scale] {
        layer->setExclusiveZone(qRound(window->property("reservedHeight").toReal() * scale));
    };
    auto *reservation = new PropertyObserver(reserveSpace, window);
    QObject::connect(window, SIGNAL(reservedHeightChanged()), reservation, SLOT(notify()));
    reserveSpace();
    layer->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
}

// The same rail on every other display, sharing all services and settings with the first.
class PanelMirrors final : public QObject
{
    Q_OBJECT

public:
    PanelMirrors(QQmlEngine &engine, QQuickWindow &primary, Desktop &desktop, qreal scale)
        : QObject(&engine), m_engine(engine), m_primary(primary), m_desktop(desktop), m_scale(scale),
          m_component(&engine, QUrl(QStringLiteral("qrc:/panel/Main.qml")))
    {
        m_settle.setSingleShot(true);
        m_settle.setInterval(700);
        connect(&m_settle, &QTimer::timeout, this, &PanelMirrors::rebuild);
        connect(qGuiApp, &QGuiApplication::screenAdded, this, &PanelMirrors::later);
        connect(qGuiApp, &QGuiApplication::screenRemoved, this, [this](QScreen *screen) {
            drop(screen);
            later();
        });
        connect(&primary, &QWindow::screenChanged, this, &PanelMirrors::later);
        connect(&primary, SIGNAL(notchOnAllOutputsChanged()), this, SLOT(later()));
        later();
    }

    ~PanelMirrors() override
    {
        for (auto *screen : m_mirrors.keys())
            drop(screen);
    }

private Q_SLOTS:
    void later() { m_settle.start(); }

private:
    struct Mirror {
        QQuickWindow *window;
        QObject *owner;
    };

    void drop(QScreen *screen)
    {
        if (!m_mirrors.contains(screen))
            return;
        const auto mirror = m_mirrors.take(screen);
        mirror.window->hide();
        mirror.window->deleteLater();
        mirror.owner->deleteLater();
    }

    void rebuild()
    {
        const bool wanted = m_primary.property("notchOnAllOutputs").toBool();
        const auto screens = QGuiApplication::screens();
        for (auto *screen : m_mirrors.keys()) {
            if (!wanted || !screens.contains(screen) || screen == m_primary.screen())
                drop(screen);
        }
        if (!wanted)
            return;
        for (auto *screen : screens) {
            if (screen == m_primary.screen() || m_mirrors.contains(screen) || screen->name().isEmpty())
                continue;
            auto *owner = new QObject(this);
            auto *desktop = new Desktop(true, m_scale);
            desktop->setParent(owner);
            auto *context = new QQmlContext(m_engine.rootContext(), owner);
            context->setContextProperty(QStringLiteral("desktop"), desktop);
            auto *object = m_component.createWithInitialProperties(
                {{QStringLiteral("primary"), QVariant::fromValue(&m_primary)}}, context);
            auto *window = qobject_cast<QQuickWindow *>(object);
            if (!window) {
                qWarning() << m_component.errors();
                delete object;
                delete owner;
                return;
            }
            desktop->mirror(window, &m_desktop);
            window->setScreen(screen);
            placeRail(window, m_scale);
            m_mirrors.insert(screen, {window, owner});
            window->show();
        }
    }

    QQmlEngine &m_engine;
    QQuickWindow &m_primary;
    Desktop &m_desktop;
    qreal m_scale;
    QQmlComponent m_component;
    QHash<QScreen *, Mirror> m_mirrors;
    QTimer m_settle;
};

int main(int argc, char *argv[])
{
    QElapsedTimer startupClock; startupClock.start();
    // Qt applies this factor on top of each output's system scale. Set it before
    // platform initialization so layout, rendering and hit testing stay in sync.
    const QByteArray inheritedScale = qgetenv("QT_SCALE_FACTOR");
    bool validScale = false;
    const double scale = inheritedScale.toDouble(&validScale);
    const double interfaceScale = 1.5 * (validScale && scale > 0 ? scale : 1.0);
    qputenv("QT_SCALE_FACTOR", QByteArray::number(interfaceScale));
    // Avoid racing Wayland surface teardown in the threaded Qt Quick render loop.
    if (qEnvironmentVariableIsSet("WAYLAND_DISPLAY") && !qEnvironmentVariableIsSet("QSG_RENDER_LOOP"))
        qputenv("QSG_RENDER_LOOP", "basic");
    QGuiApplication app(argc, argv);
    // Applications launched from the dock should inherit the desktop's own scale.
    if (inheritedScale.isNull())
        qunsetenv("QT_SCALE_FACTOR");
    else
        qputenv("QT_SCALE_FACTOR", inheritedScale);
    usePrizmaTheme(app);
    app.setApplicationName(QStringLiteral("Prizma")); // Stable settings and KDE shortcut component ID.
    app.setApplicationDisplayName(QStringLiteral("Prisma"));
    app.setOrganizationName(QStringLiteral("Prizma"));
    app.setDesktopFileName(QStringLiteral("prizma-preview"));
    QStringList iconPaths = QIcon::themeSearchPaths();
    for (const QString &directory : QStandardPaths::standardLocations(QStandardPaths::GenericDataLocation)) {
        iconPaths.append(directory + QStringLiteral("/icons"));
    }
    iconPaths.removeDuplicates();
    QIcon::setThemeSearchPaths(iconPaths);
    QIcon::setThemeName(QStringLiteral("breeze"));

    QCommandLineParser parser;
    parser.addHelpOption();
    const QCommandLineOption snapshot(
        QStringLiteral("snapshot"), QStringLiteral("Render Prizma to a PNG and exit."),
        QStringLiteral("path"));
    const QCommandLineOption searchSnapshot(
        QStringLiteral("search-snapshot"), QStringLiteral("Render the application search to a PNG and exit."),
        QStringLiteral("path"));
    const QCommandLineOption snapshotMode(QStringLiteral("snapshot-mode"),
        QStringLiteral("Panel to render: dock, activity, island, island-claude, island-gemini, sessions, widgets, overview, studio, chat, tools, wallpapers, search, windows, controls, calendar, appearance, profiles, metrics or tokens."), QStringLiteral("mode"));
    const QCommandLineOption safeAppearance(QStringLiteral("safe-mode"),
        QStringLiteral("Use a plain, low-motion panel without changing saved appearance settings."));
    const QCommandLineOption normalAppearance(QStringLiteral("normal-mode"),
        QStringLiteral("Retry normal appearance after startup recovery."));
    const QCommandLineOption performanceLog(QStringLiteral("perf-log"),
        QStringLiteral("Log process CPU usage and panel frame cadence every five seconds."));
    const QCommandLineOption performanceScenario(QStringLiteral("perf-scenario"),
        QStringLiteral("Run the fixed idle and hover benchmark on offscreen Qt or Wayland."));
    const QCommandLineOption performanceLight(QStringLiteral("perf-light"), QStringLiteral("Light appearance for the isolated benchmark only."));
    const QCommandLineOption liveProbeOption(QStringLiteral("live-probe"),
        QStringLiteral("Run temporary native display checks without registering the desktop shortcut or Plasma panel bridge."));
    parser.addOptions({snapshot, searchSnapshot, snapshotMode, safeAppearance, normalAppearance,
                       performanceLog, performanceScenario, performanceLight, liveProbeOption});
    parser.process(app);
    if (parser.isSet(safeAppearance) && parser.isSet(normalAppearance)) {
        std::fputs("Prizma: choose either --safe-mode or --normal-mode.\n", stderr);
        return 2;
    }
    const bool benchmarking = parser.isSet(performanceScenario);
    const bool liveProbe = parser.isSet(liveProbeOption);
    if ((parser.isSet(performanceLight) && !benchmarking) || (benchmarking && (!PanelPerformanceScenario::isolatedProfile()
        || liveProbe || parser.isSet(snapshot) || parser.isSet(searchSnapshot) || parser.isSet(safeAppearance) || parser.isSet(normalAppearance)))) {
        std::fputs("Prizma: use scripts/compare-panel-performance.py with a private profile for benchmarking.\n", stderr);
        return 2;
    }
    if (benchmarking && QGuiApplication::platformName() != u"offscreen"
        && !QGuiApplication::platformName().startsWith(u"wayland")) {
        std::fputs("Prizma: --perf-scenario requires offscreen Qt or Wayland.\n", stderr);
        return 2;
    }
    const bool snapshotting = parser.isSet(snapshot) || parser.isSet(searchSnapshot);
    const bool rendering = snapshotting || benchmarking;
    const auto qpa = QGuiApplication::platformName();
    const auto desktopName = qEnvironmentVariable("XDG_CURRENT_DESKTOP");
    const auto bus = QDBusConnection::sessionBus();
    // Never create KDE services/layer surfaces merely because Qt is on
    // Wayland. A DBus owner query cannot activate KWin.
    const bool kwinOwner = !rendering && LinuxHostPolicy::wayland(qpa)
        && !LinuxHostPolicy::explicitlyOtherDesktop(desktopName)
        && bus.isConnected() && bus.interface()
        && bus.interface()->isServiceRegistered(QStringLiteral("org.kde.KWin")).value();
    const auto host = LinuxHostPolicy::kdeHost(qpa, desktopName, bus.isConnected(), kwinOwner);
    if (!rendering && host != LinuxHostPolicy::Host::KdeWayland) {
        std::fputs("Prizma: desktop integration requires KDE Plasma / KWin on native Wayland. "
                   "For a non-invasive visual preview on other Linux desktops, build with "
                   "-DPRIZMA_NATIVE_PREVIEW=ON and launch prizma-preview --try.\n", stderr);
        std::fprintf(stderr, "Prizma: %s.\n", LinuxHostPolicy::description(host));
        return 2;
    }
    const bool desktopSession = !rendering && host == LinuxHostPolicy::Host::KdeWayland;
    if (desktopSession && !QDBusConnection::sessionBus().registerService("app.prizma.DesktopInstance"))
        return 0;
    std::unique_ptr<QSettings> recoverySettings;
    std::unique_ptr<StartupRecovery> recovery;
    if (desktopSession && !liveProbe) {
        recoverySettings = std::make_unique<QSettings>();
        recovery = std::make_unique<StartupRecovery>(*recoverySettings,
            parser.isSet(safeAppearance) ? StartupRecovery::Request::Safe
            : parser.isSet(normalAppearance) ? StartupRecovery::Request::Retry : StartupRecovery::Request::Normal);
        if (recovery->recovering())
            std::fputs("Prizma: startup did not finish last time; using safe mode. Run --normal-mode to retry.\n", stderr);
        else if (recovery->safeMode() && !parser.isSet(safeAppearance))
            std::fputs("Prizma: could not arm recovery; using safe mode.\n", stderr);
    }
    const bool safeMode = parser.isSet(safeAppearance) || (recovery && recovery->safeMode());
    const bool trackedStartup = recovery && recovery->armed();
    const auto clearStartupMarker = [&recovery] {
        if (recovery && !recovery->finish()) std::fputs("Prizma: could not clear startup marker.\n", stderr);
    };
    if (safeMode || QSettings().value("notch/softwareRendering", false).toBool())
        QQuickWindow::setGraphicsApi(QSGRendererInterface::Software);
    const bool wayland = LinuxHostPolicy::wayland(qpa);
    const bool native = !rendering && wayland;
    const auto mode = parser.isSet(searchSnapshot) ? QStringLiteral("search")
        : parser.value(snapshotMode).isEmpty() ? QStringLiteral("activity") : parser.value(snapshotMode);

    if (desktopSession && !liveProbe && !safeMode)
        adoptNewLook();
    Desktop desktop(native, interfaceScale);
    WorkspaceLibrary library;
    IslandChat chat;
    DeviceStudio studio;
    QTimer microphoneMonitor;
    if (!rendering) {
        QObject::connect(&microphoneMonitor, &QTimer::timeout, &studio, &DeviceStudio::refreshAudio);
        microphoneMonitor.start(6000);
        QTimer::singleShot(0, &studio, &DeviceStudio::refreshAudio);
        studio.followAudio();
    }
    LiveJobs jobs(!rendering);
    UsageLimits limits(!rendering);
    ThemePackFiles themePackFiles;
    OsdFeed osd(desktopSession && !liveProbe);
    CoverArt cover;
    const auto runtimeFolder = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    Approvals approvals(desktopSession && !runtimeFolder.isEmpty() ? QDir(runtimeFolder).filePath(QStringLiteral("prizma-approvals")) : QString(),
                        QSettings().value("panel/answerApprovals", true).toBool());
    QObject::connect(&approvals, &Approvals::enabledChanged, &approvals,
                     [](bool enabled) { QSettings().setValue("panel/answerApprovals", enabled); });
    DesktopFeed feed(!rendering);
    Planner planner;
    Backup backup(QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation),
                  QStandardPaths::writableLocation(QStandardPaths::AppDataLocation), QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation));
    ProjectTools project;
    TrayItems tray(desktopSession && !liveProbe);
    QuickActions quick(desktopSession && !liveProbe);
    IconPacks iconPacks(desktopSession && !liveProbe ? QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, QStringLiteral("icons"), QStandardPaths::LocateDirectory)
                            + QStringList{QDir::homePath() + QStringLiteral("/.icons")} : QStringList(),
                        desktopSession && !liveProbe ? QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + QStringLiteral("/icon-packs") : QString());
    Translator translator(desktopSession && !liveProbe);
    WindowSwitcher switcher(desktopSession && !liveProbe && !safeMode);
    Lyrics lyrics(desktopSession && !liveProbe ? QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + QStringLiteral("/lyrics") : QString());
    EmojiBook emoji({QStandardPaths::locate(QStandardPaths::GenericDataLocation, QStringLiteral("plasma/emoji/tr.dict")),
                     QStandardPaths::locate(QStandardPaths::GenericDataLocation, QStringLiteral("plasma/emoji/en.dict"))});
    SystemUpdates updates(desktopSession && !liveProbe);
    RemoteThemeCatalog remoteThemeCatalog(RemoteThemeCatalog::buildConfig(desktopSession && !liveProbe && !safeMode));
    ReleaseUpdates releaseUpdates(ReleaseUpdates::buildConfig(desktopSession && !liveProbe));
    LiveWallpaper live(desktopSession && !liveProbe && !safeMode);
    NotchOverview overview;
    QObject::connect(&overview, &NotchOverview::weatherChanged, &live, [&] { live.updateWeatherDecoration(overview.weather()); });
    NotchTools tools;
    ProcessMonitor processes(desktopSession && !rendering && !liveProbe && !safeMode);
    processes.setBlocked(tools.clipboardPrivate() || tools.presentationMode());
    QObject::connect(&tools, &NotchTools::clipboardPrivacyChanged, &processes, [&] {
        processes.setBlocked(tools.clipboardPrivate() || tools.presentationMode());
    });
    std::unique_ptr<FileSuggestions> fileSuggestions;
    if (desktopSession && !liveProbe && !safeMode)
        fileSuggestions = std::make_unique<FileSuggestions>();
    std::unique_ptr<OrganizerFolderListing> organizerFolderListing;
    if (fileSuggestions) {
        organizerFolderListing = std::make_unique<OrganizerFolderListing>();
        const auto folderGuard = [&tools, listing = organizerFolderListing.get()] {
            listing->setBlocked(tools.clipboardPrivate() || tools.presentationMode());
        };
        QObject::connect(&tools, &NotchTools::clipboardPrivacyChanged, organizerFolderListing.get(), folderGuard);
        folderGuard();
    }
    if (fileSuggestions) {
        const auto guard = [&tools, watcher = fileSuggestions.get()] {
            watcher->setPresentationMode(tools.clipboardPrivate() || tools.presentationMode());
        };
        QObject::connect(&tools, &NotchTools::clipboardPrivacyChanged, fileSuggestions.get(), guard);
        guard();
    }
    // No listener until a local user toggles this for the current session.
    const bool kdeAgentSupport = desktopSession && !liveProbe && !safeMode && wayland
        && qEnvironmentVariable("XDG_CURRENT_DESKTOP").split(':').contains("KDE", Qt::CaseInsensitive);
    PanelAgentControl agentControl(kdeAgentSupport, QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation));
    agentControl.setBlocked(tools.clipboardPrivate() || tools.presentationMode());
    QObject::connect(&tools, &NotchTools::clipboardPrivacyChanged, &agentControl, [&] {
        agentControl.setBlocked(tools.clipboardPrivate() || tools.presentationMode());
    });
    QObject::connect(&app, &QCoreApplication::aboutToQuit, &agentControl, &PanelAgentControl::disable);
    WallpaperPalette wallpaper;
    PanelSession session(!rendering);
    KeyboardLayouts keyboardLayouts(desktopSession && !rendering && !liveProbe && !safeMode);
    const auto memoryAppsPrivacy = [&] {
        session.setMemoryAppsBlocked(!desktopSession || liveProbe || safeMode || tools.clipboardPrivate() || tools.presentationMode());
    };
    QObject::connect(&tools, &NotchTools::clipboardPrivacyChanged, &session, memoryAppsPrivacy);
    memoryAppsPrivacy();
    QObject::connect(&studio, &DeviceStudio::inputLevelChanged, &session, &PanelSession::microphoneEvent);
    QTimer volumeEvents;
    volumeEvents.setSingleShot(true);
    volumeEvents.setInterval(24);
    QObject::connect(&studio, &DeviceStudio::outputLevelChanged, &session, [&volumeEvents] {
        if (!volumeEvents.isActive()) volumeEvents.start();
    });
    QObject::connect(&volumeEvents, &QTimer::timeout, &session, &PanelSession::refreshVolume);
    TokenUsage tokens(!rendering || mode == u"tokens", !rendering);
    LayoutProfiles profiles(!rendering || (wayland && mode == u"windows"));
    PromptNotifications promptNotifications(tokens, profiles, !rendering, liveProbe || safeMode || tools.clipboardPrivate() || tools.presentationMode());
    QObject::connect(&tools, &NotchTools::clipboardPrivacyChanged, &promptNotifications, [&] {
        promptNotifications.setAgentFeedBlocked(liveProbe || safeMode || tools.clipboardPrivate() || tools.presentationMode());
    });
    ClipboardHistory clips(desktopSession && !liveProbe, [&profiles] { return profiles.foregroundApp(); });
    QObject::connect(&tools, &NotchTools::clipboardPrivacyChanged, &clips, [&tools, &clips] {
        clips.setBlocked(tools.clipboardPrivate() || tools.presentationMode());
    });
    FileSearch files(desktopSession && !rendering && !liveProbe && !safeMode ? QDir::homePath() : QString());
    const auto fileSearchPrivacy = [&] { files.setBlocked(tools.clipboardPrivate() || tools.presentationMode()); };
    QObject::connect(&tools, &NotchTools::clipboardPrivacyChanged, &files, fileSearchPrivacy);
    fileSearchPrivacy();
    ExchangeRates rates(desktopSession && !liveProbe);
    GameMode game(desktopSession && !liveProbe);
    Sensors sensors(!benchmarking);
    BatteryInfo battery(desktopSession && !liveProbe);
    ScreenTools screenTools(desktopSession && !liveProbe && !safeMode);
    const auto screenPrivacy = [&] { screenTools.setBlocked(tools.clipboardPrivate() || tools.presentationMode()); };
    QObject::connect(&tools, &NotchTools::clipboardPrivacyChanged, &screenTools, screenPrivacy);
    screenPrivacy();
    ScreenRecorder recorder(desktopSession && !liveProbe);
    RecentFolder downloads(desktopSession && !liveProbe ? QStandardPaths::writableLocation(QStandardPaths::DownloadLocation) : QString());
    VideoDownload videoDownload(QStandardPaths::writableLocation(QStandardPaths::DownloadLocation), desktopSession && !rendering && !liveProbe && !safeMode);
    const auto videoPrivacy = [&] { videoDownload.setBlocked(tools.clipboardPrivate() || tools.presentationMode()); };
    QObject::connect(&tools, &NotchTools::clipboardPrivacyChanged, &videoDownload, videoPrivacy);
    videoPrivacy();
    Notes notes(desktopSession && !liveProbe
        ? QDir(QStandardPaths::writableLocation(QStandardPaths::AppDataLocation)).filePath(QStringLiteral("notes.json")) : QString());
    QObject::connect(&profiles, &LayoutProfiles::fullscreenChanged, &game, [&] { game.setFullscreenApp(profiles.fullscreenApp()); });
    const bool logging = desktopSession && !liveProbe;
    DayLog day(logging ? QDir(QStandardPaths::writableLocation(QStandardPaths::AppDataLocation)).filePath(QStringLiteral("day.json")) : QString(),
               QSettings().value("panel/dayLog", true).toBool());
    TimeLimits timeLimits(logging ? QDir(QStandardPaths::writableLocation(QStandardPaths::AppDataLocation)).filePath(QStringLiteral("limits.json")) : QString());
    QObject::connect(&profiles, &LayoutProfiles::foregroundChanged, &timeLimits, [&] { timeLimits.setForeground(profiles.foregroundApp(), profiles.foregroundTitle()); });
    Dictation dictation(logging ? QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + QStringLiteral("/speech") : QString());
    DiskSpace disk(logging ? QDir::homePath() : QString());
    AppRemoval removal(logging);
    QObject::connect(&day, &DayLog::enabledChanged, &day, [](bool enabled) { QSettings().setValue("panel/dayLog", enabled); });
    QObject::connect(&profiles, &LayoutProfiles::foregroundChanged, &day,
                     [&] { day.setForeground(profiles.foregroundApp(), profiles.foregroundProject()); });
    if (logging) {
        // Five minutes without a key or the pointer; a playing video keeps the computer awake and still counts.
        auto *idle = KIdleTime::instance();
        idle->addIdleTimeout(std::chrono::minutes(5));
        QObject::connect(idle, &KIdleTime::timeoutReached, &day, [&day, &timeLimits, idle] {
            day.setIdle(true);
            timeLimits.setIdle(true);
            idle->catchNextResumeEvent();
        });
        QObject::connect(idle, &KIdleTime::resumingFromIdle, &day, [&day, &timeLimits] { day.setIdle(false); timeLimits.setIdle(false); });
        QDBusConnection::sessionBus().connect(QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("/ScreenSaver"),
            QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("ActiveChanged"), &day, SLOT(setLocked(bool)));
        QDBusConnection::sessionBus().connect(QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("/ScreenSaver"),
            QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("ActiveChanged"), &timeLimits, SLOT(setLocked(bool)));
    }
    QObject::connect(&tokens, &TokenUsage::activityChanged, &profiles, [&] {
        profiles.setPromptActivities(tokens.activities());
    });
    SteamLibrary steam(!rendering);
    OutputMeter outputMeter(!rendering);
    QObject::connect(&studio, &DeviceStudio::audioChanged, &outputMeter,
                     [&studio, &outputMeter, output = QString()]() mutable {
        const auto current = studio.audio().value("output").toString();
        if (current.isEmpty() || current == output) return;
        if (!output.isEmpty()) outputMeter.outputChanged();
        output = current;
    });
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty("prizmaOutputMeter", &outputMeter);
    engine.rootContext()->setContextProperty("prizmaSteam", &steam);
    engine.rootContext()->setContextProperty(QStringLiteral("prizmaSafeMode"), safeMode);
    engine.rootContext()->setContextProperty("prizmaDeviceStudio", &studio);
    engine.rootContext()->setContextProperty("prizmaDesktopFeed", &feed);
    engine.rootContext()->setContextProperty("prizmaPlanner", &planner);
    engine.rootContext()->setContextProperty("prizmaJobs", &jobs);
    engine.rootContext()->setContextProperty("prizmaLimits", &limits);
    engine.rootContext()->setContextProperty("prizmaThemePackFiles", &themePackFiles);
    engine.rootContext()->setContextProperty("prizmaAgentControl", &agentControl);
    engine.rootContext()->setContextProperty("prizmaOsd", &osd);
    engine.rootContext()->setContextProperty("prizmaCover", &cover);
    engine.rootContext()->setContextProperty("prizmaClips", &clips);
    engine.rootContext()->setContextProperty("prizmaFiles", &files);
    engine.rootContext()->setContextProperty("prizmaRates", &rates);
    engine.rootContext()->setContextProperty("prizmaGame", &game);
    engine.rootContext()->setContextProperty("prizmaDay", &day);
    engine.rootContext()->setContextProperty("prizmaTimeLimits", &timeLimits);
    engine.rootContext()->setContextProperty("prizmaDictation", &dictation);
    engine.rootContext()->setContextProperty("prizmaDisk", &disk);
    engine.rootContext()->setContextProperty("prizmaRemoval", &removal);
    engine.rootContext()->setContextProperty("prizmaBattery", &battery);
    engine.rootContext()->setContextProperty("prizmaScreenTools", &screenTools);
    engine.rootContext()->setContextProperty("prizmaNotes", &notes);
    engine.rootContext()->setContextProperty("prizmaSensors", &sensors);
    engine.rootContext()->setContextProperty("prizmaProcesses", &processes);
    engine.rootContext()->setContextProperty("prizmaRecorder", &recorder);
    engine.rootContext()->setContextProperty("prizmaDownloads", &downloads);
    engine.rootContext()->setContextProperty("prizmaVideoDownload", &videoDownload);
    engine.rootContext()->setContextProperty("prizmaBackup", desktopSession && !liveProbe ? &backup : nullptr);
    engine.rootContext()->setContextProperty("prizmaApprovals", &approvals);
    engine.rootContext()->setContextProperty("prizmaProject", &project);
    engine.rootContext()->setContextProperty("prizmaIconPacks", &iconPacks);
    engine.rootContext()->setContextProperty("prizmaTray", &tray);
    engine.rootContext()->setContextProperty("prizmaQuick", &quick);
    engine.rootContext()->setContextProperty("prizmaTranslator", &translator);
    engine.rootContext()->setContextProperty("prizmaLyrics", &lyrics);
    engine.rootContext()->setContextProperty("prizmaEmoji", &emoji);
    engine.rootContext()->setContextProperty("prizmaUpdates", &updates);
    engine.rootContext()->setContextProperty("prizmaReleaseUpdates", &releaseUpdates);
    engine.rootContext()->setContextProperty("prizmaRemoteThemeCatalog", &remoteThemeCatalog);
    engine.rootContext()->setContextProperty("prizmaLive", desktopSession && !liveProbe && !safeMode ? &live : nullptr);
    engine.rootContext()->setContextProperty("prizmaShots", nullptr);
    engine.rootContext()->setContextProperty("prizmaSnap", nullptr);
    engine.rootContext()->setContextProperty("prizmaGif", nullptr);
    engine.rootContext()->setContextProperty("prizmaSwitcher", desktopSession && !liveProbe && !safeMode ? &switcher : nullptr);
    engine.rootContext()->setContextProperty(QStringLiteral("prizmaChat"), &chat);
    engine.rootContext()->setContextProperty(QStringLiteral("desktop"), &desktop);
    engine.rootContext()->setContextProperty(QStringLiteral("prizmaWorkspaceLibrary"), &library);
    engine.rootContext()->setContextProperty(QStringLiteral("prizmaOverview"), &overview);
    engine.rootContext()->setContextProperty(QStringLiteral("notchTools"), &tools);
    engine.rootContext()->setContextProperty("prizmaFileSuggestions", fileSuggestions.get());
    engine.rootContext()->setContextProperty("prizmaOrganizerFolderListing", organizerFolderListing.get());
    engine.rootContext()->setContextProperty(QStringLiteral("prizmaWallpaper"), &wallpaper);
    engine.rootContext()->setContextProperty(QStringLiteral("prizmaSession"), &session);
    engine.rootContext()->setContextProperty(QStringLiteral("prizmaKeyboard"), &keyboardLayouts);
    engine.rootContext()->setContextProperty(QStringLiteral("prizmaTokens"), &tokens);
    engine.rootContext()->setContextProperty(QStringLiteral("prizmaLayouts"), &profiles);
    WindowIcons windowIcons(desktopSession ? QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + QStringLiteral("/window-icons") : QString());
    desktop.useWindowIcons(&windowIcons);
    profiles.setWindowNaming([&desktop](const QVariantMap &window) { return desktop.nameWindow(window); });
    engine.rootContext()->setContextProperty(QStringLiteral("prizmaPromptNotifications"), &promptNotifications);
    engine.addImageProvider(QStringLiteral("desktop-icons"), new DesktopIcons);
    engine.addImageProvider(QStringLiteral("window-previews"), new WindowPreviews(native));
    engine.load(QUrl(QStringLiteral("qrc:/panel/Main.qml")));
    const auto qmlReadyMs = startupClock.elapsed();
    if (engine.rootObjects().isEmpty()) {
        return 1;
    }

    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst());
    if (!window) {
        return 1;
    }
    desktop.attach(window);
    if (native && desktopSession && !liveProbe) {
        if (!safeMode) {
            auto *shots = new ShotEditor(engine, window, interfaceScale, window);
            shots->setBlocked(!tools.stashAvailable());
            QObject::connect(&tools, &NotchTools::clipboardPrivacyChanged, shots,
                             [&tools, shots] { shots->setBlocked(!tools.stashAvailable()); });
            engine.rootContext()->setContextProperty("prizmaShots", shots);
        }
        if (!safeMode)
            engine.rootContext()->setContextProperty("prizmaSnap", new SnapZones(&engine, interfaceScale, window));
        engine.rootContext()->setContextProperty("prizmaGif", new GifRecorder(&engine, interfaceScale, window));
        // Nobody sees the wallpaper behind a game or a window that fills the display, and on battery it only costs.
        const auto rest = [&live, &profiles, &session, &game] {
            QStringList corners;
            auto hidden = profiles.fullscreenOutputs();
            if (profiles.coveredOutputs().contains(profiles.maximizedOutput()))
                hidden.append(profiles.maximizedOutput());
            for (const auto *screen : QGuiApplication::screens()) {
                if (hidden.contains(screen->name()))
                    corners.append(QStringLiteral("%1,%2").arg(screen->geometry().x()).arg(screen->geometry().y()));
            }
            const auto readings = session.metrics();
            const bool battery = readings.value("battery", -1).toInt() >= 0 && !readings.value("charging").toBool()
                && !readings.value("plugged").toBool() && !readings.value("full").toBool();
            live.pause(corners, battery || game.active());
        };
        QObject::connect(&profiles, &LayoutProfiles::fullscreenChanged, &live, rest);
        QObject::connect(&profiles, &LayoutProfiles::coveredOutputsChanged, &live, rest);
        QObject::connect(&profiles, &LayoutProfiles::maximizedOutputChanged, &live, rest);
        QObject::connect(&session, &PanelSession::metricsChanged, &live, rest);
        QObject::connect(&game, &GameMode::activeChanged, &live, rest);
    }
    if (liveProbe) {
        QObject::connect(window, &QWindow::screenChanged, window, [](QScreen *screen) {
            if (screen) std::fprintf(stderr, "Prizma live probe active output: %s\n", qPrintable(screen->name()));
        });
        QObject::connect(&app, &QGuiApplication::screenAdded, window, [](QScreen *screen) {
            std::fprintf(stderr, "Prizma live probe output added: %s\n", qPrintable(screen->name()));
        });
        QObject::connect(&app, &QGuiApplication::screenRemoved, window, [](QScreen *screen) {
            std::fprintf(stderr, "Prizma live probe output removed: %s\n", qPrintable(screen->name()));
        });
        auto *probeTimer = new QTimer(window);
        auto previous = std::make_shared<QString>();
        QObject::connect(probeTimer, &QTimer::timeout, window, [window, previous] {
            const auto value = window->property("monitorSuggestedProfileId").toString();
            if (std::exchange(*previous, value) != value)
                std::fprintf(stderr, "Prizma live probe suggestion active: %s\n", value.isEmpty() ? "false" : "true");
        });
        probeTimer->start(200);
    }
    if (benchmarking) {
        window->setProperty("lowEffects", parser.isSet(performanceLight));
        new PanelPerformanceScenario(*window, startupClock, qmlReadyMs);
    }
    else if (parser.isSet(performanceLog))
        new PanelPerformance(*window, true, window);
    auto *captureWindow = window;
    if (!rendering || (snapshotting && mode == u"dock")) {
        const auto *docks = new DockManager(engine, *window, native);
        if (!docks->valid())
            return 1;
        if (rendering && docks->primaryDock())
            captureWindow = docks->primaryDock();
    }
    wallpaper.setScreen(window->screen());
    QObject::connect(window, &QWindow::screenChanged, &wallpaper, &WallpaperPalette::setScreen);
    if (native) {
        // Unplugging a display closes its surfaces; that must not end the panel.
        app.setQuitOnLastWindowClosed(false);
        placeRail(window, interfaceScale);
        new PopupPlacement(interfaceScale, &app);
        new PanelMirrors(engine, *window, desktop, interfaceScale);
        // Leave in order when the session or a new version asks us to, so borrowed settings are given back.
        KSignalHandler::self()->watchSignal(SIGTERM);
        KSignalHandler::self()->watchSignal(SIGINT);
        QObject::connect(KSignalHandler::self(), &KSignalHandler::signalReceived, &app, [] { QCoreApplication::quit(); });
        // Destroying registered actions releases the grabs without erasing
        // user bindings. Recreate them with KGlobalAccel autoload on return.
        auto *owner = new QObject(&desktop);
        // This one explicitly enabled replay action has its own lifetime.
        // Keep every other global action released in a game; readiness excludes
        // private/safe mode, stale buffer setup and a stopped replay process.
        const auto syncMomentShortcut = [owner, &game, window, liveProbe] {
            const bool wanted = !liveProbe && (!game.active() || window->property("momentReady").toBool());
            auto *existing = owner->findChild<QAction *>(QStringLiteral("prizma-moment"), Qt::FindDirectChildrenOnly);
            if (wanted == (existing != nullptr)) return;
            if (!wanted) {
                delete existing;
                return;
            }
            auto *action = new QAction(QCoreApplication::translate("Prizma", "Prizma son anı kaydet"), owner);
            action->setObjectName(QStringLiteral("prizma-moment"));
            if (KGlobalAccel::setGlobalShortcut(action, QKeySequence(Qt::META | Qt::SHIFT | Qt::Key_B)))
                QObject::connect(action, &QAction::triggered, window, [window, &game] {
                    if (!game.active() || window->property("momentReady").toBool())
                        QMetaObject::invokeMethod(window, "saveMoment");
                });
        };
        const auto syncShortcuts = [owner, &desktop, &game, window, liveProbe] {
            delete owner->findChild<QObject *>(QStringLiteral("shortcutBindings"), Qt::FindDirectChildrenOnly);
            if (game.active()) return;
            auto *bindings = new QObject(owner);
            bindings->setObjectName(QStringLiteral("shortcutBindings"));
            auto *palette = new QAction(QCoreApplication::translate("Prizma", "Prizma komut paleti"), bindings);
            palette->setObjectName(QStringLiteral("prizma-command-palette"));
            if (!liveProbe && KGlobalAccel::setGlobalShortcut(palette, QKeySequence(Qt::META | Qt::SHIFT | Qt::Key_K)))
                QObject::connect(palette, &QAction::triggered, &desktop, &Desktop::openPaletteShortcut);
            auto *clips = new QAction(QCoreApplication::translate("Prizma", "Prizma pano geçmişi"), bindings);
            clips->setObjectName(QStringLiteral("prizma-clipboard-history"));
            // Meta+V stays with Plasma's own clipboard menu.
            if (!liveProbe && KGlobalAccel::setGlobalShortcut(clips, QKeySequence(Qt::META | Qt::SHIFT | Qt::Key_V)))
                QObject::connect(clips, &QAction::triggered, &desktop, &Desktop::openClipboardShortcut);
            const struct { const char *id, *label, *method; Qt::Key key; } extras[] = {
                {"prizma-pick-color", QT_TRANSLATE_NOOP("Prizma", "Prizma renk seçici"), "pickColor", Qt::Key_C},
                {"prizma-copy-text", QT_TRANSLATE_NOOP("Prizma", "Prizma ekrandaki yazıyı kopyala"), "copyScreenText", Qt::Key_T},
                {"prizma-notes", QT_TRANSLATE_NOOP("Prizma", "Prizma notlar"), "openNotes", Qt::Key_N},
                {"prizma-record", QT_TRANSLATE_NOOP("Prizma", "Prizma ekran kaydı"), "toggleRecording", Qt::Key_R},
                {"prizma-emoji", QT_TRANSLATE_NOOP("Prizma", "Prizma emoji ve simgeler"), "openEmoji", Qt::Key_E},
                {"prizma-game", QT_TRANSLATE_NOOP("Prizma", "Prizma oyun paneli"), "openGame", Qt::Key_G},
                {"prizma-snip", QT_TRANSLATE_NOOP("Prizma", "Prizma alan yakala ve düzenle"), "snip", Qt::Key_X},
                {"prizma-dictate", QT_TRANSLATE_NOOP("Prizma", "Prizma konuşarak yaz"), "dictate", Qt::Key_Space},
                {"prizma-code", QT_TRANSLATE_NOOP("Prizma", "Prizma karekod oku"), "readCode", Qt::Key_Q},
                {"prizma-gif", QT_TRANSLATE_NOOP("Prizma", "Prizma GIF kaydı"), "toggleGif", Qt::Key_F},
                {"prizma-translate", QT_TRANSLATE_NOOP("Prizma", "Prizma seçili metni çevir"), "openTranslate", Qt::Key_D}};
            for (const auto &extra : extras) {
                auto *action = new QAction(QCoreApplication::translate("Prizma", extra.label), bindings);
                action->setObjectName(QString::fromLatin1(extra.id));
                if (!liveProbe && KGlobalAccel::setGlobalShortcut(action, QKeySequence(Qt::META | Qt::SHIFT | extra.key)))
                    QObject::connect(action, &QAction::triggered, window, [window, method = extra.method] { QMetaObject::invokeMethod(window, method); });
            }
        };
        QObject::connect(&game, &GameMode::activeChanged, &desktop, syncShortcuts);
        syncShortcuts();
        // Observe readiness, not canSaveMoment: a pending save must not
        // unregister/re-register the grab. No readiness signal means no
        // in-game exception can be enabled.
        auto *momentObserver = new PropertyObserver(syncMomentShortcut, owner);
        const auto readyConnection = QObject::connect(window, SIGNAL(momentReadyChanged()), momentObserver, SLOT(notify()));
        if (readyConnection) {
            QObject::connect(&game, &GameMode::activeChanged, owner, syncMomentShortcut);
            syncMomentShortcut();
        }
    }
    if (snapshotting && !benchmarking) {
        if (mode == u"island" || mode == u"island-claude" || mode == u"island-gemini") {
            const auto now = QDateTime::currentMSecsSinceEpoch();
            const bool claude = mode == u"island-claude";
            const bool gemini = mode == u"island-gemini";
            window->setProperty("previewPrompt", QVariantMap{{"source", gemini ? "Gemini CLI" : claude ? "Claude Code" : "Codex"},
                {"project", "Prizma"}, {"phase", claude ? "writing" : "tools"}, {"active", true},
                {"started", now - 83000}, {"updated", now}, {"planDone", gemini ? 0 : 3}, {"planTotal", gemini ? 0 : 5}});
        } else if (mode == u"sessions") {
            const auto now = QDateTime::currentMSecsSinceEpoch();
            window->setProperty("previewActivities", QVariantList{
                QVariantMap{{"source", "Claude Code"}, {"project", "Prizma"}, {"phase", "approval"},
                            {"active", true}, {"started", now - 60000}, {"updated", now}},
                QVariantMap{{"source", "Codex"}, {"project", "Masaüstü"}, {"phase", "tools"},
                            {"active", true}, {"started", now - 23000}, {"updated", now}},
                QVariantMap{{"source", "Gemini CLI"}, {"project", "Tasarım"}, {"phase", "writing"},
                            {"active", true}, {"started", now - 15000}, {"updated", now}},
            });
            window->setProperty("mode", mode);
        } else {
            window->setProperty("mode", mode);
        }
        const QString path = parser.isSet(searchSnapshot) ? parser.value(searchSnapshot) : parser.value(snapshot);
        const int delay = parser.isSet(performanceLog) ? 5700 : 450;
        QTimer::singleShot(delay, captureWindow, [captureWindow, path, &app] {
            const QImage image = captureWindow->grabWindow();
            app.exit(!image.isNull() && image.save(path) ? 0 : 1);
        });
    }
    if (captureWindow == window)
        window->show();
    // The session bus releases the name even after a crash or SIGKILL.
    if (desktopSession && !liveProbe && QDBusConnection::sessionBus().registerService("app.prizma.DesktopPanels")) {
        auto *watcher = new QDBusServiceWatcher("org.kde.plasmashell", QDBusConnection::sessionBus(),
            QDBusServiceWatcher::WatchForRegistration, &app);
        QObject::connect(watcher, &QDBusServiceWatcher::serviceRegistered, &app, attachPanelBridges);
        attachPanelBridges();
    }
    if (trackedStartup) {
        QTimer::singleShot(4000, window, [window] { QMetaObject::invokeMethod(window, "offerTour"); });
        QObject::connect(&app, &QCoreApplication::aboutToQuit, &app, clearStartupMarker);
        QTimer::singleShot(15000, &app, clearStartupMarker);
    }
    return app.exec();
}

#include "main.moc"
