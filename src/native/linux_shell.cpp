#include "linux_shell.h"
#include "platform.h"
#include "hub.h"
#include "linux_hyprland.h"
#include "linux_sway.h"
#include "linux_x11.h"
#include "linux_session.h"
#include "linux_display.h"

#include <LayerShellQt/Window>
#include <QGuiApplication>
#include <QElapsedTimer>
#include <QScreen>
#include <wayland-client.h>
#include <poll.h>
#include <cerrno>
#include <cstring>

namespace {
using Host = LinuxHostPolicy::ExtraHost;
Host selected = Host::Unsupported;
bool layered() { return selected == Host::Hyprland || selected == Host::Sway; }

// Observe the compositor's actual globals with an independent, short-lived
// connection. Never bind a layer surface during discovery.
struct RegistryProbe { bool layer = false; bool done = false; };
void global(void *data, wl_registry *, uint32_t, const char *iface, uint32_t version)
{
    if (std::strcmp(iface, "zwlr_layer_shell_v1") == 0 && version >= 4)
        static_cast<RegistryProbe *>(data)->layer = true;
}
void remove(void *, wl_registry *, uint32_t) {}
void finished(void *data, wl_callback *, uint32_t) { static_cast<RegistryProbe *>(data)->done = true; }

bool layerShellAvailable(bool inheritedWaylandSocket)
{
    if (!LinuxHostPolicy::independentWaylandProbeAllowed(inheritedWaylandSocket,
            qEnvironmentVariableIsSet("WAYLAND_SOCKET"))) return false;
    auto *display = wl_display_connect(nullptr);
    if (!display) return false;
    auto *registry = wl_display_get_registry(display);
    if (!registry) { wl_display_disconnect(display); return false; }
    RegistryProbe probe;
    const wl_registry_listener listener{global, remove};
    const wl_callback_listener syncListener{finished};
    wl_registry_add_listener(registry, &listener, &probe);
    auto *sync = wl_display_sync(display);
    if (!sync) { wl_registry_destroy(registry); wl_display_disconnect(display); return false; }
    wl_callback_add_listener(sync, &syncListener, &probe);
    QElapsedTimer deadline;
    deadline.start();
    while (!probe.done && deadline.elapsed() < 400) {
        if (wl_display_dispatch_pending(display) < 0) break;
        if (probe.done) break;
        if (wl_display_prepare_read(display) != 0) continue;
        const auto flushed = wl_display_flush(display);
        if (flushed < 0 && errno != EAGAIN) { wl_display_cancel_read(display); break; }
        pollfd fd{wl_display_get_fd(display), short(POLLIN | (flushed < 0 ? POLLOUT : 0)), 0};
        const int timeout = qMax(0, 400 - int(deadline.elapsed()));
        const int ready = ::poll(&fd, 1, timeout);
        if (ready <= 0 || (fd.revents & (POLLERR | POLLHUP | POLLNVAL))) {
            wl_display_cancel_read(display);
            break;
        }
        if (fd.revents & POLLIN) {
            if (wl_display_read_events(display) < 0) break;
        } else {
            wl_display_cancel_read(display);
        }
    }
    const bool supported = probe.done && probe.layer;
    wl_callback_destroy(sync);
    wl_registry_destroy(registry);
    wl_display_disconnect(display);
    return supported;
}
}

namespace LinuxShell {
Host host() { return selected; }
bool selectHost(bool inheritedWaylandSocket)
{
    const auto qpa = QGuiApplication::platformName();
    const auto desktop = qEnvironmentVariable("XDG_CURRENT_DESKTOP");
    const auto session = qEnvironmentVariable("XDG_SESSION_TYPE").trimmed().toLower();
    const bool independentWaylandConnection = LinuxHostPolicy::independentWaylandProbeAllowed(
        inheritedWaylandSocket, qEnvironmentVariableIsSet("WAYLAND_SOCKET"));
    const auto candidate = LinuxHostPolicy::additionalHost(qpa, desktop, session, true, true, true,
        true, independentWaylandConnection);
    switch (candidate) {
    case Host::Hyprland:
        if (layerShellAvailable(inheritedWaylandSocket) && LinuxHyprland::available()) selected = candidate;
        break;
    case Host::Sway:
        if (layerShellAvailable(inheritedWaylandSocket) && LinuxSway::available()) selected = candidate;
        break;
    case Host::X11:
        if (LinuxX11::available()) selected = candidate;
        break;
    case Host::Unsupported: break;
    }
    return selected != Host::Unsupported;
}

void updateSurface(QQuickWindow *window, bool dock)
{
    if (!window || !layered()) return;
    auto *layer = LayerShellQt::Window::get(window);
    if (!layer) return;
    using W = LayerShellQt::Window;
    const bool top = !dock || window->property("atTop").toBool();
    W::Anchors anchors = top ? W::AnchorTop : W::AnchorBottom;
    const auto placement = window->property("place").toString();
    if (!dock) { anchors |= W::AnchorLeft; anchors |= W::AnchorRight; }
    else if (placement == u"left") anchors |= W::AnchorLeft;
    else if (placement == u"right") anchors |= W::AnchorRight;
    if (layer->anchors() != anchors) layer->setAnchors(anchors);
    if (layer->screen() != window->screen()) layer->setScreen(window->screen());
    const QSize desired(dock ? qMax(1, window->width()) : 0, qMax(1, window->height()));
    if (layer->desiredSize() != desired) layer->setDesiredSize(desired);
}

void configureSurface(QQuickWindow *window, bool dock)
{
    if (!window || !layered()) return;
    auto *layer = LayerShellQt::Window::get(window);
    if (!layer) return;
    layer->setScope(dock ? QStringLiteral("prisma-dock") : QStringLiteral("prisma-island"));
    layer->setLayer(LayerShellQt::Window::LayerTop);
    // Do not replace existing desktop panels or reserve work area.
    layer->setExclusiveZone(0);
    layer->setActivateOnShow(false);
    layer->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
    updateSurface(window, dock);
    QObject::connect(window, &QWindow::screenChanged, window, [window, dock] { updateSurface(window, dock); });
    QObject::connect(window, &QWindow::widthChanged, window, [window, dock] { updateSurface(window, dock); });
    QObject::connect(window, &QWindow::heightChanged, window, [window, dock] { updateSurface(window, dock); });
}
void setKeyboardWanted(QQuickWindow *window, bool wanted)
{
    if (!window) return;
    if (layered()) {
        if (auto *layer = LayerShellQt::Window::get(window))
            layer->setKeyboardInteractivity(wanted ? LayerShellQt::Window::KeyboardInteractivityOnDemand
                                                  : LayerShellQt::Window::KeyboardInteractivityNone);
    }
    if (wanted) window->requestActivate();
}
}

namespace Platform {
void prepare() {}
bool loginSupported() { return false; }
bool startsAtLogin() { return false; }
bool setStartsAtLogin(bool) { return false; }
bool setMicMuted(bool muted) { return LinuxSession::setMicMuted(muted); }
void configureTint(QQuickWindow *) {}
bool stayAwake(bool) { return false; }
int topInset(QQuickWindow *window)
{
    if (!window || !window->screen() || layered()) return 0;
    return qMax(0, window->screen()->availableGeometry().top() - window->screen()->geometry().top());
}
void configure(QQuickWindow *window) { LinuxShell::configureSurface(window, false); }
void activate(QQuickWindow *window) { LinuxShell::setKeyboardWanted(window, true); }
Windows windows()
{
    switch (selected) {
    case Host::Hyprland: return LinuxHyprland::windows();
    case Host::Sway: return LinuxSway::windows();
    case Host::X11: return LinuxX11::windows();
    default: return {};
    }
}
bool showDesktopSupported() { return false; }
bool toggleDesktop() { return false; }
bool windowAction(const QVariantMap &window, const QString &operation, const QString &target)
{
    const char *key = operation == u"focus" ? "canFocus" : operation == u"minimize" ? "canMinimize"
        : operation == u"close" ? "canClose" : operation == u"exists" ? nullptr : "canMove";
    if (key && !window.value(QLatin1String(key)).toBool()) return false;
    switch (selected) {
    case Host::Hyprland: return LinuxHyprland::windowAction(window, operation, target);
    case Host::Sway: return LinuxSway::windowAction(window, operation, target);
    case Host::X11: return LinuxX11::windowAction(window, operation, target);
    default: return false;
    }
}
QVariantMap readings() { return LinuxSession::readings(); }
QVariantMap media(const QString &command, qint64 position) { return LinuxSession::media(command, position); }
VolumeHook watchVolume(VolumeHook) { return {}; }
void setVolume(int percent, bool muted) { LinuxSession::setVolume(percent, muted); }
QVariantList displays() { return selected == Host::Unsupported ? QVariantList() : LinuxDisplay::displays(); }
bool setBrightness(const QVariantMap &row) { return selected != Host::Unsupported && LinuxDisplay::setBrightness(row); }
Work radioJob(const QString &, bool) { return [] { return QVariantMap{}; }; }
QVariantMap mixer(const QVariantMap &) { return {}; }
QStringList microphoneApps() { return {}; }
void stopMixer() {}
void notify(const QString &, const QString &) {}
bool listenerSupported() { return false; }
Work noticeJob(bool) { return [] { return QVariantMap{}; }; }
}
