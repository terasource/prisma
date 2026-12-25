#include "snap_zones.h"

#include <LayerShellQt/Window>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QDebug>
#include <QDir>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickWindow>
#include <QScreen>
#include <QSettings>
#include <QStandardPaths>
#include <QTemporaryFile>
#include <QUuid>

#include <algorithm>

namespace {
const auto kwin = QStringLiteral("org.kde.KWin");
const auto objectPath = QStringLiteral("/Prizma/Snap");
constexpr qreal cardWidth = 88, cardHeight = 54, cardGap = 12, padding = 14, seam = 3;

// Which part of the display each zone of a layout takes.
const QList<QList<QRectF>> &layouts()
{
    static const QList<QList<QRectF>> all{
        {{0, 0, 0.5, 1}, {0.5, 0, 0.5, 1}},
        {{0, 0, 2.0 / 3, 1}, {2.0 / 3, 0, 1.0 / 3, 1}},
        {{0, 0, 1.0 / 3, 1}, {1.0 / 3, 0, 1.0 / 3, 1}, {2.0 / 3, 0, 1.0 / 3, 1}},
        {{0, 0, 0.5, 1}, {0.5, 0, 0.5, 0.5}, {0.5, 0.5, 0.5, 0.5}},
        {{0, 0, 0.5, 0.5}, {0.5, 0, 0.5, 0.5}, {0, 0.5, 0.5, 0.5}, {0.5, 0.5, 0.5, 0.5}},
    };
    return all;
}

constexpr auto observer = R"JS(
    const S = request.scale, box = request.box, zones = request.zones;
    let moving = null, begin = null, shown = null, zone = -1, sent = "";
    function tell(state) {
        const text = JSON.stringify(state);
        if (text === sent)
            return;
        sent = text;
        callDBus(request.service, "/Prizma/Snap", "app.prizma.Snap", "dragged", request.token, text);
    }
    function place(output, window) {
        const area = workspace.clientArea(KWin.MaximizeArea, output, workspace.currentDesktop);
        const f = zones[zone].frame;
        // As much room between two windows as at the rim.
        const g = request.gap;
        const x = Math.round(area.x + g + f[0] * (area.width - g)), y = Math.round(area.y + g + f[1] * (area.height - g));
        return { x, y, width: Math.round(area.x + g + (f[0] + f[2]) * (area.width - g)) - x - g,
                 height: Math.round(area.y + g + (f[1] + f[3]) * (area.height - g)) - y - g };
    }
    function step(window) {
        if (window !== moving || !window.move)
            return;
        const p = workspace.cursorPos;
        const output = workspace.screens.find(entry => p.x >= entry.geometry.x && p.x < entry.geometry.x + entry.geometry.width
            && p.y >= entry.geometry.y && p.y < entry.geometry.y + entry.geometry.height);
        if (!output)
            return;
        const g = output.geometry;
        const x = (p.x - g.x - g.width / 2) / S + box.width / 2, y = (p.y - g.y) / S - box.y;
        if (shown !== output) {
            // A window that merely starts near the top is not looking for a place yet.
            const travelled = Math.abs(p.x - begin.x) + Math.abs(p.y - begin.y) > 30 * S;
            shown = travelled && x > 0 && x < box.width && y < 26 ? output : null;
        } else if (x < -60 || x > box.width + 60 || y > box.height + 50) {
            shown = null;
        }
        zone = shown ? zones.findIndex(entry => x >= entry.x && x < entry.x + entry.width && y >= entry.y && y < entry.y + entry.height) : -1;
        if (!shown) {
            tell({ output: "" });
            return;
        }
        const target = zone < 0 ? null : place(output, window);
        tell({ output: String(output.name), zone, target: target ? [target.x - g.x, target.y - g.y, target.width, target.height] : [] });
    }
    function begun(window) {
        if (!window.move || !window.normalWindow || !window.resizeable || window.fullScreen)
            return;
        moving = window;
        const p = workspace.cursorPos, frame = window.frameGeometry;
        begin = { x: p.x, y: p.y, frameX: frame.x, frameY: frame.y };
        shown = null;
        zone = -1;
    }
    function done(window) {
        if (window !== moving)
            return;
        const target = shown && zone >= 0 ? place(shown, window) : null;
        moving = null;
        shown = null;
        zone = -1;
        tell({ output: "" });
        if (!target)
            return;
        const later = new QTimer();
        later.singleShot = true;
        later.interval = 0;
        later.timeout.connect(() => {
            if (window.deleted)
                return;
            // Esc has put the window back where it came from.
            const frame = window.frameGeometry;
            if (Math.abs(frame.x - begin.frameX) < 1 && Math.abs(frame.y - begin.frameY) < 1)
                return;
            if (window.tile)
                window.tile = null;
            if (Number(window.maximizeMode))
                window.setMaximize(false, false);
            window.frameGeometry = target;
        });
        later.start();
    }
    function follow(window) {
        if (!window.interactiveMoveResizeStarted)
            return;
        window.interactiveMoveResizeStarted.connect(() => begun(window));
        window.interactiveMoveResizeStepped.connect(() => step(window));
        window.interactiveMoveResizeFinished.connect(() => done(window));
    }
    workspace.windowList().forEach(follow);
    workspace.windowAdded.connect(follow);
)JS";
}

QRectF SnapZones::box(const QList<int> &hidden)
{
    const auto count = std::max<qsizetype>(1, layouts().size() - hidden.size());
    return {0, 44, 2 * padding + count * cardWidth + (count - 1) * cardGap, 2 * padding + cardHeight};
}

QVariantList SnapZones::zones(const QList<int> &hidden)
{
    QVariantList list;
    int column = -1;
    for (int group = 0; group < layouts().size(); ++group) {
        if (hidden.contains(group))
            continue;
        const qreal left = padding + ++column * (cardWidth + cardGap);
        for (const auto &part : layouts().at(group)) {
            // A seam between neighbours, none towards the rim of the card.
            const qreal x = part.x() * cardWidth + (part.x() > 0 ? seam / 2 : 0);
            const qreal y = part.y() * cardHeight + (part.y() > 0 ? seam / 2 : 0);
            const qreal right = part.right() * cardWidth - (part.right() < 0.999 ? seam / 2 : 0);
            const qreal bottom = part.bottom() * cardHeight - (part.bottom() < 0.999 ? seam / 2 : 0);
            list.append(QVariantMap{{"x", left + x}, {"y", padding + y}, {"width", right - x}, {"height", bottom - y}, {"group", group},
                                    {"frame", QVariantList{part.x(), part.y(), part.width(), part.height()}}});
        }
    }
    return list;
}

SnapZones::SnapZones(QQmlEngine *engine, qreal scale, QObject *parent)
    : QObject(parent), m_engine(engine), m_scale(scale), m_enabled(QSettings().value(QStringLiteral("panel/snapZones"), true).toBool())
{
    auto bus = QDBusConnection::sessionBus();
    if (!engine || !bus.isConnected())
        return;
    bus.registerObject(objectPath, this, QDBusConnection::ExportScriptableSlots);
    m_owner = bus.interface()->serviceOwner(kwin).value();
    auto *watcher = new QDBusServiceWatcher(kwin, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceOwnerChanged, this, [this](const QString &, const QString &, const QString &owner) {
        stop();
        m_owner = owner;
        start();
    });
    start();
}

SnapZones::~SnapZones()
{
    stop();
    for (const auto &window : std::as_const(m_windows))
        delete window.data();
}

void SnapZones::tune(int gap, const QVariantList &hidden)
{
    QList<int> groups;
    for (const auto &value : hidden) {
        if (const int group = value.toInt(); group >= 0 && group < layouts().size() && !groups.contains(group))
            groups.append(group);
    }
    if (groups.size() == layouts().size())
        groups.clear(); // Without any there would be an empty card.
    gap = std::clamp(gap, 0, 32);
    if (gap == m_gap && groups == m_hidden)
        return;
    stop();
    m_gap = gap;
    m_hidden = groups;
    Q_EMIT tuned();
    start();
}

void SnapZones::setEnabled(bool enabled)
{
    if (enabled == m_enabled)
        return;
    m_enabled = enabled;
    QSettings().setValue(QStringLiteral("panel/snapZones"), enabled);
    if (enabled)
        start();
    else
        stop();
    Q_EMIT enabledChanged();
}

void SnapZones::start()
{
    if (!m_enabled || !m_engine || m_owner.isEmpty() || !m_token.isEmpty())
        return;
    const auto bus = QDBusConnection::sessionBus();
    const auto runtime = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    auto script = std::make_unique<QTemporaryFile>(QDir(runtime.isEmpty() ? QDir::tempPath() : runtime).filePath(QStringLiteral("prizma-snap-XXXXXX.js")));
    const auto token = QUuid::createUuid().toString(QUuid::WithoutBraces);
    const auto place = shownBox();
    const QJsonObject request{{"token", token}, {"service", bus.baseService()}, {"scale", m_scale}, {"zones", QJsonArray::fromVariantList(shownZones())}, {"gap", m_gap},
                              {"box", QJsonObject{{"y", place.y()}, {"width", place.width()}, {"height", place.height()}}}};
    const auto bytes = "const request = " + QJsonDocument(request).toJson(QJsonDocument::Compact) + ";\n" + observer;
    if (!script->open() || script->write(bytes) != bytes.size() || !script->flush())
        return;
    script->close();
    m_script = std::move(script);
    m_token = token;
    auto load = QDBusMessage::createMethodCall(m_owner, QStringLiteral("/Scripting"), QStringLiteral("org.kde.kwin.Scripting"), QStringLiteral("loadScript"));
    load << m_script->fileName() << QString(QStringLiteral("prizma-snap-") + token);
    auto *loading = new QDBusPendingCallWatcher(bus.asyncCall(load, 3000), this);
    connect(loading, &QDBusPendingCallWatcher::finished, this, [this, bus, token](QDBusPendingCallWatcher *call) {
        const QDBusPendingReply<int> reply = *call;
        call->deleteLater();
        if (m_token != token)
            return;
        if (reply.isError() || reply.value() < 0) {
            stop();
            return;
        }
        bus.asyncCall(QDBusMessage::createMethodCall(m_owner, QStringLiteral("/Scripting/Script") + QString::number(reply.value()),
                                                     QStringLiteral("org.kde.kwin.Script"), QStringLiteral("run")), 3000);
    });
}

void SnapZones::stop()
{
    if (!m_token.isEmpty()) {
        auto unload = QDBusMessage::createMethodCall(m_owner, QStringLiteral("/Scripting"), QStringLiteral("org.kde.kwin.Scripting"), QStringLiteral("unloadScript"));
        unload << QString(QStringLiteral("prizma-snap-") + m_token);
        QDBusConnection::sessionBus().asyncCall(unload, 1500);
    }
    m_token.clear();
    m_script.reset();
    show({});
}

void SnapZones::dragged(const QString &token, const QString &json)
{
    if (m_token.isEmpty() || token != m_token || !calledFromDBus() || message().service() != m_owner)
        return;
    const auto state = QJsonDocument::fromJson(json.toUtf8()).object();
    const auto target = state.value("target").toArray();
    m_zone = state.value("zone").toInt(-1);
    m_target = target.size() == 4 ? QRectF(target.at(0).toDouble() / m_scale, target.at(1).toDouble() / m_scale,
                                           target.at(2).toDouble() / m_scale, target.at(3).toDouble() / m_scale) : QRectF();
    show(state.value("output").toString());
    Q_EMIT changed();
}

void SnapZones::show(const QString &output)
{
    if (output == m_output)
        return;
    if (auto *old = m_windows.value(m_output).data())
        old->hide();
    m_output = output;
    if (output.isEmpty())
        return;
    QScreen *screen = nullptr;
    for (auto *candidate : QGuiApplication::screens()) {
        if (candidate->name() == output)
            screen = candidate;
    }
    if (!screen)
        return;
    auto *window = m_windows.value(output).data();
    // A display that was unplugged meanwhile has taken its window along to another one.
    if (window && window->screen() != screen) {
        delete window;
        window = nullptr;
    }
    if (!window) {
        QQmlComponent component(m_engine, QUrl(QStringLiteral("qrc:/panel/SnapOverlay.qml")));
        auto *object = component.createWithInitialProperties({{QStringLiteral("snap"), QVariant::fromValue<QObject *>(this)}});
        window = qobject_cast<QQuickWindow *>(object);
        if (!window) {
            qWarning() << component.errors();
            delete object;
            return;
        }
        window->setScreen(screen);
        if (QGuiApplication::platformName().startsWith(u"wayland")) {
            auto *surface = LayerShellQt::Window::get(window);
            surface->setScope(QStringLiteral("prizma-snap"));
            surface->setScreen(screen);
            surface->setLayer(LayerShellQt::Window::LayerOverlay);
            surface->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop | LayerShellQt::Window::AnchorBottom
                                                              | LayerShellQt::Window::AnchorLeft | LayerShellQt::Window::AnchorRight));
            surface->setExclusiveZone(-1);
            surface->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
        }
        m_windows.insert(output, window);
    }
    window->show();
}
