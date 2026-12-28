"""Actual offscreen QML trial fixture: no host services or saved settings."""
from pathlib import Path
import os

if os.environ.get("QT_QPA_PLATFORM") != "offscreen":
    raise SystemExit("This fixture must use the isolated offscreen Qt profile.")
from PySide6.QtCore import QObject, QPointF, Qt, QUrl
from PySide6.QtQml import QQmlApplicationEngine
from PySide6.QtWidgets import QApplication
from PySide6.QtQuickControls2 import QQuickStyle
from PySide6.QtTest import QTest

app = QApplication([])
app.setOrganizationName("PrizmaTrialTest")
QQuickStyle.setStyle("Basic")
engine = QQmlApplicationEngine()
qml_warnings = []
engine.warnings.connect(lambda errors: qml_warnings.extend(error.toString() for error in errors))
engine.setInitialProperties({"islandOnly": False})
engine.load(QUrl.fromLocalFile(str(Path(__file__).resolve().parents[1] / "ui" / "NativeTry.qml")))
assert engine.rootObjects(), "visual preview did not load"
window = engine.rootObjects()[0]
QTest.qWait(200)
assert window.property("organizerPreviewOnly")
assert window.property("tools") is None
assert window.property("demoVolume") == 62
assert window.findChild(QObject, "volumeSlider") is not None
assert window.findChild(QObject, "tryThemePicker") is not None
# The real dock owns an in-window popover; opening it cannot switch the notch.
scroll = window.findChild(QObject, "tryScroll")
dock = window.findChild(QObject, "tryDock")
launcher = window.findChild(QObject, "tryDockStart")
popup = window.findChild(QObject, "tryDockPopup")
assert scroll and dock and launcher and popup, "sample dock needs trigger-local menus"
scroll.property("contentItem").setProperty("contentY", max(0, scroll.property("contentHeight") - scroll.property("height") + 30))
QTest.qWait(100)
def click(trigger):
    position = trigger.mapToScene(QPointF(trigger.width() / 2, trigger.height() / 2)).toPoint()
    QTest.mouseClick(window, Qt.MouseButton.LeftButton, Qt.KeyboardModifier.NoModifier, position)
click(launcher)
QTest.qWait(250)
assert popup.property("opened") and popup.property("page") == "start"
assert window.property("mode") == "controls", "dock menu must not repurpose the notch"
origin = launcher.mapToScene(QPointF(0, 0))
x = origin.x() + popup.property("x")
y = origin.y() + popup.property("y")
assert x >= -1 and x + popup.property("width") <= window.width() + 1
assert y >= -1 and y + popup.property("height") <= origin.y() + 1
assert x <= origin.x() + launcher.width() and x + popup.property("width") >= origin.x()
click(launcher)
QTest.qWait(250)
assert not popup.property("visible"), "same trigger closes its menu"
notification = window.findChild(QObject, "tryDockNotifications")
assert notification.mapToScene(QPointF(0, 0)).x() > launcher.mapToScene(QPointF(0, 0)).x()
click(notification)
QTest.qWait(250)
assert popup.property("opened") and popup.property("page") == "notifications"
body = popup.findChild(QObject, "tryDockBody")
assert body and body.property("item")
assert sum(i.objectName() == "trySampleNotification" for i in body.property("item").childItems()) == 2
media = window.findChild(QObject, "tryDockMedia")
click(media)
QTest.qWait(250)
assert popup.property("opened") and popup.property("page") == "activity"
assert window.property("mode") == "controls"
QTest.keyClick(window, Qt.Key.Key_Escape)
QTest.qWait(180)
assert not popup.property("visible"), "keyboard dismisses dock menu"
controls = window.findChild(QObject, "tryDockControls")
click(controls)
QTest.qWait(250)
assert popup.property("opened") and popup.property("page") == "controls"
brightness = popup.findChild(QObject, "tryDockBrightness")
assert brightness is not None
brightness.chosen.emit(42)
assert window.property("demoBrightness") == 42 and window.property("mode") == "controls"
window.setProperty("motionDisabled", True)
assert popup.property("motionDuration") == 0
window.resetDemo()
QTest.qWait(100)
assert not popup.property("visible")
window.setProperty("motionDisabled", False)
scroll.property("contentItem").setProperty("contentY", 0)
# Narrow/small trial: keep the popup in the local window after scrolling the anchor into view.
old_width, old_height = window.width(), window.height()
window.resize(360, 440)
QTest.qWait(100)
scroll.property("contentItem").setProperty("contentY", max(0, scroll.property("contentHeight") - scroll.property("height") + 30))
QTest.qWait(100)
click(notification)
QTest.qWait(200)
assert popup.property("opened")
origin = notification.mapToScene(QPointF(0, 0))
x = origin.x() + popup.property("x")
y = origin.y() + popup.property("y")
assert x >= -1 and x + popup.property("width") <= window.width() + 1
assert y >= -1 and y + popup.property("height") <= window.height() + 1
scroll.property("contentItem").setProperty("contentY", 0)
QTest.qWait(180)
assert not popup.property("visible"), "moving the dock anchor dismisses the old placement"
window.resize(old_width, old_height)
QTest.qWait(100)
window.openSampleBoard()
QTest.qWait(150)
board = window.findChild(QObject, "desktopOrganizerBoard")
assert board is not None and board.property("visible")
assert not board.property("referenceMoveAvailable")
assert not board.beginReferenceDrag("g1", "file", "file:///prizma-demo/Report.pdf", window.property("organizerStore"))
assert not board.applyReferenceMove(), "sample references do not mutate the real/read-only store"
assert board.toggleGroupView("g1", "list")
assert '"view":"grid"' in window.property("organizerLayout")
snapshot = {"groups":window.property("organizerStore"),"layout":window.property("organizerLayout")}
assert board.setGroupHidden("g1", True, snapshot)
assert '"hidden":true' in window.property("organizerLayout")
assert not board.setGroupHidden("g1", False, snapshot), "stale sample snapshot rejected"
assert window.property("organizerStore") == snapshot["groups"]
assert board.setGroupHidden("g1", False, {"groups":window.property("organizerStore"),"layout":window.property("organizerLayout")})
assert '"hidden":true' not in window.property("organizerLayout")
board.openItem("g1", "file", "file:///prizma-demo/Report.pdf")
assert board.property("feedback"), "sample reference is illustrative only"
assert not board.property("todayFocusControlAvailable")
assert not board.applyFocusAction("start"), "sample board must not invoke a host timer"
assert window.property("organizerTodayOrder") == ""
window.setProperty("organizerTodayOrder", '["system","weather","agenda","tasks","focus","media"]')
QTest.qWait(80)
rail = board.findChild(QObject, "desktopTodayPane")
assert rail.property("orderSettings") == window.property("organizerTodayOrder")
assert rail.property("screenTimeSeconds") is None
assert rail.property("screenTimeText") == ""
assert rail.property("quickRoutes").toVariant() == [], "sample hardware cannot become live shortcuts"
assert not board.openTodayShortcut("controls")
assert not board.openTodayShortcut("mixer")
assert window.property("organizerTodayDensity") == ""
rail.setProperty("editingCards", True)
rail.densityRequested.emit("compact", "stale")
assert window.property("organizerTodayDensity") == "", "board rejects stale density snapshots"
rail.setDensity("compact")
QTest.qWait(80)
assert window.property("organizerTodayDensity") == "compact"
assert rail.property("compactMode")
assert window.property("organizerTodayOrder") == '["system","weather","agenda","tasks","focus","media"]'
rail.setProperty("editingCards", False)
rail.densityRequested.emit("normal", "compact")
assert window.property("organizerTodayDensity") == "compact", "closed editor cannot write"
window.resetDemo()
assert window.property("organizerLayout") == ""
assert window.property("organizerTodayOrder") == ""
assert window.property("organizerTodayDensity") == ""
window.closeSampleBoard()
window.close()
assert not qml_warnings, "unexpected QML warnings: " + "\n".join(qml_warnings)
# Re-use a fresh QML engine to check the island-only entry point, where the dock
# remains inaccessible even if a fixture invokes its hidden trigger directly.
island_engine = QQmlApplicationEngine()
island_engine.warnings.connect(lambda errors: qml_warnings.extend(error.toString() for error in errors))
island_engine.setInitialProperties({"islandOnly": True})
island_engine.load(QUrl.fromLocalFile(str(Path(__file__).resolve().parents[1] / "ui" / "NativeTry.qml")))
assert island_engine.rootObjects()
island = island_engine.rootObjects()[0]
QTest.qWait(150)
assert island.property("islandOnly")
assert not island.findChild(QObject, "tryDock").property("visible")
island.findChild(QObject, "tryDockStart").clicked.emit()
assert not island.findChild(QObject, "tryDockPopup").property("visible")
island.close()
assert not qml_warnings, "unexpected QML warnings: " + "\n".join(qml_warnings)
print("PASS: actual visual-only trial, dock popovers, sample controls, board and island-only; no native tool context")
