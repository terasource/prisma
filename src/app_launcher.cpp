#include "app_launcher.h"

#include <QJsonArray>
#include <QStringList>

#include <memory>

struct ActivationContext {
    GAppLaunchContext parent;
};

struct ActivationContextClass {
    GAppLaunchContextClass parent;
};

G_DEFINE_TYPE(ActivationContext, activation_context, G_TYPE_APP_LAUNCH_CONTEXT)

static void activation_context_class_init(ActivationContextClass *klass)
{
    G_APP_LAUNCH_CONTEXT_CLASS(klass)->get_startup_notify_id = [](GAppLaunchContext *context, GAppInfo *, GList *) {
        return g_strdup(static_cast<const char *>(g_object_get_data(G_OBJECT(context), "activation-token")));
    };
}

static void activation_context_init(ActivationContext *) {}

namespace {
using DesktopApp = std::unique_ptr<GDesktopAppInfo, decltype(&g_object_unref)>;
using LaunchContext = std::unique_ptr<GAppLaunchContext, decltype(&g_object_unref)>;

QString appKey(QString key)
{
    if (key.endsWith(u".desktop", Qt::CaseInsensitive)) {
        key.chop(8);
    }
    return key.toCaseFolded();
}

DesktopApp applicationById(const QString &id)
{
    GDesktopAppInfo *entry = nullptr;
    if (id.endsWith(u".desktop", Qt::CaseInsensitive) && !id.contains(u'/') && !id.startsWith(u'.')) {
        entry = g_desktop_app_info_new(id.toUtf8().constData());
        if (entry && g_desktop_app_info_get_is_hidden(entry)) {
            g_object_unref(entry);
            entry = nullptr;
        }
    }
    return DesktopApp(entry, g_object_unref);
}

DesktopApp resolveApplication(const QString &desktopId, const QString &app)
{
    if (auto exact = applicationById(desktopId)) {
        return exact;
    }
    if (auto exact = applicationById(app + QStringLiteral(".desktop"))) {
        return exact;
    }

    const auto needle = appKey(app);
    if (needle.isEmpty()) {
        return DesktopApp(nullptr, g_object_unref);
    }
    const auto desktopKey = appKey(desktopId);
    QStringList byId;
    QStringList byClass;
    GList *applications = g_app_info_get_all();
    for (GList *item = applications; item; item = item->next) {
        if (!G_IS_DESKTOP_APP_INFO(item->data)) {
            continue;
        }
        auto *entry = G_DESKTOP_APP_INFO(item->data);
        const auto id = QString::fromUtf8(g_app_info_get_id(G_APP_INFO(entry)));
        if (id.isEmpty() || g_desktop_app_info_get_is_hidden(entry)) {
            continue;
        }
        if (const auto key = appKey(id); key == needle || key == desktopKey) {
            byId.append(id);
        } else if (appKey(QString::fromUtf8(g_desktop_app_info_get_startup_wm_class(entry))) == needle) {
            byClass.append(id);
        }
    }
    g_list_free_full(applications, g_object_unref);
    byId.removeDuplicates();
    byClass.removeDuplicates();
    if (byId.size() == 1) {
        return applicationById(byId.constFirst());
    }
    if (byId.isEmpty() && byClass.size() == 1) {
        return applicationById(byClass.constFirst());
    }
    return DesktopApp(nullptr, g_object_unref);
}

LaunchContext launchContext(const QString &token)
{
    auto *context = G_APP_LAUNCH_CONTEXT(g_object_new(activation_context_get_type(), nullptr));
    if (!token.isEmpty()) {
        const auto encoded = token.toUtf8();
        g_object_set_data_full(G_OBJECT(context), "activation-token", g_strdup(encoded.constData()), g_free);
        g_app_launch_context_setenv(context, "XDG_ACTIVATION_TOKEN", encoded.constData());
    }
    return LaunchContext(context, g_object_unref);
}
}

bool launchDesktopApplication(GDesktopAppInfo *application, const QString &activationToken)
{
    const auto context = launchContext(activationToken);
    GError *error = nullptr;
    const bool launched = g_app_info_launch(G_APP_INFO(application), nullptr, context.get(), &error);
    if (error) {
        qWarning("Application launch failed: %s", error->message);
        g_error_free(error);
    }
    return launched;
}

bool openWithDesktopApplication(GDesktopAppInfo *application, const QString &activationToken, const QList<QUrl> &files)
{
    const auto context = launchContext(activationToken);
    QList<QByteArray> addresses;
    for (const auto &file : files)
        addresses.append(file.toEncoded());
    GList *list = nullptr;
    for (const auto &address : std::as_const(addresses))
        list = g_list_append(list, const_cast<char *>(address.constData()));
    GError *error = nullptr;
    const bool launched = list && g_app_info_launch_uris(G_APP_INFO(application), list, context.get(), &error);
    g_list_free(list);
    if (error) {
        qWarning("Opening files failed: %s", error->message);
        g_error_free(error);
    }
    return launched;
}

QJsonObject launchProfileApplication(const QString &desktopId, const QString &app, bool anotherWindow)
{
    const auto application = resolveApplication(desktopId, app);
    if (!application) {
        return {{"started", false}};
    }
    QStringList aliases{
        appKey(QString::fromUtf8(g_app_info_get_id(G_APP_INFO(application.get())))),
        appKey(QString::fromUtf8(g_desktop_app_info_get_startup_wm_class(application.get()))),
    };
    aliases.removeAll(QString());
    aliases.removeDuplicates();

    bool started = false;
    if (!anotherWindow) {
        started = launchDesktopApplication(application.get(), {});
    } else {
        const auto actions = g_desktop_app_info_list_actions(application.get());
        for (auto action = actions; action && *action; ++action) {
            auto actionName = QString::fromUtf8(*action).toCaseFolded();
            actionName.remove(u'-').remove(u'_');
            if (actionName == u"newwindow") {
                const auto context = launchContext({});
                g_desktop_app_info_launch_action(application.get(), *action, context.get());
                started = true;
                break;
            }
        }
    }
    return {{"started", started}, {"aliases", QJsonArray::fromStringList(aliases)}};
}
