"""Actual offscreen QML trial fixture: no host services or saved settings."""
from pathlib import Path
import os

if os.environ.get("QT_QPA_PLATFORM") != "offscreen":
    raise SystemExit("This fixture must use the isolated offscreen Qt profile.")
from PySide6.QtCore import QObject, QUrl
from PySide6.QtQml import QQmlApplicationEngine
from PySide6.QtWidgets import QApplication
from PySide6.QtQuickControls2 import QQuickStyle
from PySide6.QtTest import QTest

app = QApplication([])
app.setOrganizationName("PrizmaTrialTest")
QQuickStyle.setStyle("Basic")
engine = QQmlApplicationEngine()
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
print("PASS: actual visual-only trial loaded with sample controls and board; no native tool context")
