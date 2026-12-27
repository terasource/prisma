#pragma once

#include <LayerShellQt/Window>
#include <QGuiApplication>
#include <QHash>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickWindow>
#include <QScreen>

class DockManager final : public QObject
{
    Q_OBJECT

public:
    DockManager(QQmlEngine &engine, QQuickWindow &island, bool native)
        : QObject(&engine), m_island(island), m_native(native),
          m_component(&engine, QUrl(QStringLiteral("qrc:/panel/BottomDock.qml")))
    {
        connect(qGuiApp, &QGuiApplication::screenAdded, this, &DockManager::rebuild);
        connect(qGuiApp, &QGuiApplication::screenRemoved, this, &DockManager::rebuild);
        connect(&island, &QWindow::screenChanged, this, &DockManager::rebuild);
        connect(&island, SIGNAL(dockOnAllOutputsChanged()), this, SLOT(rebuild()));
        rebuild();
    }

    bool valid() const { return !m_docks.isEmpty(); }
    QQuickWindow *primaryDock() const { return m_docks.value(m_island.screen(), nullptr); }

private Q_SLOTS:
    void rebuild()
    {
        const bool allOutputs = m_native && m_island.property("dockOnAllOutputs").toBool();
        const QList<QScreen *> targets = allOutputs ? QGuiApplication::screens() : QList<QScreen *>{m_island.screen()};
        for (auto it = m_docks.begin(); it != m_docks.end();) {
            if (targets.contains(it.key())) {
                ++it;
                continue;
            }
            it.value()->hide();
            it.value()->deleteLater();
            it = m_docks.erase(it);
        }
        for (auto *screen : targets) {
            if (!screen || m_docks.contains(screen))
                continue;
            auto *object = m_component.createWithInitialProperties({
                {QStringLiteral("island"), QVariant::fromValue(&m_island)}
            });
            auto *dock = qobject_cast<QQuickWindow *>(object);
            if (!dock) {
                delete object;
                qWarning() << m_component.errors();
                continue;
            }
            dock->QObject::setParent(this);
            dock->setScreen(screen);
            if (m_native) {
                auto *surface = LayerShellQt::Window::get(dock);
                // This name is how KWin recognises a panel. Anything else counts as an ordinary window, which "show
                // desktop" hides, and whose return ends the showing of the desktop.
                surface->setScope(QStringLiteral("dock"));
                surface->setScreen(screen);
                surface->setLayer(LayerShellQt::Window::LayerTop);
                surface->setAnchors(LayerShellQt::Window::AnchorBottom);
                // A focusable dock counts as an inactive window, and KWin's mouse settings may then swallow the
                // first click on it. Its menus still receive the keyboard through their own popup grab.
                surface->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
            }
            connect(dock, SIGNAL(atTopChanged()), this, SLOT(syncSender()));
            connect(dock, SIGNAL(placeChanged()), this, SLOT(syncSender()));
            connect(dock, SIGNAL(fullscreenHiddenChanged()), this, SLOT(syncSender()));
            connect(dock, SIGNAL(outputHiddenChanged()), this, SLOT(syncSender()));
            connect(dock, &QWindow::heightChanged, this, [this, dock] { sync(dock); });
            connect(dock, SIGNAL(inputAreaChanged()), this, SLOT(syncSender()));
            m_docks.insert(screen, dock);
            sync(dock);
        }
    }

    void syncSender()
    {
        if (auto *dock = qobject_cast<QQuickWindow *>(sender()))
            sync(dock);
    }

private:
    void sync(QQuickWindow *dock) const
    {
        // Local hides only affect real globally selected dock surfaces, not
        // snapshot/preview windows.
        const bool hidden = dock->property("fullscreenHidden").toBool()
            || (m_native && dock->property("outputHidden").toBool());
        if (m_native) {
            const auto place = dock->property("place").toString();
            LayerShellQt::Window::Anchors edges = dock->property("atTop").toBool() ? LayerShellQt::Window::AnchorTop : LayerShellQt::Window::AnchorBottom;
            if (place == u"left" || place == u"right")
                edges |= place == u"left" ? LayerShellQt::Window::AnchorLeft : LayerShellQt::Window::AnchorRight;
            auto *surface = LayerShellQt::Window::get(dock);
            surface->setAnchors(edges);
            // Float above maximized windows without shrinking the output's work area.
            surface->setExclusiveZone(0);
        }
        // The glow around the tray must not catch clicks meant for the windows behind it. Qt scales a mask only
        // when the surface already exists, so an earlier one would cover just part of the dock.
        if (m_native)
            dock->setMask({});
        dock->setVisible(!hidden);
        if (m_native && !hidden)
            dock->setMask(dock->property("inputArea").toRectF().toAlignedRect());
    }

    QQuickWindow &m_island;
    bool m_native;
    QQmlComponent m_component;
    QHash<QScreen *, QQuickWindow *> m_docks;
};
