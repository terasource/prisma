import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.workspace.dbus as DBus

PlasmoidItem {
    id: bridge
    Plasmoid.status: PlasmaCore.Types.HiddenStatus
    Layout.minimumWidth: 0
    Layout.preferredWidth: 0
    Layout.maximumWidth: 0
    Layout.minimumHeight: 0
    Layout.preferredHeight: 0
    Layout.maximumHeight: 0

    readonly property var panelView: Window.window
    property var hiddenView: null

    function synchronize() {
        const view = panelView
        if (hiddenView && (!lease.registered || hiddenView !== view)) {
            const previous = hiddenView
            hiddenView = null
            previous.show()
        }
        // The applet can temporarily be hosted by Plasma's configuration window.
        if (lease.registered && view && view.visibilityMode !== undefined && view.visible) {
            hiddenView = view
            view.hide()
        }
    }

    DBus.DBusServiceWatcher {
        id: lease
        busType: DBus.BusType.Session
        watchedService: "app.prizma.DesktopPanels"
        onRegisteredChanged: Qt.callLater(bridge.synchronize)
    }
    Connections {
        target: bridge.panelView
        function onVisibleChanged() { Qt.callLater(bridge.synchronize) }
    }
    onPanelViewChanged: Qt.callLater(synchronize)
    Component.onCompleted: Qt.callLater(synchronize)
    Component.onDestruction: if (hiddenView) hiddenView.show()
}
