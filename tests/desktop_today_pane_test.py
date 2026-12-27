"""Read-only Today rail: synthetic QML fixture, no app/settings provider or desktop APIs."""
import os
from pathlib import Path
import unittest

os.environ["QT_QPA_PLATFORM"] = "offscreen"
os.environ["QT_QUICK_BACKEND"] = "software"

from PySide6.QtCore import QObject, QUrl, QPoint, QPointF, Qt
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlEngine, QQmlComponent, QJSValue
from PySide6.QtQuick import QQuickWindow, QQuickItem
from PySide6.QtTest import QTest

QML = b"""
import QtQuick
import QtQuick.Controls
import "../ui"
ApplicationWindow {
    width: 284; height: 800
    visible: true
    color: "#17191d"
    property color accent: "#9cafff"
    property alias fixture: fixture
    QtObject {
        id: fixture
        property date clock: new Date(2026, 11, 27, 13, 5, 0)
        property bool safeMode: false
        property string cardStore: ""
        property bool presentationMode: false
        property var overview: ({weather:{temperature:7,condition:"Bulutlu",city:"Private City",high:10,low:3}, weatherStatus:""})
        property var planner: ({tasks:[
            {title:"Secret Task",completed:false,projectPath:"/secret/file"},
            {title:"Another task",completed:false},{title:"Done",completed:true}]})
        property var plannerEvents: [{title:"Secret Meeting",date:"2026-12-27",time:"14:15",link:"https://private.invalid"}]
        property bool timerRunning: true
        property bool focusSessionStarted: true
        property bool timerFinished: false
        property string timerText: "08:40"
        property int timerMinutes: 25
        property int remainingSeconds: 520
        property var session: ({media:{available:true,title:"Secret Song",artist:"Secret Artist",playing:true,artwork:"https://not-requested.invalid"}})
        property int batteryPercent: 83
        property int cpuPercent: 25
        property int memoryPercent: 47
        property bool charging: true
        function timeText(at) { return Qt.formatTime(at,"HH:mm") }
    }
    DesktopTodayPane {
        id: today
        anchors.fill: parent
        anchors.margins: 8
        panel: fixture
        configurable: true
        cardSettings: fixture.cardStore
        onCardSettingsRequested: encoded => fixture.cardStore = encoded
    }
}
"""

class TodayPaneTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.app = QGuiApplication.instance() or QGuiApplication([])
        cls.app.setQuitOnLastWindowClosed(False)

    def test_reactive_private_projection_and_explicit_navigation(self):
        engine = QQmlEngine()
        problems = []
        engine.warnings.connect(lambda errors: problems.extend(map(str, errors)))
        component = QQmlComponent(engine)
        component.setData(QML, QUrl.fromLocalFile(str(Path(__file__).resolve().parent / "today_fixture.qml")))
        root = component.create()
        self.assertIsNotNone(root, component.errorString())
        try:
            QTest.qWait(200)
            rail = root.findChild(QObject,"desktopTodayPane")
            fixture = root.property("fixture")
            self.assertIsNotNone(rail)
            self.assertEqual(rail.property("clockReading"),"13:05")
            self.assertEqual(rail.property("battery"),83)
            self.assertEqual(rail.property("cpu"),25)
            self.assertEqual(root.findChild(QObject,"todayMediaTitle").property("text"),"Secret Song")
            self.assertEqual(root.findChild(QObject,"todayWeatherCity").property("text"),"Private City")
            self.assertTrue(root.findChild(QObject,"todayAgenda").property("visible"))
            def variant(value): return value.toVariant() if isinstance(value,QJSValue) else value
            self.assertEqual(variant(rail.property("agenda"))["rows"][0]["title"],"Secret Meeting")
            self.assertEqual(variant(rail.property("tasks"))["rows"][0]["title"],"Secret Task")
            self.assertGreater(rail.property("contentHeight"),root.height()-18)
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                root.grabWindow().save(str(Path(folder) / "desktop-today.png"))
            activated = []
            rail.shortcutRequested.connect(activated.append)
            button = root.findChild(QObject,"todayShortcut_todayClock")
            self.assertTrue(button.property("visible"))
            p = button.mapToScene(QPointF(button.width()/2,button.height()/2))
            QTest.mouseClick(root,Qt.LeftButton,Qt.NoModifier,QPoint(round(p.x()),round(p.y())))
            QTest.qWait(50)
            self.assertEqual(activated,["calendar"])
            def find_item(name):
                def walk(item):
                    if item.objectName() == name:
                        return item
                    for child in item.childItems():
                        hit = walk(child)
                        if hit is not None:
                            return hit
                    return None
                return walk(root.contentItem())
            def click(item):
                self.assertIsNotNone(item)
                QTest.qWait(50)
                self.assertTrue(item.property("visible"))
                point = item.mapToScene(QPointF(item.width()/2,item.height()/2))
                QTest.mouseClick(root, Qt.LeftButton, Qt.NoModifier, QPoint(round(point.x()),round(point.y())))
                QTest.qWait(80)
            click(find_item("todayCardSettings"))
            self.assertTrue(rail.property("editingCards"))
            click(find_item("todayToggle_weather"))
            self.assertEqual(fixture.property("cardStore"), '["weather"]')
            click(find_item("todayCardSettings"))
            self.assertFalse(root.findChild(QObject,"todayWeather").property("visible"))
            self.assertEqual(root.findChild(QObject,"todayWeatherCity").property("text"), "")
            self.assertTrue(root.findChild(QObject,"todayClock").property("visible"))
            click(find_item("todayCardSettings"))
            fixture.setProperty("presentationMode",True)
            QTest.qWait(80)
            self.assertFalse(rail.property("editingCards"))
            self.assertFalse(find_item("todayCardSettings").property("visible"))
            fixture.setProperty("presentationMode",False)
            fixture.setProperty("cardStore","malformed")
            QTest.qWait(80)
            click(find_item("todayCardSettings"))
            self.assertFalse(find_item("todayToggle_weather").property("enabled"))
            self.assertEqual(fixture.property("cardStore"),"malformed")
            click(find_item("todayCardReset"))
            self.assertEqual(fixture.property("cardStore"),"[]")
            click(find_item("todayCardSettings"))
            self.assertTrue(root.findChild(QObject,"todayWeather").property("visible"))
            for mode, target in (("privacyMode",rail),("presentationMode",fixture),("safeMode",fixture)):
                target.setProperty(mode,True)
                QTest.qWait(80)
                self.assertTrue(rail.property("restricted"))
                self.assertEqual(rail.property("battery"),83)
                self.assertEqual(rail.property("cpu"),-1)
                self.assertEqual(variant(rail.property("agenda"))["rows"],[])
                self.assertEqual(variant(rail.property("tasks"))["rows"],[])
                self.assertEqual(root.findChild(QObject,"todayMediaTitle").property("text"),"")
                self.assertEqual(root.findChild(QObject,"todayWeatherCity").property("text"),"")
                self.assertFalse(root.findChild(QObject,"todayAgenda").property("visible"))
                self.assertFalse(button.property("visible"))
                self.assertEqual(activated,["calendar"])
                if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                    root.grabWindow().save(str(Path(folder) / "desktop-today-private.png"))
                target.setProperty(mode,False)
                QTest.qWait(80)
            fixture.setProperty("batteryPercent",-1)
            fixture.setProperty("cpuPercent",-1)
            fixture.setProperty("memoryPercent",-1)
            fixture.setProperty("overview",{})
            fixture.setProperty("session",{})
            QTest.qWait(60)
            self.assertFalse(root.findChild(QObject,"todaySystem").property("visible"))
            self.assertFalse(root.findChild(QObject,"todayWeather").property("visible"))
            self.assertFalse(root.findChild(QObject,"todayMedia").property("visible"))
            self.assertEqual(activated,["calendar"])
            self.assertEqual(problems,[],problems)
        finally:
            root.close()
            root.deleteLater()
            QTest.qWait(20)

if __name__ == "__main__":
    unittest.main()
