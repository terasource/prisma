"""Read-only Today rail: synthetic QML fixture, no app/settings provider or desktop APIs."""
import os
from pathlib import Path
import unittest

os.environ["QT_QPA_PLATFORM"] = "offscreen"
os.environ["QT_QUICK_BACKEND"] = "software"

from PySide6.QtCore import QDateTime, QDate, QTime, QObject, QUrl, QPoint, QPointF, Qt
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
        property string orderStore: ""
        property string densityStore: ""
        property bool presentationMode: false
        property bool todayScreenTimeOptIn: false
        property bool todayNetworkOptIn: false
        property var metrics: ({networkRateValid:true, networkSampledAt:new Date(2026,11,27,13,5,0).getTime(),
            rxBytesPerSecond:512, txBytesPerSecond:2048})
        property bool nativeShell: false
        property bool mirror: false
        property bool organizerPreviewOnly: false
        property QtObject dayLog: QtObject {
            property bool available: true
            property bool enabled: true
            property int seconds: 7500
            property var week: [{date:"2026-12-26",seconds:50000},{date:"2026-12-27",seconds:7500}]
            property int refreshCalls: 0
            function refresh() { refreshCalls++ }
        }
        property var overview: ({weather:{temperature:7,condition:"Bulutlu",city:"Private City",high:10,low:3}, weatherStatus:""})
        property var planner: ({tasks:[
            {title:"Secret Task",completed:false,projectPath:"/secret/file"},
            {title:"Another task",completed:false},{title:"Done",completed:true}]})
        property var plannerEvents: [{title:"Secret Meeting",date:"2026-12-27",time:"14:15",link:"https://private.invalid"}]
        property bool timerRunning: true
        property bool showStopwatch: false
        property bool canControl: true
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
        function durationText(seconds) {
            const minutes = Math.floor(seconds / 60)
            return minutes < 60 ? minutes + " dk" : Math.floor(minutes / 60) + " sa " + (minutes % 60) + " dk"
        }
    }
    DesktopTodayPane {
        id: today
        anchors.fill: parent
        anchors.margins: 8
        panel: fixture
        configurable: true
        focusControlAvailable: fixture.canControl
        cardSettings: fixture.cardStore
        orderConfigurable: true
        orderSettings: fixture.orderStore
        densityConfigurable: true
        densitySettings: fixture.densityStore
        onDensityRequested: (desired, snapshot) => {
            if (fixture.densityStore === snapshot) fixture.densityStore = desired === "normal" ? "" : desired
        }
        onOrderSettingsRequested: encoded => fixture.orderStore = encoded
        onCardSettingsRequested: encoded => fixture.cardStore = encoded
    }
}
"""

class TodayPaneTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.app = QGuiApplication.instance() or QGuiApplication([])
        cls.app.setQuitOnLastWindowClosed(False)

    def test_quick_links_require_live_capabilities_and_clear_when_hidden(self):
        engine = QQmlEngine()
        problems = []
        engine.warnings.connect(lambda errors: problems.extend(map(str, errors)))
        component = QQmlComponent(engine)
        fixture_qml = QML.replace(b'property var overview:',b"""
        property int hardwareCalls: 0
        property bool audioReady: true
        property var studio: QtObject {
            function refreshAudio() { fixture.hardwareCalls++ }
            function setPlayerVolume(keys, value) { fixture.hardwareCalls++ }
            function mutePlayer(keys, value) { fixture.hardwareCalls++ }
            function selectAudio(input, name) { fixture.hardwareCalls++ }
        }
        function toggle(mode, centered) { fixture.hardwareCalls++ }
        property var testSession: QtObject {
            property bool audioReady: fixture.audioReady
            function setVolume(value) { fixture.hardwareCalls++ }
            function toggleMute() { fixture.hardwareCalls++ }
        }
        property var overview:""").replace(
            b'property var session: ({media:{available:true,title:"Secret Song",artist:"Secret Artist",playing:true,artwork:"https://not-requested.invalid"}})',
            b'property var session: testSession')
        component.setData(fixture_qml, QUrl.fromLocalFile(str(Path(__file__).resolve().parent / "today_quick_fixture.qml")))
        root = component.create()
        self.assertIsNotNone(root, component.errorString())
        try:
            QTest.qWait(80)
            rail = root.findChild(QObject,"desktopTodayPane")
            fixture = root.property("fixture")
            fixture.setProperty("cardStore",'["weather","agenda","tasks","focus","media"]')
            QTest.qWait(80)
            def routes():
                value = rail.property("quickRoutes")
                return value.toVariant() if isinstance(value,QJSValue) else value
            def item(name):
                def walk(parent):
                    for child in parent.childItems():
                        yield child
                        yield from walk(child)
                return next(obj for obj in walk(root.contentItem()) if obj.objectName() == name)
            activated=[]
            rail.shortcutRequested.connect(activated.append)
            self.assertEqual(routes(),["controls","mixer","battery"])
            self.assertEqual(fixture.property("hardwareCalls"),0)
            button = item("todayQuick_controls")
            self.assertFalse(button.property("iconOnly"))
            p = button.mapToScene(QPointF(button.width()/2,button.height()/2))
            QTest.mouseClick(root,Qt.LeftButton,Qt.NoModifier,p.toPoint())
            QTest.qWait(80)
            self.assertEqual(activated,["controls"])
            self.assertEqual(fixture.property("hardwareCalls"),0,"rail navigation signal cannot directly invoke backend")
            fixture.setProperty("densityStore","compact")
            QTest.qWait(80)
            self.assertTrue(item("todayQuick_mixer").property("iconOnly"))
            item("todayQuick_mixer").forceActiveFocus()
            QTest.keyClick(root,Qt.Key_Space)
            QTest.qWait(80)
            self.assertEqual(activated,["controls","mixer"])
            fixture.setProperty("audioReady",False)
            QTest.qWait(80)
            self.assertEqual(routes(),["battery"])
            rail.requestQuick("mixer")
            rail.request("controls")
            self.assertEqual(activated,["controls","mixer"])
            fixture.setProperty("audioReady",True)
            for property_name in ("safeMode","presentationMode","organizerPreviewOnly","mirror"):
                fixture.setProperty(property_name,True)
                QTest.qWait(60)
                self.assertEqual(routes(),[])
                rail.requestQuick("controls")
                self.assertEqual(activated,["controls","mixer"])
                fixture.setProperty(property_name,False)
                QTest.qWait(60)
            rail.setProperty("privacyMode",True)
            QTest.qWait(60)
            self.assertEqual(routes(),[])
            rail.setProperty("privacyMode",False)
            fixture.setProperty("cardStore",'["weather","agenda","tasks","focus","media","system"]')
            QTest.qWait(60)
            self.assertEqual(routes(),[])
            fixture.setProperty("cardStore",'["weather","agenda","tasks","focus","media"]')
            fixture.setProperty("cpuPercent",-1)
            fixture.setProperty("memoryPercent",-1)
            QTest.qWait(60)
            self.assertEqual(routes(),["controls","mixer"],"do not duplicate battery destination")
            fixture.setProperty("batteryPercent",-1)
            QTest.qWait(60)
            self.assertEqual(routes(),[],"links never create a new empty System card")
            self.assertEqual(fixture.property("hardwareCalls"),0)
            self.assertEqual(problems,[])
        finally:
            root.close()
            root.deleteLater()
            QTest.qWait(20)

    def test_week_agenda_is_bounded_explicit_reactive_and_private(self):
        engine = QQmlEngine()
        problems = []
        engine.warnings.connect(lambda errors: problems.extend(map(str, errors)))
        component = QQmlComponent(engine)
        component.setData(QML, QUrl.fromLocalFile(str(Path(__file__).resolve().parent / "today_fixture.qml")))
        root = component.create()
        self.assertIsNotNone(root, component.errorString())
        try:
            QTest.qWait(120)
            rail = root.findChild(QObject,"desktopTodayPane")
            fixture = root.property("fixture")
            fixture.setProperty("cardStore", '["weather","focus","tasks","media","system"]')
            fixture.setProperty("plannerEvents", [
                {"title":"Current","date":"2026-12-27","time":"14:15"},
                {"title":"Tomorrow first","date":"2026-12-28","time":"07:00"},
                {"title":"Tomorrow second","date":"2026-12-28","time":"08:00"},
                {"title":"Holiday","date":"2027-01-01","allDay":True},
                {"title":"Outside","date":"2027-01-03","time":"08:00"},
            ])
            def value(name):
                result = rail.property(name)
                return result.toVariant() if isinstance(result,QJSValue) else result
            def activate(name):
                button = root.findChild(QObject,name)
                self.assertTrue(button.isVisible() and button.isEnabled(),name)
                button.forceActiveFocus()
                QTest.keyClick(root,Qt.Key_Space)
                QTest.qWait(80)
            QTest.qWait(80)
            self.assertFalse(rail.property("agendaWeek"))
            self.assertEqual(value("weekAgenda"),[])
            self.assertEqual(value("agenda")["total"],1)
            activate("todayAgendaWeek")
            self.assertTrue(rail.property("agendaWeek"))
            self.assertEqual(value("agenda")["rows"],[])
            self.assertEqual(len(value("weekAgenda")),7)
            self.assertEqual(value("weekAgenda")[1]["total"],2)
            self.assertEqual(value("weekAgenda")[1]["first"]["title"],"Tomorrow first")
            self.assertEqual(value("weekAgenda")[6]["date"],"2027-01-02")
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                root.grabWindow().save(str(Path(folder) / "desktop-today-week.png"))
            fixture.setProperty("clock",QDateTime(QDate(2026,12,28),QTime(0,1)))
            QTest.qWait(80)
            self.assertEqual(value("weekAgenda")[0]["date"],"2026-12-28")
            self.assertEqual(value("weekAgenda")[-1]["first"]["title"],"Outside")
            activate("todayAgendaDay")
            self.assertEqual(value("weekAgenda"),[])
            self.assertEqual(value("agenda")["total"],2)
            activate("todayAgendaWeek")
            for property_name, target in (("presentationMode",fixture),("safeMode",fixture),("privacyMode",rail)):
                target.setProperty(property_name,True)
                QTest.qWait(80)
                self.assertEqual(value("weekAgenda"),[])
                self.assertEqual(value("agenda")["rows"],[])
                self.assertFalse(rail.property("agendaWeek"))
                rail.selectAgenda(True)
                self.assertFalse(rail.property("agendaWeek"))
                target.setProperty(property_name,False)
                QTest.qWait(80)
                activate("todayAgendaWeek")
            fixture.setProperty("cardStore",'["weather","focus","tasks","media","system","agenda"]')
            QTest.qWait(80)
            self.assertEqual(value("weekAgenda"),[])
            self.assertFalse(rail.property("agendaWeek"))
            self.assertFalse(root.findChild(QObject,"todayAgendaWeek").isVisible())
            self.assertEqual(problems,[])
        finally:
            root.close()
            root.deleteLater()
            QTest.qWait(20)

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

    def test_order_controls_move_enabled_cards_and_keep_clock_and_privacy(self):
        engine = QQmlEngine()
        problems = []
        engine.warnings.connect(lambda errors: problems.extend(map(str, errors)))
        component = QQmlComponent(engine)
        component.setData(QML, QUrl.fromLocalFile(str(Path(__file__).resolve().parent / "today_fixture.qml")))
        root = component.create()
        self.assertIsNotNone(root, component.errorString())
        try:
            QTest.qWait(100)
            fixture = root.property("fixture")
            rail = root.findChild(QObject,"desktopTodayPane")
            def item(name):
                def walk(node):
                    if node.objectName() == name:
                        return node
                    for child in node.childItems():
                        hit = walk(child)
                        if hit is not None:
                            return hit
                    return None
                return walk(root.contentItem())
            def click(name):
                target = item(name)
                self.assertIsNotNone(target, name)
                self.assertTrue(target.isEnabled(), name)
                point = target.mapToScene(QPointF(target.width()/2,target.height()/2))
                QTest.mouseClick(root,Qt.LeftButton,Qt.NoModifier,point.toPoint())
                QTest.qWait(60)
            def order():
                names = ["Clock", "Weather", "Agenda", "Tasks", "Focus", "Media", "System"]
                live = [item("today"+name) for name in names]
                return [node.objectName() for node in sorted((node for node in live if node.isVisible()), key=lambda node:node.mapToScene(QPointF(0,0)).y())]
            fixture.setProperty("cardStore", '["media"]')
            QTest.qWait(80)
            self.assertEqual(order(), ["todayClock","todayWeather","todayAgenda","todayTasks","todayFocus","todaySystem"])
            click("todayCardSettings")
            self.assertFalse(item("todayMoveUp_weather").isEnabled())
            self.assertFalse(item("todayMoveUp_media").isEnabled())
            move = item("todayMoveUp_system")
            self.assertIsNotNone(move)
            move.forceActiveFocus()
            QTest.keyClick(root, Qt.Key_Space)
            QTest.qWait(80)
            self.assertEqual(fixture.property("orderStore"), '["weather","agenda","tasks","system","media","focus"]')
            self.assertEqual(fixture.property("cardStore"), '["media"]')
            self.assertTrue(item("todayMoveUp_system").hasActiveFocus())
            self.assertTrue(item("todayMoveUp_system").property("visualFocus"))
            QTest.keyClick(root, Qt.Key_Space)
            QTest.qWait(80)
            self.assertEqual(fixture.property("orderStore"), '["weather","agenda","system","tasks","media","focus"]')
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                root.grabWindow().save(str(Path(folder) / "desktop-today-order-settings.png"))
            click("todayCardSettings")
            self.assertEqual(order(), ["todayClock","todayWeather","todayAgenda","todaySystem","todayTasks","todayFocus"])
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                root.grabWindow().save(str(Path(folder) / "desktop-today-order-result.png"))
            click("todayCardSettings")
            before = fixture.property("orderStore")
            fixture.setProperty("presentationMode", True)
            QTest.qWait(60)
            self.assertFalse(rail.property("editingCards"))
            self.assertEqual(fixture.property("orderStore"), before)
            fixture.setProperty("presentationMode", False)
            QTest.qWait(60)
            fixture.setProperty("orderStore", "malformed")
            QTest.qWait(60)
            click("todayCardSettings")
            self.assertFalse(item("todayMoveUp_system").isEnabled())
            self.assertEqual(fixture.property("orderStore"), "malformed")
            click("todayCardReset")
            self.assertEqual(fixture.property("orderStore"), "")
            self.assertEqual(fixture.property("cardStore"), "[]")
            click("todayCardSettings")
            self.assertEqual(order(), ["todayClock","todayWeather","todayAgenda","todayTasks","todayFocus","todayMedia","todaySystem"])
            self.assertEqual(problems, [], problems)
        finally:
            root.close()
            root.deleteLater()
            QTest.qWait(20)

    def test_focus_action_is_explicit_and_only_emits_current_countdown_intent(self):
        engine = QQmlEngine()
        component = QQmlComponent(engine)
        component.setData(QML, QUrl.fromLocalFile(str(Path(__file__).resolve().parent / "today_fixture.qml")))
        root = component.create()
        self.assertIsNotNone(root, component.errorString())
        try:
            QTest.qWait(80)
            fixture = root.property("fixture")
            # Put the focus card immediately after clock to exercise the real control.
            fixture.setProperty("orderStore", '["focus","weather","agenda","tasks","media","system"]')
            QTest.qWait(80)
            rail = root.findChild(QObject,"desktopTodayPane")
            button = root.findChild(QObject,"todayFocusToggle")
            self.assertIsNotNone(button)
            actions = []
            rail.focusActionRequested.connect(actions.append)
            self.assertTrue(button.isVisible())
            self.assertEqual(button.property("actionId"),"pause")
            button.forceActiveFocus()
            QTest.keyClick(root, Qt.Key_Space)
            self.assertEqual(actions,["pause"])
            self.assertTrue(fixture.property("timerRunning"), "projection must not change the timer itself")
            fixture.setProperty("timerRunning",False)
            QTest.qWait(40)
            self.assertEqual(button.property("actionId"),"resume")
            rail.requestFocusAction("pause")
            self.assertEqual(actions,["pause"], "stale action must not emit")
            QTest.keyClick(root, Qt.Key_Space)
            self.assertEqual(actions,["pause","resume"])
            fixture.setProperty("focusSessionStarted",False)
            QTest.qWait(40)
            self.assertEqual(button.property("actionId"),"start")
            fixture.setProperty("showStopwatch",True)
            QTest.qWait(40)
            self.assertFalse(button.isVisible())
            rail.requestFocusAction("start")
            self.assertEqual(actions,["pause","resume"])
            fixture.setProperty("showStopwatch",False)
            fixture.setProperty("presentationMode",True)
            QTest.qWait(40)
            self.assertFalse(button.isVisible())
            rail.requestFocusAction("start")
            self.assertEqual(actions,["pause","resume"])
            fixture.setProperty("presentationMode",False)
            fixture.setProperty("safeMode",True)
            QTest.qWait(40)
            self.assertFalse(button.isVisible())
            rail.requestFocusAction("start")
            fixture.setProperty("safeMode",False)
            fixture.setProperty("canControl",False)
            QTest.qWait(40)
            self.assertFalse(button.isVisible())
            rail.requestFocusAction("start")
            self.assertEqual(actions,["pause","resume"])
        finally:
            root.close()
            root.deleteLater()
            QTest.qWait(20)

    def test_compact_density_reduces_real_cards_and_keeps_other_settings_independent(self):
        engine = QQmlEngine()
        problems = []
        engine.warnings.connect(lambda errors: problems.extend(map(str, errors)))
        component = QQmlComponent(engine)
        component.setData(QML, QUrl.fromLocalFile(str(Path(__file__).resolve().parent / "today_fixture.qml")))
        root = component.create()
        self.assertIsNotNone(root, component.errorString())
        try:
            QTest.qWait(100)
            fixture = root.property("fixture")
            rail = root.findChild(QObject, "desktopTodayPane")
            def item(name):
                result = root.findChild(QObject, name)
                self.assertIsNotNone(result, name)
                return result
            def activate(name):
                button = item(name)
                self.assertTrue(button.isVisible(), name)
                self.assertTrue(button.isEnabled(), name)
                button.forceActiveFocus()
                QTest.keyClick(root, Qt.Key_Space)
                QTest.qWait(80)
            def variant(value):
                return value.toVariant() if isinstance(value, QJSValue) else value

            fixture.setProperty("plannerEvents", [
                {"title":"First", "date":"2026-12-27", "time":"14:15"},
                {"title":"Second", "date":"2026-12-27", "time":"15:20"},
                {"title":"Third", "date":"2026-12-27", "time":"16:25"},
            ])
            fixture.setProperty("cardStore", '["media"]')
            order = '["focus","weather","agenda","tasks","media","system"]'
            fixture.setProperty("orderStore", order)
            QTest.qWait(80)
            height_normal = rail.property("contentHeight")
            clock_height = item("todayClock").height()
            self.assertFalse(rail.property("compactMode"))
            self.assertEqual(len(variant(rail.property("agendaRows"))), 3)
            self.assertEqual(len(variant(rail.property("taskRows"))), 2)
            activate("todayCardSettings")
            self.assertTrue(item("todayDensityNormal").property("selected"))
            activate("todayDensityCompact")
            self.assertEqual(fixture.property("densityStore"), "compact")
            self.assertEqual(fixture.property("cardStore"), '["media"]')
            self.assertEqual(fixture.property("orderStore"), order)
            activate("todayCardSettings")
            self.assertTrue(rail.property("compactMode"))
            self.assertEqual(item("todayClock").height(), clock_height, "clock is unchanged")
            self.assertGreater(height_normal - rail.property("contentHeight"), 45)
            self.assertEqual(len(variant(rail.property("agendaRows"))), 1)
            self.assertEqual(len(variant(rail.property("taskRows"))), 1)
            self.assertIn("+2", item("todayAgendaRemaining").property("text"))
            self.assertIn("+1", item("todayTasksRemaining").property("text"))
            summary = item("todaySystemSummary")
            self.assertTrue(summary.isVisible())
            for part in ("25%", "47%", "83%"):
                self.assertIn(part, summary.property("text"))
            self.assertFalse(item("todayCpuMeter").isVisible())
            self.assertFalse(item("todayMedia").isVisible())
            self.assertTrue(item("todayFocusToggle").isVisible())
            self.assertEqual(item("todayFocusToggle").property("actionId"), "pause")
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                root.grabWindow().save(str(Path(folder) / "desktop-today-compact.png"))
            rail.setDensity("normal")
            self.assertEqual(fixture.property("densityStore"), "compact", "closed setting cannot write")
            activate("todayCardSettings")
            fixture.setProperty("presentationMode", True)
            QTest.qWait(60)
            self.assertFalse(rail.property("editingCards"))
            self.assertFalse(rail.property("compactMode"))
            self.assertFalse(item("todayDensityCompact").isVisible())
            rail.setDensity("normal")
            self.assertEqual(fixture.property("densityStore"), "compact")
            self.assertEqual(summary.property("text"), "", "private system summary clears")
            fixture.setProperty("presentationMode", False)
            QTest.qWait(60)
            activate("todayCardSettings")
            activate("todayCardReset")
            self.assertEqual(fixture.property("densityStore"), "compact", "reset card visibility/order is independent")
            self.assertEqual(fixture.property("cardStore"), "[]")
            self.assertEqual(fixture.property("orderStore"), "")
            fixture.setProperty("cardStore", '["media"]')
            fixture.setProperty("orderStore", order)
            activate("todayDensityNormal")
            self.assertEqual(fixture.property("densityStore"), "")
            self.assertEqual(fixture.property("cardStore"), '["media"]')
            self.assertEqual(fixture.property("orderStore"), order)
            activate("todayCardSettings")
            self.assertEqual(rail.property("contentHeight"), height_normal)
            fixture.setProperty("densityStore", "invalid")
            QTest.qWait(60)
            self.assertFalse(rail.property("compactMode"))
            activate("todayCardSettings")
            self.assertTrue(item("todayDensityInvalid").isVisible())
            self.assertFalse(item("todayDensityCompact").isEnabled())
            rail.setDensity("compact")
            self.assertEqual(fixture.property("densityStore"), "invalid")
            activate("todayDensityNormal")
            self.assertEqual(fixture.property("densityStore"), "")
            self.assertFalse(item("todayDensityInvalid").isVisible())
            self.assertEqual(fixture.property("cardStore"), '["media"]')
            self.assertEqual(fixture.property("orderStore"), order)
            self.assertEqual(problems, [], problems)
        finally:
            root.close()
            root.deleteLater()
            QTest.qWait(20)

    def test_screen_time_is_opt_in_local_day_only_and_clears_on_restrictions(self):
        engine = QQmlEngine()
        problems = []
        engine.warnings.connect(lambda errors: problems.extend(map(str, errors)))
        component = QQmlComponent(engine)
        component.setData(QML, QUrl.fromLocalFile(str(Path(__file__).resolve().parent / "today_fixture.qml")))
        root = component.create()
        self.assertIsNotNone(root, component.errorString())
        try:
            QTest.qWait(100)
            fixture = root.property("fixture")
            rail = root.findChild(QObject, "desktopTodayPane")
            day = fixture.property("dayLog")
            reading = root.findChild(QObject, "todayScreenTime")
            value = root.findChild(QObject, "todayScreenTimeValue")
            label = root.findChild(QObject, "todayScreenTimeLabel")
            self.assertIsNotNone(reading)
            def hidden():
                QTest.qWait(60)
                self.assertFalse(reading.isVisible())
                self.assertEqual(value.property("text"), "")
                self.assertEqual(label.property("text"), "")
            def shown(amount):
                QTest.qWait(60)
                self.assertTrue(reading.isVisible())
                self.assertEqual(value.property("text"), amount)
                self.assertTrue(label.property("text"))
            hidden()
            fixture.setProperty("todayScreenTimeOptIn", True)
            shown("2 sa 5 dk")
            fixture.setProperty("densityStore", "compact")
            fixture.setProperty("orderStore", '["system","weather","agenda","tasks","focus","media"]')
            shown("2 sa 5 dk")
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                root.grabWindow().save(str(Path(folder) / "desktop-today-screen-time.png"))
            day.setProperty("seconds",7560)
            hidden()  # The two aggregates must agree, not invent a new reading.
            day.setProperty("week", [{"date":"2026-12-27","seconds":7560}])
            shown("2 sa 6 dk")
            for key, target in (("presentationMode",fixture),("safeMode",fixture),("privacyMode",rail),
                    ("mirror",fixture),("nativeShell",fixture),("organizerPreviewOnly",fixture)):
                target.setProperty(key, True)
                hidden()
                target.setProperty(key, False)
                shown("2 sa 6 dk")
            for key in ("enabled", "available"):
                day.setProperty(key, False)
                hidden()
                day.setProperty(key, True)
                shown("2 sa 6 dk")
            fixture.setProperty("cardStore", '["system"]')
            hidden()
            fixture.setProperty("cardStore", '[]')
            shown("2 sa 6 dk")
            fixture.setProperty("cpuPercent", -1)
            fixture.setProperty("memoryPercent", -1)
            fixture.setProperty("batteryPercent", -1)
            shown("2 sa 6 dk")
            self.assertFalse(root.findChild(QObject, "todayShortcut_todaySystem").isVisible(), "no unrelated battery shortcut")
            fixture.setProperty("clock", QDateTime(QDate(2026,12,28), QTime(0,0,1)))
            hidden()  # Clear at midnight before the logger gets a new tick.
            fixture.setProperty("clock", QDateTime(QDate(2026,12,27), QTime(13,5,0)))
            shown("2 sa 6 dk")
            day.setProperty("week", [{"date":"2026-12-26","seconds":7560}])
            hidden()  # No yesterday value shown as today's reading.
            day.setProperty("seconds", 0)
            day.setProperty("week", [{"date":"2026-12-27","seconds":0}])
            shown("0 dk")
            fixture.setProperty("todayScreenTimeOptIn", False)
            hidden()
            self.assertEqual(day.property("refreshCalls"), 0)
            self.assertEqual(problems, [], problems)
        finally:
            root.close()
            root.deleteLater()
            QTest.qWait(20)

    def test_network_sample_is_fresh_only_with_explicit_dock_opt_in(self):
        engine = QQmlEngine()
        problems = []
        engine.warnings.connect(lambda errors: problems.extend(map(str, errors)))
        component = QQmlComponent(engine)
        component.setData(QML, QUrl.fromLocalFile(str(Path(__file__).resolve().parent / "today_fixture.qml")))
        root = component.create()
        self.assertIsNotNone(root, component.errorString())
        try:
            QTest.qWait(100)
            fixture = root.property("fixture")
            rail = root.findChild(QObject, "desktopTodayPane")
            row = root.findChild(QObject, "todayNetwork")
            down = root.findChild(QObject, "todayNetworkDown")
            up = root.findChild(QObject, "todayNetworkUp")
            self.assertIsNotNone(row)
            def hidden():
                QTest.qWait(60)
                self.assertFalse(row.isVisible())
                self.assertEqual(down.property("text"), "")
                self.assertEqual(up.property("text"), "")
            def shown():
                QTest.qWait(60)
                self.assertTrue(row.isVisible())
                self.assertIn("512", down.property("text"))
                self.assertIn("2", up.property("text"))
                self.assertIn("↓", down.property("text"))
                self.assertIn("↑", up.property("text"))
            hidden()
            fixture.setProperty("todayNetworkOptIn", True)
            shown()
            fixture.setProperty("densityStore", "compact")
            fixture.setProperty("orderStore", '["system","weather","agenda","tasks","focus","media"]')
            shown()
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                root.grabWindow().save(str(Path(folder) / "desktop-today-network.png"))
            for key, target in (("presentationMode",fixture),("safeMode",fixture),("privacyMode",rail),
                    ("mirror",fixture),("nativeShell",fixture),("organizerPreviewOnly",fixture)):
                target.setProperty(key, True)
                hidden()
                target.setProperty(key, False)
                shown()
            fixture.setProperty("cardStore", '["system"]')
            hidden()
            fixture.setProperty("cardStore", '[]')
            shown()
            fixture.setProperty("clock", QDateTime(QDate(2026,12,27), QTime(13,5,7)))
            hidden()
            fixture.setProperty("clock", QDateTime(QDate(2026,12,27), QTime(13,5,0)))
            shown()
            fixture.setProperty("metrics", {"networkRateValid":False,"rxBytesPerSecond":0,"txBytesPerSecond":0})
            hidden()
            stamp = QDateTime(QDate(2026,12,27), QTime(13,5,0)).toMSecsSinceEpoch()
            fixture.setProperty("metrics", {"networkRateValid":True,"networkSampledAt":stamp,
                "rxBytesPerSecond":0,"txBytesPerSecond":0})
            QTest.qWait(60)
            self.assertTrue(row.isVisible())
            self.assertIn("0", down.property("text"))
            self.assertIn("0", up.property("text"))
            fixture.setProperty("todayNetworkOptIn", False)
            hidden()
            self.assertEqual(problems, [], problems)
        finally:
            root.close()
            root.deleteLater()
            QTest.qWait(20)

    def test_pointer_drop_reorders_enabled_cards_and_cancels_without_writes(self):
        engine = QQmlEngine()
        problems = []
        engine.warnings.connect(lambda errors: problems.extend(map(str, errors)))
        component = QQmlComponent(engine)
        component.setData(QML, QUrl.fromLocalFile(str(Path(__file__).resolve().parent / "today_fixture.qml")))
        root = component.create()
        self.assertIsNotNone(root, component.errorString())
        try:
            QTest.qWait(80)
            fixture = root.property("fixture")
            rail = root.findChild(QObject,"desktopTodayPane")
            writes = []
            rail.orderSettingsRequested.connect(writes.append)
            fixture.setProperty("cardStore", '["agenda","media"]')
            def item(name):
                def walk(node):
                    if node.objectName() == name:
                        return node
                    for child in node.childItems():
                        hit = walk(child)
                        if hit is not None:
                            return hit
                    return None
                return walk(root.contentItem())
            def center(name):
                target = item(name)
                self.assertIsNotNone(target, name)
                return target.mapToScene(QPointF(target.width()/2,target.height()/2)).toPoint()
            def click(name):
                QTest.mouseClick(root,Qt.LeftButton,Qt.NoModifier,center(name))
                QTest.qWait(50)
            def begin_drag(key, target):
                start = center("todayDrag_" + key)
                QTest.mousePress(root, Qt.LeftButton, Qt.NoModifier, start)
                for step in range(1,5):
                    QTest.mouseMove(root, start + (target-start)*step/4, delay=20)
                QTest.qWait(30)
            def release(point):
                QTest.mouseRelease(root, Qt.LeftButton, Qt.NoModifier, point)
                QTest.qWait(80)
            click("todayCardSettings")
            self.assertFalse(item("todayDrag_agenda").isEnabled())
            target = center("todayDrag_system")
            begin_drag("weather", target)
            self.assertEqual(fixture.property("orderStore"), "")
            self.assertEqual(writes, [], "motion must not persist intermediate order")
            self.assertEqual(rail.property("dragTarget"), "system")
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                root.grabWindow().save(str(Path(folder) / "desktop-today-drop-target.png"))
            release(target)
            expected = '["tasks","agenda","focus","system","media","weather"]'
            self.assertEqual(fixture.property("orderStore"), expected)
            self.assertEqual(writes,[expected])
            self.assertEqual(fixture.property("cardStore"), '["agenda","media"]')
            click("todayCardSettings")
            live = [item("today"+name) for name in ("Clock","Weather","Tasks","Focus","System")]
            self.assertEqual([node.objectName() for node in sorted(live,key=lambda node:node.mapToScene(QPointF(0,0)).y())],
                ["todayClock","todayTasks","todayFocus","todaySystem","todayWeather"])
            click("todayCardSettings")
            hidden = center("todayDrag_agenda")
            begin_drag("weather", hidden)
            release(hidden)
            self.assertEqual(writes,[expected], "hidden target must cancel")
            outside = QPoint(1, root.height()-1)
            begin_drag("weather", outside)
            release(outside)
            self.assertEqual(writes,[expected], "outside drop must cancel")
            target = center("todayDrag_tasks")
            begin_drag("weather", target)
            QTest.keyClick(root, Qt.Key_Escape)
            QTest.qWait(30)
            release(target)
            self.assertEqual(writes,[expected], "Escape must cancel without releasing onto the highlighted row")
            target = center("todayDrag_tasks")
            begin_drag("weather", target)
            fixture.setProperty("presentationMode", True)
            QTest.qWait(40)
            release(target)
            self.assertEqual(writes,[expected], "privacy transition cancels pending drag")
            self.assertFalse(rail.property("editingCards"))
            fixture.setProperty("presentationMode", False)
            QTest.qWait(40)
            click("todayCardSettings")
            target = center("todayDrag_tasks")
            begin_drag("weather", target)
            fixture.setProperty("orderStore", "")
            QTest.qWait(40)
            release(target)
            self.assertEqual(writes,[expected], "stale order cannot be applied")
            click("todayCardReset")
            self.assertEqual(fixture.property("orderStore"), "")
            self.assertEqual(fixture.property("cardStore"), "[]")
            self.assertEqual(problems, [], problems)
        finally:
            root.close()
            root.deleteLater()
            QTest.qWait(20)

if __name__ == "__main__":
    unittest.main()
