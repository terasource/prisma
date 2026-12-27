"""Deterministic ambient weather overlay lifecycle. No OS wallpaper changes."""
import os
from pathlib import Path

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
os.environ.setdefault("QT_QUICK_BACKEND", "software")
from PySide6.QtCore import QUrl
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlEngine, QQmlComponent
from PySide6.QtTest import QTest

app = QGuiApplication([])
engine = QQmlEngine()
path = Path(__file__).resolve().parents[1] / "integration/wallpaper/contents/ui/WeatherOverlay.qml"
component = QQmlComponent(engine, QUrl.fromLocalFile(str(path)))
assert component.isReady(), component.errorString()
overlay = component.create()
assert overlay is not None, component.errorString()
assert overlay.property("particleCount") == 0
assert not overlay.property("scheduled")
overlay.setProperty("effect", "rain")
QTest.qWait(100)
assert overlay.property("scheduled") and overlay.property("particleCount") == 26
assert overlay.property("phase") > 0
overlay.setProperty("playing", False)
QTest.qWait(60)
frozen = overlay.property("phase")
QTest.qWait(120)
assert overlay.property("phase") == frozen
assert not overlay.property("scheduled") and overlay.property("particleCount") == 0
overlay.setProperty("playing", True)
overlay.setProperty("effect", "snow")
QTest.qWait(60)
assert overlay.property("scheduled") and overlay.property("particleCount") == 18
overlay.setProperty("surfaceVisible", False)
assert not overlay.property("scheduled") and overlay.property("particleCount") == 0
overlay.setProperty("surfaceVisible", True)
overlay.setProperty("effect", "untrusted")
assert not overlay.property("scheduled") and overlay.property("particleCount") == 0
overlay.setProperty("effect", "off")
assert not overlay.property("scheduled")
# Auto weather shares only a bounded expiry with the local plugin.
import time
overlay.setProperty("effect", "rain")
overlay.setProperty("expiresAt", int(time.time() * 1000) - 1)
assert not overlay.property("scheduled"), "stale weather must not animate"
overlay.setProperty("expiresAt", int(time.time() * 1000) + 120)
assert overlay.property("scheduled")
QTest.qWait(200)
assert not overlay.property("scheduled"), "expiry must stop the animation without the panel"
overlay.setProperty("expiresAt", int(time.time() * 1000) + 3600001)
assert not overlay.property("scheduled"), "invalid distant expiry is refused"
overlay.setProperty("expiresAt", 0)
assert overlay.property("scheduled"), "manual effect has no weather expiry"
print("Weather overlay: explicit modes, bounded shapes, pause, hidden and invalid PASS")
