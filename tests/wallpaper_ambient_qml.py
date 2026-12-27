"""Synthetic ambient item lifecycle. No Plasma plugin or real wallpaper is loaded."""
import os
from pathlib import Path

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
os.environ.setdefault("QT_QUICK_BACKEND", "software")

from PySide6.QtCore import QUrl
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlComponent, QQmlEngine
from PySide6.QtQuick import QQuickItem

app = QGuiApplication([])
engine = QQmlEngine()
url = QUrl.fromLocalFile(str(Path(__file__).resolve().parents[1] /
                            "integration/wallpaper/contents/ui/AmbientTint.qml"))
component = QQmlComponent(engine, url)
assert not component.isError(), component.errorString()
tint = component.create()
assert tint is not None, component.errorString()
assert not tint.property("scheduled")
assert tint.property("opacity") == 0

parent = QQuickItem()
tint.setParentItem(parent)
def clock(hour):
    tint.setProperty("timeSource", engine.evaluate(f"(function() {{ return new Date(2027,0,15,{hour}); }})"))

def phase():
    return tint.property("phaseStyle").toVariant()["phase"]

clock(5)
tint.setProperty("tintEnabled", True)
app.processEvents()
assert tint.property("scheduled") and phase() == "dawn"
tint.setProperty("playing", False)
app.processEvents()
assert not tint.property("scheduled")
clock(20)
app.processEvents()
assert phase() == "dawn"
tint.setProperty("playing", True)
app.processEvents()
assert tint.property("scheduled") and phase() == "night"

tint.setProperty("surfaceVisible", False)
app.processEvents()
assert not tint.property("scheduled")
clock(8)
tint.setProperty("surfaceVisible", True)
app.processEvents()
assert tint.property("scheduled") and phase() == "day"
tint.setProperty("tintEnabled", False)
app.processEvents()
assert not tint.property("scheduled") and tint.property("opacity") == 0
tint.setParentItem(None)
tint.deleteLater()
parent.deleteLater()
app.processEvents()
print("ambient QML: opt-in, pause, resume, hidden, shown, disable PASS")
