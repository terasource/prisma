#include "linux_x11.h"
#include "linux_x11_policy.h"

#include <QCoreApplication>
#include <QGuiApplication>
#include <QHash>
#include <QSet>
#include <QUuid>
#include <QThread>
#include <mutex>
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <xcb/xcb.h>
#include <xcb/randr.h>
#include <cstdlib>
#include <memory>
#include <cstring>

namespace {
template<class T> using Reply = std::unique_ptr<T, decltype(&std::free)>;
template<class T> Reply<T> owned(T *value) { return Reply<T>(value, &std::free); }

// A separate connection owns the lifecycle subscriptions. Never consume
// Qt's events or set masks on Qt's connection.
class Backend {
public:
    Backend()
    {
        auto *native = qGuiApp->nativeInterface<QNativeInterface::QX11Application>();
        if (!native || !native->display()) return;
        int screen = 0;
        c = xcb_connect(XDisplayString(native->display()), &screen);
        if (!c || xcb_connection_has_error(c)) return;
        auto it = xcb_setup_roots_iterator(xcb_get_setup(c));
        while (screen-- > 0 && it.rem) xcb_screen_next(&it);
        if (it.rem) root = it.data->root;
    }
    ~Backend() { if (c) xcb_disconnect(c); }
    bool connected() const { return c && root && !xcb_connection_has_error(c); }

    xcb_atom_t atom(const QByteArray &name)
    {
        if (atoms.contains(name)) return atoms.value(name);
        auto result = owned(xcb_intern_atom_reply(c, xcb_intern_atom(c, 1, name.size(), name.constData()), nullptr));
        const xcb_atom_t id = result ? result->atom : xcb_atom_t(XCB_ATOM_NONE);
        if (id) atoms.insert(name, id);
        return id;
    }
    QByteArray property(xcb_window_t id, xcb_atom_t key, xcb_atom_t type, uint8_t format, uint32_t words = 4096)
    {
        if (!key || !type) return {};
        auto result = owned(xcb_get_property_reply(c, xcb_get_property(c, 0, id, key, type, 0, words), nullptr));
        if (!result || result->type != type || result->format != format || result->bytes_after) return {};
        return QByteArray(static_cast<const char *>(xcb_get_property_value(result.get())),
                          xcb_get_property_value_length(result.get()));
    }
    QList<uint32_t> values(xcb_window_t id, xcb_atom_t key, xcb_atom_t type)
    {
        const auto bytes = property(id, key, type, 32);
        QList<uint32_t> result;
        for (qsizetype i = 0; i + 4 <= bytes.size(); i += 4) {
            uint32_t value;
            std::memcpy(&value, bytes.constData() + i, 4);
            result.append(value);
        }
        return result;
    }
    QList<uint32_t> values(xcb_window_t id, const QByteArray &key, xcb_atom_t type)
    { return values(id, atom(key), type); }
    uint32_t single(xcb_window_t id, const QByteArray &key, xcb_atom_t type, uint32_t fallback = 0)
    {
        const auto list = values(id, key, type);
        return list.size() == 1 ? list.first() : fallback;
    }
    void drain()
    {
        while (auto event = owned(xcb_poll_for_event(c))) {
            if ((event->response_type & 0x7f) == XCB_DESTROY_NOTIFY) {
                const auto id = reinterpret_cast<xcb_destroy_notify_event_t *>(event.get())->window;
                generations.remove(id);
                if (id == wm) { wm = 0; generations.clear(); }
            }
        }
    }
    bool watch(xcb_window_t id)
    {
        if (generations.contains(id)) return true;
        const uint32_t mask = XCB_EVENT_MASK_STRUCTURE_NOTIFY;
        const auto error = owned(xcb_request_check(c, xcb_change_window_attributes_checked(c, id, XCB_CW_EVENT_MASK, &mask)));
        if (error) return false;
        generations.insert(id, QUuid::createUuid().toString(QUuid::WithoutBraces));
        return true;
    }
    bool supports(const QByteArray &name) { const auto id = atom(name); return id && supported.contains(id); }
    bool refreshWm()
    {
        if (!connected()) return false;
        drain();
        const auto candidate = single(root, "_NET_SUPPORTING_WM_CHECK", XCB_ATOM_WINDOW);
        if (!candidate || candidate == root || single(candidate, "_NET_SUPPORTING_WM_CHECK", XCB_ATOM_WINDOW) != candidate) {
            wm = 0; generations.clear(); return false;
        }
        if (candidate != wm) { generations.clear(); wm = candidate; }
        if (!watch(wm)) { wm = 0; generations.clear(); return false; }
        const auto hints = values(root, "_NET_SUPPORTED", XCB_ATOM_ATOM);
        supported = QSet<uint32_t>(hints.begin(), hints.end());
        return supports("_NET_SUPPORTING_WM_CHECK") && supports("_NET_CLIENT_LIST") && supports("_NET_WM_STATE")
            && supports("_NET_WM_DESKTOP") && supports("_NET_CURRENT_DESKTOP")
            && supports("_NET_ACTIVE_WINDOW");
    }
    QList<uint32_t> clients() { return values(root, "_NET_CLIENT_LIST", XCB_ATOM_WINDOW); }
    QList<LinuxX11Policy::Output> outputs()
    {
        QList<LinuxX11Policy::Output> result;
        const auto *extension = xcb_get_extension_data(c, &xcb_randr_id);
        if (!extension || !extension->present) return result;
        auto resources = owned(xcb_randr_get_screen_resources_current_reply(c, xcb_randr_get_screen_resources_current(c, root), nullptr));
        if (!resources) return result;
        auto *ids = xcb_randr_get_screen_resources_current_outputs(resources.get());
        for (int i = 0; i < xcb_randr_get_screen_resources_current_outputs_length(resources.get()); ++i) {
            auto output = owned(xcb_randr_get_output_info_reply(c, xcb_randr_get_output_info(c, ids[i], resources->config_timestamp), nullptr));
            if (!output || output->status != XCB_RANDR_SET_CONFIG_SUCCESS || output->connection != XCB_RANDR_CONNECTION_CONNECTED || !output->crtc) continue;
            auto crtc = owned(xcb_randr_get_crtc_info_reply(c, xcb_randr_get_crtc_info(c, output->crtc, resources->config_timestamp), nullptr));
            if (!crtc || crtc->status != XCB_RANDR_SET_CONFIG_SUCCESS || !crtc->width || !crtc->height) continue;
            const auto name = QString::fromUtf8(reinterpret_cast<const char *>(xcb_randr_get_output_info_name(output.get())), output->name_len);
            // RandR connector names and native pixels; never use Qt logical
            // screen coordinates from a worker thread.
            if (!name.isEmpty()) result.append({name, QRect(crtc->x, crtc->y, crtc->width, crtc->height)});
        }
        return result;
    }
    QRect geometry(xcb_window_t id)
    {
        auto g = owned(xcb_get_geometry_reply(c, xcb_get_geometry(c, id), nullptr));
        auto t = owned(xcb_translate_coordinates_reply(c, xcb_translate_coordinates(c, id, root, 0, 0), nullptr));
        return g && t && g->root == root && t->same_screen ? QRect(t->dst_x,t->dst_y,g->width,g->height) : QRect{};
    }
    QVariantMap row(xcb_window_t id)
    {
        if (!id || id == wm || id == root || !watch(id)) return {};
        auto attrs = owned(xcb_get_window_attributes_reply(c, xcb_get_window_attributes(c, id), nullptr));
        if (!attrs || attrs->override_redirect || attrs->_class != XCB_WINDOW_CLASS_INPUT_OUTPUT) return {};
        const auto pid = single(id, "_NET_WM_PID", XCB_ATOM_CARDINAL);
        if (pid == uint(QCoreApplication::applicationPid())) return {};
        const auto cls = property(id, XCB_ATOM_WM_CLASS, XCB_ATOM_STRING, 8, 1024);
        const auto parts = cls.split('\0');
        if (parts.size() != 3 || parts.last() != "" || parts[1].isEmpty()) return {};
        auto title = QString::fromUtf8(property(id, atom("_NET_WM_NAME"), atom("UTF8_STRING"), 8, 1024));
        if (title.isEmpty()) title = QString::fromLatin1(property(id, XCB_ATOM_WM_NAME, XCB_ATOM_STRING, 8, 1024));
        if (title.isEmpty()) return {};
        const auto types = values(id, "_NET_WM_WINDOW_TYPE", XCB_ATOM_ATOM);
        if (!types.isEmpty() && types.first() != atom("_NET_WM_WINDOW_TYPE_NORMAL")
            && types.first() != atom("_NET_WM_WINDOW_TYPE_DIALOG")) return {};
        const auto state = values(id, "_NET_WM_STATE", XCB_ATOM_ATOM);
        if (state.contains(atom("_NET_WM_STATE_SKIP_TASKBAR"))) return {};
        const auto desktop = single(id, "_NET_WM_DESKTOP", XCB_ATOM_CARDINAL, UINT32_MAX - 1);
        if (desktop == UINT32_MAX - 1) return {};
        const bool minimized = state.contains(atom("_NET_WM_STATE_HIDDEN"));
        const auto app = QString::fromLatin1(parts[1]);
        const auto generation = generations.value(id);
        return {{"id",QString::number(id) + ":" + generation},{"x11Xid",id},{"x11Generation",generation},
            {"x11Class",cls},{"x11WmGeneration",generations.value(wm)},{"pid",pid},{"title",title},
            {"desktopId",app},{"app",app},{"mainWindow",types.isEmpty() || types.first() == atom("_NET_WM_WINDOW_TYPE_NORMAL")},
            {"x11Desktop",desktop},{"minimized",minimized},{"fullscreen",state.contains(atom("_NET_WM_STATE_FULLSCREEN"))},
            {"canFocus",supports("_NET_ACTIVE_WINDOW")},{"canMinimize",allowed(id,"_NET_WM_ACTION_MINIMIZE") && atom("WM_CHANGE_STATE") != 0},
            {"canClose",supports("_NET_CLOSE_WINDOW") && allowed(id,"_NET_WM_ACTION_CLOSE")},{"canMove",false},
            {"maximized",state.contains(atom("_NET_WM_STATE_MAXIMIZED_VERT")) && state.contains(atom("_NET_WM_STATE_MAXIMIZED_HORZ"))}};
    }
    bool allowed(xcb_window_t id, const QByteArray &action)
    {
        const auto hint = atom(action);
        return hint && supports("_NET_WM_ALLOWED_ACTIONS") && supports(action)
            && values(id,"_NET_WM_ALLOWED_ACTIONS",XCB_ATOM_ATOM).contains(hint);
    }
    bool send(xcb_window_t id, xcb_atom_t message, uint32_t first, uint32_t second)
    {
        if (!message) return false;
        xcb_client_message_event_t event{};
        event.response_type = XCB_CLIENT_MESSAGE; event.format = 32; event.window = id; event.type = message;
        event.data.data32[0] = first; event.data.data32[1] = second;
        const auto error = owned(xcb_request_check(c, xcb_send_event_checked(c, 0, root,
            XCB_EVENT_MASK_SUBSTRUCTURE_REDIRECT | XCB_EVENT_MASK_SUBSTRUCTURE_NOTIFY, reinterpret_cast<const char *>(&event))));
        return !error;
    }

    xcb_connection_t *c = nullptr;
    xcb_window_t root = 0, wm = 0;
    QHash<xcb_window_t, QString> generations;
    QHash<QByteArray, xcb_atom_t> atoms;
    QSet<uint32_t> supported;
};

// available() initializes the native connection on the GUI thread. Subsequent
// worker polling and GUI actions share one serialized connection and epoch.
std::mutex backendMutex;
std::unique_ptr<Backend> instance;
Backend *backend()
{
    if (instance && instance->connected()) return instance.get();
    if (!qGuiApp || QThread::currentThread() != qGuiApp->thread()
        || !LinuxX11Policy::nativeSession(QGuiApplication::platformName(), qEnvironmentVariable("XDG_SESSION_TYPE"))) return nullptr;
    instance = std::make_unique<Backend>();
    return instance->connected() ? instance.get() : nullptr;
}
}

namespace LinuxX11 {
bool available()
{
    const std::lock_guard lock(backendMutex);
    auto *b = backend();
    return b && b->refreshWm();
}
Platform::Windows windows()
{
    Platform::Windows result;
    const std::lock_guard lock(backendMutex);
    auto *b = backend();
    if (!b || !b->refreshWm()) return result;
    const auto current = b->single(b->root,"_NET_CURRENT_DESKTOP",XCB_ATOM_CARDINAL,UINT32_MAX);
    const auto active = b->single(b->root,"_NET_ACTIVE_WINDOW",XCB_ATOM_WINDOW);
    const auto outputs = b->outputs();
    QSet<uint32_t> seen;
    for (const auto id : b->clients()) {
        if (seen.contains(id)) continue;
        seen.insert(id);
        auto row = b->row(id);
        if (row.isEmpty()) continue;
        const auto desktop = row.value("x11Desktop").toUInt();
        const bool isCurrent = current != UINT32_MAX && (desktop == current || desktop == UINT32_MAX);
        const bool isActive = id == active;
        const auto rect = b->geometry(id);
        const auto output = LinuxX11Policy::outputFor(rect, outputs);
        row["output"] = output;
        row["isCurrent"] = isCurrent;
        row["active"] = isActive;
        if (isActive) result.active = row.value("id").toString();
        if (isCurrent && !row.value("minimized").toBool() && !output.isEmpty()) {
            if (isActive && row.value("fullscreen").toBool()) result.fullscreen << output;
            for (const auto &monitor : outputs) {
                if (monitor.name != output) continue;
                const auto &a = monitor.area;
                const auto center = a.center().x();
                if (rect.top() <= a.top()+36 && rect.bottom() >= a.top() && rect.left() < center+100 && rect.right() > center-100)
                    result.covered << output;
                if (rect.bottom() >= a.bottom()-50 && rect.top() < a.bottom()) {
                    if (rect.left() < center+250 && rect.right() > center-250) result.dock << output;
                    if (rect.left() < a.left()+500) result.dock << output+":left";
                    if (rect.right() > a.right()-500) result.dock << output+":right";
                }
            }
        }
        result.rows.append(row);
    }
    for (auto it = b->generations.begin(); it != b->generations.end();) {
        if (it.key() == b->wm || seen.contains(it.key())) { ++it; continue; }
        const uint32_t mask = XCB_EVENT_MASK_NO_EVENT;
        xcb_change_window_attributes(b->c, it.key(), XCB_CW_EVENT_MASK, &mask);
        it = b->generations.erase(it);
    }
    xcb_flush(b->c);
    result.covered.removeDuplicates(); result.dock.removeDuplicates();
    result.backendReady = b->connected();
    return result;
}

bool windowAction(const QVariantMap &old, const QString &operation, const QString &target)
{
    if (!target.isEmpty() || !LinuxX11Policy::operationSupported(operation,true,true,true)) return false;
    const std::lock_guard lock(backendMutex);
    auto *b = backend();
    if (!b) return false;
    // Serialize final validation and checked send against XID destruction/reuse.
    // No user callbacks, disk reads, network requests or WM responses while grabbed.
    const auto grabError = owned(xcb_request_check(b->c, xcb_grab_server_checked(b->c)));
    if (grabError) return false;
    struct Release { xcb_connection_t *c; ~Release() { xcb_ungrab_server(c); xcb_flush(c); } } release{b->c};
    if (!b->refreshWm()) return false;
    bool ok = false;
    const auto id = old.value("x11Xid").toUInt(&ok);
    if (!ok || !id || !b->clients().contains(id)) return false;
    const auto now = b->row(id);
    b->drain();
    if (now.isEmpty() || !b->wm || b->generations.value(id) != now.value("x11Generation").toString()
        || b->generations.value(b->wm) != now.value("x11WmGeneration").toString()) return false;
    if (!LinuxX11Policy::exactIdentity(old, now)) return false;
    if (operation == "exists") return true;
    if (!LinuxX11Policy::operationSupported(operation,now.value("canFocus").toBool(),
            now.value("canMinimize").toBool(),now.value("canClose").toBool())) return false;
    if (operation == "focus") {
        // Source 2 identifies pager/dock, CurrentTime avoids inventing a timestamp.
        return b->supports("_NET_ACTIVE_WINDOW") && b->send(id,b->atom("_NET_ACTIVE_WINDOW"),2,XCB_CURRENT_TIME);
    }
    if (operation == "minimize")
        return b->allowed(id,"_NET_WM_ACTION_MINIMIZE") && b->send(id,b->atom("WM_CHANGE_STATE"),IconicState,0);
    if (operation == "close")
        return b->supports("_NET_CLOSE_WINDOW") && b->allowed(id,"_NET_WM_ACTION_CLOSE")
            && b->send(id,b->atom("_NET_CLOSE_WINDOW"),XCB_CURRENT_TIME,2);
    return false;
}
}
