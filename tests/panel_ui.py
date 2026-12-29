"""Exercise the panel's controls through the same pointer and key events users send."""

import json
import os
from pathlib import Path
import unittest

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
os.environ.setdefault("QT_QUICK_BACKEND", "software")

from PySide6.QtCore import QDateTime, QMetaObject, QObject, Q_ARG, QPoint, QPointF, Property, Qt, QTimer, QUrl, Signal, Slot
from PySide6.QtGui import QAccessible, QColor, QGuiApplication, QPixmap
from PySide6.QtQml import QJSEngine, QJSValue, QQmlApplicationEngine, QQmlComponent
from PySide6.QtQuick import QQuickImageProvider, QQuickItem
from PySide6.QtTest import QTest


class Icons(QQuickImageProvider):
    def __init__(self):
        super().__init__(QQuickImageProvider.Pixmap)

    def requestPixmap(self, image_id, size, requested):
        pixmap = QPixmap(24, 24)
        pixmap.fill(QColor("#aabcdf"))
        return pixmap


class DesktopBoundary(QObject):
    panelOutputsChanged = Signal()
    nativeShellChanged = Signal()
    native = False
    nativeShell = Property(bool, lambda self: self.native, notify=nativeShellChanged)
    shellModeChanged = Signal()
    islandOnly = Property(bool, lambda self: getattr(self, "fixture_island", False), notify=shellModeChanged)

    def __init__(self):
        super().__init__()
        self.launched = []
        self.settings_opened = []
        self.saved_profile = -1
        self.surfaces = []
        self.widget_arrangements = {}
        self.quit_count = 0
        self.restart_requests = 0
        self.keyboard_requests = []
        self.outputs = ["", "DP-2"]
        self.glass_preferences = {"cornerRoundness": 50, "glassTransparency": 7, "shadowStrength": 65,
                                  "rimThickness": 36, "rimTransparency": 68, "rimColor": 0}

    @Slot(bool)
    def setKeyboardWanted(self, wanted):
        self.keyboard_requests.append(wanted)

    @Slot(str, result="QVariantList")
    def search(self, query):
        return [app for app in self.favorites() if query.lower() in app["name"].lower()]

    @Slot(result="QVariantList")
    def favorites(self):
        return [
            {"id": "browser.desktop", "name": "Firefox", "icon": "firefox"},
            {"id": "terminal.desktop", "name": "Konsole", "icon": "terminal"},
        ]

    @Slot(str, str, result="QVariantMap")
    def windowApp(self, desktop_id, app):
        return {"id": desktop_id or app + ".desktop", "name": app or desktop_id, "icon": "system-run"}

    @Slot(str, result=str)
    def appIcon(self, name):
        return "spotify" if getattr(self, "fixture_spotify_icon", False) and "spotify" in name.lower() else ""

    @Slot(str, result=bool)
    def launch(self, app_id):
        self.launched.append(app_id)
        return getattr(self, "launch_accepts", True)

    @Slot(result="QVariantList")
    def shortcuts(self):
        self.shortcut_reads = getattr(self, "shortcut_reads", 0) + 1
        return getattr(self, "shortcut_report", [])

    @Slot(result=bool)
    def openShortcutSettings(self):
        self.settings_opened.append("shortcuts")
        return True

    @Slot(result="QVariantList")
    def systemSettingsCommands(self):
        if getattr(self, "fixture_island", False):
            return [
                {"id":"general","label":"Sistem Ayarları","icon":"gear","aliases":["system settings"]},
                {"id":"startup","label":"Giriş öğeleri","icon":"apps","aliases":["login items"]}
            ]
        return [
            {"id":"general","label":"Sistem Ayarları","icon":"gear","aliases":["system settings","sistem ayarlari"]},
            {"id":"display","label":"Ekran ayarları","icon":"windows","aliases":["display settings","ekran ayarlari"]},
            {"id":"sound","label":"Ses ayarları","icon":"volume","aliases":["sound settings","ses ayarlari"]}
        ]

    @Slot(str, result=bool)
    def openSystemSettings(self, route_id):
        if route_id not in {"general","display","sound","startup"}: return False
        self.settings_opened.append(route_id)
        return True

    @Slot(result=bool)
    def blurAvailable(self):
        return getattr(self, "fixture_blur_available", True)

    @Slot("QVariantList")
    def updateSurfaces(self, surfaces):
        self.surfaces = surfaces

    @Slot(result=int)
    def appearance(self):
        return self.saved_profile

    @Slot(int)
    def saveAppearance(self, profile):
        self.saved_profile = profile

    @Slot(result="QVariantMap")
    def glassPreferences(self):
        return self.glass_preferences

    @Slot(str, int)
    def saveGlassPreference(self, name, value):
        self.glass_preferences[name] = value

    panelOutputs = Property("QStringList", lambda self: self.outputs, notify=panelOutputsChanged)

    def set_outputs(self, outputs):
        self.outputs = outputs
        self.panelOutputsChanged.emit()

    launcherPinsChanged = Signal()
    launcherPins = Property("QVariantList", lambda self: [
        {"id": pin, "name": pin, "icon": "system-run"} for pin in getattr(self, "pins", ["browser.desktop", "terminal.desktop"])
    ], notify=launcherPinsChanged)

    @Slot("QStringList")
    def setLauncherPinOrder(self, order):
        self.pins = list(order)
        self.launcherPinsChanged.emit()

    @Slot(str, bool)
    def setLauncherPinned(self, app, pinned):
        pins = [pin["id"] for pin in self.launcherPins if pin["id"] != app]
        self.setLauncherPinOrder(pins + [app] if pinned else pins)

    panelOutputChoiceChanged = Signal()
    panelOutputChoice = Property(str, lambda self: getattr(self, "output_choice", ""),
                                 notify=panelOutputChoiceChanged)

    @Slot(str, result=str)
    def outputLabel(self, output):
        return output + " · Monitor"

    @Slot(str, result=bool)
    def movePanel(self, output):
        self.output_choice = output
        self.panelOutputChoiceChanged.emit()
        return True

    @Slot(str, result="QVariantMap")
    def widgetArrangement(self, output):
        return self.widget_arrangements.get(output, {})

    @Slot(str, "QVariantMap")
    def saveWidgetArrangement(self, output, arrangement):
        self.widget_arrangements[output] = arrangement

    @Slot()
    def restartComputer(self):
        self.restart_requests += 1

    @Slot()
    def quitPanel(self):
        self.quit_count += 1


class SessionBoundary(QObject):
    microphoneFeedback = Signal(bool)
    headsetChanged = Signal()
    headset_closed = False
    headsetMuted = Property(bool, lambda self: self.headset_closed, notify=headsetChanged)
    volumeFeedback = Signal(int, bool)
    metricsChanged = Signal()

    def __init__(self):
        super().__init__()
        self.mute_requests = 0
        self.volume_requests = []
        self.media_requests = []
        self.readings = {"cpu": 24, "memory": 51, "battery": 76, "charging": True}
        self.playing = {"available": True, "playing": True, "pausable": True,
                        "title": "Audio fixture", "artist": "Local test"}

    audioReady = Property(bool, lambda self: True, constant=True)
    muted = Property(bool, lambda self: False, constant=True)
    volume = Property(int, lambda self: 63, constant=True)
    media = Property("QVariantMap", lambda self: self.playing, notify=metricsChanged)

    @Slot("qlonglong")
    def seekMedia(self, position):
        self.media_requests.append(position)

    def play(self, **changes):
        self.playing = {**self.playing, **changes}
        self.metricsChanged.emit()

    metrics = Property("QVariantMap", lambda self: self.readings, notify=metricsChanged)

    @Slot(int)
    def setVolume(self, percent):
        self.volume_requests.append(percent)

    @Slot()
    def toggleMute(self):
        self.mute_requests += 1

    @Slot(str)
    def mediaCommand(self, command):
        self.media_requests.append(command)


class WallpaperBoundary(QObject):
    changed = Signal()

    def __init__(self):
        super().__init__()
        self.colors = {"left": "#433025", "center": "#302a27", "right": "#252d3d", "accent": "#dfa785", "themeAccent": "#dfa785"}

    tones = Property("QVariantMap", lambda self: self.colors, notify=changed)


class TokenBoundary(QObject):
    activityChanged = Signal()

    def __init__(self):
        super().__init__()
        self.current = []
        self.local_rows = [{"name": "OpenAI", "source": "Codex", "input": 100, "output": 27}]

    local = Property("QVariantList", lambda self: self.local_rows, notify=activityChanged)
    accounts = Property("QVariantList", lambda self: [
        {"name": "OpenAI", "source": "API", "input": 900, "output": 150, "ready": True},
    ], constant=True)
    refreshing = Property(bool, lambda self: False, constant=True)
    activities = Property("QVariantList", lambda self: self.current, notify=activityChanged)

    @Slot(bool)
    def refresh(self, _force):
        pass


class LayoutBoundary(QObject):
    rememberChanged = Signal()
    remember = False

    def set_remember(self, value):
        self.remember = value
        self.rememberChanged.emit()

    rememberScreens = Property(bool, lambda self: self.remember, set_remember, notify=rememberChanged)

    windowMenuChanged = Signal()
    showDesktopCapabilityChanged = Signal()
    showDesktopPendingChanged = Signal()
    showDesktopFinished = Signal(bool)
    showDesktopSupported = Property(bool, lambda self: self.desktop_supported, notify=showDesktopCapabilityChanged)
    showDesktopPending = Property(bool, lambda self: self.desktop_pending, notify=showDesktopPendingChanged)
    coveredOutputsChanged = Signal()
    coveredOutputs = Property("QStringList", lambda self: getattr(self, "covered", []), notify=coveredOutputsChanged)
    fullscreenOutputsChanged = Signal()
    fullscreenOutputs = Property("QStringList", lambda self: getattr(self, "fullscreen", []), notify=fullscreenOutputsChanged)
    dockOutputsChanged = Signal()
    dockOutputs = Property("QStringList", lambda self: getattr(self, "over_dock", []), notify=dockOutputsChanged)
    pointerZoneChanged = Signal()
    pointerZone = Property(str, lambda self: getattr(self, "pointer_zone", ""), notify=pointerZoneChanged)
    pointerSnapshotChanged = Signal()
    pointerSnapshot = Property("QVariantMap", lambda self: getattr(self, "pointer_snapshot", {}), notify=pointerSnapshotChanged)

    def cursor_at(self, zone, output=None, x=None, y=None):
        self.pointer_zone = zone
        self.pointer_snapshot = {"output": output, "x": x, "y": y} if output is not None else {}
        self.pointerZoneChanged.emit()
        self.pointerSnapshotChanged.emit()

    activeProfileChanged = Signal()
    windowNavigationCompleted = Signal(str, bool)
    projectChanged = Signal()
    profilesChanged = Signal()
    restoreReportChanged = Signal()
    previewReady = Signal()
    previewInvalidated = Signal()
    mappedPreviewReady = Signal()
    resumePreviewReady = Signal()
    resumeChanged = Signal()
    tilePreviewChanged = Signal()
    tileUndoChanged = Signal()
    browserPreviewReady = Signal(str, "QVariantList")
    browserPreviewApplied = Signal(str, bool)

    def __init__(self):
        super().__init__()
        self.saved = []
        self.restored = []
        self.window_requests = []
        self.navigation = []
        self.suggestion = {}
        self.active_id = ""
        self.active_mode = ""
        self.project = {}
        self.urls = []
        self.extra_windows = []
        self.desktop_supported = False
        self.desktop_pending = False
        self.desktop_showing = False
        self.desktop_toggle_calls = 0
        self.report_rows = []
        self.retry_rows = []
        self.version_details = []
        self.profile_rows = None
        self.history_actions = []
        self.browser_actions = []
        self.resume_opt_in = False
        self.resume_candidate = {}
        self.resume_actions = []
        self.resume_match = True
        self.mapping_actions = []
        self.mapping_accept = False
        self.mapping_delay = 0
        self.tile_actions = []
        self.tile_preview = {}
        self.tile_undo = False
        self.native_tile_example = False
        self.tile_example_requests = []

    @Slot(str, result="QStringList")
    def savedOutputs(self, profile):
        return ["DP-1"]

    @Slot(str, "QVariantMap", result=bool)
    def previewMappedGeometry(self, profile, selection):
        self.mapping_actions.append(("preview", profile, selection))
        def complete():
            self.report_rows = [{"title":"Editor", "output":"DP-1", "status":"move"}]
            self.restoreReportChanged.emit()
            self.mappedPreviewReady.emit()
        QTimer.singleShot(self.mapping_delay, complete)
        return True

    @Slot(str, result=bool)
    def applyMappedGeometry(self, profile):
        self.mapping_actions.append(("apply", profile))
        return self.mapping_accept

    @Slot()
    def cancelMappedPreview(self):
        self.mapping_actions.append(("cancel",))

    def set_resume_enabled(self, enabled):
        self.resume_opt_in = enabled
        if not enabled: self.resume_candidate = {}
        self.resumeChanged.emit()

    resumeEnabled = Property(bool, lambda self: self.resume_opt_in, set_resume_enabled, notify=resumeChanged)
    resumeSuggestion = Property("QVariantMap", lambda self: self.resume_candidate, notify=resumeChanged)

    @Slot(str, result=bool)
    def previewResume(self, profile):
        self.resume_actions.append(("preview", profile))
        self.report_rows = [{"title": "Editor", "output": "DP-1", "status": "move" if self.resume_match else "unmatched"}]
        self.restoreReportChanged.emit()
        QTimer.singleShot(0, self.resumePreviewReady.emit)
        return True

    @Slot(str, result=bool)
    def applyPreviewedResume(self, profile):
        self.resume_actions.append(("apply", profile))
        return True

    @Slot()
    def cancelResumePreview(self):
        self.resume_actions.append(("cancel",))

    @Slot()
    def dismissResumeSuggestion(self):
        self.resume_candidate = {}
        self.resumeChanged.emit()

    tilePreview = Property("QVariantMap", lambda self: self.tile_preview, notify=tilePreviewChanged)
    canUndoTile = Property(bool, lambda self: self.tile_undo, notify=tileUndoChanged)

    tilePresetPreviewOnly = Property(bool, lambda self: self.native_tile_example, notify=tilePreviewChanged)

    @Slot(str, str, int, result="QVariantMap")
    def previewTilePreset(self, preset, output, gap):
        self.tile_example_requests.append((preset, output, gap))
        return {"previewOnly":True, "aspect":1.8, "output":output, "rows":[
            {"title":"", "index":1, "x":0.01,"y":.01,"width":.48,"height":.98},
            {"title":"", "index":2, "x":.51,"y":.01,"width":.48,"height":.98}]}

    @Slot("QStringList", str, str, int, result=bool)
    def previewTile(self, ids, preset, output, gap):
        self.tile_actions.append(("preview", ids, preset, output, gap))
        self.tile_preview = {"token":"tile-token", "aspect":1.8, "output":output, "rows":[
            {"id":item, "title":item, "index":index+1, "x":index/len(ids),"y":0,"width":1/len(ids),"height":1}
            for index,item in enumerate(ids)]}
        self.tilePreviewChanged.emit()
        return True

    @Slot(str, result=bool)
    def applyPreviewedTile(self, token):
        self.tile_actions.append(("apply", token))
        self.tile_preview = {}; self.tilePreviewChanged.emit()
        self.tile_undo = True; self.tileUndoChanged.emit()
        QTimer.singleShot(0, lambda: self.windowNavigationCompleted.emit("apply-tile", True))
        return True

    @Slot()
    def cancelTilePreview(self):
        self.tile_preview = {}; self.tilePreviewChanged.emit()

    @Slot(result=bool)
    def undoLastTile(self):
        self.tile_actions.append(("undo",))
        self.tile_undo = False; self.tileUndoChanged.emit()
        return True

    @Slot(str, result=str)
    def previewBrowser(self, profile):
        token = "browser-token"
        self.browser_actions.append(("preview", profile))
        QTimer.singleShot(0, lambda: self.browserPreviewReady.emit(token, [
            {"label": "https://first.example", "browser": "chrome", "state": "open"},
            {"label": "https://second.example", "browser": "firefox", "state": "new"},
            {"label": "https://third.example", "browser": "firefox", "state": "unknown"},
        ]))
        return token

    @Slot(str, "QVariantList", result=bool)
    def applyBrowserSelection(self, token, rows):
        self.browser_actions.append(("apply", token, rows))
        QTimer.singleShot(0, lambda: self.browserPreviewApplied.emit(token, True))
        return True

    @Slot(str)
    def cancelBrowserPreview(self, token):
        pass

    @Slot(str, result=bool)
    def preview(self, profile):
        self.history_actions.append(("preview", profile, ""))
        self.report_rows = [{"title":"Editor", "output":"DP-1", "status":"move"}]
        self.restoreReportChanged.emit()
        QTimer.singleShot(0, self.previewReady.emit)
        return True

    @Slot(str, str, result=bool)
    def previewVersion(self, profile, key):
        self.history_actions.append(("preview", profile, key))
        QTimer.singleShot(0, self.previewReady.emit)
        return True

    @Slot(str, str, result="QVariantList")
    def compareVersion(self, profile, key):
        return [{"kind": "monitor", "title": "Editor", "from": "DP-1", "to": "DP-2"}]

    @Slot(str, str, result=bool)
    def applyPreviewedProfile(self, profile, key):
        self.history_actions.append(("apply", profile, key))
        return True

    restoreReport = Property("QVariantList", lambda self: self.report_rows, notify=restoreReportChanged)
    canUndo = Property(bool, lambda self: False, constant=True)

    @Slot(int, result=bool)
    def retryWindow(self, row):
        self.retry_rows.append(row)
        self.report_rows[row] = {**self.report_rows[row], "status": "restored", "retryable": False}
        self.restoreReportChanged.emit()
        return True

    activeProfileId = Property(str, lambda self: self.active_id, notify=activeProfileChanged)
    activeProfileMode = Property(str, lambda self: self.active_mode, notify=activeProfileChanged)

    def set_mode(self, profile_id, mode):
        self.active_id, self.active_mode = profile_id, mode
        self.activeProfileChanged.emit()

    available = Property(bool, lambda self: True, constant=True)
    busy = Property(bool, lambda self: False, constant=True)
    status = Property(str, lambda self: "", constant=True)
    projectSuggestion = Property("QVariantMap", lambda self: self.suggestion, notify=windowMenuChanged)
    projectContext = Property("QVariantMap", lambda self: self.project, notify=projectChanged)

    @Slot(result="QVariantList")
    def projectBrowserUrls(self):
        return self.urls
    windowStatus = Property(str, lambda self: "", notify=windowMenuChanged)
    windowMenu = Property("QVariantMap", lambda self: {
        "windows": [
            {"id": "editor", "app": "kate", "title": "Notlar", "output": "DP-1", "desktop": "İş"},
            {"id": "terminal", "app": "konsole", "title": "Terminal", "output": "DP-2", "desktop": "Atölye"},
        ] + self.extra_windows,
        "outputs": getattr(self, "tile_outputs", []),
        "desktops": [
            {"id": "first", "name": "İş", "current": True},
            {"id": "second", "name": "Atölye", "current": False},
        ],
    }, notify=windowMenuChanged)
    profiles = Property("QVariantList", lambda self: self.profile_rows if self.profile_rows is not None else [
        {"id": "saved-work", "name": "Yazılım", "windows": 3, "monitors": 2, "versionDetails": self.version_details},
    ], notify=profilesChanged)

    @Slot(str, result=bool)
    def save(self, name):
        self.saved.append(name)
        return True

    @Slot(str)
    def apply(self, profile_id):
        self.restored.append(profile_id)

    @Slot(str, result=bool)
    def applyAdaptedGeometry(self, profile_id):
        self.restored.append(profile_id)
        return True

    @Slot(str)
    def refreshWindows(self, output):
        self.window_requests.append(output)

    @Slot(result=bool)
    def toggleDesktop(self):
        if not self.desktop_supported or self.desktop_pending:
            return False
        self.desktop_pending = True
        self.desktop_toggle_calls += 1
        self.showDesktopPendingChanged.emit()
        def finish():
            self.desktop_pending = False
            self.desktop_showing = not self.desktop_showing
            self.showDesktopPendingChanged.emit()
            self.showDesktopFinished.emit(True)
        QTimer.singleShot(160, finish)
        return True

    @Slot(str, str)
    def focusWindow(self, window_id, _output):
        self.navigation.append(("window", window_id))
        self.windowNavigationCompleted.emit("focus-window", True)

    @Slot(str, str)
    def minimizeWindow(self, window_id, _output):
        self.navigation.append(("minimize", window_id))

    @Slot(str, str)
    def closeWindow(self, window_id, _output):
        self.navigation.append(("close", window_id))

    @Slot("QStringList", str)
    def closeWindows(self, window_ids, _output):
        self.navigation.append(("close-all", tuple(window_ids)))

    @Slot(str, str, str)
    def moveWindow(self, window_id, kind, target):
        self.navigation.append(("move", window_id, kind, target))

    @Slot(str, str)
    def switchDesktop(self, desktop_id, _output):
        self.navigation.append(("desktop", desktop_id))
        self.windowNavigationCompleted.emit("switch-desktop", True)


class OverviewBoundary(QObject):
    projectTabsChecked = Signal(str, "QVariantMap")
    buildResultsChanged = Signal()
    integrationChecksChanged = Signal()
    integrationObservationsChanged = Signal()

    def __init__(self):
        super().__init__()
        self.requested = []
        self.logs_opened = 0
        self.log_names = []
        self.can_open_log = True
        self.build = []
        self.running_build = []
        self.build_history = []
        self.build_cleared = 0
        self.integration_checks = {}
        self.integration_observations = {}
        self.integration_refreshes = 0

    integrationChecks = Property("QVariantMap", lambda self: self.integration_checks, notify=integrationChecksChanged)
    integrationObservations = Property("QVariantMap", lambda self: self.integration_observations, notify=integrationObservationsChanged)

    @Slot()
    def refreshIntegrationChecks(self):
        self.integration_refreshes += 1

    buildRunning = Property("QVariantList", lambda self: self.running_build, notify=buildResultsChanged)
    buildHistory = Property("QVariantList", lambda self: self.build_history, notify=buildResultsChanged)
    buildResults = Property("QVariantList", lambda self: self.build, notify=buildResultsChanged)

    @Slot()
    def refreshWeather(self):
        pass

    @Slot(str)
    def refreshBuildResult(self, _project):
        pass

    @Slot()
    def clearBuildResults(self):
        self.build_cleared += 1

    @Slot("QVariantList", result=str)
    def checkProjectTabs(self, urls):
        self.requested.append(urls)
        return f"test-request-{len(self.requested)}"

    @Slot(str, result=bool)
    def openBuildLog(self, log):
        self.logs_opened += 1
        self.log_names.append(log)
        return self.can_open_log


class RecordingBoundary(QObject):
    recording = Property(bool, lambda self: True, constant=True)
    streaming = Property(bool, lambda self: False, constant=True)


class NotificationsBoundary(QObject):
    def __init__(self, activities, history):
        super().__init__()
        self.current = activities
        self.past = history
        self.opened = []
        self.unavailable = set()

    activities = Property("QVariantList", lambda self: self.current, constant=True)
    history = Property("QVariantList", lambda self: self.past, constant=True)

    @Slot(str, str, str, result=bool)
    def openSession(self, source, session, cwd):
        self.opened.append((source, session, cwd))
        return session not in self.unavailable

    @Slot(str, result=bool)
    def openHistory(self, identifier):
        self.opened.append(identifier)
        return True


class JobsBoundary(QObject):
    jobsChanged = Signal()
    finished = Signal("QVariantMap")
    rows = []
    jobs = Property("QVariantList", lambda self: self.rows, notify=jobsChanged)
    countsChanged = Signal()
    totals = {}
    counts = Property("QVariantMap", lambda self: self.totals, notify=countsChanged)


class OsdBoundary(QObject):
    progress = Signal(str, int, int, str)
    message = Signal(str, str)
    replacesDesktopChanged = Signal()
    replacesDesktop = Property(bool, lambda self: True, constant=True)


class LimitsBoundary(QObject):
    limitsChanged = Signal()
    rows = []
    limits = Property("QVariantList", lambda self: self.rows, notify=limitsChanged)


class CustomLimitsBoundary(LimitsBoundary):
    customFeedChanged = Signal()
    enabled = True
    status = "ready"
    customFeedSupported = Property(bool, lambda self: True, constant=True)
    customFeedEnabled = Property(bool, lambda self: self.enabled, notify=customFeedChanged)
    customFeedStatus = Property(str, lambda self: self.status, notify=customFeedChanged)

    def __init__(self):
        super().__init__()
        self.rows = [
            {"source": "Local · Personal", "custom": True, "windows": [
                {"label": "Tokens", "minutes": 5, "used": 20, "resetsAt": 0, "custom": True},
                {"label": "Weekly", "minutes": 10080, "used": 40, "resetsAt": 0, "custom": True}
            ]},
            {"source": "Local · Work", "custom": True, "windows": [
                {"label": "Daily", "minutes": 1440, "used": 30, "resetsAt": 0, "custom": True}
            ]}
        ]
        self.refreshed = False

    @Slot()
    def refresh(self):
        self.refreshed = True

    @Slot()
    def removeCustomFeed(self):
        self.enabled = False
        self.status = "disabled"
        self.rows = []
        self.customFeedChanged.emit()
        self.limitsChanged.emit()


class StudioBoundary(QObject):
    audioChanged = Signal()

    def __init__(self):
        super().__init__()
        self.state = {"apps": [], "streams": []}
        self.muted = []
        self.levels = []
        self.open_mixer = False

    audio = Property("QVariantMap", lambda self: self.state, notify=audioChanged)
    mixing = Property(bool, lambda self: self.open_mixer, lambda self, value: setattr(self, "open_mixer", value))

    @Slot()
    def refreshAudio(self):
        pass

    @Slot("QVariantList", int)
    def setPlayerVolume(self, indexes, percent):
        self.levels.append((list(indexes), percent))

    @Slot("QVariantList", bool)
    def mutePlayer(self, indexes, muted):
        self.muted.append((list(indexes), muted))

    @Slot(int, bool)
    def muteStream(self, index, muted):
        self.muted.append((index, muted))


class ApprovalsBoundary(QObject):
    pendingChanged = Signal()

    def __init__(self):
        super().__init__()
        self.rows = []
        self.answers = []

    pending = Property("QVariantList", lambda self: self.rows, notify=pendingChanged)

    def show(self, rows):
        self.rows = rows
        self.pendingChanged.emit()

    @Slot(str, bool, result=bool)
    def answer(self, identifier, allow):
        self.answers.append((identifier, allow))
        self.show(self.rows[1:])
        return True


class ClipsBoundary(QObject):
    entriesChanged = Signal()

    def __init__(self):
        super().__init__()
        self.calls = []

    available = Property(bool, lambda self: True, constant=True)
    entries = Property("QVariantList", lambda self: [
        {"index": 0, "text": "ilk metin", "title": "ilk metin", "kind": "text", "lines": 1},
        {"index": 2, "text": "https://example.org", "title": "https://example.org", "kind": "link", "lines": 1},
        {"index": 3, "text": "#ff8800", "title": "#ff8800", "kind": "color", "color": "#ff8800", "lines": 1},
    ], notify=entriesChanged)

    @Slot()
    def refresh(self):
        self.calls.append("refresh")

    @Slot()
    def forget(self):
        self.calls.append("forget")

    @Slot(str)
    def copy(self, text):
        self.calls.append(("copy", text))

    @Slot(int, bool)
    def choose(self, index, paste):
        self.calls.append((index, paste))


class ScreenPrivacyBoundary(QObject):
    changed = Signal()
    private = False
    presenting = False
    clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
    presentationMode = Property(bool, lambda self: self.presenting, notify=changed)


class GameBoundary(QObject):
    activeChanged = Signal()
    automaticChanged = Signal()
    ended = Signal("qlonglong")

    def __init__(self):
        super().__init__()
        self.on = False

    def set_manual(self, value):
        self.on = value
        self.activeChanged.emit()

    active = Property(bool, lambda self: self.on, notify=activeChanged)
    manual = Property(bool, lambda self: self.on, set_manual, notify=activeChanged)
    automatic = Property(bool, lambda self: True, notify=automaticChanged)


class DayBoundary(QObject):
    changed = Signal()
    enabledChanged = Signal()

    def __init__(self, rows):
        super().__init__()
        self.rows, self.on, self.cleared = rows, True, 0

    entries = Property("QVariantList", lambda self: self.rows, notify=changed)
    seconds = Property(int, lambda self: sum(row["seconds"] for row in self.rows), notify=changed)
    week = Property("QVariantList", lambda self: [{"date": f"2026-12-{19 + day}", "seconds": value} for day, value in
                                                  enumerate((0, 7200, 20000, 14400, 1200, 26000, 9320))], notify=changed)
    weekEntries = Property("QVariantList", lambda self: [dict(row, seconds=row["seconds"] * 5) for row in self.rows], notify=changed)

    def set_enabled(self, value):
        self.on = value
        self.enabledChanged.emit()

    enabled = Property(bool, lambda self: self.on, set_enabled, notify=enabledChanged)

    @Slot()
    def refresh(self):
        self.changed.emit()

    @Slot(bool)
    def clear(self, _whole_week):
        self.rows = []
        self.changed.emit()


class PlannerBoundary(QObject):
    eventsChanged = Signal()
    tasksChanged = Signal()

    def __init__(self):
        super().__init__()
        self.rows, self.joined = [], []

    events = Property("QVariantList", lambda self: self.rows, notify=eventsChanged)
    tasks = Property("QVariantList", lambda self: [], notify=tasksChanged)

    def plan(self, minutes, title, link=""):
        start = QDateTime.currentDateTime().addSecs(60 * minutes)
        self.rows = self.rows + [{"id": title, "title": title, "link": link,
                                  "date": start.toString("yyyy-MM-dd"), "time": start.toString("HH:mm")}]
        self.eventsChanged.emit()

    @Slot(str, str, str, str, result=bool)
    def addEvent(self, date, time, title, link):
        self.rows = self.rows + [{"id": title, "title": title, "link": link, "date": date, "time": time}]
        self.eventsChanged.emit()
        return True

    @Slot(float, str, result=bool)
    def addReminder(self, at, title):
        self.rows = self.rows + [{"id": title, "title": title, "kind": "reminder", "at": at, "date": "2026-12-25", "time": "10:00"}]
        self.eventsChanged.emit()
        return True

    @Slot(str, result=bool)
    def removeEvent(self, identifier):
        self.rows = [row for row in self.rows if row["id"] != identifier]
        self.eventsChanged.emit()
        return True

    @Slot(str, result=bool)
    def joinEvent(self, identifier):
        self.joined.append(identifier)
        return True


class FilesBoundary(QObject):
    resultsChanged = Signal()

    def __init__(self):
        super().__init__()
        self.rows = []
        self.asked = []
        self.opened = []

    results = Property("QVariantList", lambda self: self.rows, notify=resultsChanged)

    @Slot(str)
    def search(self, text):
        self.asked.append(text)

    @Slot(str, bool, result=bool)
    def open(self, path, folder):
        self.opened.append((path, folder))
        return True


class PanelTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.app = QGuiApplication.instance() or QGuiApplication([])
        cls.app.setQuitOnLastWindowClosed(False)

    def setUp(self):
        self.desktop = DesktopBoundary()
        self.session = SessionBoundary()
        self.layouts = LayoutBoundary()
        self.overview = OverviewBoundary()
        self.wallpaper = WallpaperBoundary()
        self.tokens = TokenBoundary()
        self.engine = QQmlApplicationEngine()
        self.engine.rootContext().setContextProperty("desktop", self.desktop)
        self.engine.rootContext().setContextProperty("prizmaSession", self.session)
        self.engine.rootContext().setContextProperty("prizmaLayouts", self.layouts)
        self.engine.rootContext().setContextProperty("prizmaOverview", self.overview)
        self.engine.rootContext().setContextProperty("prizmaWallpaper", self.wallpaper)
        self.engine.rootContext().setContextProperty("prizmaTokens", self.tokens)
        self.engine.addImageProvider("desktop-icons", Icons())
        self.engine.load(QUrl.fromLocalFile(str(Path(__file__).resolve().parents[1] / "ui/Main.qml")))
        self.assertTrue(self.engine.rootObjects(), "Main.qml must load")
        self.window = self.engine.rootObjects()[0]
        self.window.setProperty("dockSize", 100)
        self.worn = {name: self.window.property(name) for name in ("custom", "layoutProfile", "dockIconStyle", "tabIconStyle", "reducedMotion",
                                                                   "focusQuietEnabled", "focusBuildFailures", "focusObsStatus", "themePackStore", "widgetPackStore", "language", "lowEffects", "gameLightEffects", "momentMode")}
        self.window.show()
        self.window.requestActivate()
        QTest.qWait(90)

    def tearDown(self):
        # Settings outlive a test. Restore the appearance, locale, packs and focus filters.
        for name, value in self.worn.items():
            self.window.setProperty(name, value)
        self.window.close()
        self.engine.deleteLater()
        QTest.qWait(10)

    def find_item(self, name, old_text=None):
        def descendants(item):
            for child in item.childItems():
                # Qt returns QQuickItem children. Never skip an unexpected
                # wrapper: doing so could hide the requested target.
                self.assertIsInstance(child, QQuickItem, "unexpected visual-child wrapper")
                yield child
                yield from descendants(child)

        items = list(descendants(self.window.contentItem()))
        item = next((child for child in items if child.objectName() == name), None)
        if item is None and old_text:
            item = next((child for child in items
                         if child.property("text") == old_text and child.isVisible()
                         and child.property("down") is not None), None)
        self.assertIsNotNone(item, name)
        return item

    def accessible_text(self, item, role=QAccessible.Text.Name):
        # QAccessible owns this interface, not PySide. Qt can delete it when
        # a delegate is recreated even when a Python wrapper still appears
        # valid. Read the value immediately; never retain the borrowed wrapper
        # across a model/group change or QTest event processing.
        interface = QAccessible.queryAccessibleInterface(item)
        self.assertIsNotNone(interface, item.objectName())
        text = interface.text(role)
        del interface
        return text

    def capture(self, name):
        if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
            self.window.grabWindow().save(f"{folder}/{name}.png")

    def click(self, name, old_text=None):
        item = self.find_item(name, old_text)
        self.assertTrue(item.isVisible() and item.isEnabled(), name)
        view = item.parentItem()
        while view is not None and view.property("contentY") is None:
            view = view.parentItem()
        if view is not None and view.property("contentHeight") > view.height():  # Scrolled to, as a hand would.
            top = item.mapToItem(view, QPointF(0, 0)).y()
            if top < 0 or top + item.height() > view.height():
                room = view.property("contentHeight") - view.height()
                view.setProperty("contentY", max(0, min(room, view.property("contentY") + top - view.height() / 2)))
        pos = item.mapToScene(QPointF(item.width() / 2, item.height() / 2))
        for _ in range(20):  # Pages unfold from the island; nobody clicks a button that is still on its way.
            QTest.qWait(30)
            before, pos = pos, item.mapToScene(QPointF(item.width() / 2, item.height() / 2))
            if before == pos:
                break
        QTest.mouseClick(self.window, Qt.LeftButton, Qt.NoModifier, QPoint(round(pos.x()), round(pos.y())))
        QTest.qWait(120)

    def open_calendar_day(self, day):
        self.click("calendarDay-" + str(day))
        if self.find_item("calendarPane").property("page") == "month":
            self.click("calendarOpenSelectedDay")

    def test_attention_prioritizes_approval_and_failure_over_new_completions(self):
        now = QDateTime.currentMSecsSinceEpoch()
        jobs = NotificationsBoundary([
            {"source": "Codex", "project": "Recent 1", "session": "recent-1", "phase": "finished", "updated": now},
            {"source": "Codex", "project": "Recent 2", "session": "recent-2", "phase": "finished", "updated": now - 10},
            {"source": "Claude", "project": "Failed", "session": "failed", "phase": "failed", "updated": now - 30},
            {"source": "Gemini", "project": "Approval", "session": "approval", "phase": "approval", "updated": now - 50},
        ], [])
        self.engine.rootContext().setContextProperty("prizmaPromptNotifications", jobs)
        self.window.setProperty("mode", "overview")
        QTest.qWait(350)
        first = self.find_item("overviewAttention0")
        second = self.find_item("overviewAttention1")
        self.assertIn("Approval", self.accessible_text(first))
        self.assertIn("Failed", self.accessible_text(second))

    def test_agent_observation_filters_and_reported_elapsed_are_read_only(self):
        now = QDateTime.currentMSecsSinceEpoch()
        notifications = NotificationsBoundary([
            {"source":"Agent","project":"Worker A","session":"feed:a","phase":"running","active":True,"updated":now,
             "agentFeed":True,"agentProvider":"codex","agentWorkspaceKey":"hash-one","agentWorkspaceLabel":"Game","agentTask":"Review animation","agentElapsedMs":75000,"actionable":False},
            {"source":"Agent","project":"Worker B","session":"feed:b","phase":"question","active":True,"updated":now,
             "agentFeed":True,"agentProvider":"claude","agentWorkspaceKey":"hash-two","agentWorkspaceLabel":"Game","agentTask":"Check tests","agentElapsedMs":30000,"actionable":False},
            {"source":"Codex","project":"Native session","session":"native-fixture","phase":"finished","active":False,"updated":now},
        ], [])
        self.engine.rootContext().setContextProperty("prizmaPromptNotifications", notifications)
        self.window.setProperty("mode", "sessions")
        QTest.qWait(350)
        rows = self.find_item("promptSessionsList")
        self.assertEqual(rows.property("count"), 3)
        self.assertIn("Review animation", self.find_item("agentObservationDetail").property("text"))
        self.assertEqual(self.find_item("agentObservedElapsed").property("text"), "01:15")
        QTest.qWait(1100)
        self.assertEqual(self.find_item("agentObservedElapsed").property("text"), "01:15", "reported elapsed does not advance")
        self.click("agentState-attention")
        QTest.qWait(70)
        self.assertEqual(rows.property("count"), 1)
        self.assertIn("Check tests", self.find_item("agentObservationDetail").property("text"))
        self.click("agentState-all")
        provider = self.find_item("agentProviderFilter")
        self.assertEqual(list(provider.property("model")), ["Tüm sağlayıcılar", "Claude Code", "Codex"])
        provider.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_End)
        QTest.qWait(100)
        self.assertEqual(rows.property("count"), 1)
        self.assertIn("Review animation", self.find_item("agentObservationDetail").property("text"))
        self.assertFalse(self.find_item("promptSessionRow").property("actionable"))
        workspace = self.find_item("agentWorkspaceFilter")
        self.assertEqual(list(workspace.property("model")), ["Tüm çalışma alanları", "Game · 1", "Game · 2"])
        provider.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Home)
        workspace.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_End)
        QTest.qWait(100)
        self.assertEqual(rows.property("count"), 1)
        self.assertIn("Check tests", self.find_item("agentObservationDetail").property("text"))
        self.assertEqual(notifications.opened, [])
        class Privacy(QObject):
            clipboardPrivate = Property(bool, lambda self: True, constant=True)
            presentationMode = Property(bool, lambda self: False, constant=True)
        privacy = Privacy()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        QTest.qWait(180)
        self.assertEqual(rows.property("count"), 1)
        self.assertTrue(self.find_item("promptSessionRow").property("actionable"), "native session routing preserved")
        self.assertFalse(self.find_item("agentSessionStateFilter").isVisible())
        self.assertEqual(notifications.opened, [])

    def test_agent_feed_pending_file_selection_is_revoked_by_privacy(self):
        class FeedBoundary(NotificationsBoundary):
            agentFeedSupported = Property(bool, lambda self:True, constant=True)
            agentFeedEnabled = Property(bool, lambda self:False, constant=True)
            agentFeedStatus = Property(str, lambda self:"disabled", constant=True)
            choices = []
            @Slot(QUrl,result=bool)
            def chooseAgentFeed(self,url):
                self.choices.append(url.toString())
                return bool(url.toString())
        class Privacy(QObject):
            changed = Signal()
            private = False
            clipboardPrivate = Property(bool, lambda self:self.private, notify=changed)
            presentationMode = Property(bool, lambda self:False, constant=True)
        tools,feed = Privacy(),FeedBoundary([],[])
        self.engine.rootContext().setContextProperty("notchTools",tools)
        self.engine.rootContext().setContextProperty("prizmaPromptNotifications",feed)
        self.window.setProperty("sessionHistory",False)
        self.window.setProperty("mode","sessions")
        QTest.qWait(350)
        self.click("agentFeedChoose")
        picker = self.window.findChild(QObject,"agentStatusFilePicker")
        self.assertTrue(picker.property("visible"))
        pane=self.find_item("sessionsPane")
        tools.private=True
        tools.changed.emit()
        self.assertFalse(picker.property("visible"))
        tools.private=False
        tools.changed.emit()
        # New explicit picker, before old dialog's deferred destruction.
        # Deliver stale accepted callback including a concrete synthetic URL.
        pane.openAgentChooser()
        current=pane.property("activeAgentChooser")
        self.assertIsNotNone(current)
        self.assertNotEqual(current,picker)
        from shiboken6 import isValid
        self.assertTrue(isValid(picker))
        pane.acceptAgentChooser(picker,QUrl("file:///fixture/stale-agent-status.json"))
        picker.accepted.emit()
        QTest.qWait(80)
        self.assertEqual(feed.choices,[],"old picker must not call feed backend after privacy exit/reopen")
        self.assertTrue(current.property("visible"))
        self.assertEqual(pane.property("routeError"),"")
        pane.acceptAgentChooser(current,QUrl("file:///fixture/new-feed.json"))
        QTest.qWait(80)
        self.assertEqual(feed.choices,["file:///fixture/new-feed.json"])
        self.assertIsNone(self.window.findChild(QObject,"agentStatusFilePicker"))

    def test_phone_share_picker_revokes_old_selection_on_privacy_and_device_change(self):
        class PhoneBoundary(StudioBoundary):
            phonesChanged = Signal()
            phoneState = Property(str, lambda self: "", constant=True)
            status = Property(str, lambda self: "", constant=True)
            phones = Property("QVariantList", lambda self: self.rows, notify=phonesChanged)
            def __init__(self):
                super().__init__()
                self.rows = [{"id": "fixture-A", "name": "Fixture A", "reachable": True,
                              "supported": ["kdeconnect_share"], "plugins": ["kdeconnect_share"]}]
                self.shares = []
            @Slot()
            def refreshPhones(self): pass
            @Slot()
            def stopMeter(self): pass
            @Slot(str, QUrl)
            def share(self, identifier, url): self.shares.append((identifier, url.toString()))
        tools, studio = ScreenPrivacyBoundary(), PhoneBoundary()
        self.engine.rootContext().setContextProperty("notchTools", tools)
        self.engine.rootContext().setContextProperty("prizmaDeviceStudio", studio)
        self.window.setProperty("mode", "phone")
        QTest.qWait(350)
        self.click("phoneShare-fixture-A", "Dosya gönder")
        picker = self.window.findChild(QObject, "phoneShareFilePicker")
        self.assertTrue(picker.property("visible"))
        pane = self.find_item("deviceStudioPane")
        from shiboken6 import isValid
        tools.private = True
        tools.changed.emit()
        self.assertFalse(picker.property("visible"), "private mode must revoke a pending phone-file send")
        self.assertEqual(studio.shares, [])
        self.assertEqual(pane.property("phoneRows").toVariant(), [])
        self.assertIsNone(pane.property("activePhoneSharePicker"))
        tools.private = False
        tools.changed.emit()
        # An old callback before deferred destruction cannot use a freshly
        # opened chooser, even when the same phone is again reachable.
        pane.openPhoneSharePicker("fixture-A")
        current=pane.property("activePhoneSharePicker")
        self.assertIsNotNone(current)
        self.assertNotEqual(current,picker)
        self.assertTrue(isValid(picker))
        pane.acceptPhoneSharePicker(picker,QUrl("file:///fixture/stale.txt"))
        picker.accepted.emit()
        QTest.qWait(50)
        self.assertEqual(studio.shares, [])
        self.assertTrue(current.property("visible"))
        # A different row changing must not revoke this target's review.
        studio.rows.append({"id":"fixture-B", "name":"Fixture B", "reachable":False,
                           "supported":["kdeconnect_share"], "plugins":[]})
        studio.phonesChanged.emit()
        self.assertTrue(current.property("visible"))
        # The selected phone temporarily loses its share plugin. Its old
        # picker must close, permanently, even if the plugin returns.
        studio.rows[0] = dict(studio.rows[0],plugins=[])
        studio.phonesChanged.emit()
        self.assertFalse(current.property("visible"))
        studio.rows[0] = dict(studio.rows[0],plugins=["kdeconnect_share"])
        studio.phonesChanged.emit()
        self.assertTrue(isValid(current))
        pane.acceptPhoneSharePicker(current,QUrl("file:///fixture/wrong-plugin.txt"))
        current.accepted.emit()
        self.assertEqual(studio.shares, [])
        pane.openPhoneSharePicker("fixture-A")
        changed = pane.property("activePhoneSharePicker")
        self.assertTrue(changed.property("visible"))
        # A contradictory duplicate ID is not an exact current target.
        studio.rows.append(dict(studio.rows[0]))
        studio.phonesChanged.emit()
        self.assertFalse(changed.property("visible"))
        pane.openPhoneSharePicker("fixture-A")
        self.assertIsNone(pane.property("activePhoneSharePicker"))
        studio.rows.pop()
        studio.phonesChanged.emit()
        pane.acceptPhoneSharePicker(changed,QUrl("file:///fixture/ambiguous.txt"))
        self.assertEqual(studio.shares, [])
        # Leaving the phone tab cancels the exact old dialog, no rearm.
        pane.openPhoneSharePicker("fixture-A")
        tabbed = pane.property("activePhoneSharePicker")
        self.assertTrue(tabbed.property("visible"))
        pane.setProperty("tab", 0)
        self.assertFalse(tabbed.property("visible"))
        pane.setProperty("tab", 3)
        pane.acceptPhoneSharePicker(tabbed,QUrl("file:///fixture/wrong-tab.txt"))
        self.assertEqual(studio.shares, [])
        QTest.qWait(100)
        self.click("phoneShare-fixture-A")
        final=pane.property("activePhoneSharePicker")
        self.assertTrue(final.property("visible"))
        pane.acceptPhoneSharePicker(final,QUrl("file:///fixture/selected.txt"))
        # Duplicate acceptance is rejected, same as a late signal.
        pane.acceptPhoneSharePicker(final,QUrl("file:///fixture/duplicate.txt"))
        QTest.qWait(100)
        self.assertEqual(studio.shares,[("fixture-A","file:///fixture/selected.txt")])
        self.assertIsNone(self.window.findChild(QObject,"phoneShareFilePicker"))

    def test_generic_agent_status_does_not_route_or_approve(self):
        now = QDateTime.currentMSecsSinceEpoch()
        notifications = NotificationsBoundary([
            {"source": "Agent", "project": "Worker A", "session": "feed:privatehash", "phase": "question",
             "agentFeed": True, "actionable": False, "active": True, "updated": now},
            {"source": "Agent", "project": "Worker B", "session": "feed:otherhash", "phase": "approval",
             "agentFeed": True, "actionable": False, "active": True, "updated": now},
        ], [])
        self.engine.rootContext().setContextProperty("prizmaPromptNotifications", notifications)
        self.window.setProperty("mode", "overview")
        QTest.qWait(350)
        button = self.find_item("overviewAttention0")
        self.assertNotIn("vatehash", self.accessible_text(button))
        button.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(300)
        self.assertEqual(self.window.property("mode"), "sessions")
        self.assertEqual(notifications.opened, [])
        row = self.find_item("promptSessionRow")
        self.assertFalse(row.property("actionable"))
        self.window.setProperty("mode", "tokens")
        QTest.qWait(200)
        self.assertFalse(self.find_item("openActivePromptSource").isVisible())
        self.assertEqual(notifications.opened, [])

    def test_overview_optional_builtin_cards_hide_pack_and_restore_without_hiding_bell(self):
        self.window.setProperty("mode", "appearance")
        QTest.qWait(300)
        self.click("settingsSection1")
        self.assertEqual(self.window.property("overviewHiddenCardStore"), "[]")
        self.click("overviewCard-date")
        self.assertEqual(self.window.property("overviewHiddenCardStore"), '["date"]')
        self.window.setProperty("mode", "overview")
        QTest.qWait(350)
        date = self.find_item("widgetDate")
        focus = self.find_item("widgetFocus")
        weather = self.find_item("widgetWeather")
        load = self.find_item("widgetLoad")
        bell = self.find_item("overviewCompactBell")
        grid = self.find_item("overviewBuiltinGrid")
        self.assertFalse(date.isVisible())
        self.assertTrue(focus.isVisible() and weather.isVisible() and load.isVisible() and bell.isVisible())
        self.assertAlmostEqual(focus.x(), 0, delta=1)
        self.assertAlmostEqual(weather.x(), focus.width()+9, delta=1)
        self.assertAlmostEqual(load.width(), grid.width(), delta=1)
        self.assertEqual(grid.property("implicitHeight"), 218)
        self.assertFalse(self.find_item("widgetBell").isVisible())
        self.capture("overview-builtins-compact")
        self.window.setProperty("mode", "appearance")
        QTest.qWait(300)
        self.click("settingsSection1")
        item = self.find_item("overviewCard-focus")
        item.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Space)
        QTest.qWait(50)
        self.click("overviewCard-weather")
        self.click("overviewCard-load")
        self.assertEqual(self.window.property("overviewHiddenCardStore"), '["date","focus","weather","load"]')
        self.window.setProperty("mode", "overview")
        QTest.qWait(350)
        self.assertTrue(self.find_item("overviewCompactBell").isVisible())
        self.assertFalse(self.find_item("overviewBuiltinGrid").isVisible())
        self.assertEqual(self.find_item("overviewBuiltinGrid").property("implicitHeight"), 0)
        self.click("overviewCompactBell")
        self.assertEqual(self.window.property("mode"), "sessions")
        self.window.setProperty("mode", "appearance")
        QTest.qWait(300)
        self.click("settingsSection1")
        self.click("overviewCardsReset")
        self.assertEqual(self.window.property("overviewHiddenCardStore"), "[]")
        self.window.setProperty("mode", "overview")
        QTest.qWait(350)
        grid = self.find_item("overviewBuiltinGrid")
        self.assertEqual(grid.property("implicitHeight"),218)
        for name in ("widgetDate","widgetFocus","widgetWeather","widgetLoad","widgetBell"):
            self.assertTrue(self.find_item(name).isVisible(),name)
        self.window.setProperty("overviewHiddenCardStore", '["approval"]')
        QTest.qWait(50)
        self.assertEqual(grid.property("implicitHeight"),218)
        self.assertEqual(self.window.property("overviewHiddenCardStore"), '["approval"]',
                         "invalid persisted data is neither activated nor silently rewritten")
        self.window.setProperty("overviewHiddenCardStore", '["date"]')
        self.engine.rootContext().setContextProperty("prizmaSafeMode", True)
        QTest.qWait(100)
        self.assertTrue(self.find_item("widgetDate").isVisible(), "safe mode restores default layout")
        self.assertEqual(self.window.property("overviewHiddenCardStore"), '["date"]')
        self.engine.rootContext().setContextProperty("prizmaSafeMode", False)
        privacy = ScreenPrivacyBoundary()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        privacy.private=True
        privacy.changed.emit()
        self.window.setProperty("mode", "appearance")
        QTest.qWait(300)
        self.click("settingsSection1")
        self.assertFalse(self.find_item("overviewCard-date").isEnabled())
        self.assertFalse(self.find_item("overviewCardsReset").isEnabled())
        self.assertFalse(self.window.setOverviewCardShown("date", True))
        self.assertFalse(self.window.resetOverviewCards())
        self.assertEqual(self.window.property("overviewHiddenCardStore"), '["date"]')
        privacy.private=False
        privacy.changed.emit()
        QTest.qWait(50)
        self.click("overviewCardsReset")
        self.assertEqual(self.window.property("overviewHiddenCardStore"), "[]")

    def test_overview_routes_same_named_ai_jobs_by_session_id(self):
        now = QDateTime.currentMSecsSinceEpoch()
        closed = "10000000-0000-0000-0000-000000000001"
        ready = "20000000-0000-0000-0000-000000000002"
        jobs = NotificationsBoundary([
            {"source": "Codex", "project": "Demo", "session": closed, "cwd": "/old/Demo",
             "active": False, "phase": "finished", "updated": now},
            {"source": "Codex", "project": "Demo", "session": ready, "cwd": "/new/Demo",
             "active": False, "phase": "finished", "updated": now},
        ], [])
        jobs.unavailable.add(closed)
        self.engine.rootContext().setContextProperty("prizmaPromptNotifications", jobs)
        self.window.setWidth(312)
        self.window.setProperty("mode", "overview")
        QTest.qWait(350)
        first = self.find_item("overviewAttention0")
        second = self.find_item("overviewAttention1")
        for button, suffix in [(first, "00000001"), (second, "00000002")]:
            label = self.accessible_text(button)
            self.assertIn("Demo", label)
            self.assertIn(suffix, label)
            self.assertNotIn("/old/", label)
            self.assertNotIn("/new/", label)
        first.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(60)
        self.assertTrue(self.find_item("overviewSessionError").isVisible())
        self.assertEqual(self.window.property("mode"), "overview")
        second.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(jobs.opened, [("Codex", closed, "/old/Demo"), ("Codex", ready, "/new/Demo")])
        self.assertEqual(self.window.property("mode"), "")

    def test_overview_tab_check_keeps_keyboard_focus_and_fits_narrow_panel(self):
        self.window.setWidth(312)
        self.layouts.project = {"path": "/fixture/project", "name": "Fixture"}
        self.layouts.urls = ["https://public.example/fixture"]
        self.layouts.projectChanged.emit()
        self.window.setProperty("mode", "overview")
        QTest.qWait(350)
        check = self.find_item("projectTabCheck", "Proje sekmelerini kontrol et")
        check.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Space)
        QTest.qWait(40)
        self.assertEqual(self.overview.requested, [self.layouts.urls])
        self.assertTrue(check.hasActiveFocus(), "async check must not drop keyboard focus")
        QTest.keyClick(self.window, Qt.Key_Space)
        self.assertEqual(len(self.overview.requested), 1, "pending requests must not be duplicated")

        self.overview.projectTabsChecked.emit("test-request-1", {
            "state": "partial", "count": 1, "hosts": ["public.example"],
            "browsers": {"chrome": "replied", "chromium": "no-endpoint", "firefox": "no-reply"},
        })
        QTest.qWait(120)
        diagnostics = self.find_item("projectTabDiagnostics", "Tarayıcı tanısı")
        self.assertTrue(check.hasActiveFocus())
        self.assertEqual(self.accessible_text(check), "Proje sekmelerini kontrol et")
        self.assertIn("Kısmi sonuç", self.accessible_text(check, QAccessible.Text.Description))
        self.assertGreaterEqual(diagnostics.y(), check.y() + check.height(),
                                "actions stack rather than overflow at this width")
        for button in [check, diagnostics]:
            self.assertLessEqual(button.x() + button.width(), button.parentItem().width() + 1)
        QTest.keyClick(self.window, Qt.Key_Tab)
        QTest.qWait(60)
        self.assertTrue(diagnostics.hasActiveFocus())
        scroll = self.find_item("overviewScroll")
        position = diagnostics.mapToItem(scroll, QPointF(0, 0))
        self.assertGreaterEqual(position.y(), -1)
        self.assertLessEqual(position.y() + diagnostics.height(), scroll.height() + 1)
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(self.window.property("mode"), "studio")

    def test_quiet_focus_filters_build_and_obs_attention_independently(self):
        studio = RecordingBoundary()
        self.engine.rootContext().setContextProperty("prizmaDeviceStudio", studio)
        self.overview.build = [{"kind": "test", "project": "Fixture", "exitCode": 1, "durationMs": 1200, "log": "test.log"}]
        self.overview.buildResultsChanged.emit()
        self.window.setWidth(312)
        self.window.setProperty("mode", "overview")
        QTest.qWait(350)

        def visible_attention():
            def descendants(item):
                for child in item.childItems():
                    yield child
                    yield from descendants(child)
            return sorted(row.property("title") for row in descendants(self.window.contentItem())
                          if row.objectName().startswith("overviewAttention") and row.isVisible())

        self.assertEqual(visible_attention(), ["OBS kaydı sürüyor", "Son test başarısız"])
        self.window.setProperty("focusQuietEnabled", True)
        self.window.setProperty("timerDeadline", QDateTime.currentMSecsSinceEpoch() + 60000)
        QTest.qWait(100)
        self.assertEqual(visible_attention(), [])
        self.assertTrue(self.find_item("overviewTestResult").isVisible(), "the stored result still opens manually")

        self.window.setProperty("focusBuildFailures", True)
        QTest.qWait(60)
        self.assertEqual(visible_attention(), ["Son test başarısız"])
        self.window.setProperty("focusBuildFailures", False)
        self.window.setProperty("focusObsStatus", True)
        QTest.qWait(60)
        self.assertEqual(visible_attention(), ["OBS kaydı sürüyor"])

        self.window.setProperty("timerDeadline", 0)
        QTest.qWait(100)
        self.assertEqual(visible_attention(), ["OBS kaydı sürüyor", "Son test başarısız"])

    def test_overview_build_running_is_status_only_and_history_routes_exactly(self):
        now = QDateTime.currentMSecsSinceEpoch()
        latest = {"kind":"test", "project":"Fixture", "exitCode":0, "durationMs":900, "finishedAt":now-5000, "log":"latest.log"}
        previous = {"kind":"test", "project":"Fixture", "exitCode":1, "durationMs":1500, "finishedAt":now-10000, "log":"previous.log"}
        self.overview.build = [latest]
        self.overview.running_build = [{"kind":"build", "project":"Fixture", "durationMs":2400, "state":"running"}]
        self.overview.build_history = [latest, previous]
        self.overview.buildResultsChanged.emit()
        self.window.setProperty("mode", "overview")
        QTest.qWait(350)
        current = self.find_item("overviewRunningBuild0")
        self.assertFalse(current.isEnabled(), "running metadata is not a log action")
        self.assertIn("Çalışıyor", self.accessible_text(current))
        self.assertIn("Son sonuç", self.accessible_text(self.find_item("overviewTestResult")))
        self.assertEqual(self.overview.logs_opened, 0)
        self.click("overviewBuildHistoryToggle")
        QTest.qWait(150)
        item = self.find_item("overviewBuildHistory0")
        item.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(self.overview.log_names, ["previous.log"])
        class Privacy(QObject):
            changed = Signal()
            clipboardPrivate = Property(bool, lambda self: True, constant=True)
            presentationMode = Property(bool, lambda self: False, constant=True)
        private = Privacy()
        self.engine.rootContext().setContextProperty("notchTools", private)
        QTest.qWait(120)
        self.assertFalse(self.find_item("overviewBuildHistoryToggle").isVisible())
        self.assertGreater(self.overview.build_cleared, 0)
        self.assertEqual(self.overview.log_names, ["previous.log"])

    def test_overview_build_card_announces_result_and_reports_missing_log(self):
        self.window.setWidth(312)
        self.overview.build = [{"kind": "build", "project": "Fixture", "exitCode": 0, "durationMs": 1100, "log": "build.log"},
                               {"kind": "test", "project": "Fixture", "exitCode": 1, "durationMs": 2900, "log": "test.log"}]
        self.overview.buildResultsChanged.emit()
        self.overview.can_open_log = False
        self.window.setProperty("mode", "overview")
        QTest.qWait(350)
        build = self.find_item("overviewTestResult")
        self.assertIn("Test · Başarısız", self.accessible_text(build))
        self.assertIn("Çıkış kodu: 1", self.accessible_text(build, QAccessible.Text.Description))
        build.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(100)
        self.assertEqual(self.overview.logs_opened, 1)
        self.assertEqual(self.overview.log_names, ["test.log"])
        self.assertTrue(self.find_item("overviewBuildResult").isVisible())
        error = self.find_item("overviewBuildError")
        self.assertTrue(error.isVisible())
        self.assertIn("günlüğü açılamadı", error.property("text"))
        self.overview.can_open_log = True
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(self.overview.logs_opened, 2)
        self.assertFalse(error.isVisible())

    def test_overview_drops_tab_checks_from_the_previous_project(self):
        self.layouts.project = {"path": "/fixture/old", "name": "Old"}
        self.layouts.urls = ["https://old.example/checkpoint"]
        self.layouts.projectChanged.emit()
        self.window.setProperty("mode", "overview")
        QTest.qWait(350)
        check = self.find_item("projectTabCheck")
        check.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(self.overview.requested, [["https://old.example/checkpoint"]])
        self.layouts.project = {"path": "/fixture/new", "name": "New"}
        self.layouts.urls = ["https://new.example/checkpoint"]
        self.layouts.projectChanged.emit()
        self.overview.projectTabsChecked.emit("test-request-1", {"state": "ready", "count": 1, "hosts": ["old.example"]})
        self.assertNotIn("old.example", self.accessible_text(check, QAccessible.Text.Description))
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(self.overview.requested[-1], ["https://new.example/checkpoint"])
        self.overview.projectTabsChecked.emit("test-request-2", {"state": "ready", "count": 1, "hosts": ["new.example"]})
        self.assertIn("new.example", self.accessible_text(check, QAccessible.Text.Description))

    def test_island_panel_finishes_closing_and_can_reverse_mid_transition(self):
        surface = self.find_item("popoverSurface")
        island = self.find_item("activityIsland")
        compact = (island.width(), island.height())
        origin = island.mapToScene(QPointF(island.width() / 2, 0))
        self.window.setProperty("mode", "activity")
        QTest.qWait(320)
        self.assertEqual(surface.parentItem(), island)
        self.assertGreater(island.width(), compact[0])
        self.assertGreater(island.height(), compact[1])
        self.assertEqual(island.mapToScene(QPointF(island.width() / 2, 0)), origin)
        self.window.setProperty("mode", "")
        QTest.qWait(65)
        self.assertTrue(surface.isVisible())
        self.assertFalse(surface.isEnabled())
        self.assertGreater(surface.opacity(), 0)
        self.assertLess(surface.opacity(), 1)
        self.window.setProperty("mode", "activity")
        QTest.qWait(320)
        self.assertEqual(surface.opacity(), 1)
        self.assertTrue(surface.isEnabled())
        self.window.setProperty("mode", "")
        QTest.qWait(340)
        self.assertFalse(surface.isVisible())
        self.assertEqual((island.width(), island.height()), compact)

    def test_workspace_launcher_uses_real_sources_and_keeps_search_and_privacy(self):
        class Library(QObject):
            changed = Signal()
            opened = []
            recentFiles = Property("QVariantList", lambda self: [{"path":"/fixture/report.pdf","name":"Report.pdf","detail":"Documents","icon":"application-pdf"}], notify=changed)
            sites = Property("QVariantList", lambda self: [{"name":"Project wiki","url":"https://example.test","detail":"Pinned"}], notify=changed)
            @Slot()
            def refreshRecentFiles(self): pass
            @Slot(str, result=bool)
            def openRecentFile(self, path):
                self.opened.append(("file", path)); return True
            @Slot(int, result=bool)
            def openSite(self, index):
                self.opened.append(("site", index)); return True
        class Privacy(QObject):
            changed = Signal()
            private = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: False, constant=True)
        library, privacy = Library(), Privacy()
        self.engine.rootContext().setContextProperty("prizmaWorkspaceLibrary", library)
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        original = self.window.property("layoutProfile")
        self.window.setProperty("layoutProfile", "workspace")
        self.session.play(previous=True, next=True, playable=True, pausable=True)
        self.window.setProperty("mode", "search")
        QTest.qWait(420)
        def named(name):
            return self.find_item(name)
        self.assertTrue(named("launcherWorkspaceHeader").isVisible())
        self.assertTrue(named("launcherWorkspaceClock").isVisible())
        self.assertTrue(named("launcherWorkspaceMedia").isVisible())
        self.assertEqual(named("launcherWorkspaceTrack").property("text"), "Audio fixture")
        self.assertTrue(named("launcherRecentFile").isVisible())
        self.assertTrue(named("launcherPinnedSite").isVisible())
        self.assertGreater(named("launcherRecentShelf").x(), named("launcherPinnedShelf").x())
        # A screenshot is optional, only written into a caller-selected scratch path.
        screenshot = os.environ.get("PRISMA_WORKSPACE_TEST_SCREENSHOT")
        if screenshot:
            self.assertTrue(self.window.grabWindow().save(screenshot))
        self.click("launcherWorkspaceMedia-PlayPause")
        self.assertEqual(self.session.media_requests, ["PlayPause"])
        self.session.play(available=False)
        QTest.qWait(80)
        self.assertFalse(named("launcherWorkspaceMedia").isVisible())
        self.session.play(available=True)
        privacy.private = True
        privacy.changed.emit()
        QTest.qWait(100)
        self.assertFalse(named("launcherWorkspaceMedia").isVisible())
        self.assertFalse(any(row.objectName() == "launcherRecentFile" and row.isVisible()
            for row in self.window.findChildren(QQuickItem)))
        privacy.private = False
        privacy.changed.emit()
        QTest.qWait(100)
        self.assertTrue(named("launcherWorkspaceMedia").isVisible())
        self.click("launcherRecentFile")
        self.assertEqual(library.opened, [("file", "/fixture/report.pdf")])
        QTest.qWait(300)
        self.window.setProperty("mode", "search")
        QTest.qWait(350)
        query = named("commandQuery")
        query.setProperty("text", "konsole")
        QTest.qWait(70)
        self.assertFalse(named("launcherWorkspaceHeader").isVisible())
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(self.desktop.launched, ["terminal.desktop"])
        self.window.setProperty("layoutProfile", "default")
        self.window.setProperty("mode", "search")
        QTest.qWait(350)
        self.assertFalse(named("launcherWorkspaceHeader").isVisible())
        self.window.setProperty("layoutProfile", original)

    def test_launch_search_accepts_typed_text_from_the_keyboard(self):
        self.click("launchButton", "Başlat")
        self.assertEqual(self.window.property("mode"), "search")
        QTest.keyClick(self.window, Qt.Key_K)
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(self.desktop.launched, ["terminal.desktop"])
        self.assertEqual(self.window.property("mode"), "")

    def test_palette_project_preview_exact_identity_and_cancelled_privacy(self):
        self.layouts.profile_rows = [
            {"id":"game-one","name":"Game","mode":"Kodla","projects":["/private/one/game"],"windows":3,"monitors":2,"revision":"a"*64},
            {"id":"game-two","name":"Game","mode":"Debug","projects":["/private/two/game"],"windows":2,"monitors":1,"revision":"b"*64},
        ]
        self.layouts.profilesChanged.emit()
        self.window.setProperty("mode", "search")
        QTest.qWait(350)
        query = self.find_item("commandQuery")
        query.setProperty("text", "project game")
        QTest.qWait(100)
        model = self.find_item("launcherResults").property("model")
        results = model.toVariant() if isinstance(model, QJSValue) else model
        self.assertEqual([row["id"] for row in results], ["game-one", "game-two"])
        self.assertFalse("/private/" in json.dumps(results))
        self.assertEqual(self.layouts.history_actions, [])
        # Stale exact candidate cannot silently select the surviving same-name profile.
        removed = self.layouts.profile_rows.pop()
        self.layouts.profilesChanged.emit()
        self.assertFalse(self.window.openPaletteProfilePreview(results[1]["candidate"]))
        self.assertEqual(self.layouts.history_actions, [])
        self.layouts.profile_rows.append(removed)
        removed["revision"] = "c"*64
        self.layouts.profilesChanged.emit()
        self.assertFalse(self.window.openPaletteProfilePreview(results[1]["candidate"]), "same ID with changed revision needs a new selection")
        removed["revision"] = "b"*64
        self.layouts.profilesChanged.emit()
        QTest.qWait(100)
        query.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Down)
        QTest.keyClick(self.window, Qt.Key_Down)
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(350)
        self.assertEqual(self.layouts.history_actions, [("preview", "game-two", "")])
        self.assertIn("Debug", self.find_item("paletteProfileReviewName").property("text"))
        self.assertEqual(self.layouts.restored, [])
        self.click("restorePreviewClose")
        QTest.qWait(100)
        self.assertEqual(self.layouts.history_actions, [("preview", "game-two", "")])
        self.assertFalse(self.find_item("restoreReportButton").isEnabled(), "declined preview cannot be reopened to apply")
        self.window.setProperty("mode", "search")
        QTest.qWait(350)
        query = self.find_item("commandQuery")
        query.setProperty("text", "profile game")
        query.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Down)
        QTest.keyClick(self.window, Qt.Key_Down)
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(350)
        self.assertEqual(self.layouts.history_actions, [("preview", "game-two", ""), ("preview", "game-two", "")])
        class Privacy(QObject):
            changed = Signal()
            private = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: False, constant=True)
        privacy = Privacy()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        privacy.private = True
        privacy.changed.emit()
        QTest.qWait(120)
        self.assertFalse(any(item.isVisible() for item in self.window.findChildren(QObject,"paletteProfileReviewName")))
        self.assertEqual(self.layouts.history_actions, [("preview", "game-two", ""), ("preview", "game-two", "")])
        self.window.setProperty("mode", "search")
        QTest.qWait(350)
        self.find_item("commandQuery").setProperty("text", "profile game")
        QTest.qWait(100)
        model = self.find_item("launcherResults").property("model")
        results = model.toVariant() if isinstance(model, QJSValue) else model
        self.assertEqual([row["action"] for row in results], ["profile-preview-info"])
        self.assertNotIn("Game", json.dumps(results))
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(self.layouts.history_actions, [("preview", "game-two", ""), ("preview", "game-two", "")])

    def test_command_palette_runs_timer_profile_and_session(self):
        now = QDateTime.currentMSecsSinceEpoch()
        notifications = NotificationsBoundary(
            [{"source": "Gemini CLI", "session": "gemini-id", "project": "fixture", "cwd": "/tmp/fixture",
              "active": True, "phase": "working", "started": now, "updated": now}], [])
        self.engine.rootContext().setContextProperty("prizmaPromptNotifications", notifications)

        def run_command(command):
            self.window.setProperty("mode", "")
            self.click("launchButton")
            self.find_item("commandQuery").setProperty("text", command)
            QTest.keyClick(self.window, Qt.Key_Return)
            QTest.qWait(90)

        run_command("25 dk odak")
        self.assertTrue(self.window.property("timerRunning"))
        self.assertEqual(self.window.property("timerMinutes"), 25)
        run_command("Yazılım profilini aç")
        QTest.qWait(250)
        self.assertEqual(self.layouts.restored, [], "palette never applies a profile directly")
        self.assertEqual(self.layouts.history_actions, [("preview", "saved-work", "")])
        self.assertTrue(self.find_item("paletteProfileReviewName").isVisible())
        self.click("restorePreviewApply")
        self.assertEqual(self.layouts.history_actions[-1], ("apply", "saved-work", ""))
        run_command("Gemini oturumuna git")
        self.assertEqual(notifications.opened, [("Gemini CLI", "gemini-id", "/tmp/fixture")])

    def test_system_settings_search_is_allowlisted_explicit_and_presentation_safe(self):
        def search(text):
            self.window.setProperty("mode", "")
            self.click("launchButton")
            query = self.find_item("commandQuery")
            query.setProperty("text", text)
            QTest.qWait(100)
            result = self.find_item("launcherResults").property("model")
            return result.toVariant() if isinstance(result, QJSValue) else result

        results = search("system settings")
        self.assertEqual([row["id"] for row in results if row.get("action") == "system-setting"], ["general","display","sound"])
        self.assertEqual(self.desktop.settings_opened, [], "typing does not open Settings")
        self.capture("settings-search")
        results = search("system settings dis")
        self.assertEqual([row["id"] for row in results if row.get("action") == "system-setting"], ["display"])
        self.assertIn("Enter", results[0]["detail"])
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(120)
        self.assertEqual(self.desktop.settings_opened, ["display"])
        results = search("ses ayarları")
        self.assertEqual(results[0]["id"], "sound")
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(120)
        self.assertEqual(self.desktop.settings_opened, ["display", "sound"])

        for unsupported in ["ms-settings:sound", "system settings display; evil", "system settings update"]:
            results = search(unsupported)
            self.assertFalse(any(row.get("action") == "system-setting" for row in results))
            QTest.keyClick(self.window, Qt.Key_Return)
            QTest.qWait(80)
        self.assertEqual(self.desktop.settings_opened, ["display", "sound"])
        results = search("settings")
        self.assertEqual(results[0]["action"], "panel")
        self.assertEqual(results[0]["mode"], "appearance")

        class PresentationTools(QObject):
            presentationChanged = Signal()
            presentationMode = Property(bool, lambda self: True, notify=presentationChanged)
        results = search("display settings")
        self.assertEqual(results[0]["id"], "display")
        self.keep = PresentationTools()
        self.engine.rootContext().setContextProperty("notchTools", self.keep)
        QTest.qWait(350)
        self.assertTrue(self.window.property("presentationMode"))
        self.assertNotEqual(self.window.property("mode"), "search")
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(self.desktop.settings_opened, ["display", "sound"], "presentation cancels a pending command")
        self.assertEqual(self.desktop.launched, [])

    def test_island_settings_use_only_supported_explicit_control_tiles(self):
        self.desktop.fixture_island = True
        self.desktop.shellModeChanged.emit()
        self.window.setProperty("mode", "controls")
        QTest.qWait(350)
        self.assertTrue(self.find_item("systemSettingsControl").isVisible())
        self.assertTrue(self.find_item("loginItemsControl").isVisible())
        self.assertEqual(self.desktop.settings_opened, [])
        self.click("systemSettingsControl")
        self.assertEqual(self.desktop.settings_opened, ["general"])
        self.window.setProperty("mode", "controls")
        QTest.qWait(350)
        self.click("loginItemsControl")
        self.assertEqual(self.desktop.settings_opened, ["general","startup"])
        self.assertEqual(self.desktop.launched, [])

    def test_island_opens_approval_and_notification_history(self):
        now = QDateTime.currentMSecsSinceEpoch()
        notifications = NotificationsBoundary([
            {"source": "Claude Code", "session": "approval-id", "cwd": "/tmp/work",
             "active": True, "phase": "approval", "started": now, "updated": now},
            {"source": "Gemini CLI", "session": "work-id", "cwd": "/tmp/other",
             "active": True, "phase": "working", "started": now, "updated": now},
        ], [{"id": "notice-id", "source": "Codex", "session": "ended-id", "at": now, "approval": False}])
        self.engine.rootContext().setContextProperty("prizmaPromptNotifications", notifications)
        QTest.qWait(260)
        self.assertEqual(self.find_item("islandState").property("text"), "Onay bekliyor · 1 iş sürüyor")
        self.click("activityButton")
        self.click("promptSessionRow")
        self.assertEqual(notifications.opened[0], ("Claude Code", "approval-id", "/tmp/work"))
        self.click("activityButton")
        self.click("notificationHistoryTab")
        self.click("notificationHistoryRow")
        self.assertEqual(notifications.opened[1], "notice-id")

    def test_history_merges_desktop_notifications_with_ai_and_invokes_default_action(self):
        class DesktopFeedBoundary(QObject):
            history = Property("QVariantList", lambda self: [
                {"desktop": True, "id": 17, "source": "Takvim", "summary": "Toplantı", "body": "Saat 10",
                 "at": 200, "actionable": True}], constant=True)

            @Slot(int, result=bool)
            def open(self, identifier):
                self.opened = identifier
                return True

        feed = DesktopFeedBoundary()
        feed.opened = None
        notifications = NotificationsBoundary([], [{"id": "ai-id", "source": "Codex", "at": 100}])
        self.engine.rootContext().setContextProperty("prizmaDesktopFeed", feed)
        self.engine.rootContext().setContextProperty("prizmaPromptNotifications", notifications)
        self.window.setProperty("mode", "sessions")
        QTest.qWait(320)
        self.click("notificationHistoryTab")
        self.assertEqual(self.find_item("notificationHistoryList").property("count"), 2)
        self.click("notificationHistoryRow")
        self.assertEqual(feed.opened, 17)
        self.assertEqual(notifications.opened, [])

    def test_window_number_jump_and_delete_only_in_grid(self):
        self.click("windowsButton")
        QTest.keyClick(self.window, Qt.Key_2)
        self.assertEqual(self.layouts.navigation, [])
        self.find_item("windowSearch").setProperty("text", "")
        QTest.qWait(100)
        QTest.keyClick(self.window, Qt.Key_Down)
        QTest.keyClick(self.window, Qt.Key_Delete)
        self.assertEqual(self.layouts.navigation, [("close", "editor")])
        QTest.keyClick(self.window, Qt.Key_2, Qt.AltModifier)
        self.assertEqual(self.layouts.navigation[-1], ("window", "terminal"))

    def test_window_chooser_keeps_exact_selection_across_refresh_and_closes_stale_actions(self):
        a = {"id": "fixture-a", "app": "kate", "title": "Fixture Alpha", "output": "DP-1"}
        b = {"id": "fixture-b", "app": "konsole", "title": "Fixture Beta", "output": "DP-2"}
        self.layouts.extra_windows = [a, b]
        self.layouts.windowMenuChanged.emit()
        self.window.setProperty("mode", "windows")
        QTest.qWait(350)
        search = self.find_item("windowSearch")
        search.setProperty("text", "title:Fixture")
        QTest.qWait(80)
        self.assertIn("2", self.find_item("windowResultCount").property("text"))
        QTest.keyClick(self.window, Qt.Key_Down)
        QTest.keyClick(self.window, Qt.Key_Right)
        grid = self.find_item("windowSearchResults")
        self.assertEqual(grid.property("currentIndex"), 1)
        self.layouts.extra_windows = [b, a]
        self.layouts.windowMenuChanged.emit()
        QTest.qWait(120)
        self.assertEqual(grid.property("currentIndex"), 0, "selection must follow ID, not array index")
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(self.layouts.navigation, [("window", "fixture-b")])
        self.window.setProperty("mode", "windows")
        QTest.qWait(350)
        self.find_item("windowSearch").setProperty("text", "title:Fixture")
        QTest.qWait(80)
        QTest.keyClick(self.window, Qt.Key_Down)
        QTest.keyClick(self.window, Qt.Key_F10, Qt.ShiftModifier)
        QTest.qWait(200)
        actions = self.find_item("windowActionList")
        self.assertTrue(actions.isVisible())
        self.layouts.extra_windows = [a]
        self.layouts.windowMenuChanged.emit()
        QTest.qWait(200)
        self.assertFalse(actions.isVisible())
        grid = self.find_item("windowSearchResults")
        self.assertEqual(grid.property("currentIndex"), -1)
        self.assertIn("yeniden seç", self.find_item("windowResultCount").property("text"))
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.keyClick(self.window, Qt.Key_Delete)
        self.assertEqual(self.layouts.navigation, [("window", "fixture-b")], "no neighboring window action after removal")
        QTest.keyClick(self.window, Qt.Key_Down)
        self.assertEqual(grid.property("currentIndex"), 0)
        self.assertTrue(self.find_item("windowPreviewUnavailable-fixture-a").isVisible())
        self.capture("window-chooser-fallback")
        QTest.keyClick(self.window, Qt.Key_F10, Qt.ShiftModifier)
        QTest.qWait(150)
        actions = self.find_item("windowActionList")
        self.assertTrue(actions.isVisible())
        self.layouts.tile_outputs = [{"id": "DP-3", "name": "New output"}]
        self.layouts.windowMenuChanged.emit()
        QTest.qWait(150)
        self.assertFalse(actions.isVisible(), "changed action destinations require reopening the menu")
        self.assertEqual(grid.property("currentIndex"), 0)
        self.click("windowFilterHelpButton")
        self.assertIn("uygulama:kate", self.find_item("windowFilterHint").property("text"))
        self.click("windowFilterHelpButton")
        self.click("windowSearchClear")
        self.assertEqual(self.find_item("windowSearch").property("text"), "")
        self.assertEqual(grid.property("count"), 3)
        QTest.qWait(80)
        self.assertTrue(self.find_item("windowSearch").hasActiveFocus())
        self.find_item("windowSearch").setProperty("text", "title:Fixture")
        QTest.qWait(80)
        self.layouts.extra_windows = [a, dict(a, title="Fixture duplicate")]
        self.layouts.windowMenuChanged.emit()
        QTest.qWait(100)
        QTest.keyClick(self.window, Qt.Key_1, Qt.AltModifier)
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(self.layouts.navigation, [("window", "fixture-b")], "ambiguous IDs are never acted on")

    def test_window_search_activates_the_matching_window_by_keyboard(self):
        self.click("windowsButton")
        self.assertEqual(self.window.property("mode"), "windows")
        self.assertEqual(len(self.layouts.window_requests), 1)
        for key in (Qt.Key_T, Qt.Key_E, Qt.Key_R, Qt.Key_M):
            QTest.keyClick(self.window, key)
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(self.layouts.navigation, [("window", "terminal")])
        self.assertEqual(self.window.property("mode"), "")

    def test_monitor_rule_waits_for_stable_outputs_before_adapting(self):
        self.layouts.set_mode("saved-work", "Code")
        self.window.setProperty("adaptOnDisconnect", True)
        self.window.setProperty("suggestOnSecondMonitor", True)
        self.window.setProperty("monitorSuggestionProfile", "saved-work")
        self.desktop.set_outputs([])
        QTest.qWait(560)
        self.assertEqual(self.window.property("knownMonitorCount"), 2)
        self.desktop.set_outputs([""])
        QTest.qWait(120)
        self.desktop.set_outputs(["", "DP-2"])
        QTest.qWait(1000)
        self.assertEqual(self.layouts.restored, [])
        self.assertEqual(self.window.property("monitorSuggestedProfileId"), "")

        self.desktop.set_outputs([""])
        QTest.qWait(460)
        self.assertEqual(self.layouts.restored, [])
        QTest.qWait(1050)
        self.assertEqual(self.layouts.restored, ["saved-work"])
        self.assertEqual(self.window.property("knownMonitorCount"), 1)

        self.desktop.set_outputs(["", "DP-2"])
        QTest.qWait(650)
        self.assertEqual(self.window.property("monitorSuggestedProfileId"), "saved-work")
        self.window.setProperty("suggestOnSecondMonitor", False)
        self.assertEqual(self.window.property("monitorSuggestedProfileId"), "")
        self.desktop.set_outputs([""])
        QTest.qWait(120)
        self.layouts.set_mode("different-project", "Debug")
        QTest.qWait(1450)
        self.assertEqual(self.layouts.restored, ["saved-work"], "must not adapt an unrelated profile")

    def test_browser_restore_preview_skips_open_tabs_and_requires_selection(self):
        self.window.setWidth(360)
        self.window.setProperty("mode", "profiles")
        QTest.qWait(350)
        self.click("projectLinksButton0")
        self.click("browserRestoreMenu0")
        self.assertEqual(self.layouts.browser_actions, [("preview", "saved-work")])
        self.assertFalse(self.find_item("browserRestoreTab0").isEnabled())
        self.assertFalse(self.find_item("browserRestoreApply").isEnabled())
        self.click("browserRestoreTab1")
        self.click("browserRestoreApply")
        self.assertEqual(self.layouts.browser_actions[-1], ("apply", "browser-token", [1]))
        self.assertEqual(self.layouts.restored, [], "opening selected tabs must not apply the layout")

    def test_login_resume_is_opt_in_and_requires_a_geometry_only_preview(self):
        self.window.setWidth(360)
        self.window.setProperty("mode", "profiles")
        QTest.qWait(350)
        self.assertFalse(self.layouts.resume_opt_in)
        self.assertFalse(self.find_item("resumeSuggestionRow").isVisible())
        self.click("resumePreference")
        self.assertTrue(self.layouts.resume_opt_in)
        self.layouts.resume_candidate = {"id": "saved-work", "name": "Yazılım", "windows": 3}
        self.layouts.resumeChanged.emit()
        QTest.qWait(100)
        self.assertTrue(self.find_item("resumeSuggestionRow").isVisible())
        self.capture("resume-suggestion")
        self.assertEqual(self.layouts.resume_actions, [])
        self.click("resumePreview")
        self.assertEqual(self.layouts.resume_actions, [("preview", "saved-work")])
        self.assertTrue(self.find_item("resumePreviewHint").isVisible())
        self.capture("resume-preview")
        self.assertEqual(self.layouts.restored, [])
        self.click("restorePreviewApply")
        self.assertEqual(self.layouts.resume_actions[-1], ("apply", "saved-work"))
        self.assertEqual(self.layouts.restored, [], "ordinary application launch path must not be used")
        self.click("resumeDismiss")
        self.assertFalse(self.find_item("resumeSuggestionRow").isVisible())

    def test_login_resume_without_matches_cannot_apply(self):
        self.layouts.resume_opt_in = True
        self.layouts.resume_candidate = {"id": "saved-work", "name": "A very long workspace profile name without space", "windows": 3}
        self.layouts.resume_match = False
        self.layouts.resumeChanged.emit()
        self.window.setWidth(312)
        self.window.setProperty("mode", "profiles")
        QTest.qWait(350)
        self.click("resumePreview")
        self.assertTrue(self.find_item("resumePreviewHint").isVisible())
        buttons = self.window.findChildren(QObject, "restorePreviewApply")
        self.assertFalse(any(button.property("visible") for button in buttons))
        self.assertEqual(self.layouts.resume_actions, [("preview", "saved-work")])
        self.assertEqual(self.layouts.restored, [])

    def test_delayed_mapping_cannot_reopen_after_picker_cancel_or_privacy(self):
        self.layouts.tile_outputs = [{"id":"DP-1", "name":"DP-1", "current":True}]
        self.layouts.windowMenuChanged.emit()
        self.layouts.mapping_delay = 450
        self.window.setWidth(360)
        self.window.setProperty("mode", "search")
        QTest.qWait(350)
        self.find_item("commandQuery").setProperty("text", "Yazılım profilini aç")
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(350)
        self.assertEqual(self.layouts.history_actions, [("preview", "saved-work", "")])
        self.click("restorePreviewClose")
        self.assertFalse(self.find_item("restoreReportButton").isEnabled())
        def start():
            self.click("projectLinksButton0")
            self.click("mappingMenu0")
            self.click("mappingReviewButton")
        start()
        QTest.keyClick(self.window, Qt.Key_Escape)
        QTest.qWait(550)
        self.assertEqual(self.layouts.mapping_actions[-1], ("cancel",))
        self.assertFalse(any(item.isVisible() for item in self.window.findChildren(QObject,"restorePreviewApply")))
        self.assertFalse(self.find_item("restoreReportButton").isEnabled(), "late mapping did not revive declined palette review")
        self.assertEqual(self.layouts.restored, [])
        start()
        class Privacy(QObject):
            changed = Signal()
            private = False
            clipboardPrivate = Property(bool, lambda self:self.private, notify=changed)
            presentationMode = Property(bool, lambda self:False, constant=True)
        privacy = Privacy()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        privacy.private = True; privacy.changed.emit()
        QTest.qWait(550)
        privacy.private = False; privacy.changed.emit()
        QTest.qWait(100)
        self.assertEqual(self.layouts.mapping_actions[-1], ("cancel",))
        self.assertFalse(any(item.isVisible() for item in self.window.findChildren(QObject,"restorePreviewApply")))
        self.assertEqual(self.layouts.restored, [])
        self.layouts.mapping_delay = 0
        self.layouts.mapping_accept = True
        start()
        self.capture("audit-review-before")
        self.click("restorePreviewApply")
        self.capture("audit-review-after")
        self.assertEqual(self.layouts.mapping_actions[-1], ("apply", "saved-work"))

    def test_expired_mapping_review_hides_old_rows_and_returns_to_mapping_picker(self):
        self.layouts.tile_outputs = [{"id":"DP-1", "name":"DP-1", "current":True}]
        self.layouts.windowMenuChanged.emit()
        self.window.setWidth(360)
        self.window.setProperty("mode", "profiles")
        QTest.qWait(350)
        self.click("projectLinksButton0")
        self.click("mappingMenu0")
        self.click("mappingReviewButton")
        self.assertEqual(self.layouts.mapping_actions, [("preview", "saved-work", {"DP-1":"DP-1"})])
        self.click("restorePreviewApply")
        self.assertEqual(self.layouts.mapping_actions[-1], ("apply", "saved-work"))
        self.assertEqual(self.find_item("restoreReportRows").property("count"), 0)
        self.click("restoreRepreview")
        self.click("mappingReviewButton")
        self.assertEqual(self.layouts.mapping_actions[-1], ("preview", "saved-work", {"DP-1":"DP-1"}))
        self.layouts.mapping_accept = True
        self.click("restorePreviewApply")
        self.assertEqual(self.layouts.mapping_actions[-1], ("apply", "saved-work"))
        self.assertEqual(self.layouts.restored, [])
        # KWin can also reject asynchronously after the guarded start.
        self.layouts.report_rows = []
        self.layouts.restoreReportChanged.emit()
        self.layouts.previewInvalidated.emit()
        QTest.qWait(100)
        self.assertTrue(self.find_item("restoreRepreview").isVisible())
        self.click("restoreRepreview")
        self.assertEqual(self.layouts.mapping_actions[-1], ("cancel",))
        self.click("mappingReviewButton")
        QTest.keyClick(self.window, Qt.Key_Escape)
        QTest.qWait(150)
        self.assertEqual(self.layouts.mapping_actions[-1], ("cancel",))

    def test_profile_history_compares_before_applying_the_selected_version(self):
        self.layouts.version_details = [
            {"time": "2026-12-14T20:00:00Z", "key": "key-older", "windows": 2, "monitors": 1},
        ]
        self.window.setWidth(360)
        self.window.setProperty("mode", "profiles")
        QTest.qWait(350)
        self.click("profileHistoryButton0")
        self.click("profileHistoryVersion0")
        comparison = self.find_item("restoreVersionComparison")
        self.assertIn("3 pencere", comparison.property("text"))
        self.assertIn("2 pencere", comparison.property("text"))
        self.assertEqual(self.layouts.history_actions, [("preview", "saved-work", "key-older")])
        self.click("restoreVersionDiff")
        changes = self.find_item("restoreVersionChanges")
        self.assertTrue(changes.isVisible())
        self.assertEqual(changes.property("count"), 1)
        self.click("restorePreviewApply")
        self.assertEqual(self.layouts.history_actions[-1], ("apply", "saved-work", "key-older"))

    def test_restore_report_filter_keeps_the_original_retry_row(self):
        self.layouts.report_rows = [
            {"title": "Editor", "output": "DP-1", "status": "restored"},
            {"title": "Notes", "output": "DP-1", "status": "ignored"},
            {"title": "Terminal", "output": "DP-2", "status": "constrained", "retryable": True},
        ]
        self.window.setProperty("mode", "profiles")
        QTest.qWait(350)
        self.click("restoreReportButton", "Pencere raporu")
        self.click("restoreIssuesFilter")
        report = self.find_item("restoreReportRows")
        self.assertEqual(report.property("count"), 1)
        self.click("restoreRetry2")
        self.assertEqual(self.layouts.retry_rows, [2])
        self.assertEqual(report.property("count"), 0)
        self.assertTrue(self.find_item("restoreReportEmpty").isVisible())
        self.click("restoreAllFilter")
        self.assertEqual(report.property("count"), 3)

    def test_tile_dialog_selects_only_current_visible_windows_and_requires_preview(self):
        self.layouts.tile_outputs = [{"id":"DP-1","name":"DP-1","current":True},{"id":"DP-2","name":"DP-2","current":False}]
        self.layouts.extra_windows = [
            {"id":"tile-a","app":"a","title":"Editor","output":"DP-1","isCurrent":True,"tileable":True},
            {"id":"tile-b","app":"b","title":"Terminal","output":"DP-1","isCurrent":True,"tileable":True},
            {"id":"tile-hidden","app":"c","title":"Hidden","output":"DP-1","tileable":False},
            {"id":"tile-other","app":"d","title":"Other screen","output":"DP-2","tileable":True,"isCurrent":True},
        ]
        self.layouts.windowMenuChanged.emit()
        self.window.setWidth(420)
        self.window.setProperty("mode", "windows")
        QTest.qWait(350)
        self.click("tileOpen")
        self.assertEqual(self.find_item("tileCandidates").property("count"),2)
        self.assertFalse(self.find_item("tilePreviewButton").isEnabled())
        self.assertFalse(self.find_item("tileApplyButton").isVisible())
        self.click("tileWindow0"); self.click("tileWindow1")
        self.assertEqual(self.layouts.tile_actions,[])
        self.capture("tile-selection")
        self.click("tilePreviewButton")
        self.assertEqual(self.layouts.tile_actions[0][:4],("preview",["tile-a","tile-b"],"halves","DP-1"))
        self.assertTrue(self.find_item("tilePlanVisual").isVisible())
        self.capture("tile-plan")
        self.click("tileApplyButton")
        self.assertEqual(self.layouts.tile_actions[-1],("apply","tile-token"))
        self.click("tileOpen")
        self.click("tileUndoButton")
        self.assertEqual(self.layouts.tile_actions[-1],("undo",))
        self.assertEqual(self.layouts.navigation,[],"tiling cannot focus or move through navigation APIs")

    def test_tile_rank_ink_follows_selected_theme_fill(self):
        self.layouts.tile_outputs = [{"id":"DP-1","name":"DP-1","current":True}]
        self.layouts.extra_windows = [
            {"id":"tile-a","app":"a","title":"Editor","output":"DP-1","isCurrent":True,"tileable":True},
            {"id":"tile-b","app":"b","title":"Terminal","output":"DP-1","isCurrent":True,"tileable":True},
        ]
        self.layouts.windowMenuChanged.emit()
        for theme, ink in (("inci", "#ffffff"), ("gece", "#141416")):
            self.wear_design(theme)
            self.window.setProperty("mode", "windows")
            QTest.qWait(350)
            self.click("tileOpen")
            self.click("tileWindow0")
            self.assertEqual(self.find_item("tileRank0").property("color"), QColor(ink))
            QTest.keyClick(self.window, Qt.Key_Escape)
            QTest.qWait(150)
        self.assertEqual(self.layouts.tile_actions, [])
        self.assertEqual(self.layouts.navigation, [])

    def test_native_tile_presets_are_examples_without_window_mutation(self):
        self.layouts.native_tile_example = True
        self.layouts.tile_undo = True  # Even if a stale property exists, expose no action.
        self.layouts.tilePreviewChanged.emit()
        self.window.setWidth(420)
        self.window.setProperty("mode", "windows")
        QTest.qWait(350)
        self.click("tileOpen")
        self.assertTrue(self.find_item("tilePlanVisual").isVisible())
        self.assertTrue(self.find_item("tilePreset").isVisible())
        self.assertEqual(self.find_item("tilePreset").property("count"), 6)
        self.assertFalse(self.find_item("tileCandidates").isVisible())
        self.assertFalse(self.find_item("tilePreviewButton").isVisible())
        self.assertFalse(self.find_item("tileApplyButton").isVisible())
        self.assertFalse(self.find_item("tileUndoButton").isVisible())
        self.assertEqual(self.layouts.tile_example_requests[-1][0], "halves")
        self.assertEqual(self.layouts.tile_actions, [])
        combo = self.find_item("tilePreset")
        combo.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Down)
        QTest.qWait(120)
        self.assertNotEqual(self.layouts.tile_example_requests[-1][0], "halves")
        self.capture("tile-native-example")
        QTest.keyClick(self.window, Qt.Key_Escape)
        QTest.qWait(120)
        self.assertEqual(self.layouts.tile_actions, [])
        self.assertEqual(self.layouts.navigation, [])

    def test_narrow_window_actions_restore_selection_and_accept_keyboard(self):
        self.window.setWidth(312)
        self.window.setProperty("mode", "windows")
        QTest.qWait(350)
        search = self.find_item("windowSearch")
        search.setProperty("text", "ekran:DP-2")
        QTest.qWait(40)
        QTest.keyClick(self.window, Qt.Key_Down)
        QTest.keyClick(self.window, Qt.Key_F10, Qt.ShiftModifier)
        QTest.qWait(230)
        actions = self.find_item("windowActionList")
        self.assertTrue(actions.hasActiveFocus())
        self.assertEqual(actions.property("currentIndex"), 0)
        QTest.keyClick(self.window, Qt.Key_Escape)
        QTest.qWait(200)
        grid = self.find_item("windowSearchResults")
        self.assertTrue(grid.hasActiveFocus())
        self.assertEqual(grid.property("count"), 1)
        self.assertEqual(grid.property("currentIndex"), 0)
        self.assertEqual(self.layouts.navigation, [])

        QTest.keyClick(self.window, Qt.Key_F10, Qt.ShiftModifier)
        QTest.qWait(230)
        QTest.keyClick(self.window, Qt.Key_Down)
        QTest.keyClick(self.window, Qt.Key_Enter)
        QTest.qWait(140)
        self.assertEqual(self.layouts.navigation, [("move", "terminal", "desktop", "second")])
        self.assertTrue(grid.hasActiveFocus())
        self.assertEqual(self.window.property("mode"), "windows")

    def test_dock_overflow_keyboard_cancel_and_project_context(self):
        self.layouts.extra_windows = [
            {"id": f"fixture-{i}", "app": f"fixture-{i}", "title": f"Window {i}", "output": "DP-1"}
            for i in range(12)
        ]
        self.layouts.project = {"path": "/fixture/project", "name": "Fixture"}
        self.layouts.projectChanged.emit()
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            dock.setWidth(386 + dock.property("buttonStride") + dock.property("tailWidth"))  # Room for five entries.
            dock.show()
            dock.requestActivate()
            QTest.qWait(160)
            button = dock.findChild(QObject, "dockOverflowButton")
            popup = dock.findChild(QObject, "dockOverflowPopup")
            menu = dock.findChild(QObject, "dockProjectPinMenu")
            button.forceActiveFocus()
            QTest.keyClick(dock, Qt.Key_Return)
            QTest.qWait(180)
            self.assertTrue(popup.property("visible"), "Enter must open the overflow")
            items = dock.findChild(QObject, "dockOverflowItems")
            popup_window = items.window()
            self.assertTrue(items.hasActiveFocus())
            self.assertEqual(items.property("currentIndex"), 0)
            QTest.keyClick(popup_window, Qt.Key_Down)
            self.assertEqual(items.property("currentIndex"), 1)
            QTest.keyClick(popup_window, Qt.Key_Escape)
            QTest.qWait(180)
            self.assertFalse(popup.property("visible"))
            self.assertTrue(button.hasActiveFocus(), "Escape must restore focus to the overflow button")
            self.assertEqual(self.layouts.navigation, [])

            QTest.keyClick(dock, Qt.Key_Return)
            QTest.qWait(180)
            QTest.keyClick(items.window(), Qt.Key_F10, Qt.ShiftModifier)
            QTest.qWait(180)
            self.assertFalse(popup.property("visible"))
            self.assertTrue(menu.property("visible"), "Shift+F10 must open project pin actions")
            QTest.keyClick(menu.property("contentItem").window(), Qt.Key_Escape)
            QTest.qWait(180)
            self.assertFalse(menu.property("visible"))
            self.assertTrue(button.hasActiveFocus())

            QTest.keyClick(dock, Qt.Key_Return)
            QTest.qWait(180)
            QTest.keyClick(items.window(), Qt.Key_Down)
            QTest.keyClick(items.window(), Qt.Key_Return)
            QTest.qWait(180)
            self.assertFalse(popup.property("visible"))
            self.assertEqual(self.layouts.navigation, [("window", "fixture-1")])
        finally:
            dock.close()
            dock.deleteLater()

    def test_opening_the_active_session_from_usage_folds_the_page(self):
        now = QDateTime.currentMSecsSinceEpoch()
        notifications = NotificationsBoundary([
            {"source": "Claude Code", "session": "work-id", "project": "work", "cwd": "/tmp/work",
             "active": True, "phase": "tools", "started": now, "updated": now}], [])
        notifications.unavailable.add("work-id")
        self.engine.rootContext().setContextProperty("prizmaPromptNotifications", notifications)
        self.window.setProperty("mode", "tokens")
        QTest.qWait(330)
        self.click("openActivePromptSource")
        self.assertEqual(self.window.property("mode"), "tokens", "a failure stays visible")
        notifications.unavailable.clear()
        self.click("openActivePromptSource")
        self.assertEqual(notifications.opened[-1], ("Claude Code", "work-id", "/tmp/work"))
        self.assertEqual(self.window.property("mode"), "")

    def test_rail_leaves_only_a_small_lip_behind_a_window(self):
        lip = self.find_item("notchLip")
        self.assertFalse(lip.isVisible())
        self.layouts.covered = [self.window.property("outputName")]
        self.layouts.coveredOutputsChanged.emit()
        QTest.qWait(450)
        self.assertTrue(lip.isVisible())
        self.assertFalse(self.find_item("activityIsland").isVisible())
        self.assertFalse(self.find_item("appsGlass").isVisible())
        self.assertTrue(all(region.get("inputOnly") for region in self.desktop.surfaces))
        if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
            self.window.grabWindow().save(f"{folder}/lip.png")
        self.layouts.covered = []
        self.layouts.coveredOutputsChanged.emit()
        QTest.qWait(450)
        self.assertFalse(lip.isVisible())
        self.assertTrue(self.find_item("activityIsland").isVisible())
        self.assertTrue(self.find_item("appsGlass").isVisible())

    def dock_window(self):
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        self.addCleanup(dock.deleteLater)
        self.addCleanup(dock.close)
        self.component = component
        return dock

    def test_dock_keyboard_layout_is_capability_gated_and_uses_exact_choice(self):
        class Keyboard(QObject):
            changed = Signal()
            def __init__(self):
                super().__init__()
                self.calls = []
                self.snapshot = {"available": True, "active": 0, "revision": "12", "code": "TR", "name": "Turkish",
                                 "busy": False, "rows": [{"index": 0, "code": "TR", "name": "Turkish"},
                                                         {"index": 1, "code": "US", "name": "English (US)"}]}
            state = Property("QVariantMap", lambda self: self.snapshot, notify=changed)
            @Slot(str, int, result=bool)
            def select(self, revision, index):
                self.calls.append((revision, index))
                return True
        source = Keyboard()
        self.engine.rootContext().setContextProperty("prizmaKeyboard", source)
        dock = self.dock_window()
        dock.setProperty("availableWidth", 1920)
        dock.show()
        QTest.qWait(150)
        def item(name):
            found = dock.findChild(QObject, name)
            self.assertIsNotNone(found, name)
            return found
        reading = item("dockKeyboardLayout")
        self.assertTrue(reading.property("visible"))
        self.assertEqual(item("dockKeyboardCode").property("text"), "TR")
        point = reading.mapToScene(QPointF(reading.width()/2, reading.height()/2)).toPoint()
        QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier, point)
        QTest.qWait(120)
        menu = item("dockKeyboardMenu")
        self.assertTrue(menu.property("visible"))
        # Exercise the real QML menu's choice handler with the captured revision.
        choice = item("dockKeyboardChoice-1")
        self.assertTrue(QMetaObject.invokeMethod(choice, "triggered"))
        self.assertEqual(source.calls, [("12", 1)])
        source.snapshot = dict(source.snapshot, active=1, code="US", name="English (US)", revision="13")
        source.changed.emit()
        QTest.qWait(80)
        self.assertEqual(item("dockKeyboardCode").property("text"), "US")
        self.assertFalse(menu.property("visible"))
        source.snapshot = {"available": False}
        source.changed.emit()
        QTest.qWait(80)
        self.assertFalse(reading.property("visible"))

    def test_dock_groups_windows_under_one_icon_and_steps_through_them(self):
        self.layouts.extra_windows = [
            {"id": "tab-1", "app": "browser", "title": "Bir", "output": "DP-1", "active": True},
            {"id": "tab-2", "app": "browser", "title": "İki", "output": "DP-1"},
            {"id": "note-2", "app": "kate", "title": "Üç", "output": "DP-1"},
        ]
        dock = self.dock_window()
        dock.show()
        QTest.qWait(160)
        names = []

        def walk(item):
            for child in item.childItems():
                if child.objectName().startswith("dockEntry-"):
                    names.append(child)
                walk(child)
        walk(dock.contentItem())
        found = {item.objectName().removeprefix("dockEntry-"): item for item in names}
        self.assertEqual(list(found), ["browser.desktop", "terminal.desktop", "editor", "terminal"])

        def click(name, button=Qt.LeftButton):
            item = found[name]
            point = item.mapToScene(QPointF(item.width() / 2, item.height() / 2)).toPoint()
            QTest.mouseClick(dock, button, Qt.NoModifier, point)
            QTest.qWait(220)
        click("browser.desktop")
        self.assertEqual(self.layouts.navigation, [("window", "tab-2")], "a click moves on to the program's next window")
        self.assertEqual(self.desktop.launched, [])
        click("browser.desktop", Qt.RightButton)
        action = dock.findChild(QObject, "dockCloseAction")
        self.assertEqual(action.property("text"), "2 pencereyi kapat")
        point = action.mapToScene(QPointF(action.width() / 2, action.height() / 2)).toPoint()
        QTest.mouseClick(action.window(), Qt.LeftButton, Qt.NoModifier, point)
        QTest.qWait(150)
        self.assertEqual(self.layouts.navigation[-1], ("close-all", ("tab-1", "tab-2")))

    def test_dock_project_button_restores_the_saved_layout(self):
        dock = self.dock_window()
        dock.show()
        QTest.qWait(160)
        button = dock.findChild(QObject, "dockProjects")
        self.assertTrue(button.isVisible())
        point = button.mapToScene(QPointF(button.width() / 2, button.height() / 2)).toPoint()
        QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier, point)
        QTest.qWait(80)
        self.assertEqual(self.layouts.restored, ["saved-work"])

    def test_headset_mic_events_replace_each_other(self):
        self.assertIsNone(self.window.property("flashed"))
        self.session.microphoneFeedback.emit(True)
        QTest.qWait(120)
        apps = self.find_item("voiceNoticeApps")
        self.assertEqual(apps.property("text"), "Sistem mikrofonu")
        studio = StudioBoundary()
        studio.state = {"apps": ["Discord"], "streams": [{"index": 7, "name": "Discord", "muted": False}]}
        self.engine.rootContext().setContextProperty("prizmaDeviceStudio", studio)
        QTest.qWait(120)
        text = self.find_item("voiceNoticeStatus")
        button = self.find_item("islandMicButton")
        self.assertTrue(text.isVisible())
        self.assertEqual(text.property("text"), "mikrofon kapalı")
        self.assertEqual(apps.property("text"), "Discord")
        self.assertTrue(button.isVisible())
        self.assertEqual(button.property("symbol"), "mic-muted")
        self.assertEqual(self.find_item("islandFlash").opacity(), 0)
        self.session.headset_closed = True
        self.session.headsetChanged.emit()
        QTest.qWait(800)
        self.assertIsNone(self.window.property("flashed"))
        self.assertEqual(button.property("symbol"), "mic-muted")
        self.session.headset_closed = False
        self.session.headsetChanged.emit()
        self.session.microphoneFeedback.emit(False)
        self.assertEqual(text.property("text"), "mikrofon açık")
        self.assertEqual(button.property("symbol"), "microphone")
        QTest.qWait(800)
        self.assertIsNone(self.window.property("flashed"))

    def test_output_level_events_update_the_island(self):
        self.assertIsNone(self.window.property("flashed"))
        self.session.volumeFeedback.emit(37, False)
        QTest.qWait(130)
        level = self.find_item("islandFlashLevel")
        self.assertEqual(level.property("text"), "37%")
        self.session.volumeFeedback.emit(37, True)
        self.assertEqual(level.property("text"), "0%")
        self.assertEqual(self.window.property("flashed").toVariant()["symbol"], "muted")
        self.session.volumeFeedback.emit(68, False)
        self.assertEqual(level.property("text"), "68%")
        QTest.qWait(1300)
        self.assertIsNone(self.window.property("flashed"))

    def test_https_limits_address_is_opt_in(self):
        class HttpsBoundary(CustomLimitsBoundary):
            kindChanged = Signal()
            def __init__(self):
                super().__init__()
                self.kind = "file"
                self.requests = []
            customFeedKind = Property(str, lambda self: self.kind, notify=kindChanged)
            @Slot(str, result=bool)
            def validCustomHttps(self, address):
                return address.startswith("https://") and "?" not in address
            @Slot(str, result=bool)
            def chooseCustomHttps(self, address):
                self.requests.append(address)
                self.kind = "https"
                self.status = "loading"
                self.kindChanged.emit()
                self.customFeedChanged.emit()
                return True
        limits = HttpsBoundary()
        self.engine.rootContext().setContextProperty("prizmaLimits", limits)
        self.window.setProperty("mode", "tokens")
        QTest.qWait(350)
        self.assertTrue(self.find_item("httpsLimitChoose").isVisible())
        self.click("httpsLimitChoose")
        QTest.qWait(80)
        self.assertEqual(limits.requests, [])
        address = self.find_item("httpsLimitAddress")
        address.setProperty("text", "http://example.test/limits.json")
        self.assertFalse(self.find_item("httpsLimitEnable").isEnabled())
        address.setProperty("text", "https://example.test/limits.json")
        self.assertTrue(self.find_item("httpsLimitEnable").isEnabled())
        self.assertEqual(limits.requests, [])
        self.click("httpsLimitEnable")
        self.assertEqual(limits.requests, ["https://example.test/limits.json"])
        self.assertFalse(address.isVisible())
        self.assertEqual(address.property("text"), "")
        self.assertEqual(self.find_item("localLimitStatus").property("text"), "HTTPS limit kaynağı okunuyor")

    def test_t3_runway_only_shows_when_estimated(self):
        limits = LimitsBoundary()
        now = QDateTime.currentMSecsSinceEpoch()
        window = {"label": "Session", "minutes": 300, "used": 50, "resetsAt": now + 3600000,
                  "estimatedExhaustionAt": now + 1200000}
        limits.rows = [{"source": "Codex", "windows": [window]}]
        self.engine.rootContext().setContextProperty("prizmaLimits", limits)
        self.window.setProperty("mode", "tokens")
        QTest.qWait(400)
        self.assertTrue(self.find_item("limitRunwayEstimate").isVisible())
        self.assertIn("Bu tempoda tahmini limit", self.find_item("limitRunwayEstimate").property("text"))
        window.pop("estimatedExhaustionAt")
        limits.limitsChanged.emit()
        QTest.qWait(120)
        self.assertFalse(self.find_item("limitRunwayEstimate").isVisible())

    def test_local_json_limits_show_every_window_and_can_be_removed(self):
        limits = CustomLimitsBoundary()
        self.engine.rootContext().setContextProperty("prizmaLimits", limits)
        self.window.setProperty("mode", "tokens")
        QTest.qWait(420)
        self.assertTrue(self.find_item("localLimitChoose").isVisible())
        self.assertTrue(self.find_item("localLimitRemove").isVisible())
        self.assertTrue(self.find_item("usageLimitRow").isVisible())
        def descendants(item):
            for child in item.childItems():
                yield child
                yield from descendants(child)
        items = list(descendants(self.window.contentItem()))
        rows = [item for item in items if item.objectName() == "usageLimitRow"]
        self.assertEqual(len(rows), 3)
        words = [item.property("text") for item in items if item.property("text") is not None]
        self.assertIn("Local · Personal · Tokens", words)
        self.assertIn("Local · Personal · Weekly", words)
        self.assertIn("Reset zamanı bilinmiyor", words)
        self.click("localLimitRefresh")
        self.assertTrue(limits.refreshed)
        self.click("localLimitRemove")
        QTest.qWait(80)
        self.assertFalse(limits.enabled)
        self.assertFalse(self.find_item("localLimitRemove").isVisible())
        self.assertEqual(self.find_item("localLimitStatus").property("text"), "Yerel JSON limit kaynağı kapalı")

    def test_island_shows_volume_jobs_limits_and_a_voice_mute_button(self):
        osd, jobs, limits, studio = OsdBoundary(), JobsBoundary(), LimitsBoundary(), StudioBoundary()
        context = self.engine.rootContext()
        for name, value in (("prizmaOsd", osd), ("prizmaJobs", jobs), ("prizmaLimits", limits), ("prizmaDeviceStudio", studio)):
            context.setContextProperty(name, value)
        QTest.qWait(80)
        flash = self.find_item("islandFlash")
        text = self.find_item("islandFlashText")
        osd.progress.emit("audio-volume-high", 40, 100, "")
        QTest.qWait(250)
        self.assertEqual(flash.opacity(), 1)
        self.assertEqual(self.window.property("flashed").toVariant()["value"], 40)
        QTest.qWait(1600)
        self.assertEqual(flash.opacity(), 0)

        jobs.rows = [{"id": "copy", "title": "Kopyalanıyor", "detail": "film.mkv", "icon": "folder", "progress": 42, "started": 1}]
        jobs.jobsChanged.emit()
        QTest.qWait(80)
        line = self.find_item("islandJobLine")
        self.assertTrue(line.isVisible())
        self.assertAlmostEqual(line.property("progress"), 0.42)
        jobs.rows = []
        jobs.jobsChanged.emit()
        jobs.finished.emit({"id": "copy", "title": "Kopyalanıyor", "success": True})
        QTest.qWait(200)
        self.assertEqual(text.property("text"), "Kopyalanıyor · bitti")

        limits.rows = [{"source": "Codex", "unavailable": False, "windows": [
            {"used": 96, "minutes": 300, "resetsAt": QDateTime.currentMSecsSinceEpoch() + 3600000, "label": "Session"}]},
            {"source": "Claude Code", "unavailable": True, "windows": []}]
        limits.limitsChanged.emit()
        QTest.qWait(200)
        self.assertEqual(text.property("text"), "Codex · 5 saatlik")
        self.window.setProperty("mode", "tokens")
        QTest.qWait(350)
        self.assertTrue(self.find_item("usageLimits").isVisible())
        self.assertTrue(self.find_item("usageLimitRow").isVisible())
        self.window.setProperty("mode", "")
        self.window.setProperty("flashed", None)
        QTest.qWait(400)

        studio.state = {"apps": ["Discord"], "streams": [{"index": 7, "name": "Discord", "muted": False}]}
        studio.audioChanged.emit()
        QTest.qWait(250)
        self.click("islandMicButton")
        self.assertEqual(studio.muted, [(7, True)])
        button = self.find_item("islandMicButton")
        self.assertTrue(button.isVisible())
        self.assertEqual(button.property("symbol"), "mic-muted")
        # No audioChanged event between clicks, as with a slow audio server.
        self.click("islandMicButton")
        self.assertEqual(studio.muted, [(7, True), (7, False)])
        self.assertEqual(button.property("symbol"), "microphone")
        studio.state = {"apps": ["Discord", "OBS"], "streams": [
            {"index": 7, "name": "Discord", "muted": False}, {"index": 8, "name": "OBS", "muted": False}]}
        studio.audioChanged.emit()
        QTest.qWait(250)
        self.click("islandMicButton")
        status = self.find_item("voiceNoticeStatus")
        self.assertTrue(status.isVisible())
        self.assertEqual(status.property("text"), "Mikrofon ayarlanıyor…")
        for stream in studio.state["streams"]:
            stream["muted"] = True
        studio.audioChanged.emit()
        self.assertEqual(status.property("text"), "mikrofon kapalı")
        self.click("islandMicButton")
        self.assertEqual(studio.muted[-2:], [(7, False), (8, False)])
        for stream in studio.state["streams"]:
            stream["muted"] = False
        studio.audioChanged.emit()
        self.assertEqual(status.property("text"), "mikrofon açık")
        self.assertEqual(self.window.property("mode"), "")

    def test_permission_request_opens_and_waits_for_a_deliberate_click(self):
        approvals = ApprovalsBoundary()
        self.engine.rootContext().setContextProperty("prizmaApprovals", approvals)
        QTest.qWait(60)
        request = {"id": "one", "tool": "Bash", "detail": "make install", "note": "", "complete": True,
                   "session": "s", "cwd": "/work", "project": "work"}
        approvals.show([request, {**request, "id": "two", "detail": "long", "complete": False}])
        QTest.qWait(330)
        self.assertEqual(self.window.property("mode"), "approval")
        self.assertEqual(self.find_item("approvalDetail").property("text"), "make install")
        self.assertFalse(self.find_item("approvalAllow").isEnabled(), "a click already under way must not count")
        QTest.qWait(600)
        self.click("approvalAllow")
        self.assertEqual(approvals.answers, [("one", True)])
        self.assertFalse(self.find_item("approvalAllow").isVisible(), "a shortened request cannot be allowed")
        QTest.qWait(750)
        self.click("approvalDeny")
        self.assertEqual(approvals.answers[-1], ("two", False))
        self.assertEqual(self.window.property("mode"), "")

    def test_playing_music_has_the_island_even_during_a_call(self):
        studio = StudioBoundary()
        studio.state = {"apps": ["Discord"], "streams": [{"index": 7, "name": "Discord", "muted": False}]}
        self.engine.rootContext().setContextProperty("prizmaDeviceStudio", studio)
        QTest.qWait(300)
        self.assertEqual(self.find_item("islandTrack").property("text"), "Audio fixture")
        self.assertEqual(self.find_item("islandMusic").opacity(), 1)
        mic = self.find_item("islandMicButton")
        self.assertTrue(mic.isVisible())
        self.session.play(duration=200000, position=50000, canSeek=True, playing=True)
        QTest.qWait(350)
        seek = self.find_item("islandCompactSeek")
        self.assertTrue(seek.isVisible())
        position = mic.mapToScene(QPointF(0, 0))
        self.click("islandMicButton")
        self.assertFalse(seek.isVisible())
        self.assertFalse(seek.isEnabled())
        self.assertEqual(mic.mapToScene(QPointF(0, 0)), position)
        self.click("islandMicButton")
        self.assertFalse(seek.isVisible())
        QTest.qWait(800)
        self.assertTrue(seek.isVisible())
        self.assertTrue(seek.isEnabled())

    def test_clipboard_history_filters_and_pastes_the_chosen_entry(self):
        clips = ClipsBoundary()
        self.engine.rootContext().setContextProperty("prizmaClips", clips)
        self.window.setProperty("mode", "clipboard")
        QTest.qWait(400)
        self.assertEqual(self.find_item("clipboardList").property("count"), 3)
        self.assertTrue(self.find_item("clipboardFilter").hasActiveFocus())
        self.find_item("clipboardFilter").setProperty("text", "EXAMPLE")
        QTest.qWait(60)
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(self.window.property("mode"), "")
        QTest.qWait(400)
        self.assertEqual(clips.calls, ["refresh", (2, True), "forget"])
        self.window.setProperty("mode", "clipboard")
        QTest.qWait(400)
        QTest.keyClick(self.window, Qt.Key_Down)
        QTest.keyClick(self.window, Qt.Key_Down)
        QTest.keyClick(self.window, Qt.Key_Return, Qt.ControlModifier)
        self.assertIn((3, False), clips.calls)

    def test_clipboard_categories_and_native_copy_pin(self):
        class PortableTools(QObject):
            clipboardChanged = Signal()
            clipboardPrivacyChanged = Signal()
            clipboardEnabledChanged = Signal()
            private = False
            enabled = True
            rows = [
                {"id": "file", "kind": "path", "title": "fixture.txt", "text": "fixture.txt", "fileCount": 1, "kept": False},
                {"id": "color", "kind": "color", "title": "#ffbb33", "text": "#ffbb33", "color": "#ffbb33", "kept": False},
                {"id": "text", "kind": "text", "title": "ordinary", "text": "ordinary", "kept": False},
                {"id": "link", "kind": "link", "title": "https://example.com", "text": "https://example.com", "kept": False},
            ]
            calls = []
            clipboardEnabled = Property(bool, lambda self: self.enabled, notify=clipboardEnabledChanged)
            clipboardPrivate = Property(bool, lambda self: self.private, notify=clipboardPrivacyChanged)
            presentationMode = Property(bool, lambda self: False, constant=True)
            clipboardEntries = Property("QVariantList", lambda self: [] if self.private else self.rows, notify=clipboardChanged)

            @Slot(str, bool, result=bool)
            def keepClipboardEntry(self, id, keep):
                self.calls.append(("pin", id, keep))
                self.rows = [dict(row, kept=keep) if row["id"] == id else row for row in self.rows]
                self.clipboardChanged.emit()
                return True

            @Slot(str, result=bool)
            def restoreClipboard(self, id):
                self.calls.append(("copy", id))
                return True

            @Slot(str, result=bool)
            def removeClipboardEntry(self, id):
                if self.private or not self.enabled or not any(row["id"] == id for row in self.rows):
                    return False
                self.calls.append(("remove", id))
                self.rows = [row for row in self.rows if row["id"] != id]
                self.clipboardChanged.emit()
                return True

        tools = PortableTools()
        self.engine.rootContext().setContextProperty("notchTools", tools)
        self.desktop.native = True
        self.desktop.nativeShellChanged.emit()
        self.window.setProperty("mode", "clipboard")
        QTest.qWait(400)
        clipboard = self.window.findChild(QObject, "clipboardPane")
        self.assertIsNotNone(clipboard)
        view = self.window.findChild(QObject, "clipboardList")
        self.assertEqual(view.property("count"), 4)
        self.assertTrue(self.window.findChild(QObject, "clipboardFilter").hasActiveFocus())
        QTest.keyClick(self.window, Qt.Key_Tab, Qt.ControlModifier)
        self.assertEqual(clipboard.property("kind"), "link")
        self.assertEqual(view.property("count"), 1)
        QTest.keyClick(self.window, Qt.Key_Delete, Qt.ControlModifier)
        self.assertEqual(tools.calls[-1], ("remove", "link"))
        self.assertEqual(self.window.property("mode"), "clipboard")
        self.assertEqual(view.property("count"), 0)
        # Select a file category and pin by keyboard, then copy it by Enter.
        for expected in ("image", "text", "path"):
            QTest.keyClick(self.window, Qt.Key_Tab, Qt.ControlModifier)
            self.assertEqual(clipboard.property("kind"), expected)
        self.assertEqual(view.property("count"), 1)
        QTest.keyClick(self.window, Qt.Key_Tab, Qt.ControlModifier | Qt.ShiftModifier)
        self.assertEqual(clipboard.property("kind"), "text")
        QTest.qWait(100)
        self.click("clipboardRemove0")
        self.assertEqual(tools.calls[-1], ("remove", "text"))
        self.assertEqual(view.property("count"), 0)
        self.assertTrue(self.window.findChild(QObject, "clipboardFilter").hasActiveFocus())
        QTest.keyClick(self.window, Qt.Key_Tab, Qt.ControlModifier)
        self.assertEqual(clipboard.property("kind"), "path")
        QTest.keyClick(self.window, Qt.Key_P, Qt.ControlModifier)
        self.assertEqual(tools.calls[-1], ("pin", "file", True))
        self.capture("native-clipboard")
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(tools.calls[-1], ("copy", "file"))
        self.assertEqual(self.window.property("mode"), "")
        self.window.setProperty("mode", "clipboard")
        QTest.qWait(450)
        tools.private = True
        tools.clipboardPrivacyChanged.emit()
        QTest.qWait(100)
        self.assertEqual(self.window.findChild(QObject, "clipboardList").property("count"), 0)
        calls_before = list(tools.calls)
        QTest.keyClick(self.window, Qt.Key_Delete, Qt.ControlModifier)
        self.assertEqual(tools.calls, calls_before)
        # KDE can opt into the same true-MIME session history, then return
        # to its default Klipper backend with no implicit native paste.
        clips = ClipsBoundary()
        self.engine.rootContext().setContextProperty("prizmaClips", clips)
        self.desktop.native = False
        self.desktop.nativeShellChanged.emit()
        tools.private = False
        tools.clipboardPrivacyChanged.emit()
        QTest.qWait(100)
        clipboard = self.window.findChild(QObject, "clipboardPane")
        self.assertIsNotNone(clipboard)
        self.assertTrue(clipboard.property("portable"))
        tools.enabled = False
        tools.clipboardEnabledChanged.emit()
        QTest.qWait(150)
        self.assertFalse(clipboard.property("portable"))
        self.assertIn("refresh", clips.calls)
        self.assertEqual(self.window.findChild(QObject, "clipboardList").property("count"), 3)
        calls_before = list(clips.calls)
        QTest.keyClick(self.window, Qt.Key_Delete, Qt.ControlModifier)
        self.assertEqual(clips.calls, calls_before)
        self.assertEqual(self.window.findChild(QObject, "clipboardList").property("count"), 3)

    def test_alert_code_is_only_copied_on_click(self):
        class Feed(QObject):
            historyChanged = Signal()
            def __init__(self):
                super().__init__()
                self.rows = [{"id": 75, "source": "Mail", "summary": "Verification code",
                    "body": "123456", "at": QDateTime.currentMSecsSinceEpoch()}]
            history = Property("QVariantList", lambda self: self.rows, notify=historyChanged)
        feed, clips = Feed(), ClipsBoundary()
        self.engine.rootContext().setContextProperty("prizmaDesktopFeed", feed)
        self.engine.rootContext().setContextProperty("prizmaClips", clips)
        self.window.customize("islandAlerts", True)
        feed.historyChanged.emit()
        QTest.qWait(300)
        self.assertEqual(clips.calls, [])
        self.assertNotIn("123456", self.find_item("islandFlashText").property("text"))
        self.click("activityButton")
        self.assertEqual(clips.calls, [("copy", "123456")])

    def test_theme_file_pick_reviews_are_revoked_on_privacy_or_navigation(self):
        class ThemeFiles(QObject):
            def __init__(self, source):
                super().__init__()
                self.source = source
                self.reads, self.writes = [], []
            @Slot(QUrl, result=str)
            def read(self, url):
                self.reads.append(url.toString())
                return self.source
            @Slot(QUrl, str, result=bool)
            def write(self, url, content):
                self.writes.append((url.toString(), content))
                return True
        theme = json.loads((Path(__file__).resolve().parents[1] / "examples/themes/boreal.prizmatheme").read_text())
        files, privacy = ThemeFiles(json.dumps(theme)), ScreenPrivacyBoundary()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.engine.rootContext().setContextProperty("prizmaThemePackFiles", files)
        self.window.setProperty("themePackStore", "[]")
        self.window.setProperty("settingsSection", 0)
        self.window.setProperty("mode", "appearance")
        QTest.qWait(350)
        self.click("themePackImportFile")
        picker = self.window.findChild(QObject, "themeImportFileDialog")
        self.assertIsNotNone(picker)
        self.assertTrue(picker.property("visible"))
        privacy.private = True
        privacy.changed.emit()
        self.assertFalse(picker.property("visible"), "entering privacy must close a pending import")
        privacy.private = False
        privacy.changed.emit()
        # New review opened before deferred destruction: old accepted signal
        # and valid synthetic URL cannot use the new review's authority.
        pane = self.window.findChild(QObject, "themePacksPane")
        pane.openFilePicker("import", "")
        current = pane.property("activeFilePicker")
        self.assertIsNotNone(current)
        self.assertNotEqual(current, picker)
        pane.acceptFilePicker(picker, QUrl("file:///fixture/stale.prizmatheme"))
        picker.accepted.emit()
        QTest.qWait(100)
        self.assertEqual(files.reads, [])
        self.assertTrue(current.property("visible"))
        pane.acceptFilePicker(current, QUrl("file:///fixture/reviewed.prizmatheme"))
        QTest.qWait(100)
        self.assertEqual(files.reads, ["file:///fixture/reviewed.prizmatheme"])
        self.assertTrue(self.find_item("communityThemeInstall").isEnabled())
        self.click("communityThemeInstall")
        self.click("themePackExport-" + theme["theme"]["id"])
        export = self.window.findChild(QObject, "themeExportFileDialog")
        self.assertIsNotNone(export)
        self.assertTrue(export.property("visible"))
        self.window.setProperty("mode", "overview")
        # The appearance Loader may retire the entire pane synchronously;
        # its QObject and dialog can remain until deferred destruction.
        from shiboken6 import isValid
        if isValid(pane) and isValid(export):
            self.assertIsNone(pane.property("activeFilePicker"))
            pane.acceptFilePicker(export, QUrl("file:///fixture/stale-export.prizmatheme"))
            export.accepted.emit()
        QTest.qWait(100)
        self.assertTrue(not isValid(export) or not export.property("visible"), "leaving appearance must release pending export")
        self.assertEqual(files.writes, [])
        self.window.setProperty("mode", "appearance")
        QTest.qWait(350)
        pane = self.window.findChild(QObject, "themePacksPane")
        self.click("themePackExport-" + theme["theme"]["id"])
        outdated = self.window.findChild(QObject, "themeExportFileDialog")
        self.assertIsNotNone(outdated)
        # Even reserialization changes the exact review snapshot; a queued
        # export from before a store mutation must not write.
        self.window.setProperty("themePackStore", json.dumps([theme], indent=2))
        self.assertFalse(outdated.property("visible"))
        pane.acceptFilePicker(outdated, QUrl("file:///fixture/stale-store.prizmatheme"))
        outdated.accepted.emit()
        QTest.qWait(100)
        self.assertEqual(files.writes, [])
        self.click("themePackExport-" + theme["theme"]["id"])
        current = self.window.findChild(QObject, "themeExportFileDialog")
        self.assertIsNotNone(current)
        pane.acceptFilePicker(current, QUrl("file:///fixture/reviewed-export.prizmatheme"))
        QTest.qWait(100)
        self.assertEqual(len(files.writes), 1)
        self.assertEqual(files.writes[0][0], "file:///fixture/reviewed-export.prizmatheme")
        self.assertEqual(json.loads(files.writes[0][1]), theme)

    def test_replaced_mail_receipt_never_copies_old_otp(self):
        class Feed(QObject):
            historyChanged = Signal()
            def __init__(self):
                super().__init__()
                self.rows = [{"id": 76, "receipt": "1", "source": "Mail", "summary": "Verification code",
                    "body": "123456", "at": QDateTime.currentMSecsSinceEpoch(), "current": True}]
            history = Property("QVariantList", lambda self: self.rows, notify=historyChanged)
        feed, clips = Feed(), ClipsBoundary()
        self.engine.rootContext().setContextProperty("prizmaDesktopFeed", feed)
        self.engine.rootContext().setContextProperty("prizmaClips", clips)
        self.window.customize("islandAlerts", True)
        feed.historyChanged.emit()
        QTest.qWait(250)
        old = self.window.property("flashed")
        old = old.toVariant() if hasattr(old, "toVariant") else old
        self.assertEqual(old["code"], "123456")
        feed.rows = [dict(feed.rows[0], receipt="2", summary="New message", body="Replacement")]
        feed.historyChanged.emit()
        QTest.qWait(120)
        self.click("activityButton")
        self.assertEqual(clips.calls, [], "replaced receipt must not copy stale OTP")
        # Even an already retained callback must revalidate, not merely rely
        # on the flash replacement hiding the original card.
        self.window.setProperty("mode", "")
        self.window.setProperty("flashed", old)
        self.assertTrue(QMetaObject.invokeMethod(self.window.findChild(QObject, "activityIsland"), "activate"))
        self.assertEqual(clips.calls, [], "stale callback must not copy")
        feed.rows = [dict(feed.rows[0], receipt="3", summary="Verification code", body="654321")]
        feed.historyChanged.emit()
        QTest.qWait(120)
        held = self.window.property("flashed").toVariant()
        feed.rows = []
        feed.historyChanged.emit()
        QTest.qWait(100)
        self.window.setProperty("flashed", held)
        self.assertTrue(QMetaObject.invokeMethod(self.window.findChild(QObject, "activityIsland"), "activate"))
        self.assertEqual(clips.calls, [], "removed receipt must not copy")

    def test_mail_privacy_roundtrip_requires_fresh_receipt_view(self):
        class Feed(QObject):
            historyChanged = Signal()
            def __init__(self):
                super().__init__()
                self.opened = []
                self.rows = [{"id": 181, "receipt": "1", "source": "Mail", "summary": "Verification code",
                    "body": "123456", "at": QDateTime.currentMSecsSinceEpoch(), "actionable": True, "current": True}]
            history = Property("QVariantList", lambda self: self.rows, notify=historyChanged)
            @Slot(int, result=bool)
            def open(self, identifier):
                self.opened.append(identifier)
                return True
        feed, clips, privacy = Feed(), ClipsBoundary(), ScreenPrivacyBoundary()
        self.engine.rootContext().setContextProperty("prizmaDesktopFeed", feed)
        self.engine.rootContext().setContextProperty("prizmaClips", clips)
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.window.customize("islandAlerts", True)
        feed.historyChanged.emit()
        QTest.qWait(250)
        old_flash = self.window.property("flashed").toVariant()
        old_general = self.window.property("visibleDesktopNotices").toVariant()[0]
        self.window.setProperty("mode", "mail")
        QTest.qWait(350)
        pane = self.window.findChild(QObject, "mailPane")
        old_key = pane.property("filtered").toVariant()[0]["key"]
        privacy.private = True
        privacy.changed.emit()
        QTest.qWait(100)
        self.assertEqual(pane.property("mailCount"), 0)
        privacy.private = False
        privacy.changed.emit()
        QTest.qWait(100)
        self.assertEqual(pane.property("mailCount"), 1)
        self.assertTrue(QMetaObject.invokeMethod(pane, "openNotice", Q_ARG("QVariant", old_key)))
        self.assertEqual(feed.opened, [], "prior private roundtrip view cannot route")
        fresh_key = pane.property("filtered").toVariant()[0]["key"]
        self.assertNotEqual(old_key, fresh_key)
        self.window.setProperty("mode", "")
        self.window.setProperty("flashed", old_flash)
        self.assertTrue(QMetaObject.invokeMethod(self.window.findChild(QObject, "activityIsland"), "activate"))
        self.assertEqual(clips.calls, [], "prior private roundtrip flash cannot copy code")
        self.assertFalse(self.window.openDesktopNotice(old_general), "prior general alert row cannot route after privacy roundtrip")
        self.assertEqual(feed.opened, [])
        fresh_general = self.window.property("visibleDesktopNotices").toVariant()[0]
        self.assertTrue(self.window.openDesktopNotice(fresh_general))
        self.assertEqual(feed.opened, [181])

    def test_reused_mail_id_and_timestamp_cannot_open_replacement(self):
        class Feed(QObject):
            historyChanged = Signal()
            def __init__(self):
                super().__init__()
                self.opened = []
                self.rows = [{"id": 180, "receipt": "1", "source": "Outlook (new)", "summary": "Original",
                    "at": 500, "actionable": True, "current": True}]
            history = Property("QVariantList", lambda self: self.rows, notify=historyChanged)
            @Slot(int, result=bool)
            def open(self, identifier):
                self.opened.append(identifier)
                return True
        feed = Feed()
        self.engine.rootContext().setContextProperty("prizmaDesktopFeed", feed)
        self.window.setProperty("mode", "mail")
        QTest.qWait(350)
        pane = self.window.findChild(QObject, "mailPane")
        old = pane.property("filtered").toVariant()[0]["key"]
        feed.rows = [dict(feed.rows[0], receipt="2", source="Microsoft Outlook", summary="Replacement")]
        feed.historyChanged.emit()
        self.assertTrue(QMetaObject.invokeMethod(pane, "openNotice", Q_ARG("QVariant", old)))
        self.assertEqual(feed.opened, [], "same group and timestamp must not alias the old source receipt")
        new = pane.property("filtered").toVariant()[0]["key"]
        self.assertNotEqual(new, old)
        feed.rows = [dict(feed.rows[0], receipt="3", summary="Again")]
        feed.historyChanged.emit()
        self.assertTrue(QMetaObject.invokeMethod(pane, "openNotice", Q_ARG("QVariant", new)))
        self.assertEqual(feed.opened, [], "exact source with same ID/time still has a different receipt")
        latest = pane.property("filtered").toVariant()[0]["key"]
        self.assertTrue(QMetaObject.invokeMethod(pane, "openNotice", Q_ARG("QVariant", latest)))
        self.assertEqual(feed.opened, [180])

    def test_pack_security_preflight_and_theme_privacy_gate(self):
        privacy = ScreenPrivacyBoundary()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.window.setProperty("language", "en")
        self.window.setProperty("themePackStore", "[]")
        self.window.setProperty("widgetPackStore", "[]")
        self.window.setProperty("mode", "widgetPacks")
        QTest.qWait(250)
        code = self.find_item("widgetPackCode")
        summary = self.window.findChild(QObject, "widgetPackPreflight")
        self.assertIsNotNone(summary)
        code.setProperty("text", '{"format":"prizma-widget","version":1,"id":"community.widget.bad","metric":"cpu","style":"number","provider":"dynamic"}')
        QTest.qWait(100)
        self.assertFalse(summary.property("visible"))
        self.assertFalse(self.find_item("widgetPackInstall").isEnabled())
        self.click("widgetPackExample")
        self.assertTrue(summary.property("visible"))
        self.assertIn("Existing aggregate CPU percentage", summary.property("text"))
        self.assertIn("No code, files or external requests", summary.property("text"))
        self.find_item("widgetPackExampleType").setProperty("currentIndex", 6)
        self.click("widgetPackExample")
        self.assertIn("Existing aggregate download rate", summary.property("text"))
        self.assertEqual(json.loads(self.window.property("widgetPackStore")), [])
        self.window.setProperty("settingsSection", 0)
        self.window.setProperty("mode", "appearance")
        QTest.qWait(350)
        theme = json.loads((Path(__file__).resolve().parents[1] / "examples/themes/boreal.prizmatheme").read_text())
        raw = json.dumps(theme, separators=(",", ":"))
        field = self.find_item("communityThemeCode")
        theme_summary = self.window.findChild(QObject, "themePackPreflight")
        self.assertIsNotNone(theme_summary)
        field.setProperty("text", raw.replace('"version":1', '"version":2,"version":1'))
        QTest.qWait(100)
        self.assertFalse(theme_summary.property("visible"))
        self.assertFalse(self.find_item("communityThemeInstall").isEnabled())
        field.setProperty("text", raw)
        QTest.qWait(100)
        self.assertTrue(theme_summary.property("visible"))
        self.assertIn("appearance only", theme_summary.property("text"))
        self.click("communityThemeInstall")
        stored = self.window.property("themePackStore")
        self.assertEqual(json.loads(stored), [theme])
        privacy.private = True
        privacy.changed.emit()
        QTest.qWait(100)
        other = {**theme, "theme": {**theme["theme"], "id":"community.other"}}
        self.assertFalse(self.window.installThemePack(json.dumps(other)))
        self.assertFalse(self.window.removeThemePack(theme["theme"]["id"]))
        self.assertEqual(self.window.property("themePackStore"), stored)
        self.assertFalse(self.find_item("remove-" + theme["theme"]["id"]).isEnabled())
        privacy.private = False
        privacy.changed.emit()
        QTest.qWait(100)
        self.assertTrue(self.find_item("remove-" + theme["theme"]["id"]).isEnabled())

    def test_widget_manifest_preview_install_metric_export_and_privacy(self):
        class Privacy(QObject):
            changed = Signal()
            private = False
            presenting = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: self.presenting, notify=changed)
        privacy, clips = Privacy(), ClipsBoundary()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.engine.rootContext().setContextProperty("prizmaClips", clips)
        self.window.setProperty("widgetPackStore", "[]")
        self.window.setProperty("mode", "overview")
        QTest.qWait(350)
        self.click("overviewWidgetPacks")
        self.assertEqual(self.window.property("mode"), "widgetPacks")
        code = self.find_item("widgetPackCode")
        code.setProperty("text", json.dumps({"format":"prizma-widget","version":1,"id":"community.widget.bad","metric":"cpu","style":"bar","url":"https://bad.invalid"}))
        QTest.qWait(100)
        self.assertFalse(self.find_item("widgetPackInstall").isEnabled())
        self.click("widgetPackExample")
        sample = self.find_item("widgetPackPreviewValue")
        self.assertEqual(sample.property("text"), "42%", "preview is explicit sample, not live CPU")
        self.assertEqual(json.loads(self.window.property("widgetPackStore")), [])
        self.capture("widget-pack-preview")
        self.click("widgetPackInstall")
        packs = json.loads(self.window.property("widgetPackStore"))
        self.assertEqual(packs, [{"format":"prizma-widget","version":1,"id":"community.widget.cpu-bar","metric":"cpu","style":"bar"}])
        self.click("widgetPackCopy-community.widget.cpu-bar")
        self.assertEqual(clips.calls, [("copy", "PrizmaWidget/1 " + json.dumps(packs[0], separators=(",", ":")))])
        self.click("widgetPackBack")
        self.assertEqual(self.window.property("mode"), "overview")
        card = self.find_item("widgetPackCard-community.widget.cpu-bar")
        self.assertTrue(card.isVisible())
        reading = self.find_item("widgetPackValue-community.widget.cpu-bar")
        self.assertEqual(reading.property("text"), "24%")
        self.capture("widget-pack-overview")
        self.session.readings["cpu"] = -1
        self.session.metricsChanged.emit()
        QTest.qWait(100)
        self.assertEqual(reading.property("text"), "—", "unavailable is never a synthetic live reading")
        privacy.private = True
        privacy.changed.emit()
        QTest.qWait(100)
        self.assertTrue(self.window.property("widgetPacksBlocked"))
        self.assertFalse(self.find_item("overviewWidgetPackCards").isVisible())
        self.assertEqual(json.loads(self.window.property("widgetPackStore")), packs)
        privacy.private = False
        privacy.changed.emit()
        QTest.qWait(100)
        self.window.setProperty("focusQuietEnabled", True)
        self.window.setProperty("watchStarted", QDateTime.currentMSecsSinceEpoch())
        QTest.qWait(100)
        self.assertTrue(self.window.property("widgetPacksBlocked"), "focus quiet hides community metrics")
        self.assertFalse(self.find_item("overviewWidgetPackCards").isVisible())
        self.window.setProperty("watchStarted", 0)
        self.window.setProperty("focusQuietEnabled", False)
        privacy.presenting = True
        privacy.changed.emit()
        QTest.qWait(100)
        self.assertTrue(self.window.property("widgetPacksBlocked"))
        self.assertEqual(json.loads(self.window.property("widgetPackStore")), packs)
        privacy.presenting = False
        privacy.changed.emit()
        self.engine.rootContext().setContextProperty("prizmaSafeMode", True)
        QTest.qWait(100)
        self.assertTrue(self.window.property("widgetPacksBlocked"))
        self.assertEqual(json.loads(self.window.property("widgetPackStore")), packs)
        self.engine.rootContext().setContextProperty("prizmaSafeMode", False)
        self.window.setProperty("mode", "widgetPacks")
        QTest.qWait(350)
        self.click("widgetPackRemove-community.widget.cpu-bar")
        self.assertEqual(json.loads(self.window.property("widgetPackStore")), [])
        self.window.setProperty("widgetPackStore", "{broken")
        QTest.qWait(100)
        self.assertFalse(self.find_item("widgetPackInstall").isEnabled())
        self.assertEqual(self.window.property("widgetPackStore"), "{broken", "invalid stored data is preserved")
        self.window.setProperty("widgetPackStore", "[]")

    def test_widget_home_disk_available_preview_live_unavailable_and_private(self):
        class Privacy(QObject):
            changed = Signal()
            private = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: False, constant=True)
        privacy, clips = Privacy(), ClipsBoundary()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.engine.rootContext().setContextProperty("prizmaClips", clips)
        previous_language = self.window.property("language")
        previous_store = self.window.property("widgetPackStore")
        saved_readings = dict(self.session.readings)
        try:
            self.window.setProperty("language", "tr")
            self.window.setProperty("widgetPackStore", "[]")
            self.session.readings.update(diskTotal=1000, diskFree=260)
            self.session.metricsChanged.emit()
            self.window.setProperty("mode", "widgetPacks")
            QTest.qWait(350)
            selector = self.find_item("widgetPackExampleType")
            selector.setProperty("currentIndex", 5)
            self.click("widgetPackExample")
            self.assertEqual(self.find_item("widgetPackPreviewValue").property("text"), "42%")
            preview = self.find_item("widgetPackPreviewCard")
            self.assertEqual(preview.property("label"), "Disk boş alanı")
            self.assertEqual(json.loads(self.window.property("widgetPackStore")), [])
            self.capture("widget-home-disk-preview")
            self.click("widgetPackInstall")
            manifest = {"format":"prizma-widget","version":1,"id":"community.widget.home-disk-free","metric":"homeDiskFree","style":"bar"}
            self.assertEqual(json.loads(self.window.property("widgetPackStore")), [manifest])
            self.click("widgetPackCopy-community.widget.home-disk-free")
            self.assertEqual(clips.calls, [("copy", "PrizmaWidget/1 " + json.dumps(manifest,separators=(",",":")))])
            self.click("widgetPackBack")
            card = self.find_item("widgetPackCard-community.widget.home-disk-free")
            value = self.find_item("widgetPackValue-community.widget.home-disk-free")
            self.assertEqual(value.property("text"), "26%")
            self.assertEqual(card.property("progress"), 26)
            self.capture("widget-home-disk-live")
            for total, free, expected in ((1000,0,"0%"),(1000,1000,"100%"),(0,0,"—"),(1000,-1,"—"),(1000,1001,"—"),(1000,450,"45%")):
                self.session.readings.update(diskTotal=total,diskFree=free)
                self.session.metricsChanged.emit()
                QTest.qWait(45)
                self.assertEqual(value.property("text"), expected)
            del self.session.readings["diskFree"]
            self.session.metricsChanged.emit()
            QTest.qWait(60)
            self.assertEqual(value.property("text"), "—", "missing source must not retain old reading")
            self.window.setProperty("language", "en")
            QTest.qWait(60)
            self.assertEqual(card.property("label"), "Disk available")
            privacy.private = True
            privacy.changed.emit()
            QTest.qWait(60)
            self.assertFalse(self.find_item("overviewWidgetPackCards").isVisible())
            self.assertEqual(json.loads(self.window.property("widgetPackStore")), [manifest])
        finally:
            self.session.readings = saved_readings
            self.session.metricsChanged.emit()
            self.window.setProperty("widgetPackStore", previous_store)
            self.window.setProperty("language", previous_language)

    def test_widget_clock_focus_manifest_values_and_privacy(self):
        class Privacy(QObject):
            changed = Signal()
            private = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: False, constant=True)
        privacy, clips = Privacy(), ClipsBoundary()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.engine.rootContext().setContextProperty("prizmaClips", clips)
        self.window.setProperty("widgetPackStore", "[]")
        self.window.setProperty("mode", "widgetPacks")
        QTest.qWait(350)
        code = self.window.findChild(QObject, "widgetPackCode")
        clock = {"format":"prizma-widget","version":1,"id":"community.widget.clock","metric":"clock","style":"number"}
        focus = {"format":"prizma-widget","version":1,"id":"community.widget.focus","metric":"focus","style":"bar"}
        code.setProperty("text", json.dumps(dict(clock,style="bar")))
        QTest.qWait(100)
        self.assertFalse(self.find_item("widgetPackInstall").isEnabled())
        selector = self.window.findChild(QObject, "widgetPackExampleType")
        selector.setProperty("currentIndex", 3)
        self.click("widgetPackExample")
        QTest.qWait(100)
        self.assertEqual(self.find_item("widgetPackPreviewValue").property("text"), "09:41")
        self.click("widgetPackInstall")
        selector.setProperty("currentIndex", 4)
        self.click("widgetPackExample")
        QTest.qWait(100)
        self.assertEqual(self.find_item("widgetPackPreviewValue").property("text"), "12:30")
        self.capture("widget-focus-example")
        self.click("widgetPackInstall")
        self.assertEqual(json.loads(self.window.property("widgetPackStore")), [clock,focus])
        self.click("widgetPackCopy-community.widget.focus")
        self.assertEqual(clips.calls, [("copy", "PrizmaWidget/1 " + json.dumps(focus,separators=(",",":")))])
        self.click("widgetPackBack")
        self.window.setProperty("focusQuietEnabled", False)
        self.window.setProperty("timerDeadline", 0)
        self.window.setProperty("focusSessionStarted", False)
        QTest.qWait(100)
        clock_value = self.find_item("widgetPackValue-community.widget.clock")
        focus_value = self.find_item("widgetPackValue-community.widget.focus")
        self.assertRegex(clock_value.property("text"), r"^\d{2}:\d{2}$")
        self.assertEqual(focus_value.property("text"), "—")
        self.window.setProperty("timerMinutes", 25)
        self.window.setProperty("pausedSeconds", 750)
        self.window.setProperty("focusSessionStarted", True)
        self.window.setProperty("focusProjectName", "fixture private project")
        QTest.qWait(100)
        self.assertEqual(focus_value.property("text"), "12:30")
        self.assertEqual(self.find_item("widgetPackCard-community.widget.focus").property("progress"), 50)
        self.window.setProperty("pausedSeconds", 1501)
        QTest.qWait(100)
        self.assertEqual(focus_value.property("text"), "—")
        self.window.setProperty("pausedSeconds", 750)
        QTest.qWait(100)
        self.capture("widget-clock-focus-overview")
        privacy.private = True
        privacy.changed.emit()
        QTest.qWait(100)
        self.assertFalse(self.find_item("overviewWidgetPackCards").isVisible())
        self.assertEqual(json.loads(self.window.property("widgetPackStore")), [clock,focus])
        self.assertEqual(clips.calls, [("copy", "PrizmaWidget/1 " + json.dumps(focus,separators=(",",":")))])

    def test_widget_network_uses_only_opted_in_valid_fresh_byte_rates(self):
        privacy,clips=ScreenPrivacyBoundary(),ClipsBoundary()
        self.engine.rootContext().setContextProperty("notchTools",privacy)
        self.engine.rootContext().setContextProperty("prizmaClips",clips)
        keys=("widgetPackStore","dockAddedParts","language","focusQuietEnabled")
        saved={key:self.window.property(key) for key in keys}
        previous=dict(self.session.readings)
        down={"format":"prizma-widget","version":1,"id":"community.widget.network-down","metric":"networkDown","style":"number"}
        up={**down,"id":"community.widget.network-up","metric":"networkUp"}
        cpu={**down,"id":"community.widget.cpu","metric":"cpu","style":"number"}
        def update(**changes):
            self.session.readings={**previous,"networkRateValid":True,
                "networkSampledAt":QDateTime.currentMSecsSinceEpoch(),"rxBytesPerSecond":512,
                "txBytesPerSecond":2048,"interface":"fixture-private-interface",**changes}
            self.session.metricsChanged.emit()
            QTest.qWait(90)
        def value(pack): return self.find_item("widgetPackValue-"+pack["id"]).property("text")
        def unavailable(): self.assertEqual((value(down),value(up)),("—","—"))
        try:
            self.window.setProperty("language","en")
            self.window.setProperty("focusQuietEnabled",False)
            self.window.setProperty("widgetPackStore","[]")
            self.window.setDockPart("network",False)
            update()
            self.window.setProperty("mode","widgetPacks")
            QTest.qWait(230)
            code=self.find_item("widgetPackCode")
            code.setProperty("text",json.dumps({**down,"style":"bar"}))
            self.assertFalse(self.find_item("widgetPackInstall").isEnabled())
            selector=self.find_item("widgetPackExampleType")
            selector.setProperty("currentIndex",6)
            self.click("widgetPackExample")
            QTest.qWait(90)
            sample=self.find_item("widgetPackPreviewValue").property("text")
            self.assertIn("MiB/s",sample)
            self.assertNotIn("512",sample)
            self.assertFalse(self.window.property("todayNetworkOptIn"),"sample never enables network")
            self.assertEqual(json.loads(self.window.property("widgetPackStore")),[])
            self.capture("network-widget-sample")
            self.click("widgetPackInstall")
            selector.setProperty("currentIndex",7)
            self.click("widgetPackExample")
            QTest.qWait(90)
            self.assertIn("KiB/s",self.find_item("widgetPackPreviewValue").property("text"))
            self.click("widgetPackInstall")
            self.click("widgetPackCopy-community.widget.network-up")
            self.assertEqual(clips.calls,[("copy","PrizmaWidget/1 "+json.dumps(up,separators=(",",":")))])
            code.setProperty("text",json.dumps(cpu))
            self.click("widgetPackInstall")
            self.assertEqual(json.loads(self.window.property("widgetPackStore")),[down,up,cpu])
            self.click("widgetPackBack")
            update()
            unavailable()
            self.window.setDockPart("network",True)
            update()
            self.assertTrue(self.window.property("todayNetworkOptIn"))
            self.assertEqual(value(down),"512 B/s")
            self.assertRegex(value(up),r"^2(?:\.0)? KiB/s$")
            self.capture("network-widget-overview")
            for bad in ({"networkRateValid":False},{"networkSampledAt":0},{"rxBytesPerSecond":-1},
                        {"networkSampledAt":QDateTime.currentMSecsSinceEpoch()-7000},
                        {"networkSampledAt":QDateTime.currentMSecsSinceEpoch()+10000}):
                update(**bad)
                unavailable()
            update(rxBytesPerSecond=0,txBytesPerSecond=0)
            self.assertEqual((value(down),value(up)),("0 B/s","0 B/s"))
            update(networkSampledAt=QDateTime.currentMSecsSinceEpoch()-4000)
            self.assertEqual(value(down),"512 B/s")
            QTest.qWait(2500)
            unavailable() # existing clock invalidates a stalled snapshot; no new sample arrives
            update()
            self.window.setProperty("language","tr")
            QTest.qWait(90)
            self.assertIn("B/sn",value(down))
            self.window.setDockPart("network",False)
            unavailable()
            self.window.setDockPart("network",True)
            update()
            for setting in ("private","presenting"):
                setattr(privacy,setting,True)
                privacy.changed.emit()
                QTest.qWait(100)
                self.assertTrue(self.window.property("widgetPacksBlocked"))
                cards=self.window.findChild(QObject,"overviewWidgetPackCards")
                self.assertTrue(cards is None or not cards.isVisible())
                self.assertEqual(json.loads(self.window.property("widgetPackStore")),[down,up,cpu])
                setattr(privacy,setting,False)
                privacy.changed.emit()
                self.window.setProperty("mode","overview")
                QTest.qWait(100)
            self.engine.rootContext().setContextProperty("prizmaSafeMode",True)
            QTest.qWait(100)
            self.assertTrue(self.window.property("widgetPacksBlocked"))
            self.assertEqual(json.loads(self.window.property("widgetPackStore")),[down,up,cpu])
        finally:
            self.engine.rootContext().setContextProperty("prizmaSafeMode",False)
            self.session.readings=previous
            self.session.metricsChanged.emit()
            for key,val in saved.items(): self.window.setProperty(key,val)

    def test_installed_widget_order_matches_overview_and_retains_keyboard_focus(self):
        privacy=ScreenPrivacyBoundary()
        self.engine.rootContext().setContextProperty("notchTools",privacy)
        old=self.window.property("widgetPackStore")
        focus=self.window.property("focusQuietEnabled")
        clock={"format":"prizma-widget","version":1,"id":"community.widget.clock","metric":"clock","style":"number"}
        cpu={**clock,"id":"community.widget.cpu","metric":"cpu","style":"bar"}
        battery={**clock,"id":"community.widget.battery","metric":"battery","style":"number"}
        manifests=[clock,cpu,battery]
        def ids(): return [row["id"] for row in json.loads(self.window.property("widgetPackStore"))]
        def control(direction,pack): return self.find_item("widgetPack"+direction+"-"+pack["id"])
        def overview_order(wanted):
            self.assertEqual(self.window.property("mode"),"overview")
            QTest.qWait(220)
            coords=[]
            for pack in wanted:
                item=self.find_item("widgetPackCard-"+pack["id"])
                self.assertTrue(item.isVisible())
                coords.append(item.mapToScene(QPointF(item.width()/2,item.height()/2)).x())
            self.assertEqual(coords,sorted(coords))
            self.assertEqual(len(set(coords)),len(wanted))
        try:
            self.window.setProperty("focusQuietEnabled",False)
            self.window.setProperty("widgetPackStore",json.dumps(manifests))
            self.window.setProperty("mode","overview")
            overview_order(manifests)
            self.assertFalse(self.window.moveWidgetPack(cpu["id"],-1,self.window.property("widgetPackStore")))
            self.click("overviewWidgetPacks")
            QTest.qWait(220)
            self.assertFalse(control("Up",clock).isEnabled())
            self.assertFalse(control("Down",battery).isEnabled())
            up=control("Up",cpu)
            self.assertTrue(up.isEnabled())
            self.assertIn("cpu", self.accessible_text(up))
            self.assertEqual(up.property("focusPolicy"),Qt.StrongFocus)
            stale=self.window.property("widgetPackStore")
            up.forceActiveFocus()
            QTest.keyClick(self.window,Qt.Key_Space)
            QTest.qWait(180)
            self.assertEqual(ids(),[cpu["id"],clock["id"],battery["id"]])
            self.assertTrue(control("Down",cpu).hasActiveFocus(),"focus stays on moved pack at upper boundary")
            self.assertFalse(self.window.moveWidgetPack(cpu["id"],1,stale),"stale raw store cannot mutate current order")
            QTest.keyClick(self.window,Qt.Key_Space)
            QTest.qWait(150)
            self.assertEqual(ids(),[clock["id"],cpu["id"],battery["id"]])
            self.assertTrue(control("Down",cpu).hasActiveFocus(),"move can be repeated with keyboard")
            QTest.keyClick(self.window,Qt.Key_Space)
            QTest.qWait(150)
            self.assertEqual(ids(),[clock["id"],battery["id"],cpu["id"]])
            self.assertTrue(control("Up",cpu).hasActiveFocus(),"focus stays on moved pack at lower boundary")
            self.assertEqual(json.loads(self.window.property("widgetPackStore")),[clock,battery,cpu])
            self.capture("widget-pack-order")
            self.click("widgetPackExample")
            self.assertFalse(control("Up",cpu).isEnabled(),"sample preview cannot reorder installed packs")
            self.find_item("widgetPackCode").setProperty("text","")
            self.assertTrue(control("Up",cpu).isEnabled())
            self.window.setProperty("pendingAppearanceTrial",{"theme":"fixture"})
            self.assertFalse(self.window.moveWidgetPack(cpu["id"],-1,self.window.property("widgetPackStore")))
            self.window.setProperty("pendingAppearanceTrial",None)
            self.click("widgetPackBack")
            overview_order([clock,battery,cpu])
            new=self.window.property("widgetPackStore")
            self.click("overviewWidgetPacks")
            privacy.private=True
            privacy.changed.emit()
            self.assertFalse(self.window.moveWidgetPack(cpu["id"],-1,new))
            self.assertEqual(self.window.property("widgetPackStore"),new)
            privacy.private=False
            privacy.changed.emit()
            self.window.setProperty("mode","widgetPacks")
            privacy.presenting=True
            privacy.changed.emit()
            self.assertFalse(self.window.moveWidgetPack(cpu["id"],-1,new))
            self.assertEqual(self.window.property("widgetPackStore"),new)
            privacy.presenting=False
            privacy.changed.emit()
            self.window.setProperty("mode","widgetPacks")
            self.window.setProperty("widgetPackStore","{broken")
            QTest.qWait(120)
            self.assertIsNone(self.window.findChild(QObject,"widgetPackUp-"+cpu["id"]))
            self.assertFalse(self.window.moveWidgetPack(cpu["id"],-1,"{broken"))
            self.assertEqual(self.window.property("widgetPackStore"),"{broken")
            self.window.setProperty("widgetPackStore",new)
            self.engine.rootContext().setContextProperty("prizmaSafeMode",True)
            QTest.qWait(60)
            self.assertFalse(self.window.moveWidgetPack(cpu["id"],-1,new))
            self.assertEqual(self.window.property("widgetPackStore"),new)
        finally:
            self.engine.rootContext().setContextProperty("prizmaSafeMode",False)
            self.window.setProperty("pendingAppearanceTrial",None)
            self.window.setProperty("widgetPackStore",old)
            self.window.setProperty("focusQuietEnabled",focus)

    def test_installed_pack_actions_name_the_specific_target(self):
        class Privacy(QObject):
            clipboardPrivate = Property(bool, lambda self: False, constant=True)
            presentationMode = Property(bool, lambda self: False, constant=True)
        privacy, clips = Privacy(), ClipsBoundary()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.engine.rootContext().setContextProperty("prizmaClips", clips)
        def accessible_name(name):
            return self.accessible_text(self.find_item(name))
        examples = Path(__file__).resolve().parents[1] / "examples/themes"
        themes = [json.loads((examples / name).read_text()) for name in ("boreal.prizmatheme", "copper-dusk.prizmatheme")]
        self.window.setProperty("themePackStore", json.dumps(themes))
        self.window.setProperty("mode", "appearance")
        self.window.setProperty("settingsSection", 0)
        QTest.qWait(350)
        for action in ("copy", "remove"):
            self.assertIn("Boreal", accessible_name(action+"-community.boreal"))
            self.assertIn("Copper Dusk", accessible_name(action+"-community.copper-dusk"))
        widgets = [
            {"format":"prizma-widget","version":1,"id":"community.widget.clock","metric":"clock","style":"number"},
            {"format":"prizma-widget","version":1,"id":"community.widget.focus","metric":"focus","style":"bar"}
        ]
        self.window.setProperty("widgetPackStore", json.dumps(widgets))
        self.window.setProperty("focusQuietEnabled", False)
        self.window.setProperty("mode", "overview")
        QTest.qWait(350)
        self.click("overviewWidgetPacks")
        self.assertEqual(self.window.property("mode"), "widgetPacks")
        QTest.qWait(350)
        for action in ("Copy", "Remove"):
            self.assertIn("clock", accessible_name("widgetPack"+action+"-community.widget.clock"))
            self.assertIn("focus", accessible_name("widgetPack"+action+"-community.widget.focus"))
        self.assertEqual(json.loads(self.window.property("themePackStore")), themes)
        self.assertEqual(json.loads(self.window.property("widgetPackStore")), widgets)
        self.window.setProperty("widgetPackStore", "[]")

    def test_catalog_keyboard_selection_keeps_focus_on_inert_comparison(self):
        self.window.setProperty("themePackStore", "[]")
        self.window.setProperty("settingsSection", 0)
        self.window.setProperty("mode", "appearance")
        QTest.qWait(350)
        before = self.window.property("custom")
        self.click("themeCatalogToggle")
        tile = self.find_item("themeCatalog-community.copper-dusk")
        tile.forceActiveFocus(Qt.TabFocusReason)
        QTest.qWait(60)
        self.assertTrue(tile.property("activeFocus"))
        QTest.keyClick(self.window, Qt.Key_Space)
        QTest.qWait(180)
        summary = self.find_item("communityCatalogSelection")
        self.assertTrue(summary.isVisible())
        self.assertTrue(summary.property("activeFocus"), "selecting destroys the tile; retain keyboard focus in the comparison")
        summary_name = self.accessible_text(summary)
        for expected in ("Copper Dusk", "Example author", "MIT"):
            self.assertIn(expected, summary_name)
        self.assertEqual(json.loads(self.window.property("themePackStore")), [])
        # Another activation key on the neutral destination must not install.
        QTest.keyClick(self.window, Qt.Key_Space)
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(json.loads(self.window.property("themePackStore")), [])
        QTest.keyClick(self.window, Qt.Key_Tab)
        QTest.qWait(100)
        self.assertTrue(self.find_item("communityThemeInstall").property("activeFocus"))
        QTest.keyClick(self.window, Qt.Key_Space)
        QTest.qWait(120)
        self.assertEqual(json.loads(self.window.property("themePackStore"))[0]["theme"]["id"], "community.copper-dusk")
        self.assertEqual(self.window.property("custom"), before)
        self.assertTrue(self.find_item("communityThemeCode").property("activeFocus"), "the now-disabled Add must not strand focus")
        # An already installed example remains a preview; its disabled Add
        # is skipped by Tab so returning to manual import is still possible.
        self.click("themeCatalogToggle")
        self.find_item("themeCatalog-community.copper-dusk").forceActiveFocus(Qt.TabFocusReason)
        QTest.keyClick(self.window, Qt.Key_Space)
        QTest.qWait(180)
        self.assertTrue(self.find_item("communityCatalogSelection").property("activeFocus"))
        self.assertFalse(self.find_item("communityThemeInstall").isEnabled())
        QTest.keyClick(self.window, Qt.Key_Tab)
        QTest.qWait(100)
        self.assertTrue(self.find_item("communityThemeManual").property("activeFocus"))

    def test_remote_theme_catalog_is_explicit_preview_only_with_local_fallback(self):
        class Catalog(QObject):
            changed = Signal()
            status = "idle"
            checks = 0
            state = Property(str, lambda self: self.status, notify=changed)
            sourceHost = Property(str, lambda self: "catalog.example.invalid", constant=True)
            errorKind = Property(str, lambda self: "metadata" if self.status == "error" else "", notify=changed)
            entries = Property("QVariantList", lambda self: [{"id":"community.remote", "name":"Remote example"}] if self.status == "ready" else [], notify=changed)
            @Slot()
            def check(self):
                self.checks += 1
                self.status = "checking"
                self.changed.emit()
            @Slot()
            def clear(self):
                self.status = "idle"
                self.changed.emit()
        class Privacy(QObject):
            changed = Signal()
            private = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: False, constant=True)
        catalog, privacy = Catalog(), Privacy()
        self.engine.rootContext().setContextProperty("prizmaRemoteThemeCatalog", catalog)
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.window.setProperty("themePackStore", "[]")
        self.window.setProperty("settingsSection", 0)
        self.window.setProperty("mode", "appearance")
        QTest.qWait(350)
        before = self.window.property("custom")
        self.click("themeCatalogToggle")
        self.assertEqual(catalog.checks, 0)
        self.assertTrue(self.find_item("remoteThemeIndexCheck").isEnabled())
        self.click("remoteThemeIndexCheck")
        self.assertEqual(catalog.checks, 1)
        self.assertFalse(self.find_item("remoteThemeIndexCheck").isEnabled())
        catalog.status = "ready"
        catalog.changed.emit()
        QTest.qWait(150)
        self.assertIn("Remote example", self.find_item("remoteThemeName-community.remote").property("text"))
        self.assertTrue(self.find_item("themeCatalog-community.boreal").isVisible())
        self.assertFalse(self.find_item("communityThemeInstall").isEnabled())
        self.assertEqual(json.loads(self.window.property("themePackStore")), [])
        self.assertEqual(self.window.property("custom"), before)
        self.capture("remote-theme-index")
        catalog.status = "error"
        catalog.changed.emit()
        QTest.qWait(100)
        self.assertFalse(self.window.findChild(QObject, "remoteThemeName-community.remote") is not None)
        self.assertTrue(self.find_item("themeCatalog-community.boreal").isVisible())
        self.click("remoteThemeIndexCheck")
        privacy.private = True
        privacy.changed.emit()
        QTest.qWait(100)
        self.assertEqual(catalog.status, "idle")
        self.assertFalse(self.find_item("remoteThemeIndexCheck").isVisible())
        self.assertEqual(catalog.checks, 2)
        privacy.private = False
        privacy.changed.emit()
        QTest.qWait(60)
        self.click("themeCatalogToggle")
        self.click("remoteThemeIndexCheck")
        self.click("themeCatalogToggle")
        self.assertEqual(catalog.status, "idle")
        self.assertEqual(catalog.checks, 3)

    def test_remote_theme_selected_hash_bound_preview_install_and_stale_guard(self):
        class Catalog(QObject):
            changed = Signal()
            status, token, pack_status, selected, code = "idle", "", "idle", "", ""
            requests = []
            state = Property(str, lambda self: self.status, notify=changed)
            generation = Property(str, lambda self: self.token, notify=changed)
            sourceHost = Property(str, lambda self: "catalog.example.invalid", constant=True)
            errorKind = Property(str, lambda self: "", notify=changed)
            entries = Property("QVariantList", lambda self: ([{"id":"community.remote", "name":"Remote example"}]
                + [{"id":f"community.other-{i}", "name":f"Other {i}"} for i in range(6)]) if self.status == "ready" else [], notify=changed)
            packState = Property(str, lambda self: self.pack_status, notify=changed)
            packError = Property(str, lambda self: "hash" if self.pack_status == "error" else "", notify=changed)
            packId = Property(str, lambda self: self.selected, notify=changed)
            packCode = Property(str, lambda self: self.code, notify=changed)
            @Slot()
            def check(self):
                self.status, self.token = "checking", ""
                self.pack_status, self.selected, self.code = "idle", "", ""
                self.changed.emit()
            @Slot(str, str)
            def fetch(self, theme_id, token):
                self.requests.append((theme_id, token))
                self.pack_status, self.selected, self.code = "checking", theme_id, ""
                self.changed.emit()
            @Slot()
            def discardPack(self):
                self.pack_status, self.selected, self.code = "idle", "", ""
                self.changed.emit()
            @Slot()
            def clear(self):
                self.status, self.token = "idle", ""
                self.discardPack()
        class Privacy(QObject):
            changed = Signal()
            private = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: False, constant=True)
        catalog, privacy = Catalog(), Privacy()
        self.engine.rootContext().setContextProperty("prizmaRemoteThemeCatalog", catalog)
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.window.setProperty("themePackStore", "[]")
        self.window.setProperty("settingsSection", 0)
        self.window.setProperty("mode", "appearance")
        QTest.qWait(350)
        before = self.window.property("custom")
        self.click("themeCatalogToggle")
        self.click("remoteThemeIndexCheck")
        catalog.status, catalog.token = "ready", "1"
        catalog.changed.emit()
        QTest.qWait(100)
        self.click("remoteThemeNext")
        self.assertTrue(self.find_item("remoteThemeFetch-community.other-5").isVisible())
        self.assertFalse(self.find_item("remoteThemeNext").isEnabled())
        self.click("remoteThemePrevious")
        self.assertTrue(self.find_item("remoteThemeFetch-community.remote").isVisible())
        self.assertEqual(catalog.requests, [])
        self.click("remoteThemeFetch-community.remote")
        self.assertEqual(catalog.requests, [("community.remote", "1")])
        self.assertFalse(self.find_item("communityThemeInstall").isEnabled())
        # Digest-verified bytes from backend still require existing strict JS validator.
        catalog.pack_status, catalog.code = "ready", '{"theme":{"id":"community.remote","name":"Remote example"},"code":"forbidden"}'
        catalog.changed.emit()
        QTest.qWait(100)
        self.assertFalse(self.find_item("communityThemeInstall").isEnabled())
        self.click("remoteThemeFetch-community.remote")
        sample = json.loads((Path(__file__).resolve().parents[1] / "examples/themes/boreal.prizmatheme").read_text())
        sample["theme"]["id"], sample["theme"]["name"] = "community.remote", "Remote example"
        catalog.pack_status, catalog.code = "ready", json.dumps(sample)
        catalog.changed.emit()
        QTest.qWait(200)
        self.assertTrue(self.find_item("communityThemeCompareCandidate").isVisible())
        self.assertTrue(self.find_item("communityThemeInstall").isEnabled())
        self.assertTrue(self.find_item("communityCatalogSelection").property("activeFocus"))
        self.assertEqual(json.loads(self.window.property("themePackStore")), [])
        self.assertEqual(self.window.property("custom"), before)
        self.capture("remote-theme-candidate")
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(json.loads(self.window.property("themePackStore")), [])
        # Refresh invalidates a previously valid candidate immediately.
        self.click("remoteThemeIndexCheck")
        self.assertFalse(self.find_item("communityThemeInstall").isEnabled())
        catalog.status, catalog.token = "ready", "2"
        catalog.changed.emit()
        QTest.qWait(100)
        self.click("remoteThemeFetch-community.remote")
        self.assertEqual(catalog.requests[-1], ("community.remote", "2"))
        privacy.private = True
        privacy.changed.emit()
        QTest.qWait(100)
        self.assertEqual(catalog.pack_status, "idle")
        self.assertFalse(self.find_item("communityThemeInstall").isEnabled())
        # A late synthetic response cannot resurrect the blocked preview.
        catalog.pack_status, catalog.selected, catalog.code = "ready", "community.remote", json.dumps(sample)
        catalog.changed.emit()
        QTest.qWait(60)
        self.assertFalse(self.find_item("communityThemeInstall").isEnabled())
        privacy.private = False
        privacy.changed.emit()
        QTest.qWait(60)
        self.click("themeCatalogToggle")
        self.click("remoteThemeIndexCheck")
        catalog.status, catalog.token = "ready", "3"
        catalog.changed.emit()
        QTest.qWait(60)
        self.click("remoteThemeFetch-community.remote")
        catalog.pack_status, catalog.code = "ready", json.dumps(sample)
        catalog.changed.emit()
        QTest.qWait(120)
        self.click("communityThemeInstall")
        self.assertEqual(json.loads(self.window.property("themePackStore")), [sample])
        self.assertEqual(self.window.property("custom"), before)
        self.assertEqual(catalog.pack_status, "idle")

    def test_local_theme_catalog_previews_before_install_and_never_applies_automatically(self):
        class Privacy(QObject):
            changed = Signal()
            private = False
            presenting = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: self.presenting, notify=changed)
        privacy, clips = Privacy(), ClipsBoundary()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.engine.rootContext().setContextProperty("prizmaClips", clips)
        self.window.setProperty("themePackStore", "[]")
        self.window.setProperty("settingsSection", 0)
        self.window.setProperty("mode", "appearance")
        QTest.qWait(350)
        appearance = self.window.property("custom")
        profile = self.window.property("activeProfile")
        self.find_item("communityThemeCode").setProperty("text", "unfinished manual draft")
        self.click("themeCatalogToggle")
        self.assertTrue(self.find_item("themeCatalogGrid").isVisible())
        for theme_id in ("community.boreal", "community.copper-dusk", "community.violet-night"):
            self.assertTrue(self.find_item("themeCatalog-" + theme_id).isVisible())
        self.capture("theme-catalog")
        self.click("themeCatalog-community.copper-dusk")
        self.assertEqual(json.loads(self.window.property("themePackStore")), [])
        self.assertEqual(self.window.property("custom"), appearance)
        self.assertEqual(self.window.property("activeProfile"), profile)
        self.assertFalse(self.find_item("communityThemeCode").isVisible())
        self.assertFalse(self.find_item("communityThemeManifest").isVisible())
        self.assertIn("Copper Dusk", self.find_item("communityCatalogSelection").property("text"))
        self.assertEqual(clips.calls, [])
        self.assertTrue(self.find_item("communityThemeInstall").isEnabled())
        self.capture("theme-catalog-clean-compare")
        self.click("communityThemeInspect")
        self.assertTrue(self.find_item("communityThemeManifest").isVisible())
        code = self.find_item("communityThemeManifest").property("text")
        self.assertTrue(self.find_item("communityThemeManifest").property("readOnly"))
        self.click("communityThemeCopy")
        self.assertEqual(clips.calls, [("copy", code)])
        self.click("communityThemeInspect")
        self.assertFalse(self.find_item("communityThemeManifest").isVisible())
        candidate = json.loads(code.removeprefix("Prizma/2 "))
        self.assertEqual(candidate["theme"]["id"], "community.copper-dusk")
        self.assertEqual(candidate["author"], "Example author")
        self.assertEqual(candidate["license"], "MIT")
        self.assertFalse(self.find_item("communityThemeCompareCandidate").property("ring"))
        self.assertTrue(self.find_item("communityThemeCompareCurrent").isVisible())
        self.assertTrue(self.find_item("communityThemeInstall").isEnabled())
        self.capture("theme-catalog-compare")
        self.click("communityThemeInstall")
        stored = json.loads(self.window.property("themePackStore"))
        self.assertEqual(stored, [candidate])
        self.assertEqual(self.window.property("custom"), appearance, "install does not wear a theme")
        self.assertEqual(self.window.property("activeProfile"), profile)
        self.click("themeCatalogToggle")
        self.click("themeCatalog-community.copper-dusk")
        self.assertFalse(self.find_item("communityThemeInstall").isEnabled(), "duplicate remains noninstallable")
        self.click("communityThemeManual")
        self.assertTrue(self.find_item("communityThemeCode").isVisible())
        self.assertFalse(self.find_item("communityThemeInstall").isEnabled())
        self.assertEqual(self.find_item("communityThemeCode").property("text"), "unfinished manual draft")
        self.click("themeCatalogToggle")
        self.click("themeCatalog-community.violet-night")
        self.assertTrue(self.find_item("communityThemeCompareCandidate").property("ring"))
        self.assertTrue(self.find_item("communityThemeCompareCandidate").property("cut"))
        self.assertEqual(json.loads(self.window.property("themePackStore")), stored)
        privacy.private = True
        privacy.changed.emit()
        QTest.qWait(100)
        self.assertFalse(self.find_item("themeCatalogToggle").isVisible())
        self.assertFalse(self.find_item("communityThemeInstall").isEnabled())
        self.assertFalse(self.find_item("communityThemeManifest").isVisible())
        self.assertEqual(json.loads(self.window.property("themePackStore")), stored)
        privacy.private = False
        privacy.changed.emit()
        QTest.qWait(100)
        self.click("themeCatalogToggle")
        privacy.presenting = True
        privacy.changed.emit()
        QTest.qWait(100)
        self.assertFalse(self.find_item("themeCatalogGrid").isVisible())
        privacy.presenting = False
        privacy.changed.emit()
        QTest.qWait(100)
        self.click("remove-community.copper-dusk")
        self.assertEqual(json.loads(self.window.property("themePackStore")), [])
        self.assertEqual(self.window.property("custom"), appearance)

    def test_community_pack_builder_creates_preview_before_install(self):
        self.window.setProperty("themePackStore", "[]")
        self.window.setProperty("mode", "appearance")
        QTest.qWait(350)
        self.click("theme-hale")
        self.click("communityThemeCreate")
        for field, value in (("Name", "Golden Night"), ("Slug", "golden-night"), ("Author", "Example"), ("License", "MIT"), ("About", "Amber graphite")):
            self.find_item("communityDraft" + field).setProperty("text", value)
        QTest.qWait(100)
        self.assertTrue(self.find_item("communityDraftPreview").isEnabled())
        self.click("communityDraftPreview")
        self.assertEqual(json.loads(self.window.property("themePackStore")), [])
        self.assertTrue(self.find_item("communityThemeInstall").isEnabled())
        self.click("communityThemeInstall")
        self.assertEqual(json.loads(self.window.property("themePackStore"))[0]["theme"]["id"], "community.golden-night")

    def test_community_pack_install_is_explicit_and_reversible(self):
        self.window.setProperty("themePackStore", "[]")
        self.window.setProperty("mode", "appearance")
        QTest.qWait(400)
        builtins = self.window.property("builtInThemes").toVariant()
        theme = dict(next(row for row in builtins if row["id"] == "hale"), id="community.sunset", name="Sunset", about="Amber surfaces")
        code = "Prizma/2 " + json.dumps(dict(format="prizma-theme", version=1, author="Test", license="MIT", theme=theme))
        previous = self.window.property("custom")
        self.find_item("communityThemeCode").setProperty("text", code)
        QTest.qWait(100)
        self.assertTrue(self.find_item("communityThemeInstall").isEnabled())
        current = self.find_item("communityThemeCompareCurrent")
        candidate = self.find_item("communityThemeCompareCandidate")
        self.assertTrue(current.isVisible() and candidate.isVisible())
        self.assertEqual(candidate.property("previewPrefix"), "themeImportCandidate")
        self.assertEqual(candidate.property("ring"), True)
        self.assertEqual(self.window.property("custom"), previous, "side-by-side preview must not apply either theme")
        self.click("communityThemeCode")
        self.capture("community-theme-preview")
        self.click("communityThemeInstall")
        self.assertEqual(self.window.property("custom"), previous)
        self.assertEqual(len(json.loads(self.window.property("themePackStore"))), 1)
        self.find_item("communityThemeCode").setProperty("text", code)
        QTest.qWait(80)
        self.assertFalse(self.find_item("communityThemeInstall").isEnabled())
        self.click("theme-community.sunset")
        self.assertEqual(json.loads(self.window.property("custom"))["theme"], "community.sunset")
        self.window.setProperty("mode", "controls")
        QTest.qWait(400)
        self.assertTrue(self.find_item("volumeSlider").property("dialStyle"))
        self.window.setProperty("mode", "appearance")
        QTest.qWait(400)
        self.click("remove-community.sunset")
        self.assertEqual(json.loads(self.window.property("themePackStore")), [])
        self.assertNotEqual(json.loads(self.window.property("custom")).get("theme"), "community.sunset")

    def test_quick_controls_center_icon_or_caption_group(self):
        for theme in ("klasik", "hale", "gece"):
            self.window.setProperty("custom", json.dumps({"theme": theme}))
            self.window.setProperty("mode", "controls")
            QTest.qWait(400)
            button = self.find_item("openMixer")
            content = button.property("contentItem")
            def descendants(item):
                for child in item.childItems():
                    yield child
                    yield from descendants(child)
            children = list(descendants(content))
            glyph = next(child for child in children if child.property("name") == "sliders")
            caption = next(child for child in children if child.property("text") == "Ses")
            point = glyph.mapToItem(button, QPointF(glyph.width() / 2, glyph.height() / 2))
            self.assertAlmostEqual(point.x(), button.width() / 2, delta=1)
            if caption.isVisible():
                top = glyph.mapToItem(button, QPointF(0, 0)).y()
                bottom = caption.mapToItem(button, QPointF(0, caption.height())).y()
                self.assertAlmostEqual((top + bottom) / 2, button.height() / 2, delta=1)
            else:
                self.assertAlmostEqual(point.y(), button.height() / 2, delta=1)

    def test_refract_controls_use_two_top_dials_and_full_width_device_rows(self):
        class RadioSession(SessionBoundary):
            changed = Signal()
            devices = Property("QVariantMap", lambda self: {"brightness": 70, "wifiReady": True,
                "wifiOn": True, "bluetoothReady": True, "bluetoothOn": False}, notify=changed)
            def __init__(self):
                super().__init__()
                self.radio_requests = []
            @Slot(str)
            def toggleDevice(self, name):
                self.radio_requests.append(name)

        session = RadioSession()
        self.engine.rootContext().setContextProperty("prizmaSession", session)
        self.window.setProperty("layoutProfile", "refract")
        self.window.setProperty("custom", '{"theme":"klasik"}')
        self.window.setProperty("reducedMotion", True)
        self.window.setWidth(1280)
        self.window.setProperty("mode", "controls")
        QTest.qWait(200)
        volume = self.find_item("volumeSlider")
        brightness = self.find_item("brightnessSlider")
        wifi = self.find_item("wifiToggle")
        bluetooth = self.find_item("bluetoothToggle")
        def at(item):
            return item.mapToScene(QPointF())
        self.assertTrue(volume.property("dialStyle"))
        self.assertTrue(brightness.property("dialStyle"))
        self.assertLess(at(volume).x(), at(brightness).x())
        self.assertAlmostEqual(at(volume).y(), at(brightness).y(), delta=2)
        self.assertLess(at(volume).y() + volume.height(), at(wifi).y())
        self.assertLess(at(wifi).y() + wifi.height(), at(bluetooth).y())
        self.assertGreater(wifi.width(), volume.width() * 1.8)
        self.assertAlmostEqual(wifi.width(), bluetooth.width(), delta=2)
        self.click("wifiToggle")
        self.click("bluetoothToggle")
        self.assertEqual(session.radio_requests, ["wifi", "bluetooth"])
        volume.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Right)
        self.assertEqual(session.volume_requests[-1], 64)
        self.capture("refract-controls-reference")
        self.window.customize("controlsLevelStyle", "bars")
        QTest.qWait(200)
        self.assertFalse(volume.property("dialStyle"))
        self.assertTrue(volume.property("horizontalBar"))
        self.assertGreater(at(brightness).y(), at(volume).y())
        self.capture("refract-controls-bars-reference")
        self.window.setProperty("layoutProfile", "default")
        self.window.setProperty("custom", '{"theme":"klasik"}')
        QTest.qWait(120)
        self.assertFalse(volume.property("dialStyle"))
        self.assertGreater(volume.height(), volume.width(), "classic still uses vertical level controls")

    def test_refract_short_top_controls_scroll_to_last_action_and_back(self):
        self.window.setProperty("layoutProfile", "refract")
        self.window.setProperty("custom", '{"theme":"klasik"}')
        self.window.setProperty("reducedMotion", True)
        self.window.setWidth(560)
        self.window.setHeight(455)
        self.window.setProperty("mode", "controls")
        self.window.requestActivate()
        QTest.qWait(180)
        popover = self.find_item("popoverSurface")
        scroll = self.find_item("cloneControlsScroll")
        settings = self.find_item("systemSettingsControl")
        volume = self.find_item("volumeSlider")
        clip_bottom = popover.mapToScene(QPointF(0, popover.height())).y()
        self.assertGreater(settings.mapToScene(QPointF(0, settings.height())).y(), clip_bottom,
                           "short screen must exercise the formerly clipped action")
        self.assertTrue(scroll.isVisible(), "top-notch Refract controls must scroll rather than clip")
        self.assertGreater(scroll.property("contentHeight"), scroll.height())
        settings.forceActiveFocus()
        QTest.qWait(100)
        self.assertTrue(settings.hasActiveFocus())
        self.assertGreater(scroll.property("contentY"), 0)
        self.assertLessEqual(settings.mapToScene(QPointF(0, settings.height())).y(), clip_bottom + 1)
        # Keyboard focus should return to the first row, not a hidden dial.
        volume.forceActiveFocus()
        QTest.qWait(100)
        self.assertTrue(volume.hasActiveFocus())
        self.assertAlmostEqual(scroll.property("contentY"), 0, delta=2)
        QTest.keyClick(self.window, Qt.Key_Right)
        self.assertEqual(self.session.volume_requests[-1], 64)
        settings.forceActiveFocus()
        QTest.qWait(100)
        self.click("systemSettingsControl")
        self.assertIn("systemsettings.desktop", self.desktop.launched)

    def test_hale_theme_uses_ring_levels_without_changing_controls(self):
        self.window.setProperty("mode", "appearance")
        QTest.qWait(400)
        self.click("theme-hale")
        self.window.setProperty("mode", "controls")
        QTest.qWait(500)
        volume = self.find_item("volumeSlider")
        self.assertTrue(volume.property("dialStyle"))
        dial = volume.findChild(QObject, "levelRing")
        self.assertTrue(dial.isVisible())
        self.assertAlmostEqual(dial.property("share"), 0.63)
        self.assertEqual(volume.property("value"), 63)
        brightness_slider = self.find_item("brightnessSlider")
        brightness = brightness_slider.findChild(QObject, "levelRing")
        self.assertFalse(brightness.property("available"))
        self.assertEqual(brightness.findChild(QObject, "levelRingReading").property("text"), "—")
        self.capture("hale-controls")
        click = volume.mapToScene(QPointF(volume.width() * .75, volume.height() - 12)).toPoint()
        QTest.mouseClick(self.window, Qt.LeftButton, Qt.NoModifier, click)
        QTest.qWait(150)
        self.assertTrue(self.session.volume_requests)
        self.assertAlmostEqual(self.session.volume_requests[-1], 78, delta=3)

        self.window.setProperty("custom", '{"theme":"gece"}')
        QTest.qWait(300)
        self.assertFalse(volume.property("dialStyle"))
        self.assertGreater(volume.width(), 4 * volume.height())

    def test_controls_layout_override_is_local_reversible_and_keeps_device_writes(self):
        class ControlSession(SessionBoundary):
            changed = Signal()
            profile = "power-saver"
            devices = Property("QVariantMap", lambda self: {"brightness": 45, "powerProfile": self.profile,
                               "powerProfiles": ["power-saver", "balanced", "performance"]}, notify=changed)
            def __init__(self):
                super().__init__()
                self.brightness_requests = []
                self.power_requests = []
            @Slot(int)
            def setBrightness(self, value):
                self.brightness_requests.append(value)
            @Slot(str)
            def setPowerProfile(self, profile):
                self.profile = profile
                self.power_requests.append(profile)
                self.changed.emit()

        session = ControlSession()
        self.engine.rootContext().setContextProperty("prizmaSession", session)
        self.wear_design("inci")
        before = self.window.property("paneSizes").toVariant()
        self.click("settingsSection1")
        self.click("controls-style-rings")
        self.assertEqual(self.look("theme"), "inci")
        self.assertEqual(self.look("controlsLevelStyle"), "rings")
        self.assertNotIn("controlsLevelStyle", self.window.currentLook("").toVariant()["look"])
        self.assertEqual(self.window.property("paneSizes").toVariant()["dashboard"], before["dashboard"])
        self.assertEqual(self.window.property("paneSizes").toVariant()["search"], before["search"])
        self.window.setProperty("mode", "controls")
        QTest.qWait(450)
        volume = self.find_item("volumeSlider")
        brightness = self.find_item("brightnessSlider")
        self.assertTrue(volume.property("dialStyle"))
        self.assertTrue(brightness.property("dialStyle"))
        self.assertEqual(session.volume_requests, [])
        self.assertEqual(session.brightness_requests, [])
        self.assertEqual(session.power_requests, [])
        self.capture("controls-local-rings-light")
        volume.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Right)
        QTest.qWait(100)
        self.assertEqual(session.volume_requests[-1], 64)
        brightness.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Right)
        QTest.qWait(100)
        self.assertEqual(session.brightness_requests[-1], 46)
        self.click("powerProfile-balanced")
        self.assertEqual(session.power_requests, ["balanced"])
        self.wear_design("hale")
        self.assertEqual(self.look("controlsLevelStyle"), "rings")
        self.click("settingsSection1")
        self.click("controls-style-bars")
        self.window.setProperty("mode", "controls")
        QTest.qWait(350)
        volume = self.find_item("volumeSlider")
        self.assertFalse(volume.property("dialStyle"))
        self.assertGreater(volume.height(), volume.width())
        self.assertEqual(volume.property("fillTone"), QColor("#ffcf70"))
        self.capture("controls-local-bars-hale")
        self.window.setProperty("mode", "appearance")
        QTest.qWait(300)
        self.click("settingsSection1")
        self.click("controls-style-theme")
        self.assertEqual(self.look("controlsLevelStyle"), "theme", "layout-controlled values preserve explicit selection")
        self.window.setProperty("mode", "controls")
        QTest.qWait(350)
        self.assertTrue(self.find_item("volumeSlider").property("dialStyle"))
        self.window.customize("controlsLevelStyle", "invalid")
        self.assertTrue(self.find_item("volumeSlider").property("dialStyle"))

    def test_dashboard_tasks_and_activity_status_follow_panel_language(self):
        previous = self.window.property("language")
        try:
            self.window.setProperty("mode", "dashboard")
            QTest.qWait(400)
            dashboard = self.window.findChild(QObject, "homeDashboard")
            self.window.setProperty("language", "en")
            QTest.qWait(100)
            self.assertEqual(self.window.findChild(QObject, "homeSections").property("model")[1], "Tasks")
            # Emulate only the informational state of a pending synthetic
            # response, not a request or real GitHub identity.
            dashboard.setProperty("section", 4)
            dashboard.setProperty("githubStatus", "loading")
            QTest.qWait(100)
            self.assertEqual(dashboard.findChild(QObject, "homeEmptyStatus").property("text"), "Loading…")
            self.window.setProperty("language", "tr")
            QTest.qWait(100)
            self.assertEqual(self.window.findChild(QObject, "homeSections").property("model")[1], "Görevler")
            status = dashboard.findChild(QObject, "homeEmptyStatus")
            self.assertTrue(status.property("visible"))
            self.assertEqual(status.property("text"), "Yükleniyor…")
            dashboard.setProperty("githubStatus", "error")
            QTest.qWait(100)
            self.assertEqual(status.property("text"), "GitHub etkinliği alınamadı")
            self.window.setProperty("language", "en")
            QTest.qWait(100)
            self.assertEqual(status.property("text"), "Could not load GitHub activity")
            dashboard.setProperty("githubStatus", "")
        finally:
            self.window.setProperty("language", previous)

    def test_glass_pages_use_horizontal_levels_and_inline_apps(self):
        previous = self.window.property("custom")
        self.window.setProperty("custom", '{"theme":"gece"}')
        self.window.setProperty("mode", "controls")
        QTest.qWait(450)
        volume = self.find_item("volumeSlider")
        self.assertGreater(volume.width(), 4 * volume.height())
        self.assertFalse(self.window.findChild(QObject, "islandTabs").isVisible())
        self.click("controlsTabs")
        QTest.qWait(300)
        self.assertTrue(self.window.findChild(QObject, "islandTabs").isVisible())
        self.window.setProperty("mode", "search")
        QTest.qWait(400)
        app = self.find_item("launcherGridApp")
        self.assertTrue(app.isVisible())
        self.assertLess(app.width(), self.find_item("commandQuery").width() / 4)
        self.window.setProperty("mode", "dashboard")
        QTest.qWait(400)
        self.assertFalse(self.window.findChild(QObject, "islandTabs").isVisible())

        self.window.setProperty("custom", previous)

    def test_temporary_stash_dashboard_controls_respect_privacy(self):
        from PySide6.QtCore import QBuffer, QByteArray, QIODevice
        fixture = QPixmap(32, 20)
        fixture.fill(QColor("#71a7dd"))
        encoded = QByteArray()
        buffer = QBuffer(encoded)
        buffer.open(QIODevice.WriteOnly)
        fixture.save(buffer, "PNG")
        image_uri = "data:image/png;base64," + bytes(encoded.toBase64()).decode("ascii")

        class Stash(QObject):
            stashChanged = Signal()
            stashPreviewChanged = Signal()
            clipboardPrivacyChanged = Signal()
            rows = [{"id": "one", "name": "fixture.png", "kept": False, "available": True}]
            calls = []
            private = False
            pdfSupported = False
            preview = {}
            stashPreview = Property("QVariantMap", lambda self: self.preview, notify=stashPreviewChanged)
            stashPreviewBusy = Property(bool, lambda self: False, notify=stashPreviewChanged)
            stashAvailable = Property(bool, lambda self: not self.private, notify=clipboardPrivacyChanged)
            stashEntries = Property("QVariantList", lambda self: [] if self.private else self.rows, notify=stashChanged)
            presentationMode = Property(bool, lambda self: False, constant=True)

            @Slot(str, result="QVariantMap")
            def stashMetadata(self, id):
                self.calls.append(("metadata", id))
                if id == "pdf":
                    return {"id": id, "name": "fixture.pdf", "bytes": 2048, "suffix": "PDF", "modified": 1000,
                            "previewEligible": self.pdfSupported, "pdfAvailable": self.pdfSupported}
                return {"id": id, "name": "fixture.png", "bytes": 1024, "suffix": "PNG", "modified": 1000, "previewEligible": True}

            @Slot(str, result=bool)
            def requestStashPreview(self, id):
                self.calls.append(("preview", id))
                self.preview = {"id": id, "state": "ready", "image": image_uri}
                if id == "pdf":
                    self.preview.update(kind="pdf", pageCount=2)
                self.stashPreviewChanged.emit()
                return True

            @Slot()
            def clearStashPreview(self):
                self.preview = {}
                self.stashPreviewChanged.emit()

            @Slot(str, bool, result=bool)
            def keepStashEntry(self, id, keep):
                self.calls.append(("keep", id, keep))
                self.rows = [dict(row, kept=keep) if row["id"] == id else row for row in self.rows]
                self.stashChanged.emit()
                return True

            @Slot(str, result=bool)
            def copyStashEntry(self, id):
                self.calls.append(("copy", id))
                return True

            @Slot(str)
            def removeStashEntry(self, id):
                self.rows = [row for row in self.rows if row["id"] != id]
                self.stashChanged.emit()

            @Slot()
            def clearStash(self):
                self.rows = []
                self.stashChanged.emit()

        stash = Stash()
        self.engine.rootContext().setContextProperty("notchTools", stash)
        self.window.setProperty("mode", "dashboard")
        QTest.qWait(400)
        def press(name):
            item = self.window.findChild(QObject, name)
            if item is None:
                list_item = self.window.findChild(QObject, "stashList").property("currentItem")
                item = list_item.findChild(QObject, name)
            self.assertIsNotNone(item, name)
            self.assertTrue(item.isVisible() and item.isEnabled(), name)
            pos = item.mapToScene(QPointF(item.width() / 2, item.height() / 2))
            QTest.mouseClick(self.window, Qt.LeftButton, Qt.NoModifier, QPoint(round(pos.x()), round(pos.y())))
            QTest.qWait(120)

        press("dashboardStash")
        self.assertEqual(self.window.property("mode"), "stash")
        QTest.qWait(400)
        self.assertEqual(self.window.findChild(QObject, "stashList").property("count"), 1)
        self.capture("temporary-stash")
        press("stashKeep0")
        self.assertEqual(stash.calls[-1], ("keep", "one", True))
        press("stashCopy0")
        self.assertEqual(stash.calls[-1], ("copy", "one"))
        press("stashDetails0")
        self.assertEqual(stash.calls[-1], ("metadata", "one"))
        self.assertFalse(any(action[0] == "preview" for action in stash.calls))
        self.assertEqual(self.window.findChild(QObject, "stashMetadataName").property("text"), "fixture.png")
        self.assertIn("KB", self.window.findChild(QObject, "stashMetadataSize").property("text"))
        press("stashPreviewRequest")
        self.assertEqual(stash.calls[-1], ("preview", "one"))
        image = self.window.findChild(QObject, "stashPreviewImage")
        self.assertTrue(image.isVisible())
        self.assertTrue(image.property("source").toString().startswith("data:image/png;base64,"))
        QTest.qWait(380)
        surface = self.window.findChild(QObject, "popoverSurface")
        footer = self.window.findChild(QObject, "stashDetailsCopy")
        end = footer.mapToItem(surface, QPointF(footer.width(), footer.height()))
        self.assertTrue(footer.isVisible() and footer.isEnabled())
        self.assertLessEqual(end.y(), surface.height() - 2, "preview/copy footer must not be clipped")
        self.capture("temporary-stash-preview")
        stash.preview = {"id": "one", "state": "changed"}
        stash.stashPreviewChanged.emit()
        QTest.qWait(120)
        self.assertFalse(image.isVisible())
        self.assertEqual(image.property("source").toString(), "")
        self.assertFalse(self.window.findChild(QObject, "stashPreviewRequest").isEnabled())
        self.assertFalse(self.window.findChild(QObject, "stashDetailsCopy").isEnabled())
        self.capture("temporary-stash-source-changed")
        pane = self.window.findChild(QObject, "stashPane")
        press("stashDetailsBack")
        stash.rows = [{"id": "pdf", "name": "fixture.pdf", "kept": False, "available": True}]
        stash.stashChanged.emit()
        QTest.qWait(100)
        self.assertTrue(QMetaObject.invokeMethod(pane, "selectDetails", Q_ARG("QVariant", "pdf")))
        QTest.qWait(250)
        self.assertFalse(self.window.findChild(QObject, "stashPreviewRequest").isEnabled(), "PDF-disabled build must remain metadata-only")
        stash.pdfSupported = True
        self.assertTrue(QMetaObject.invokeMethod(pane, "selectDetails", Q_ARG("QVariant", "pdf")))
        QTest.qWait(100)
        press("stashPreviewRequest")
        QTest.qWait(380)
        self.assertIn("2", self.window.findChild(QObject, "stashMetadataSize").property("text"))
        self.assertTrue(self.window.findChild(QObject, "stashPreviewImage").isVisible())
        original_height = self.window.height()
        self.window.setHeight(320)
        QTest.qWait(380)
        footer = self.window.findChild(QObject, "stashDetailsCopy")
        end = footer.mapToItem(surface, QPointF(footer.width(), footer.height()))
        self.assertTrue(footer.isVisible() and footer.isEnabled())
        self.assertLessEqual(end.y(), surface.height() - 2, "short-screen PDF footer must remain reachable")
        self.window.setHeight(original_height)
        QTest.qWait(380)
        self.capture("temporary-stash-pdf-preview")
        stash.private = True
        stash.clipboardPrivacyChanged.emit()
        QTest.qWait(100)
        self.assertEqual(self.window.findChild(QObject, "stashList").property("count"), 0)
        self.assertEqual(stash.preview, {})
        self.assertEqual(self.window.findChild(QObject, "stashMetadataName").property("text"), "")
        self.assertFalse(self.window.findChild(QObject, "stashPreviewImage").isVisible())
        self.assertFalse(self.window.findChild(QObject, "stashClear").isEnabled())

    def test_stash_batch_selection_is_explicit_and_expires_as_a_package(self):
        class BatchStash(QObject):
            stashChanged = Signal()
            clipboardPrivacyChanged = Signal()
            private = False
            rows = [
                {"id": "one", "name": "fixture-one.txt", "kept": False, "available": True},
                {"id": "two", "name": "fixture-two.png", "kept": False, "available": True},
            ]
            batches = []
            singles = []
            stashAvailable = Property(bool, lambda self: not self.private, notify=clipboardPrivacyChanged)
            stashEntries = Property("QVariantList", lambda self: [] if self.private else self.rows, notify=stashChanged)
            presentationMode = Property(bool, lambda self: False, constant=True)
            @Slot(str, result=bool)
            def copyStashEntry(self, identifier):
                self.singles.append(identifier)
                return True
            @Slot("QStringList", result=bool)
            def copyStashEntries(self, identifiers):
                self.batches.append(list(identifiers))
                return True

        stash = BatchStash()
        self.engine.rootContext().setContextProperty("notchTools", stash)
        self.window.setProperty("mode", "stash")
        QTest.qWait(400)
        pane = self.window.findChild(QObject, "stashPane")
        self.assertIsNotNone(pane)
        def press(name):
            item = self.window.findChild(QObject, name)
            if item is None:
                listing = self.window.findChild(QObject, "stashList")
                item = listing.property("currentItem").findChild(QObject, name)
            self.assertIsNotNone(item, name)
            self.assertTrue(item.isVisible() and item.isEnabled(), name)
            pos = item.mapToScene(QPointF(item.width() / 2, item.height() / 2))
            QTest.mouseClick(self.window, Qt.LeftButton, Qt.NoModifier, QPoint(round(pos.x()), round(pos.y())))
            QTest.qWait(120)
        def selected():
            return pane.property("selectedIds").toVariant()
        press("stashSelectMode")
        self.assertTrue(pane.property("selecting"))
        self.assertEqual(selected(), [])
        self.assertFalse(self.window.findChild(QObject, "stashCopySelected").isEnabled())
        # ListView delegate wrappers can be recycled when the selection
        # layout expands; click the real first row through stable list geometry.
        listing = self.window.findChild(QObject, "stashList")
        QTest.qWait(250)
        spot = listing.mapToScene(QPointF(70, 24))
        QTest.mouseClick(self.window, Qt.LeftButton, Qt.NoModifier, QPoint(round(spot.x()), round(spot.y())))
        QTest.qWait(100)
        self.assertEqual(selected(), ["one"])
        self.assertEqual(stash.singles, [])
        self.assertEqual(stash.batches, [])
        press("stashSelectAll")
        self.assertEqual(selected(), ["one", "two"])
        self.capture("temporary-stash-batch")
        press("stashCopySelected")
        self.assertEqual(stash.batches, [["one", "two"]])
        # Removing or expiring any member clears the complete selection.
        stash.rows = stash.rows[:1]
        stash.stashChanged.emit()
        QTest.qWait(100)
        self.assertEqual(selected(), [])
        self.assertFalse(self.window.findChild(QObject, "stashCopySelected").isEnabled())
        press("stashSelectAll")
        self.assertEqual(selected(), ["one"])
        stash.private = True
        stash.clipboardPrivacyChanged.emit()
        QTest.qWait(100)
        self.assertFalse(pane.property("selecting"))
        self.assertEqual(selected(), [])
        self.assertEqual(stash.batches, [["one", "two"]])

    def test_mail_activity_groups_search_dismiss_and_privacy(self):
        class MailFeed(QObject):
            historyChanged = Signal()
            def __init__(self):
                super().__init__()
                self.opened = []
                self.rows = [
                    {"desktop": True, "id": 101, "source": "Microsoft Outlook", "summary": "Fixture alpha", "at": 200, "actionable": True},
                    {"desktop": True, "id": 102, "source": "Outlook (new)", "summary": "Fixture beta", "at": 180, "actionable": False},
                    {"desktop": True, "id": 103, "source": "Thunderbird", "summary": "Fixture gamma", "at": 190, "actionable": True},
                    {"desktop": True, "id": 104, "source": "Proton VPN", "summary": "Fixture VPN", "at": 210, "actionable": True},
                ]
            history = Property("QVariantList", lambda self: self.rows, notify=historyChanged)
            @Slot(int, result=bool)
            def open(self, identifier):
                self.opened.append(identifier)
                return True

        feed = MailFeed()
        self.engine.rootContext().setContextProperty("prizmaDesktopFeed", feed)
        self.window.setProperty("mode", "mail")
        QTest.qWait(350)
        pane = self.window.findChild(QObject, "mailPane")
        self.assertIsNotNone(pane)
        self.assertEqual(pane.property("mailCount"), 3)
        self.assertEqual(pane.property("groupCount"), 2)
        self.capture("mail-activity-grouped")
        search = self.window.findChild(QObject, "mailSearch")
        search.setProperty("text", "alpha")
        QTest.qWait(120)
        self.assertEqual(pane.property("mailCount"), 1)
        def first_key(pane):
            return pane.property("filtered").toVariant()[0]["key"]
        self.assertTrue(QMetaObject.invokeMethod(pane, "openNotice", Q_ARG("QVariant", first_key(pane))))
        self.assertEqual(feed.opened, [101])
        self.window.setProperty("mode", "mail")
        QTest.qWait(350)
        pane = self.window.findChild(QObject, "mailPane")
        search = self.window.findChild(QObject, "mailSearch")
        search.setProperty("text", "beta")
        QTest.qWait(120)
        self.assertFalse(pane.property("filtered").toVariant()[0]["actionable"])
        self.assertTrue(QMetaObject.invokeMethod(pane, "openNotice", Q_ARG("QVariant", first_key(pane))))
        self.assertEqual(feed.opened, [101])
        self.assertTrue(QMetaObject.invokeMethod(pane, "dismissNotice", Q_ARG("QVariant", first_key(pane))))
        QTest.qWait(100)
        self.assertEqual(pane.property("mailCount"), 0)
        self.assertEqual(len(feed.rows), 4)
        search.setProperty("text", "")
        QTest.qWait(100)
        self.assertEqual(pane.property("mailCount"), 2)
        clear = self.window.findChild(QObject, "mailClear")
        self.assertTrue(clear.isEnabled())
        position = clear.mapToScene(QPointF(clear.width() / 2, clear.height() / 2))
        QTest.mouseClick(self.window, Qt.LeftButton, Qt.NoModifier, QPoint(round(position.x()), round(position.y())))
        QTest.qWait(100)
        self.assertEqual(pane.property("mailCount"), 0)
        self.assertEqual(feed.opened, [101])
        self.assertEqual(len(feed.rows), 4)
        feed.rows.insert(0, {"desktop": True, "id": 101, "source": "Outlook", "summary": "Fixture delta", "at": 300, "actionable": True})
        feed.historyChanged.emit()
        QTest.qWait(100)
        self.assertEqual(pane.property("mailCount"), 1)
        self.window.setProperty("mode", "dashboard")
        QTest.qWait(350)
        dashboard = self.window.findChild(QObject, "homeDashboard")
        self.assertTrue(QMetaObject.invokeMethod(dashboard, "openMail"))
        QTest.qWait(350)
        pane = self.window.findChild(QObject, "mailPane")
        self.assertEqual(pane.property("mailCount"), 1)
        self.capture("mail-activity")
        class Privacy(QObject):
            clipboardPrivacyChanged = Signal()
            private = False
            presentation = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=clipboardPrivacyChanged)
            presentationMode = Property(bool, lambda self: self.presentation, notify=clipboardPrivacyChanged)
            stashAvailable = Property(bool, lambda self: not self.private and not self.presentation, notify=clipboardPrivacyChanged)
        privacy = Privacy()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        search = self.window.findChild(QObject, "mailSearch")
        search.setProperty("text", "delta")
        key = first_key(pane)
        self.window.setProperty("clearedHistoryAt", 0)
        self.window.flash("bell", "Fixture private subject", -1, "#b6b1ff", 4200,
                          {"target":"alert", "id":101, "source":"Outlook", "at":300, "code":"123456"})
        privacy.private = True
        privacy.clipboardPrivacyChanged.emit()
        QTest.qWait(100)
        self.assertTrue(pane.property("blocked"))
        self.assertEqual(pane.property("mailCount"), 0)
        self.assertEqual(search.property("text"), "")
        self.assertIsNone(self.window.property("flashed"))
        self.assertEqual([n["id"] for n in self.window.property("visibleDesktopNotices").toVariant()], [104])
        self.assertFalse(self.window.openDesktopNotice({"id":101,"source":"Outlook","at":300}))
        self.assertTrue(QMetaObject.invokeMethod(pane, "openNotice", Q_ARG("QVariant", key)))
        self.assertEqual(feed.opened, [101])
        privacy.private = False
        privacy.presentation = True
        privacy.clipboardPrivacyChanged.emit()
        QTest.qWait(100)
        self.assertEqual(self.window.property("mode"), "")
    def test_dashboard_plans_and_starts_focus(self):
        planner = PlannerBoundary()
        self.engine.rootContext().setContextProperty("prizmaPlanner", planner)
        self.window.setProperty("mode", "dashboard")
        QTest.qWait(350)
        entry = self.window.findChild(QObject, "homeEntry")
        entry.setProperty("text", "Dentist at 3 pm tomorrow")
        entry.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(planner.rows[0]["time"], "15:00")
        self.assertEqual(planner.rows[0]["title"], "Dentist")
        QMetaObject.invokeMethod(self.window.findChild(QObject, "homeDashboard"), "focusFor", Q_ARG("QVariant", 15))
        self.assertTrue(self.window.property("timerRunning"))

    def _exercise_dashboard_planner_privacy(self, profile, dock_hosted):
        class Planner(PlannerBoundary):
            def __init__(self):
                super().__init__()
                self.work = [{"id":"private-fixture-task", "title":"Synthetic private task", "completed":False}]
                self.writes = []
            tasks = Property("QVariantList", lambda self: self.work, notify=PlannerBoundary.tasksChanged)
            @Slot(str, bool)
            def setCompleted(self, identifier, completed):
                self.writes.append(("complete",identifier,completed))
                self.work = [dict(row,completed=completed) if row["id"] == identifier else row for row in self.work]
                self.tasksChanged.emit()
            @Slot(str, result=bool)
            def addTask(self, title):
                self.writes.append(("task",title))
                return True
            @Slot(str, str, str, str, result=bool)
            def addEvent(self,date,time,title,link):
                self.writes.append(("event",title,time))
                return True

        planner, privacy = Planner(), ScreenPrivacyBoundary()
        planner.plan(30, "Synthetic private event")
        self.engine.rootContext().setContextProperty("prizmaPlanner", planner)
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.window.setProperty("layoutProfile", profile)
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("language", "en")
        dock = None
        popup = None
        if dock_hosted:
            component = QQmlComponent(self.engine, QUrl.fromLocalFile(
                str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
            dock = component.createWithInitialProperties({"island": self.window})
            self.assertIsNotNone(dock,component.errorString())
            dock.setProperty("availableWidth", 1540)
            dock.show()
            QTest.qWait(150)
            popup = dock.findChild(QObject, "dockReadingPopover")

        action = self.engine.evaluate("""(function(root, op, value) {
            function find(item,predicate) {
                if (predicate(item)) return item
                for (const child of item.children) { const result=find(child,predicate); if (result) return result }
                return null
            }
            const home=find(root, item=>item.objectName === "homeDashboard" && item.visible)
            if (!home) return null
            const entry=find(home, item=>item.objectName === "homeEntry")
            const add=find(entry.parent, item=>item!==entry && typeof item.clicked === "function")
            const task=find(home, item=>item.visible && item.text === "Synthetic private task" && typeof item.clicked === "function")
            const event=find(home, item=>item.visible && String(item.text ?? "").includes("Synthetic private event"))
            if (op === "draft") { entry.text=value; return true }
            if (op === "submit") { add.click(); return true }
            if (op === "stale") {
                entry.text="Stale private mutation"
                // Invoke delivery directly, bypassing the button's visual
                // disabled state, to exercise an already queued click.
                add.clicked()
                if (typeof home.completeTask === "function") home.completeTask("private-fixture-task")
                return true
            }
            if (op === "complete") { if (!task) return false; task.click(); return true }
            return {tasks:home.tasks.length, agenda:home.agenda.length, taskVisible:!!task, eventVisible:!!event,
                draft:!!home.draft, text:entry.text, inputEnabled:entry.enabled, addEnabled:add.enabled}
        })""")
        def click_clock():
            clock=dock.findChild(QObject,"dockClock")
            QTest.mouseClick(dock,Qt.LeftButton,Qt.NoModifier,
                clock.mapToScene(QPointF(clock.width()/2,clock.height()/2)).toPoint())
            QTest.qWait(180)
        def open_home():
            if dock_hosted:
                click_clock()
                self.assertTrue(popup.property("visible"))
                self.assertEqual(popup.property("page"),"dashboard")
                return popup.property("contentItem")
            self.window.setProperty("mode","dashboard")
            QTest.qWait(180)
            return self.window.contentItem()
        def perform(root, op="inspect", value=""):
            return action.call([self.engine.newQObject(root),op,value]).toVariant()

        try:
            root=open_home()
            public=perform(root)
            self.assertEqual((public["tasks"],public["agenda"]),(1,1))
            self.assertTrue(public["taskVisible"] and public["eventVisible"])
            self.assertTrue(perform(root,"draft","Dentist at 3 pm tomorrow"))
            self.assertTrue(perform(root)["draft"])
            privacy.private=True
            privacy.changed.emit()
            QTest.qWait(180)
            if dock_hosted and profile == "smooth":
                # The Smooth dock time surface has a stronger privacy policy:
                # it unmounts the entire popup instead of remaining redacted.
                self.assertFalse(popup.property("visible"))
                click_clock()
                self.assertFalse(popup.property("visible"))
            else:
                if dock_hosted:
                    self.assertTrue(popup.property("visible"))
                hidden=perform(root)
                self.assertEqual((hidden["tasks"],hidden["agenda"]),(0,0), "planner projection must match CalendarPane privacy")
                self.assertFalse(hidden["taskVisible"] or hidden["eventVisible"])
                self.assertFalse(hidden["draft"] or hidden["inputEnabled"] or hidden["addEnabled"])
                self.assertEqual(hidden["text"],"")
                self.assertTrue(perform(root,"stale"))
                QTest.qWait(80)
                self.assertEqual(planner.writes,[], "a queued private action cannot reach planner")
                self.assertEqual(perform(root)["text"],"")
            privacy.private=False
            privacy.changed.emit()
            QTest.qWait(160)
            if dock_hosted and profile == "smooth":
                self.assertFalse(popup.property("visible"),"leaving private mode cannot reopen a stale popup")
                root=open_home()
            restored=perform(root)
            self.assertEqual((restored["tasks"],restored["agenda"]),(1,1))
            self.assertTrue(restored["taskVisible"] and restored["eventVisible"])
            self.assertEqual(restored["text"],"")
            self.assertFalse(restored["draft"])
            self.assertTrue(perform(root,"complete"))
            QTest.qWait(80)
            self.assertTrue(perform(root,"draft","Public task"))
            self.assertTrue(perform(root,"submit"))
            self.assertTrue(perform(root,"draft","Dentist at 3 pm tomorrow"))
            self.assertTrue(perform(root,"submit"))
            self.assertEqual(planner.writes,[("complete","private-fixture-task",True),("task","Public task"),("event","Dentist","15:00")])
        finally:
            if dock is not None:
                dock.close()
                dock.deleteLater()

    def test_dashboard_planner_privacy_default(self):
        self._exercise_dashboard_planner_privacy("default", False)

    def test_dashboard_planner_privacy_smooth_notch(self):
        self._exercise_dashboard_planner_privacy("smooth", False)

    def test_dashboard_planner_privacy_refract_dock(self):
        self._exercise_dashboard_planner_privacy("refract", True)

    def test_dashboard_planner_privacy_smooth_dock(self):
        self._exercise_dashboard_planner_privacy("smooth", True)

    def test_local_agent_preview_uses_explicit_appearance_review(self):
        class AgentBoundary(QObject):
            changed = Signal()
            previewRequested = Signal(str)
            todayPreviewRequested = Signal(str)
            active = False
            installed = True
            accepted = []
            supported = Property(bool, lambda self: True, constant=True)
            blocked = Property(bool, lambda self: False, constant=True)
            enabled = Property(bool, lambda self: self.active, notify=changed)
            status = Property(str, lambda self: "ready" if self.active else "disabled", notify=changed)
            command = Property(str, lambda self: "prizma-local-mcp --socket '/fixture/socket'" if self.active and self.installed else "", notify=changed)
            bridgeStatus = Property(str, lambda self: "available" if self.installed else "missing-helper", notify=changed)
            socketPath = Property(str, lambda self: "/fixture/socket" if self.active else "", notify=changed)
            @Slot(result=bool)
            def enable(self):
                self.active = True
                self.changed.emit()
                return True
            @Slot()
            def disable(self):
                self.active = False
                self.changed.emit()
            @Slot(str)
            def acknowledgePreview(self, theme):
                self.accepted.append(theme)
            @Slot(str)
            def acknowledgeTodayPreview(self, side):
                self.accepted.append("today:"+side)
        agent = AgentBoundary()
        self.engine.rootContext().setContextProperty("prizmaAgentControl", agent)
        self.window.setProperty("settingsSection", 3)
        self.window.setProperty("mode", "appearance")
        QTest.qWait(350)
        self.assertFalse(self.find_item("localAgentToggle").property("checked"))
        self.click("localAgentToggle")
        self.assertTrue(agent.active)
        self.assertIn("fixture/socket", self.find_item("localAgentCommand").property("text"))
        agent.installed = False
        agent.changed.emit()
        self.assertEqual(self.find_item("localAgentCommand").property("text"), "/fixture/socket")
        self.assertTrue(self.find_item("localAgentBridgeStatus").property("visible"))
        self.assertIn(self.find_item("localAgentCopy").property("text"), ("Soket yolunu kopyala", "Copy socket path"))
        agent.installed = True
        agent.changed.emit()
        before = self.window.property("custom")
        agent.previewRequested.emit("aksam")  # Busy settings page: refused.
        self.assertEqual(agent.accepted, [])
        self.window.setProperty("mode", "")
        agent.previewRequested.emit("unknown")
        agent.previewRequested.emit("right")
        agent.previewRequested.emit("today")
        self.assertEqual(agent.accepted, [])
        agent.previewRequested.emit("aksam")
        QTest.qWait(350)
        self.assertEqual(agent.accepted, ["aksam"])
        self.assertEqual(self.window.property("mode"), "appearanceIntent")
        self.assertEqual(self.window.property("custom"), before)
        self.click("appearanceIntentCancel")
        self.assertEqual(self.window.property("custom"), before)
        agent.previewRequested.emit("aksam")
        QTest.qWait(350)
        self.click("appearanceIntentApply")
        self.assertEqual(json.loads(self.window.property("custom"))["theme"], "aksam")
        self.click("appearanceIntentUndo")
        self.assertEqual(self.window.property("custom"), before)
        agent.previewRequested.emit("aksam")
        QTest.qWait(350)
        agent.disable()
        self.assertEqual(self.window.property("mode"), "")
        self.assertEqual(self.window.property("custom"), before)
        class PlacementTools(QObject):
            changed = Signal()
            private = False
            presenting = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: self.presenting, notify=changed)
        placement_tools = self.keep = PlacementTools()
        self.engine.rootContext().setContextProperty("notchTools", placement_tools)
        self.window.setProperty("organizerTodaySide", "off")
        agent.enable()
        agent.todayPreviewRequested.emit("off")
        agent.todayPreviewRequested.emit("unknown")
        self.assertEqual(self.window.property("mode"), "")
        agent.todayPreviewRequested.emit("left")
        QTest.qWait(350)
        self.assertEqual(agent.accepted[-1], "today:left")
        self.assertEqual(self.window.property("organizerTodaySide"), "off")
        self.assertEqual(self.window.property("mode"), "appearanceIntent")
        agent.todayPreviewRequested.emit("right")
        self.assertEqual(agent.accepted[-1], "today:left")
        self.click("appearanceIntentCancel")
        self.assertEqual(self.window.property("organizerTodaySide"), "off")
        agent.todayPreviewRequested.emit("right")
        QTest.qWait(350)
        self.click("appearanceIntentApply")
        self.assertEqual(self.window.property("organizerTodaySide"), "right")
        self.click("appearanceIntentUndo")
        self.assertEqual(self.window.property("organizerTodaySide"), "off")
        agent.todayPreviewRequested.emit("left")
        QTest.qWait(350)
        placement_tools.private = True
        placement_tools.changed.emit()
        self.assertEqual(self.window.property("mode"), "")
        self.assertEqual(self.window.property("organizerTodaySide"), "off")
        placement_tools.private = False
        placement_tools.changed.emit()
        agent.todayPreviewRequested.emit("left")
        QTest.qWait(350)
        self.window.setProperty("organizerTodaySide", "right")
        self.assertFalse(self.find_item("appearanceIntentApply").property("enabled"))
        agent.disable()
        self.assertEqual(self.window.property("mode"), "")
        self.assertEqual(self.window.property("organizerTodaySide"), "right")
        self.window.setProperty("organizerTodaySide", "off")

    def test_external_theme_and_today_review_cannot_rearm_after_state_roundtrip(self):
        class Agent(QObject):
            changed=Signal()
            previewRequested=Signal(str)
            todayPreviewRequested=Signal(str)
            enabled=Property(bool,lambda self:True,constant=True)
            blocked=Property(bool,lambda self:False,constant=True)
            accepted=[]
            @Slot(str)
            def acknowledgePreview(self,id): self.accepted.append("theme:"+id)
            @Slot(str)
            def acknowledgeTodayPreview(self,side): self.accepted.append("today:"+side)
        agent,privacy=Agent(),ScreenPrivacyBoundary()
        self.engine.rootContext().setContextProperty("prizmaAgentControl",agent)
        self.engine.rootContext().setContextProperty("notchTools",privacy)
        old={key:self.window.property(key) for key in ("tabIconStyle","organizerTodaySide","custom")}
        try:
            self.window.setProperty("mode","")
            self.window.setProperty("tabIconStyle","line")
            agent.previewRequested.emit("aksam")
            QTest.qWait(300)
            self.assertEqual(agent.accepted,["theme:aksam"])
            self.assertTrue(self.find_item("appearanceIntentApply").isEnabled())
            self.window.setProperty("tabIconStyle","color")
            QTest.qWait(60)
            self.assertFalse(self.find_item("appearanceIntentApply").isEnabled())
            self.window.setProperty("tabIconStyle","line")
            QTest.qWait(60)
            self.assertFalse(self.find_item("appearanceIntentApply").isEnabled(),"external theme draft must remain invalid once its reviewed state changes")
            self.assertFalse(self.window.confirmAppearanceIntent())
            self.assertEqual(self.window.property("custom"),old["custom"])
            self.click("appearanceIntentCancel")
            self.window.setProperty("organizerTodaySide","off")
            agent.todayPreviewRequested.emit("left")
            QTest.qWait(300)
            self.assertEqual(agent.accepted,["theme:aksam","today:left"])
            self.assertTrue(self.find_item("appearanceIntentApply").isEnabled())
            self.window.setProperty("organizerTodaySide","right")
            QTest.qWait(60)
            self.assertFalse(self.find_item("appearanceIntentApply").isEnabled())
            self.window.setProperty("organizerTodaySide","off")
            QTest.qWait(60)
            self.assertFalse(self.find_item("appearanceIntentApply").isEnabled(),"external Today draft must remain invalid after state roundtrip")
            self.assertFalse(self.window.confirmAppearanceIntent())
            self.assertEqual(self.window.property("organizerTodaySide"),"off")
            self.click("appearanceIntentCancel")
            # A fresh request is still permitted and explicit local Apply/Undo works.
            agent.todayPreviewRequested.emit("left")
            QTest.qWait(280)
            self.click("appearanceIntentApply")
            self.assertEqual(self.window.property("organizerTodaySide"),"left")
            self.click("appearanceIntentUndo")
            self.assertEqual(self.window.property("organizerTodaySide"),"off")
        finally:
            self.window.setProperty("mode","")
            for key,val in old.items(): self.window.setProperty(key,val)

    def test_external_dock_clock_only_prepares_explicit_global_review(self):
        class Agent(QObject):
            changed=Signal()
            dockClockPreviewRequested=Signal(str)
            active=False
            accepted=[]
            enabled=Property(bool,lambda self:self.active,notify=changed)
            blocked=Property(bool,lambda self:False,constant=True)
            @Slot(str)
            def acknowledgeDockClockPreview(self,side): self.accepted.append(side)
            def set_enabled(self,value):
                self.active=value
                self.changed.emit()
        agent,privacy,game,approvals=Agent(),ScreenPrivacyBoundary(),GameBoundary(),ApprovalsBoundary()
        for name,value in (("prizmaAgentControl",agent),("notchTools",privacy),("prizmaGame",game),("prizmaApprovals",approvals)):
            self.engine.rootContext().setContextProperty(name,value)
        saved={key:self.window.property(key) for key in ("custom","dockStatus","dockOutputProfileStore","dockHiddenParts")}
        try:
            self.window.setProperty("dockStatus",True)
            self.window.setDockPart("clock",True)
            self.window.customize("dockReadingSide","right")
            self.window.customize("dockGroupOrder","")
            local=json.dumps({"version":1,"entries":[{"name":"synthetic","manufacturer":"","model":"","size":None,"gap":None,"groupOrder":"tray,apps,clock,status"}]})
            self.window.setProperty("dockOutputProfileStore",local)
            before=self.window.property("custom")
            self.window.setProperty("mode","")
            agent.dockClockPreviewRequested.emit("left")
            self.assertEqual(agent.accepted,[])
            agent.set_enabled(True)
            for side in ("right","off","LEFT","/private/path"):
                agent.dockClockPreviewRequested.emit(side)
            self.assertEqual(agent.accepted,[])
            self.window.setProperty("mode","search")
            agent.dockClockPreviewRequested.emit("left")
            self.assertEqual(agent.accepted,[])
            self.window.setProperty("mode","")
            def preview():
                count=len(agent.accepted)
                agent.dockClockPreviewRequested.emit("left")
                QTest.qWait(300)
                self.assertEqual(len(agent.accepted),count+1)
                self.assertEqual(self.window.property("mode"),"appearanceIntent")
                self.assertEqual(self.window.property("custom"),before)
                self.assertEqual(self.window.property("dockOutputProfileStore"),local)
            preview()
            order=self.find_item("intentDockAfter").property("order")
            self.assertEqual(order.toVariant() if isinstance(order,QJSValue) else order,["clock","apps","status","tray"])
            agent.dockClockPreviewRequested.emit("left")
            self.assertEqual(agent.accepted,["left"])
            self.click("appearanceIntentCancel")
            self.assertEqual(self.window.property("custom"),before)
            preview()
            self.capture("external-dock-clock-review")
            self.click("appearanceIntentApply")
            self.assertEqual(json.loads(self.window.property("custom"))["dockGroupOrder"],"clock,apps,status,tray")
            self.assertEqual(self.window.property("dockOutputProfileStore"),local)
            self.click("appearanceIntentUndo")
            self.assertEqual(json.loads(self.window.property("custom")),json.loads(before))
            preview()
            self.window.setProperty("dockOutputProfileStore","")
            QTest.qWait(70)
            self.window.setProperty("dockOutputProfileStore",local)
            QTest.qWait(70)
            self.assertFalse(self.find_item("appearanceIntentApply").isEnabled(),"stale draft cannot rearm")
            self.assertFalse(self.window.confirmAppearanceIntent())
            self.click("appearanceIntentCancel")
            preview()
            plan=self.window.property("appearanceIntentPlan")
            plan=plan.toVariant() if isinstance(plan,QJSValue) else plan
            plan["issuedAt"]=QDateTime.currentMSecsSinceEpoch()-60001
            self.window.setProperty("appearanceIntentPlan",plan)
            self.assertFalse(self.window.confirmAppearanceIntent())
            self.click("appearanceIntentCancel")
            for block in ("private","presentation","game","approval","disable"):
                preview()
                if block=="private":
                    privacy.private=True; privacy.changed.emit()
                elif block=="presentation":
                    privacy.presenting=True; privacy.changed.emit()
                elif block=="game":
                    game.set_manual(True)
                elif block=="approval":
                    approvals.show([{"id":"a","tool":"fixture","detail":"fixture","complete":True}])
                else: agent.set_enabled(False)
                QTest.qWait(100)
                self.assertFalse(self.window.confirmAppearanceIntent())
                self.assertNotEqual(self.window.property("mode"),"appearanceIntent")
                self.assertEqual(self.window.property("custom"),before)
                count=len(agent.accepted)
                agent.dockClockPreviewRequested.emit("left")
                self.assertEqual(len(agent.accepted),count)
                privacy.private=False; privacy.presenting=False; privacy.changed.emit()
                game.set_manual(False); approvals.show([]); agent.set_enabled(True)
                self.window.setProperty("mode","")
            self.assertEqual(self.window.property("dockOutputProfileStore"),local)
        finally:
            self.window.setProperty("mode","")
            agent.set_enabled(False)
            for key,value in saved.items(): self.window.setProperty(key,value)

    def test_local_appearance_intent_requires_review_and_supports_undo(self):
        # Production desktops return every glass option. Keep the older partial
        # fixture for other tests that explicitly verify missing defaults.
        self.desktop.glass_preferences.update(glowStrength=60, blurBehind=1, widgetSpacing=8)
        self.window.setProperty("glassPreferences", dict(self.desktop.glass_preferences))
        self.window.customize("dockGap", 9)
        custom = lambda: json.loads(self.window.property("custom") or "{}")
        original = custom()
        def glass_values():
            glass = self.window.property("glassPreferences")
            return glass.toVariant() if hasattr(glass, "toVariant") else glass
        before_glass = glass_values()
        before_preset = self.window.property("activeProfile")
        before_icons = self.window.property("tabIconStyle")
        self.window.setProperty("mode", "search")
        QTest.qWait(350)
        self.find_item("commandQuery").setProperty("text", "daha sıcak yap")
        QTest.qWait(80)
        self.assertEqual(custom(), original, "typing never changes appearance")
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(350)
        self.assertEqual(self.window.property("mode"), "appearanceIntent")
        self.assertTrue(self.find_item("intentCandidate-aksam").isVisible())
        self.capture("appearance-intent-review")
        self.assertEqual(custom(), original, "preview is read-only")
        self.click("appearanceIntentCancel")
        self.assertEqual(custom(), original)
        self.window.setProperty("mode", "search")
        QTest.qWait(350)
        self.find_item("commandQuery").setProperty("text", "make it feel warmer")
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(350)
        self.click("appearanceIntentApply")
        self.assertEqual(custom()["theme"], "aksam")
        self.assertEqual(custom()["dockGap"], 9)
        self.click("appearanceIntentUndo")
        self.assertEqual(custom(), original)
        self.assertEqual(glass_values(), before_glass)
        self.assertEqual(self.window.property("activeProfile"), before_preset)
        self.assertEqual(self.window.property("tabIconStyle"), before_icons)

    def test_local_dock_clock_intent_preserves_output_overrides_and_requires_review(self):
        class PlacementTools(QObject):
            changed = Signal()
            private = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: False, constant=True)
        tools = self.keep = PlacementTools()
        self.engine.rootContext().setContextProperty("notchTools", tools)
        self.window.setProperty("dockStatus", True)
        self.window.setDockPart("clock", True)
        self.window.customize("dockReadingSide","right")
        self.window.customize("dockGroupOrder","")
        self.window.customize("dockGap",9)
        old = self.window.property("dockOutputProfileStore")
        local = json.dumps({"version":1,"entries":[{"name":"Fixture","manufacturer":"","model":"","size":None,"gap":None,"groupOrder":"tray,apps,clock,status"}]})
        self.window.setProperty("dockOutputProfileStore",local)
        before=json.loads(self.window.property("custom"))
        def request(words, expect=True):
            self.window.setProperty("mode","search")
            self.window.requestActivate()
            QTest.qWait(300)
            self.find_item("commandQuery").setProperty("text",words)
            self.assertEqual(json.loads(self.window.property("custom")),before)
            QTest.keyClick(self.window,Qt.Key_Return)
            QTest.qWait(300)
            self.assertEqual(self.window.property("mode"),"appearanceIntent" if expect else "search")
        try:
            request("Move dock clock right",False)
            request("Saat dock'ta sola")
            first=self.find_item("intentDockBefore").property("order")
            after=self.find_item("intentDockAfter").property("order")
            self.assertEqual(first.toVariant() if isinstance(first,QJSValue) else first,["apps","status","tray","clock"])
            self.assertEqual(after.toVariant() if isinstance(after,QJSValue) else after,["clock","apps","status","tray"])
            self.click("appearanceIntentCancel")
            self.assertEqual(json.loads(self.window.property("custom")),before)
            request("Move dock clock left")
            self.click("appearanceIntentApply")
            changed=json.loads(self.window.property("custom"))
            self.assertEqual(changed,{**before,"dockGroupOrder":"clock,apps,status,tray"})
            self.assertEqual(self.window.property("dockOutputProfileStore"),local)
            self.click("appearanceIntentUndo")
            self.assertEqual(json.loads(self.window.property("custom")),before)
            self.assertEqual(self.window.property("dockOutputProfileStore"),local)
            request("Move dock clock left")
            self.window.setProperty("dockOutputProfileStore","")
            self.assertFalse(self.find_item("appearanceIntentApply").isEnabled(),"output inheritance changed")
            self.click("appearanceIntentCancel")
            self.window.setProperty("dockOutputProfileStore",local)
            request("Dock saatini sola taşı")
            tools.private=True
            tools.changed.emit()
            self.assertNotEqual(self.window.property("mode"),"appearanceIntent")
            self.assertEqual(json.loads(self.window.property("custom")),before)
            tools.private=False
            tools.changed.emit()
            self.window.setDockPart("clock",False)
            request("Move dock clock left",False)
        finally:
            self.window.setDockPart("clock",True)
            self.window.setProperty("dockOutputProfileStore",old)
            self.window.setProperty("mode","")

    def test_local_today_placement_intent_is_preview_only_and_updates_board(self):
        class PlacementTools(QObject):
            changed = Signal()
            private = False
            presenting = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: self.presenting, notify=changed)

        tools = self.keep = PlacementTools()
        self.engine.rootContext().setContextProperty("notchTools", tools)
        previous = self.window.property("organizerTodaySide")
        before = self.window.property("custom")
        layout = self.window.property("organizerLayout")
        original_groups = self.window.property("organizerStore")

        def preview(phrase):
            self.window.setProperty("mode", "search")
            self.window.requestActivate()
            QTest.qWait(300)
            self.find_item("commandQuery").setProperty("text", phrase)
            QTest.keyClick(self.window, Qt.Key_Return)
            QTest.qWait(300)
            self.assertEqual(self.window.property("mode"), "appearanceIntent")

        try:
            self.window.setProperty("organizerTodaySide", "off")
            preview("Günümü sağa ekle")
            self.assertEqual(self.window.property("organizerTodaySide"), "off")
            self.assertEqual(self.find_item("intentTodayBefore").property("side"), "off")
            self.assertEqual(self.find_item("intentTodayAfter").property("side"), "right")
            self.assertIsNone(self.window.findChild(QObject, "desktopOrganizerBoard"))
            self.capture("today-placement-review")
            self.click("appearanceIntentCancel")
            self.assertEqual(self.window.property("organizerTodaySide"), "off")
            preview("add today to the right")
            self.click("appearanceIntentApply")
            self.assertEqual(self.window.property("organizerTodaySide"), "right")
            self.assertIsNone(self.window.findChild(QObject, "desktopOrganizerBoard"))
            self.click("appearanceIntentUndo")
            self.assertEqual(self.window.property("organizerTodaySide"), "off")

            self.assertTrue(self.window.openOrganizerBoard())
            QTest.qWait(150)
            board = self.window.findChild(QObject, "desktopOrganizerBoard")
            self.assertIsNotNone(board)
            board.setWidth(704)
            preview("günümü sola ekle")
            self.click("appearanceIntentApply")
            self.assertEqual(self.window.property("organizerTodaySide"), "left")
            self.assertEqual(board.property("todaySide"), "left")
            self.assertTrue(board.findChild(QObject, "boardTodayRailLeft").property("active"))
            self.click("appearanceIntentCancel")
            preview("günümü kapat")
            self.click("appearanceIntentApply")
            self.assertEqual(self.window.property("organizerTodaySide"), "off")
            self.assertFalse(board.property("todayVisible"))
            self.click("appearanceIntentUndo")
            self.assertEqual(board.property("todaySide"), "left")

            preview("günümü sola ekle")
            self.assertFalse(self.find_item("appearanceIntentApply").isEnabled(), "same position is a no-op")
            self.click("appearanceIntentCancel")
            preview("günümü sağa ekle")
            self.window.setProperty("organizerTodaySide", "off")  # another board change while reviewing
            QTest.qWait(100)
            self.assertFalse(self.find_item("appearanceIntentApply").isEnabled())
            self.assertFalse(self.window.confirmAppearanceIntent())
            self.click("appearanceIntentCancel")
            preview("günümü sağa ekle")
            tools.private = True
            tools.changed.emit()
            QTest.qWait(100)
            self.assertNotEqual(self.window.property("mode"), "appearanceIntent")
            self.assertFalse(self.window.confirmAppearanceIntent())
            self.assertEqual(self.window.property("organizerTodaySide"), "off")
            self.assertFalse(board.isVisible())
            tools.private = False
            tools.presenting = True
            tools.changed.emit()
            self.assertFalse(self.window.beginAppearanceIntent("günümü sağa ekle"))
            self.assertFalse(self.window.confirmAppearanceIntent())
            self.assertEqual(self.window.property("custom"), before)
            self.assertEqual(self.window.property("organizerLayout"), layout)
            self.assertEqual(self.window.property("organizerStore"), original_groups)
        finally:
            board = self.window.findChild(QObject, "desktopOrganizerBoard")
            if board is not None:
                board.close()
            self.window.setProperty("organizerTodaySide", previous)

    def test_local_appearance_intent_rejects_stale_preview(self):
        self.window.setProperty("mode", "search")
        QTest.qWait(350)
        self.find_item("commandQuery").setProperty("text", "make it darker")
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(350)
        self.assertTrue(self.find_item("appearanceIntentApply").isEnabled())
        self.window.customize("pace", 75)
        QTest.qWait(100)
        self.assertFalse(self.find_item("appearanceIntentApply").isEnabled())
        self.assertFalse(self.window.confirmAppearanceIntent())
        self.assertEqual(json.loads(self.window.property("custom"))["pace"], 75)

    def test_search_theme_and_web_commands(self):
        self.window.setProperty("mode", "search")
        QTest.qWait(350)
        query = self.find_item("commandQuery")
        for term, url in (("gh C++", "https://github.com/search?q=C%2B%2B"),
                          ("yt a & b", "https://www.youtube.com/results?search_query=a%20%26%20b")):
            query.setProperty("text", term)
            QTest.qWait(50)
            root = query.parentItem()
            while root and root.property("results") is None:
                root = root.parentItem()
            self.assertEqual(root.property("results").toVariant()[0]["url"], url)
        query.setProperty("text", "tema mor ufuk")
        QTest.qWait(50)
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(json.loads(self.window.property("custom"))["theme"], "morufuk")

    def test_search_answers_sums_and_opens_found_files(self):
        clips, files = ClipsBoundary(), FilesBoundary()
        self.engine.rootContext().setContextProperty("prizmaClips", clips)
        self.engine.rootContext().setContextProperty("prizmaFiles", files)
        self.window.setProperty("mode", "search")
        QTest.qWait(350)
        query = self.find_item("commandQuery")
        query.setProperty("text", "12*8 + %50")
        QTest.qWait(40)
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(clips.calls, [("copy", "144")])
        self.assertEqual(self.window.property("mode"), "")
        QTest.qWait(350)
        self.window.setProperty("mode", "search")
        QTest.qWait(350)
        self.find_item("commandQuery").setProperty("text", "dosya rapor")
        files.rows = [{"path": "/home/x/rapor.pdf", "name": "rapor.pdf", "detail": "~", "icon": "application-pdf", "folder": False}]
        files.resultsChanged.emit()
        QTest.qWait(60)
        self.assertIn("rapor", files.asked)
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(files.opened, [("/home/x/rapor.pdf", False)])

    def test_launcher_file_search_hides_and_cancels_private_results(self):
        class Privacy(QObject):
            changed = Signal()
            private = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: False, constant=True)
        privacy, files = Privacy(), FilesBoundary()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.engine.rootContext().setContextProperty("prizmaFiles", files)
        self.window.setProperty("mode", "search")
        QTest.qWait(350)
        query = self.window.findChild(QObject, "commandQuery")
        query.setProperty("text", "file fixture")
        files.rows = [{"path":"/fixture/private.txt","name":"private.txt","detail":"~","icon":"text","folder":False}]
        files.resultsChanged.emit()
        QTest.qWait(100)
        launcher = query.parentItem()
        while launcher and launcher.property("results") is None:
            launcher = launcher.parentItem()
        self.assertTrue(any(row.get("action") == "found" for row in launcher.property("results").toVariant()))
        privacy.private = True
        privacy.changed.emit()
        QTest.qWait(100)
        self.assertEqual(files.asked[-1], "")
        self.assertEqual(query.property("text"), "")
        query.setProperty("text", "file private")
        files.resultsChanged.emit() # stale backend result must not be projected
        QTest.qWait(100)
        self.assertFalse(any(row.get("action") in ("found","file") for row in launcher.property("results").toVariant()))
        self.assertEqual(files.asked[-1], "")
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(files.opened, [])
        privacy.private = False
        privacy.changed.emit()
        QTest.qWait(100)
        self.assertEqual(query.property("text"), "")
        self.assertEqual(files.asked[-1], "")
        self.window.setProperty("mode", "")
        QTest.qWait(350)
        self.assertEqual(files.asked[-1], "")

    def test_launcher_unit_converter_copies_only_explicit_valid_local_result(self):
        class RateBoundary(QObject):
            changed = Signal()
            rates = Property("QVariantMap", lambda self: {"EUR": 1, "USD": 1.2, "TRY": 50}, notify=changed)
            day = Property(str, lambda self: "fixture date", constant=True)
            requests = 0
            @Slot()
            def need(self):
                self.requests += 1

        clips, files, rates = ClipsBoundary(), FilesBoundary(), RateBoundary()
        self.engine.rootContext().setContextProperty("prizmaClips", clips)
        self.engine.rootContext().setContextProperty("prizmaFiles", files)
        self.engine.rootContext().setContextProperty("prizmaRates", rates)
        files.rows = [{"path": "/fixture/never-open.txt", "name": "Fixture", "folder": False}]
        language = self.window.property("language")
        previous_custom = self.window.property("custom")
        self.window.setProperty("language", "en")
        try:
            self.window.setProperty("mode", "search")
            QTest.qWait(350)
            query = self.window.findChild(QObject, "commandQuery")
            query.forceActiveFocus()
            # The compact page must settle even with the slowest supported motion.
            slow_motion = json.loads(previous_custom)
            slow_motion.update({"motionPreset": "personal", "pace": 25})
            self.window.setProperty("custom", json.dumps(slow_motion))
            query.setProperty("text", "unit 1 MB -> Mbit")
            QTest.qWait(380)
            launcher = query.parentItem()
            while launcher and launcher.property("results") is None:
                launcher = launcher.parentItem()
            self.assertIsNotNone(launcher)
            self.assertTrue(launcher.property("localUnitMode"))
            self.assertTrue(self.window.property("compactUnitConverter"))
            surface = self.window.findChild(QObject, "popoverSurface")
            target_height = surface.property("pageHeight")
            self.assertGreater(target_height, 0)
            self.assertLess(target_height, 230)
            # The content is ready before the geometry morph finishes; wait for
            # the visible surface to reach its actual compact layout, not for an
            # arbitrary number of frames on a possibly slow CI worker.
            for _ in range(80):
                if abs(surface.height() - target_height) < 0.5:
                    break
                QTest.qWait(30)
            self.assertAlmostEqual(surface.height(), target_height, delta=0.5)
            self.assertLess(surface.height(), 230)
            self.window.setProperty("custom", previous_custom)
            results = launcher.property("results").toVariant()
            self.assertEqual(len(results), 1)
            self.assertEqual(results[0]["name"], "8 Mbit")
            self.assertIn("Data size", results[0]["detail"])
            self.assertEqual(rates.requests, 0)
            self.assertTrue(all(not asked for asked in files.asked))
            QTest.keyClick(self.window, Qt.Key_Return)
            self.assertEqual(clips.calls, [("copy", "8")])
            self.assertEqual(self.window.property("mode"), "")
            self.assertFalse(self.window.property("compactUnitConverter"))
            self.window.setProperty("mode", "search")
            QTest.qWait(350)
            query = self.window.findChild(QObject, "commandQuery")
            query.forceActiveFocus()
            query.setProperty("text", "unit 5 USD -> TRY")
            QTest.qWait(100)
            launcher = query.parentItem()
            while launcher and launcher.property("results") is None:
                launcher = launcher.parentItem()
            results = launcher.property("results").toVariant()
            self.assertEqual(len(results), 1)
            self.assertEqual(results[0]["action"], "unit-info")
            self.assertEqual(results[0]["name"], "Unknown unit")
            QTest.keyClick(self.window, Qt.Key_Return)
            self.assertEqual(self.window.property("mode"), "search")
            self.assertEqual(clips.calls, [("copy", "8")])
            self.assertEqual(rates.requests, 0)
            self.assertEqual(files.opened, [])
            query.setProperty("text", "unit 1 mb -> MB")
            QTest.qWait(100)
            self.assertEqual(launcher.property("results").toVariant()[0]["name"], "Ambiguous bit or byte unit")
            self.capture("unit-conversion-ambiguity")
            query.setProperty("text", "unit 5 cm -> in")
            QTest.qWait(100)
            self.assertEqual(launcher.property("results").toVariant()[0]["name"], "1.9685 in")
            self.capture("unit-conversion-result")
        finally:
            self.window.setProperty("custom", previous_custom)
            self.window.setProperty("language", language)

    def test_game_mode_keeps_quiet_and_sums_up_afterwards(self):
        game, osd, approvals = GameBoundary(), OsdBoundary(), ApprovalsBoundary()
        for name, value in (("prizmaGame", game), ("prizmaOsd", osd), ("prizmaApprovals", approvals)):
            self.engine.rootContext().setContextProperty(name, value)
        QTest.qWait(60)
        started = QDateTime.currentMSecsSinceEpoch()
        self.window.setProperty("lowEffects", False)
        self.window.setProperty("gameLightEffects", True)
        self.assertFalse(self.window.property("lightAppearance"))
        game.set_manual(True)
        self.assertTrue(self.window.property("motionDisabled"))
        self.assertTrue(self.window.property("lightAppearance"))
        self.assertFalse(self.window.property("lowEffects"), "temporary game state must not rewrite the preference")
        self.window.setProperty("gameLightEffects", False)
        self.assertFalse(self.window.property("lightAppearance"))
        self.assertTrue(self.window.property("motionDisabled"))
        self.window.setProperty("gameLightEffects", True)
        osd.message.emit("bluetooth", "Kulaklık")
        QTest.qWait(40)
        self.assertIsNone(self.window.property("flashed"))
        osd.progress.emit("audio-volume-high", 30, 100, "")
        QTest.qWait(40)
        self.assertEqual(self.window.property("flashed").toVariant()["value"], 30)
        approvals.show([{"id": "one", "tool": "Bash", "detail": "ls", "note": "", "complete": True, "session": "s", "cwd": "/", "project": ""}])
        QTest.qWait(60)
        self.assertEqual(self.window.property("mode"), "", "a question waits until the game is over")
        finished = NotificationsBoundary([], [
            {"id": "n", "source": "Codex", "session": "x", "at": started + 5, "approval": False}])
        self.engine.rootContext().setContextProperty("prizmaPromptNotifications", finished)
        game.set_manual(False)
        game.ended.emit(started)
        QTest.qWait(80)
        self.assertEqual(self.window.property("mode"), "approval")
        self.assertEqual(self.window.property("flashed").toVariant()["text"], "Oyundayken: 1 AI işi")
        self.assertFalse(self.window.property("lightAppearance"), "normal appearance returns when the game ends")

    def test_brief_music_hover_keeps_compact_preview_and_click_opens(self):
        previous_open = self.window.property("openMusic")
        previous_remember = self.window.property("rememberTab")
        previous_notch = self.window.property("notchMode")
        preferences = next(obj for obj in self.window.findChildren(QObject)
                           if obj.metaObject().indexOfProperty("lastTab") >= 0)
        previous_last = preferences.property("lastTab")
        try:
            self.window.setProperty("openMusic", False)
            self.window.setProperty("rememberTab", False)
            self.window.setProperty("notchMode", True)
            self.window.setProperty("reducedMotion", True)
            self.window.setProperty("custom", '{"homeDashboard":false,"trackRest":0}')
            self.window.setProperty("mode", "")
            QTest.mouseMove(self.window, QPoint(20, 100))
            self.layouts.covered = [self.window.property("outputName")]
            self.layouts.coveredOutputsChanged.emit()
            island = self.find_item("activityIsland")
            QTest.mouseMove(self.window, QPoint(self.window.width() // 2, 1))
            QTest.qWait(180)
            self.assertTrue(self.window.property("atEdge"))
            QTest.qWait(850)
            self.assertTrue(island.property("showsMusic"), "ordinary playing music comes into view on hover")
            self.assertFalse(island.property("showsTrackCard"))
            self.assertEqual(self.window.property("mode"), "", "ordinary music stays compact")
            self.session.play(title="Fresh music", artist="Artist", duration=180000, position=1500)
            QTest.qWait(120)
            self.assertEqual(self.window.property("mode"), "", "brief hover must not turn the preview into a second music page")
            self.assertTrue(island.property("showsTrackCard"))
            pos = island.mapToScene(QPointF(120, 28)).toPoint()
            QTest.mouseClick(self.window, Qt.LeftButton, Qt.NoModifier, pos)
            QTest.qWait(100)
            self.assertEqual(self.window.property("mode"), "overview")
            self.assertIsNone(self.window.property("flashed"))
            self.session.play(title="Unintrusive next track")
            QTest.qWait(120)
            self.assertIsNone(self.window.property("flashed"), "a track change must not replace expanded navigation")
            self.assertEqual(self.window.property("mode"), "overview")
            self.click("notchTab-activity")
            self.assertEqual(self.window.property("mode"), "activity", "music remains explicitly reachable")
            self.window.setProperty("mode", "")
            self.window.setProperty("openMusic", True)
            self.session.play(title="Next song")
            QTest.qWait(100)
            pos = island.mapToScene(QPointF(120, 28)).toPoint()
            QTest.mouseClick(self.window, Qt.LeftButton, Qt.NoModifier, pos)
            QTest.qWait(100)
            self.assertEqual(self.window.property("mode"), "activity", "explicit opening preference still applies")
            self.window.setProperty("openMusic", False)
            self.window.setProperty("rememberTab", True)
            self.window.setProperty("mode", "calendar")
            self.window.setProperty("mode", "")
            self.session.play(title="Remember chosen page")
            QTest.qWait(100)
            pos = island.mapToScene(QPointF(120, 28)).toPoint()
            QTest.mouseClick(self.window, Qt.LeftButton, Qt.NoModifier, pos)
            QTest.qWait(120)
            self.assertEqual(self.window.property("mode"), "calendar", "remembered page remains the explicit landing preference")
        finally:
            self.window.setProperty("openMusic", previous_open)
            self.window.setProperty("rememberTab", previous_remember)
            self.window.setProperty("notchMode", previous_notch)
            preferences.setProperty("lastTab", previous_last)

    def test_long_music_hover_opens_landing_without_stealing_focus(self):
        before = {name: self.window.property(name) for name in ("openMusic", "rememberTab", "notchMode", "reducedMotion", "custom")}
        try:
            for name, value in (("openMusic", False), ("rememberTab", False), ("notchMode", True), ("reducedMotion", True), ("custom", '{"homeDashboard":false,"trackRest":0}')):
                self.window.setProperty(name, value)
            self.window.setProperty("mode", "")
            QTest.mouseMove(self.window, QPoint(20, 100))
            self.layouts.covered = [self.window.property("outputName")]
            self.layouts.coveredOutputsChanged.emit()
            island = self.find_item("activityIsland")
            self.desktop.keyboard_requests.clear()
            QTest.mouseMove(self.window, QPoint(self.window.width() // 2, 14))
            QTest.qWait(350)
            self.assertTrue(island.property("showsMusic"))
            self.assertEqual(self.window.property("mode"), "", "brief hover keeps music preview")
            QTest.qWait(2200)
            self.assertEqual(self.window.property("mode"), "overview", "sustained hover opens landing")
            self.assertTrue(self.window.property("openedByPush"))
            self.assertFalse(self.window.property("keyboardWanted"))
            self.assertNotIn(True, self.desktop.keyboard_requests)
            QTest.mouseMove(self.window, QPoint(self.window.width() // 2, 100))
            QTest.qWait(650)
            self.assertEqual(self.window.property("mode"), "overview")
            QTest.mouseMove(self.window, QPoint(20, 100))
            QTest.qWait(800)
            self.assertEqual(self.window.property("mode"), "")
        finally:
            for name, value in before.items(): self.window.setProperty(name, value)

    def test_long_track_card_hover_opens_landing_but_leaving_cancels(self):
        before = {name: self.window.property(name) for name in ("openMusic", "rememberTab", "notchMode", "reducedMotion", "custom")}
        try:
            for name, value in (("openMusic", False), ("rememberTab", False), ("notchMode", True), ("reducedMotion", True), ("custom", '{"homeDashboard":false,"trackRest":0}')):
                self.window.setProperty(name, value)
            self.window.setProperty("mode", "")
            QTest.mouseMove(self.window, QPoint(20, 100))
            self.layouts.covered = [self.window.property("outputName")]
            self.layouts.coveredOutputsChanged.emit()
            island = self.find_item("activityIsland")
            self.session.play(title="Fresh track fixture", artist="Fixture", duration=180000, position=1500)
            QTest.mouseMove(self.window, QPoint(self.window.width() // 2, 14))
            QTest.qWait(350)
            self.assertTrue(island.property("showsTrackCard"))
            self.assertEqual(self.window.property("mode"), "")
            QTest.mouseMove(self.window, QPoint(20, 100))
            QTest.qWait(1750)
            self.assertEqual(self.window.property("mode"), "", "leaving before dwell cancels opening")
            QTest.mouseMove(self.window, QPoint(self.window.width() // 2, 14))
            QTest.qWait(2200)
            self.assertEqual(self.window.property("mode"), "overview")
            self.assertIsNone(self.window.property("flashed"))
            self.assertFalse(self.window.property("keyboardWanted"))
            self.assertEqual(self.session.media_requests, [], "hover never presses music controls")
        finally:
            for name, value in before.items(): self.window.setProperty(name, value)

    def test_new_track_shows_a_card_with_player_buttons(self):
        self.assertIsNone(self.window.property("flashed"), "music already playing at the start is no news")
        self.session.play(title="Yeni şarkı", artist="Biri", next=True, previous=True, playable=True)
        QTest.qWait(400)
        island = self.find_item("activityIsland")
        self.assertTrue(island.property("showsTrackCard"))
        for button, command in (("islandPrevious", "Previous"), ("islandPlayPause", "PlayPause"), ("islandNext", "Next")):
            self.click(button)
            self.assertEqual(self.session.media_requests[-1], command)
        self.session.play(duration=200000, position=50000, canSeek=True, playing=False)
        QTest.qWait(350)
        self.assertEqual(self.find_item("islandElapsed").property("text"), "0:50")
        self.click("islandSeek")
        self.assertAlmostEqual(self.session.media_requests[-1], 100000, delta=3000)
        self.assertTrue(island.property("showsTrackCard"), "the card outlives a pause so it can be resumed")
        self.assertEqual(self.find_item("islandPlayPause").property("symbol"), "play")
        self.window.setProperty("flashed", None)
        self.session.play(playing=True)
        self.assertIsNone(self.window.property("flashed"), "resuming is not a new track")
        self.window.customize("trackRest", 0)
        self.session.play(title="Bir başka şarkı")
        QTest.qWait(350)
        item = self.find_item("activityIsland")
        pos = item.mapToScene(QPointF(120, 28))
        QTest.mouseClick(self.window, Qt.LeftButton, Qt.NoModifier, QPoint(round(pos.x()), round(pos.y())))
        QTest.qWait(80)
        self.assertEqual(self.window.property("mode"), "overview")
        self.assertIsNone(self.window.property("flashed"))

    def test_a_whole_post_as_title_stays_inside_the_card(self):
        self.session.play(title="ilk satır oldukça uzun bir başlık " * 4 + "\nikinci satır da uzun " * 4, artist="Biri\nBaşkası",
                          duration=19000, position=3000, playable=True)
        QTest.qWait(450)
        card = self.find_item("islandTrackCard")
        title = self.find_item("islandCardTitle")
        self.assertTrue(card.isVisible())
        self.assertLess(title.property("contentWidth"), title.width() + 1)
        self.assertLess(title.property("contentHeight"), 24)
        self.assertNotIn("\n", self.window.property("flashed").toVariant()["text"])

    def test_waveform_follows_playback_and_motion_preference(self):
        class Meter(QObject):
            levelsChanged = Signal()
            levels = Property("QVariantList", lambda self: self.samples, notify=levelsChanged)
            samples = []
            @Slot(QObject, bool)
            def listen(self, view, active):
                if view.objectName() == "mediaSeekWave":
                    self.active = active
                    if not active:
                        self.samples = []  # Mirrors the final OutputMeter.detach() clearing levels.
                        self.levelsChanged.emit()
        meter = Meter()
        self.engine.rootContext().setContextProperty("prizmaOutputMeter", meter)
        self.window.setProperty("reducedMotion", False)
        self.session.play(sourceId="player", trackPath="track1", duration=200000, position=50000, canSeek=True, playing=True)
        self.window.setProperty("mode", "activity")
        QTest.qWait(450)
        wave = self.find_item("mediaSeekWave")
        self.assertTrue(wave.property("animating"))
        self.assertAlmostEqual(wave.property("progress"), 0.25, delta=0.02)
        self.assertTrue(meter.active)
        bars = [bar for bar in wave.childItems() if bar.property("index") is not None]
        self.assertTrue(bars)
        self.assertFalse(bars[-1].isVisible())
        meter.samples = [0.2, 0.95]
        meter.levelsChanged.emit()
        QTest.qWait(100)
        self.assertGreater(bars[-1].height(), 3 * bars[-2].height())
        self.assertAlmostEqual(bars[-1].height(), wave.height() * 0.95, delta=1)
        before = [bar.height() for bar in bars]
        progress = wave.property("progress")
        self.session.play(playing=False)
        QTest.qWait(200)
        self.assertFalse(wave.property("animating"))
        self.assertFalse(meter.active)
        self.assertTrue(bars[-1].isVisible(), "pausing preserves the measured waveform")
        self.assertEqual([bar.height() for bar in bars], before)
        self.assertEqual(wave.property("progress"), progress)
        meter.samples = [0.95, 0.1]  # Other sources may still update the shared meter.
        meter.levelsChanged.emit()
        QTest.qWait(100)
        self.assertEqual([bar.height() for bar in bars], before)
        meter.samples = []
        meter.levelsChanged.emit()
        self.session.play(playing=True)
        QTest.qWait(100)
        self.assertTrue(meter.active)
        self.assertTrue(bars[-1].isVisible(), "resume does not flash a flat line while waiting for fresh peaks")
        self.assertEqual([bar.height() for bar in bars], before)
        meter.samples = [0.8, 0.4]
        meter.levelsChanged.emit()
        QTest.qWait(100)
        self.assertLess(bars[-1].height(), bars[-2].height())
        meter.samples = []
        meter.levelsChanged.emit()
        QTest.qWait(60)
        self.assertFalse(bars[-1].isVisible(), "a silent live meter still displays the honest flat fallback")
        meter.samples = [0.3, 0.8]
        meter.levelsChanged.emit()
        QTest.qWait(80)
        self.session.play(playing=False)
        QTest.qWait(100)
        self.assertTrue(bars[-1].isVisible())
        self.session.play(trackPath="track2", playing=False)
        QTest.qWait(100)
        self.assertFalse(bars[-1].isVisible(), "another paused track never inherits the old waveform")
        self.session.play(trackPath="", title="Metadata only A", playing=True)
        meter.samples = [0.4, 0.9]
        meter.levelsChanged.emit()
        QTest.qWait(100)
        self.session.play(playing=False)
        QTest.qWait(100)
        self.assertTrue(bars[-1].isVisible())
        self.session.play(title="Metadata only B", playing=False)
        QTest.qWait(100)
        self.assertFalse(bars[-1].isVisible(), "same player with no track path still detects a different title")
        self.session.play(playing=True)
        self.window.setProperty("reducedMotion", True)
        QTest.qWait(100)
        self.assertFalse(wave.property("animating"))
        self.assertFalse(meter.active)
        self.click("mediaSeek")
        self.assertAlmostEqual(self.session.media_requests[-1], 100000, delta=3000)

    def test_small_island_seeks_and_an_open_page_hides_the_line(self):
        self.session.play(duration=200000, position=50000, canSeek=True, playing=True)
        QTest.qWait(350)
        self.assertTrue(self.find_item("islandCompactSeek").isVisible())
        self.click("islandCompactSeek")
        self.assertAlmostEqual(self.session.media_requests[-1], 100000, delta=3000)
        self.assertEqual(self.window.property("mode"), "", "seeking does not open the page")
        self.window.setProperty("mode", "overview")
        QTest.qWait(350)
        self.assertFalse(self.find_item("islandCompactSeek").isVisible())

    def test_dock_shows_one_plan_limit(self):
        limits = LimitsBoundary()
        limits.rows = [{"source": source, "unavailable": False, "windows": [{"minutes": 300, "used": used, "resetsAt": 0, "label": ""}]}
                       for source, used in (("Antigravity", 16), ("Codex", 100))]
        self.engine.rootContext().setContextProperty("prizmaLimits", limits)
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            def shown():
                return [row["source"] for row in dock.property("limitRows").toVariant()]
            self.assertEqual(shown(), ["Antigravity"])
            self.window.setProperty("dockLimitSource", "Codex")
            self.assertEqual(shown(), ["Codex"])
        finally:
            self.window.setProperty("dockLimitSource", "")
            dock.deleteLater()

    def test_track_card_is_for_songs_only(self):
        def is_music(**media):
            return self.window.isMusic(media)
        self.assertTrue(is_music(app="spotify", player="spotify"))
        self.assertTrue(is_music(app="google-chrome", brand="youtubemusic"))
        self.assertTrue(is_music(app="google-chrome", brand="youtube", artist="Gripin - Topic", title="x", duration=200000))
        self.assertFalse(is_music(app="google-chrome", player="chromium", title="post", duration=19000))
        self.assertFalse(is_music(app="google-chrome", brand="youtube", title="Unity dersleri", duration=900000))
        self.assertFalse(is_music(app="org.kde.haruna", player="haruna"))
        self.session.play(app="google-chrome", player="chromium", title="kısa video", duration=19000, position=0)
        QTest.qWait(120)
        self.assertIsNone(self.window.property("flashed"))

    def test_videos_stay_out_of_the_island_and_cards_rest(self):
        island = self.find_item("activityIsland")
        def play(title, **media):
            self.session.play(**{**dict(artist="", brand="", address="", app="spotify", player="spotify", duration=200000, position=0), **media, "title": title})
            QTest.qWait(80)
        reel = dict(app="google-chrome", player="chromium", address="https://www.instagram.com/reels/abc/", duration=15000)
        play("Bir şarkı")
        self.assertTrue(island.property("showsTrackCard"))
        play("Reels 1", **reel)
        self.assertIsNone(self.window.property("flashed"), "a clip does not slip into the song's card")
        self.assertFalse(island.property("showsMusic"))
        self.assertNotIn("Reels", self.window.property("activityTitle"))
        for number in range(2, 5):
            play(f"Reels {number}", **reel)
            self.assertIsNone(self.window.property("flashed"))
        play("Official Video lyrics", app="google-chrome", brand="youtube", address="https://www.youtube.com/shorts/abcdefghijk", duration=90000)
        self.assertIsNone(self.window.property("flashed"), "a short is no song")
        play("İkinci şarkı")
        self.assertIsNone(self.window.property("flashed"), "too soon for another card")
        self.assertTrue(island.property("showsMusic"), "though the island names it")
        self.window.setProperty("lastCardAt", self.window.property("lastCardAt") - 61000)
        play("Üçüncü şarkı")
        self.assertTrue(island.property("showsTrackCard"))
        self.window.setProperty("flashed", None)
        self.window.customize("trackRest", 0)
        play("Dördüncü şarkı")
        self.assertTrue(island.property("showsTrackCard"), "without a rest every song has its card")

    def test_battery_page_limits_charging(self):
        class Battery(QObject):
            changed = Signal()
            failed = Signal(str)
            limited = None
            opened = False
            state = Property("QVariantMap", lambda _: {"state": "discharging", "percent": 61, "watts": 14.2, "seconds": 7260, "health": 73,
                "full": 65.9, "design": 90.0, "limitable": True, "limited": False, "limit": 80}, notify=changed)
            watching = Property(bool, lambda self: self.opened, lambda self, value: setattr(self, "opened", value))

            @Slot(bool)
            def limitCharge(self, value):
                self.limited = value
        battery = Battery()
        self.engine.rootContext().setContextProperty("prizmaBattery", battery)
        self.window.setProperty("mode", "battery")
        QTest.qWait(450)
        self.assertTrue(battery.opened)
        self.assertEqual(self.find_item("batteryState").property("text"), "Yaklaşık 2 sa 1 dk yeter")
        self.click("batteryLimit")
        self.assertTrue(battery.limited)
        self.assertFalse(self.find_item("batteryLimit").property("checked"), "shows what is set, not what was asked")
        if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
            self.window.grabWindow().save(f"{folder}/battery.png")
        self.window.setProperty("mode", "")
        QTest.qWait(400)
        self.assertFalse(battery.opened)

    def test_process_mini_narrow_rows_keep_name_pid_and_values_readable(self):
        class Processes(QObject):
            changed = Signal()
            supported = Property(bool, lambda self: True, constant=True)
            blocked = Property(bool, lambda self: False, constant=True)
            busy = Property(bool, lambda self: False, constant=True)
            sampleAvailable = Property(bool, lambda self: True, constant=True)
            partial = Property(bool, lambda self: False, constant=True)
            rows = Property("QVariantList", lambda self: [
                {"pid": 1234567, "name": "fixture-process", "cpu": 100.0, "ramBytes": 1099511627776}
            ], notify=changed)
            @Slot(bool)
            def watch(self, active):
                pass

        source = Processes()
        self.engine.rootContext().setContextProperty("prizmaProcesses", source)
        self.window.setProperty("reducedMotion", True)
        self.window.setWidth(312)
        self.window.setProperty("mode", "processes")
        QTest.qWait(160)
        def descendants(item):
            for child in item.childItems():
                yield child
                yield from descendants(child)
        for theme in ("inci", "hale", "aurora"):
            self.window.setProperty("custom", json.dumps({"theme": theme, "textSize": 120}))
            QTest.qWait(100)
            list_item = self.find_item("processMiniList")
            labels = [item for item in descendants(list_item) if item.property("text") is not None]
            name = next(item for item in labels if item.property("text") == "fixture-process")
            pid = next(item for item in labels if "1234567" in item.property("text"))
            cpu = next(item for item in labels if "100" in item.property("text"))
            ram = next(item for item in labels if "TiB" in item.property("text") or "TB" in item.property("text"))
            for label in (name, pid, cpu, ram):
                self.assertFalse(label.property("truncated"), (theme, label.property("text"), label.width(), label.property("implicitWidth")))
                x = label.mapToItem(list_item, QPointF(0, 0)).x()
                self.assertGreaterEqual(x, 0)
                self.assertLessEqual(x + label.width(), list_item.width() + 1)
            pane = self.find_item("processMiniPane")
            footer = next(item for item in descendants(pane) if (item.property("text") or "").startswith("CPU:"))
            self.assertFalse(footer.property("truncated"), "the unit explanation must remain readable")
            self.capture("process-mini-compact-" + theme)
        self.window.setWidth(800)
        QTest.qWait(120)
        pane = self.find_item("processMiniPane")
        self.assertFalse(pane.property("compact"), "wide rows retain the table layout")

    def test_process_mini_unavailable_cpu_is_explicit_and_ram_sorted(self):
        class Processes(QObject):
            supported = Property(bool, lambda self: True, constant=True)
            cpuSupported = Property(bool, lambda self: False, constant=True)
            blocked = Property(bool, lambda self: False, constant=True)
            busy = Property(bool, lambda self: False, constant=True)
            sampleAvailable = Property(bool, lambda self: True, constant=True)
            partial = Property(bool, lambda self: False, constant=True)
            rows = Property("QVariantList", lambda self: [
                {"pid": 101, "name": "small", "cpu": -1, "ramBytes": 1024},
                {"pid": 102, "name": "large", "cpu": -1, "ramBytes": 2097152}
            ], constant=True)
            @Slot(bool)
            def watch(self, active):
                pass
        source = Processes()
        self.engine.rootContext().setContextProperty("prizmaProcesses", source)
        self.window.setProperty("mode", "processes")
        QTest.qWait(200)
        pane = self.find_item("processMiniPane")
        self.assertFalse(pane.property("cpuSupported"))
        self.assertEqual(pane.property("sorting"), "ram")
        self.assertEqual(pane.property("rows").toVariant()[0]["pid"], 102)
        self.assertIsNone(self.window.findChild(QObject, "processSortCPU"))
        self.assertTrue(self.find_item("processSortRAM").isVisible())
        self.capture("process-mini-unavailable-cpu")

    def test_read_only_process_pane_is_explicit_sorted_and_privacy_gated(self):
        class Processes(QObject):
            changed = Signal()
            calls = []
            open = False
            supported = Property(bool, lambda self: True, constant=True)
            blocked = Property(bool, lambda self: False, constant=True)
            busy = Property(bool, lambda self: False, constant=True)
            sampleAvailable = Property(bool, lambda self: self.open, notify=changed)
            partial = Property(bool, lambda self: True, constant=True)
            rows = Property("QVariantList", lambda self: [
                {"pid": 101, "name": "fixture-alpha", "cpu": -1, "ramBytes": 8192000},
                {"pid": 102, "name": "fixture-beta", "cpu": 12.5, "ramBytes": 1024000}
            ] if self.open else [], notify=changed)
            @Slot(bool)
            def watch(self, active):
                self.calls.append(active)
                self.open = active
                self.changed.emit()

        class Privacy(QObject):
            clipboardPrivacyChanged = Signal()
            private = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=clipboardPrivacyChanged)
            presentationMode = Property(bool, lambda self: False, constant=True)

        source, privacy = Processes(), Privacy()
        self.engine.rootContext().setContextProperty("prizmaProcesses", source)
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.window.setProperty("mode", "system")
        QTest.qWait(350)
        self.assertEqual(source.calls, [])
        button = self.window.findChild(QObject, "systemProcesses")
        self.assertIsNotNone(button)
        self.assertTrue(button.isEnabled())
        pos = button.mapToScene(QPointF(button.width() / 2, button.height() / 2))
        QTest.mouseClick(self.window, Qt.LeftButton, Qt.NoModifier, QPoint(round(pos.x()), round(pos.y())))
        QTest.qWait(350)
        self.assertEqual(self.window.property("mode"), "processes")
        self.assertEqual(source.calls, [True])
        pane = self.window.findChild(QObject, "processMiniPane")
        self.assertEqual(pane.property("rows").toVariant()[0]["pid"], 102)
        pane.setProperty("sorting", "ram")
        QTest.qWait(100)
        self.assertEqual(pane.property("rows").toVariant()[0]["pid"], 101)
        self.capture("process-mini-fixture")
        search = self.window.findChild(QObject, "processSearch")
        search.setProperty("text", "102")
        QTest.qWait(100)
        self.assertEqual(self.window.findChild(QObject, "processMiniList").property("count"), 1)
        privacy.private = True
        privacy.clipboardPrivacyChanged.emit()
        QTest.qWait(120)
        self.assertEqual(source.calls[-1], False)
        self.assertEqual(self.window.findChild(QObject, "processMiniList").property("count"), 0)
        self.assertEqual(search.property("text"), "")
        privacy.private = False
        privacy.clipboardPrivacyChanged.emit()
        QTest.qWait(120)
        self.assertEqual(source.calls[-1], True)
        self.window.setProperty("mode", "")
        QTest.qWait(350)
        self.assertEqual(source.calls[-1], False)
        self.engine.rootContext().setContextProperty("prizmaProcesses", None)
        self.window.setProperty("mode", "search")
        QTest.qWait(350)
        query = self.window.findChild(QObject, "commandQuery")
        query.forceActiveFocus()
        query.setProperty("text", "processes")
        QTest.qWait(100)
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(350)
        self.assertEqual(self.window.property("mode"), "processes")
        unsupported = self.window.findChild(QObject, "processMiniPane")
        self.assertFalse(unsupported.property("supported"))
        self.assertFalse(unsupported.property("requested"))
        self.assertEqual(self.window.findChild(QObject, "processMiniList").property("count"), 0)

    def test_system_page_shows_every_part_of_the_machine(self):
        class SensorsBoundary(QObject):
            changed = Signal()
            watchers = 0
            machine = {
                "cpu": {"name": "Ryzen", "load": 41.0, "temp": 75.0, "topMhz": 5263.0, "threads": 900, "uptime": 7200.0, "average": [1.5, 1.0, 0.5],
                        "temps": [{"name": "Tctl", "value": 75.0}], "cores": [{"load": 10.0 * i, "mhz": 3000.0} for i in range(8)]},
                "gpus": [{"name": "GeForce RTX 4070 Laptop GPU", "asleep": True},
                         {"name": "AMD Radeon 780M", "temp": 69.0, "load": 12.0, "watts": 25.0, "temps": [{"name": "edge", "value": 69.0}]}],
                "memory": {"used": 18e9, "total": 40e9, "available": 22e9, "cached": 9e9, "swapTotal": 0.0,
                           "sticks": [{"size": 34359738368.0, "type": "DDR5", "speed": 4800, "temp": 81.0, "limit": 85.0}]},
                "disks": [{"id": "nvme0n1", "model": "Hızlı disk", "size": 1e12, "temp": 55.0, "limit": 89.0, "volumes": [],
                           "temps": [{"name": "Composite", "value": 55.0, "limit": 89.0}], "health": {"worn": 14.0, "hours": 13046.0}}],
                "heaviest": [{"name": "firefox", "cpu": 12.5, "gpu": 30.0, "processes": 9}, {"name": "obs", "cpu": 4.0, "gpu": 0.0, "processes": 1}],
                "fans": [{"name": "cpu_fan", "rpm": 3400.0}], "others": [],
            }
            readings = Property("QVariantMap", lambda self: self.machine, notify=changed)

            @Slot(bool)
            def watch(self, wanted):
                self.watchers += 1 if wanted else -1
        sensors = SensorsBoundary()
        if path := os.environ.get("PRIZMA_REAL_READINGS"):
            sensors.machine = json.loads(Path(path).read_text())
        real = "PRIZMA_REAL_READINGS" in os.environ
        self.engine.rootContext().setContextProperty("prizmaSensors", sensors)
        self.window.setProperty("mode", "overview")
        QTest.qWait(300)
        self.click("notchTab-system")
        QTest.qWait(400)
        self.assertEqual(self.window.property("mode"), "system")
        self.assertEqual(sensors.watchers, 1, "read only while the page is open")
        for _ in range(4):
            sensors.changed.emit()
        QTest.qWait(80)
        for part in ("cpu", "gpu", "ram", "disk", "more"):
            self.click("systemPart-" + part)
            QTest.qWait(120)
            self.capture("system-" + part)
            if real:
                continue
            if part == "gpu":
                self.assertEqual(self.find_item("systemGpu0").property("side"), "Uyuyor")
                self.assertEqual(self.find_item("systemGpu1").property("side"), "12%")
            elif part == "ram":
                self.assertTrue(self.find_item("systemHeater1").isVisible(), "who heats it")
                self.assertEqual(self.find_item("systemStick0").property("tone").name(), "#ff453a", "four degrees below its limit")
            elif part == "disk":
                self.assertEqual(self.find_item("systemWear0").property("value"), "86%")
        self.click("systemHeat0")
        self.assertTrue(self.find_item("systemCore0").isVisible(), "a temperature leads to its part")
        self.window.setProperty("mode", "")
        QTest.qWait(700)
        self.assertEqual(sensors.watchers, 0)

    def test_hot_memory_is_told_once_and_leads_to_its_part(self):
        hot = dict(self.session.readings, ramTemp=91, ramLimit=85)
        for moment in (1000, 20000):
            self.window.checkSystem(hot, float(moment))
        self.assertIsNone(self.window.property("flashed"), "a short peak is no news")
        self.window.checkSystem(hot, 32000.0)
        self.assertIn("91", self.window.property("flashed").toVariant()["text"])
        QTest.qWait(300)
        self.click("activityButton")
        self.assertEqual(self.window.property("mode"), "system")
        QTest.qWait(300)
        self.window.checkSystem(hot, 90000.0)
        self.assertIsNone(self.window.property("flashed"), "told once")

    def test_a_hot_machine_is_cooled_and_given_back(self):
        class Session(QObject):
            changed = Signal()
            profile, asked = "performance", []
            devices = Property("QVariantMap", lambda self: {"powerProfile": self.profile, "powerProfiles": ["power-saver", "balanced", "performance"]}, notify=changed)
            media = Property("QVariantMap", lambda _: {}, notify=changed)
            metrics = Property("QVariantMap", lambda _: {}, notify=changed)

            @Slot()
            def refreshDevices(self):
                pass

            @Slot(str)
            def setPowerProfile(self, profile):
                self.asked.append(profile)
                self.profile = profile
                self.changed.emit()
        session = Session()
        self.engine.rootContext().setContextProperty("prizmaSession", session)
        QTest.qWait(100)
        hot, cool = {"ramTemp": 90, "ramLimit": 85, "cpuTemp": 70}, {"ramTemp": 80, "ramLimit": 85, "cpuTemp": 60}
        step = lambda state, second: self.window.coolDown(state, float(1000 * second))
        self.window.setProperty("autoCool", False)
        for second in (1, 60):
            step(hot, second)
        self.assertEqual(session.asked, [], "only when it is wanted")
        self.window.setProperty("autoCool", True)
        self.window.setProperty("hotSince", 0)
        for second in (100, 120, 131):
            step(hot, second)
        self.assertEqual(session.asked, ["power-saver"])
        self.assertEqual(self.window.property("coolFrom"), "performance")
        for second in (140, 200, 210):
            step(cool, second)
        step({"ramTemp": 84, "ramLimit": 85, "cpuTemp": 60}, 250)  # Not cool enough: the two minutes start again.
        for second in (260, 370):
            step(cool, second)
        self.assertEqual(session.asked, ["power-saver"], "not back too early")
        step(cool, 381)
        self.assertEqual(session.asked, ["power-saver", "performance"], "back to what it was")
        for second in (400, 431):
            step(hot, second)
        session.profile = "balanced"  # Chosen by hand while it cools.
        session.changed.emit()
        for second in (460, 500, 540):
            step(hot, second)
        self.assertEqual(session.asked, ["power-saver", "performance", "power-saver"], "the user's choice stands")
        self.assertEqual(self.window.property("coolFrom"), "")
        self.window.setProperty("autoCool", False)

    def test_editor_menu_replaces_the_style_menu_and_keeps_selection(self):
        self.window.setProperty("mode", "notes")
        QTest.qWait(400)
        draft = self.find_item("noteDraft")
        draft.setProperty("text", "bir iki")
        draft.select(4, 7)

        def command(name):
            pos = draft.mapToScene(QPointF(45, 16)).toPoint()
            QTest.mouseClick(self.window, Qt.RightButton, Qt.NoModifier, pos)
            QTest.qWait(80)
            menu = draft.findChild(QObject, "editorMenu")
            self.assertTrue(menu and menu.property("visible"))
            popups = [w for w in self.app.allWindows() if w.isVisible() and w.type() == Qt.Popup]
            self.assertEqual(len(popups), 1)
            row = menu.findChild(QObject, "edit-" + name)
            self.assertTrue(row.property("enabled"))
            center = row.mapToScene(QPointF(row.width() / 2, row.height() / 2)).toPoint()
            QTest.mouseClick(popups[0], Qt.LeftButton, Qt.NoModifier, center)
            QTest.qWait(80)
            self.assertFalse(menu.property("visible"))

        command("scissors")
        self.assertEqual(draft.property("text"), "bir ")
        self.assertEqual(self.app.clipboard().text(), "iki")
        command("clipboard")
        self.assertEqual(draft.property("text"), "bir iki")
        command("selectAll")
        self.assertEqual(draft.property("selectedText"), "bir iki")
        command("trash")
        self.assertEqual(draft.property("text"), "")
        command("undo")
        self.assertEqual(draft.property("text"), "bir iki")
        command("redo")
        self.assertEqual(draft.property("text"), "")

    def test_note_search_and_tags_keep_original_order_and_edit_atomically(self):
        class NotesBoundary(QObject):
            changed = Signal()
            rows = [
                {"id": "old", "text": "Süt ve kahve", "pinned": True},
                {"id": "project", "text": "İş dosyası", "pinned": False, "tags": ["Sprint 2", "Araştırma"]},
                {"id": "other", "text": "Kahve makinesi", "pinned": False, "tags": ["sprint 2"]},
            ]
            writes = []
            entries = Property("QVariantList", lambda self: self.rows, notify=changed)
            canRestore = Property(bool, lambda self: False, constant=True)

            @Slot(str, "QVariantList", result=bool)
            def addTagged(self, text, tags):
                self.writes.append(("add", text, tags))
                self.rows.insert(1, {"id": "new", "text": text, "tags": tags, "pinned": False})
                self.changed.emit()
                return True

            @Slot(str, str, "QVariantList", result=bool)
            def editTagged(self, identifier, text, tags):
                self.writes.append(("edit", identifier, text, tags))
                self.rows = [dict(row, text=text, tags=tags) if row["id"] == identifier else row for row in self.rows]
                self.changed.emit()
                return True

        notes = NotesBoundary()
        self.engine.rootContext().setContextProperty("prizmaNotes", notes)
        self.window.openNotes()
        QTest.qWait(350)
        page = self.find_item("notesPane")
        query = self.find_item("noteQuery")
        listing = self.find_item("noteList")
        self.assertEqual(listing.property("count"), 3)
        query.setProperty("text", "sut KAHVE")
        QTest.qWait(80)
        self.assertEqual(listing.property("count"), 1)
        self.click("note0")
        self.assertEqual(self.find_item("noteDraft").property("text"), "Süt ve kahve")
        self.assertEqual(notes.writes, [])
        self.click("noteCancelEdit")
        query.setProperty("text", "is arastirma")
        QTest.qWait(80)
        self.assertEqual(listing.property("count"), 1)
        query.setProperty("text", "")
        self.assertTrue(page.selectTag("Sprint 2"))
        QTest.qWait(80)
        self.assertEqual(listing.property("count"), 2)
        self.assertTrue(page.selectTag(""))
        self.find_item("noteDraft").setProperty("text", "Yeni not")
        self.find_item("noteTags").setProperty("text", " İş, IS, Sprint 2 ")
        self.click("noteSave")
        self.assertEqual(notes.writes[-1], ("add", "Yeni not", ["İş", "Sprint 2"]))
        query.setProperty("text", "yeni")
        QTest.qWait(80)
        self.assertEqual(listing.property("count"), 1)
        self.click("note0")
        self.assertEqual(self.find_item("noteTags").property("text"), "İş, Sprint 2")
        self.find_item("noteDraft").setProperty("text", "Düzenlendi")
        self.find_item("noteTags").setProperty("text", "Araştırma")
        self.click("noteSave")
        self.assertEqual(notes.writes[-1], ("edit", "new", "Düzenlendi", ["Araştırma"]))
        self.assertEqual(notes.rows[0]["id"], "old", "pinned note stays first")
        query.setProperty("text", "")
        self.window.setProperty("mode", "")
        QTest.qWait(350)
        self.window.openNotes()
        QTest.qWait(350)
        self.assertEqual(self.find_item("noteQuery").property("text"), "")
        self.assertEqual(self.find_item("noteList").property("count"), 4)
        self.find_item("noteDraft").setProperty("text", "Saklanmalı")
        self.find_item("noteTags").setProperty("text", "x" * 25)
        before = len(notes.writes)
        self.click("note0")
        self.assertEqual(self.find_item("noteDraft").property("text"), "Saklanmalı")
        self.assertEqual(len(notes.writes), before, "invalid tags cannot lose the draft")
        self.find_item("noteTags").setProperty("text", "Yerel")
        self.window.setProperty("mode", "")
        QTest.qWait(450)
        self.assertEqual(notes.writes[-1], ("add", "Saklanmalı", ["Yerel"]), "closing keeps valid tags with the draft")

    def test_note_project_scope_requires_explicit_active_profile_and_stale_review_cancels(self):
        a, b = "/fixture/projects/First", "/fixture/projects/Second"
        key_a, key_b = "a"*64, "b"*64
        class NotesBoundary(QObject):
            changed = Signal()
            def __init__(self):
                super().__init__()
                self.rows = [{"id":"one","text":"First note","tags":["Sprint"],"pinned":True},
                    {"id":"two","text":"Second note","projectKey":key_b,"pinned":False},
                    {"id":"old","text":"Unlinked legacy","pinned":False}]
                self.calls = []
                self.writes = []
            entries = Property("QVariantList",lambda self:self.rows,notify=changed)
            canRestore = Property(bool,lambda self:False,constant=True)
            @Slot(str,result=str)
            def projectKey(self,path):
                return {a:key_a,b:key_b}.get(path,"")
            @Slot(str,str,str,result=bool)
            def linkProject(self,identifier,path,key):
                self.calls.append(("link",identifier,path,key))
                self.rows=[dict(row,projectKey=key) if row["id"]==identifier else row for row in self.rows]
                self.changed.emit()
                return True
            @Slot(str,str,result=bool)
            def unlinkProject(self,identifier,key):
                self.calls.append(("unlink",identifier,key))
                self.rows=[{k:v for k,v in row.items() if k!="projectKey"} if row["id"]==identifier else row for row in self.rows]
                self.changed.emit()
                return True
            @Slot(str,"QVariantList",result=bool)
            def addTagged(self,text,tags):
                self.writes.append(("add",text,tags))
                self.rows.append({"id":"new","text":text,"tags":tags})
                self.changed.emit()
                return True
            @Slot(str,str,"QVariantList",result=bool)
            def editTagged(self,identifier,text,tags):
                self.writes.append(("edit",identifier,text,tags))
                self.rows=[dict(row,text=text,tags=tags) if row["id"]==identifier else row for row in self.rows]
                self.changed.emit()
                return True
        class Privacy(QObject):
            changed = Signal()
            private=False
            presenting=False
            clipboardPrivate = Property(bool,lambda self:self.private,notify=changed)
            presentationMode = Property(bool,lambda self:self.presenting,notify=changed)
        notes,privacy=NotesBoundary(),Privacy()
        self.engine.rootContext().setContextProperty("prizmaNotes",notes)
        self.engine.rootContext().setContextProperty("notchTools",privacy)
        def context(path):
            self.layouts.project={"path":path,"name":"inferred"} if path else {}
            self.layouts.projectChanged.emit()
            QTest.qWait(75)
        self.layouts.profile_rows=[{"id":"work","name":"Work","projects":[a,b]}]
        self.layouts.profilesChanged.emit()
        context(a)
        self.window.openNotes()
        QTest.qWait(350)
        page=self.find_item("notesPane")
        listing=self.find_item("noteList")
        self.assertEqual(listing.property("count"),3)
        self.assertFalse(self.find_item("noteProjectFilter").isVisible(),"inferred context alone cannot link")
        self.click("note0")
        self.assertFalse(self.find_item("noteProjectReview").isVisible())
        self.assertEqual(notes.calls,[])
        self.layouts.set_mode("work","")
        QTest.qWait(75)
        self.assertTrue(self.find_item("noteProjectFilter").isVisible())
        self.assertIn("First",self.find_item("noteActiveProjectLabel").property("text"))
        self.assertNotIn("/fixture",self.find_item("noteActiveProjectLabel").property("text"))
        self.click("noteProjectReview")
        self.assertTrue(self.find_item("noteProjectConfirm").isVisible())
        self.assertEqual(notes.calls,[],"review alone does not link")
        context(b)
        self.assertFalse(self.find_item("noteProjectConfirm").isVisible(),"changed context invalidates review")
        self.assertEqual(notes.calls,[])
        context(a)
        self.click("noteProjectReview")
        self.click("noteProjectCancel")
        self.assertEqual(notes.calls,[])
        self.click("noteProjectReview")
        self.capture("note-project-review")
        self.click("noteProjectConfirm")
        self.assertEqual(notes.calls,[("link","one",a,key_a)])
        self.assertEqual(notes.writes,[],"link changes metadata without saving the draft")
        self.assertEqual(notes.rows[0]["text"],"First note")
        self.assertTrue(self.find_item("noteProjectLabel0").isVisible())
        self.assertNotIn(key_a,self.find_item("noteProjectLabel0").property("text"))
        self.click("noteProjectFilter")
        self.assertEqual(listing.property("count"),1)
        self.find_item("noteQuery").setProperty("text","Sprint")
        QTest.qWait(70)
        self.assertEqual(listing.property("count"),1)
        self.find_item("noteQuery").setProperty("text","")
        context(b)
        self.assertEqual(page.property("projectFilter"),"")
        self.assertEqual(listing.property("count"),3,"scope never silently retargets")
        self.click("noteProjectFilter")
        self.assertEqual(listing.property("count"),1)
        self.click("note0")  # existing Second note selected, not a new link
        self.assertEqual(self.find_item("noteDraft").property("text"),"Second note")
        self.click("noteProjectReview")
        privacy.private=True
        privacy.changed.emit()
        QTest.qWait(100)
        self.assertFalse(self.find_item("noteProjectConfirm").isVisible())
        self.assertFalse(self.find_item("noteProjectFilter").isVisible())
        self.assertEqual(page.property("projectFilter"),"")
        self.assertEqual(notes.calls,[("link","one",a,key_a)])
        privacy.private=False
        privacy.changed.emit()
        QTest.qWait(75)
        self.click("noteProjectReview")
        self.click("noteProjectConfirm")
        self.assertEqual(notes.calls[-1],("unlink","two",key_b))
        self.assertNotIn("projectKey",notes.rows[1])
        self.assertEqual(notes.rows[0]["projectKey"],key_a)
        self.click("noteCancelEdit")
        self.click("noteProjectFilter")
        self.find_item("noteDraft").setProperty("text","New note")
        self.click("noteSave")
        self.assertNotIn("projectKey",notes.rows[-1],"new notes are never ambient-auto-linked")
        self.assertEqual(listing.property("count"),0)
        self.assertIn(self.find_item("noteEditorHint").property("text"),
            ("Yeni notlar tüm notlara kaydolur · Enter kaydeder","New notes go to All notes · Enter saves"))
        self.click("noteProjectFilter")
        self.assertEqual(listing.property("count"),4)
        privacy.presenting=True
        privacy.changed.emit()
        QTest.qWait(400)
        self.assertNotEqual(self.window.property("mode"),"notes")

    def test_notes_are_written_edited_and_taken_from_the_search(self):
        class NotesBoundary(QObject):
            changed = Signal()
            rows, back = [], None
            entries = Property("QVariantList", lambda self: self.rows, notify=changed)
            canRestore = Property(bool, lambda self: self.back is not None, notify=changed)

            @Slot(str, result=bool)
            def add(self, text):
                self.rows = [{"id": f"n{len(self.rows)}", "text": text.strip(), "pinned": False}] + self.rows
                self.changed.emit()
                return True

            @Slot(str, str, result=bool)
            def edit(self, identifier, text):
                self.rows = [dict(row, text=text) if row["id"] == identifier else row for row in self.rows]
                self.changed.emit()
                return True

            @Slot(str, result=bool)
            def remove(self, identifier):
                self.back = next(row for row in self.rows if row["id"] == identifier)
                self.rows = [row for row in self.rows if row["id"] != identifier]
                self.changed.emit()
                return True

            @Slot(result=bool)
            def restore(self):
                self.rows, self.back = [self.back] + self.rows, None
                self.changed.emit()
                return True
        notes = NotesBoundary()
        self.engine.rootContext().setContextProperty("prizmaNotes", notes)
        self.window.openNotes()
        QTest.qWait(450)
        for key in (Qt.Key_S, Qt.Key_U, Qt.Key_T):
            QTest.keyClick(self.window, key)
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(80)
        self.assertEqual([row["text"].lower() for row in notes.rows], ["sut"])
        self.click("notchTab-overview")
        QTest.qWait(400)
        self.assertEqual(self.find_item("overviewNote0").property("text").lower(), "sut", "today's page shows the latest notes")
        self.capture("overview-notes")
        self.click("notchTab-notes")
        QTest.qWait(400)
        self.click("note0")
        self.assertEqual(self.find_item("noteDraft").property("text").lower(), "sut")
        self.find_item("noteDraft").setProperty("text", "süt ve ekmek")
        self.click("noteSave")
        self.assertEqual([row["text"] for row in notes.rows], ["süt ve ekmek"])
        self.find_item("noteDraft").setProperty("text", "yarım kalan")
        self.window.setProperty("mode", "")
        QTest.qWait(450)
        self.assertEqual(notes.rows[0]["text"], "yarım kalan", "closing the page keeps what was typed")
        self.window.setProperty("mode", "search")
        QTest.qWait(400)
        for key in (Qt.Key_N, Qt.Key_O, Qt.Key_T, Qt.Key_Space, Qt.Key_S, Qt.Key_U):
            QTest.keyClick(self.window, key)
        QTest.qWait(120)
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(80)
        self.assertEqual(notes.rows[0]["text"].lower(), "su")
        self.assertEqual(self.window.property("mode"), "")

    def test_screen_tools_wait_for_the_page_and_report(self):
        class ScreenBoundary(QObject):
            colorCopied = Signal(str)
            textCopied = Signal(str)
            failed = Signal(str)
            calls = []

            @Slot()
            def pickColor(self):
                self.calls.append("color")

            @Slot()
            def copyText(self):
                self.calls.append("text")
        tools, privacy = self.keep = (ScreenBoundary(), ScreenPrivacyBoundary())
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.engine.rootContext().setContextProperty("prizmaScreenTools", tools)
        self.window.setProperty("mode", "record")
        QTest.qWait(400)
        self.click("deckColor")
        self.assertEqual((self.window.property("mode"), tools.calls), ("", []))
        QTest.qWait(450)
        self.assertEqual(tools.calls, ["color"])
        tools.colorCopied.emit("#FF8800")
        QTest.qWait(40)
        self.assertEqual(self.window.property("flashed").toVariant()["text"], "#FF8800 kopyalandı")
        self.window.copyScreenText()
        QTest.qWait(450)
        self.assertEqual(tools.calls, ["color", "text"])

    def test_dock_counts_unread_shows_progress_and_minimizes(self):
        class Feed(QObject):
            historyChanged = Signal()
            rows = []
            history = Property("QVariantList", lambda self: self.rows, notify=historyChanged)
        jobs, feed = JobsBoundary(), Feed()
        self.engine.rootContext().setContextProperty("prizmaJobs", jobs)
        self.engine.rootContext().setContextProperty("prizmaDesktopFeed", feed)
        self.layouts.extra_windows = [{"id": "chat", "app": "chat", "title": "Chat", "output": "DP-1", "active": False},
                                      {"id": "front", "app": "front", "title": "Front", "output": "DP-1", "active": True}]
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())

        def item(name):
            def walk(parent):
                for child in parent.childItems():
                    yield child
                    yield from walk(child)
            return next(child for child in walk(dock.contentItem()) if child.objectName() == name)
        try:
            dock.setProperty("availableWidth", 1200)
            dock.show()
            QTest.qWait(200)
            now = QDateTime.currentMSecsSinceEpoch()
            feed.rows = [{"source": "chat", "at": now + 50, "summary": "a"}, {"source": "Chat", "at": now + 60, "summary": "b"},
                         {"source": "front", "at": now + 60, "summary": "c"}, {"source": "chat", "at": 5, "summary": "old"}]
            feed.historyChanged.emit()
            QTest.qWait(50)
            self.assertEqual(item("dockEntry-chat").property("unread"), 2)
            self.assertEqual(item("dockEntry-front").property("unread"), 0, "what is in front is being read")
            jobs.totals = {"chat": 7}
            jobs.countsChanged.emit()
            self.assertEqual(item("dockEntry-chat").property("unread"), 7, "the program's own count wins")
            jobs.rows = [{"id": "launcher:application://chat.desktop", "title": "chat", "progress": 40, "icon": "folder", "started": 1, "detail": ""}]
            jobs.jobsChanged.emit()
            QTest.qWait(50)
            self.assertAlmostEqual(item("dockEntry-chat").property("working"), 0.4)
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                dock.grabWindow().save(f"{folder}/badge.png")
            for name, expected in (("front", ("minimize", "front")), ("chat", ("window", "chat"))):
                target = item("dockEntry-" + name)
                QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier,
                                 target.mapToScene(QPointF(target.width() / 2, target.height() / 2)).toPoint())
                QTest.qWait(60)
                self.assertEqual(self.layouts.navigation[-1], expected)
            self.window.setProperty("dockBadges", False)
            self.assertEqual(item("dockEntry-chat").property("unread"), 0)
        finally:
            self.window.setProperty("dockBadges", True)
            dock.close()
            dock.deleteLater()

    def test_dock_makes_way_and_returns_at_the_edge(self):
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            dock.show()
            QTest.mouseMove(dock, QPoint(2, 2))
            QTest.qWait(200)
            self.assertGreater(dock.property("inputArea").height(), 3)
            self.window.setProperty("dockAutoHide", True)
            self.layouts.over_dock = [dock.screen().name()]
            self.layouts.dockOutputsChanged.emit()
            QTest.qWait(700)
            self.assertTrue(dock.property("tucked"))
            self.assertEqual(dock.property("inputArea").height(), 3)
            QTest.mouseMove(dock, QPoint(dock.width() // 2, dock.height() - 1))
            QTest.qWait(420)
            self.assertFalse(dock.property("tucked"))
            self.assertEqual(dock.property("slide"), 0)
            self.layouts.over_dock = []
            self.layouts.dockOutputsChanged.emit()
            self.assertFalse(dock.property("tucked"))
            self.window.setProperty("dockAlwaysHide", True)
            QTest.mouseMove(dock, QPoint(2, 2))
            QTest.qWait(600)
            self.assertFalse(dock.property("tucked"), "allow time to cross the edge again")
            QTest.mouseMove(dock, QPoint(int(dock.property("inputArea").x()) + 16, dock.height() - 20))
            QTest.qWait(1050)
            self.assertFalse(dock.property("tucked"), "do not hide while choosing an icon")
            QTest.mouseMove(dock, QPoint(2, 2))
            QTest.qWait(1100)
            self.assertTrue(dock.property("tucked"))
            QTest.mouseMove(dock, QPoint(dock.width() // 2, dock.height() - 1))
            QTest.qWait(420)
            self.assertFalse(dock.property("tucked"))
        finally:
            self.window.setProperty("dockAlwaysHide", False)
            self.window.setProperty("dockAutoHide", False)
            dock.close()
            dock.deleteLater()

    def test_video_download_is_opt_in_and_keeps_downloads_default(self):
        class Downloads(QObject):
            changed = Signal()
            entries = Property("QVariantList", lambda self: [], notify=changed)
            watching = Property(bool, lambda self: True, lambda self, value: None, notify=changed)
        class Video(QObject):
            changed = Signal()
            active = False
            allowed = True
            calls = []
            available = Property(bool, lambda self: self.allowed, notify=changed)
            busy = Property(bool, lambda self: self.active, notify=changed)
            progress = Property(float, lambda self: 0.4, notify=changed)
            status = Property(str, lambda self: "Video indiriliyor…" if self.active else "", notify=changed)
            @Slot(str, bool, result=bool)
            def start(self, url, authorized):
                self.calls.append((url, authorized))
                self.active = True
                self.changed.emit()
                return True
            @Slot()
            def cancel(self):
                self.active = False
                self.changed.emit()
        downloads, video = Downloads(), Video()
        self.engine.rootContext().setContextProperty("prizmaDownloads", downloads)
        self.engine.rootContext().setContextProperty("prizmaVideoDownload", video)
        self.window.setProperty("mode", "downloads")
        QTest.qWait(250)
        self.assertTrue(self.find_item("downloadsGrid").isVisible())
        self.click("downloadsVideoTab")
        self.assertFalse(self.find_item("downloadsGrid").isVisible())
        self.capture("video-download-form")
        field = self.find_item("videoDownloadUrl")
        self.app.clipboard().setText("https://example.com/clip.mp4")
        self.click("videoDownloadPaste")
        self.assertEqual(field.property("text"), "https://example.com/clip.mp4")
        self.app.clipboard().clear()
        self.assertFalse(self.find_item("videoDownloadStart").isEnabled())
        self.assertEqual(video.calls, [])
        self.click("videoDownloadConsent")
        self.click("videoDownloadStart")
        self.assertEqual(video.calls, [("https://example.com/clip.mp4", True)])
        self.assertTrue(video.active)
        self.assertEqual(field.property("text"), "")
        self.capture("video-download-progress")
        self.click("videoDownloadCancel")
        self.assertFalse(video.active)
        video.allowed = False
        video.changed.emit()
        QTest.qWait(100)
        self.assertTrue(self.find_item("downloadsGrid").isVisible())
        self.assertFalse(self.find_item("downloadsVideoTab").isVisible())

        # Exercise the real dock entry point too: no notch mode change,
        # the form stays inside the dock-anchored popup.
        self.window.setProperty("mode", "")
        video.allowed = True
        video.changed.emit()
        hidden = self.window.property("dockHiddenParts")
        self.window.setDockPart("downloads", True)
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            dock.setProperty("availableWidth", 1560)
            dock.show()
            QTest.qWait(250)
            trigger = dock.findChild(QObject, "dockDownloads")
            self.assertTrue(trigger.isVisible())
            QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier,
                             trigger.mapToScene(QPointF(trigger.width()/2, trigger.height()/2)).toPoint())
            QTest.qWait(250)
            popup = dock.findChild(QObject, "dockReadingPopover")
            self.assertTrue(popup.property("visible"))
            self.assertEqual(popup.property("page"), "downloads")
            self.assertEqual(self.window.property("mode"), "")
            action = popup.findChild(QObject, "downloadsVideoTab")
            self.assertIsNotNone(action)
            QTest.mouseClick(action.window(), Qt.LeftButton, Qt.NoModifier,
                             action.mapToScene(QPointF(action.width()/2, action.height()/2)).toPoint())
            QTest.qWait(200)
            form = popup.findChild(QObject, "videoDownloadUrl")
            self.assertIsNotNone(form)
            self.assertTrue(form.isVisible())
            self.assertEqual(self.window.property("mode"), "")
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                form.window().grabWindow().save(f"{folder}/dock-video-download.png")
        finally:
            self.window.setProperty("dockHiddenParts", hidden)
            dock.close()
            dock.deleteLater()

    def test_downloads_open_and_go_to_the_trash(self):
        class Downloads(QObject):
            entriesChanged = Signal()
            calls, seen = [], False
            rows = [{"name": f"dosya {i}.zip", "path": f"/d/{i}", "url": f"file:///d/{i}", "folder": False, "size": 1048576 * (i + 1),
                     "at": 1798160000000, "icon": "application-zip", "picture": False} for i in range(7)]
            entries = Property("QVariantList", lambda self: self.rows, notify=entriesChanged)
            watching = Property(bool, lambda self: self.seen, lambda self, value: setattr(self, "seen", value))

            @Slot(str, result=bool)
            def open(self, path):
                self.calls.append(("open", path))
                return True

            @Slot(result=bool)
            def openFolder(self):
                return True

            @Slot(str, result=bool)
            def trash(self, path):
                self.calls.append(("trash", path))
                return True
        downloads = Downloads()
        self.engine.rootContext().setContextProperty("prizmaDownloads", downloads)
        self.window.setProperty("mode", "downloads")
        QTest.qWait(450)
        self.assertTrue(downloads.seen)
        cell = self.find_item("download1")
        middle = cell.mapToScene(QPointF(cell.width() / 2, cell.height() / 2)).toPoint()
        QTest.mouseMove(self.window, middle - QPoint(2, 0))
        QTest.mouseMove(self.window, middle)
        QTest.qWait(60)
        if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
            self.window.grabWindow().save(f"{folder}/downloads.png")
        self.click("downloadTrash1")
        self.click("download0")
        self.assertEqual(downloads.calls, [("trash", "/d/1"), ("open", "/d/0")])
        self.assertEqual(self.window.property("mode"), "")
        QTest.qWait(400)
        self.assertFalse(downloads.seen)

    def test_memory_app_reads_follow_warning_and_pane_privacy(self):
        class MemorySession(SessionBoundary):
            memoryAppsChanged = Signal()
            memoryApps = Property("QVariantList", lambda self: [
                {"name":"Synthetic Memory Fixture", "kib":1024, "processes":1}
            ], notify=memoryAppsChanged)

            def __init__(self):
                super().__init__()
                self.memory_reads = 0

            @Slot()
            def refreshMemoryApps(self):
                self.memory_reads += 1

        source, privacy = MemorySession(), ScreenPrivacyBoundary()
        self.engine.rootContext().setContextProperty("prizmaSession", source)
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.window.setProperty("flashed", None)
        healthy = {"totalKiB":100000, "availableKiB":50000}
        low = {"totalKiB":100000, "availableKiB":5000}

        self.window.checkSystem(low, 1000)
        self.assertEqual(source.memory_reads, 1)
        self.window.checkSystem(low, 2000)
        self.assertEqual(source.memory_reads, 1, "low memory must not scan every metrics tick")
        self.window.checkSystem(low, 8000)
        notice = self.window.property("flashed").toVariant()
        self.assertIn("Synthetic Memory Fixture", notice["text"])
        reads = source.memory_reads
        privacy.presenting = True
        privacy.changed.emit()
        self.assertIsNone(self.window.property("flashed"), "presentation immediately revokes name-bearing notice")
        privacy.presenting = False
        privacy.changed.emit()
        self.window.checkSystem(low, 9000)
        self.assertEqual(source.memory_reads, reads, "announced memory episode must stop background reads")

        self.window.checkSystem(healthy, 10000)
        privacy.presenting = True
        privacy.changed.emit()
        self.window.checkSystem(low, 11000)
        self.window.checkSystem(low, 18000)
        self.assertEqual(source.memory_reads, reads, "presentation must not request app names")
        privacy.presenting = False
        privacy.private = True
        privacy.changed.emit()
        self.window.checkSystem(healthy, 19000)
        self.window.checkSystem(low, 20000)
        self.window.checkSystem(low, 27000)
        self.assertEqual(source.memory_reads, reads, "private mode must not request app names")
        aggregate = self.window.property("flashed").toVariant()
        self.assertIn("Bellek", aggregate["text"])
        self.assertNotIn("Synthetic Memory Fixture", aggregate["text"])

        self.window.setProperty("mode", "metrics")
        QTest.qWait(400)
        self.assertEqual(self.find_item("memoryApps").property("count"), 0)
        self.assertEqual(source.memory_reads, reads, "private metrics pane must not request or display app names")
        privacy.private = False
        privacy.changed.emit()
        QTest.qWait(100)
        self.assertEqual(source.memory_reads, reads + 1, "re-enabled active pane starts a fresh request")
        self.assertEqual(self.find_item("memoryApps").property("count"), 1)
        self.window.setProperty("mode", "")
        QTest.qWait(5300)
        self.assertEqual(source.memory_reads, reads + 1, "closed pane must not poll")
        game = GameBoundary()
        self.engine.rootContext().setContextProperty("prizmaGame", game)
        game.set_manual(True)
        self.window.checkSystem(healthy, 28000)
        self.window.checkSystem(low, 29000)
        self.assertEqual(source.memory_reads, reads + 1, "game-suppressed warning must not scan app names")
        self.window.setProperty("flashed", None)

    def test_system_troubles_are_told_once(self):
        def tell(now, **changes):
            values = {"diskTotal": 500e9, "diskFree": 200e9, "totalKiB": 32e6, "availableKiB": 16e6, "cpuTemp": 60, **changes}
            self.window.setProperty("flashed", None)
            self.window.checkSystem(values, now)
            shown = self.window.property("flashed")
            return shown.toVariant()["text"] if shown is not None else None
        self.assertIsNone(tell(1000))
        self.assertIn("Disk doluyor", tell(2000, diskFree=9e9))
        self.assertIsNone(tell(3000, diskFree=9e9), "told once")
        self.assertIsNone(tell(4000))
        self.assertIn("Disk doluyor", tell(5000, diskFree=9e9), "and again after it had passed")
        self.assertIsNone(tell(6000, availableKiB=1e6))
        self.assertIn("Bellek", tell(13000, availableKiB=1e6))
        self.assertIsNone(tell(20000, cpuTemp=98))
        self.assertIsNone(tell(30000, cpuTemp=90), "a short peak is normal")
        self.assertIsNone(tell(40000, cpuTemp=98))
        self.assertIn("98", tell(71000, cpuTemp=98))
        self.window.setProperty("flashed", None)

    def test_dock_menu_places_the_window(self):
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            dock.show()
            QTest.qWait(200)

            def item(root, name):
                for child in root.childItems():
                    if child.objectName() == name:
                        return child
                    if (found := item(child, name)) is not None:
                        return found
            target = item(dock.contentItem(), "dockEntry-editor")
            spot = target.mapToScene(QPointF(target.width() / 2, target.height() / 2)).toPoint()
            QTest.mouseClick(dock, Qt.RightButton, Qt.NoModifier, spot)
            QTest.qWait(250)
            menu = dock.findChild(QObject, "dockProjectPinMenu")
            window = menu.property("contentItem").window()
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                window.grabWindow().save(f"{folder}/dockmenu.png")
            button = item(window.contentItem(), "dockPlace-snap-left")
            QTest.mouseClick(window, Qt.LeftButton, Qt.NoModifier,
                             button.mapToScene(QPointF(button.width() / 2, button.height() / 2)).toPoint())
            QTest.qWait(150)
            self.assertEqual(self.layouts.navigation[-1][-2:], ("half", "left"))
            self.assertFalse(menu.property("visible"))
        finally:
            dock.close()
            dock.deleteLater()

    def test_dock_output_appearance_isolated_named_screens(self):
        # Run with QT_QPA_PLATFORM=offscreen:configfile=<repo>/tests/fixtures/dock-output-screens.json
        screens = {screen.name(): screen for screen in self.app.screens()}
        if not {"DP-1", "DP-2"}.issubset(screens):
            if os.environ.get("PRIZMA_REQUIRE_NAMED_SCREENS") == "1":
                self.fail("named-screen fixture required; Qt reported " + repr(sorted(screens)))
            self.skipTest("requires named isolated Qt offscreen screens fixture")
        self.desktop.set_outputs(["DP-1", "DP-2"])
        privacy = ScreenPrivacyBoundary()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.window.setProperty("dockSize", 80)
        self.window.setProperty("custom", "{}")
        previous = self.window.property("dockOutputProfileStore")
        try:
            self.window.setProperty("dockOutputProfileStore", "")
            component = QQmlComponent(self.engine, QUrl.fromLocalFile(
                str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
            self.component = component
            first = component.createWithInitialProperties({"island": self.window})
            second = component.createWithInitialProperties({"island": self.window})
            for dock in (first, second):
                self.assertIsNotNone(dock, component.errorString())
                self.addCleanup(dock.deleteLater)
                self.addCleanup(dock.close)
            first.setScreen(screens["DP-1"])
            second.setScreen(screens["DP-2"])
            first.show()
            second.show()
            QTest.qWait(160)
            self.assertEqual(first.screen().name(), "DP-1")
            self.assertEqual(second.screen().name(), "DP-2")
            self.assertEqual(first.property("unit"), .8)
            self.assertEqual(second.property("unit"), .8)
            self.window.requestActivate()
            self.window.setProperty("mode", "appearance")
            QTest.qWait(300)
            self.click("settingsSection2")
            self.click("dockOutputProfileChoice")
            QTest.keyClick(self.window, Qt.Key_Down)
            QTest.keyClick(self.window, Qt.Key_Return)
            QTest.qWait(120)
            size = self.find_item("dockOutputSize")
            self.assertTrue(size.isEnabled())
            size.forceActiveFocus()
            QTest.keyClick(self.window, Qt.Key_Right)
            QTest.qWait(100)
            gap = self.find_item("dockOutputGap")
            gap.forceActiveFocus()
            QTest.keyClick(self.window, Qt.Key_Right)
            QTest.qWait(100)
            def center(dock, object_name):
                item = dock.findChild(QObject, object_name)
                return item.mapToScene(QPointF(item.width()/2,item.height()/2)).x()
            self.assertFalse(first.property("groupOverride"))
            self.assertFalse(second.property("groupOverride"))
            self.click("dockOutputGroupLeft-clock")
            self.window.requestActivate()
            self.find_item("dockOutputGroupLeft-clock").forceActiveFocus()
            QTest.qWait(80)
            QTest.keyClick(self.window, Qt.Key_Space)
            QTest.qWait(100)
            self.assertTrue(self.find_item("dockOutputGroupLeft-clock").hasActiveFocus())
            QTest.keyClick(self.window, Qt.Key_Space)
            QTest.qWait(120)
            self.assertEqual(first.property("effectiveGroupOrder"), "clock,apps,status,tray")
            self.assertTrue(first.property("customGroups"))
            self.assertFalse(second.property("groupOverride"))
            self.assertLess(center(first,"dockClock"),center(first,"dockStart"))
            self.assertGreater(center(second,"dockClock"),center(second,"dockStart"))
            first.setProperty("availableWidth", 200)
            QTest.qWait(100)
            self.assertTrue(first.property("groupOrderDeferred"))
            self.assertEqual(first.property("tailWidth"), 0)
            self.assertFalse(second.property("groupOrderDeferred"))
            first.setProperty("availableWidth", 976)
            QTest.qWait(100)
            self.assertTrue(first.property("customGroups"))
            self.window.customize("dockGroupOrder", "apps,clock,status,tray")
            QTest.qWait(100)
            self.assertEqual(first.property("effectiveGroupOrder"), "clock,apps,status,tray")
            self.assertEqual(second.property("effectiveGroupOrder"), "apps,clock,status,tray")
            self.assertGreater(center(second,"dockClock"),center(second,"dockStart"))
            # Use the actual connector-specific dropdown, starting at the
            # inherited centre. Both actual offscreen QScreens have named geometry.
            def assert_place(dock, side):
                self.assertEqual(dock.property("place"), side)
                geometry=dock.screen().geometry()
                offset=0 if side=="left" else geometry.width()-dock.width() if side=="right" else (geometry.width()-dock.width())/2
                self.assertAlmostEqual(dock.x(), geometry.x()+offset, delta=1)
            assert_place(first, "centre")
            assert_place(second, "centre")
            self.click("dockOutputAlignment")
            QTest.keyClick(self.window, Qt.Key_Up)
            QTest.keyClick(self.window, Qt.Key_Return)
            QTest.qWait(120)
            assert_place(first, "left")
            assert_place(second, "centre")
            self.window.customize("dockPlace", "right")
            QTest.qWait(120)
            assert_place(first, "left")
            assert_place(second, "right")
            def assert_edge(dock, top):
                self.assertEqual(dock.property("atTop"), top)
                geometry=dock.screen().geometry()
                self.assertAlmostEqual(dock.y(),geometry.y() if top else geometry.y()+dock.screen().availableGeometry().height()-dock.height(),delta=1)
            assert_edge(first,False)
            assert_edge(second,False)
            self.click("dockOutputEdge")
            QTest.keyClick(self.window, Qt.Key_Down)
            QTest.keyClick(self.window, Qt.Key_Return)
            QTest.qWait(120)
            assert_edge(first,True)
            assert_edge(second,False)
            self.window.customize("dockTop",True)
            QTest.qWait(100)
            assert_edge(first,True)
            assert_edge(second,True)
            self.window.customize("dockTop",False)
            QTest.qWait(100)
            assert_edge(first,True)
            assert_edge(second,False)
            assert_place(first,"left")
            assert_place(second,"right")
            # The Linux Wayland event filter consumes this exact background
            # function on popup Show; check the actual menu's local anchor.
            def open_reading(dock, top):
                reading=dock.findChild(QObject,"dockClock")
                QTest.mouseClick(dock,Qt.RightButton,Qt.NoModifier,
                    reading.mapToScene(QPointF(reading.width()/2,reading.height()/2)).toPoint())
                QTest.qWait(100)
                menu=dock.findChild(QObject,"dockReadingMenu")
                self.assertTrue(menu.property("visible"))
                anchor=menu.property("parent")
                offset=anchor.height()+8 if top else -menu.property("implicitHeight")-8
                point=menu.property("background").popupPlace()
                self.assertAlmostEqual(point.y(),anchor.mapToScene(QPointF(0,offset)).y(),delta=1)
                return menu
            popup=open_reading(first,True)
            self.window.customize("dockTop",True)
            QTest.qWait(100)
            self.assertTrue(popup.property("visible"),"global change on the other dock must not close unchanged local popup")
            self.window.customize("dockTop",False)
            QTest.qWait(100)
            self.assertTrue(popup.property("visible"))
            target=first.property("visualProfile").toVariant()["target"]
            self.assertTrue(self.window.setDockOutputPreference(target,"edge","bottom"))
            QTest.qWait(120)
            self.assertFalse(popup.property("visible"),"a moved dock must not leave its old popup at the previous edge")
            popup=open_reading(first,False)
            popup.close()
            self.assertTrue(self.window.setDockOutputPreference(target,"edge","top"))
            QTest.qWait(100)
            self.window.requestActivate()
            first.setProperty("availableWidth",200)
            QTest.qWait(100)
            self.assertTrue(first.property("groupOrderDeferred"))
            self.assertFalse(second.property("groupOrderDeferred"))
            assert_edge(first,True)
            assert_edge(second,False)
            first.setProperty("availableWidth",976)
            self.window.setProperty("dockAutoHide",True)
            self.layouts.covered=["DP-2"]
            self.layouts.coveredOutputsChanged.emit()
            self.layouts.over_dock=["DP-1:left"]
            self.layouts.dockOutputsChanged.emit()
            QTest.qWait(100)
            self.assertFalse(first.property("inTheWay"),"this dock watches only the local top edge")
            self.assertFalse(second.property("inTheWay"),"bottom dock ignores top coverage on its own screen")
            self.layouts.covered=["DP-1"]
            self.layouts.coveredOutputsChanged.emit()
            self.layouts.over_dock=[]
            self.layouts.dockOutputsChanged.emit()
            QTest.mouseMove(first,QPoint(2,first.height()-2))
            QTest.qWait(1100)
            self.assertTrue(first.property("tucked"))
            self.assertFalse(second.property("tucked"))
            self.assertEqual(first.property("inputArea").y(),0)
            self.assertEqual(first.property("inputArea").height(),3)
            QTest.mouseMove(first,QPoint(first.width()//2,1))
            QTest.qWait(420)
            self.assertFalse(first.property("tucked"),"hover on the selected top edge summons the dock")
            self.layouts.covered=[]
            self.layouts.coveredOutputsChanged.emit()
            self.layouts.over_dock=["DP-2:right"]
            self.layouts.dockOutputsChanged.emit()
            QTest.mouseMove(second,QPoint(2,2))
            QTest.qWait(1100)
            self.assertFalse(first.property("tucked"))
            self.assertTrue(second.property("tucked"))
            self.assertEqual(second.property("inputArea").y(),second.height()-3)
            self.layouts.over_dock=[]
            self.layouts.dockOutputsChanged.emit()
            self.window.setProperty("dockAutoHide",False)
            QTest.qWait(100)
            self.window.requestActivate()
            # Dock interaction can close the settings pane; reopen its existing
            # selected connector before exercising private/safe-mode controls.
            self.window.setProperty("mode","appearance")
            QTest.qWait(300)
            self.click("settingsSection2")
            choice=self.find_item("dockOutputProfileChoice")
            if choice.property("currentIndex") != 1:
                self.click("dockOutputProfileChoice")
                QTest.keyClick(self.window,Qt.Key_Down)
                QTest.keyClick(self.window,Qt.Key_Return)
                QTest.qWait(100)
            size=self.find_item("dockOutputSize")
            self.assertTrue(size.isEnabled())
            stored = json.loads(self.window.property("dockOutputProfileStore"))
            self.assertEqual(stored["entries"][0]["name"], "DP-1")
            self.assertEqual(stored["entries"][0]["alignment"], "left")
            self.assertEqual(stored["entries"][0]["edge"], "top")
            target=stored["entries"][0]
            target={key:target[key] for key in ("name","manufacturer","model")}
            for field in ("private","presenting"):
                setattr(privacy, field, True)
                privacy.changed.emit()
                QTest.qWait(80)
                self.assertFalse(self.find_item("dockOutputAlignment").isEnabled())
                self.assertFalse(self.find_item("dockOutputEdge").isEnabled())
                self.assertFalse(self.window.setDockOutputPreference(target,"alignment","centre"))
                self.assertFalse(self.window.setDockOutputPreference(target,"edge","bottom"))
                self.assertFalse(self.window.resetDockOutputProfiles())
                self.assertEqual(json.loads(self.window.property("dockOutputProfileStore")), stored)
                setattr(privacy, field, False)
                privacy.changed.emit()
                QTest.qWait(80)
            self.assertFalse(self.window.setDockOutputPreference(dict(target,model="Replacement"),"alignment","centre"))
            self.assertFalse(self.window.setDockOutputPreference(dict(target,model="Replacement"),"edge","bottom"))
            self.assertEqual(stored["entries"][0]["groupOrder"], "clock,apps,status,tray")
            self.assertEqual(stored["entries"][0]["size"], 81)
            self.assertEqual(stored["entries"][0]["gap"], 3)
            self.assertAlmostEqual(first.property("unit"), .81)
            self.assertEqual(first.property("iconRoom"), 3)
            self.assertAlmostEqual(second.property("unit"), .8)
            self.assertEqual(second.property("iconRoom"), 2)
            self.click("dockOutputEdge")
            QTest.keyClick(self.window,Qt.Key_Escape)
            QTest.qWait(100)
            self.capture("dock-output-settings")
            self.engine.rootContext().setContextProperty("prizmaSafeMode", True)
            QTest.qWait(120)
            assert_place(first,"centre")
            assert_place(second,"centre")
            assert_edge(first,False)
            assert_edge(second,False)
            self.assertFalse(self.window.setDockOutputPreference(target,"alignment","right"))
            self.assertFalse(self.window.setDockOutputPreference(target,"edge","top"))
            self.assertFalse(self.window.resetDockOutputProfiles())
            self.assertEqual(json.loads(self.window.property("dockOutputProfileStore")),stored)
            self.engine.rootContext().setContextProperty("prizmaSafeMode", False)
            QTest.qWait(120)
            assert_place(first,"left")
            assert_place(second,"right")
            assert_edge(first,True)
            assert_edge(second,False)
            self.window.setProperty("dockSize", 95)
            self.window.customize("dockGap", 6)
            self.assertAlmostEqual(first.property("unit"), .81)
            self.assertEqual(first.property("iconRoom"), 3)
            self.assertAlmostEqual(second.property("unit"), .95)
            self.assertEqual(second.property("iconRoom"), 6)
            QTest.qWait(350)  # settle the existing dock layout after both size and gap change
            self.grab(first, "dock-output-first")
            self.grab(second, "dock-output-second")
            self.desktop.set_outputs(["DP-1", "DP-1", "DP-2"])
            QTest.qWait(100)
            self.assertAlmostEqual(first.property("unit"), .95, "ambiguity must use global size")
            self.assertEqual(first.property("iconRoom"), 6)
            self.assertFalse(size.isEnabled())
            self.assertFalse(self.find_item("dockOutputAlignment").isEnabled())
            self.assertFalse(self.find_item("dockOutputEdge").isEnabled())
            self.assertFalse(self.window.setDockOutputPreference(target,"alignment","centre"))
            self.assertFalse(self.window.setDockOutputPreference(target,"edge","top"))
            assert_edge(first,False)
            assert_edge(second,False)
            assert_place(first, "right")
            assert_place(second, "right")
            self.assertEqual(first.property("effectiveGroupOrder"), "apps,clock,status,tray")
            self.assertFalse(self.find_item("dockOutputGroupLeft-clock").isEnabled())
            self.assertEqual(json.loads(self.window.property("dockOutputProfileStore")), stored)
            self.desktop.set_outputs(["DP-2"])
            QTest.qWait(80)
            self.assertAlmostEqual(first.property("unit"), .95)
            self.assertEqual(first.property("effectiveGroupOrder"), "apps,clock,status,tray")
            self.desktop.set_outputs(["DP-1", "DP-2"])
            QTest.qWait(100)
            self.assertAlmostEqual(first.property("unit"), .81)
            self.assertEqual(first.property("iconRoom"), 3)
            self.assertTrue(size.isEnabled())
            assert_place(first, "left")
            assert_place(second, "right")
            assert_edge(first,True)
            assert_edge(second,False)
            self.assertEqual(first.property("effectiveGroupOrder"), "clock,apps,status,tray")

            # The actual resize grip alters only a pre-existing local size.
            line = first.findChild(QObject, "dockResizer")
            point = line.mapToScene(QPointF(line.width()/2,line.height()/2)).toPoint()
            QTest.mousePress(first, Qt.LeftButton, Qt.NoModifier, point)
            QTest.qWait(110)
            start = line.mapToScene(QPointF(line.width()/2,line.height()/2)).toPoint()
            QTest.mouseMove(first, start + QPoint(0,1))
            QTest.mouseMove(first, start + QPoint(0,8))
            QTest.mouseRelease(first, Qt.LeftButton, Qt.NoModifier, start + QPoint(0,8))
            QTest.qWait(100)
            self.assertNotEqual(json.loads(self.window.property("dockOutputProfileStore"))["entries"][0]["size"], 81)
            self.assertEqual(self.window.property("dockSize"), 95)
            self.assertAlmostEqual(second.property("unit"), .95)
            self.window.requestActivate()
            self.click("dockOutputEdgeReset")
            QTest.qWait(100)
            assert_edge(first,False)
            assert_edge(second,False)
            edge_reset=json.loads(self.window.property("dockOutputProfileStore"))["entries"][0]
            self.assertNotIn("edge",edge_reset)
            self.assertEqual(edge_reset["alignment"],"left")
            self.assertEqual(edge_reset["gap"],3)
            self.assertEqual(edge_reset["groupOrder"],"clock,apps,status,tray")
            self.assertIsNotNone(edge_reset["size"])
            self.click("dockOutputAlignmentReset")
            QTest.qWait(80)
            assert_place(first, "right")
            assert_place(second, "right")
            entry=json.loads(self.window.property("dockOutputProfileStore"))["entries"][0]
            self.assertNotIn("alignment", entry)
            self.assertEqual(entry["gap"],3)
            self.assertEqual(entry["groupOrder"],"clock,apps,status,tray")
            self.assertIsNotNone(entry["size"])
            self.click("dockOutputSizeReset")
            self.assertAlmostEqual(first.property("unit"), .95)
            self.assertEqual(first.property("iconRoom"), 3)
            self.click("dockOutputGroupReset")
            self.assertEqual(first.property("effectiveGroupOrder"), "apps,clock,status,tray")
            self.assertEqual(second.property("effectiveGroupOrder"), "apps,clock,status,tray")
            self.assertEqual(first.property("iconRoom"), 3, "reset group order must preserve local gap")
            self.assertNotIn("groupOrder",json.loads(self.window.property("dockOutputProfileStore"))["entries"][0])
            self.click("dockOutputResetAll")
            self.assertEqual(first.property("iconRoom"), 6)
            self.assertEqual(json.loads(self.window.property("dockOutputProfileStore"))["entries"], [])
            self.assertNotIn("dockOutputProfileStore", self.window.currentLook("").toVariant()["look"])

            # The production DockManager consumes these policy-change signals
            # to map/unmap the selected QQuickWindow. The offscreen fixture
            # has no native manager, so mirror only that visibility boundary.
            def sync_visibility(dock):
                dock.setVisible(not dock.property("outputHidden") and not dock.property("fullscreenHidden"))
            for dock in (first,second):
                dock.outputHiddenChanged.connect(lambda d=dock: sync_visibility(d))
                dock.fullscreenHiddenChanged.connect(lambda d=dock: sync_visibility(d))
            targets=self.window.property("dockOutputTargets").toVariant()
            a,b=(next(row for row in targets if row["name"]==name) for name in ("DP-1","DP-2"))
            self.assertFalse(self.window.setDockOutputPreference(a,"visibility","hide"),"single-dock mode cannot hide its only dock")
            self.assertFalse(self.find_item("dockOutputVisibility").isEnabled())
            self.window.setProperty("dockOnAllOutputs",True)
            QTest.qWait(100)
            self.assertTrue(self.find_item("dockOutputVisibility").isEnabled())
            self.assertTrue(self.window.setDockOutputPreference(a,"alignment","left"))
            self.assertTrue(self.window.setDockOutputPreference(a,"edge","top"))
            self.assertTrue(self.window.setDockOutputPreference(a,"gap",5))
            self.assertTrue(self.window.setDockOutputPreference(a,"groupOrder","clock,apps,status,tray"))
            # A popup on the hidden target must close; second dock still mapped.
            popup=open_reading(first,True)
            self.assertTrue(self.window.setDockOutputPreference(a,"visibility","hide"))
            QTest.qWait(120)
            self.assertFalse(popup.property("visible"))
            self.assertTrue(first.property("outputHidden"))
            self.assertFalse(first.isVisible())
            self.assertFalse(second.property("outputHidden"))
            self.assertTrue(second.isVisible())
            self.assertFalse(self.window.setDockOutputPreference(b,"visibility","hide"),"last visible dock cannot be hidden")
            self.window.requestActivate()
            self.window.setProperty("mode","appearance")
            QTest.qWait(300)
            self.click("settingsSection2")
            choice=self.find_item("dockOutputProfileChoice")
            if choice.property("currentIndex") != 1:
                self.click("dockOutputProfileChoice")
                QTest.keyClick(self.window,Qt.Key_Down)
                QTest.keyClick(self.window,Qt.Key_Return)
                QTest.qWait(100)
            self.click("dockOutputVisibility") # explicit restore while first dock is hidden
            QTest.qWait(100)
            self.assertTrue(first.isVisible())
            self.assertTrue(second.isVisible())
            entry=json.loads(self.window.property("dockOutputProfileStore"))["entries"][0]
            self.assertNotIn("visibility",entry)
            self.assertEqual(entry["alignment"],"left")
            self.assertEqual(entry["edge"],"top")
            self.assertEqual(entry["gap"],5)
            self.assertEqual(entry["groupOrder"],"clock,apps,status,tray")
            self.click("dockOutputVisibility") # actual UI hide
            QTest.qWait(100)
            self.assertFalse(first.isVisible())
            self.assertTrue(second.isVisible())
            self.capture("dock-output-visibility")
            saved=self.window.property("dockOutputProfileStore")
            # A temporary fullscreen on the remaining visible output composes
            # with local hide (the global fullscreen rule remains unchanged).
            self.layouts.extra_windows=[{"id":"fixture-game","app":"game","output":"DP-2",
                "fullscreen":True,"isCurrent":True,"minimized":False}]
            # The real KWin boundary exposes the authoritative fullscreen
            # output list. The dock intentionally no longer guesses from a
            # window row when this property exists.
            self.layouts.fullscreen = ["DP-2"]
            self.layouts.fullscreenOutputsChanged.emit()
            self.layouts.windowMenuChanged.emit()
            QTest.qWait(100)
            self.assertTrue(second.property("fullscreenHidden"))
            self.assertFalse(second.isVisible())
            self.assertTrue(first.property("outputHidden"))
            self.layouts.extra_windows=[]
            self.layouts.fullscreen = []
            self.layouts.fullscreenOutputsChanged.emit()
            self.layouts.windowMenuChanged.emit()
            QTest.qWait(100)
            self.assertTrue(second.isVisible())
            self.assertFalse(first.isVisible())
            self.assertEqual(self.window.property("dockOutputProfileStore"),saved)
            self.assertFalse(self.window.setDockOutputPreference(dict(a,model="replacement"),"visibility",None))
            self.window.setProperty("dockOnAllOutputs",False)
            QTest.qWait(100)
            self.assertTrue(first.isVisible(),"single dock ignores remembered hide")
            self.assertTrue(self.find_item("dockOutputVisibility").isEnabled(),"restore still reachable")
            self.assertIn("askıda",self.find_item("dockOutputVisibilityHint").property("text"))
            self.window.setProperty("dockOnAllOutputs",True)
            QTest.qWait(100)
            self.assertFalse(first.isVisible())
            self.desktop.set_outputs(["DP-1"])
            QTest.qWait(100)
            self.assertTrue(first.isVisible(),"unplugging last unhidden output restores it")
            self.desktop.set_outputs(["DP-1","DP-1","DP-2"])
            QTest.qWait(100)
            self.assertTrue(first.isVisible(),"ambiguous connector never hidden")
            self.assertFalse(self.window.setDockOutputPreference(a,"visibility","hide"))
            self.desktop.set_outputs(["DP-1","DP-2"])
            QTest.qWait(100)
            self.assertFalse(first.isVisible())
            self.assertTrue(second.isVisible())
            for field in ("private","presenting"):
                setattr(privacy,field,True)
                privacy.changed.emit()
                QTest.qWait(90)
                self.assertFalse(self.window.setDockOutputPreference(a,"visibility",None))
                self.assertFalse(self.window.setDockOutputPreference(b,"visibility","hide"))
                self.assertEqual(self.window.property("dockOutputProfileStore"),saved)
                setattr(privacy,field,False)
                privacy.changed.emit()
                QTest.qWait(90)
            self.engine.rootContext().setContextProperty("prizmaSafeMode",True)
            QTest.qWait(120)
            self.assertTrue(first.isVisible())
            self.assertTrue(second.isVisible())
            self.assertFalse(self.window.setDockOutputPreference(a,"visibility",None))
            self.engine.rootContext().setContextProperty("prizmaSafeMode",False)
            QTest.qWait(120)
            self.assertFalse(first.isVisible())
            self.assertTrue(second.isVisible())
            self.assertEqual(self.window.property("dockOutputProfileStore"),saved)
            # A manually stored valid all-hidden preference is never allowed to
            # blank every dock. It remains editable, rather than being erased.
            all_hidden=json.loads(saved)
            all_hidden["entries"].append({**b,"size":None,"gap":None,"visibility":"hide"})
            self.window.setProperty("dockOutputProfileStore",json.dumps(all_hidden))
            QTest.qWait(100)
            self.assertTrue(first.isVisible())
            self.assertTrue(second.isVisible())
            self.assertTrue(first.property("visualProfile").toVariant()["localVisibility"])
            self.assertEqual(json.loads(self.window.property("dockOutputProfileStore")),all_hidden)
            self.assertTrue(self.window.resetDockOutputProfiles())
            self.assertTrue(first.isVisible())
            self.assertTrue(second.isVisible())
        finally:
            self.window.setProperty("dockOnAllOutputs",False)
            self.layouts.extra_windows=[]
            self.layouts.windowMenuChanged.emit()
            self.engine.rootContext().setContextProperty("prizmaSafeMode", False)
            self.window.setProperty("dockAutoHide",False)
            self.layouts.covered=[]
            self.layouts.coveredOutputsChanged.emit()
            self.layouts.over_dock=[]
            self.layouts.dockOutputsChanged.emit()
            self.window.setProperty("dockOutputProfileStore", previous)

    def test_safe_dock_size_uses_default_and_preserves_local_and_global_preferences(self):
        before = {key:self.window.property(key) for key in ("dockSize", "dockOutputProfileStore")}
        # Invalid local data and an extreme legacy global size must not drive
        # or be rewritten by the plain recovery appearance.
        raw = "invalid-output-preference"
        dock = None
        try:
            self.window.setProperty("dockSize", 999)
            self.window.setProperty("dockOutputProfileStore", raw)
            self.engine.rootContext().setContextProperty("prizmaSafeMode", True)
            component = QQmlComponent(self.engine, QUrl.fromLocalFile(
                str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
            dock = component.createWithInitialProperties({"island": self.window})
            self.assertIsNotNone(dock, component.errorString())
            dock.show()
            QTest.qWait(160)
            self.assertTrue(self.window.property("safeMode"))
            self.assertAlmostEqual(dock.property("unit"), .8)
            line = dock.findChild(QObject, "dockResizer")
            self.assertFalse(line.property("enabled"))
            point = line.mapToScene(QPointF(line.width()/2, line.height()/2)).toPoint()
            QTest.mouseDClick(dock, Qt.LeftButton, Qt.NoModifier, point)
            QTest.qWait(70)
            self.assertEqual(self.window.property("dockSize"), 999)
            self.assertEqual(self.window.property("dockOutputProfileStore"), raw)
            self.window.requestActivate()
            self.window.setProperty("mode","appearance")
            QTest.qWait(260)
            self.click("settingsSection2")
            size = self.find_item("dockSizeSlider")
            self.assertFalse(size.isEnabled())
            self.assertEqual(size.property("value"),80)
            self.engine.rootContext().setContextProperty("prizmaSafeMode", False)
            QTest.qWait(90)
            self.assertAlmostEqual(dock.property("unit"),1.3)
            self.assertTrue(line.property("enabled"))
            self.assertTrue(size.isEnabled())
            self.assertEqual(self.window.property("dockSize"),999)
            self.assertEqual(self.window.property("dockOutputProfileStore"),raw)
        finally:
            self.engine.rootContext().setContextProperty("prizmaSafeMode", False)
            if dock:
                dock.close()
                dock.deleteLater()
            for key,value in before.items(): self.window.setProperty(key,value)

    def test_dock_size_follows_the_dragged_line(self):
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            dock.show()
            QTest.qWait(160)
            line = dock.findChild(QObject, "dockSeparator").childItems()[0]

            def place():
                return line.mapToScene(QPointF(line.width() / 2, line.height() / 2)).toPoint()
            initial = dock.property("trayExtent")
            QTest.mousePress(dock, Qt.LeftButton, Qt.NoModifier, place())
            QTest.qWait(110)
            bottom = dock.height()
            start = place()
            QTest.mouseMove(dock, start + QPoint(0, 1))  # Where the drag is measured from.
            QTest.mouseMove(dock, start + QPoint(0, 10))
            QTest.qWait(40)
            self.assertAlmostEqual(self.window.property("dockSize"), 80, delta=1)
            self.assertEqual(dock.height(), bottom, "the window stays still while the size changes")
            QTest.mouseMove(dock, start + QPoint(0, 60))
            self.assertEqual(self.window.property("dockSize"), 60)
            QTest.mouseRelease(dock, Qt.LeftButton, Qt.NoModifier, start + QPoint(0, 60))
            QTest.qWait(60)
            self.assertLess(dock.property("trayExtent"), initial)
            self.assertEqual(dock.property("inputArea").bottom(), dock.height())
            QTest.mouseDClick(dock, Qt.LeftButton, Qt.NoModifier, place())
            self.assertEqual(self.window.property("dockSize"), 80)
        finally:
            dock.close()
            dock.deleteLater()

    def test_reminder_is_typed_shown_once_and_removed(self):
        planner = PlannerBoundary()
        self.engine.rootContext().setContextProperty("prizmaPlanner", planner)
        self.window.setProperty("mode", "search")
        QTest.qWait(400)
        for letter in "20 dk sonra su":
            QTest.keyClick(self.window, letter)
        QTest.qWait(150)
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(80)
        self.assertEqual(planner.rows[0]["title"], "su")
        self.assertAlmostEqual(planner.rows[0]["at"], QDateTime.currentMSecsSinceEpoch() + 1200000, delta=5000)
        self.window.setProperty("flashed", None)
        planner.rows = [dict(planner.rows[0], at=QDateTime.currentMSecsSinceEpoch() + 300)]
        planner.eventsChanged.emit()
        QTest.qWait(1100)
        self.assertEqual(self.window.property("flashed").toVariant()["text"], "su")
        self.click("activityIsland")
        self.assertIsNone(self.window.property("flashed"))
        self.assertEqual(self.window.property("mode"), "")
        QTest.qWait(4100)
        self.assertEqual(planner.rows, [], "a shown reminder is done")

    def test_recording_shows_its_time_and_stops_from_the_island(self):
        class Recorder(QObject):
            recordingChanged = Signal()
            saved = Signal(str)
            failed = Signal(str)
            began, calls = 0, []
            available = Property(bool, lambda self: True, constant=True)
            recording = Property(bool, lambda self: self.began > 0, notify=recordingChanged)
            startedAt = Property("qlonglong", lambda self: self.began, notify=recordingChanged)

            @Slot(str, bool, bool)
            def start(self, output, sound, microphone):
                self.calls.append((sound, microphone))
                self.began = QDateTime.currentMSecsSinceEpoch() - 65000
                self.recordingChanged.emit()

            @Slot()
            def stop(self):
                self.calls.append("stop")
                self.began = 0
                self.recordingChanged.emit()

            @Slot(str, result=bool)
            def open(self, file):
                self.calls.append(("open", file))
                return False
        recorder = Recorder()
        self.engine.rootContext().setContextProperty("prizmaRecorder", recorder)
        self.window.setProperty("mode", "record")
        QTest.qWait(450)
        self.click("recordMicrophone")
        if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
            self.window.grabWindow().save(f"{folder}/record.png")
        self.click("recordToggle")
        self.assertEqual((self.window.property("mode"), recorder.calls), ("", []), "the page folds away first")
        QTest.qWait(700)
        self.assertEqual(recorder.calls, [(True, True)])
        self.assertIn(self.window.property("recordTime"), ("1:04", "1:05", "1:06"))
        if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
            self.window.grabWindow().save(f"{folder}/recording.png")
        self.click("islandRecording")
        self.assertEqual(recorder.calls[-1], "stop")
        recorder.saved.emit("file:///gone.mp4")
        QTest.qWait(300)
        self.click("activityIsland")
        self.assertEqual(recorder.calls[-1], ("open", "file:///gone.mp4"))
        self.assertEqual(self.window.property("flashed").toVariant()["text"], "Kayıt artık yerinde değil")
        self.window.setProperty("flashed", None)
        self.assertFalse(self.find_item("islandRecording").isVisible())
        self.window.setProperty("recordMicrophone", False)

    def test_mixer_sets_and_mutes_each_program(self):
        studio = StudioBoundary()
        studio.state = {"apps": [], "streams": [], "outputs": [{"name": "a", "label": "Hoparlör"}, {"name": "b", "label": "Kulaklık"}], "output": "a",
                        "players": [{"key": "spotify", "name": "Spotify", "app": "Spotify", "volume": 31, "muted": False, "indexes": [7, 9]}]}
        self.engine.rootContext().setContextProperty("prizmaDeviceStudio", studio)
        self.window.setProperty("mode", "mixer")
        QTest.qWait(450)
        self.assertTrue(studio.open_mixer)
        self.assertEqual(self.find_item("mixer-spotify").property("value"), 31)
        self.click("mixer-spotify")
        QTest.qWait(150)
        self.assertEqual(studio.levels[-1][0], [7, 9])
        self.assertAlmostEqual(studio.levels[-1][1], 50, delta=2)
        self.click("mixer-spotifyMute")
        self.assertEqual(studio.muted[-1], ([7, 9], True))
        self.window.setProperty("mode", "")
        QTest.qWait(400)
        self.assertFalse(studio.open_mixer, "changes are followed only while the page is open")

    def test_round_corners_never_reach_into_an_open_page(self):
        self.window.setGlassPreference("cornerRoundness", 100)
        self.window.setProperty("sessionHistory", False)
        for page in ("sessions", "controls", "calendar", "tokens"):
            self.window.setProperty("mode", page)
            QTest.qWait(450)
            island = self.find_item("activityIsland")
            radius = island.property("radius")
            side, below = 21, 19  # The margins of a page.
            reach = ((radius - side) ** 2 + (radius - below) ** 2) ** 0.5 if radius > max(side, below) else 0
            self.assertLess(reach, radius - 6, page)

    def test_rescheduled_calendar_event_invalidates_stale_flash_and_announces_exact_new_time(self):
        planner = PlannerBoundary()
        self.engine.rootContext().setContextProperty("prizmaPlanner", planner)
        planner.plan(3,"Original","https://example.test/old")
        QTest.qWait(200)
        self.assertIn("Original",self.window.property("flashed").toVariant()["text"])
        row = dict(planner.rows[0], title="Renamed", link="https://example.test/new")
        planner.rows = [row]
        planner.eventsChanged.emit()
        QTest.qWait(80)
        self.assertIsNone(self.window.property("flashed"),"the old title/link flash must not survive editing")
        # A new start has a new notice identity; same start/title edits never
        # duplicate an already delivered upcoming notice.
        new_start = QDateTime.currentDateTime().addSecs(120)
        planner.rows = [dict(row,date=new_start.toString("yyyy-MM-dd"),time=new_start.toString("HH:mm"))]
        planner.eventsChanged.emit()
        QTest.qWait(100)
        shown = self.window.property("flashed").toVariant()
        self.assertTrue(shown["text"].endswith("Renamed"))
        self.assertEqual(shown["event"],row["id"])
        self.window.setProperty("flashed",None)
        planner.eventsChanged.emit()
        QTest.qWait(40)
        self.assertIsNone(self.window.property("flashed"))

    def test_event_reminder_joins_the_meeting_in_one_click(self):
        planner = PlannerBoundary()
        self.engine.rootContext().setContextProperty("prizmaPlanner", planner)
        planner.plan(40, "Uzak")
        QTest.qWait(40)
        self.assertIsNone(self.window.property("flashed"))
        planner.rows = []
        planner.plan(3, "Ekip", "https://meet.example.com/a")
        QTest.qWait(350)
        shown = self.window.property("flashed").toVariant()
        self.assertTrue(shown["text"].endswith(" dk sonra · Ekip"), shown["text"])
        self.assertTrue(self.find_item("islandFlashAction").isVisible())
        self.click("activityIsland")
        self.assertEqual(planner.joined, ["Ekip"])
        self.assertIsNone(self.window.property("flashed"))
        planner.eventsChanged.emit()
        QTest.qWait(40)
        self.assertIsNone(self.window.property("flashed"), "an event is announced once")

    def test_planner_task_date_filters_preserve_order_completion_and_privacy(self):
        from copy import deepcopy
        local = QDateTime.currentDateTime()
        past, current, future = [local.date().addDays(offset).toString("yyyy-MM-dd") for offset in (-1,0,1)]
        class DatedPlanner(QObject):
            tasksChanged = Signal()
            eventsChanged = Signal()
            def __init__(self):
                super().__init__()
                self.records = [
                    {"id":"future","title":"Future fixture","completed":False,"dueDate":future},
                    {"id":"past","title":"Past fixture","completed":False,"dueDate":past},
                    {"id":"today","title":"Today fixture","completed":False,"dueDate":current},
                    {"id":"past-2","title":"Another past fixture","completed":False,"dueDate":past},
                    {"id":"no-date","title":"Undated fixture","completed":False},
                    {"id":"done","title":"Done fixture","completed":True,"dueDate":past},
                    {"id":"done-no-date","title":"Done undated fixture","completed":True},
                    {"id":"corrupt","title":"Unavailable fixture","completed":False,"dueDateUnavailable":True},
                ]
                self.actions = []
            tasks = Property("QVariantList",lambda self:self.records,notify=tasksChanged)
            events = Property("QVariantList",lambda self:[],notify=eventsChanged)
            @Slot(str,str,result=bool)
            def addTaskWithDueDate(self,title,date):
                self.actions.append(("add",title,date)); return False
            @Slot(str,str,str,result=bool)
            def setTaskDueDate(self,identifier,date,expected):
                self.actions.append(("due",identifier,date,expected)); return False
            @Slot(str,bool,result=bool)
            def setCompleted(self,identifier,state):
                self.actions.append(("completed",identifier,state)); return False
        planner = DatedPlanner()
        initial = deepcopy(planner.records)
        self.engine.rootContext().setContextProperty("prizmaPlanner",planner)
        previous_language = self.window.property("language")
        self.window.setProperty("language","en")
        try:
            self.window.setProperty("mode","calendar")
            QTest.qWait(350)
            self.click("plannerTasks")
            pane = self.find_item("calendarPane")
            selector = self.find_item("plannerTaskDateFilter")
            listing = self.find_item("calendarEntries")
            def ids():
                value = pane.property("visibleTaskRows")
                rows = value.toVariant() if isinstance(value,QJSValue) else value
                return [row["id"] for row in rows]
            def select(index,mode,expected):
                self.click("plannerTaskDateFilter")
                QTest.keyClick(self.window,Qt.Key_Home)
                for _ in range(index): QTest.keyClick(self.window,Qt.Key_Down)
                QTest.keyClick(self.window,Qt.Key_Return)
                QTest.qWait(70)
                self.assertEqual(pane.property("taskDateFilter"),mode)
                self.assertEqual(ids(),expected)
                self.assertEqual(listing.property("count"),len(expected))
            self.assertEqual(ids(),[row["id"] for row in initial])
            self.assertEqual(selector.property("displayText"),"All tasks")
            select(1,"overdue",["past","past-2"])
            self.assertEqual(self.find_item("plannerTaskDateCount").property("text"),"2 / 8 tasks")
            self.assertEqual(self.find_item("plannerTaskDueText0").property("text"),"Overdue · " + past)
            self.capture("planner-task-date-filter")
            # A changed completion flag reprojects the filter without changing
            # ordering or mutating the task data through the selection itself.
            planner.records[1]["completed"] = True
            planner.tasksChanged.emit()
            QTest.qWait(45)
            self.assertEqual(ids(),["past-2"])
            planner.records[1]["completed"] = False
            planner.tasksChanged.emit()
            QTest.qWait(45)
            self.assertEqual(ids(),["past","past-2"])
            select(2,"today",["today"])
            self.window.setProperty("clock", local.addDays(1))
            self.assertEqual(ids(),["future"],"a local date change recomputes active filter")
            self.window.setProperty("clock",local)
            select(3,"upcoming",["future"])
            self.window.setProperty("clock",local.addDays(2))
            self.assertEqual(ids(),[])
            self.assertEqual(listing.property("count"),0)
            self.assertEqual(self.find_item("plannerTaskEmpty").property("title"),"No tasks match this filter.")
            self.window.setProperty("clock",local)
            select(4,"none",["no-date","done-no-date"])
            self.window.setProperty("language","tr")
            QTest.qWait(70)
            self.assertEqual(selector.property("displayText"),"Son tarihsiz")
            self.window.setProperty("language","en")
            QTest.qWait(70)
            select(0,"all",[row["id"] for row in initial])
            select(4,"none",["no-date","done-no-date"])
            self.click("plannerTaskDateFilter")
            self.assertTrue(selector.property("down"))
            self.engine.rootContext().setContextProperty("prizmaSafeMode",True)
            QTest.qWait(150)
            self.assertTrue(pane.property("tasksPrivate"))
            self.assertEqual(ids(),[])
            self.assertEqual(pane.property("taskDateFilter"),"all")
            self.assertFalse(selector.isVisible())
            self.assertFalse(selector.property("down"))
            self.assertEqual(self.find_item("plannerTaskDateCount").property("text"),"")
            self.engine.rootContext().setContextProperty("prizmaSafeMode",False)
            QTest.qWait(100)
            self.assertEqual(ids(),[row["id"] for row in initial])
            self.assertEqual(planner.records,initial)
            self.assertEqual(planner.actions,[],"date filtering is read-only")
        finally:
            self.engine.rootContext().setContextProperty("prizmaSafeMode",False)
            self.window.setProperty("language",previous_language)
            self.window.setProperty("clock",QDateTime.currentDateTime())

    def test_planner_task_due_date_labels_explicit_edit_and_privacy(self):
        today = QDateTime.currentDateTime().date()
        past, current, future = [today.addDays(offset).toString("yyyy-MM-dd") for offset in (-1,0,1)]
        class DatedPlanner(QObject):
            tasksChanged = Signal()
            eventsChanged = Signal()
            def __init__(self):
                super().__init__()
                self.records = [{"id":"task-a","title":"Overdue fixture","completed":False,"dueDate":past},
                                {"id":"task-b","title":"Today fixture","completed":False,"dueDate":current},
                                {"id":"task-c","title":"Unscheduled fixture","completed":False}]
                self.actions = []
            tasks = Property("QVariantList",lambda self:self.records,notify=tasksChanged)
            events = Property("QVariantList",lambda self:[],notify=eventsChanged)
            @Slot(str,str,result=bool)
            def addTaskWithDueDate(self,title,date):
                self.actions.append(("add",title,date))
                self.tasksChanged.emit()
                return True
            @Slot(str,result=bool)
            def addTask(self,title):
                self.actions.append(("legacy-add",title))
                return True
            @Slot(str,str,str,result=bool)
            def setTaskDueDate(self,identifier,date,expected):
                task = next((row for row in self.records if row["id"] == identifier), None)
                if task is None or task.get("dueDate", "") != expected: return False
                self.actions.append(("due",identifier,date,expected))
                if date: task["dueDate"] = date
                else: task.pop("dueDate",None)
                self.tasksChanged.emit()
                return True
        planner = DatedPlanner()
        self.engine.rootContext().setContextProperty("prizmaPlanner",planner)
        previous_language = self.window.property("language")
        self.window.setProperty("language","en")
        try:
            self.window.setProperty("mode","calendar")
            QTest.qWait(350)
            self.click("plannerTasks")
            self.assertEqual(self.find_item("plannerTaskDueText0").property("text"),"Overdue · " + past)
            self.assertEqual(self.find_item("plannerTaskDueText1").property("text"),"Due today · " + current)
            self.assertFalse(self.find_item("plannerTaskDueText2").isVisible())
            self.capture("planner-task-due-list")
            self.window.setProperty("language","tr")
            QTest.qWait(75)
            self.assertEqual(self.find_item("plannerTaskDueText0").property("text"),"Gecikmiş · " + past)
            self.window.setProperty("language","en")
            add_date=self.find_item("plannerNewDueDate")
            self.find_item("plannerTitle").setProperty("text","New dated task")
            add_date.setProperty("text","2027-02-29")
            QTest.qWait(70)
            self.assertFalse(self.find_item("plannerAdd").isEnabled())
            add_date.setProperty("text",future)
            self.click("plannerAdd")
            self.assertEqual(planner.actions[-1],("add","New dated task",future))
            self.assertEqual(add_date.property("text"),"")
            self.find_item("plannerTitle").setProperty("text","Undated")
            self.click("plannerAdd")
            self.assertEqual(planner.actions[-1],("legacy-add","Undated"))
            self.click("plannerTaskDueEditor0")
            editor=self.find_item("plannerTaskDueEdit")
            self.assertEqual(editor.property("text"),past)
            editor.setProperty("text",future)
            self.click("plannerTaskDueSave")
            self.assertEqual(planner.actions[-1],("due","task-a",future,past))
            self.assertEqual(self.find_item("plannerTaskDueText0").property("text"),"Upcoming · " + future)
            self.click("plannerTaskDueEditor0")
            self.click("plannerTaskDueClear")
            self.assertEqual(editor.property("text"),"")
            self.assertEqual(planner.records[0]["dueDate"],future,"clear requires explicit Save")
            self.click("plannerTaskDueSave")
            self.assertEqual(planner.actions[-1],("due","task-a","",future))
            self.assertFalse(self.find_item("plannerTaskDueText0").isVisible())
            self.click("plannerTaskDueEditor1")
            editor.setProperty("text",future)
            before=list(planner.actions)
            planner.records[1]["dueDate"] = past # stale selection, no notification
            self.click("plannerTaskDueSave")
            self.assertEqual(planner.actions,before)
            QTest.qWait(60)
            # A new open must use the latest projected value after notification.
            planner.tasksChanged.emit()
            QTest.qWait(80)
            self.click("plannerTaskDueEditor1")
            self.assertEqual(editor.property("text"),past)
            editor.setProperty("text",future)
            self.capture("planner-task-due-date")
            self.engine.rootContext().setContextProperty("prizmaSafeMode",True)
            QTest.qWait(180)
            self.assertTrue(self.find_item("calendarPane").property("tasksPrivate"))
            self.assertEqual(self.find_item("calendarPane").property("dueTaskId"),"")
            self.assertEqual(editor.property("text"),"")
            self.assertEqual(add_date.property("text"),"")
            self.assertEqual(planner.actions,before)
        finally:
            self.engine.rootContext().setContextProperty("prizmaSafeMode",False)
            self.window.setProperty("language",previous_language)

    def test_planner_task_and_step_title_edit_explicit_stale_and_privacy(self):
        from copy import deepcopy
        class RenamePlanner(QObject):
            tasksChanged = Signal()
            eventsChanged = Signal()
            def __init__(self):
                super().__init__()
                self.records = [{"id":"task-a","title":"Parent fixture","completed":False,"dueDate":"2028-02-29",
                    "projectPath":"/fixture/project","checklist":[
                        {"id":"a","title":"Alpha fixture","completed":True,"extra":"keep"},
                        {"id":"b","title":"Beta fixture","completed":False}]},
                    {"id":"legacy","title":"x"*2049,"completed":False}]
                self.actions = []
            tasks = Property("QVariantList",lambda self:self.records,notify=tasksChanged)
            events = Property("QVariantList",lambda self:[],notify=eventsChanged)
            checklistLimit = Property(int,lambda self:24,constant=True)
            taskUndo = Property("QVariantMap",lambda self:{},notify=tasksChanged)
            @Slot(str,str,result=bool)
            def addChecklistItem(self,task_id,title): return False
            @Slot(str,str,bool,result=bool)
            def setChecklistItemCompleted(self,task_id,item_id,completed): return False
            @Slot(str,str,result=bool)
            def removeChecklistItem(self,task_id,item_id): return False
            @Slot(str,str,str,result=bool)
            def renameTask(self,task_id,title,expected):
                self.actions.append(("task",task_id,title,expected))
                if task_id != self.records[0]["id"] or self.records[0]["title"]!=expected: return False
                self.records[0]["title"]=title.strip()
                self.tasksChanged.emit(); return True
            @Slot(str,str,str,str,result=bool)
            def renameChecklistItem(self,task_id,item_id,title,expected):
                self.actions.append(("step",task_id,item_id,title,expected))
                step=next((row for row in self.records[0]["checklist"] if row["id"]==item_id),None)
                if task_id!=self.records[0]["id"] or step is None or step["title"]!=expected: return False
                step["title"]=title.strip()
                self.tasksChanged.emit(); return True
        planner=RenamePlanner()
        original=deepcopy(planner.records[0])
        self.engine.rootContext().setContextProperty("prizmaPlanner",planner)
        previous_language=self.window.property("language")
        self.window.setProperty("language","en")
        try:
            self.window.setProperty("mode","calendar")
            QTest.qWait(350)
            self.click("plannerTasks")
            pane=self.find_item("calendarPane")
            self.assertFalse(self.find_item("plannerTaskRename1").isEnabled(),"oversized old title cannot be truncated by rename")
            self.click("plannerTaskRename0")
            editor=self.find_item("plannerRenameTitle")
            self.assertEqual(editor.property("text"),"Parent fixture")
            self.assertEqual(editor.property("maximumLength"),2048)
            self.assertEqual(editor.property("placeholderText"),"Title")
            self.window.setProperty("language","tr")
            QTest.qWait(60)
            self.assertEqual(editor.property("placeholderText"),"Başlık")
            self.window.setProperty("language","en")
            editor.setProperty("text","   ")
            QTest.qWait(50)
            self.assertFalse(self.find_item("plannerRenameSave").isEnabled())
            editor.setProperty("text","Canceled draft")
            self.click("plannerRenameCancel")
            self.assertEqual(planner.actions,[])
            self.assertEqual(editor.property("text"),"")
            self.click("plannerTaskRename0")
            editor.setProperty("text","New parent")
            QTest.keyClick(self.window,Qt.Key_Return)
            QTest.qWait(100)
            self.assertEqual(planner.actions,[("task","task-a","New parent","Parent fixture")])
            after=deepcopy(original); after["title"]="New parent"
            self.assertEqual(planner.records[0],after)
            self.click("plannerChecklist0")
            step_button=self.find_item("plannerChecklistRename1")
            self.assertEqual(self.accessible_text(step_button),"Rename step: Beta fixture")
            self.click("plannerChecklistRename1")
            self.assertEqual(editor.property("text"),"Beta fixture")
            self.assertEqual(editor.property("maximumLength"),160)
            editor.setProperty("text","Edited beta")
            self.capture("planner-checklist-rename")
            self.click("plannerRenameSave")
            self.assertEqual(planner.actions[-1],("step","task-a","b","Edited beta","Beta fixture"))
            after["checklist"][1]["title"]="Edited beta"
            self.assertEqual(planner.records[0],after)
            self.assertTrue(self.find_item("plannerChecklistTaskTitle").isVisible())
            self.click("plannerTaskExport")
            self.assertEqual(self.find_item("plannerTaskExportText").property("text"),
                "- [ ] New parent\n  - [x] Alpha fixture\n  - [ ] Edited beta")
            self.click("plannerTaskExportBack")
            self.click("plannerChecklistRename1")
            editor.setProperty("text","Stale draft")
            before=list(planner.actions)
            planner.records[0]["checklist"][1]["title"]="External title"
            self.click("plannerRenameSave")
            self.assertEqual(planner.actions,before)
            self.assertEqual(editor.property("text"),"")
            planner.tasksChanged.emit()
            QTest.qWait(75)
            self.click("plannerChecklistRename1")
            self.assertEqual(editor.property("text"),"External title")
            editor.setProperty("text","Private draft")
            self.engine.rootContext().setContextProperty("prizmaSafeMode",True)
            QTest.qWait(180)
            self.assertTrue(pane.property("tasksPrivate"))
            self.assertEqual(pane.property("renameTaskId"),"")
            self.assertEqual(pane.property("renameStepId"),"")
            self.assertEqual(pane.property("checklistTaskId"),"")
            self.assertEqual(editor.property("text"),"")
            self.assertEqual(planner.actions,before)
        finally:
            self.engine.rootContext().setContextProperty("prizmaSafeMode",False)
            self.window.setProperty("language",previous_language)

    def test_planner_checklist_adjacent_moves_follow_identity_keyboard_and_privacy(self):
        from copy import deepcopy
        class ChecklistPlanner(QObject):
            tasksChanged = Signal()
            eventsChanged = Signal()
            def __init__(self):
                super().__init__()
                self.records = [{"id":"task-a","title":"Fixture checklist","completed":False,"dueDate":"2028-02-29","checklist":[
                    {"id":"a","title":"Alpha fixture","completed":True,"extra":"keep"},
                    {"id":"b","title":"Beta fixture","completed":False},
                    {"id":"c","title":"Gamma fixture","completed":True}]}]
                self.actions = []
            tasks = Property("QVariantList",lambda self:self.records,notify=tasksChanged)
            events = Property("QVariantList",lambda self:[],notify=eventsChanged)
            checklistLimit = Property(int,lambda self:24,constant=True)
            taskUndo = Property("QVariantMap",lambda self:{},notify=tasksChanged)
            @Slot(str,str,result=bool)
            def addChecklistItem(self,task_id,title):
                self.actions.append(("add",task_id,title)); return False
            @Slot(str,str,bool,result=bool)
            def setChecklistItemCompleted(self,task_id,item_id,completed):
                self.actions.append(("toggle",task_id,item_id,completed)); return False
            @Slot(str,str,result=bool)
            def removeChecklistItem(self,task_id,item_id):
                self.actions.append(("delete",task_id,item_id)); return False
            @Slot(str,str,int,"QVariantList",result=bool)
            def moveChecklistItem(self,task_id,item_id,delta,expected):
                self.actions.append(("move",task_id,item_id,delta,list(expected)))
                if task_id != self.records[0]["id"] or self.ids() != list(expected) or delta not in (-1,1): return False
                index=self.ids().index(item_id)
                target=index+delta
                if target<0 or target>=len(self.steps()): return False
                self.steps()[index],self.steps()[target] = self.steps()[target],self.steps()[index]
                self.tasksChanged.emit()
                return True
            def steps(self): return self.records[0]["checklist"]
            def ids(self): return [step["id"] for step in self.steps()]
        planner=ChecklistPlanner()
        original=deepcopy(planner.records[0])
        self.engine.rootContext().setContextProperty("prizmaPlanner",planner)
        previous_language=self.window.property("language")
        self.window.setProperty("language","en")
        try:
            self.window.setProperty("mode","calendar")
            QTest.qWait(350)
            self.click("plannerTasks")
            self.click("plannerChecklist0")
            pane=self.find_item("calendarPane")
            self.assertFalse(self.find_item("plannerChecklistMoveUp0").isEnabled())
            self.assertFalse(self.find_item("plannerChecklistMoveDown2").isEnabled())
            up=self.find_item("plannerChecklistMoveUp1")
            self.assertTrue(up.isEnabled())
            self.assertEqual(self.accessible_text(up),"Move up: Beta fixture")
            self.capture("planner-checklist-reorder")
            self.click("plannerChecklistMoveUp1")
            self.assertEqual(planner.ids(),["b","a","c"])
            self.assertEqual(planner.actions[-1],("move","task-a","b",-1,["a","b","c"]))
            self.assertTrue(self.find_item("plannerChecklistMoveDown0").hasActiveFocus(),"focus follows moved item to available direction")
            QTest.keyClick(self.window,Qt.Key_Space)
            QTest.qWait(100)
            self.assertEqual(planner.ids(),["a","b","c"])
            self.assertTrue(self.find_item("plannerChecklistMoveDown1").hasActiveFocus())
            QTest.keyClick(self.window,Qt.Key_Space)
            QTest.qWait(100)
            self.assertEqual(planner.ids(),["a","c","b"])
            self.assertTrue(self.find_item("plannerChecklistMoveUp2").hasActiveFocus())
            self.assertEqual(planner.actions[-1],("move","task-a","b",1,["a","b","c"]))
            self.assertEqual({x["id"]:x for x in planner.steps()},{x["id"]:x for x in original["checklist"]})
            self.assertEqual(planner.records[0]["dueDate"],original["dueDate"])
            self.click("plannerTaskExport")
            self.assertEqual(self.find_item("plannerTaskExportText").property("text"),
                "- [ ] Fixture checklist\n  - [x] Alpha fixture\n  - [x] Gamma fixture\n  - [ ] Beta fixture")
            self.click("plannerTaskExportBack")
            # Without a change signal the stale delegate must not send its
            # outdated expected order or move an unrelated step.
            before=list(planner.actions)
            # Change the displayed order between pointer press and release.
            # A held control may disappear, but cannot move a different ID.
            pressed=self.find_item("plannerChecklistMoveUp2")
            pos=pressed.mapToScene(QPointF(pressed.width()/2,pressed.height()/2))
            point=QPoint(round(pos.x()),round(pos.y()))
            QTest.mousePress(self.window,Qt.LeftButton,Qt.NoModifier,point)
            planner.steps()[0],planner.steps()[1]=planner.steps()[1],planner.steps()[0]
            planner.tasksChanged.emit()
            QTest.qWait(40)
            QTest.mouseRelease(self.window,Qt.LeftButton,Qt.NoModifier,point)
            QTest.qWait(60)
            self.assertEqual(planner.actions,before)
            planner.steps()[0],planner.steps()[1]=planner.steps()[1],planner.steps()[0]
            planner.tasksChanged.emit()
            QTest.qWait(70)
            # Now change the live record without notification to exercise the
            # current source check independently of the model update above.
            planner.steps()[0],planner.steps()[1]=planner.steps()[1],planner.steps()[0]
            self.click("plannerChecklistMoveUp2")
            self.assertEqual(planner.actions,before)
            self.assertEqual(planner.ids(),["c","a","b"])
            self.assertIn("changed",self.find_item("plannerChecklistError").property("text"))
            planner.tasksChanged.emit()
            QTest.qWait(70)
            self.engine.rootContext().setContextProperty("prizmaSafeMode",True)
            QTest.qWait(180)
            self.assertTrue(pane.property("tasksPrivate"))
            self.assertEqual(pane.property("checklistTaskId"),"")
            self.assertEqual(planner.actions,before)
        finally:
            self.engine.rootContext().setContextProperty("prizmaSafeMode",False)
            self.window.setProperty("language",previous_language)

    def test_planner_checklist_explicit_steps_undo_and_private_mask(self):
        from copy import deepcopy
        class ChecklistPlanner(QObject):
            tasksChanged = Signal()
            eventsChanged = Signal()
            def __init__(self):
                super().__init__()
                self.rows = []
                self.records = [
                    {"id":"task-a","title":"Fixture parent","completed":False,"checklist":[
                        {"id":"a-1","title":"First step","completed":True},
                        {"id":"a-2","title":"Second step","completed":False}]},
                    {"id":"task-b","title":"Project task","completed":False,"projectPath":"/private/project"}]
                self.deleted = {}
                self.snapshot = None
                self.actions = []
                self.serial = 0

            tasks = Property("QVariantList", lambda self: self.records, notify=tasksChanged)
            events = Property("QVariantList", lambda self: self.rows, notify=eventsChanged)
            taskUndo = Property("QVariantMap", lambda self: self.deleted, notify=tasksChanged)
            checklistLimit = Property(int, lambda self: 24, constant=True)

            def task(self, task_id):
                return next((row for row in self.records if row["id"]==task_id),None)

            @Slot(str,str,result=bool)
            def addChecklistItem(self,task_id,title):
                self.serial+=1
                self.task(task_id).setdefault("checklist",[]).append({"id":f"item-{self.serial}","title":title,"completed":False})
                self.actions.append(("add",task_id,title))
                self.deleted={}
                self.tasksChanged.emit()
                return True

            @Slot(str,str,bool,result=bool)
            def setChecklistItemCompleted(self,task_id,item_id,completed):
                row=next(row for row in self.task(task_id)["checklist"] if row["id"]==item_id)
                row["completed"]=completed
                self.actions.append(("toggle",task_id,item_id,completed))
                self.deleted={}
                self.tasksChanged.emit()
                return True

            def deletion(self,task_id,kind):
                self.serial+=1
                self.snapshot=deepcopy(self.records)
                self.deleted={"token":f"undo-{self.serial}","taskId":task_id,"kind":kind}

            @Slot(str,str,result=bool)
            def removeChecklistItem(self,task_id,item_id):
                self.deletion(task_id,"checklist")
                task=self.task(task_id)
                task["checklist"]=[row for row in task["checklist"] if row["id"]!=item_id]
                self.actions.append(("delete-line",task_id,item_id))
                self.tasksChanged.emit()
                return True

            @Slot(str,result=bool)
            def removeTask(self,task_id):
                self.deletion(task_id,"task")
                self.records=[row for row in self.records if row["id"]!=task_id]
                self.actions.append(("delete-task",task_id))
                self.tasksChanged.emit()
                return True

            @Slot(str,result=bool)
            def undoTaskDeletion(self,token):
                if self.deleted.get("token")!=token: return False
                self.records=self.snapshot
                self.snapshot=None
                self.deleted={}
                self.actions.append(("undo",token))
                self.tasksChanged.emit()
                return True

            @Slot(str,bool,result=bool)
            def setCompleted(self,task_id,state):
                self.task(task_id)["completed"]=state
                self.actions.append(("parent",task_id,state))
                self.deleted={}
                self.tasksChanged.emit()
                return True

        planner = ChecklistPlanner()
        clips = ClipsBoundary()
        self.engine.rootContext().setContextProperty("prizmaClips", clips)
        self.engine.rootContext().setContextProperty("prizmaPlanner", planner)
        self.window.setProperty("mode", "calendar")
        QTest.qWait(350)
        self.click("plannerTasks")
        self.assertEqual(self.find_item("plannerChecklist0").property("text"),"1/2")
        self.click("plannerChecklist0")
        self.assertEqual(self.find_item("plannerChecklistTaskTitle").property("text"),"Fixture parent")
        self.assertEqual(self.find_item("plannerChecklistProgress").property("text"),"1/2")
        self.click("plannerTaskExport")
        exact = "- [ ] Fixture parent\n  - [x] First step\n  - [ ] Second step"
        self.assertEqual(self.find_item("plannerTaskExportText").property("text"), exact)
        self.assertEqual(clips.calls, [])
        self.capture("planner-task-export")
        self.click("plannerTaskExportCopy")
        self.assertEqual(clips.calls, [("copy", exact)])
        self.click("plannerTaskExportBack")
        self.click("plannerTaskExport")
        planner.task("task-a")["checklist"][0]["title"] = "Fixture changed externally"
        planner.tasksChanged.emit()
        QTest.qWait(100)
        self.assertEqual(self.find_item("plannerTaskExportText").property("text"), "")
        self.assertFalse(self.find_item("plannerTaskExportCopy").isEnabled())
        self.assertEqual(clips.calls, [("copy", exact)])
        planner.task("task-a")["checklist"][0]["title"] = "First step"
        planner.tasksChanged.emit()
        QTest.qWait(100)
        self.assertFalse(self.find_item("plannerTaskExportCopy").isEnabled(), "reverting does not revive a stale preview")
        self.click("plannerTaskExportBack")
        self.click("plannerTaskExport")
        planner.task("task-a")["checklist"][0]["title"] = "Changed without notification"
        self.click("plannerTaskExportCopy")
        self.assertEqual(clips.calls, [("copy", exact)])
        self.assertEqual(self.find_item("plannerTaskExportText").property("text"), "")
        planner.task("task-a")["checklist"][0]["title"] = "First step"
        planner.tasksChanged.emit()
        self.click("plannerTaskExportBack")
        draft=self.find_item("plannerChecklistDraft")
        draft.setProperty("text","Third step")
        self.assertEqual(planner.actions,[])
        self.click("plannerChecklistAdd")
        self.assertEqual(planner.actions,[("add","task-a","Third step")])
        self.assertEqual(self.find_item("plannerChecklistProgress").property("text"),"1/3")
        self.click("plannerChecklistToggle1")
        self.assertEqual(planner.actions[-1],("toggle","task-a","a-2",True))
        self.assertEqual(self.find_item("plannerChecklistProgress").property("text"),"2/3")
        self.assertFalse(planner.task("task-a")["completed"])
        self.capture("planner-checklist")
        self.click("plannerChecklistDelete1")
        self.assertEqual(planner.actions[-1],("delete-line","task-a","a-2"))
        self.assertEqual(self.find_item("plannerChecklistItems").property("count"),2)
        self.click("plannerChecklistUndo")
        self.assertEqual(self.find_item("plannerChecklistItems").property("count"),3)
        self.assertEqual(planner.task("task-a")["checklist"][1]["id"],"a-2")
        self.click("plannerChecklistClose")
        self.click("plannerTaskToggle0")
        self.assertTrue(planner.task("task-a")["completed"])
        self.assertTrue(planner.task("task-a")["checklist"][1]["completed"])
        self.click("plannerTaskDelete1")
        self.assertIsNone(planner.task("task-b"))
        self.click("plannerTaskUndo")
        self.assertEqual(planner.task("task-b")["projectPath"],"/private/project")
        self.assertEqual(planner.rows, [], "checklists never create calendar entries")
        self.click("plannerChecklist0")
        self.find_item("plannerChecklistDraft").setProperty("text","Private unfinished draft")
        before=list(planner.actions)
        class PrivateTools(QObject):
            changed=Signal()
            private=False
            presented=False
            clipboardPrivate=Property(bool,lambda self:self.private,notify=changed)
            presentationMode=Property(bool,lambda self:self.presented,notify=changed)
        self.keep = PrivateTools()
        self.engine.rootContext().setContextProperty("notchTools",self.keep)
        self.click("plannerTaskExport")
        self.assertNotEqual(self.find_item("plannerTaskExportText").property("text"), "")
        self.keep.private=True; self.keep.changed.emit()
        QTest.qWait(220)
        pane=self.find_item("calendarPane")
        self.assertTrue(pane.property("tasksPrivate"))
        self.assertEqual(pane.property("checklistTaskId"),"")
        self.assertFalse(pane.property("exportingTask"))
        self.assertIsNone(pane.property("taskExportReview"))
        self.assertEqual(clips.calls, [("copy", exact)])
        self.assertEqual(planner.actions,before)
        self.assertEqual(self.find_item("plannerTitle").property("text"),"")
        self.keep.private=False; self.keep.changed.emit()
        QTest.qWait(180)
        self.click("plannerChecklist0")
        self.assertEqual(self.find_item("plannerChecklistDraft").property("text"),"")
        self.assertEqual(planner.actions,before)
        self.find_item("plannerChecklistDraft").setProperty("text","Safe draft")
        self.engine.rootContext().setContextProperty("prizmaSafeMode",True)
        QTest.qWait(180)
        self.assertTrue(pane.property("tasksPrivate"))
        self.assertEqual(pane.property("checklistTaskId"),"")
        self.engine.rootContext().setContextProperty("prizmaSafeMode",False)
        QTest.qWait(150)
        self.click("plannerChecklist0")
        self.assertEqual(self.find_item("plannerChecklistDraft").property("text"),"")
        self.keep.presented=True; self.keep.changed.emit()
        QTest.qWait(200)
        self.assertNotEqual(self.window.property("mode"),"calendar")
        self.assertEqual(planner.actions,before)
        self.keep.presented=False; self.keep.changed.emit()

    def test_calendar_reports_only_real_overlaps_and_carries_timed_events_across_midnight(self):
        planner = PlannerBoundary()
        today = QDateTime.currentDateTime().date()
        date = today.addDays(8 - today.day())
        date_key, following = date.toString("yyyy-MM-dd"), date.addDays(1).toString("yyyy-MM-dd")
        second_following = date.addDays(2).toString("yyyy-MM-dd")
        def epoch(key,time):
            return QDateTime.fromString(key + "T" + time + ":00", Qt.ISODate).toMSecsSinceEpoch()
        def timed(identifier,key,start,end_key,end,source="ics"):
            return {"id":identifier,"title":identifier,"sourceKind":source,"date":key,"time":start,
                    "at":epoch(key,start),"endsAt":epoch(end_key,end)}
        planner.rows = [
            timed("overnight",date_key,"23:00",following,"02:00"),
            timed("local-timed-fixture",following,"01:00",following,"01:20","local"),
            timed("recurrence-instance",following,"01:15",following,"01:45"),
            timed("adjacent",following,"02:00",following,"03:00"),
            {"id":"point","title":"Point","sourceKind":"local","date":following,"time":"01:10"},
            {"id":"holiday","title":"All-day","sourceKind":"ics","date":following,"endDate":second_following,"allDay":True},
        ]
        original = [dict(row) for row in planner.rows]
        self.engine.rootContext().setContextProperty("prizmaPlanner",planner)
        self.window.setWidth(360)
        self.window.setProperty("mode","calendar")
        QTest.qWait(350)
        self.assertTrue(self.find_item("calendarDot-8").isVisible())
        self.assertTrue(self.find_item("calendarDot-9").isVisible())
        self.open_calendar_day(9)
        self.assertEqual(self.find_item("calendarEntries").property("count"),6)
        self.assertIn("3",self.find_item("calendarConflictSummary").property("text"))
        self.assertTrue(self.find_item("calendarConflictSummary").isVisible())
        self.assertEqual(self.find_item("calendarEventTime0").property("text"),"Devam")
        self.assertEqual(self.find_item("calendarEventEnd0").property("text"),"→ 02:00")
        for index in range(3):
            self.assertTrue(self.find_item("calendarEventConflict"+str(index)).isVisible())
        self.assertFalse(self.find_item("calendarEventConflict3").isVisible())
        self.capture("calendar-conflict-timeline")
        self.click("calendarSourceIcs")
        self.assertEqual(self.find_item("calendarEntries").property("count"),4)
        self.assertIn("2",self.find_item("calendarConflictSummary").property("text"))
        self.click("calendarSourceLocal")
        self.assertEqual(self.find_item("calendarEntries").property("count"),2)
        self.assertFalse(self.find_item("calendarConflictSummary").isVisible())
        self.assertEqual(planner.rows,original)
        self.click("calendarSourceAll")
        self.engine.rootContext().setContextProperty("prizmaSafeMode",True)
        QTest.qWait(150)
        self.assertFalse(self.find_item("calendarConflictSummary").isVisible())
        self.assertEqual(self.find_item("calendarEntries").property("count"),0)
        self.engine.rootContext().setContextProperty("prizmaSafeMode",False)
        QTest.qWait(150)
        self.assertEqual(planner.rows,original)

    def test_calendar_source_facets_filter_month_and_day_without_mutation(self):
        planner = PlannerBoundary()
        today = QDateTime.currentDateTime().date()
        day = 8
        # Choose dates in the current view, including a multi-day ICS span.
        date = today.addDays(day - today.day())
        date_key = date.toString("yyyy-MM-dd")
        planner.rows = [
            {"id":"local", "sourceKind":"local", "title":"Local tasks", "date":date_key, "time":"09:00"},
            {"id":"ics", "sourceKind":"ics", "title":"Imported event", "date":date_key, "time":"10:00"},
            {"id":"span", "sourceKind":"ics", "title":"Imported holiday", "date":date_key, "endDate":date.addDays(2).toString("yyyy-MM-dd"), "allDay":True},
        ]
        original = [dict(row) for row in planner.rows]
        self.engine.rootContext().setContextProperty("prizmaPlanner", planner)
        self.window.setProperty("mode", "calendar")
        QTest.qWait(350)
        pane = self.find_item("calendarPane")
        self.click("calendarSourceLocal")
        self.assertEqual(pane.property("sourceFilter"), "local")
        self.assertTrue(self.find_item("calendarDot-" + str(day)).isVisible())
        self.assertFalse(self.find_item("calendarDot-" + str(day+1)).isVisible())
        self.open_calendar_day(day)
        self.assertEqual(self.find_item("calendarEntries").property("count"), 1)
        self.click("calendarSourceIcs")
        self.assertEqual(self.find_item("calendarEntries").property("count"), 2)
        self.assertTrue(self.find_item("calendarEventSource0").isVisible())
        self.click("plannerMonth")
        self.assertTrue(self.find_item("calendarDot-" + str(day+1)).isVisible())
        self.capture("calendar-source-filter")
        self.open_calendar_day(day + 1)
        self.assertEqual(self.find_item("calendarEntries").property("count"), 1)
        self.click("calendarSourceLocal")
        self.assertEqual(self.find_item("calendarEntries").property("count"), 0)
        self.assertEqual(planner.rows, original)
        self.engine.rootContext().setContextProperty("prizmaSafeMode", True)
        QTest.qWait(150)
        self.assertEqual(pane.property("sourceFilter"), "all")
        self.assertEqual(self.find_item("calendarEntries").property("count"), 0)
        self.assertFalse(self.find_item("calendarSourceIcs").isVisible())
        self.engine.rootContext().setContextProperty("prizmaSafeMode", False)
        QTest.qWait(150)
        self.assertEqual(self.find_item("calendarEntries").property("count"), 1)
        self.assertEqual(planner.rows, original)

    def test_calendar_labeled_import_review_filter_and_privacy(self):
        class LabeledPlanner(PlannerBoundary):
            def __init__(self):
                super().__init__()
                self.previewed = []
                self.applied = []
                self.cancelled = []
                self.label = ""
                self.day = ""
            @Slot(QUrl, result="QVariantMap")
            def previewIcs(self, url):
                return self.previewLabeledIcs(url, "")
            @Slot(QUrl, str, result="QVariantMap")
            def previewLabeledIcs(self, url, label):
                self.label = label.strip()
                self.previewed.append(self.label)
                if "/" in self.label:
                    return {"error":"label"}
                return {"token":"label-review", "count":1,"duplicates":1,"skipped":0,
                        "titles":["New event"],"calendarLabel":self.label}
            @Slot(str, result=int)
            def confirmIcs(self, token):
                self.applied.append(token)
                self.rows = self.rows + [{"id":"new","sourceKind":"ics","calendarLabel":self.label,
                    "title":"New event","date":self.day,"time":"11:00"}]
                self.eventsChanged.emit()
                return 1
            @Slot(str)
            def cancelIcs(self, token):
                self.cancelled.append(token)
        planner = LabeledPlanner()
        self.engine.rootContext().setContextProperty("prizmaPlanner",planner)
        self.window.setWidth(360)
        self.window.setProperty("mode","calendar")
        QTest.qWait(300)
        pane = self.find_item("calendarPane")
        # Explicit typed label is included in the reviewed token, never inferred
        # from the selected filename, and no event is added until confirmation.
        label = self.find_item("calendarImportLabel")
        self.assertTrue(label.isVisible())
        self.assertGreater(label.width(), 60)
        label.setProperty("text","Private draft")
        pane.beginImport(QUrl.fromLocalFile("/tmp/not-a-label.ics"))
        QTest.qWait(100)
        self.assertEqual(planner.previewed,["Private draft"])
        self.assertIn("Private draft",self.find_item("calendarImportLabelPreview").property("text"))
        self.assertEqual(planner.applied,[])
        self.engine.rootContext().setContextProperty("prizmaSafeMode",True)
        QTest.qWait(150)
        self.assertEqual(planner.cancelled,["label-review"])
        self.assertFalse(self.find_item("calendarImportLabelPreview").isVisible())
        self.assertEqual(label.property("text"),"")
        self.engine.rootContext().setContextProperty("prizmaSafeMode",False)
        QTest.qWait(100)
        label.setProperty("text","/private/path")
        pane.beginImport(QUrl.fromLocalFile("/tmp/not-a-label.ics"))
        QTest.qWait(100)
        self.assertTrue(self.find_item("calendarImportStatus").isVisible())
        self.assertFalse(self.find_item("calendarImportPreview").isVisible())
        label.setProperty("text","School")
        pane.beginImport(QUrl.fromLocalFile("/tmp/not-a-label.ics"))
        QTest.qWait(100)
        self.assertIn("School",self.find_item("calendarImportLabelPreview").property("text"))
        self.assertFalse(self.find_item("calendarDay-1").isVisible())
        self.capture("calendar-labeled-import-review")
        day = QDateTime.currentDateTime().date()
        planner.day = day.toString("yyyy-MM-dd")
        planner.rows = [
            {"id":"local","sourceKind":"local","title":"Local record","date":planner.day,"time":"08:00"},
            {"id":"legacy","sourceKind":"ics","title":"Legacy ICS","date":planner.day,"time":"09:00"},
            {"id":"work","sourceKind":"ics","calendarLabel":"Work","title":"Work event","date":planner.day,"time":"10:00"}]
        planner.eventsChanged.emit()
        self.click("calendarConfirmImport")
        self.assertEqual(planner.applied,["label-review"])
        self.assertEqual(planner.rows[-1]["calendarLabel"],"School")
        original = [dict(row) for row in planner.rows]
        self.open_calendar_day(day.day())
        self.assertEqual(self.find_item("calendarEntries").property("count"),4)
        self.assertEqual(self.find_item("calendarEventLabel2").property("text"),"Work")
        self.click("calendarSourceIcs")
        self.assertEqual(self.find_item("calendarEntries").property("count"),3)
        combo = self.find_item("calendarLabelFilter")
        self.assertTrue(combo.isVisible())
        combo.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Down) # Unlabelled option
        QTest.qWait(100)
        self.assertEqual(pane.property("labelFilter"),"unlabelled")
        self.assertEqual(self.find_item("calendarEntries").property("count"),1)
        QTest.keyClick(self.window, Qt.Key_Down) # School
        QTest.qWait(100)
        self.assertEqual(pane.property("labelFilter"),"label:School")
        self.assertEqual(self.find_item("calendarEntries").property("count"),1)
        self.assertEqual(self.find_item("calendarEventLabel0").property("text"),"School")
        self.capture("calendar-labeled-filter")
        # The selected label also scopes the month indicators, including dates
        # occupied only by records under another source label.
        other = {"id":"only-work","sourceKind":"ics","calendarLabel":"Work","title":"Work only",
            "date":day.addDays(1 if day.day()<day.daysInMonth() else -1).toString("yyyy-MM-dd"),"time":"08:00"}
        planner.rows = planner.rows + [other]
        planner.eventsChanged.emit()
        QTest.qWait(80)
        self.click("plannerMonth")
        self.assertEqual(pane.property("labelFilter"),"label:School")
        other_day = int(other["date"][-2:])
        self.assertFalse(self.find_item("calendarDot-"+str(other_day)).isVisible())
        self.assertTrue(self.find_item("calendarDot-"+str(day.day())).isVisible())
        self.open_calendar_day(day.day())
        planner.rows = [dict(row) for row in original]
        planner.eventsChanged.emit()
        self.click("calendarSourceLocal")
        self.assertFalse(combo.isVisible())
        self.assertEqual(pane.property("labelFilter"),"all")
        self.assertEqual(self.find_item("calendarEntries").property("count"),1)
        self.click("calendarSourceIcs")
        self.assertEqual(self.find_item("calendarEntries").property("count"),3)
        self.engine.rootContext().setContextProperty("prizmaSafeMode",True)
        QTest.qWait(150)
        self.assertFalse(combo.isVisible())
        self.assertEqual(pane.property("labelFilter"),"all")
        self.assertEqual(self.find_item("calendarEntries").property("count"),0)
        self.assertEqual(planner.rows,original)
        self.engine.rootContext().setContextProperty("prizmaSafeMode",False)

    def test_calendar_ics_requires_explicit_confirmation_and_ignores_all_day_alerts(self):
        class ImportPlanner(PlannerBoundary):
            def __init__(self):
                super().__init__()
                self.applied = []
                self.cancelled = []
            @Slot(QUrl, result="QVariantMap")
            def previewIcs(self, url):
                return {"token": "reviewed", "count": 1, "duplicates": 1, "skipped": 2, "titles": ["Sample event"]}
            @Slot(str, result=int)
            def confirmIcs(self, token):
                self.applied.append(token)
                self.rows = [{"id": "all-day", "title": "All day note", "date": QDateTime.currentDateTime().addDays(-1).toString("yyyy-MM-dd"),
                              "endDate": QDateTime.currentDateTime().addDays(1).toString("yyyy-MM-dd"), "time": "", "allDay": True}]
                self.eventsChanged.emit()
                return 1
            @Slot(str)
            def cancelIcs(self, token):
                self.cancelled.append(token)
        planner = ImportPlanner()
        self.engine.rootContext().setContextProperty("prizmaPlanner", planner)
        self.window.setProperty("mode", "calendar")
        QTest.qWait(350)
        self.assertTrue(self.find_item("calendarImport").isVisible())
        pane = self.find_item("calendarPane")
        pane.beginImport(QUrl.fromLocalFile("/tmp/sample.ics"))
        QTest.qWait(120)
        self.assertTrue(self.find_item("calendarImportPreview").isVisible())
        self.assertIn("Mevcut kayıtlar değişmez", self.find_item("calendarImportAddOnly").property("text"))
        self.assertEqual(planner.applied, [])
        self.click("calendarCancelImport")
        self.assertEqual(planner.cancelled, ["reviewed"])
        self.assertEqual(planner.rows, [])
        pane.beginImport(QUrl.fromLocalFile("/tmp/sample.ics"))
        QTest.qWait(120)
        self.click("calendarConfirmImport")
        self.assertEqual(planner.applied, ["reviewed"])
        self.assertEqual(self.find_item("calendarImportStatus").property("text"), "1 etkinlik içe aktarıldı")
        self.assertIsNone(self.window.property("flashed"))
        self.assertIsNone(self.window.property("nextEvent"))
        self.open_calendar_day(QDateTime.currentDateTime().date().day())
        QTest.qWait(80)
        def walk(item):
            for child in item.childItems():
                yield child
                yield from walk(child)
        displayed = [item.property("text") for item in walk(self.window.contentItem()) if item.isVisible()]
        self.assertIn("All day note", displayed)
        self.assertIn("Tüm gün", displayed)

    def test_manual_calendar_event_editor_exact_review_type_and_private_guards(self):
        class EventEditorPlanner(PlannerBoundary):
            def __init__(self):
                super().__init__()
                self.reviewed=[]
                self.updated=[]
                self.cancelled=[]
                self.selected=""
            @Slot(str,result="QVariantMap")
            def reviewLocalEvent(self,event_id):
                self.reviewed.append(event_id)
                self.selected=event_id
                row=next(item for item in self.rows if item["id"]==event_id)
                return {"token":"review-"+event_id,"id":event_id,"title":row["title"],"date":row["date"],
                    "time":row["time"],"timed":event_id=="timed","endTime":row.get("endTime","11:00") if event_id=="timed" else "",
                    "link":row.get("link","")}
            @Slot(str,str,str,result=str)
            def timedEventTimeError(self,date,start,end):
                return "zone" if end=="12:15" else ""
            @Slot(str,str,str,str,str,str,result=str)
            def updateLocalEvent(self,token,date,start,end,title,link):
                self.updated.append((token,date,start,end,title,link))
                self.rows = [dict(row,date=date,time=start,title=title,link=link,endTime=end) if row["id"]==self.selected else row for row in self.rows]
                self.eventsChanged.emit()
                return ""
            @Slot(str)
            def cancelLocalEventEdit(self,token):
                self.cancelled.append(token)
        planner = EventEditorPlanner()
        self.engine.rootContext().setContextProperty("prizmaPlanner",planner)
        self.window.setWidth(360)
        self.window.setProperty("custom",json.dumps({"theme":"buzlu","textSize":120}))
        self.window.setProperty("reducedMotion",True)
        self.window.setProperty("mode","calendar")
        QTest.qWait(300)
        pane=self.find_item("calendarPane")
        day=pane.dateKey(8)
        at=QDateTime.fromString(day+"T10:00:00",Qt.ISODate).toMSecsSinceEpoch()
        planner.rows=[{"id":"point","title":"Original point","date":day,"time":"09:00","sourceKind":"local"},
            {"id":"timed","title":"Original interval","date":day,"time":"10:00","sourceKind":"local","at":at,"endsAt":at+3600000},
            {"id":"ics","title":"Imported","date":day,"time":"12:00","sourceKind":"ics"},
            {"id":"reminder","title":"Reminder","date":day,"time":"13:00","sourceKind":"local","kind":"reminder"}]
        planner.eventsChanged.emit()
        self.open_calendar_day(8)
        self.assertTrue(self.find_item("calendarEventEditor0").isVisible())
        self.assertTrue(self.find_item("calendarEventEditor1").isVisible())
        self.assertFalse(self.find_item("calendarEventEditor2").isVisible())
        self.assertFalse(self.find_item("calendarEventEditor3").isVisible())
        self.click("calendarEventEditor0")
        self.assertEqual(planner.reviewed,["point"])
        self.assertEqual(self.find_item("calendarEditTitle").property("text"),"Original point")
        self.assertFalse(self.find_item("calendarEditEnd").isVisible())
        self.find_item("calendarEditTitle").setProperty("text","Updated point")
        self.find_item("calendarEditStart").setProperty("text","09:15")
        self.find_item("calendarEditDate").setProperty("text","2027-02-30")
        QTest.qWait(50)
        self.assertFalse(self.find_item("calendarEditSave").isEnabled())
        self.find_item("calendarEditDate").setProperty("text",day)
        self.find_item("calendarEditLink").setProperty("text","https://example.test/meeting")
        self.click("calendarEditSave")
        self.assertEqual(planner.updated,[("review-point",day,"09:15","","Updated point","https://example.test/meeting")])
        self.click("calendarEventEditor1")
        self.assertTrue(self.find_item("calendarEditEnd").isVisible())
        self.assertEqual(self.find_item("calendarEditEnd").property("text"),"11:00")
        self.find_item("calendarEditEnd").setProperty("text","09:00")
        QTest.qWait(50)
        self.assertFalse(self.find_item("calendarEditSave").isEnabled())
        self.find_item("calendarEditEnd").setProperty("text","12:15")
        QTest.qWait(50)
        self.assertFalse(self.find_item("calendarEditSave").isEnabled())
        self.find_item("calendarEditEnd").setProperty("text","12:30")
        self.find_item("calendarEditTitle").setProperty("text","Edited interval")
        dialog = self.window.findChild(QObject,"calendarEventEditorDialog")
        self.assertIsNotNone(dialog)
        self.assertEqual(dialog.property("background").property("color").alpha(),255,
            "modal form must not reveal calendar rows beneath translucent glass")
        self.capture("calendar-event-editor")
        self.click("calendarEditSave")
        self.assertEqual(planner.updated[-1],("review-timed",day,"10:00","12:30","Edited interval",""))
        self.click("calendarEventEditor1")
        # Even a changed record without its signal cannot pass the UI review.
        planner.rows[1]["title"]="Unseen newer title"
        self.click("calendarEditSave")
        self.assertEqual(len(planner.updated),2)
        self.assertIn("review-timed",planner.cancelled)
        self.click("calendarEventEditor1")
        draft=self.find_item("calendarEditTitle")
        draft.setProperty("text","Private draft")
        self.engine.rootContext().setContextProperty("prizmaSafeMode",True)
        QTest.qWait(150)
        self.assertFalse(draft.isVisible())
        self.assertEqual(draft.property("text"),"")
        self.assertEqual(len(planner.updated),2)
        self.assertIsNone(pane.property("eventEditReview").toVariant() if isinstance(pane.property("eventEditReview"),QJSValue) else pane.property("eventEditReview"))
        self.engine.rootContext().setContextProperty("prizmaSafeMode",False)

    def test_manual_calendar_optional_end_validates_and_creates_only_exact_intervals(self):
        class TimedPlanner(PlannerBoundary):
            def __init__(self):
                super().__init__()
                self.timed_calls = []
            @Slot(str,str,str,result=str)
            def timedEventTimeError(self,date,start,end):
                return "zone" if end == "10:15" else ""
            @Slot(str,str,str,str,str,result=bool)
            def addTimedEvent(self,date,start,end,title,link):
                self.timed_calls.append((date,start,end,title,link))
                def epoch(time):
                    return QDateTime.fromString(date+"T"+time+":00",Qt.ISODate).toMSecsSinceEpoch()
                self.rows = self.rows + [{"id":title,"title":title,"date":date,"time":start,
                    "at":epoch(start),"endsAt":epoch(end),"sourceKind":"local","link":link}]
                self.eventsChanged.emit()
                return True
        planner=TimedPlanner()
        self.engine.rootContext().setContextProperty("prizmaPlanner",planner)
        self.window.setWidth(360)
        self.window.setProperty("mode","calendar")
        QTest.qWait(350)
        self.open_calendar_day(8)
        end=self.find_item("plannerEndTime")
        title=self.find_item("plannerTitle")
        self.assertTrue(end.isVisible())
        self.assertEqual(end.property("text"),"")
        title.setProperty("text","Point event")
        self.click("plannerAdd")
        self.assertEqual(planner.timed_calls,[])
        self.assertNotIn("endsAt",planner.rows[0])
        title.setProperty("text","Timed event")
        end.setProperty("text","08:59")
        QTest.qWait(100)
        self.assertFalse(self.find_item("plannerAdd").isEnabled())
        self.assertTrue(self.find_item("plannerEndError").isVisible())
        end.setProperty("text","10:15")
        QTest.qWait(100)
        self.assertFalse(self.find_item("plannerAdd").isEnabled())
        self.assertIn("iki kez",self.find_item("plannerEndError").property("text"))
        self.assertEqual(planner.timed_calls,[])
        end.setProperty("text","10:30")
        QTest.qWait(100)
        self.assertTrue(self.find_item("plannerAdd").isEnabled())
        self.capture("calendar-optional-end")
        self.click("plannerAdd")
        self.assertEqual(planner.timed_calls[0][1:],("09:00","10:30","Timed event",""))
        self.assertEqual(end.property("text"),"")
        self.assertIn("endsAt",planner.rows[1])
        title.setProperty("text","Overlapping")
        self.find_item("plannerTime").setProperty("text","10:00")
        end.setProperty("text","11:00")
        self.click("plannerAdd")
        self.assertIn("2",self.find_item("calendarConflictSummary").property("text"))
        self.assertTrue(self.find_item("calendarConflictSummary").isVisible())
        title.setProperty("text","Private draft")
        end.setProperty("text","12:00")
        self.engine.rootContext().setContextProperty("prizmaSafeMode",True)
        QTest.qWait(150)
        self.assertEqual(end.property("text"),"")
        self.assertEqual(title.property("text"),"")
        self.assertEqual(len(planner.timed_calls),2)
        self.engine.rootContext().setContextProperty("prizmaSafeMode",False)
        QTest.qWait(150)
        self.assertEqual(end.property("text"),"")
        self.assertEqual(len(planner.rows),3)

    def test_event_can_be_added_with_a_meeting_link(self):
        planner = PlannerBoundary()
        self.engine.rootContext().setContextProperty("prizmaPlanner", planner)
        self.window.setProperty("mode", "calendar")
        QTest.qWait(350)
        page = self.find_item("plannerLink").parentItem()
        page.setProperty("page", "day")
        QTest.qWait(60)
        self.find_item("plannerTitle").setProperty("text", "Ekip")
        self.find_item("plannerLink").setProperty("text", "meet.example.com/a")
        self.click("plannerAdd")
        self.assertEqual(planner.rows[0]["link"], "meet.example.com/a")
        self.assertEqual(self.find_item("plannerLink").property("text"), "")
        self.click("plannerJoin")
        self.assertEqual(planner.joined, ["Ekip"])

    def test_day_summary_lists_projects_and_can_be_switched_off(self):
        day = DayBoundary([{"app": "", "project": "/p/Prizma", "name": "Prizma", "seconds": 7500},
                           {"app": "firefox", "project": "", "name": "", "seconds": 1800},
                           {"app": "kcalc", "project": "", "name": "", "seconds": 20}])
        self.engine.rootContext().setContextProperty("prizmaDay", day)
        self.window.setProperty("mode", "day")
        QTest.qWait(400)
        self.assertEqual(self.find_item("dayTotal").property("text"), "2 sa 35 dk")
        self.assertEqual(self.find_item("dayRows").property("count"), 2, "short visits do not get their own line")
        self.click("dayWeekly")
        self.assertTrue(self.find_item("weekChart").isVisible())
        self.assertEqual(self.find_item("dayTotal").property("text"), "12 sa 56 dk")
        if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
            self.window.grabWindow().save(f"{folder}/week.png")
        self.click("dayWeekly")
        self.click("dayLogSwitch")
        self.assertFalse(day.on)
        self.click("dayClear")
        self.assertEqual(self.find_item("dayRows").property("count"), 0)

    def test_corrupted_override_is_read_safely_without_rewriting_raw_settings(self):
        raw = '{"__proto__":{"dockTop":true},"constructor":"bad","dockGap":-9,"pace":999,"accent":"bad","theme":"neon"}'
        self.window.setProperty("custom", raw)
        QTest.qWait(30)
        self.assertEqual(self.window.property("custom"), raw)
        self.window.customize("dockGap", 4)
        self.assertEqual(json.loads(self.window.property("custom")), {"dockGap":4,"pace":250,"theme":"neon"})
        self.window.customize("constructor", "not a setting")
        self.assertEqual(json.loads(self.window.property("custom")), {"dockGap":4,"pace":250,"theme":"neon"})

    def test_themes_can_be_worn_saved_undone_and_deleted(self):
        self.window.setProperty("savedThemes", "[]")
        self.window.setProperty("mode", "appearance")
        QTest.qWait(400)
        before = self.window.property("activeProfile")
        glass = lambda: self.window.property("glassPreferences").toVariant()
        custom = lambda: json.loads(self.window.property("custom") or "{}")
        self.window.customize("dockGap", 9)
        self.window.customize("textSize", 105)
        icons = self.window.property("tabIconStyle")
        bar = self.window.property("dockIconStyle")
        self.click("theme-neon")
        self.assertEqual(self.window.property("activeProfile"), 2)
        self.assertEqual(glass()["glowStrength"], 100)
        self.assertEqual(self.window.property("tabIconStyle"), "color", "a theme brings the island's icons")
        self.assertEqual(self.window.property("dockIconStyle"), bar, "and leaves the bar's")
        self.assertEqual(custom(), {"theme": "neon", "dockGap": 9, "textSize": 105}, "the bar keeps its shape")
        self.window.customize("pace", 70)
        self.click("themeAdd")
        self.find_item("themeName").setProperty("text", " Benim ")
        self.click("themeSave")
        self.click("themeUndo")
        self.assertEqual(self.window.property("activeProfile"), before)
        self.assertEqual(glass()["cornerRoundness"], 50)
        self.assertEqual(self.window.property("tabIconStyle"), icons)
        self.assertEqual(custom(), {"dockGap": 9, "textSize": 105}, "undone in full")
        self.assertEqual(self.find_item("themeChoice0").property("text"), "Benim")
        self.click("themeChoice0")
        self.assertEqual(custom(), {"theme": "neon", "dockGap": 9, "pace": 70, "textSize": 105})
        self.assertTrue(self.find_item("themeChoice0").property("selected"))
        self.click("theme-neon")
        self.assertNotIn("pace", custom(), "clicking the worn theme takes back the changes")
        self.click("themeRemove0")
        self.assertEqual(self.window.property("savedThemes"), "[]")

    def test_themes_leave_the_shape_of_the_bar_alone(self):
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        dock.show()
        QTest.qWait(150)
        tray = dock.findChild(QObject, "dockTray")
        apps = dock.findChild(QObject, "dockAppsSurface")
        status = dock.findChild(QObject, "dockStatusSurface")
        self.assertEqual(apps.width(), tray.width())
        self.window.customize("dockIslands", True)
        QTest.qWait(200)
        self.assertTrue(status.property("active"))
        self.assertGreater(status.x(), apps.width())
        clock = dock.findChild(QObject, "dockClockSurface")
        self.assertAlmostEqual(status.x() + status.width() + tray.property("clockSpan"), tray.width())
        if clock.property("active"):
            self.assertGreater(clock.x(), status.x() + status.width())
        self.window.customize("dockTop", True)
        QTest.qWait(150)
        self.assertLess(tray.y(), dock.height())
        self.assertTrue(dock.property("atTop"))
        self.window.customize("dockTop", False)
        self.window.customize("dockIslands", False)
        QTest.qWait(200)
        self.assertFalse(status.property("active"))
        self.assertEqual(apps.width(), tray.width())
        def shape():
            tray = dock.findChild(QObject, "dockTray")
            start = dock.findChild(QObject, "dockStart")
            return (tray.width(), tray.height(), tray.y(), tray.property("radius"), start.width() if start else 0, dock.width(), dock.height())
        self.window.setProperty("mode", "appearance")
        QTest.qWait(400)
        for own in ({}, {"dockRadius": 20, "dockGap": 6, "dockBottom": 11}):
            for key, value in own.items():
                self.window.customize(key, value)
            QTest.qWait(150)
            before = shape()
            looks = set()
            for theme in ("buzlu", "vitray", "tayf", "kesme", "neon", "aksam", "sade", "morufuk", "kutup", "koz", "nane", "inci", "gece", "hale", "klasik"):
                self.click("theme-" + theme)
                QTest.qWait(60)
                self.assertEqual(shape(), before, theme)
                looks.add(self.window.property("switcherLook"))
            self.assertEqual(len(looks), 15, "Alt+Tab wears each theme differently")
        if folder := os.environ.get("PRIZMA_LOOKS"):
            for theme in ("buzlu", "vitray", "tayf", "kesme", "neon", "aksam", "sade", "morufuk", "kutup", "koz", "nane", "inci", "gece", "hale", "klasik"):
                self.click("theme-" + theme)
                Path(folder, theme + ".json").write_text(self.window.property("switcherLook"))
        dock.close()
        dock.deleteLater()

    def test_an_old_theme_becomes_the_whole_theme_once(self):
        for name, value in {"cornerRoundness": 72, "glassTransparency": 42, "glowStrength": 45}.items():
            self.window.setGlassPreference(name, value)
        self.window.setProperty("custom", "{}")
        self.window.setProperty("themesSettled", False)
        icons = self.window.property("dockIconStyle")
        self.window.settleTheme()
        self.assertEqual(json.loads(self.window.property("custom")).get("theme"), "buzlu")
        self.assertEqual(self.window.property("dockIconStyle"), icons, "icons chosen by hand stay")
        self.assertTrue(self.window.property("blurEnabled"), "frosted glass is blurred")
        self.window.setProperty("custom", "{}")
        self.window.settleTheme()
        self.assertEqual(self.window.property("custom"), "{}", "never again")

    def test_second_display_shares_settings_and_the_timer(self):
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/Main.qml")))
        mirror = component.createWithInitialProperties({"primary": self.window})
        self.assertIsNotNone(mirror, component.errorString())
        mirror.show()
        QTest.qWait(80)
        try:
            self.window.setProperty("reducedMotion", True)
            self.assertTrue(mirror.property("reducedMotion"))
            mirror.setProperty("coverGlow", False)
            self.assertFalse(self.window.property("coverGlow"))
            self.assertTrue(mirror.selectLayout("smooth"))
            QTest.qWait(50)
            self.assertEqual(self.window.property("layoutProfile"), "smooth")
            self.assertEqual(mirror.property("layoutProfile"), "smooth")
            self.assertTrue(self.window.property("controlsSmoothLayout"))
            self.assertTrue(self.window.selectLayout("default"))
            self.assertEqual(mirror.property("layoutProfile"), "default")
            mirror.toggleTimer()
            self.assertTrue(self.window.property("timerRunning"))
            self.assertTrue(mirror.property("timerRunning"))
            self.window.toggleTimer()
            self.assertFalse(mirror.property("timerRunning"))
        finally:
            mirror.close()
            mirror.deleteLater()
            QTest.qWait(60)
        self.window.setProperty("reducedMotion", False)

    def test_dashboard_calendar_share_width_and_calendar_is_reachable_in_kde_header(self):
        self.window.setWidth(960)
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("custom", '{"theme":"klasik","compactNavigation":false}')
        self.window.setProperty("mode", "overview")
        QTest.qWait(150)
        island = self.find_item("activityIsland")
        overview_width = island.width()
        home = self.find_item("notchTab-dashboard")
        calendar = self.find_item("notchTab-calendar")
        def click_tab(tab):
            self.assertTrue(tab.isVisible() and tab.isEnabled())
            QTest.mouseClick(self.window, Qt.LeftButton, Qt.NoModifier,
                             tab.mapToScene(QPointF(tab.width()/2, tab.height()/2)).toPoint())
        click_tab(home)
        QTest.qWait(100)
        self.assertEqual(self.window.property("mode"), "dashboard")
        self.assertGreaterEqual(island.width(), overview_width, "Home must not shrink the normal notch")
        home_width = island.width()
        click_tab(calendar)
        QTest.qWait(100)
        self.assertEqual(self.window.property("mode"), "calendar")
        self.assertAlmostEqual(island.width(), home_width, delta=1)
        click_tab(home)
        QTest.qWait(100)
        self.assertAlmostEqual(island.width(), home_width, delta=1)

    def test_default_navigation_prioritizes_everyday_pages_without_losing_tabs(self):
        self.window.setProperty("custom", "{}")
        QTest.qWait(50)
        tabs = self.window.property("shownTabs").toVariant()
        modes = [row["mode"] for row in tabs]
        self.assertEqual(modes[:5], ["overview", "activity", "sessions", "controls", "tools"])
        self.assertEqual(modes[-1], "appearance")
        self.assertEqual(len(modes), len(set(modes)))
        self.assertNotEqual(next(row["glyph"] for row in tabs if row["mode"] == "overview"),
                            next(row["glyph"] for row in tabs if row["mode"] == "dashboard"))
        self.window.setProperty("custom", '{"tabOrder":"notes,activity,overview","tabsHidden":"sites"}')
        QTest.qWait(50)
        modes = [row["mode"] for row in self.window.property("shownTabs").toVariant()]
        self.assertEqual(modes[:3], ["notes", "activity", "overview"])
        self.assertNotIn("sites", modes)
        self.window.setProperty("custom", '{"theme":"inci","tabOrder":"notes,activity,overview","tabsHidden":"sites","compactNavigation":true}')
        self.window.openSettings(1)
        QTest.qWait(400)
        self.click("resetNavigationOrder")
        self.assertEqual(self.look("theme"), "inci")
        self.assertTrue(self.look("compactNavigation"))
        self.assertIsNone(self.look("tabOrder"))
        self.assertIsNone(self.look("tabsHidden"))
        modes = [row["mode"] for row in self.window.property("shownTabs").toVariant()]
        self.assertEqual(modes[:5], ["overview", "activity", "sessions", "controls", "tools"])
        self.assertIn("sites", modes)

    def test_compact_navigation_preserves_tab_order_current_visibility_and_keyboard(self):
        self.window.setProperty("custom", '{"tabOrder":"notes,overview,controls,activity,record,phone,call","tabsHidden":"sites"}')
        self.window.setProperty("mode", "appearance")
        QTest.qWait(350)
        self.click("settingsSection1")
        self.click("custom-compactNavigation")
        self.assertTrue(self.look("compactNavigation"))
        self.window.setProperty("mode", "call")
        QTest.qWait(350)
        capsule = self.find_item("compactNavCapsule")
        visible = capsule.property("visibleModes").toVariant()
        overflow = capsule.property("overflowModes").toVariant()
        self.assertEqual(visible[:3], ["notes", "overview", "controls"])
        self.assertIn("call", visible)
        self.assertNotIn("sites", visible + overflow)
        self.assertEqual(len(visible + overflow), len(set(visible + overflow)))
        self.assertTrue(self.find_item("notchTab-appearance").isVisible())
        self.capture("compact-navigation")
        self.click("compactTabOverflow")
        popup = self.window.findChild(QObject, "compactTabPicker")
        self.assertTrue(popup.property("opened"))
        self.capture("compact-navigation-picker")
        QTest.keyClick(self.window, Qt.Key_Escape)
        QTest.qWait(100)
        self.assertFalse(popup.property("opened"))
        self.assertEqual(self.window.property("mode"), "call")
        self.find_item("compactTabOverflow").forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Space)
        QTest.qWait(100)
        self.assertTrue(popup.property("opened"))
        view = self.find_item("compactTabPickerRows")
        self.assertGreaterEqual(view.property("currentIndex"), 0)
        QTest.keyClick(self.window, Qt.Key_Down)
        chosen = capsule.property("overflowModes").toVariant()[view.property("currentIndex")]
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(350)
        self.assertEqual(self.window.property("mode"), chosen)
        self.assertFalse(popup.property("opened"))
        self.assertIn(chosen, capsule.property("visibleModes").toVariant())
        self.click("compactTabOverflow")
        self.window.flash("volume", "", 42, "", 1500, None)
        QTest.qWait(200)
        self.assertFalse(popup.property("opened"), "a hardware header closes overflow")
        self.window.setProperty("flashed", None)
        self.window.setProperty("mode", "appearance")
        QTest.qWait(350)
        self.window.customize("compactNavigation", False)
        QTest.qWait(100)
        self.assertTrue(self.find_item("notchTab-notes").isVisible())
        # Layout-controlled values remain explicit when a user switches them off.
        self.assertIs(self.look("compactNavigation"), False)

    def test_compact_navigation_mouse_short_page_cover_and_all_hidden(self):
        self.window.setWidth(312)
        self.window.setProperty("custom", '{"theme":"inci","compactNavigation":true,"tabOrder":"notes,overview,controls,activity,tools,sites,record"}')
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("coverBackdrop", True)
        self.session.play(duration=220000, position=120000, title="Cover test")
        self.window.setProperty("mode", "activity")
        QTest.qWait(350)
        self.window.setProperty("flashed", None)
        QTest.qWait(100)
        capsule = self.find_item("compactNavCapsule")
        self.assertEqual(capsule.property("ink"), self.find_item("islandTabs").property("ink"))
        self.assertEqual(capsule.property("ink"), QColor("#f5f5f7"))
        self.assertLessEqual(len(capsule.property("visibleModes").toVariant()), capsule.property("capacity"))
        self.capture("compact-navigation-cover")
        self.click("compactTabOverflow")
        popup = self.window.findChild(QObject, "compactTabPicker")
        self.assertTrue(popup.property("opened"))
        self.assertLessEqual(popup.property("y") + popup.property("height"), capsule.property("islandHeight"))
        view = self.find_item("compactTabPickerRows")
        chosen = capsule.property("overflowModes").toVariant()[view.property("currentIndex")]
        self.assertNotEqual(chosen, "tools", "unavailable tools must be skipped by keyboard")
        self.click("compactOverflow-" + chosen)
        self.assertFalse(popup.property("opened"))
        self.assertEqual(self.window.property("mode"), chosen)
        all_tabs = [tab["mode"] for tab in self.window.property("allTabs").toVariant()]
        self.window.customize("tabsHidden", ",".join(all_tabs))
        self.window.setProperty("mode", "activity")
        QTest.qWait(100)
        self.assertEqual(capsule.property("visibleModes").toVariant(), [])
        self.assertFalse(self.find_item("compactTabOverflow").isVisible())
        self.click("notchTab-appearance")
        self.assertEqual(self.window.property("mode"), "appearance")
        self.window.setProperty("custom", '{"theme":"tayf"}')
        QTest.qWait(150)
        self.assertTrue(self.find_item("tabWords").isVisible(), "theme navigation remains the default")

    def test_empty_notch_header_does_not_close_the_open_page(self):
        self.window.setWidth(960)
        self.window.setProperty("reducedMotion", True)
        for look in ({"theme":"klasik"}, {"theme":"tayf"}, {"theme":"klasik","compactNavigation":True}):
            self.window.setProperty("custom", json.dumps(look))
            self.window.setProperty("mode", "overview")
            QTest.qWait(150)
            band = self.find_item("islandTabs")
            self.assertTrue(band.isEnabled())
            # Tayf's text buttons legitimately occupy the band's full height;
            # its blank left margin remains the equivalent background target.
            top = QPointF(10 if look["theme"] == "tayf" else band.width() / 2, 3)
            for local in (top, QPointF(10, band.height() / 2 + 10)):
                spot = band.mapToScene(local).toPoint()
                QTest.mouseClick(self.window, Qt.LeftButton, Qt.NoModifier, spot)
                QTest.qWait(50)
                self.assertEqual(self.window.property("mode"), "overview", look)
            self.click("notchTab-overview")
            self.assertEqual(self.window.property("mode"), "", "the active tab remains an explicit close control")

    def test_band_of_tabs_switches_pages_and_folds_them(self):
        island = self.find_item("activityIsland")
        idle_height = island.height()
        for page in ("sites", "sessions", "clipboard", "overview", "notes", "controls", "system", "record", "phone", "call", "appearance"):
            self.window.setProperty("mode", "activity")
            QTest.qWait(300)
            self.click("notchTab-" + page)
            self.assertEqual(self.window.property("mode"), page)
            QTest.qWait(320)
            self.assertFalse(self.find_item("activityButton").isEnabled(), "the header makes room for the tabs")
            self.click("notchTab-" + page)
            self.assertEqual(self.window.property("mode"), "", "a second click folds " + page)
            QTest.qWait(300)
        self.window.setProperty("mode", "calendar")
        QTest.qWait(350)
        band = self.find_item("islandTabs")
        spot = band.mapToScene(QPointF(8, band.height() / 2 + 10)).toPoint()
        QTest.mouseClick(self.window, Qt.LeftButton, Qt.NoModifier, spot)
        self.assertEqual(self.window.property("mode"), "calendar", "the empty part of the band is inside the page")
        QTest.keyClick(self.window, Qt.Key_Escape)
        QTest.qWait(400)
        self.assertEqual(self.window.property("mode"), "")
        self.assertEqual(island.height(), idle_height)
        self.window.setProperty("mode", "controls")
        QTest.qWait(300)
        self.window.flash("volume", "", 40, "", 1500, None)
        QTest.qWait(200)
        self.assertFalse(band.isEnabled(), "a message takes the band's place")

    def test_dock_launch_hop_settles_on_real_window_and_motion_policy(self):
        game = GameBoundary()
        self.engine.rootContext().setContextProperty("prizmaGame",game)
        self.engine.rootContext().setContextProperty("prizmaSafeMode",False)
        self.window.setProperty("custom",json.dumps({"dockHop":True,"pace":100}))
        self.window.setProperty("reducedMotion",False)
        self.window.setProperty("lowEffects",False)
        self.window.setProperty("gameLightEffects",True)
        self.window.setProperty("dockMagnify",True)
        dock=self.dock_window()
        dock.show()
        QTest.qWait(160)
        def current():
            def walk(parent):
                for child in parent.childItems():
                    yield child
                    yield from walk(child)
            return next(child for child in walk(dock.contentItem()) if child.objectName()=="dockEntry-browser.desktop")
        def click():
            item=current()
            QTest.mouseClick(dock,Qt.LeftButton,Qt.NoModifier,item.mapToScene(QPointF(item.width()/2,item.height()/2)).toPoint())
            QTest.qWait(110)
        def idle():
            self.assertAlmostEqual(current().property("hop"),0,delta=.01)
        self.assertFalse(self.window.property("motionDisabled"))
        icon=current()
        spot=icon.mapToScene(QPointF(icon.width()/2,icon.height()/2)).toPoint()
        QTest.mouseMove(dock,spot-QPoint(3,0))
        QTest.mouseMove(dock,spot)
        QTest.qWait(160)
        self.assertGreater(current().property("magnify"),1.1,"prove hover magnification is active before transition")
        click()
        self.assertGreater(current().property("hop"),1,"accepted launch begins the existing animation")
        # A preference transition during the rise must cancel the animation,
        # not leave an in-flight hop running under reduced motion.
        self.window.setProperty("reducedMotion",True)
        QTest.qWait(35)
        idle()
        self.assertAlmostEqual(current().property("magnify"),1,delta=.01)
        click()
        idle()
        self.window.setProperty("reducedMotion",False)
        QTest.qWait(110)
        idle() # Re-enabling must not restart a canceled animation.
        click()
        self.assertGreater(current().property("hop"),1)
        game.set_manual(True)
        QTest.qWait(35)
        idle()
        game.set_manual(False)
        QTest.qWait(110)
        idle()
        click()
        self.assertGreater(current().property("hop"),1)
        self.engine.rootContext().setContextProperty("prizmaSafeMode",True)
        QTest.qWait(35)
        idle()
        self.engine.rootContext().setContextProperty("prizmaSafeMode",False)
        QTest.qWait(110)
        click()
        self.assertGreater(current().property("hop"),1)
        self.window.customize("dockHop",False)
        QTest.qWait(35)
        idle()
        click()
        idle() # Turning off launch hops stops the current and next bounce.
        self.window.customize("dockHop",True)
        QTest.qWait(100)
        self.desktop.launch_accepts=False
        click()
        idle() # Rejected launch provides existing failure report, never false bounce.
        self.desktop.launch_accepts=True
        click()
        self.assertGreater(current().property("hop"),1)
        self.layouts.extra_windows=[{"id":"browser-live","app":"browser","title":"Fixture","output":"DP-1"}]
        self.layouts.windowMenuChanged.emit()
        QTest.qWait(35)
        idle()
        self.assertEqual(len(current().property("entryGroup").toVariant()),1)
        before=list(self.desktop.launched)
        click()
        idle()
        self.assertEqual(self.desktop.launched,before,"focus existing window, not launch another")
        self.layouts.extra_windows=[]
        self.layouts.windowMenuChanged.emit()
        QTest.qWait(110)
        click()
        self.assertGreater(current().property("hop"),1)
        QTest.qWait(900)
        idle() # No window appeared: finite bounce still settles normally.

    def test_dock_mixer_keeps_shared_audio_watch_during_island_handoff(self):
        studio = StudioBoundary()
        self.engine.rootContext().setContextProperty("prizmaDeviceStudio", studio)
        self.window.setProperty("reducedMotion", False)
        self.window.setProperty("mode", "mixer")
        QTest.qWait(450)
        self.assertTrue(studio.open_mixer)
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        try:
            dock.show()
            QTest.qWait(100)
            QMetaObject.invokeMethod(dock.findChild(QObject, "dockSound"), "click")
            QTest.qWait(600)
            popup = dock.findChild(QObject, "dockReadingPopover")
            self.assertTrue(popup.property("visible"))
            self.assertTrue(studio.open_mixer, "old island teardown must not stop the new dock watch")
            popup.close()
            QTest.qWait(300)
            self.assertFalse(studio.open_mixer)
        finally:
            dock.close()
            dock.deleteLater()

    def test_refract_clock_opens_tall_local_dashboard(self):
        privacy = ScreenPrivacyBoundary()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        class TaskPlanner(PlannerBoundary):
            def __init__(self):
                super().__init__()
                self.work = [{"id":"mock-task","title":"Review fixture","completed":False},
                             {"id":"mock-task-2","title":"Call team","completed":False}]
                self.completed = []
            tasks = Property("QVariantList", lambda self: self.work, notify=PlannerBoundary.tasksChanged)
            @Slot(str, bool)
            def setCompleted(self, identifier, completed):
                self.completed.append((identifier, completed))
                self.work = [dict(row, completed=completed) if row["id"] == identifier else row for row in self.work]
                self.tasksChanged.emit()
        planner = TaskPlanner()
        self.engine.rootContext().setContextProperty("prizmaPlanner", planner)
        self.session.readings = dict(self.session.readings, diskTotal=1024**3*500, diskFree=1024**3*199)
        self.session.play(duration=180000, position=36000, canSeek=True, previous=True, next=True)
        self.session.metricsChanged.emit()
        previous = self.window.property("layoutProfile")
        hidden = self.window.property("dockHiddenParts")
        self.window.setProperty("layoutProfile", "refract")
        self.window.setProperty("reducedMotion", True)
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            dock.setProperty("availableWidth", 1560)
            dock.show()
            QTest.qWait(150)
            clock = dock.findChild(QObject, "dockClock")
            self.assertTrue(clock.isVisible())
            QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier,
                             clock.mapToScene(QPointF(clock.width()/2, clock.height()/2)).toPoint())
            QTest.qWait(180)
            popup = dock.findChild(QObject, "dockReadingPopover")
            self.assertTrue(popup.property("visible"))
            self.assertEqual(popup.property("page"), "dashboard")
            self.assertEqual(self.window.property("mode"), "")
            self.assertIs(popup.property("anchorItem"), clock)
            self.assertGreater(popup.property("height"), 450)
            screen = dock.screen().geometry()
            point = clock.mapToScene(popup.property("anchorOffset"))
            self.assertGreaterEqual(dock.x()+point.x(), screen.x()-1)
            self.assertLessEqual(dock.x()+point.x()+popup.property("width"), screen.right()+2)
            self.assertGreaterEqual(dock.y()+point.y(), screen.y()-1)
            self.assertLessEqual(dock.y()+point.y()+popup.property("height"), screen.bottom()+2)
            def find(parent, name):
                if parent.objectName() == name: return parent
                for child in parent.childItems():
                    got = find(child, name)
                    if got is not None: return got
                return None
            def click(name):
                # Avoid wrapping transient QML delegate subclasses in PySide.
                action = self.engine.evaluate("""(function visit(item, name) {
                    if (item.objectName === name && item.visible) { item.click(); return true }
                    for (const child of item.children) if (visit(child, name)) return true
                    return false
                })""")
                self.assertTrue(action.call([self.engine.newQObject(popup.property("contentItem")), name]).toBool(), name)
                QTest.qWait(100)
            self.assertIsNotNone(find(popup.property("contentItem"), "homeDashboard"))
            body = popup.property("contentItem")
            inspect = self.engine.evaluate("""(function(root, name) {
                function visit(item) {
                    if (item.objectName === name) {
                        return { visible: item.visible, x: item.mapToItem(null, 0, 0).x,
                            width: item.width, wide: item.wide || false, reversed: item.reversed || false }
                    }
                    for (const child of item.children) {
                        const result = visit(child)
                        if (result) return result
                    }
                    return null
                }
                return visit(root)
            })""")
            def details(name):
                return inspect.call([self.engine.newQObject(body), name]).toVariant()
            player = details("refractDashboardPlayer")
            focus = details("refractDashboardTimerCard")
            tasks = details("refractDashboardTasksCard")
            device = details("refractDashboardDeviceRow")
            self.assertIsNotNone(player)
            self.assertIsNotNone(focus)
            self.assertIsNotNone(tasks)
            self.assertIsNotNone(device)
            self.assertTrue(player["visible"] and focus["visible"] and tasks["visible"] and device["visible"])
            self.assertAlmostEqual(focus["width"], tasks["width"], delta=2)
            self.assertLess(focus["x"], tasks["x"])
            self.assertTrue(details("refractDashboardMetricRing")["visible"])
            dashboard_width = popup.property("width")
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                popup.property("contentItem").window().grabWindow().save(f"{folder}/refract-dashboard.png")
            click("refractDashboardStartFocus")
            self.assertTrue(self.window.property("timerRunning"))
            self.window.toggleTimer()
            anchor = popup.property("anchorOffset")
            height = popup.property("height")
            click("dockReadingTab-focus")
            self.assertEqual(popup.property("page"), "focus")
            self.assertIs(popup.property("anchorItem"), clock)
            self.assertEqual(popup.property("anchorOffset"), anchor)
            self.assertEqual(popup.property("height"), height)
            click("dockReadingTab-calendar")
            self.assertEqual(popup.property("page"), "calendar")
            calendar = details("calendarMonthView")
            self.assertGreater(popup.property("width"), dashboard_width)
            self.assertTrue(calendar["wide"])
            self.assertTrue(calendar["reversed"])
            self.assertGreater(details("calendarSelectedColumn")["x"], details("calendarMonthGrid")["x"])
            self.assertLess(details("calendarQuickReminder")["x"], details("calendarSelectedColumn")["x"], "Refract reminder footer belongs under the month")
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                popup.property("contentItem").window().grabWindow().save(f"{folder}/refract-calendar.png")
            click("dockReadingTab-dashboard")
            self.assertEqual(popup.property("width"), dashboard_width)
            self.assertEqual(popup.property("page"), "dashboard")
            click("refractDashboardFocus")
            self.assertEqual(popup.property("page"), "focus")
            self.assertEqual(self.window.property("mode"), "")
            click("dockReadingTab-dashboard")
            QTest.keyClick(popup.property("contentItem").window(), Qt.Key_Escape)
            QTest.qWait(120)
            self.assertFalse(popup.property("visible"))
            QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier,
                             clock.mapToScene(QPointF(clock.width()/2, clock.height()/2)).toPoint())
            QTest.qWait(180)
            self.assertTrue(popup.property("visible"))
            self.window.setDockPart("clock", False)
            QTest.qWait(120)
            self.assertFalse(popup.property("visible"))
            self.window.setDockPart("clock", True)
            QTest.qWait(150)
            self.assertFalse(popup.property("visible"))
            QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier,
                             clock.mapToScene(QPointF(clock.width()/2, clock.height()/2)).toPoint())
            QTest.qWait(180)
            self.assertTrue(popup.property("visible"))
            self.window.setProperty("layoutProfile", "default")
            QTest.qWait(150)
            self.assertFalse(popup.property("visible"), "layout changes revoke a popup with stale geometry")
            self.window.setProperty("layoutProfile", "refract")
            QTest.qWait(150)
            QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier,
                             clock.mapToScene(QPointF(clock.width()/2, clock.height()/2)).toPoint())
            QTest.qWait(180)
            self.assertTrue(popup.property("visible"))
            privacy.presenting = True; privacy.changed.emit()
            QTest.qWait(120)
            self.assertFalse(popup.property("visible"))
            self.assertEqual(self.window.property("mode"), "")
        finally:
            self.window.setProperty("layoutProfile", previous)
            self.window.setProperty("dockHiddenParts", hidden)
            dock.close(); dock.deleteLater()

    def test_workspace_reference_calendar_header_and_dock_geometry(self):
        planner = PlannerBoundary()
        self.engine.rootContext().setContextProperty("prizmaPlanner", planner)
        self.window.setProperty("custom", "{}")
        self.window.setProperty("layoutProfile", "workspace")
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("dockStatus", True)
        self.window.setWidth(1280)
        self.window.setHeight(695)
        self.window.setProperty("notchMode", True)
        self.layouts.covered = [self.window.property("outputName")]
        self.layouts.coveredOutputsChanged.emit()
        self.window.setProperty("mode", "calendar")
        QTest.qWait(150)
        island = self.find_item("activityIsland")
        selected = self.find_item("calendarSelectedColumn")
        grid = self.find_item("calendarMonthGrid")
        self.assertAlmostEqual(island.width(), 764, delta=8)
        self.assertLess(selected.x(), grid.x())
        self.assertTrue(275 <= selected.width() <= 310)
        self.assertGreater(grid.width(), selected.width())
        self.assertGreater(self.find_item("calendarSelectedNumber").property("font").pixelSize(), 54)
        self.assertGreater(self.find_item("notchTab-activity").width(), 34)
        self.assertLess(self.find_item("notchTab-activity").mapToScene(QPointF()).x(),
                        self.find_item("notchTab-calendar").mapToScene(QPointF()).x())
        self.capture("workspace-reference-calendar")
        self.assertFalse(self.find_item("plannerTasks").isVisible())
        self.click("calendarWorkspaceExtras")
        self.assertTrue(self.find_item("plannerTasks").isVisible())
        self.assertTrue(self.find_item("calendarSourceIcs").isVisible())
        self.click("calendarWorkspaceExtras")
        self.assertFalse(self.find_item("plannerTasks").isVisible())

        component = QQmlComponent(self.engine, QUrl.fromLocalFile(str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            dock.setProperty("availableWidth", 1256)
            dock.show()
            QTest.qWait(150)
            tray = dock.findChild(QObject, "dockTray")
            start = dock.findChild(QObject, "dockStart")
            self.assertAlmostEqual(tray.width(), 1100, delta=24)
            self.assertGreaterEqual(dock.property("trayHeight"), 60)
            self.assertLess(start.mapToItem(tray, QPointF()).x(), 45)
            if folder := os.environ.get("PRISMA_UI_CAPTURES"):
                capture = Path(folder) / "workspace-reference-dock.png"
                self.assertTrue(dock.grabWindow().save(str(capture)))
                self.assertTrue(capture.exists(), str(capture))
        finally:
            dock.close()
            dock.deleteLater()

        self.window.requestActivate()
        self.window.setProperty("mode", "calendar")
        self.window.setWidth(480)
        QTest.qWait(130)
        self.assertFalse(self.find_item("calendarMonthView").property("wide"))
        self.assertLessEqual(self.find_item("activityIsland").width(), 480)
        # At narrow sizes the reference band becomes a capsule instead of
        # overlapping icons. Every configured mode remains a route.
        capsule = self.find_item("compactNavCapsule")
        self.assertTrue(capsule.isVisible())
        self.assertIsNotNone(self.find_item("compactTabOverflow"))
        self.assertIn("calendar", capsule.property("visibleModes").toVariant())
        self.window.setWidth(320)
        QTest.qWait(130)
        capsule = self.find_item("compactNavCapsule")
        self.assertTrue(capsule.isVisible())
        self.assertIn("calendar", capsule.property("visibleModes").toVariant())
        self.assertLessEqual(self.find_item("activityIsland").width(), 320)

    def test_refract_dock_routes_media_and_glow_controls_locally(self):
        class RefractSession(SessionBoundary):
            changed = Signal()
            devices = Property("QVariantMap", lambda self: {"brightness": 70, "wifiReady": True,
                "wifiOn": True, "bluetoothReady": True, "bluetoothOn": False}, notify=changed)
        session = RefractSession()
        session.play(duration=180000, position=36000, canSeek=True, previous=True, next=True)
        self.engine.rootContext().setContextProperty("prizmaSession", session)
        self.window.setProperty("custom", '{"theme":"klasik"}')
        self.window.setProperty("layoutProfile", "refract")
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("dockStatus", True)
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            dock.show()
            QTest.qWait(180)
            screen = dock.screen().geometry()
            dock.setProperty("availableWidth", max(350, screen.width() - 24))
            QTest.qWait(150)
            if not dock.findChild(QObject, "dockSound").isVisible():
                # Tiny outputs can hide the sound reading. The dashboard
                # exposes the same controls via its own accessible header.
                trigger = dock.findChild(QObject, "dockClock")
                QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier,
                                 trigger.mapToScene(QPointF(trigger.width()/2, trigger.height()/2)).toPoint())
                QTest.qWait(200)
                dashboard = dock.findChild(QObject, "dockReadingPopover")
                self.assertEqual(dashboard.property("page"), "dashboard")
                click_controls = self.engine.evaluate("""(function visit(item) {
                    if (item.objectName === "refractDashboardControls") { item.click(); return true }
                    for (const child of item.children) if (visit(child)) return true
                    return false
                })""")
                self.assertTrue(click_controls.call([self.engine.newQObject(dashboard.property("contentItem"))]).toBool())
            else:
                trigger = dock.findChild(QObject, "dockSound")
                QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier, trigger.mapToScene(QPointF(trigger.width()/2, trigger.height()/2)).toPoint())
            QTest.qWait(200)
            popup = dock.findChild(QObject, "dockReadingPopover")
            self.assertTrue(popup.property("visible"))
            self.assertEqual(popup.property("page"), "controls")
            self.assertEqual(self.window.property("mode"), "")
            self.assertTrue(popup.property("refractGeometry"))
            body = popup.property("contentItem")
            check = self.engine.evaluate("""(function(root) {
                function find(item, name) {
                    if (item.objectName === name) return item
                    for (const child of item.children) { const found = find(child, name); if (found) return found }
                    return null
                }
                const volume = find(root, "volumeSlider"), brightness = find(root, "brightnessSlider")
                const last = find(root, "systemSettingsControl"), scroll = find(root, "dockReadingScroll")
                if (!volume || !brightness || !last || !scroll) return null
                const scene = last.mapToItem(scroll.contentItem.contentItem, 0, 0)
                const inner = find(root, "cloneControlsScroll")
                const result = { dial: volume.dialStyle && brightness.dialStyle, innerVisible: !!inner && inner.visible, end: scene.y + last.height,
                    contentHeight: scroll.contentHeight, availableHeight: scroll.availableHeight }
                scroll.contentItem.contentY = Math.max(0, scroll.contentHeight - scroll.availableHeight)
                result.scrollY = scroll.contentItem.contentY
                return result
            })""").call([self.engine.newQObject(body)]).toVariant()
            self.assertTrue(check["dial"])
            self.assertFalse(check["innerVisible"], "dock popup owns the single scrolling viewport")
            self.assertGreaterEqual(check["contentHeight"] + 1, check["end"], "the last quick action fits in scrollable content")
            if check["contentHeight"] > check["availableHeight"] + 1:
                self.assertGreater(check["scrollY"], 0, "short screens can scroll to all actions")
            self.assertLessEqual(popup.property("height"), screen.height())
            self.assertLessEqual(popup.property("width"), screen.width())
            # Capture initial view, not the bottom scrolled state.
            self.engine.evaluate("""(function reset(item) {
                if (item.objectName === "dockReadingScroll") { item.contentItem.contentY = 0; return true }
                for (const child of item.children) if (reset(child)) return true
                return false
            })""").call([self.engine.newQObject(body)])
            QTest.qWait(100)
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                body.window().grabWindow().save(f"{folder}/refract-dock-controls-{screen.width()}x{screen.height()}.png")
            popup.close()
            QTest.qWait(140)
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                dock.grabWindow().save(f"{folder}/refract-dock-{screen.width()}x{screen.height()}.png")
            self.assertTrue(dock.property("refractStatus"))
            if dock.findChild(QObject, "dockSound").isVisible():
                span_width = self.engine.evaluate("""(function visit(item) {
                    if (item.objectName === "dockRefractStatusSurface" && item.visible) return item.width
                    for (const child of item.children) { const found = visit(child); if (found > 0) return found }
                    return 0
                })""").call([self.engine.newQObject(dock.contentItem())]).toNumber()
                self.assertGreater(span_width, dock.findChild(QObject, "dockSound").width())
            # Real cover and song actions remain distinct when both fit.
            cover = dock.findChild(QObject, "dockMusic")
            if cover.isVisible():
                QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier, cover.mapToScene(QPointF(cover.width()/2, cover.height()/2)).toPoint())
                self.assertEqual(session.media_requests[-1], "PlayPause")
            song = dock.findChild(QObject, "dockSong")
            if song.isVisible():
                QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier, song.mapToScene(QPointF(song.width()/2, song.height()/2)).toPoint())
                QTest.qWait(180)
                self.assertTrue(popup.property("visible"))
                self.assertEqual(popup.property("page"), "activity")
                self.assertEqual(self.window.property("mode"), "")
        finally:
            dock.close()
            dock.deleteLater()

    def test_smooth_start_backdrop_follows_theme_and_workspace_remains_transparent(self):
        self.window.setProperty("reducedMotion", True)
        privacy = ScreenPrivacyBoundary()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            dock.show()
            QTest.qWait(150)
            for theme, expected in (("klasik", "#000000"), ("inci", "#f2f1fb")):
                self.window.setProperty("custom", json.dumps({"theme": theme}))
                for profile in ("smooth", "workspace"):
                    self.assertTrue(self.window.selectLayout(profile))
                    QTest.qWait(160)
                    anchor = dock.findChild(QObject, "dockStart")
                    popup = dock.findChild(QObject, "dockWorkspaceStart")
                    QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier,
                        anchor.mapToScene(QPointF(anchor.width()/2, anchor.height()/2)).toPoint())
                    QTest.qWait(160)
                    self.assertTrue(popup.property("visible"), (theme, profile))
                    backdrop = popup.property("background")
                    self.assertTrue(backdrop.isVisible())
                    color = backdrop.property("color")
                    self.assertIsInstance(color, QColor, "Start needs an explicit material backdrop")
                    if profile == "smooth":
                        # Popup.Window has no independent backdrop blur.
                        # Keep the selected theme readable over any window.
                        self.assertEqual(color.alpha(), 255)
                        self.assertEqual(color.name(), expected)
                    else:
                        self.assertEqual(color.alpha(), 0, "Workspace keeps its separate floating cards")
                    self.assertGreaterEqual(backdrop.metaObject().indexOfMethod("popupPlace()"), 0)
                    popup.close()
                    QTest.qWait(150)
        finally:
            dock.close(); dock.deleteLater()

    def test_reference_start_supplies_surface_local_anchor_for_both_edges(self):
        self.window.setProperty("custom", "{}")
        self.window.setProperty("reducedMotion", True)
        privacy = ScreenPrivacyBoundary()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            dock.show()
            QTest.qWait(120)
            for profile in ("workspace", "smooth"):
                self.assertTrue(self.window.selectLayout(profile))
                for top in (False, True):
                    self.window.customize("dockTop", top)
                    QTest.qWait(180)
                    anchor = dock.findChild(QObject, "dockStart")
                    popup = dock.findChild(QObject, "dockWorkspaceStart")
                    QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier,
                        anchor.mapToScene(QPointF(anchor.width()/2, anchor.height()/2)).toPoint())
                    QTest.qWait(150)
                    self.assertTrue(popup.property("visible"), (profile, top))
                    # PopupPlacement in src/main.cpp consumes this exact
                    # QML background method, not Popup.x/y themselves.
                    background = popup.property("background")
                    self.assertGreaterEqual(background.metaObject().indexOfMethod("popupPlace()"), 0,
                                            f"{profile} Start must supply a native surface-local anchor")
                    point = background.popupPlace()
                    offset = popup.property("anchorOffset")
                    expected = anchor.mapToScene(offset)
                    self.assertAlmostEqual(point.x(), expected.x(), delta=1)
                    self.assertAlmostEqual(point.y(), expected.y(), delta=1)
                    start_top = anchor.mapToScene(QPointF()).y()
                    if top:
                        self.assertGreaterEqual(point.y(), start_top + anchor.height())
                    else:
                        self.assertLessEqual(point.y() + popup.property("height"), start_top)
                    popup.close()
                    QTest.qWait(150)
        finally:
            dock.close(); dock.deleteLater()

    def test_workspace_dock_start_opens_local_launcher_and_revokes_private_search(self):
        privacy, files = ScreenPrivacyBoundary(), FilesBoundary()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.engine.rootContext().setContextProperty("prizmaFiles", files)
        original = self.window.property("layoutProfile")
        self.window.setProperty("layoutProfile", "workspace")
        self.window.setProperty("reducedMotion", True)
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            dock.setProperty("availableWidth", 1540)
            dock.show()
            QTest.qWait(150)
            popup = dock.findChild(QObject, "dockWorkspaceStart")
            quick = dock.findChild(QObject, "dockQuickPopup")
            def click_start():
                item = dock.findChild(QObject, "dockStart")
                QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier, item.mapToScene(QPointF(item.width()/2, item.height()/2)).toPoint())
                QTest.qWait(170)
            def within(name):
                def find(parent):
                    if parent.objectName() == name: return parent
                    for child in parent.childItems():
                        result = find(child)
                        if result is not None: return result
                    return None
                return find(popup.property("contentItem"))
            def click_inside(name):
                item = within(name)
                self.assertIsNotNone(item, name)
                QTest.mouseClick(item.window(), Qt.LeftButton, Qt.NoModifier, item.mapToScene(QPointF(item.width()/2, item.height()/2)).toPoint())
                QTest.qWait(160)
            click_start()
            self.assertTrue(popup.property("visible"))
            self.assertFalse(quick.property("visible"))
            self.assertEqual(self.window.property("mode"), "")
            self.assertLess(popup.property("anchorOffset").y(), 0)
            self.assertTrue(within("launcherWorkspaceHeader").isVisible())
            query = within("commandQuery")
            self.assertTrue(query.hasActiveFocus())
            self.assertEqual(query.parentItem().objectName(), "workspaceFooterSearch")
            pinned = within("launcherPinnedShelf")
            recent = within("launcherRecentShelf")
            self.assertGreater(query.mapToScene(QPointF()).y(), pinned.mapToScene(QPointF()).y())
            self.assertGreaterEqual(pinned.height(), 280, "workspace shelves retain the reference area even with sparse user pins")
            self.assertAlmostEqual(pinned.height(), recent.height(), delta=2)
            self.assertAlmostEqual(popup.property("width"), 726, delta=1)
            if screenshot := os.environ.get("PRISMA_DOCK_WORKSPACE_TEST_SCREENSHOT"):
                self.assertTrue(popup.property("contentItem").window().grabWindow().save(screenshot))
            click_inside("launcherPinnedApp")
            self.assertEqual(self.desktop.launched, ["browser.desktop"])
            self.assertFalse(popup.property("visible"))
            click_start()
            self.assertTrue(popup.property("visible"))
            query = within("commandQuery")
            for letter in "konsole": QTest.keyClick(query.window(), letter)
            self.assertEqual(query.property("text"), "konsole")
            QTest.keyClick(query.window(), Qt.Key_Return)
            QTest.qWait(160)
            self.assertEqual(self.desktop.launched, ["browser.desktop","terminal.desktop"])
            self.assertFalse(popup.property("visible"))
            self.assertEqual(self.window.property("mode"), "")
            click_start()
            query = within("commandQuery")
            query.setProperty("text", "file private")
            QTest.qWait(70)
            self.assertIn("private", files.asked)
            privacy.private = True; privacy.changed.emit()
            QTest.qWait(120)
            self.assertFalse(popup.property("visible"))
            self.assertEqual(files.asked[-1], "")
            privacy.private = False; privacy.changed.emit()
            QTest.qWait(120)
            self.assertFalse(popup.property("visible"))
            click_start()
            self.assertEqual(within("commandQuery").property("text"), "")
            QTest.keyClick(within("commandQuery").window(), Qt.Key_Escape)
            QTest.qWait(130)
            self.assertFalse(popup.property("visible"))
            self.window.customize("dockTop", True)
            QTest.qWait(130)
            click_start()
            self.assertTrue(popup.property("visible"))
            self.assertGreater(popup.property("anchorOffset").y(), 0)
            self.window.setProperty("mode", "search")
            QTest.qWait(150)
            self.assertFalse(popup.property("visible"))
            self.assertTrue(self.window.property("notchLauncherMounted"))
            click_start()
            QTest.qWait(200)
            self.assertTrue(popup.property("visible"))
            self.assertFalse(self.window.property("notchLauncherMounted"))
        finally:
            dock.close()
            dock.deleteLater()
            self.window.setProperty("layoutProfile", original)

    def test_smooth_reference_home_and_start_use_real_components(self):
        class Library(QObject):
            recentFiles = Property("QVariantList", lambda self: [{"path":"/fixture/report.pdf", "name":"Report.pdf", "detail":"Documents", "icon":"application-pdf"}], constant=True)
            sites = Property("QVariantList", lambda self: [], constant=True)
            @Slot()
            def refreshRecentFiles(self): pass
        privacy, files, clips, planner, library = ScreenPrivacyBoundary(), FilesBoundary(), ClipsBoundary(), PlannerBoundary(), Library()
        for name, source in (("notchTools", privacy), ("prizmaFiles", files), ("prizmaClips", clips),
                             ("prizmaPlanner", planner), ("prizmaWorkspaceLibrary", library)):
            self.engine.rootContext().setContextProperty(name, source)
        self.window.setProperty("custom", '{}')
        self.window.setProperty("language", "en")
        self.window.setProperty("layoutProfile", "smooth")
        self.window.setProperty("reducedMotion", True)
        self.session.play(duration=180000, position=45000, previous=True, next=True)
        planner.plan(90, "Fixture review")
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            dock.setProperty("availableWidth", 1840)
            dock.show()
            QTest.qWait(160)
            def click(item):
                self.assertTrue(item.isVisible() and item.isEnabled())
                QTest.mouseClick(item.window(), Qt.LeftButton, Qt.NoModifier,
                    item.mapToScene(QPointF(item.width()/2, item.height()/2)).toPoint())
                QTest.qWait(180)
            def within(popup, name):
                # QML delegates remain in QML to avoid transient PySide wrappers.
                visitor = self.engine.evaluate("""(function visit(item, name) {
                    if (item.objectName === name && item.visible) {
                        const p = item.mapToItem(null, item.width/2, item.height/2)
                        return {x:p.x, y:p.y, top:item.y, width:item.width, height:item.height,
                                text:String(item.text ?? ""), count:item.count ?? -1, modelLength:item.model?.length ?? -1,
                                activeFocus:item.activeFocus, enabled:item.enabled}
                    }
                    for (const child of item.children) { const found = visit(child, name); if (found) return found }
                    return null
                })""")
                match = visitor.call([self.engine.newQObject(popup.property("contentItem")), name]).toVariant()
                self.assertIsNotNone(match, name)
                return match
            def click_inside(popup, name):
                item = within(popup, name)
                self.assertTrue(item["enabled"], name)
                QTest.mouseClick(popup.property("contentItem").window(), Qt.LeftButton, Qt.NoModifier,
                                 QPoint(round(item["x"]), round(item["y"])))
                QTest.qWait(160)
            click(dock.findChild(QObject, "dockClock"))
            popup = dock.findChild(QObject, "dockReadingPopover")
            self.assertTrue(popup.property("visible"))
            self.assertEqual(popup.property("page"), "dashboard")
            self.assertEqual(self.window.property("mode"), "")
            self.assertAlmostEqual(popup.property("width"), 455, delta=1)
            self.assertGreater(popup.property("height"), 550)
            within(popup, "homeDashboard")
            media, timer, sections = within(popup, "homeMediaCard"), within(popup, "homeTimerStrip"), within(popup, "homeSectionStrip")
            self.assertGreaterEqual(media["height"], 110)
            self.assertLess(media["top"], timer["top"])
            self.assertLess(timer["top"], sections["top"])
            self.assertEqual(within(popup,"homeSections")["modelLength"], 3)
            self.assertEqual(within(popup, "homeWeekHeader-0")["text"], "Mon")
            within(popup, "homeEntry")
            click_inside(popup, "homeSection0")
            self.assertIn("refresh", clips.calls)
            self.assertEqual(within(popup, "homeItems")["count"], 3)
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                self.assertTrue(popup.property("contentItem").window().grabWindow().save(f"{folder}/smooth-reference-home.png"))
            click_inside(popup, "homeTimer5")
            self.assertTrue(self.window.property("timerRunning"))
            self.window.toggleTimer()
            click_inside(popup, "dockReadingTab-calendar")
            self.assertEqual(popup.property("page"), "calendar")
            self.assertIn("forget", clips.calls)
            privacy.private = True; privacy.changed.emit(); QTest.qWait(160)
            self.assertFalse(popup.property("visible"))
            privacy.private = False; privacy.changed.emit(); QTest.qWait(110)
            self.assertFalse(popup.property("visible"))

            click(dock.findChild(QObject, "dockStart"))
            start = dock.findChild(QObject, "dockWorkspaceStart")
            self.assertTrue(start.property("visible"))
            self.assertEqual(self.window.property("mode"), "")
            self.assertAlmostEqual(start.property("width"), 638, delta=1)
            self.assertGreater(start.property("height"), 540)
            query = within(start, "commandQuery")
            self.assertTrue(query["activeFocus"])
            within(start, "launcherPinnedApp")
            within(start, "launcherRecentFile")
            within(start, "launcherGridApp")
            within(start, "launcherSmoothSettings")
            self.assertGreaterEqual(query["height"], 46)
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                self.assertTrue(start.property("contentItem").window().grabWindow().save(f"{folder}/smooth-reference-start.png"))
            for letter in "konsole": QTest.keyClick(start.property("contentItem").window(), letter)
            self.assertEqual(within(start,"commandQuery")["text"], "konsole")
            QTest.keyClick(start.property("contentItem").window(), Qt.Key_Return)
            QTest.qWait(160)
            self.assertEqual(self.desktop.launched, ["terminal.desktop"])
            self.assertFalse(start.property("visible"))
            click(dock.findChild(QObject, "dockStart"))
            self.assertTrue(start.property("visible"))
            self.window.selectLayout("workspace")
            QTest.qWait(160)
            self.assertFalse(start.property("visible"))
        finally:
            dock.close(); dock.deleteLater()

    def test_smooth_reference_structured_dock_and_controls(self):
        class SmoothSession(SessionBoundary):
            deviceChanged = Signal()
            profile = "balanced"
            devices = Property("QVariantMap", lambda self: {"brightness": 45,
                "wifiReady": True, "wifiOn": True, "bluetoothReady": True, "bluetoothOn": False,
                "powerProfile": self.profile, "powerProfiles": ["power-saver", "balanced", "performance"]}, notify=deviceChanged)
            def __init__(self):
                super().__init__()
                self.power_requests = []
                self.device_requests = []
            @Slot(str)
            def setPowerProfile(self, value):
                self.power_requests.append(value)
                self.profile = value
                self.deviceChanged.emit()
            @Slot(str)
            def toggleDevice(self, name):
                self.device_requests.append(name)
        session = SmoothSession()
        self.engine.rootContext().setContextProperty("prizmaSession", session)
        self.window.setProperty("custom", '{}')
        self.window.setProperty("layoutProfile", "smooth")
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("dockStatus", True)
        added = self.window.property("dockAddedParts")
        self.window.setDockPart("load", True)
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            dock.setProperty("availableWidth", 1840)
            dock.show()
            QTest.qWait(180)
            apps = dock.findChild(QObject, "dockAppsSurface")
            clock = dock.findChild(QObject, "dockClock")
            memory = dock.findChild(QObject, "dockMemory")
            load = dock.findChild(QObject, "dockLoad")
            start = dock.findChild(QObject, "dockStart")
            def center(item):
                return item.mapToScene(QPointF(item.width()/2, item.height()/2))
            self.assertTrue(dock.property("customGroups"), "reference groups precede apps")
            self.assertTrue(clock.property("inlineDate"))
            self.assertTrue(memory.isVisible() and load.isVisible())
            ring = dock.findChild(QObject, "smoothMemoryRing")
            self.assertTrue(ring.isVisible())
            self.assertAlmostEqual(ring.property("share"), 0.51)
            self.assertAlmostEqual(apps.property("radius"), apps.height()/2, delta=1)
            self.assertLess(center(load).x(), center(memory).x())
            self.assertLess(center(memory).x(), center(clock).x())
            self.assertLess(center(clock).x(), center(start).x())
            self.assertGreaterEqual(apps.x(), dock.property("leftTail"))
            self.assertLessEqual(clock.width(), 160)
            self.assertGreaterEqual(center(memory).x() - memory.width()/2 - (center(load).x() + load.width()/2), 4)
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                self.assertTrue(dock.grabWindow().save(f"{folder}/smooth-reference-dock.png"))
            dock.setProperty("availableWidth", 400)
            QTest.qWait(120)
            self.assertTrue(start.isVisible())
            self.assertGreaterEqual(center(start).x() - start.width()/2, 0)
            self.assertLessEqual(center(start).x() + start.width()/2, dock.width())
            dock.setProperty("availableWidth", 1840)
            QTest.qWait(100)
            sound = dock.findChild(QObject, "dockSound")
            QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier, center(sound).toPoint())
            QTest.qWait(160)
            popup = dock.findChild(QObject, "dockReadingPopover")
            self.assertTrue(popup.property("visible"))
            self.assertEqual(popup.property("page"), "controls")
            self.assertEqual(self.window.property("mode"), "")
            self.assertIs(popup.property("anchorItem"), sound)
            def within(name):
                def find(parent):
                    if parent.objectName() == name and parent.isVisible(): return parent
                    for child in parent.childItems():
                        match = find(child)
                        if match is not None: return match
                    return None
                item = find(popup.property("contentItem"))
                self.assertIsNotNone(item, name)
                return item
            wifi, bt = within("wifiToggle"), within("bluetoothToggle")
            soundTile, power = within("smoothSoundTile"), within("smoothPowerTile")
            bright, volume = within("brightnessSlider"), within("volumeSlider")
            mute = within("muteButton")
            self.assertAlmostEqual(center(wifi).y(), center(bt).y(), delta=1)
            self.assertAlmostEqual(center(soundTile).y(), center(power).y(), delta=1)
            self.assertLess(center(wifi).y(), center(soundTile).y())
            self.assertLess(center(power).y(), center(bright).y())
            self.assertLess(center(bright).y(), center(volume).y())
            self.assertLess(center(volume).y(), center(mute).y())
            self.assertGreater(volume.width(), 4 * volume.height())
            self.assertEqual(volume.property("fillTone"), self.window.property("accent"))
            self.assertNotEqual(wifi.property("background").property("color"), bt.property("background").property("color"))
            self.assertLessEqual(popup.property("width"), 420)
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                self.assertTrue(popup.property("contentItem").window().grabWindow().save(f"{folder}/smooth-reference-controls.png"))
            def click(item):
                QTest.mouseClick(item.window(), Qt.LeftButton, Qt.NoModifier, center(item).toPoint())
                QTest.qWait(80)
            click(wifi)
            self.assertEqual(session.device_requests, ["wifi"])
            click(power)
            click(within("powerProfile-performance"))
            self.assertEqual(session.power_requests, ["performance"])
            self.assertEqual(session.mute_requests, 0)
            QTest.keyClick(popup.property("contentItem").window(), Qt.Key_Escape)
            QTest.qWait(120)
            self.assertFalse(popup.property("visible"))
            QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier, center(sound).toPoint())
            QTest.qWait(160)
            self.assertTrue(popup.property("visible"))
            self.window.selectLayout("default")
            QTest.qWait(120)
            self.assertFalse(popup.property("visible"), "changing the structural layout must close old dock popup geometry")
            self.window.selectLayout("smooth")
            self.window.customize("dockReadingSide", "right")
            QTest.qWait(120)
            self.assertFalse(dock.property("customGroups"), "explicit whole-side placement suppresses preset group order")
            self.assertGreater(center(clock).x(), center(start).x())
        finally:
            dock.close(); dock.deleteLater()
            self.window.setProperty("dockAddedParts", added)

    def test_dock_readings_open_local_panels_and_keep_notch_closed(self):
        studio = StudioBoundary()
        self.engine.rootContext().setContextProperty("prizmaDeviceStudio", studio)
        privacy = ScreenPrivacyBoundary()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            self.window.setProperty("reducedMotion", True)
            dock.setProperty("availableWidth", 1560)
            dock.show()
            QTest.qWait(150)

            def dock_click(name):
                item = dock.findChild(QObject, name)
                self.assertIsNotNone(item, name)
                self.assertTrue(item.isVisible(), name)
                QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier,
                                 item.mapToScene(QPointF(item.width()/2, item.height()/2)).toPoint())
                QTest.qWait(100)

            def open_page(trigger, page):
                dock_click(trigger)
                popup = dock.findChild(QObject, "dockReadingPopover")
                self.assertIsNotNone(popup, "dock reading must open a separate popup, not the notch")
                self.assertTrue(popup.property("visible"))
                self.assertEqual(popup.property("page"), page)
                self.assertEqual(self.window.property("mode"), "")
                target = dock.findChild(QObject, trigger)
                self.assertIs(popup.property("anchorItem"), target)
                offset = popup.property("anchorOffset")
                if dock.property("atTop"):
                    self.assertGreater(offset.y(), 0, "top dock opens downward")
                else:
                    self.assertLess(offset.y(), 0, "bottom dock opens upward")
                if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                    popup.property("contentItem").window().grabWindow().save(f"{folder}/dock-reading-{page}.png")
                return popup

            def within(popup, name):
                def find(parent):
                    if parent.objectName() == name:
                        return parent
                    for child in parent.childItems():
                        result = find(child)
                        if result is not None:
                            return result
                    return None
                return find(popup.property("contentItem"))

            def click_in(popup, name):
                item = within(popup, name)
                self.assertIsNotNone(item, name)
                self.assertTrue(item.isVisible(), name)
                QTest.mouseClick(item.window(), Qt.LeftButton, Qt.NoModifier,
                                 item.mapToScene(QPointF(item.width()/2, item.height()/2)).toPoint())
                QTest.qWait(100)

            def dismiss(popup):
                QTest.keyClick(popup.property("contentItem").window(), Qt.Key_Escape)
                QTest.qWait(120)
                self.assertFalse(popup.property("visible"), "Escape closes a dock-local popup")

            clock = open_page("dockClock", "calendar")
            self.assertTrue(within(clock, "calendarMonthView").property("wide"))
            self.assertIsNotNone(within(clock, "calendarSelectedNumber"))
            click_in(clock, "dockReadingTab-focus")
            self.assertEqual(clock.property("page"), "focus")
            self.assertIsNotNone(within(clock, "countdownMode"))
            click_in(clock, "dockReadingTab-calendar")
            self.assertEqual(clock.property("page"), "calendar")
            privacy.presenting = True
            privacy.changed.emit()
            QTest.qWait(120)
            self.assertFalse(clock.property("visible"), "presentation must revoke the calendar view")
            privacy.presenting = False
            privacy.changed.emit()
            QTest.qWait(100)
            self.assertFalse(clock.property("visible"), "leaving presentation cannot reopen a stale popup")

            mixer = open_page("dockSound", "mixer")
            click_in(mixer, "dockReadingTab-controls")
            self.assertEqual(mixer.property("page"), "controls")
            self.assertIsNotNone(within(mixer, "muteButton"))
            click_in(mixer, "openMixer")
            self.assertEqual(mixer.property("page"), "mixer")
            self.assertEqual(self.window.property("mode"), "")
            dismiss(mixer)

            battery = open_page("dockBattery", "battery")
            dismiss(battery)

            media = open_page("dockSong", "activity")
            self.assertIsNotNone(within(media, "mediaToggle"))
            count = len(self.session.media_requests)
            click_in(media, "mediaToggle")
            self.assertEqual(self.session.media_requests[count:], ["PlayPause"])
            # Removing its triggering widget must not strand an orphan popup.
            self.window.setDockPart("music", False)
            QTest.qWait(120)
            self.assertFalse(media.property("visible"))
            self.window.setDockPart("music", True)
            self.window.customize("dockTop",True)
            QTest.qWait(150)
            dock_click("dockClock")
            self.assertTrue(clock.property("visible"))
            self.assertGreater(clock.property("anchorOffset").y(), 0)
            dismiss(clock)
            self.window.customize("dockTop",False)
            QTest.qWait(150)
            dock_click("dockStart")
            quick = dock.findChild(QObject, "dockQuickPopup")
            self.assertTrue(quick.property("visible"))
            # The complex QuickCard can contain regenerated private Qt
            # delegates; find its button in QML rather than wrapping them.
            quick_click = self.engine.evaluate("""(function find(item) {
                if (item.objectName === "quickOutput") { item.click(); return true }
                for (const child of item.children) if (find(child)) return true
                return false
            })""")
            self.assertTrue(quick_click.call([self.engine.newQObject(quick.property("contentItem"))]).toBool())
            QTest.qWait(150)
            self.assertFalse(quick.property("visible"))
            self.assertTrue(mixer.property("visible"))
            self.assertEqual(mixer.property("page"), "mixer")
            self.assertEqual(mixer.property("anchorItem").objectName(), "dockStart")
            self.assertEqual(self.window.property("mode"), "")
            click_in(mixer, "dockReadingClose")
            self.assertFalse(mixer.property("visible"))
        finally:
            self.window.setDockPart("music", True)
            dock.close()
            dock.deleteLater()

    def test_dock_icons_grow_under_the_pointer_and_status_can_be_hidden(self):
        limits = LimitsBoundary()
        self.engine.rootContext().setContextProperty("prizmaLimits", limits)
        self.window.setProperty("dockMagnify", True)
        self.window.setProperty("dockStatus", True)
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())

        def item(name):
            def walk(parent):
                for child in parent.childItems():
                    yield child
                    yield from walk(child)
            return next(child for child in walk(dock.contentItem()) if child.objectName() == name)

        def center(target):
            return target.mapToScene(QPointF(target.width() / 2, target.height() / 2)).toPoint()
        try:
            dock.show()
            QTest.qWait(160)
            area = dock.property("inputArea")
            self.assertGreater(area.y(), 0, "the glow above the tray lets clicks through")
            self.assertEqual(area.bottom(), dock.height())
            first, last = item("dockEntry-browser.desktop"), item("dockEntry-terminal")
            self.assertEqual(first.property("magnify"), 1)
            place = center(first)
            QTest.mouseMove(dock, place - QPoint(3, 0))
            QTest.mouseMove(dock, place)
            QTest.qWait(250)
            self.assertAlmostEqual(first.property("magnify"), 1.3, delta=0.02)
            self.assertEqual(last.property("magnify"), 1)
            self.assertEqual(center(first), place, "growing never moves the target")
            QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier, center(item("dockMusic")))
            self.assertEqual(self.session.media_requests, ["PlayPause"])
            QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier, center(item("dockClock")))
            reading = dock.findChild(QObject, "dockReadingPopover")
            self.assertTrue(reading.property("visible"))
            self.assertEqual(reading.property("page"), "calendar")
            self.assertEqual(self.window.property("mode"), "")
            reading.close()
            QTest.qWait(180)
            self.window.setProperty("mode", "")
            dock.setProperty("availableWidth", 1560)
            limits.rows = [{"source": "Codex", "unavailable": False, "windows": [
                {"minutes": 300, "used": 42, "resetsAt": 0, "label": ""}, {"minutes": 10080, "used": 96, "resetsAt": 0, "label": ""}]}]
            limits.limitsChanged.emit()
            QTest.qWait(200)
            self.assertEqual(item("dockPlanLeft").property("text"), "4% kaldı", "what is left, not what is used")
            for name in ("dockLimits", "dockSound", "dockBattery", "dockSong", "dockClock"):
                self.assertTrue(item(name).isVisible(), name)
            tray = item("dockTray")
            edge = item("dockClock")
            self.assertLess(edge.mapToScene(QPointF(edge.width(), 0)).x(), tray.x() + tray.width())
            QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier, center(item("dockBattery")))
            reading = dock.findChild(QObject, "dockReadingPopover")
            self.assertTrue(reading.property("visible"))
            self.assertEqual(reading.property("page"), "battery")
            self.assertEqual(self.window.property("mode"), "")
            reading.close()
            QTest.qWait(180)
            QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier, center(item("dockSound")))
            reading = dock.findChild(QObject, "dockReadingPopover")
            self.assertTrue(reading.property("visible"))
            self.assertEqual(reading.property("page"), "mixer")
            self.assertEqual(self.window.property("mode"), "")
            reading.close()
            QTest.qWait(180)
            tall = dock.property("trayExtent")
            self.window.setProperty("dockSize", 70)
            QTest.qWait(100)
            self.assertLess(dock.property("trayExtent"), tall * 0.8)
            self.assertEqual(dock.property("inputArea").bottom(), dock.height())
            self.window.setProperty("dockHiddenParts", "limits,clock")
            QTest.qWait(60)
            self.assertFalse(item("dockLimits").isVisible() or item("dockClock").isVisible())
            self.window.setProperty("dockHiddenParts", "")
            self.window.setProperty("dockSize", 100)
            dock.setProperty("availableWidth", 420)
            QTest.qWait(100)
            self.assertFalse(item("dockSound").isVisible(), "icons come before readings")
            dock.setProperty("availableWidth", 1560)
            QTest.qWait(100)
            wide = dock.width()
            self.window.setProperty("dockStatus", False)
            self.window.setProperty("dockMagnify", False)
            QTest.qWait(200)
            self.assertLess(dock.width(), wide)
            self.assertFalse(item("dockStatus").isVisible())
            self.assertEqual(item("dockEntry-browser.desktop").property("magnify"), 1)
        finally:
            self.window.setProperty("dockStatus", True)
            self.window.setProperty("dockMagnify", True)
            dock.close()
            dock.deleteLater()

    def test_optional_disk_reading_uses_aggregate_metrics_and_opens_system(self):
        class ScanTrap(QObject):
            calls = 0
            @Slot()
            def look(self):
                self.calls += 1
        class Privacy(QObject):
            changed = Signal()
            presenting = False
            presentationMode = Property(bool, lambda self: self.presenting, notify=changed)
        trap = ScanTrap()
        tools = Privacy()
        self.engine.rootContext().setContextProperty("prizmaDisk", trap)
        self.engine.rootContext().setContextProperty("notchTools", tools)
        self.window.setProperty("dockStatus", True)
        self.window.setProperty("reducedMotion", True)
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        original = self.session.readings.copy()
        try:
            dock.show()
            dock.setProperty("availableWidth", 1560)
            self.session.readings.update(diskTotal=500 * 1024**3, diskFree=125 * 1024**3)
            self.session.metricsChanged.emit()
            QTest.qWait(140)
            button = dock.findChild(QObject, "dockDiskSpace")
            value = dock.findChild(QObject, "dockDiskFreeValue")
            self.assertFalse(button.isVisible(), "opt-in")
            self.window.setDockPart("diskSpace", True)
            QTest.qWait(120)
            self.assertTrue(button.isVisible())
            self.assertIn("125", value.property("text"))
            QMetaObject.invokeMethod(button, "click")
            QTest.qWait(350)
            self.assertEqual(self.window.property("mode"), "system")
            self.assertEqual(self.window.property("systemPart"), "disk")
            self.assertIn("125", self.find_item("systemHomeFree").property("value"))
            self.assertEqual(trap.calls, 0, "no directory inventory or scans")
            self.window.setProperty("mode", "")
            dock.setProperty("availableWidth", 500)
            QTest.qWait(120)
            self.assertFalse(button.isVisible())
            dock.setProperty("availableWidth", 1560)
            for invalid in (-1, self.session.readings["diskTotal"] + 1, None):
                self.session.readings["diskFree"] = invalid
                self.session.metricsChanged.emit()
                QTest.qWait(100)
                self.assertFalse(button.isVisible())
                self.assertEqual(value.property("text"), "", "unknown is not zero")
            self.session.readings["diskFree"] = 0
            self.session.metricsChanged.emit()
            QTest.qWait(120)
            self.assertTrue(button.isVisible(), "a measured full disk is still shown")
            self.assertIn("0", value.property("text"))
            tools.presenting = True
            tools.changed.emit()
            QTest.qWait(120)
            self.assertFalse(button.isVisible())
            self.assertEqual(value.property("text"), "")
        finally:
            self.window.setDockPart("diskSpace", False)
            self.session.readings = original
            self.session.metricsChanged.emit()
            dock.close()
            dock.deleteLater()

    def test_optional_screen_time_uses_local_day_only_and_respects_privacy(self):
        class ScreenDay(DayBoundary):
            availabilityChanged = Signal()
            ready = True
            available = Property(bool, lambda self: self.ready, notify=availabilityChanged)
        class Privacy(QObject):
            changed = Signal()
            presenting = False
            presentationMode = Property(bool, lambda self: self.presenting, notify=changed)
        day = ScreenDay([{"app": "fixture", "project": "", "name": "", "seconds": 7500}])
        tools = Privacy()
        self.engine.rootContext().setContextProperty("prizmaDay", day)
        self.engine.rootContext().setContextProperty("notchTools", tools)
        self.window.setProperty("dockStatus", True)
        self.window.setProperty("reducedMotion", True)
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            dock.show()
            dock.setProperty("availableWidth", 1560)
            QTest.qWait(120)
            button = dock.findChild(QObject, "dockScreenTime")
            value = dock.findChild(QObject, "dockScreenTimeValue")
            self.assertFalse(button.isVisible(), "opt-in")
            self.window.setDockPart("screenTime", True)
            QTest.qWait(100)
            self.assertTrue(button.isVisible())
            self.assertEqual(value.property("text"), "2 sa 5 dk")
            day.rows[0]["seconds"] = 7560
            day.changed.emit()
            QTest.qWait(100)
            self.assertEqual(value.property("text"), "2 sa 6 dk")
            QMetaObject.invokeMethod(button, "click")
            self.assertEqual(self.window.property("mode"), "day")
            self.window.setProperty("mode", "")
            dock.setProperty("availableWidth", 500)
            QTest.qWait(100)
            self.assertFalse(button.isVisible())
            dock.setProperty("availableWidth", 1560)
            QTest.qWait(100)
            day.enabled = False
            QTest.qWait(100)
            self.assertFalse(button.isVisible())
            self.assertEqual(value.property("text"), "")
            day.enabled = True
            tools.presenting = True
            tools.changed.emit()
            QTest.qWait(100)
            self.assertFalse(button.isVisible())
            self.assertEqual(value.property("text"), "")
            tools.presenting = False
            tools.changed.emit()
            QTest.qWait(100)
            day.ready = False
            day.availabilityChanged.emit()
            QTest.qWait(100)
            self.assertFalse(button.isVisible())
        finally:
            self.window.setDockPart("screenTime", False)
            dock.close()
            dock.deleteLater()

    def test_today_screen_time_reuses_dock_opt_in_and_day_aggregate(self):
        class ScreenDay(DayBoundary):
            availabilityChanged = Signal()
            available = Property(bool, lambda self: True, constant=True)
            date = QDateTime.currentDateTime().date().toString(Qt.ISODate)
            week_reads = 0
            def read_week(self):
                self.week_reads += 1
                return [{"date":self.date,"seconds":self.seconds}]
            week = Property("QVariantList", read_week, notify=DayBoundary.changed)
            refresh_calls = 0
            @Slot()
            def refresh(self):
                self.refresh_calls += 1
        class BoardPrivacy(QObject):
            changed = Signal()
            private = False
            presenting = False
            clipboardPrivate = Property(bool, lambda self:self.private, notify=changed)
            presentationMode = Property(bool, lambda self:self.presenting, notify=changed)
        day, tools = self.keep = (ScreenDay([{"app":"fixture","project":"","name":"","seconds":0}]), BoardPrivacy())
        self.engine.rootContext().setContextProperty("prizmaDay", day)
        self.engine.rootContext().setContextProperty("notchTools", tools)
        keys = ("organizerTodaySide", "organizerTodayCards", "organizerTodayDensity", "dockAddedParts", "dockHiddenParts")
        previous = {key:self.window.property(key) for key in keys}
        try:
            self.window.setProperty("organizerTodaySide","right")
            self.window.setProperty("organizerTodayCards","[]")
            self.window.setProperty("organizerTodayDensity","compact")
            self.window.setDockPart("screenTime", False)
            self.assertTrue(self.window.openOrganizerBoard())
            board = self.window.findChild(QObject,"desktopOrganizerBoard")
            board.setWidth(760)
            QTest.qWait(120)
            value = board.findChild(QObject,"todayScreenTimeValue")
            self.assertIsNotNone(value)
            self.assertFalse(value.isVisible())
            self.assertEqual(value.property("text"), "")
            self.window.setDockPart("screenTime", True)
            QTest.qWait(100)
            self.assertTrue(value.isVisible())
            self.assertEqual(value.property("text"), self.window.durationText(0))
            reads = day.week_reads
            QTest.qWait(1100)  # Existing Main clock ticks do not rescan weekly aggregates.
            self.assertEqual(day.week_reads, reads)
            day.enabled = False
            QTest.qWait(80)
            self.assertEqual(value.property("text"), "")
            day.enabled = True
            day.date = "2000-01-01"
            day.changed.emit()
            QTest.qWait(80)
            self.assertEqual(value.property("text"), "")
            day.date = QDateTime.currentDateTime().date().toString(Qt.ISODate)
            day.changed.emit()
            QTest.qWait(80)
            self.assertTrue(value.isVisible())
            tools.private = True
            tools.changed.emit()
            QTest.qWait(100)
            self.assertFalse(board.isVisible())
            self.assertEqual(day.refresh_calls, 0, "rendering never refreshes the logger")
        finally:
            board = self.window.findChild(QObject,"desktopOrganizerBoard")
            if board is not None: board.close()
            for key, value in previous.items(): self.window.setProperty(key, value)

    def test_today_network_reuses_dock_opt_in_and_expires_stale_sample(self):
        class BoardPrivacy(QObject):
            changed = Signal()
            private = False
            clipboardPrivate = Property(bool, lambda self:self.private, notify=changed)
            presentationMode = Property(bool, lambda self:False, constant=True)
        tools = self.keep = BoardPrivacy()
        self.engine.rootContext().setContextProperty("notchTools", tools)
        keys = ("organizerTodaySide", "organizerTodayCards", "organizerTodayDensity", "dockAddedParts", "dockHiddenParts")
        previous = {key:self.window.property(key) for key in keys}
        original = dict(self.session.readings)
        def publish(age=0, valid=True):
            self.session.readings = dict(original, networkRateValid=valid,
                networkSampledAt=QDateTime.currentMSecsSinceEpoch()-age, rxBytesPerSecond=1024, txBytesPerSecond=512)
            self.session.metricsChanged.emit()
            QTest.qWait(100)
        try:
            self.window.setProperty("organizerTodaySide","right")
            self.window.setProperty("organizerTodayCards","[]")
            self.window.setProperty("organizerTodayDensity","compact")
            self.window.setDockPart("network", False)
            publish()
            self.assertTrue(self.window.openOrganizerBoard())
            board = self.window.findChild(QObject,"desktopOrganizerBoard")
            board.setWidth(760)
            QTest.qWait(120)
            value = board.findChild(QObject,"todayNetworkDown")
            self.assertIsNotNone(value)
            self.assertEqual(value.property("text"), "")
            self.window.setDockPart("network", True)
            QTest.qWait(100)
            self.assertTrue(value.isVisible())
            self.assertTrue(value.property("text"))
            publish(age=5000)
            self.assertTrue(value.property("text"))
            QTest.qWait(2200) # Existing clock expiry, no new metrics or timer.
            self.assertEqual(value.property("text"), "")
            publish(valid=False)
            self.assertEqual(value.property("text"), "")
            publish()
            self.assertTrue(value.isVisible())
            tools.private = True
            tools.changed.emit()
            QTest.qWait(100)
            self.assertFalse(board.isVisible())
        finally:
            board = self.window.findChild(QObject,"desktopOrganizerBoard")
            if board is not None: board.close()
            self.session.readings = original
            self.session.metricsChanged.emit()
            for key, value in previous.items(): self.window.setProperty(key, value)

    def test_optional_tray_pins_overflow_survive_fresh_registration(self):
        class Tray(QObject):
            itemsChanged = Signal()
            rows = [{"id": f":1.{i}/status", "pinKey": f"app{i}", "name": f"App {i}", "icon": "firefox"}
                    for i in range(4)]
            calls = []
            dockSupported = Property(bool, lambda self: True, constant=True)
            items = Property("QVariantList", lambda self: self.rows, notify=itemsChanged)

            @Slot()
            def refresh(self):
                pass

            @Slot(str)
            def activate(self, identifier):
                self.calls.append(identifier)
        class Privacy(QObject):
            changed = Signal()
            presenting = False
            presentationMode = Property(bool, lambda self: self.presenting, notify=changed)
            clipboardPrivate = Property(bool, lambda self: False, constant=True)
        privacy = Privacy()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        tray = Tray()
        self.engine.rootContext().setContextProperty("prizmaTray", tray)
        self.window.setProperty("dockStatus", True)
        self.window.setProperty("reducedMotion", True)
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            dock.show()
            dock.setProperty("availableWidth", 1560)
            QTest.qWait(150)
            overflow = dock.findChild(QObject, "dockTrayOverflow")
            self.assertFalse(overflow.isVisible())
            self.window.setDockPart("tray", True)
            QTest.qWait(100)
            self.assertTrue(overflow.isVisible())
            QMetaObject.invokeMethod(overflow, "click")
            QTest.qWait(200)
            popup = dock.findChild(QObject, "dockTrayPopup")
            self.assertTrue(popup.property("visible"))
            query = popup.findChild(QObject, "dockTraySearch")
            listing = popup.findChild(QObject, "dockTrayList")
            self.assertIsNotNone(query)
            query.setProperty("text", "app 2")
            QTest.qWait(80)
            self.assertEqual(listing.property("count"), 1)
            self.assertEqual(tray.calls, [])
            query.setProperty("text", "missing")
            QTest.qWait(80)
            self.assertEqual(listing.property("count"), 0)
            query.setProperty("text", "")
            QTest.qWait(80)
            search = self.engine.evaluate("""(function findClick(item, name) {
                if (item.objectName === name) { item.click(); return true; }
                for (const child of item.children) if (findClick(child, name)) return true
                return false
            })""")
            clicked = search.call([self.engine.newQObject(popup.property("contentItem")), QJSValue("dockTrayPinToggle-0")])
            self.assertTrue(clicked.toBool(), clicked.toString())
            QTest.qWait(100)
            self.assertEqual(json.loads(self.window.property("custom"))["dockTrayPins"], "app0")
            self.assertEqual(tray.calls, [], "pinning does not activate anything")
            self.assertEqual(len(dock.property("trayShown").toVariant()), 1)
            tray.rows[0] = dict(tray.rows[0], id=":1.100/status")
            tray.itemsChanged.emit()
            QTest.qWait(100)
            self.assertEqual(dock.property("trayShown").toVariant()[0]["id"], ":1.100/status")
            popup.close()
            dock.setProperty("availableWidth", 500)
            QTest.qWait(100)
            self.assertEqual(len(dock.property("trayShown").toVariant()), 0)
            self.assertTrue(overflow.isVisible(), "overflow remains accessible")
            QMetaObject.invokeMethod(overflow, "click")
            QTest.qWait(140)
            self.assertEqual(query.property("text"), "")
            query.setProperty("text", "app0")
            QTest.qWait(80)
            query.forceActiveFocus()
            QTest.keyClick(dock, Qt.Key_Down)
            QTest.qWait(60)
            self.assertEqual(popup.property("selectedId"), ":1.100/status")
            # A new registration invalidates the keyboard selection; Enter never
            # activates an unseen replacement just because it occupies the index.
            tray.rows[0] = dict(tray.rows[0], id=":1.101/status")
            tray.itemsChanged.emit()
            QTest.qWait(80)
            self.assertEqual(popup.property("selectedId"), "")
            QTest.keyClick(dock, Qt.Key_Return)
            self.assertEqual(tray.calls, [])
            QTest.keyClick(dock, Qt.Key_Down)
            QTest.keyClick(dock, Qt.Key_Return)
            QTest.qWait(80)
            self.assertEqual(tray.calls, [":1.101/status"])
            QMetaObject.invokeMethod(overflow, "click")
            QTest.qWait(100)
            query.setProperty("text", "App")
            query.forceActiveFocus()
            QTest.keyClick(dock, Qt.Key_Escape)
            QTest.qWait(100)
            self.assertFalse(popup.property("visible"))
            self.assertEqual(query.property("text"), "")
            self.assertTrue(overflow.hasActiveFocus())
            QMetaObject.invokeMethod(overflow, "click")
            QTest.qWait(100)
            query.setProperty("text", "app0")
            privacy.presenting = True
            privacy.changed.emit()
            QTest.qWait(100)
            self.assertFalse(popup.property("visible"))
            self.assertEqual(listing.property("count"), 0)
            self.assertEqual(tray.calls, [":1.101/status"])
        finally:
            self.window.setDockPart("tray", False)
            self.window.customize("dockTrayPins", "")
            dock.close()
            dock.deleteLater()

    def test_optional_show_desktop_button_uses_one_supported_backend_toggle(self):
        self.window.setProperty("dockStatus", True)
        self.window.setProperty("reducedMotion", True)
        self.layouts.desktop_supported = True
        self.layouts.showDesktopCapabilityChanged.emit()
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            dock.show()
            dock.setProperty("availableWidth", 1560)
            QTest.qWait(120)
            button = dock.findChild(QObject, "dockShowDesktop")
            self.assertIsNotNone(button)
            self.assertFalse(button.isVisible(), "opt-in, not silently added")
            self.window.setDockPart("desktop", True)
            QTest.qWait(120)
            self.assertTrue(button.isVisible())
            pos = button.mapToScene(QPointF(button.width()/2, button.height()/2)).toPoint()
            QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier, pos)
            self.assertFalse(button.isEnabled(), "one request at a time")
            QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier, pos)
            self.assertEqual(self.layouts.desktop_toggle_calls, 1)
            QTest.qWait(220)
            self.assertTrue(self.layouts.desktop_showing)
            button.forceActiveFocus()
            QTest.keyClick(dock, Qt.Key_Space)
            QTest.qWait(220)
            self.assertFalse(self.layouts.desktop_showing)
            self.assertEqual(self.layouts.desktop_toggle_calls, 2)
            self.assertEqual(self.layouts.navigation, [], "never minimize or move individual windows")
            self.layouts.desktop_supported = False
            self.layouts.showDesktopCapabilityChanged.emit()
            QTest.qWait(100)
            self.assertFalse(button.isVisible(), "don't offer inaccessible system APIs")
        finally:
            self.window.setDockPart("desktop", False)
            dock.close()
            dock.deleteLater()

    def test_dock_window_scope_changes_independently_of_global_pins_and_overflow(self):
        self.window.setProperty("dockOnAllOutputs", True)
        self.window.setProperty("dockGrouping", False)
        self.window.setProperty("reducedMotion", True)
        self.window.customize("dockAllWindows", False)
        output = self.window.property("outputName")
        self.layouts.extra_windows = [
            {"id": "here", "app": "here", "title": "This display", "output": output},
            {"id": "elsewhere", "app": "elsewhere", "title": "Other display", "output": "DP-OTHER"},
        ] + [{"id": f"remote-{i}", "app": f"remote-{i}", "title": f"Other {i}", "output": "DP-OTHER"}
             for i in range(12)]
        self.layouts.windowMenuChanged.emit()
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())

        def value(property_name):
            raw = dock.property(property_name)
            return raw.toVariant() if isinstance(raw, QJSValue) else raw

        def ids(property_name):
            return [row["id"] for row in value(property_name)]

        try:
            dock.show()
            QTest.qWait(160)
            pins = ids("pinnedApps")
            self.assertIn("here", ids("localWindows"))
            self.assertNotIn("elsewhere", ids("localWindows"))
            self.window.openSettings(2)
            QTest.qWait(350)
            self.click("custom-dockAllWindows")
            QTest.qWait(120)
            self.assertIn("here", ids("localWindows"))
            self.assertIn("elsewhere", ids("localWindows"))
            self.assertEqual(ids("pinnedApps"), pins)
            self.assertTrue(json.loads(self.window.property("custom"))["dockAllWindows"])
            dock.setProperty("availableWidth", 420)
            QTest.qWait(150)
            packed = value("packed")
            self.assertGreater(len(packed["hidden"]), 0)
            self.assertEqual(len(packed["shown"]) + len(packed["hidden"]), len(value("pins")) + len(ids("windows")))
            self.assertEqual(ids("pinnedApps"), pins)
            self.window.customize("dockAllWindows", False)
            QTest.qWait(100)
            self.assertNotIn("elsewhere", ids("localWindows"))
            self.window.setProperty("dockOnAllOutputs", False)
            QTest.qWait(100)
            self.assertIn("elsewhere", ids("localWindows"), "a single dock continues to show all windows")
        finally:
            self.window.setProperty("dockOnAllOutputs", False)
            self.window.setProperty("dockGrouping", True)
            self.window.customize("dockAllWindows", False)
            dock.close()
            dock.deleteLater()

    def test_app_and_status_islands_can_swap_sides_without_changing_capacity(self):
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("dockStatus", True)
        self.window.setProperty("dockSize", 100)
        self.window.customize("dockIslands", True)
        self.window.customize("dockReadingSide", "right")
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())

        def x(name):
            def walk(parent):
                for child in parent.childItems():
                    yield child
                    yield from walk(child)
            reading = next(child for child in walk(dock.contentItem()) if child.objectName() == name)
            return reading.mapToScene(QPointF(reading.width()/2, reading.height()/2)).x()

        try:
            dock.show()
            dock.setProperty("availableWidth", 1560)
            QTest.qWait(200)
            before = (dock.width(), dock.property("entrySlots"))
            self.assertLess(x("dockStart"), x("dockClock"))
            self.window.openSettings(2)
            QTest.qWait(350)
            self.click("pick-dockReadingSide-left")
            QTest.qWait(150)
            self.assertGreater(x("dockStart"), x("dockClock"))
            self.assertEqual((dock.width(), dock.property("entrySlots")), before)
            tray = dock.findChild(QObject, "dockTray")
            apps = dock.findChild(QObject, "dockAppsSurface")
            status = dock.findChild(QObject, "dockStatusSurface")
            clock = dock.findChild(QObject, "dockClockSurface")
            self.assertTrue(status.property("active"))
            self.assertLess(status.x() + status.width(), apps.x())
            if clock.property("active"):
                self.assertLess(status.x() + status.width(), clock.x())
                self.assertLess(clock.x() + clock.width(), apps.x())
            self.assertAlmostEqual(apps.x() + apps.width(), tray.width())
            self.assertEqual(json.loads(self.window.property("custom"))["dockReadingSide"], "left")
            # The continuous bar also permits the same order.
            self.window.customize("dockIslands", False)
            QTest.qWait(100)
            self.assertGreater(x("dockStart"), x("dockClock"))
            self.assertGreater(x("dockEntry-browser.desktop"), x("dockClock"))
            self.window.customize("dockReadingSide", "right")
            QTest.qWait(100)
            self.assertLess(x("dockStart"), x("dockClock"))
        finally:
            self.window.customize("dockReadingSide", "right")
            self.window.customize("dockIslands", False)
            dock.close()
            dock.deleteLater()

    def test_dock_moment_visibility_only_toggles_affordance(self):
        class Recorder(QObject):
            rememberingChanged = Signal()
            recordingChanged = Signal()
            on = False
            captureActive = False
            calls = []
            available = Property(bool, lambda self: True, constant=True)
            recording = Property(bool, lambda self: self.captureActive, notify=recordingChanged)
            remembering = Property(bool, lambda self: self.on, notify=rememberingChanged)
            momentReady = Property(bool, lambda self: self.on, notify=rememberingChanged)
            @Slot(str, bool, bool, int)
            def remember(self, output, sound, mic, seconds):
                self.calls.append(("buffer",bool(output),seconds))
                self.on=bool(output)
                self.rememberingChanged.emit()
            @Slot()
            def saveMoment(self):
                self.calls.append("save")
        recorder=Recorder()
        self.engine.rootContext().setContextProperty("prizmaRecorder",recorder)
        self.desktop.set_outputs(["DP-1"])
        self.window.setProperty("recordOutput","DP-1")
        self.window.setProperty("momentMode","always")
        self.window.setProperty("reducedMotion",True)
        self.window.setProperty("dockStatus",True)
        QTest.qWait(1700)
        self.assertTrue(self.window.property("canSaveMoment"))
        component=QQmlComponent(self.engine,QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1]/"ui/BottomDock.qml")))
        dock=component.createWithInitialProperties({"island":self.window})
        self.assertIsNotNone(dock,component.errorString())
        original=self.window.property("dockHiddenParts")
        mode=self.window.property("momentMode")
        try:
            dock.show()
            QTest.qWait(200)
            reading=dock.findChild(QObject,"dockMoment")
            self.assertTrue(reading.isVisible())
            QTest.mouseClick(dock,Qt.RightButton,Qt.NoModifier,
                reading.mapToScene(QPointF(reading.width()/2,reading.height()/2)).toPoint())
            QTest.qWait(120)
            toggle=dock.findChild(QObject,"dockTogglePart-moment")
            self.assertIsNotNone(toggle,"replay indicator must be individually removable")
            self.assertTrue(toggle.isVisible())
            before=list(recorder.calls)
            QTest.mouseClick(toggle.window(),Qt.LeftButton,Qt.NoModifier,
                toggle.mapToScene(QPointF(toggle.width()/2,toggle.height()/2)).toPoint())
            QTest.qWait(150)
            self.assertFalse(reading.isVisible())
            self.assertIn("moment",self.window.property("dockHiddenParts").split(","))
            self.assertEqual(self.window.property("momentMode"),mode)
            self.assertEqual(recorder.calls,before)
            self.assertTrue(self.window.property("canSaveMoment"))
            QMetaObject.invokeMethod(self.window,"saveMoment")
            self.assertEqual(recorder.calls[-1],"save")
            recorder.captureActive=True
            recorder.recordingChanged.emit()
            QTest.qWait(100)
            self.assertTrue(dock.findChild(QObject,"dockRecording").isVisible())
            self.window.openSettings(2)
            QTest.qWait(350)
            self.click("dockPart-moment")
            self.assertTrue(reading.isVisible())
            self.assertNotIn("moment",self.window.property("dockHiddenParts").split(","))
            self.assertEqual(self.window.property("momentMode"),mode)
            self.assertEqual(recorder.calls,before+["save"])
        finally:
            self.window.setProperty("dockHiddenParts",original)
            dock.close()
            dock.deleteLater()

    def test_dock_moment_context_menu_uses_triggering_reading(self):
        class Recorder(QObject):
            rememberingChanged = Signal()
            on = False
            available = Property(bool, lambda self: True, constant=True)
            recording = Property(bool, lambda self: False, constant=True)
            remembering = Property(bool, lambda self: self.on, notify=rememberingChanged)
            momentReady = Property(bool, lambda self: self.on, notify=rememberingChanged)
            @Slot(str, bool, bool, int)
            def remember(self, output, sound, mic, seconds):
                self.on = bool(output)
                self.rememberingChanged.emit()
        recorder=Recorder()
        self.engine.rootContext().setContextProperty("prizmaRecorder",recorder)
        self.desktop.set_outputs(["DP-1"])
        self.window.setProperty("recordOutput","DP-1")
        self.window.setProperty("momentMode","always")
        self.window.setProperty("reducedMotion",True)
        self.window.setProperty("dockStatus",True)
        QTest.qWait(1700)
        self.assertTrue(self.window.property("canSaveMoment"))
        component=QQmlComponent(self.engine,QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1]/"ui/BottomDock.qml")))
        dock=component.createWithInitialProperties({"island":self.window})
        self.assertIsNotNone(dock,component.errorString())
        try:
            dock.show()
            QTest.qWait(200)
            reading=dock.findChild(QObject,"dockMoment")
            self.assertTrue(reading.isVisible())
            center=reading.mapToScene(QPointF(reading.width()/2,reading.height()/2)).toPoint()
            QTest.mouseClick(dock,Qt.RightButton,Qt.NoModifier,center)
            QTest.qWait(120)
            menu=dock.findChild(QObject,"dockPartMenu")
            self.assertTrue(menu.property("visible"))
            self.assertEqual(menu.property("anchor"),reading,"context menu must use replay reading, never the remote clock")
            def assert_bounds():
                point = reading.mapToScene(menu.property("anchorOffset"))
                rect = dock.screen().geometry()
                self.assertGreaterEqual(dock.x()+point.x(),rect.x()-1)
                self.assertGreaterEqual(dock.y()+point.y(),rect.y()-1)
                self.assertLessEqual(dock.x()+point.x()+menu.property("width"),rect.right()+2)
                self.assertLessEqual(dock.y()+point.y()+menu.property("height"),rect.bottom()+2)
            assert_bounds()
            menu.close()
            for edge in ("left", "right"):
                self.window.customize("dockPlace",edge)
                self.window.customize("dockTop",edge=="right")
                QTest.qWait(100)
                center=reading.mapToScene(QPointF(reading.width()/2,reading.height()/2)).toPoint()
                QTest.mouseClick(dock,Qt.RightButton,Qt.NoModifier,center)
                QTest.qWait(120)
                self.assertTrue(menu.property("visible"))
                self.assertEqual(menu.property("anchor"),reading)
                assert_bounds()
                menu.close()
            dock.requestActivate()
            QTest.qWait(80)
            reading.forceActiveFocus()
            QTest.keyClick(dock,Qt.Key_Menu)
            QTest.qWait(100)
            self.assertTrue(menu.property("visible"))
            self.assertEqual(menu.property("anchor"),reading)
            sound=dock.findChild(QObject,"dockTogglePart-sound")
            self.assertTrue(sound.isVisible())
            before=self.window.property("dockHiddenParts")
            QTest.mouseClick(sound.window(),Qt.LeftButton,Qt.NoModifier,
                sound.mapToScene(QPointF(sound.width()/2,sound.height()/2)).toPoint())
            QTest.qWait(100)
            self.assertNotEqual(self.window.property("dockHiddenParts"),before)
            self.window.setProperty("dockHiddenParts",before)
            menu.close()
        finally:
            dock.close()
            dock.deleteLater()

    def test_dock_four_group_order_split_lanes_and_narrow_fallback(self):
        class Tray(QObject):
            dockSupported = Property(bool, lambda self: True, constant=True)
            items = Property("QVariantList", lambda self: [{"id":":fixture/tray","pinKey":"fixture","name":"Fixture","icon":"firefox"}], constant=True)
            @Slot()
            def refresh(self):
                pass
            @Slot(str)
            def activate(self, identifier):
                raise AssertionError("unexpected tray activation")
        tray_source = Tray()
        self.engine.rootContext().setContextProperty("prizmaTray", tray_source)
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("dockStatus", True)
        self.window.setProperty("dockSize", 100)
        self.window.customize("dockIslands", True)
        self.window.customize("dockReadingSide", "right")
        self.window.customize("dockGroupOrder", "")
        self.window.setDockPart("tray", True)
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        def item(name): return dock.findChild(QObject, name)
        def center(name):
            obj = item(name)
            return obj.mapToScene(QPointF(obj.width()/2, obj.height()/2)).toPoint()
        try:
            dock.show()
            dock.setProperty("availableWidth", 1560)
            QTest.qWait(150)
            initial_width = dock.width()
            initial_slots = dock.property("entrySlots")
            self.assertFalse(dock.property("customGroups"))
            self.assertLess(center("dockStart").x(), center("dockSound").x())
            self.window.openSettings(2)
            QTest.qWait(350)
            self.click("dockGroupLeft-clock")  # scroll into view first
            self.window.requestActivate()
            self.find_item("dockGroupLeft-clock").forceActiveFocus()
            QTest.qWait(80)
            self.assertTrue(self.find_item("dockGroupLeft-clock").hasActiveFocus())
            QTest.keyClick(self.window, Qt.Key_Space)
            QTest.qWait(100)
            self.assertEqual(json.loads(self.window.property("custom"))["dockGroupOrder"], "apps,clock,status,tray")
            self.assertTrue(self.find_item("dockGroupLeft-clock").hasActiveFocus())
            QTest.keyClick(self.window, Qt.Key_Space)
            QTest.qWait(120)
            self.assertEqual(json.loads(self.window.property("custom"))["dockGroupOrder"], "clock,apps,status,tray")
            self.assertTrue(dock.property("customGroups"), str([(name, dock.property(name).toVariant() if isinstance(dock.property(name), QJSValue) else dock.property(name)) for name in ("groupOverride", "groupOrder", "groupLanes", "availableWidth", "leadWidth", "buttonWidth", "groupGap")]))
            self.assertGreater(dock.property("leftTail"), 0)
            self.assertGreater(dock.property("rightTail"), 0)
            self.assertLess(center("dockClock").x(), center("dockStart").x())
            self.assertLess(center("dockStart").x(), center("dockSound").x())
            self.assertLess(center("dockSound").x(), center("dockTrayOverflow").x())
            self.window.setProperty("mode", "")
            QTest.qWait(100)
            QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier, center("dockClock"))
            reading = dock.findChild(QObject, "dockReadingPopover")
            self.assertTrue(reading.property("visible"))
            self.assertEqual(reading.property("page"), "calendar")
            self.assertEqual(self.window.property("mode"), "")
            reading.close()
            QTest.qWait(180)
            self.window.setProperty("mode", "")
            QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier, center("dockSound"))
            reading = dock.findChild(QObject, "dockReadingPopover")
            self.assertTrue(reading.property("visible"))
            self.assertEqual(reading.property("page"), "mixer")
            self.assertEqual(self.window.property("mode"), "")
            reading.close()
            QTest.qWait(180)
            self.window.setProperty("mode", "")
            QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier, center("dockTrayOverflow"))
            QTest.qWait(100)
            self.assertTrue(item("dockTrayPopup").property("visible"))
            item("dockTrayPopup").close()
            QTest.mouseClick(dock, Qt.RightButton, Qt.NoModifier, center("dockSound"))
            QTest.qWait(100)
            self.assertTrue(item("dockReadingMenu").property("visible"))
            # Escape dismisses the menu without changing group preferences.
            menu = item("dockReadingMenu")
            QTest.keyClick(menu.property("contentItem").window(), Qt.Key_Escape)
            QTest.qWait(80)
            self.assertFalse(menu.property("visible"))
            dock.requestActivate()
            QTest.qWait(80)
            item("dockSound").forceActiveFocus()
            QTest.keyClick(dock, Qt.Key_Menu)
            QTest.qWait(80)
            self.assertTrue(menu.property("visible"))
            # A single hidden reading also invalidates the menu even when the
            # rest of the status lane still fits.
            self.window.setDockPart("sound", False)
            QTest.qWait(100)
            self.assertTrue(dock.property("statusLaneShown"))
            self.assertFalse(menu.property("visible"))
            self.window.setDockPart("sound", True)
            QTest.qWait(100)
            QTest.mouseClick(dock, Qt.RightButton, Qt.NoModifier, center("dockSound"))
            QTest.qWait(100)
            self.assertTrue(menu.property("visible"))
            add = item("dockAddReading")
            QTest.mouseClick(add.window(), Qt.LeftButton, Qt.NoModifier,
                             add.mapToScene(QPointF(add.width()/2, add.height()/2)).toPoint())
            QTest.qWait(100)
            parts = item("dockPartMenu")
            self.assertTrue(parts.property("visible"), "the add-reading submenu shares the reading anchor")
            self.window.setDockPart("sound", False)
            QTest.qWait(100)
            self.assertFalse(parts.property("visible"), "hidden reading must dismiss its add-reading submenu too")
            self.window.setDockPart("sound", True)
            QTest.qWait(100)
            QTest.mouseClick(dock, Qt.RightButton, Qt.NoModifier, center("dockSound"))
            QTest.qWait(100)
            self.assertTrue(menu.property("visible"))
            self.window.setProperty("dockAutoHide", True)
            self.layouts.over_dock = ["DP-unrelated"]
            self.layouts.dockOutputsChanged.emit()
            QTest.qWait(100)
            self.assertTrue(item("dockReadingMenu").property("visible"), "unrelated output must leave this popup open")
            self.assertFalse(dock.property("inTheWay"))
            self.layouts.over_dock = [dock.screen().name()]
            self.layouts.dockOutputsChanged.emit()
            QTest.mouseMove(dock, QPoint(2, 2))
            QTest.qWait(1050)
            self.assertTrue(item("dockReadingMenu").property("visible"))
            self.assertFalse(dock.property("tucked"), "an open popup keeps its own dock summoned")
            saved = json.loads(self.window.property("custom"))["dockGroupOrder"]
            dock.setProperty("availableWidth", 200)
            QTest.qWait(120)
            self.assertTrue(dock.property("groupOrderDeferred"))
            self.assertFalse(dock.property("statusLaneShown"))
            self.assertFalse(item("dockReadingMenu").property("visible"), "hidden status anchor must dismiss its menu")
            QTest.mouseMove(dock, QPoint(2, 2))
            QTest.qWait(1050)
            self.assertTrue(dock.property("tucked"), "orphaned popup must not block the local auto-hide")
            self.layouts.over_dock = []
            self.layouts.dockOutputsChanged.emit()
            QTest.qWait(100)
            self.assertFalse(dock.property("tucked"))
            self.window.setProperty("dockAutoHide", False)
            self.assertEqual(dock.property("tailWidth"), 0)
            self.assertTrue(item("dockStart").isVisible())
            self.assertEqual(json.loads(self.window.property("custom"))["dockGroupOrder"], saved)
            dock.setProperty("availableWidth", 1560)
            QTest.qWait(150)
            self.assertTrue(dock.property("customGroups"))
            self.assertLess(center("dockClock").x(), center("dockStart").x())
            self.window.openSettings(2)
            QTest.qWait(300)
            self.click("dockGroupReset")
            QTest.qWait(150)
            self.assertFalse(dock.property("customGroups"))
            self.assertEqual(dock.width(), initial_width)
            self.assertEqual(dock.property("entrySlots"), initial_slots)
            self.assertLess(center("dockStart").x(), center("dockClock").x())
        finally:
            self.window.customize("dockGroupOrder", "")
            self.window.customize("dockIslands", False)
            self.window.setDockPart("tray", False)
            self.window.setProperty("dockAutoHide", False)
            self.layouts.over_dock = []
            self.layouts.dockOutputsChanged.emit()
            dock.close()
            dock.deleteLater()

    def test_all_layouts_keep_launcher_and_overflow_inside_narrow_dock(self):
        self.layouts.extra_windows = [
            {"id": f"narrow-{i}", "app": f"narrow-{i}", "title": f"Window {i}", "output": "DP-1"}
            for i in range(12)
        ]
        previous_status = self.window.property("dockStatus")
        previous_size = self.window.property("dockSize")
        self.window.setProperty("dockStatus", True)
        self.window.setProperty("dockSize", 100)
        self.window.setProperty("reducedMotion", True)
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            dock.show()
            dock.requestActivate()
            QTest.qWait(100)
            start = dock.findChild(QObject, "dockStart")
            overflow = dock.findChild(QObject, "dockOverflowButton")
            status = dock.findChild(QObject, "dockStatus")
            def bounds(item):
                return (item.mapToScene(QPointF()).x(), item.mapToScene(QPointF(item.width(), item.height())).x())
            for custom in ('{}', '{"dockGap":4,"dockIcon":31,"dockBottom":4,"dockReadingSide":"left","dockIslands":true}'):
                self.window.setProperty("custom", custom)
                for layout in ("default", "compact", "workspace", "smooth", "refract", "clone"):
                    self.assertTrue(self.window.selectLayout(layout))
                    for available in (200, 400, 1540):
                        dock.setProperty("availableWidth", available)
                        QTest.qWait(90)
                        detail = f"{layout}, {available}px, {custom}"
                        for item in (start, overflow):
                            if item is overflow and not dock.property("overflowing"):
                                continue
                            self.assertTrue(item.isVisible() and item.isEnabled(), detail)
                            left, right = bounds(item)
                            input_area = dock.property("inputArea")
                            self.assertGreaterEqual(left, input_area.left() - 1, detail)
                            self.assertLessEqual(right, input_area.right() + 1, detail)
                        if available == 200:
                            self.assertTrue(dock.property("overflowing"), detail)
                            self.assertFalse(dock.property("statusLaneShown"), detail)
                            self.assertFalse(status.isEnabled(), detail)
                            self.assertEqual(status.opacity(), 0, detail)
                            self.assertEqual(dock.property("tailWidth"), 0, detail)
                        if available == 1540:
                            self.assertTrue(dock.property("statusLaneShown"), detail)
                        self.assertEqual(self.window.property("custom"), custom, detail)
            # Narrow fallback must preserve real keyboard access and selection.
            self.window.setProperty("custom", "{}")
            self.window.selectLayout("clone")
            dock.setProperty("availableWidth", 200)
            QTest.qWait(120)
            dock.requestActivate()
            overflow.forceActiveFocus()
            QTest.keyClick(dock, Qt.Key_Return)
            QTest.qWait(160)
            popup = dock.findChild(QObject, "dockOverflowPopup")
            entries = dock.findChild(QObject, "dockOverflowItems")
            self.assertTrue(popup.property("visible"))
            self.assertTrue(entries.hasActiveFocus())
            before = entries.property("currentIndex")
            QTest.keyClick(entries.window(), Qt.Key_Down)
            self.assertNotEqual(entries.property("currentIndex"), before)
            QTest.keyClick(entries.window(), Qt.Key_Escape)
            QTest.qWait(150)
            self.assertFalse(popup.property("visible"))
            self.assertTrue(overflow.hasActiveFocus())
            self.assertEqual(self.layouts.navigation, [])
        finally:
            dock.close()
            dock.deleteLater()
            self.window.setProperty("dockStatus", previous_status)
            self.window.setProperty("dockSize", previous_size)

    def test_layout_switch_revokes_dock_popup_even_when_anchor_geometry_is_unchanged(self):
        original = self.window.property("custom")
        previous_status = self.window.property("dockStatus")
        self.window.setProperty("dockStatus", True)
        self.window.setProperty("reducedMotion", True)
        # Same physical anchor in Default, Compact and Clone. Geometry signals
        # cannot implement the layout identity/lifecycle contract on their own.
        self.window.setProperty("custom", '{"dockGap":2,"dockIcon":30,"dockBottom":8,"dockIslands":false,"dockReadingSide":"right","dockPlace":"centre","dockDate":false,"dockGroupOrder":"apps,status,clock,tray","dockReadingOrder":"memory,weather,battery,sound,music","pageSize":100}')
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            dock.setProperty("availableWidth", 1540)
            dock.show()
            QTest.qWait(150)
            clock = dock.findChild(QObject, "dockClock")
            sound = dock.findChild(QObject, "dockSound")
            popup = dock.findChild(QObject, "dockReadingPopover")
            def clock_open():
                QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier,
                                 clock.mapToScene(QPointF(clock.width()/2, clock.height()/2)).toPoint())
                QTest.qWait(180)
                self.assertTrue(popup.property("visible"))
                self.assertEqual(popup.property("page"), "calendar")
            for first, second in (("default", "clone"), ("clone", "compact"), ("compact", "default")):
                self.window.selectLayout(first)
                QTest.qWait(180)
                clock_open()
                before = (dock.width(), dock.x(), dock.y())
                self.assertTrue(self.window.selectLayout(second))
                QTest.qWait(180)
                self.assertEqual((dock.width(), dock.x(), dock.y()), before)
                self.assertFalse(popup.property("visible"), first + " → " + second)
                self.assertTrue(popup.property("redacted"))
            # A different status trigger can queue a new native popup while
            # the current one closes. A layout switch invalidates that queued
            # action even when the old and new anchor geometry match.
            clock_open()
            handoff = self.engine.evaluate("""(function(dock, sound, island) {
                dock.openDockPage(sound, "mixer")
                island.selectLayout("clone")
            })""")
            handoff.call([self.engine.newQObject(dock), self.engine.newQObject(sound), self.engine.newQObject(self.window)])
            QTest.qWait(250)
            self.assertFalse(popup.property("visible"), "queued popup must not cross layout identity")
            self.assertEqual(popup.property("pendingPage"), "")
            # Start's output action uses the same native popup handoff. A
            # layout change in that turn must revoke the deferred mixer too.
            self.window.selectLayout("default")
            QTest.qWait(180)
            start = dock.findChild(QObject, "dockStart")
            quick = dock.findChild(QObject, "dockQuickPopup")
            QMetaObject.invokeMethod(start, "click")
            QTest.qWait(200)
            self.assertTrue(quick.property("visible"))
            output_and_switch = self.engine.evaluate("""(function(root, island) {
                function visit(item) {
                    if (item.objectName === "quickOutput") { item.click(); return true }
                    for (const child of item.children) if (visit(child)) return true
                    return false
                }
                const clicked = visit(root)
                island.selectLayout("clone")
                return clicked
            })""")
            self.assertTrue(output_and_switch.call([self.engine.newQObject(quick.property("contentItem")),
                                                     self.engine.newQObject(self.window)]).toBool())
            QTest.qWait(250)
            self.assertFalse(quick.property("visible"))
            self.assertFalse(popup.property("visible"), "old Start action must not reopen the mixer on another layout")
        finally:
            dock.close()
            dock.deleteLater()
            self.window.setProperty("custom", original)
            self.window.setProperty("dockStatus", previous_status)

    def test_dock_status_readings_reorder_persist_and_keep_media_together(self):
        from PySide6.QtCore import QCoreApplication, QEvent
        from PySide6.QtGui import QMouseEvent
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("dockStatus", True)
        self.window.setProperty("dockSize", 100)
        self.window.customize("dockReadingOrder", "")
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())

        def item(name):
            return dock.findChild(QObject, name)

        def center(name):
            reading = item(name)
            return reading.mapToScene(QPointF(reading.width()/2, reading.height()/2)).toPoint()

        def order():
            names = ["dockMusic", "dockSound", "dockBattery"]
            return sorted(names, key=lambda name: center(name).x())

        try:
            dock.show()
            dock.setProperty("availableWidth", 1560)
            QTest.qWait(200)
            for name in ("dockMusic", "dockSound", "dockBattery", "dockSong", "dockClock"):
                self.assertTrue(item(name).isVisible(), name)
            self.assertEqual(order(), ["dockMusic", "dockSound", "dockBattery"])
            before_width = dock.width()
            item("dockMusic").forceActiveFocus()
            QTest.keyClick(dock, Qt.Key_Right, Qt.ShiftModifier)
            QTest.qWait(150)
            self.assertEqual(order(), ["dockSound", "dockMusic", "dockBattery"])
            self.assertEqual(dock.width(), before_width)
            saved = json.loads(self.window.property("custom"))["dockReadingOrder"]
            self.assertLess(saved.index("sound"), saved.index("music"))
            # The playback button and full title move as one unit.
            self.assertGreater(center("dockSong").x(), center("dockMusic").x())
            self.assertLess(center("dockSong").x(), center("dockBattery").x())

            # Explicit drag into an earlier visible slot; a normal click still opens the pane.
            start, finish = center("dockBattery"), center("dockSound")
            QTest.keyPress(dock, Qt.Key_Shift)
            QTest.mousePress(dock, Qt.LeftButton, Qt.ShiftModifier, start)
            for step in range(1, 9):
                point = start + QPoint(round((finish.x() - start.x()) * step / 8), 0)
                # QTest.mouseMove drops keyboard modifiers. Real drag events carry Shift.
                event = QMouseEvent(QEvent.MouseMove, QPointF(point), QPointF(dock.mapToGlobal(point)),
                                    Qt.NoButton, Qt.LeftButton, Qt.ShiftModifier)
                QCoreApplication.sendEvent(dock, event)
                QTest.qWait(15)
            QTest.mouseRelease(dock, Qt.LeftButton, Qt.ShiftModifier, finish)
            QTest.keyRelease(dock, Qt.Key_Shift)
            QTest.qWait(150)
            self.assertEqual(order(), ["dockBattery", "dockSound", "dockMusic"])
            self.assertEqual(dock.width(), before_width)
            QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier, center("dockSound"))
            reading = dock.findChild(QObject, "dockReadingPopover")
            self.assertTrue(reading.property("visible"))
            self.assertEqual(reading.property("page"), "mixer")
            self.assertEqual(self.window.property("mode"), "")
            reading.close()
            QTest.qWait(180)

            # Overflow and visibility don't overwrite the stored order.
            saved = json.loads(self.window.property("custom"))["dockReadingOrder"]
            self.window.setProperty("dockHiddenParts", "battery")
            dock.setProperty("availableWidth", 420)
            QTest.qWait(100)
            self.assertFalse(item("dockBattery").isVisible())
            self.assertEqual(json.loads(self.window.property("custom"))["dockReadingOrder"], saved)
            self.window.setProperty("dockHiddenParts", "")
            dock.setProperty("availableWidth", 1560)
            QTest.qWait(150)
            self.assertEqual(order(), ["dockBattery", "dockSound", "dockMusic"])
        finally:
            self.window.customize("dockReadingOrder", "")
            self.window.setProperty("dockHiddenParts", "")
            dock.close()
            dock.deleteLater()

    def test_dock_items_can_be_dragged_unpinned_and_closed(self):
        self.window.setProperty("reducedMotion", True)
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())

        def items():
            found = []

            def walk(item):
                for child in item.childItems():
                    if child.objectName().startswith("dockEntry-"):
                        found.append(child)
                    walk(child)
            walk(dock.contentItem())
            return sorted(found, key=lambda item: item.mapToScene(QPointF(0, 0)).x())

        def ids():
            return [item.objectName().removeprefix("dockEntry-") for item in items()]

        def center(name):
            item = next(item for item in items() if item.objectName() == "dockEntry-" + name)
            return item.mapToScene(QPointF(item.width() / 2, item.height() / 2)).toPoint()

        def drag(name, distance):
            start = center(name)
            QTest.mousePress(dock, Qt.LeftButton, Qt.NoModifier, start)
            for step in range(1, 9):
                QTest.mouseMove(dock, start + QPoint(round(distance * step / 8), 0), 12)
            QTest.mouseRelease(dock, Qt.LeftButton, Qt.NoModifier, start + QPoint(distance, 0))
            QTest.qWait(80)

        def act(name, action):
            QTest.mouseClick(dock, Qt.RightButton, Qt.NoModifier, center(name))
            QTest.qWait(200)
            menu = dock.findChild(QObject, "dockProjectPinMenu")
            self.assertTrue(menu.property("visible"))
            item = dock.findChild(QObject, action)
            self.assertTrue(item.isVisible(), action)
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                item.window().grabWindow().save(f"{folder}/menu-{name}.png")
            point = item.mapToScene(QPointF(item.width() / 2, item.height() / 2)).toPoint()
            QTest.mouseClick(item.window(), Qt.LeftButton, Qt.NoModifier, point)
            QTest.qWait(200)

        try:
            dock.show()
            QTest.qWait(160)
            self.assertEqual(ids(), ["browser.desktop", "terminal.desktop", "editor", "terminal"])
            separator = dock.findChild(QObject, "dockSeparator")
            self.assertTrue(separator.isVisible())
            line = separator.mapToScene(QPointF(0, 0)).x()
            self.assertGreater(line, center("terminal.desktop").x() + 17)
            self.assertLess(line, center("editor").x() - 17)
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                dock.grabWindow().save(f"{folder}/separator.png")
            drag("terminal", -36)
            self.assertEqual(ids(), ["browser.desktop", "terminal.desktop", "terminal", "editor"])
            drag("terminal", -200)
            self.assertEqual(ids()[2:], ["terminal", "editor"], "windows stay after the pins")
            drag("browser.desktop", 36)
            self.assertEqual(self.desktop.pins, ["terminal.desktop", "browser.desktop"])
            self.assertEqual(ids()[:2], ["terminal.desktop", "browser.desktop"])
            self.assertEqual(self.layouts.navigation, [], "a drag is not a click")
            self.assertEqual(self.desktop.launched, [])

            self.layouts.windowMenuChanged.emit()
            QTest.qWait(40)
            self.assertEqual(ids()[2:], ["terminal", "editor"], "a refresh keeps the chosen order")

            act("browser.desktop", "dockPinAction")
            self.assertEqual(self.desktop.pins, ["terminal.desktop"])
            act("editor", "dockCloseAction")
            self.assertEqual(self.layouts.navigation, [("close", "editor")])
            QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier, center("editor"))
            QTest.qWait(40)
            self.assertEqual(self.layouts.navigation[-1], ("window", "editor"))
        finally:
            dock.close()
            dock.deleteLater()

    def test_project_page_starts_work_and_keeps_its_tasks(self):
        class Project(QObject):
            infoChanged = Signal()
            calls, addon = [], False
            info = Property("QVariantMap", lambda self: {"path": "/p/Oyun", "exists": True, "branch": "main", "changes": 3,
                "commit": "Zıplama", "godot": True, "addon": self.addon}, notify=infoChanged)

            @Slot(str)
            def look(self, path):
                self.calls.append(("look", path))

            @Slot(str, str, result=bool)
            def open(self, path, kind):
                self.calls.append((kind, path))
                return True

            @Slot(str, result=bool)
            def installGodotAddon(self, path):
                self.addon = True
                self.infoChanged.emit()
                return True

        class Planner(QObject):
            tasksChanged = Signal()
            eventsChanged = Signal()
            rows = [{"id": "x", "title": "başka", "completed": False, "projectPath": "/p/Prizma"}]
            tasks = Property("QVariantList", lambda self: self.rows, notify=tasksChanged)
            events = Property("QVariantList", lambda self: [], notify=eventsChanged)

            @Slot(str, str, result=bool)
            def addProjectTask(self, title, path):
                self.rows = self.rows + [{"id": title, "title": title, "completed": False, "projectPath": path}]
                self.tasksChanged.emit()
                return True

            @Slot(str, bool, result=bool)
            def setCompleted(self, identifier, done):
                self.rows = [dict(row, completed=done) if row["id"] == identifier else row for row in self.rows]
                self.tasksChanged.emit()
                return True
        project, planner = Project(), Planner()
        day = DayBoundary([{"app": "", "project": "/p/Oyun", "name": "Oyun", "seconds": 4800},
                           {"app": "", "project": "/p/Prizma", "name": "Prizma", "seconds": 600}])
        for name, value in (("prizmaProject", project), ("prizmaPlanner", planner), ("prizmaDay", day)):
            self.engine.rootContext().setContextProperty(name, value)
        self.window.setProperty("chosenProject", "/p/Oyun")
        self.window.setProperty("mode", "project")
        QTest.qWait(450)
        self.assertEqual(self.find_item("projectName").property("text"), "Oyun")
        self.assertEqual(self.find_item("projectToday").property("text"), "1 sa 20 dk")
        self.assertIn("main · 3", self.find_item("projectState").property("text"))
        self.find_item("projectEntry").setProperty("text", "Menü çiz")
        self.find_item("projectEntry").forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(self.find_item("projectRows").property("count"), 1, "only this project's tasks")
        QTest.qWait(60)
        self.click("projectRow0")
        self.assertTrue(planner.rows[-1]["completed"])
        if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
            self.window.grabWindow().save(f"{folder}/project.png")
        self.click("projectAddonInstall")
        self.assertFalse(self.find_item("projectAddon").isVisible())
        self.click("projectTerminal")
        self.assertEqual(self.window.property("mode"), "")
        self.window.setProperty("mode", "project")
        QTest.qWait(450)
        self.click("projectStart")
        self.assertEqual(project.calls[-1], ("godot", "/p/Oyun"), "without a layout the project's editor opens")

    def test_failed_export_shows_its_error_and_copies_it(self):
        jobs, clips = JobsBoundary(), ClipsBoundary()
        self.engine.rootContext().setContextProperty("prizmaJobs", jobs)
        self.engine.rootContext().setContextProperty("prizmaClips", clips)
        QTest.qWait(50)
        jobs.finished.emit({"id": "godot:1", "title": "Godot dışa aktarma · oyun.apk", "success": False, "error": "a.gd:3 Parse error"})
        self.assertIn("a.gd:3", self.window.property("flashed").toVariant()["text"])
        self.click("activityIsland")
        self.assertIn(("copy", "a.gd:3 Parse error"), clips.calls)

    def test_marked_text_is_translated_and_copied(self):
        class Translator(QObject):
            changed = Signal()
            state, calls = ["", "", ""], []
            available = Property(bool, lambda self: True, constant=True)
            busy = Property(bool, lambda self: False, notify=changed)
            failed = Property(bool, lambda self: False, notify=changed)
            source = Property(str, lambda self: self.state[0], notify=changed)
            result = Property(str, lambda self: self.state[1], notify=changed)
            target = Property(str, lambda self: self.state[2], notify=changed)

            @Slot()
            def translateSelection(self):
                self.state = ["How are you?", "Nasılsın?", "tr"]
                self.changed.emit()

            @Slot(str, str)
            def translate(self, text, target):
                self.calls.append((text, target))

            @Slot()
            def copyResult(self):
                self.calls.append("copy")

            @Slot()
            def forget(self):
                self.calls.append("forget")
        translator = Translator()
        self.engine.rootContext().setContextProperty("prizmaTranslator", translator)
        self.window.openTranslate()
        QTest.qWait(450)
        self.assertEqual(self.find_item("translateSource").property("text"), "How are you?")
        self.assertEqual(self.find_item("translateResult").property("text"), "Nasılsın?")
        if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
            self.window.grabWindow().save(f"{folder}/translate.png")
        self.click("translateTo-de")
        self.assertEqual(translator.calls, [("How are you?", "de")])
        self.click("translateCopy")
        self.assertEqual(self.window.property("mode"), "")
        QTest.qWait(400)
        self.assertEqual(translator.calls[1:], ["copy", "forget"])

    def test_tour_stages_local_choices_and_only_opens_optional_settings(self):
        self.window.setProperty("custom", '{"dockGap":9}')
        self.window.setProperty("tourSeen", False)
        self.window.setProperty("mode", "")
        self.window.offerTour()
        QTest.qWait(350)
        self.assertTrue(self.window.property("tourSeen"))
        before = self.window.property("custom")
        self.click("tourNext")
        self.click("tourTheme-inci")
        self.assertEqual(self.window.property("custom"), before, "selecting a specimen is read-only")
        self.capture("tour-theme-choice")
        self.click("tourThemeApply")
        self.assertEqual(json.loads(self.window.property("custom"))["theme"], "inci")
        self.assertEqual(json.loads(self.window.property("custom"))["dockGap"], 9)
        self.click("tourNext")
        self.click("tourLayout-compact")
        self.assertIsNone(self.look("compactNavigation"))
        self.capture("tour-navigation-choice")
        self.click("tourNext")  # advancing a staged choice is not an apply
        self.assertIsNone(self.look("compactNavigation"))
        self.click("tourBack")
        self.click("tourLayoutApply")
        self.assertTrue(self.look("compactNavigation"))
        self.click("tourNext")
        self.click("tourNext")
        self.assertEqual(self.find_item("tourOption-agent").property("stateCode"), "unsupported")
        self.assertFalse(self.find_item("tourOptionLink-agent").isVisible())
        self.assertIsNone(self.look("wallpaperAccent"))
        self.capture("tour-optional-features")
        self.click("tourOptionLink-wallpaper")
        self.assertEqual(self.window.property("mode"), "appearance")
        self.assertIsNone(self.look("wallpaperAccent"), "settings shortcut must not enable anything")
        self.window.setProperty("mode", "tour")
        QTest.qWait(300)
        self.click("tourNext")
        self.click("tourTheme-gece")
        self.click("tourSkip")
        self.assertEqual(self.window.property("mode"), "")
        self.assertEqual(self.look("theme"), "inci")
        self.window.offerTour()
        self.assertEqual(self.window.property("mode"), "", "first offer stays acknowledged")

    def test_tour_keyboard_choice_can_be_abandoned(self):
        self.window.setProperty("custom", "{}")
        self.window.setProperty("mode", "tour")
        QTest.qWait(350)
        self.find_item("tourPane").forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Right)
        QTest.qWait(100)
        theme = self.find_item("tourTheme-hale")
        theme.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Space)
        QTest.qWait(100)
        self.assertTrue(theme.property("chosen"))
        self.assertIsNone(self.look("theme"))
        self.assertTrue(self.find_item("tourThemeApply").isEnabled())
        QTest.keyClick(self.window, Qt.Key_Escape)
        QTest.qWait(100)
        self.assertEqual(self.window.property("mode"), "")
        self.assertIsNone(self.look("theme"))

    def test_tour_supported_optional_routes_do_not_enable_or_launch(self):
        class Agent(QObject):
            changed = Signal()
            supported = Property(bool, lambda _: True, constant=True)
            blocked = Property(bool, lambda _: False, constant=True)
            enabled = Property(bool, lambda _: False, constant=True)
            status = Property(str, lambda _: "off", constant=True)
            calls = []

            @Slot(result=bool)
            def enable(self):
                self.calls.append("enable")
                return True

        class Tools(QObject):
            clipboardPrivate = Property(bool, lambda _: False, constant=True)
            presentationMode = Property(bool, lambda _: False, constant=True)

        agent, tools = Agent(), Tools()
        self.engine.rootContext().setContextProperty("prizmaAgentControl", agent)
        self.engine.rootContext().setContextProperty("notchTools", tools)
        previous = self.window.property("organizerStore")
        def optional():
            self.window.setProperty("mode", "tour")
            QTest.qWait(250)
            for _ in range(4):
                self.click("tourNext")

        optional()
        self.assertEqual(self.find_item("tourOption-agent").property("stateCode"), "off")
        self.assertTrue(self.find_item("tourOptionLink-agent").isVisible())
        self.click("tourOptionLink-agent")
        self.assertEqual(self.window.property("mode"), "appearance")
        self.assertFalse(self.find_item("localAgentToggle").property("checked"))
        self.assertEqual(agent.calls, [])
        optional()
        self.assertEqual(self.find_item("tourOption-organizer").property("stateCode"), "ready")
        self.click("tourOptionLink-organizer")
        self.assertEqual(self.window.property("mode"), "organizer")
        self.assertIsNone(self.window.findChild(QObject, "desktopOrganizerBoard"))
        self.assertEqual(self.window.property("organizerStore"), previous)
        self.assertEqual(self.desktop.launched, [])
        self.assertEqual(agent.calls, [])

    def test_first_run_tour_never_takes_keyboard_from_fullscreen_or_safe_mode(self):
        previous = self.window.property("tourSeen")
        previous_fullscreen = getattr(self.layouts, "fullscreen", [])
        try:
            self.window.setProperty("tourSeen", False)
            self.window.setProperty("mode", "")
            for outputs in ([self.window.property("outputName")], ["DP-unrelated"]):
                self.layouts.fullscreen = outputs
                self.layouts.fullscreenOutputsChanged.emit()
                QTest.qWait(50)
                self.desktop.keyboard_requests.clear()
                self.window.offerTour()
                self.assertEqual(self.window.property("mode"), "", outputs)
                self.assertFalse(self.window.property("tourSeen"), outputs)
                self.assertFalse(self.window.property("keyboardWanted"), outputs)
                self.assertNotIn(True, self.desktop.keyboard_requests, outputs)
            self.layouts.fullscreen = []
            self.layouts.fullscreenOutputsChanged.emit()
            self.engine.rootContext().setContextProperty("prizmaSafeMode", True)
            QTest.qWait(80)
            self.desktop.keyboard_requests.clear()
            self.window.offerTour()
            self.assertEqual(self.window.property("mode"), "")
            self.assertFalse(self.window.property("tourSeen"))
            self.assertNotIn(True, self.desktop.keyboard_requests)
            self.engine.rootContext().setContextProperty("prizmaSafeMode", False)
            QTest.qWait(80)
            # Blocking the one-shot offer does not rearm an unsolicited tour;
            # the next otherwise eligible offer may still introduce the app.
            self.assertEqual(self.window.property("mode"), "")
            self.assertFalse(self.window.property("tourSeen"))
            self.desktop.keyboard_requests.clear()
            self.window.offerTour()
            self.assertEqual(self.window.property("mode"), "tour")
            self.assertTrue(self.window.property("tourSeen"))
            self.assertTrue(self.window.property("keyboardWanted"))
            self.assertIn(True, self.desktop.keyboard_requests)
        finally:
            self.window.setProperty("mode", "")
            self.window.setProperty("tourSeen", previous)
            self.layouts.fullscreen = previous_fullscreen
            self.layouts.fullscreenOutputsChanged.emit()
            self.engine.rootContext().setContextProperty("prizmaSafeMode", False)

    def test_tour_is_offered_once_and_ends(self):
        self.window.setProperty("tourSeen", False)
        self.window.offerTour()
        self.assertEqual(self.window.property("mode"), "tour")
        QTest.qWait(450)
        first = self.find_item("tourTitle").property("text")
        for step in range(5):
            self.click("tourNext")
            if step == 1 and (folder := os.environ.get("PRIZMA_UI_CAPTURES")):
                self.window.grabWindow().save(f"{folder}/tour.png")
        self.assertNotEqual(self.find_item("tourTitle").property("text"), first)
        self.click("tourNext")
        self.assertEqual(self.window.property("mode"), "")
        self.window.offerTour()
        self.assertEqual(self.window.property("mode"), "")

    def test_icons_change_together_and_one_by_one(self):
        class Packs(QObject):
            changed = Signal()
            brought = Signal("QStringList")
            calls = []
            packs = Property("QVariantList", lambda self: [{"id": "own:Benim", "name": "Benim", "imported": True}], notify=changed)
            busy = Property(bool, lambda self: False, notify=changed)

            @Slot(str, "QStringList", result=str)
            def path(self, pack, names):
                return "/icons/firefox.svg" if pack == "own:Benim" and "firefox" in names else ""

            @Slot(str, result=bool)
            def remove(self, pack):
                self.calls.append(pack)
                return True
        packs = Packs()
        self.engine.rootContext().setContextProperty("prizmaIconPacks", packs)
        self.window.openIcons("", "", "")
        QTest.qWait(450)
        self.assertEqual(self.window.property("dockIconStyle"), "tile")
        self.click("iconPack-windows")
        self.assertEqual(self.window.property("dockIconStyle"), "windows")
        self.click("iconTarget-tab")
        self.click("iconPack-color")
        self.assertEqual(self.window.property("tabIconStyle"), "color")
        if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
            self.window.grabWindow().save(f"{folder}/packs.png")
        self.click("iconTarget-app")
        QTest.qWait(60)
        self.click("iconPack-own:Benim")
        self.assertEqual(self.window.property("appIconPack"), "own:Benim")
        self.window.dropPack("own:Benim")
        self.assertEqual((packs.calls, self.window.property("appIconPack")), (["own:Benim"], ""))
        self.window.setProperty("packTarget", "dock")
        packs.brought.emit(["Benim"])
        self.assertEqual(self.window.property("dockIconStyle"), "own:Benim", "a pack that was brought is put on")
        self.click("iconSingleTab")
        QTest.qWait(60)
        self.click("iconSpot-notes")
        self.click("iconTone3")
        self.click("iconSymbol-bell")
        self.click("iconStyle-circle")
        chosen = self.window.property("iconChoices").toVariant()
        self.assertEqual(chosen, {"notes": {"tone": "#30d158", "symbol": "bell", "style": "circle"}})
        if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
            self.window.grabWindow().save(f"{folder}/icons.png")
        self.click("iconReset")
        self.assertEqual(self.window.property("iconChoices").toVariant(), {})
        self.window.openIcons("app:gimp", "GIMP", "gimp")
        self.assertEqual(self.find_item("iconName").property("text"), "GIMP")
        self.assertFalse(self.find_item("iconSymbols").isVisible(), "programs only take pictures")

    def test_lyrics_follow_the_song(self):
        class Lyrics(QObject):
            changed = Signal()
            asked = []
            lines = Property("QVariantList", lambda self: [{"at": i * 2000, "text": f"Satır {i}"} for i in range(30)], notify=changed)
            state = Property(str, lambda self: "ready", notify=changed)

            @Slot(str, str, "qlonglong")
            def want(self, title, artist, duration):
                self.asked.append((title, artist, duration))
        lyrics = Lyrics()
        self.engine.rootContext().setContextProperty("prizmaLyrics", lyrics)
        self.session.play(title="Yağmurlar", artist="Biri - Topic", brand="youtubemusic", duration=60000, position=9000, canSeek=True,
                          sampledAt=QDateTime.currentMSecsSinceEpoch())
        QTest.qWait(50)
        self.assertEqual(lyrics.asked, [], "nothing is asked while nothing shows it")
        self.window.setProperty("mode", "activity")
        QTest.qWait(700)
        self.assertEqual(lyrics.asked, [("Yağmurlar", "Biri - Topic", 60000)])
        self.assertEqual(self.window.property("lyricIndex"), 4)
        self.assertGreater(self.find_item("popoverSurface").height(), 300)
        QTest.qWait(900)
        self.assertEqual(self.window.property("lyricLine"), "Satır 5", "the next line arrives by itself")
        self.capture("lyrics")
        self.click("lyric6")
        self.assertEqual(self.session.media_requests[-1], 12000)
        self.click("lyricsToggle")
        QTest.qWait(500)
        self.assertLess(self.find_item("popoverSurface").height(), 220)
        self.window.setProperty("mode", "")
        QTest.qWait(400)
        self.window.setProperty("lyricsInIsland", True)
        QTest.qWait(400)
        self.assertTrue(self.find_item("islandTrack").property("text").startswith("Satır"))
        self.capture("lyricsisland")
        self.session.play(title="Kedi videosu", artist="Biri", brand="x", app="firefox", duration=20000)
        QTest.qWait(100)
        self.assertNotIn("Kedi videosu", [song[0] for song in lyrics.asked], "a clip is no song")

    def test_emoji_page_writes_what_was_chosen(self):
        class Emoji(QObject):
            @Slot(str, int, result="QVariantList")
            def find(self, query, group):
                rows = [{"text": t, "name": n} for t, n in (("😀", "gülen"), ("😍", "kalp gözlü"), ("🥳", "parti"), ("😎", "havalı"))] * 12
                return [row for row in rows if query in row["name"]]

        class Clips(QObject):
            texts = []

            @Slot(str)
            def insert(self, text):
                self.texts.append(text)
        class Privacy(QObject):
            clipboardPrivate = Property(bool, lambda self: False, constant=True)
            presentationMode = Property(bool, lambda self: False, constant=True)
        self.keep = Emoji(), Clips(), Privacy()
        self.engine.rootContext().setContextProperty("notchTools", self.keep[2])
        self.engine.rootContext().setContextProperty("prizmaEmoji", self.keep[0])
        self.engine.rootContext().setContextProperty("prizmaClips", self.keep[1])
        self.window.setProperty("recentEmoji", [])
        QMetaObject.invokeMethod(self.window, "openEmoji")
        QTest.qWait(600)
        self.assertEqual(self.window.property("mode"), "emoji")
        self.capture("emoji")
        for key in (Qt.Key_K, Qt.Key_A, Qt.Key_L, Qt.Key_P):
            QTest.keyClick(self.window, key)
        QTest.qWait(80)
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(self.keep[1].texts, ["😍"])
        self.assertEqual(self.window.property("mode"), "")
        self.assertEqual(self.window.property("recentEmoji").toVariant(), ["😍"])

    def test_emoji_favorites_pin_unpin_only_exact_catalog_and_preserve_private_recents(self):
        rows = [{"text":"😀","name":"gülen"},{"text":"😍","name":"kalp gözlü"},{"text":"→","name":"sağ ok"}]
        class Emoji(QObject):
            @Slot(str,int,result="QVariantList")
            def find(self,query,group):
                return [row for row in rows if query in row["name"] and (group==0 or group==10 and row["text"]=="→" or group!=10 and row["text"]!="→")]
            @Slot(str,result="QVariantMap")
            def exact(self,text):
                return next((row for row in rows if row["text"]==text),{})
        class Clips(QObject):
            def __init__(self):
                super().__init__()
                self.inserted=[]
            @Slot(str)
            def insert(self,text):
                self.inserted.append(text)
        class Privacy(QObject):
            changed=Signal()
            private=False
            presenting=False
            clipboardPrivate=Property(bool,lambda self:self.private,notify=changed)
            presentationMode=Property(bool,lambda self:self.presenting,notify=changed)
        emoji,clips,privacy=Emoji(),Clips(),Privacy()
        self.engine.rootContext().setContextProperty("prizmaEmoji",emoji)
        self.engine.rootContext().setContextProperty("prizmaClips",clips)
        self.engine.rootContext().setContextProperty("notchTools",privacy)
        original_store=self.window.property("favoriteEmojiStore")
        original_recent=self.window.property("recentEmoji")
        original_recent=original_recent.toVariant() if isinstance(original_recent,QJSValue) else original_recent
        def stored(): return json.loads(self.window.property("favoriteEmojiStore"))
        def recents():
            value=self.window.property("recentEmoji")
            return value.toVariant() if isinstance(value,QJSValue) else value
        try:
            self.window.setProperty("favoriteEmojiStore","[]")
            self.window.setProperty("recentEmoji",["arbitrary text","😍"])
            self.window.openEmoji()
            QTest.qWait(350)
            page=self.find_item("emojiPane")
            grid=self.find_item("emojiGrid")
            self.assertEqual(page.property("group"),-1,"existing recents remain the initial category")
            self.assertEqual(grid.property("count"),1)
            self.click("emojiGroup1")
            field=self.find_item("emojiFilter")
            field.setProperty("text","kalp")
            QTest.qWait(80)
            self.assertEqual(grid.property("count"),1)
            self.click("emojiFavoriteToggle")
            self.assertEqual(stored(),["😍"])
            self.assertEqual(clips.inserted,[],"pin does not insert, copy or close the palette")
            self.assertEqual(self.window.property("mode"),"emoji")
            self.assertEqual(recents(),["arbitrary text","😍"],"pin never mutates even an imported recent preference")
            field.setProperty("text","gülen")
            field.forceActiveFocus()
            QTest.qWait(60)
            QTest.keyClick(self.window,Qt.Key_D,Qt.ControlModifier)
            QTest.qWait(80)
            self.assertEqual(stored(),["😍","😀"])
            self.assertEqual(clips.inserted,[])
            fav=self.find_item("emojiGroup-2")
            self.assertNotEqual(fav.property("focusPolicy"),Qt.NoFocus)
            fav.forceActiveFocus()
            QTest.keyClick(self.window,Qt.Key_Space)
            QTest.qWait(120)
            self.assertEqual(page.property("group"),-2)
            self.assertEqual(grid.property("count"),2)
            self.capture("emoji-favorites")
            self.click("emojiFavoriteToggle")
            self.assertEqual(stored(),["😀"])
            self.assertEqual(clips.inserted,[])
            self.assertEqual(grid.property("count"),1)
            self.click("emoji0")
            self.assertEqual(clips.inserted,["😀"],"ordinary selected insertion is unchanged")
            self.assertEqual(self.window.property("mode"),"")
            self.assertEqual(recents(),["😀","😍"])
            self.window.openEmoji()
            QTest.qWait(300)
            self.click("emojiGroup-2")
            page=self.find_item("emojiPane")
            grid=self.find_item("emojiGrid")
            self.assertEqual(grid.property("count"),1,"favorites survive reopening")
            self.assertEqual(stored(),["😀"])
            # Imported arbitrary values can never be displayed or activated.
            self.window.setProperty("favoriteEmojiStore",json.dumps(["arbitrary text","😀"]))
            QTest.qWait(100)
            self.assertEqual(grid.property("count"),1)
            self.assertFalse(self.window.toggleFavoriteEmoji("arbitrary text"))
            self.assertEqual(clips.inserted,["😀"])
            self.window.setProperty("favoriteEmojiStore","malformed")
            QTest.qWait(80)
            self.assertEqual(grid.property("count"),0)
            self.click("emojiFavoriteReset")
            self.assertEqual(stored(),[])
            self.assertEqual(clips.inserted,["😀"])
            self.click("emojiGroup1")
            self.click("emojiFavoriteToggle")
            favorite_before=stored()
            recent_before=recents()
            self.click("emojiGroup-2")
            privacy.private=True
            privacy.changed.emit()
            QTest.qWait(100)
            groups=page.property("groups")
            groups=groups.toVariant() if isinstance(groups,QJSValue) else groups
            self.assertNotIn(-1,[row[0] for row in groups])
            self.assertNotIn(-2,[row[0] for row in groups])
            self.assertEqual(page.property("group"),1)
            self.assertFalse(self.find_item("emojiFavoriteToggle").isVisible())
            self.assertFalse(self.window.toggleFavoriteEmoji("😍"))
            self.click("emoji0")
            self.assertEqual(clips.inserted,["😀","😀"],"private explicit symbol insertion remains available")
            self.assertEqual(recents(),recent_before,"private insertion does not persist recent history")
            self.assertEqual(stored(),favorite_before)
            self.window.openEmoji()
            QTest.qWait(350)
            self.assertEqual(self.find_item("emojiPane").property("group"),1)
            privacy.private=False
            privacy.changed.emit()
            QTest.qWait(80)
            privacy.presenting=True
            privacy.changed.emit()
            QTest.qWait(200)
            self.assertNotEqual(self.window.property("mode"),"emoji")
            self.assertFalse(self.window.toggleFavoriteEmoji("😍"))
            self.assertEqual(stored(),favorite_before)
        finally:
            self.window.setProperty("favoriteEmojiStore",original_store)
            self.window.setProperty("recentEmoji",original_recent)

    def test_release_metadata_freshness_error_and_configured_link_ui(self):
        now = QDateTime.currentMSecsSinceEpoch()
        class Release(QObject):
            changed = Signal()
            status = "idle"
            failure = ""
            last = 0
            success = 0
            checks = 0
            opens = 0
            state = Property(str, lambda self: self.status, notify=changed)
            currentVersion = Property(str, lambda self: "1.2.3", constant=True)
            latestVersion = Property(str, lambda self: "1.2.4" if self.status == "available" else "", notify=changed)
            notes = Property(str, lambda self: "<b>Plain note</b> https://untrusted.invalid/" if self.status == "available" else "", notify=changed)
            sourceHost = Property(str, lambda self: "metadata.example.invalid", constant=True)
            pageHost = Property(str, lambda self: "official.example.invalid", constant=True)
            releasePageUrl = Property(str, lambda self: "https://official.example.invalid/releases" if self.status == "available" else "", notify=changed)
            errorKind = Property(str, lambda self: self.failure, notify=changed)
            lastCheckedAt = Property("qlonglong", lambda self: self.last, notify=changed)
            lastSuccessAt = Property("qlonglong", lambda self: self.success, notify=changed)
            @Slot()
            def check(self):
                self.checks += 1
                self.status = "checking"
                self.changed.emit()
            @Slot(result=bool)
            def openRelease(self):
                if self.status != "available": return False
                self.opens += 1
                return True
            def finish(self, status, error=""):
                self.status, self.failure, self.last = status, error, now
                if status == "available": self.success = now
                self.changed.emit()
        class Privacy(QObject):
            changed = Signal()
            private = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: False, constant=True)
        release, clips, privacy = Release(), ClipsBoundary(), Privacy()
        self.engine.rootContext().setContextProperty("prizmaReleaseUpdates", release)
        self.engine.rootContext().setContextProperty("prizmaClips", clips)
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.window.setProperty("mode", "updates")
        QTest.qWait(350)
        self.assertEqual(release.checks, 0, "opening updates never fetches Prizma metadata")
        self.assertFalse(self.find_item("prizmaReleaseOpen").isVisible())
        self.click("prizmaReleaseCheck")
        self.assertEqual(release.checks, 1)
        self.assertFalse(self.find_item("prizmaReleaseCheck").isEnabled())
        release.finish("available")
        QTest.qWait(150)
        self.assertTrue(self.find_item("prizmaReleaseCheckTime").isVisible())
        self.assertIn("official.example.invalid", self.find_item("prizmaReleasePageHost").property("text"))
        self.assertIn("<b>Plain note</b>", self.find_item("prizmaReleaseNotesText").property("text"))
        self.click("prizmaReleaseCopy")
        self.assertEqual(clips.calls, [("copy", "https://official.example.invalid/releases")])
        self.click("prizmaReleaseOpen")
        self.assertEqual(release.opens, 1)
        self.capture("release-freshness-available")
        privacy.private = True
        privacy.changed.emit()
        QTest.qWait(60)
        self.assertFalse(self.find_item("prizmaReleaseCopy").isEnabled())
        privacy.private = False
        privacy.changed.emit()
        release.finish("stale")
        QTest.qWait(100)
        self.assertFalse(self.find_item("prizmaReleaseNotes").isVisible())
        self.assertFalse(self.find_item("prizmaReleaseCopy").isVisible())
        self.assertFalse(self.find_item("prizmaReleaseOpen").isVisible())
        self.assertTrue(self.find_item("prizmaReleaseCheck").isEnabled())
        self.assertEqual(release.checks, 1, "expiry never triggers a network check")
        self.assertIn(self.find_item("prizmaReleaseStatus").property("text"), ("Sürüm bilgisi eskidi. Yeniden kontrol et.", "Release information is stale. Check again."))
        self.click("prizmaReleaseCheck")
        release.finish("error", "network")
        QTest.qWait(100)
        self.assertIn(self.find_item("prizmaReleaseStatus").property("text"), ("Sürüm kaynağına ulaşılamadı.", "Could not reach the release source."))
        detail = self.find_item("prizmaReleaseCheckTime").property("text")
        self.assertTrue("Son geçerli bilgi" in detail or "Last valid information" in detail)
        self.assertFalse(self.find_item("prizmaReleaseOpen").isVisible())
        release.finish("error", "tls")
        QTest.qWait(80)
        self.assertIn(self.find_item("prizmaReleaseStatus").property("text"), ("Güvenli sürüm bağlantısı kurulamadı.", "Could not establish a secure release connection."))
        self.assertEqual(release.opens, 1)
        self.assertEqual(release.checks, 2)
        self.assertEqual(len(clips.calls), 1)

    def test_updates_page_and_game_panel(self):
        class Updates(QObject):
            changed = Signal()
            calls = []
            available = Property(bool, lambda self: True, constant=True)
            busy = Property(bool, lambda self: False, notify=changed)
            failed = Property(bool, lambda self: False, notify=changed)
            restartNeeded = Property(bool, lambda self: True, notify=changed)
            checkedAt = Property("qlonglong", lambda self: 5, notify=changed)
            count = Property(int, lambda self: 2, notify=changed)
            packages = Property("QVariantList", lambda self: [{"name": "linux-cachyos", "from": "7.4.0-1", "to": "7.4.1-1", "aur": False},
                                                              {"name": "brave-bin", "from": "1.80", "to": "1.81", "aur": True}], notify=changed)

            @Slot(bool)
            def check(self, force):
                self.calls.append(force)

            @Slot(result=bool)
            def upgrade(self):
                self.calls.append("upgrade")
                return True

        class Game(QObject):
            changed = Signal()
            held = []
            fps = False
            look = False
            active = Property(bool, lambda self: False, notify=changed)
            manual = Property(bool, lambda self: False, notify=changed)
            graphics = Property("QVariantMap", lambda self: {"use": 88, "temperature": 71, "memory": 5120, "memoryTotal": 8188}, notify=changed)

            def set_fps(self, value):
                self.fps = value
                self.changed.emit()
            showsFps = Property(bool, lambda self: self.fps, set_fps, notify=changed)
            watching = Property(bool, lambda self: self.look, lambda self, value: setattr(self, "look", value), notify=changed)

            @Slot(bool)
            def hold(self, held):
                self.held.append(held)
        updates, game = self.keep = Updates(), Game()
        self.engine.rootContext().setContextProperty("prizmaUpdates", updates)
        self.engine.rootContext().setContextProperty("prizmaGame", game)
        self.window.setProperty("mode", "updates")
        QTest.qWait(600)
        self.capture("updates")
        self.assertEqual(updates.calls, [False])
        self.click("updatesInstall")
        self.assertEqual(updates.calls, [False, "upgrade"])
        self.window.setProperty("mode", "game")
        QTest.qWait(600)
        self.capture("game")
        self.assertEqual((game.held, game.look), ([True], True))
        self.click("gameFps")
        self.assertTrue(game.fps)
        self.window.setProperty("mode", "")
        QTest.qWait(600)
        self.assertEqual((game.held, game.look), ([True, False], False), "the card is left alone once the page is closed")

    def test_dock_widgets_can_be_added(self):
        self.session.readings = dict(self.session.readings, cpuTemp=67, gpuTemp=52, rxBytesPerSecond=1572864, txBytesPerSecond=2048)
        self.session.metricsChanged.emit()
        dock = self.dock_window()
        dock.show()
        QTest.qWait(150)

        def shown(name):
            return dock.findChild(QObject, name).property("visible")
        self.window.setProperty("dockAddedParts", "")
        self.assertFalse(shown("dockNetwork") or shown("dockHeat") or shown("dockLoad"))
        for part in ("network", "heat", "load"):
            QMetaObject.invokeMethod(self.window, "setDockPart", Q_ARG("QVariant", part), Q_ARG("QVariant", True))
        QTest.qWait(150)
        dock.setProperty("availableWidth", 1200)
        QTest.qWait(150)
        self.assertTrue(shown("dockNetwork") and shown("dockHeat") and shown("dockLoad"))
        if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
            QTest.qWait(500)
            dock.grabWindow().save(f"{folder}/dockwidgets.png")
        QMetaObject.invokeMethod(self.window, "setDockPart", Q_ARG("QVariant", "heat"), Q_ARG("QVariant", False))
        QTest.qWait(80)
        self.assertFalse(shown("dockHeat"))
        self.assertTrue(shown("dockNetwork"))
        self.assertEqual(self.window.property("dockHiddenParts"), "", "added ones are kept apart from removed ones")
        dock.close()

    def test_dock_icons_form_a_folder(self):
        self.window.setProperty("dockFolders", [])
        self.desktop.pins = ["a.desktop", "b.desktop", "c.desktop", "d.desktop"]
        self.layouts.extra_windows = [{"id": "w1", "app": "b", "title": "Bir", "output": "DP-1"}]
        dock = self.dock_window()
        dock.show()
        QTest.qWait(250)

        def entries():
            found = []

            def walk(item):
                for child in item.childItems():
                    if child.objectName().startswith("dockEntry-"):
                        found.append(child)
                    walk(child)
            walk(dock.contentItem())
            return sorted(found, key=lambda item: item.mapToScene(QPointF(0, 0)).x())

        def names():
            return [item.objectName().removeprefix("dockEntry-") for item in entries()]

        def drag(index, steps, rest):
            item = entries()[index]
            start = item.mapToScene(QPointF(item.width() / 2, item.height() / 2)).toPoint()
            distance = round(steps * dock.property("buttonStride"))
            QTest.mousePress(dock, Qt.LeftButton, Qt.NoModifier, start)
            for step in range(1, 9):
                QTest.mouseMove(dock, start + QPoint(round(distance * step / 8), 0), 12)
            QTest.qWait(rest)
            if rest:
                self.grab(dock, "folding")
            QTest.mouseRelease(dock, Qt.LeftButton, Qt.NoModifier, start + QPoint(distance, 0))
            QTest.qWait(200)
        self.assertEqual(names()[:4], self.desktop.pins)
        self.assertEqual(len(names()), len(set(names())))
        drag(0, 1, 0)
        self.assertEqual(names()[:3], ["b.desktop", "a.desktop", "c.desktop"], "a quick drag still sorts")
        drag(0, 1, 900)
        folder = names()[0]
        self.assertTrue(folder.startswith("folder-"), names())
        self.assertEqual(names()[1:3], ["c.desktop", "d.desktop"])
        self.assertEqual(self.desktop.pins, ["a.desktop", "b.desktop", "c.desktop", "d.desktop"])
        self.assertNotIn("b", names()[3:], "the window of a program in a folder has no icon of its own")
        drag(1, -0.5, 500)
        self.assertEqual(names()[:2], [folder, "d.desktop"])
        drag(0, 1, 0)
        self.assertEqual(names()[:2], ["d.desktop", folder], "a folder moves as a whole")
        self.assertEqual(self.desktop.pins, ["d.desktop", "a.desktop", "b.desktop", "c.desktop"])
        self.grab(dock, "folderbar")
        item = entries()[1]
        QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier, item.mapToScene(QPointF(item.width() / 2, item.height() / 2)).toPoint())
        QTest.qWait(350)
        popup = dock.findChild(QObject, "dockFolder")
        self.assertTrue(popup.property("visible"))
        content = popup.property("contentItem")
        self.grab(content.window(), "folder")

        def member(name):
            def walk(item):
                for child in item.childItems():
                    yield child
                    yield from walk(child)
            return next(child for child in walk(content) if child.objectName() == name)
        title = member("dockFolderName")
        title.setProperty("text", "Oyunlar")
        target = member("dockFolderApp-a.desktop")
        QTest.mouseClick(content.window(), Qt.LeftButton, Qt.NoModifier, target.mapToScene(QPointF(20, 40)).toPoint())
        QTest.qWait(250)
        self.assertEqual(self.desktop.launched, ["a.desktop"])
        self.assertFalse(popup.property("visible"))
        self.assertEqual(entries()[1].property("text"), "Oyunlar")
        for app in ("a.desktop", "b.desktop"):
            QMetaObject.invokeMethod(dock, "takeOut", Q_ARG("QVariant", folder), Q_ARG("QVariant", app))
        QTest.qWait(150)
        self.assertEqual(names()[:4], self.desktop.pins, "one program alone needs no folder")
        self.window.setProperty("dockFolders", [])

    def look(self, key):
        return self.window.property("customized").toVariant().get(key)

    def wear_design(self, design):
        self.window.setProperty("mode", "appearance")
        QTest.qWait(400)
        self.click("theme-" + design)
        self.assertEqual(json.loads(self.window.property("custom")).get("theme"), design)

    def capture_design(self, design):
        """Every page in one design, for looking at; and none may complain."""
        for page in ("overview", "activity", "sessions", "clipboard", "controls", "record", "appearance", "calendar", "metrics", "tools", "search"):
            self.window.setProperty("mode", page)
            QTest.qWait(420 if "PRIZMA_UI_CAPTURES" in os.environ else 60)
            self.capture(f"{design}-{page}")
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        dock.show()
        QTest.qWait(200)
        if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
            dock.grabWindow().save(f"{folder}/{design}-dock.png")
            popup = dock.findChild(QObject, "dockQuickPopup")
            popup.open()
            QTest.qWait(700)
            popup.property("contentItem").window().grabWindow().save(f"{folder}/{design}-start.png")
            popup.close()
        dock.close()
        dock.deleteLater()

    def test_vitray_colours_every_page_and_can_be_taken_off(self):
        self.wear_design("vitray")
        self.window.setProperty("mode", "overview")
        QTest.qWait(400)
        self.assertEqual(self.find_item("overviewGreeting").property("color").name(), "#5b2a6e")
        self.assertEqual(self.window.property("accent").name(), "#f2c14e")
        # One corner for every surface on the desktop and one for everything inside it, on every page and while pages open.
        island = self.find_item("activityIsland")
        def corners(item, found):
            for child in item.childItems():
                if not child.isVisible() or child.opacity() == 0:
                    continue
                # A gallery specimen deliberately shows the advertised theme's
                # corners, not the worn theme. Its own structural test asserts
                # this; all actual controls/surfaces below remain checked.
                if child.objectName().startswith(("themePreview-", "themeImportCurrent-", "themeImportCandidate-", "intentCurrent-", "intentCandidate-")):
                    continue
                radius = child.property("radius")
                small = min(child.width(), child.height())
                if isinstance(radius, (int, float)) and small >= 24 and child.inherits("QQuickRectangle"):
                    halo = child.property("outset") is not None
                    if not halo and round(radius, 1) not in (0, 6, 11, 12, 10) and radius < small / 2 - 0.1:
                        found.add((self.window.property("mode"), child.metaObject().className(), round(child.width()), round(child.height()), round(radius, 1)))
                corners(child, found)
        odd = set()
        for page in ("overview", "activity", "sessions", "tools", "clipboard", "notes", "controls", "system", "record", "phone", "call", "appearance",
                     "calendar", "metrics", "mixer", "battery", "search", "windows", "icons", "wallpapers", "tokens", "day", "downloads", "disk"):
            self.window.setProperty("mode", page)
            for _ in range(3):
                QTest.qWait(40)
                self.assertEqual(island.property("radius"), 12, page + " opens with the same corners")
            QTest.qWait(250)
            corners(self.window.contentItem(), odd)
        self.assertEqual(odd, set())
        self.window.setProperty("mode", "")
        QTest.qWait(400)
        self.assertEqual(island.property("radius"), 12, "also when it is closed")
        self.capture_design("vitray")
        self.window.setProperty("mode", "appearance")
        QTest.qWait(400)
        self.click("theme-klasik")
        self.assertNotIn("theme", json.loads(self.window.property("custom") or "{}"))
        self.window.setProperty("mode", "overview")
        QTest.qWait(400)
        self.assertEqual(self.find_item("overviewGreeting").property("color").alpha(), 0)

    def test_tayf_writes_its_tabs_and_slides_to_the_open_one(self):
        self.wear_design("tayf")
        self.capture_design("tayf")
        for page in ("activity", "call", "sites", "system", "appearance"):
            self.window.setProperty("mode", "overview")
            QTest.qWait(350)
            row = self.find_item("tabWords")
            if page != "appearance":  # Slid there first, as with the wheel.
                row.setProperty("contentX", 0 if page in ("activity", "sites") else row.property("contentWidth") - row.width())
            self.click("notchTab-" + page)
            self.assertEqual(self.window.property("mode"), page)
            QTest.qWait(350)
            if page != "appearance":
                word = self.find_item("notchTab-" + page)
                left = word.mapToItem(row, QPointF(0, 0)).x()
                self.assertTrue(-1 <= left and left + word.width() <= row.width() + 1, page + " is in view")

    def test_frosted_glass_lets_through_everywhere(self):
        self.wear_design("buzlu")
        self.window.setProperty("mode", "overview")
        QTest.qWait(400)
        card = self.find_item("overviewMedia")
        self.assertLess(card.property("color").alpha(), 128, "cards are clear too")
        self.capture_design("buzlu")
        self.window.setGlassPreference("blurBehind", 0)
        self.assertFalse(self.window.property("blurEnabled"))

    def test_neon_can_be_worn_on_every_page(self):
        self.wear_design("neon")
        self.capture_design("neon")

    def test_evening_can_be_worn_on_every_page(self):
        self.wear_design("aksam")
        self.capture_design("aksam")

    def test_plain_can_be_worn_on_every_page(self):
        self.wear_design("sade")
        self.capture_design("sade")

    def test_kesme_can_be_worn_on_every_page(self):
        self.wear_design("kesme")
        self.capture_design("kesme")
        self.window.setProperty("mode", "")
        QTest.qWait(500)
        self.capture("kesme-closed")
        self.assertEqual(self.window.property("accent").name(), "#dfe7f5")

    def test_support_is_asked_for_at_most_once_a_day_and_can_be_silenced(self):
        day = 24 * 3600 * 1000
        def ask(now):
            return self.window.remindSupport(float(now))
        start = 1_800_000_000_000
        self.assertFalse(ask(start), "not on the first day")
        self.assertFalse(ask(start + day - 1))
        self.window.setProperty("mode", "overview")
        self.assertFalse(ask(start + day), "not while a page is open")
        self.window.setProperty("mode", "")
        QTest.qWait(400)
        self.assertTrue(ask(start + day))
        self.assertFalse(ask(start + day + 3600 * 1000), "once a day")
        QTest.qWait(300)
        self.capture("support-message")
        self.click("activityButton")
        self.assertEqual(self.window.property("mode"), "appearance", "the message leads to the settings")
        QTest.qWait(400)
        self.assertTrue(self.find_item("supportStar").isVisible())
        self.assertFalse(self.find_item("supportDonate").isVisible(), "no donating before there is an address")
        self.capture("support")
        self.click("supportReminders")
        self.window.setProperty("mode", "")
        QTest.qWait(400)
        self.assertFalse(ask(start + 5 * day))

    def test_values_can_be_customized_and_put_back(self):
        self.window.setProperty("custom", "{}")
        self.window.setProperty("mode", "appearance")
        QTest.qWait(450)
        self.click("colour-accent-1")
        self.assertEqual(self.window.property("accent").name(), "#30d158")
        self.click("colour-ground-2")
        self.capture("custom0")
        self.click("settingsSection1")
        self.click("tabPick-sites")
        self.click("tabHide")
        self.assertEqual(self.look("tabsHidden"), "sites")
        self.click("tabPick-phone")
        self.click("tabLeft")
        order = [tab["mode"] for tab in self.window.property("shownTabs").toVariant()]
        self.assertNotIn("sites", order)
        self.assertLess(order.index("phone"), order.index("record"))
        self.assertEqual(order[-1], "appearance")
        self.capture("custom1")
        QMetaObject.invokeMethod(self.window, "customize", Q_ARG("QVariant", "clock12"), Q_ARG("QVariant", True))
        self.assertIn("M", str(self.window.timeText(None)))
        QMetaObject.invokeMethod(self.window, "customize", Q_ARG("QVariant", "leaveDelay"), Q_ARG("QVariant", 999999))
        self.assertEqual(self.look("leaveDelay"), 3000, "values stay within reason")
        QMetaObject.invokeMethod(self.window, "customize", Q_ARG("QVariant", "nonsense"), Q_ARG("QVariant", 1))
        self.assertIsNone(self.look("nonsense"))
        dock = self.dock_window()
        dock.show()
        QTest.qWait(150)
        wide = dock.width()
        for key, value in (("dockGap", 14), ("dockPlace", "left"), ("dockApps", False), ("dockOpacity", 40), ("dockIcon", 36)):
            QMetaObject.invokeMethod(self.window, "customize", Q_ARG("QVariant", key), Q_ARG("QVariant", value))
        QTest.qWait(250)
        self.grab(dock, "customdock")
        self.assertNotEqual(dock.width(), wide)
        self.assertEqual(dock.property("place"), "left")
        self.assertFalse(dock.findChild(QObject, "dockApps").property("visible"))
        for index in (2, 4, 5):
            self.click(f"settingsSection{index}")
            QTest.qWait(80)
            self.capture(f"custom{index}")
        self.window.setProperty("custom", "broken")
        QTest.qWait(100)
        self.assertEqual(self.window.property("customized").toVariant(), {})
        self.window.setProperty("custom", "{}")

    def test_remember_screen_setting_is_optional(self):
        QMetaObject.invokeMethod(self.window, "openSettings", Q_ARG("QVariant", 3))
        QTest.qWait(450)
        self.assertFalse(self.layouts.remember)
        self.click("rememberScreens")
        self.assertTrue(self.layouts.remember)
        self.click("rememberScreens")
        self.assertFalse(self.layouts.remember)

    def test_narrow_capability_and_shortcut_labels_remain_readable_at_large_text(self):
        self.window.setWidth(312)
        self.window.setProperty("language","tr")
        self.window.setProperty("reducedMotion",True)
        self.desktop.shortcut_report = [
            {"id":"command-palette","sequences":["Ctrl+Space","Meta+K","Ctrl+Alt+Shift+F12"]},
            {"id":"clipboard-history","sequences":["Meta+K"]}]
        problems = []
        def check_text(item):
            for child in item.childItems():
                value = child.property("text")
                if child.isVisible() and isinstance(value,str) and value and child.property("truncated") is not None:
                    if child.property("truncated") or child.property("contentHeight") > child.height() + 1:
                        problems.append((theme, item.objectName(), value, child.width(), child.height()))
                check_text(child)
        for theme in ("klasik","inci","buzlu"):
            self.window.setProperty("custom",json.dumps({"theme":theme,"textSize":120}))
            self.window.setProperty("mode","appearance")
            QTest.qWait(250)
            self.click("settingsSection3")
            toggle=self.find_item("capabilitiesToggle")
            if not toggle.parentItem().property("expanded"):
                self.click("capabilitiesToggle")
            self.assertTrue(self.find_item("capability-remoteCatalog").isVisible())
            for key in ("dockProfiles","calendarEdit","remoteCatalog","agents"):
                check_text(self.find_item("capability-"+key))
            row=self.find_item("capability-remoteCatalog")
            view=row.parentItem()
            while view is not None and view.property("contentY") is None: view=view.parentItem()
            top=row.mapToItem(view,QPointF(0,0)).y()
            view.setProperty("contentY",max(0,min(view.property("contentHeight")-view.height(),view.property("contentY")+top-view.height()/2)))
            QTest.qWait(80)
            self.capture("capability-large-text-"+theme)
            self.click("settingsSection8")
            QTest.qWait(100)
            for key in ("command-palette","clipboard-history","snip"):
                check_text(self.find_item("shortcutRow-"+key))
            self.capture("shortcut-large-text-"+theme)
        self.assertEqual(problems, [], problems)
        self.assertEqual(self.desktop.settings_opened, [])

    def test_platform_capabilities_report_live_state_without_performing_actions(self):
        self.window.setProperty("mode", "appearance")
        QTest.qWait(350)
        self.click("settingsSection3")
        self.click("capabilitiesToggle")
        resume=self.find_item("capability-resume")
        desktop=self.find_item("capability-desktop")
        self.assertEqual(resume.property("stateCode"),"off")
        self.assertEqual(desktop.property("stateCode"),"unavailable")
        self.assertEqual(self.find_item("capability-remoteCatalog").property("stateCode"),"unsupported")
        self.assertEqual(self.find_item("capability-calendar").property("stateCode"),"unsupported")
        self.assertEqual(self.find_item("capability-calendarEdit").property("stateCode"),"unsupported")
        self.layouts.resume_opt_in=True
        self.layouts.resumeChanged.emit()
        self.layouts.desktop_supported=True
        self.layouts.showDesktopCapabilityChanged.emit()
        QTest.qWait(100)
        self.assertEqual(self.find_item("capability-resume").property("stateCode"),"ready")
        self.assertEqual(self.find_item("capability-desktop").property("stateCode"),"ready")
        self.assertEqual(self.layouts.desktop_toggle_calls,0)
        self.assertEqual(self.layouts.resume_actions,[])
        self.desktop.native = True
        self.desktop.nativeShellChanged.emit()
        self.layouts.native_tile_example = True
        self.layouts.tilePreviewChanged.emit()
        QTest.qWait(100)
        self.assertEqual(self.find_item("capability-tile").property("stateCode"), "preview")
        self.assertEqual(self.find_item("capability-capture").property("stateCode"), "unsupported")
        self.assertEqual(self.find_item("capability-agents").property("stateCode"), "unsupported")
        self.assertEqual(self.desktop.settings_opened, [], "status view must not open system settings")

    def test_platform_capabilities_new_local_and_remote_rows_never_probe_or_write(self):
        class Catalog(QObject):
            changed = Signal()
            status = "disabled"
            checks = 0
            state = Property(str, lambda self: self.status, notify=changed)
            @Slot()
            def check(self): self.checks += 1
        class Planner(PlannerBoundary):
            calls = []
            @Slot(QUrl, result="QVariantMap")
            def previewIcs(self, _url): self.calls.append("import"); return {}
            @Slot(QUrl, str, result="QVariantMap")
            def previewLabeledIcs(self, _url, _label): self.calls.append("label"); return {}
            @Slot(str, result=int)
            def confirmIcs(self, _token): self.calls.append("confirm"); return 0
            @Slot(str)
            def cancelIcs(self, _token): self.calls.append("cancel import")
            @Slot(str, result="QVariantMap")
            def reviewLocalEvent(self, _id): self.calls.append("review"); return {}
            @Slot(str,str,str,str,str,str,result=str)
            def updateLocalEvent(self, *_args): self.calls.append("edit"); return ""
            @Slot(str)
            def cancelLocalEventEdit(self, _token): self.calls.append("cancel")
        class Privacy(QObject):
            changed = Signal()
            private = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: False, constant=True)
        catalog, planner, privacy = Catalog(), Planner(), Privacy()
        self.engine.rootContext().setContextProperty("prizmaRemoteThemeCatalog", catalog)
        self.engine.rootContext().setContextProperty("prizmaPlanner", planner)
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.window.setProperty("widgetPackStore", "[]")
        self.window.setProperty("dockOutputProfileStore", "")
        self.desktop.set_outputs([screen.name() for screen in self.app.screens()])
        self.window.setProperty("settingsSection", 3)
        self.window.setProperty("mode", "appearance")
        QTest.qWait(300)
        self.click("capabilitiesToggle")
        def state(name): return self.find_item("capability-" + name).property("stateCode")
        self.assertEqual(state("remoteCatalog"), "off")
        self.assertEqual(state("calendar"), "local")
        self.assertEqual(state("calendarEdit"), "local")
        self.assertEqual(state("widgetPacks"), "local")
        targets = self.window.property("dockOutputTargets").toVariant()
        self.assertEqual(state("dockProfiles"), "local" if targets else "unavailable")
        for status, expected in [("idle","unknown"),("checking","checking"),("error","unavailable"),("ready","ready")]:
            catalog.status = status
            catalog.changed.emit()
            QTest.qWait(30)
            self.assertEqual(state("remoteCatalog"), expected)
        self.window.setProperty("widgetPackStore", "{broken")
        self.assertEqual(state("widgetPacks"), "unavailable")
        self.assertEqual(self.window.property("widgetPackStore"), "{broken")
        self.window.setProperty("widgetPackStore", "[]")
        self.desktop.native=True
        self.desktop.nativeShellChanged.emit()
        QTest.qWait(30)
        self.assertEqual(state("dockProfiles"), "preview" if targets else "unavailable")
        self.desktop.fixture_island=True
        self.desktop.shellModeChanged.emit()
        QTest.qWait(30)
        self.assertEqual(state("dockProfiles"), "unsupported")
        privacy.private=True
        privacy.changed.emit()
        QTest.qWait(30)
        for name in ("remoteCatalog","calendar","calendarEdit","widgetPacks"):
            self.assertEqual(state(name),"private")
        self.assertEqual(planner.calls, [])
        self.assertEqual(catalog.checks, 0)
        self.assertEqual(self.desktop.settings_opened, [])
        self.assertEqual(self.window.property("dockOutputProfileStore"), "")

    def test_integration_summary_explicit_sanitized_copy_no_probe_and_private_clear(self):
        now=QDateTime.currentMSecsSinceEpoch()
        raw="SECRET https://private.example/path /home/alp/credential password=private"
        self.overview.integration_checks={
            "chromium":"present","chromiumHost":"listening","firefox":"missing","firefoxHost":"stopped",
            "kate":True,"kateConnection":"no-response","path":raw,"url":raw,"title":raw}
        self.overview.integration_observations={
            "staticAt":now-1000,"kateAt":now-1000,"browserReplyAt":now-1000,
            "browserReplies":{"chrome":"replied","chromium":"no-endpoint","firefox":"no-reply"},
            "hosts":[raw],"count":999,"secret":raw}
        self.overview.integrationChecksChanged.emit()
        self.overview.integrationObservationsChanged.emit()

        class DiagnosticStudio(QObject):
            obsChanged=Signal()
            connection="auth-failed"
            obsConnection=Property(str,lambda self:self.connection,notify=obsChanged)
            obsReady=Property(bool,lambda self:False,notify=obsChanged)
            obsConnectionAt=Property("qlonglong",lambda self:now-1000,notify=obsChanged)
            obsState=Property(str,lambda self:raw,constant=True)
            status=Property(str,lambda self:raw,constant=True)
            @Slot()
            def stopMeter(self): pass
            @Slot()
            def refreshAudio(self): pass
        class Release(QObject):
            currentVersion=Property(str,lambda self:"0.2.5",constant=True)
        class Privacy(QObject):
            changed=Signal()
            private=False
            presented=False
            clipboardPrivate=Property(bool,lambda self:self.private,notify=changed)
            presentationMode=Property(bool,lambda self:self.presented,notify=changed)
        studio=DiagnosticStudio()
        release=Release()
        private=Privacy()
        clips=ClipsBoundary()
        self.engine.rootContext().setContextProperty("prizmaDeviceStudio",studio)
        self.engine.rootContext().setContextProperty("prizmaReleaseUpdates",release)
        self.engine.rootContext().setContextProperty("prizmaClips",clips)
        self.engine.rootContext().setContextProperty("notchTools",private)
        self.keep=(studio,release,private,clips)

        def copied(): return [entry[1] for entry in clips.calls if isinstance(entry,tuple) and entry[0]=="copy"]
        self.window.setProperty("mode","appearance")
        QTest.qWait(350)
        self.click("settingsSection3")
        self.click("capabilitiesToggle")
        self.assertEqual(self.overview.integration_refreshes,0)
        self.assertEqual(self.overview.requested,[])
        self.assertEqual(copied(),[])
        self.click("integrationSummaryPreview")
        text=self.find_item("integrationSummaryText").property("text")
        self.assertIn("Prizma version: 0.2.5",text)
        self.assertIn("Chrome/Chromium manifest: present",text)
        self.assertIn("Chrome reply: replied",text)
        self.assertIn("Kate connection: no-response",text)
        self.assertIn("OBS connection: auth-failed",text)
        self.assertIn("Captured UTC:",text)
        self.assertNotIn(raw,text)
        self.assertNotIn("private.example",text)
        self.assertNotIn("/home/alp",text)
        self.assertEqual(copied(),[])
        self.assertEqual(self.overview.integration_refreshes,0,"preview cannot initiate a check")
        self.capture("integration-summary")
        # Changes to an adapter cannot silently replace the reviewed snapshot.
        self.overview.integration_checks["chromium"]="invalid"
        self.overview.integrationChecksChanged.emit()
        QTest.qWait(60)
        self.assertEqual(self.find_item("integrationSummaryText").property("text"),text)
        self.click("integrationSummaryCopy")
        self.assertEqual(copied(),[text])
        self.assertEqual(self.overview.integration_refreshes,0)
        self.click("integrationSummaryPreview")
        newer=self.find_item("integrationSummaryText").property("text")
        self.assertIn("Chrome/Chromium manifest: invalid",newer)
        private.private=True; private.changed.emit()
        QTest.qWait(90)
        self.assertEqual(self.find_item("integrationSummaryText").property("text"),"")
        self.assertFalse(self.find_item("integrationSummaryPreview").isEnabled())
        self.assertEqual(copied(),[text])
        private.private=False; private.changed.emit()
        QTest.qWait(90)
        self.assertEqual(self.find_item("integrationSummaryText").property("text"),"")
        self.assertFalse(self.find_item("integrationSummaryCopy").isVisible())
        self.click("integrationSummaryPreview")
        self.engine.rootContext().setContextProperty("prizmaSafeMode", True)
        QTest.qWait(120)
        self.assertEqual(self.find_item("integrationSummaryText").property("text"),"")
        self.assertFalse(self.find_item("integrationSummaryPreview").isEnabled())
        self.assertEqual(copied(),[text])
        self.engine.rootContext().setContextProperty("prizmaSafeMode", False)
        QTest.qWait(100)

        # The same summary is available on Studio diagnostics without adding
        # an integration probe; existing tab cadence is left unchanged.
        self.window.setProperty("mode","studio")
        self.window.setProperty("studioTab",4)
        QTest.qWait(400)
        # studioTab can be reset when the pane is created; explicitly open the tab.
        if not self.find_item("integrationSummaryPreview").isVisible():
            self.window.setProperty("mode","")
            self.window.setProperty("studioTab",4)
            self.window.setProperty("mode","studio")
            QTest.qWait(300)
        before=self.overview.integration_refreshes
        self.click("integrationSummaryPreview")
        studio_text=self.find_item("integrationSummaryText").property("text")
        self.assertIn("OBS connection: auth-failed",studio_text)
        self.click("integrationSummaryCopy")
        self.assertEqual(copied(),[text,studio_text])
        self.assertEqual(self.overview.integration_refreshes,before)
        self.assertEqual(self.overview.requested,[])
        private.presented=True; private.changed.emit()
        QTest.qWait(120)
        self.assertEqual(copied(),[text,studio_text])
        self.assertNotEqual(self.window.property("mode"),"studio")
        private.presented=False; private.changed.emit()

    def test_settings_open_on_the_section_asked_for(self):
        QMetaObject.invokeMethod(self.window, "openSettings", Q_ARG("QVariant", 2))
        QTest.qWait(400)
        self.assertTrue(self.find_item("dockSizeSlider").isVisible())

    def test_dictation_writes_where_the_user_was(self):
        class Dictation(QObject):
            changed = Signal()
            heard = Signal(str)
            silent = Signal()
            failed = Signal(str)
            now, has, calls = "", False, []
            available = Property(bool, lambda self: True, constant=True)
            models = Property("QVariantList", lambda self: [
                {"id": "small", "size": 190, "has": False, "chosen": False, "fetching": False, "suggested": False},
                {"id": "large", "size": 574, "has": self.has, "chosen": self.has, "fetching": self.now == "fetching", "suggested": True}], notify=changed)
            fetched = Property(int, lambda self: 40, notify=changed)
            ready = Property(bool, lambda self: self.has, notify=changed)
            stage = Property(str, lambda self: self.now, notify=changed)

            def become(self, stage, has=True):
                self.now, self.has = stage, has
                self.changed.emit()

            @Slot(str)
            def toggle(self, language):
                self.calls.append(language)
                self.become("writing" if self.now else "listening")

            @Slot(str)
            def remove(self, model):
                self.become("", False)

            @Slot(str)
            def fetch(self, model):
                self.calls.append(model)
                self.become("fetching", False)

            @Slot()
            def cancel(self):
                self.become("", False)
        source = self.keep = Dictation()

        class Clips(QObject):
            written = []

            @Slot(str)
            def insert(self, text):
                self.written.append(text)
        clips = self.clips = Clips()
        self.engine.rootContext().setContextProperty("prizmaClips", clips)
        self.engine.rootContext().setContextProperty("prizmaDictation", source)
        self.desktop.shortcut_report = [{"id": "dictate", "sequences": ["Meta+Shift+J"]}]
        QMetaObject.invokeMethod(self.window, "dictate")
        QTest.qWait(500)
        self.assertEqual(self.window.property("mode"), "appearance", "without a model the settings offer one")
        self.capture("dictation")
        self.click("speechGet-large")
        self.assertEqual(source.calls, ["large"])
        QTest.qWait(80)
        self.capture("dictationfetch")
        from PySide6.QtCore import qInstallMessageHandler
        errors = []
        before = qInstallMessageHandler(lambda _kind, _ctx, text: errors.append(text))
        try:
            source.become("")
            QTest.qWait(80)
        finally:
            qInstallMessageHandler(before)
        self.assertFalse([text for text in errors if "TypeError" in text and "keyText" in text], errors)
        self.assertIn("Meta+Shift+J", self.find_item("speechShortcutHint").property("text"))
        self.click("speechDrop-large")
        self.assertFalse(source.has)
        source.become("")
        QMetaObject.invokeMethod(self.window, "dictate")
        QTest.qWait(300)
        self.assertEqual((self.window.property("mode"), source.now), ("", "listening"))
        QMetaObject.invokeMethod(self.window, "flash", Q_ARG("QVariant", "disc"), Q_ARG("QVariant", "Şarkı"), Q_ARG("QVariant", -1), Q_ARG("QVariant", ""),
                                 Q_ARG("QVariant", 1000), Q_ARG("QVariant", None))
        self.assertEqual(self.window.property("flashed").toVariant()["text"], "Dinliyorum…", "nothing hides that the microphone is on")
        QTest.qWait(300)
        self.capture("listening")
        self.click("activityIsland")
        self.assertEqual(source.now, "writing")
        source.become("")
        source.heard.emit("Merhaba dünya.")
        self.assertEqual(clips.written, ["Merhaba dünya."])

    def test_disk_page_empties_the_trash_only_when_sure(self):
        class Disk(QObject):
            changed = Signal()
            failed = Signal()
            calls = []
            busy = Property(bool, lambda self: False, notify=changed)
            state = Property("QVariantMap", lambda self: {"total": 5e11, "free": 9e10, "trash": 4.2e9, "packages": 1.3e10,
                "large": [{"path": "/h/video/tatil.mkv", "name": "tatil.mkv", "place": "~/video", "size": 8.4e9, "at": 1.75e12},
                          {"path": "/h/oyun.iso", "name": "oyun.iso", "place": "~", "size": 3.1e9, "at": 1.7e12}],
                "old": [], "caches": [{"path": "/h/.cache/paru", "name": "paru", "place": "~/.cache", "size": 6e9, "at": 1.75e12}]}, notify=changed)

            @Slot()
            def look(self):
                self.calls.append("look")

            @Slot()
            def emptyTrash(self):
                self.calls.append("empty")

            @Slot(str, result=bool)
            def discard(self, path):
                self.calls.append(path)
                return True

            @Slot(str, result=bool)
            def reveal(self, path):
                self.calls.append(("open", path))
                return True
        disk = self.keep = Disk()
        self.engine.rootContext().setContextProperty("prizmaDisk", disk)
        self.window.setProperty("mode", "disk")
        QTest.qWait(500)
        self.capture("disk")
        self.assertIn("500", self.find_item("diskFree").property("text"))
        self.click("diskTrash")
        self.assertNotIn("empty", disk.calls, "one click only asks")
        self.click("diskTrash")
        self.assertEqual(disk.calls[-1], "empty")
        self.click("diskBin")
        self.assertEqual(disk.calls[-1], "/h/video/tatil.mkv")
        self.assertNotIn(("open", "/h/video/tatil.mkv"), disk.calls)
        self.click("diskTab-caches")
        self.assertFalse(self.find_item("diskBin").isVisible())

    def test_removing_and_hiding_apps_from_the_list(self):
        class Removal(QObject):
            changed = Signal()
            removed = Signal(str)
            failed = Signal(str, str)
            calls = []
            now = ""
            what = {}
            stage = Property(str, lambda self: self.now, notify=changed)
            plan = Property("QVariantMap", lambda self: self.what, notify=changed)

            @Slot(str)
            def look(self, app):
                self.calls.append(app)
                self.now, self.what = "ready", {"id": app, "kind": "package", "package": "firefox", "size": 3.2e8, "others": ["Firefox Ayarları"],
                                                "extras": [{"name": "libfoo", "size": 1e6}, {"name": "libbar", "size": 2e6}], "extraSize": 3e6}
                self.changed.emit()

            @Slot()
            def forget(self):
                self.now, self.what = "", {}
                self.changed.emit()

            @Slot(bool, result=bool)
            def remove(self, extras):
                self.calls.append(extras)
                self.now = "removing"
                self.changed.emit()
                return True
        removal = self.keep = Removal()
        self.engine.rootContext().setContextProperty("prizmaRemoval", removal)
        self.window.setProperty("mode", "search")
        QTest.qWait(500)

        def right_click(name):
            item = self.find_item(name)
            QTest.mouseClick(self.window, Qt.MouseButton.RightButton, Qt.KeyboardModifier.NoModifier,
                             item.mapToScene(QPointF(item.width() / 2, item.height() / 2)).toPoint())
            QTest.qWait(300)
            return self.window.findChild(QObject, "launcherAppMenu")
        self.assertTrue(right_click("launcherPinnedApp").property("visible"))
        self.capture("appmenu")
        self.assertEqual(self.desktop.launched, [], "a right click opens nothing")
        self.click("appMenuHide")
        QTest.qWait(300)
        self.click("launcherAllApps")
        QTest.qWait(200)
        self.assertEqual(self.find_item("launcherHidden").property("text"), "Gizlenenler · 1")
        self.capture("appslist")
        # The visible button opens the same menu.
        self.click("launcherAppMore")
        QTest.qWait(300)
        self.click("appMenuRemove")
        QTest.qWait(300)
        self.capture("appremove")
        self.assertEqual(len(removal.calls), 1)
        self.assertIn("Firefox Ayarları", self.find_item("removalOthers").property("text"))
        self.click("removalCancel")
        QTest.qWait(200)
        self.assertEqual(removal.calls[1:], [], "going back removes nothing")
        self.click("launcherAppMore")
        QTest.qWait(300)
        self.click("appMenuRemove")
        QTest.qWait(300)
        self.assertFalse(self.find_item("removalExtras").property("checked"), "extras only on request")
        self.click("removalExtras")
        self.click("removalConfirm")
        self.assertIs(removal.calls[-1], True)
        self.assertFalse(self.find_item("removalConfirm").isEnabled())
        removal.now = "ready"
        removal.changed.emit()
        removal.failed.emit("x", "busy")
        self.assertIn("paket işlemi", self.window.property("statusText"))
        self.click("removalConfirm")
        removal.removed.emit("x")
        QTest.qWait(200)
        self.assertTrue(self.find_item("launcherResults").isVisible(), "back in the list")

    def test_file_suggestion_review_is_explicit_session_only_and_private(self):
        class Privacy(QObject):
            changed = Signal()
            private = False
            presenting = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: self.presenting, notify=changed)

        class Watcher(QObject):
            changed = Signal()
            running = False
            blocked = False
            rows = []
            calls = []
            references = {}
            state = "idle"
            active = Property(bool, lambda self: self.running, notify=changed)
            status = Property(str, lambda self: self.state, notify=changed)
            suggestions = Property("QVariantList", lambda self: self.rows, notify=changed)

            def set_blocked(self, value):
                self.blocked = value
                if value:
                    self.stop()
                self.changed.emit()
            presentationMode = Property(bool, lambda self: self.blocked, set_blocked, notify=changed)

            @Slot(QUrl, "QVariantList", result=bool)
            def start(self, folder, rules):
                self.calls.append(("start", folder.toString(), rules))
                if self.blocked:
                    return False
                self.running, self.state = True, "watching"
                self.changed.emit()
                return True

            @Slot()
            def stop(self):
                self.running, self.state, self.rows = False, "idle", []
                self.calls.append(("stop",))
                self.changed.emit()

            @Slot(str, result=QUrl)
            def reference(self, identifier):
                self.calls.append(("reference", identifier))
                return QUrl(self.references.get(identifier, ""))

            @Slot(str)
            def dismiss(self, identifier):
                self.calls.append(("dismiss", identifier))
                self.rows = [row for row in self.rows if row["id"] != identifier]
                self.changed.emit()

        class Agent(QObject):
            changed = Signal()
            fileRulePreviewRequested = Signal(str)
            active = True
            blocked = Property(bool, lambda _: False, constant=True)
            enabled = Property(bool, lambda self: self.active, notify=changed)
            acknowledged = []
            @Slot(str)
            def acknowledgeFileRulePreview(self, extension):
                self.acknowledged.append(extension)
        agent = Agent()
        self.engine.rootContext().setContextProperty("prizmaAgentControl", agent)
        privacy, watcher = Privacy(), Watcher()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.engine.rootContext().setContextProperty("prizmaFileSuggestions", watcher)
        previous = self.window.property("organizerStore")
        store = {"version": 1, "nextId": 2, "groups": [{"id": "g1", "name": "Work", "items": []}]}
        try:
            self.window.setProperty("organizerStore", json.dumps(store))
            self.window.setProperty("mode", "")
            agent.fileRulePreviewRequested.emit("exe")
            agent.fileRulePreviewRequested.emit("/tmp/pdf")
            self.assertEqual(agent.acknowledged, [])
            agent.fileRulePreviewRequested.emit("pdf")
            QTest.qWait(400)
            self.assertEqual(agent.acknowledged, ["pdf"])
            self.assertEqual(self.window.property("mode"), "fileSuggestions")
            self.assertFalse(watcher.running)
            self.assertEqual(self.find_item("fileSuggestionExtensions").property("text"), "pdf")
            self.assertTrue(self.find_item("fileSuggestionExtensions").property("readOnly"))
            self.assertFalse(self.find_item("fileSuggestionStart").isEnabled())
            self.assertTrue(self.find_item("fileRuleExternalReview").isVisible())
            pane = self.find_item("fileSuggestionsPane")
            self.assertTrue(pane.acceptFolder(QUrl("file:///fixture/watched")))
            self.assertTrue(pane.chooseGroup("g1"))
            self.assertFalse(self.find_item("fileSuggestionAutomatic").isVisible())
            self.assertFalse(self.window.startFileSuggestions(QUrl("file:///fixture/watched"), "g1", "pdf", True, True))
            self.assertFalse(watcher.running)
            agent.fileRulePreviewRequested.emit("png")
            self.assertEqual(agent.acknowledged, ["pdf"])
            self.click("fileSuggestionsBack")
            QTest.qWait(350)
            self.assertFalse(watcher.running)
            self.assertEqual(self.window.property("mode"), "")
            agent.fileRulePreviewRequested.emit("pdf")
            QTest.qWait(350)
            self.assertFalse(self.find_item("fileSuggestionStart").isEnabled())
            pane = self.find_item("fileSuggestionsPane")
            self.assertTrue(pane.acceptFolder(QUrl("file:///fixture/chosen")))
            self.assertTrue(pane.chooseGroup("g1"))
            self.click("fileSuggestionStart")
            self.assertTrue(watcher.running)
            self.assertEqual(watcher.calls[-1], ("start", "file:///fixture/chosen", [{"id":"g1","label":"Work","extensions":["pdf"]}]))
            self.assertEqual(self.window.property("externalFileRuleSuffix"), "")
            self.window.setProperty("mode", "")
            agent.fileRulePreviewRequested.emit("png")
            self.assertEqual(agent.acknowledged, ["pdf","pdf"])
            watcher.stop()
            agent.fileRulePreviewRequested.emit("pdf")
            QTest.qWait(350)
            privacy.private = True
            privacy.changed.emit()
            self.assertEqual(self.window.property("externalFileRuleSuffix"), "")
            self.assertNotEqual(self.window.property("mode"), "fileSuggestions")
            privacy.private = False
            privacy.changed.emit()
            self.window.setProperty("mode", "")
            agent.fileRulePreviewRequested.emit("pdf")
            QTest.qWait(350)
            agent.active = False
            agent.changed.emit()
            self.assertEqual(self.window.property("externalFileRuleSuffix"), "")
            self.assertEqual(self.window.property("mode"), "")
            self.window.setProperty("mode", "tools")
            QTest.qWait(400)
            self.assertFalse(watcher.running)
            self.click("openFileSuggestions")
            QTest.qWait(350)
            pane = self.find_item("fileSuggestionsPane")
            start = self.find_item("fileSuggestionStart")
            self.assertFalse(start.isEnabled())
            self.assertTrue(pane.acceptFolder(QUrl("file:///fixture/watch")))
            self.assertTrue(pane.chooseGroup("g1"))
            self.find_item("fileSuggestionExtensions").setProperty("text", "pdf, PNG")
            QTest.qWait(100)
            self.assertTrue(start.isEnabled())
            self.assertFalse(watcher.running, "selecting folder/rule alone never starts")
            self.click("fileSuggestionStart")
            self.assertTrue(watcher.running)
            self.assertEqual(watcher.calls[-1], ("start", "file:///fixture/watch", [{"id": "g1", "label": "Work", "extensions": ["pdf", "png"]}]))
            self.assertNotIn("fixture/watch", self.window.property("organizerStore"))
            watcher.rows = [
                {"id": "a", "name": "fresh.pdf", "ruleId": "g1", "label": "Work"},
                {"id": "b", "name": "stale.png", "ruleId": "g1", "label": "Work"},
                {"id": "c", "name": "duplicate.pdf", "ruleId": "g1", "label": "Work"},
            ]
            watcher.references = {"a": "file:///fixture/watch/fresh.pdf", "b": "", "c": "file:///fixture/watch/fresh.pdf"}
            watcher.changed.emit()
            QTest.qWait(120)
            self.assertEqual(json.loads(self.window.property("organizerStore"))["groups"][0]["items"], [])
            self.click("fileSuggestionAdd-0")
            items = json.loads(self.window.property("organizerStore"))["groups"][0]["items"]
            self.assertEqual(len(items), 1)
            self.assertEqual(items[0]["ref"], "file:///fixture/watch/fresh.pdf")
            self.assertEqual(watcher.calls[-2:], [("reference", "a"), ("dismiss", "a")])
            self.assertFalse(self.window.addFileSuggestion("b"))
            self.assertFalse(self.window.addFileSuggestion("c"))
            self.assertNotIn(("dismiss", "c"), watcher.calls, "keep duplicate until explicit dismissal")
            self.click("fileSuggestionDismiss-0")
            self.assertEqual(watcher.calls[-1], ("dismiss", "b"))
            self.window.setProperty("mode", "tools")
            QTest.qWait(300)
            self.click("openFileSuggestions")
            QTest.qWait(300)
            self.assertTrue(watcher.running, "session persists across pane unload, never settings")
            privacy.private = True
            privacy.changed.emit()
            QTest.qWait(150)
            self.assertFalse(watcher.running)
            self.assertEqual(watcher.rows, [])
            self.assertFalse(self.window.addFileSuggestion("c"))
            privacy.private = False
            privacy.changed.emit()
            QTest.qWait(100)
            self.assertFalse(watcher.running, "privacy exit never restarts")
            self.window.setProperty("mode", "fileSuggestions")
            QTest.qWait(300)
            self.assertFalse(self.find_item("fileSuggestionStart").isEnabled(), "new folder required")
            pane = self.find_item("fileSuggestionsPane")
            self.assertTrue(pane.acceptFolder(QUrl("file:///fixture/other")))
            self.assertTrue(pane.chooseGroup("g1"))
            self.find_item("fileSuggestionExtensions").setProperty("text", "exe")
            self.assertFalse(self.find_item("fileSuggestionStart").isEnabled(), "executable rules are rejected")
            self.find_item("fileSuggestionExtensions").setProperty("text", "pdf")
            self.click("fileSuggestionStart")
            self.assertTrue(watcher.running)
            privacy.presenting = True
            privacy.changed.emit()
            QTest.qWait(100)
            self.assertFalse(watcher.running)
            self.assertNotEqual(self.window.property("mode"), "fileSuggestions")
            privacy.presenting = False
            privacy.changed.emit()
            self.window.setProperty("mode", "fileSuggestions")
            QTest.qWait(300)
            pane = self.find_item("fileSuggestionsPane")
            self.assertTrue(pane.acceptFolder(QUrl("file:///fixture/final")))
            self.assertTrue(pane.chooseGroup("g1"))
            self.find_item("fileSuggestionExtensions").setProperty("text", "pdf")
            self.click("fileSuggestionStart")
            watcher.rows = [{"id": "d", "name": "new.pdf", "ruleId": "g1", "label": "Work"}]
            watcher.changed.emit()
            self.window.setProperty("organizerStore", json.dumps({"version": 1, "nextId": 2, "groups": []}))
            QTest.qWait(120)
            self.assertFalse(watcher.running, "deleted destination stops the session")
            self.assertFalse(self.window.addFileSuggestion("d"))

            # A distinct, explicitly confirmed local automatic rule. Existing
            # references are preserved; only settled verified immediate children append.
            self.window.setProperty("organizerStore", json.dumps(store))
            self.window.setProperty("mode", "fileSuggestions")
            QTest.qWait(350)
            pane = self.find_item("fileSuggestionsPane")
            self.assertTrue(pane.acceptFolder(QUrl("file:///fixture/auto")))
            self.assertTrue(pane.chooseGroup("g1"))
            extensions = self.find_item("fileSuggestionExtensions")
            extensions.setProperty("text", "pdf")
            self.click("fileSuggestionAutomatic")
            self.assertFalse(self.find_item("fileSuggestionStart").isEnabled())
            self.click("fileSuggestionAutomaticConfirm")
            self.assertTrue(self.find_item("fileSuggestionStart").isEnabled())
            extensions.setProperty("text", "pdf, png")
            self.assertFalse(self.find_item("fileSuggestionStart").isEnabled(), "rule mutation revokes confirmation")
            extensions.setProperty("text", "pdf")
            self.click("fileSuggestionAutomaticConfirm")
            self.click("fileSuggestionStart")
            self.assertTrue(watcher.running)
            self.assertTrue(self.window.property("fileAutoMode"))
            self.window.setProperty("mode", "")
            QTest.qWait(100)
            watcher.rows = [
                {"id":"fresh", "name":"new.pdf", "ruleId":"g1", "label":"Work"},
                {"id":"dup", "name":"duplicate.pdf", "ruleId":"g1", "label":"Work"},
                {"id":"stale", "name":"stale.pdf", "ruleId":"g1", "label":"Work"},
                {"id":"elsewhere", "name":"outside.pdf", "ruleId":"g1", "label":"Work"},
                {"id":"wrongrule", "name":"other.pdf", "ruleId":"g2", "label":"Other"}]
            watcher.references = {"fresh":"file:///fixture/auto/new.pdf", "dup":"file:///fixture/auto/new.pdf",
                "stale":"", "elsewhere":"file:///fixture/other/outside.pdf", "wrongrule":"file:///fixture/auto/other.pdf"}
            watcher.changed.emit()
            QTest.qWait(120)
            items = json.loads(self.window.property("organizerStore"))["groups"][0]["items"]
            self.assertEqual([item["ref"] for item in items], ["file:///fixture/auto/new.pdf"])
            self.assertNotIn(("reference","wrongrule"), watcher.calls)
            self.assertNotIn(("dismiss","elsewhere"), watcher.calls)
            watcher.rows = [{"id":"next", "name":"next.pdf", "ruleId":"g1", "label":"Work"}]
            watcher.references = {"next":"file:///fixture/auto/next.pdf"}
            watcher.changed.emit()
            QTest.qWait(100)
            self.assertEqual(len(json.loads(self.window.property("organizerStore"))["groups"][0]["items"]), 2)
            self.window.setProperty("mode", "fileSuggestions")
            QTest.qWait(350)
            self.assertEqual(self.find_item("fileAutoReviewRows").property("count"), 2)
            self.click("fileAutoUndo")
            self.assertFalse(watcher.running)
            self.assertEqual(json.loads(self.window.property("organizerStore")), store)
            self.assertFalse(self.window.property("fileAutoMode"))

            # A concurrent organizer change must stop and never permit a rollback.
            pane = self.find_item("fileSuggestionsPane")
            self.assertTrue(pane.acceptFolder(QUrl("file:///fixture/auto")))
            self.assertTrue(pane.chooseGroup("g1"))
            self.find_item("fileSuggestionExtensions").setProperty("text", "pdf")
            self.click("fileSuggestionAutomatic")
            self.click("fileSuggestionAutomaticConfirm")
            self.click("fileSuggestionStart")
            self.assertTrue(watcher.running)
            watcher.rows = [{"id":"later", "name":"later.pdf", "ruleId":"g1", "label":"Work"}]
            watcher.references = {"later":"file:///fixture/auto/later.pdf"}
            watcher.changed.emit()
            QTest.qWait(120)
            state = json.loads(self.window.property("organizerStore"))
            self.assertEqual(len(state["groups"][0]["items"]), 1)
            state["groups"][0]["name"] = "Renamed"
            self.window.setProperty("organizerStore", json.dumps(state))
            QTest.qWait(100)
            self.assertFalse(watcher.running)
            self.assertFalse(self.window.finishAutomaticFileReview(True))
            self.assertEqual(json.loads(self.window.property("organizerStore")), state)
            self.assertEqual(self.window.property("fileAutoStatus"), "changed")

            # Privacy cancels queued work and discards the session-only review;
            # previously committed references remain intact.
            pane = self.find_item("fileSuggestionsPane")
            self.assertTrue(pane.acceptFolder(QUrl("file:///fixture/auto")))
            self.assertTrue(pane.chooseGroup("g1"))
            self.find_item("fileSuggestionExtensions").setProperty("text", "pdf")
            self.click("fileSuggestionAutomatic")
            self.click("fileSuggestionAutomaticConfirm")
            self.click("fileSuggestionStart")
            self.assertTrue(watcher.running)
            watcher.rows = [{"id":"privacy", "name":"privacy.pdf", "ruleId":"g1", "label":"Renamed"}]
            watcher.references = {"privacy":"file:///fixture/auto/privacy.pdf"}
            watcher.changed.emit()
            privacy.private = True
            privacy.changed.emit()
            QTest.qWait(120)
            self.assertFalse(watcher.running)
            self.assertFalse(self.window.property("fileAutoMode"))
            self.assertEqual(json.loads(self.window.property("organizerStore")), state)
            privacy.private = False
            privacy.changed.emit()
            QTest.qWait(100)
            self.assertFalse(watcher.running)
        finally:
            watcher.stop()
            self.window.setProperty("organizerStore", previous)

    def test_mini_explorer_narrow_empty_status_and_sort_readability(self):
        class Tools(QObject):
            clipboardPrivate = Property(bool, lambda self: False, constant=True)
            presentationMode = Property(bool, lambda self: False, constant=True)
        class Listing(QObject):
            completed = Signal(str, "QVariantMap")
            calls = []
            blocked = Property(bool, lambda self: False, constant=True)
            @Slot(QUrl, result=str)
            def request(self, url):
                self.calls.append(url.toString())
                return "fixture-token"
            @Slot()
            def cancel(self):
                pass
            @Slot(str, "QVariantList", result=bool)
            def verify(self, token, rows):
                return True

        def contrast(foreground, background):
            def luminance(color):
                channels = [v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4 for v in color.getRgbF()[:3]]
                return sum(v * factor for v, factor in zip(channels, (.2126, .7152, .0722)))
            light, dark = sorted((luminance(foreground), luminance(background)), reverse=True)
            return (light + .05) / (dark + .05)

        def descendants(item):
            for child in item.childItems():
                yield child
                yield from descendants(child)
        def label(text):
            return next(item for item in descendants(self.find_item("miniExplorerPane")) if item.isVisible() and item.property("text") == text)
        tools, listing, clips = Tools(), Listing(), ClipsBoundary()
        for key, value in (("notchTools", tools), ("prizmaOrganizerFolderListing", listing), ("prizmaClips", clips)):
            self.engine.rootContext().setContextProperty(key, value)
        previous_language = self.window.property("language")
        self.window.setProperty("language", "tr")
        self.window.setProperty("reducedMotion", True)
        self.window.setWidth(312)
        self.window.setProperty("mode", "miniExplorer")
        QTest.qWait(180)
        pane = self.find_item("miniExplorerPane")
        try:
            for theme, ground in (("inci", "#f2f1fb"), ("hale", "#101215"), ("aurora", "#0b2026")):
                self.window.setProperty("custom", json.dumps({"theme": theme, "textSize": 120}))
                QTest.qWait(100)
                title = label("Okumak için yerel klasör seç.")
                self.assertGreaterEqual(contrast(title.property("color"), QColor(ground)), 4.5, theme)
                self.assertFalse(title.property("truncated"))
                self.capture("mini-explorer-empty-" + theme)
                sorter = self.find_item("miniExplorerSort")
                for mode, expected in (("sizeAsc", "Boyut ↑"), ("sizeDesc", "Boyut ↓")):
                    self.assertTrue(pane.setSort(mode))
                    QTest.qWait(50)
                    self.assertEqual(sorter.property("displayText"), expected)
                    self.assertFalse(sorter.property("contentItem").property("truncated"), (theme, expected))
            self.window.setProperty("language", "en")
            QTest.qWait(60)
            self.assertEqual(sorter.property("displayText"), "Size ↓")
            self.assertFalse(sorter.property("contentItem").property("truncated"))
            self.window.setProperty("language", "tr")
            QTest.qWait(60)
            self.assertEqual(listing.calls, [], "opening and sorting empty state must not read files")
            self.assertTrue(pane.scanFolder(QUrl("file:///fixture/root")))
            QTest.qWait(100)
            loading = label("Klasör okunuyor · yalnızca doğrudan öğeler")
            self.assertFalse(loading.property("truncated"))
            spinner = self.find_item("miniExplorerBusyIndicator").property("contentItem")
            spinner_ink = spinner.property("color") or spinner.property("pen")
            self.assertIsInstance(spinner_ink, QColor)
            self.assertGreaterEqual(contrast(spinner_ink, QColor("#0b2026")), 3.0, "loading indicator must be visible")
            self.capture("mini-explorer-loading")
            listing.completed.emit("fixture-token", {"status": "ok", "items": [{"kind": "folder", "name": "fixture-folder", "ref": "file:///fixture/root/fixture-folder", "size": -1}, {"kind": "file", "name": "fixture-file.pdf", "ref": "file:///fixture/root/fixture-file.pdf", "size": 1099511627776}], "skipped": 5, "truncated": True})
            QTest.qWait(100)
            for key in ("miniExplorerName-0", "miniExplorerName-1", "miniExplorerSize-0", "miniExplorerSize-1", "miniExplorerEnter-0", "miniExplorerCopy-0"):
                item = self.find_item(key)
                self.assertTrue(item.isVisible(), key)
                if item.property("truncated") is not None:
                    self.assertFalse(item.property("truncated"), key)
                x = item.mapToScene(QPointF(0,0)).x()
                self.assertGreaterEqual(x, 0, key)
                self.assertLessEqual(x + item.width(), self.window.width(), key)
            footer = next(item for item in descendants(pane) if item.isVisible() and "120" in (item.property("text") or ""))
            self.assertFalse(footer.property("truncated"), "listing cap and skipped count may not be clipped away")
            self.capture("mini-explorer-narrow-list")
            calls = list(listing.calls)
            self.assertEqual(pane.property("viewMode"), "list")
            self.click("miniExplorerViewMode")
            QTest.qWait(100)
            self.assertEqual(pane.property("viewMode"), "grid")
            self.assertEqual(listing.calls, calls, "changing view does not read a folder")
            first, second = (self.find_item(f"miniExplorerCard-{i}") for i in range(2))
            first_pos, second_pos = (card.mapToScene(QPointF(0,0)) for card in (first, second))
            self.assertAlmostEqual(first_pos.y(), second_pos.y(), delta=1)
            self.assertGreater(second_pos.x(), first_pos.x())
            self.assertLessEqual(second_pos.x() + second.width(), self.window.width())
            for key in ("miniExplorerName-0", "miniExplorerName-1", "miniExplorerSize-0", "miniExplorerSize-1", "miniExplorerEnter-0", "miniExplorerCopy-0", "miniExplorerViewMode"):
                item = self.find_item(key)
                x = item.mapToScene(QPointF(0,0)).x()
                self.assertTrue(item.isVisible(), key)
                self.assertGreaterEqual(x, 0, key)
                self.assertLessEqual(x + item.width(), self.window.width(), key)
                if item.property("truncated") is not None:
                    self.assertFalse(item.property("truncated"), key)
            self.capture("mini-explorer-narrow-grid")
            toggle = self.find_item("miniExplorerViewMode")
            toggle.forceActiveFocus(Qt.TabFocusReason)
            QTest.keyClick(self.window, Qt.Key_Space)
            self.assertEqual(pane.property("viewMode"), "list")
            self.assertEqual(listing.calls, calls)
        finally:
            self.window.setProperty("language", previous_language)

    def test_mini_explorer_explicit_listing_sort_navigation_and_privacy(self):
        class Privacy(QObject):
            changed = Signal()
            private = False
            presenting = False
            open_calls = []
            @Slot(QUrl, result=bool)
            def openLocalFile(self, url):
                self.open_calls.append(url.toString(QUrl.FullyEncoded))
                return True
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: self.presenting, notify=changed)

        class Listing(QObject):
            changed = Signal()
            completed = Signal(str, "QVariantMap")
            private = False
            calls = []
            sequence = 0
            accepted = True
            def set_blocked(self, value):
                self.private = value
                if value:
                    self.cancel()
                self.changed.emit()
            blocked = Property(bool, lambda self: self.private, set_blocked, notify=changed)

            @Slot(QUrl, result=str)
            def request(self, url):
                self.sequence += 1
                self.calls.append(("request", url.toString()))
                return "token-" + str(self.sequence)

            @Slot()
            def cancel(self):
                self.calls.append(("cancel",))

            @Slot(str, "QVariantList", result=bool)
            def verify(self, token, rows):
                self.calls.append(("verify", token, rows))
                return self.accepted

            @Slot(str, str, result=bool)
            def verifyOpen(self, token, ref):
                self.calls.append(("verifyOpen", token, ref))
                return self.accepted

        privacy, listing, clips = Privacy(), Listing(), ClipsBoundary()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.engine.rootContext().setContextProperty("prizmaOrganizerFolderListing", listing)
        self.engine.rootContext().setContextProperty("prizmaClips", clips)
        self.window.setWidth(312)
        self.window.setProperty("custom", json.dumps({"textSize": 120}))
        self.window.setProperty("mode", "tools")
        QTest.qWait(350)
        self.assertFalse(any(call[0] == "request" for call in listing.calls))
        self.click("openMiniExplorer")
        QTest.qWait(350)
        pane = self.find_item("miniExplorerPane")
        self.assertEqual(self.find_item("miniExplorerRows").property("count"), 0)
        self.assertFalse(pane.scanFolder(QUrl("file://server/share")))
        self.assertTrue(pane.scanFolder(QUrl("file:///fixture/root")))
        self.assertTrue(self.find_item("miniExplorerScanning").isVisible())
        rows = [
            {"kind": "folder", "name": "Child", "ref": "file:///fixture/root/Child", "size": -1},
            {"kind": "file", "name": "İş.pdf", "ref": "file:///fixture/root/%C4%B0%C5%9F.pdf", "size": 0, "openable": True},
            {"kind": "file", "name": "large.png", "ref": "file:///fixture/root/large.png", "size": 4096, "openable": True},
        ]
        result = {"status": "ok", "items": rows, "skipped": 2, "truncated": False}
        listing.completed.emit("token-1", result)
        QTest.qWait(120)
        self.assertEqual(self.find_item("miniExplorerRows").property("count"), 3)
        self.assertEqual(self.find_item("miniExplorerSize-0").property("text"), "Klasör")
        self.assertEqual(pane.property("viewMode"), "list")
        self.assertFalse(pane.setView("unknown"))
        calls = list(listing.calls)
        self.click("miniExplorerViewMode")
        QTest.qWait(80)
        self.assertEqual(pane.property("viewMode"), "grid")
        self.assertEqual(self.find_item("miniExplorerRows").property("count"), 3)
        self.assertEqual(listing.calls, calls)
        self.capture("mini-explorer-grid-reviewed")
        self.assertFalse(pane.activateVisible("open", rows[1]["ref"], "stale"))
        self.assertFalse(pane.activateVisible("unknown", rows[1]["ref"], "token-1"))
        self.assertEqual(privacy.open_calls, [])
        query = self.find_item("miniExplorerQuery")
        query.setProperty("text", "is")
        QTest.qWait(100)
        self.assertEqual(self.find_item("miniExplorerRows").property("count"), 1)
        self.assertIn("0", self.find_item("miniExplorerSize-0").property("text"))
        self.assertEqual(privacy.open_calls, [])
        self.assertFalse(pane.activateVisible("copy", rows[2]["ref"], "token-1"), "filtered out row cannot activate")
        action = self.find_item("miniExplorerOpen-0")
        label = self.accessible_text(action)
        self.assertIn(rows[1]["name"], label)
        self.assertNotIn("file:///", label)
        self.click("miniExplorerOpen-0")
        self.assertEqual(privacy.open_calls, [rows[1]["ref"]])
        self.assertEqual(listing.calls[-1], ("verifyOpen", "token-1", rows[1]["ref"]))
        listing.accepted = False
        self.assertFalse(pane.openFile(rows[1]["ref"]))
        self.assertEqual(len(privacy.open_calls), 1)
        listing.accepted = True
        self.assertFalse(pane.openFile(rows[0]["ref"]))
        copy = self.find_item("miniExplorerCopy-0")
        copy.forceActiveFocus(Qt.TabFocusReason)
        QTest.keyClick(self.window, Qt.Key_Space)
        self.assertEqual(clips.calls[-1], ("copy", rows[1]["ref"]))
        query.setProperty("text", "")
        self.assertTrue(pane.setSort("sizeDesc"))
        QTest.qWait(80)
        self.assertEqual(self.find_item("miniExplorerName-1").property("text"), "large.png")
        calls = list(listing.calls)
        self.click("miniExplorerViewMode")
        self.assertEqual(pane.property("viewMode"), "list")
        QTest.qWait(60)
        self.assertEqual(self.find_item("miniExplorerName-1").property("text"), "large.png")
        self.click("miniExplorerViewMode")
        self.assertEqual(pane.property("viewMode"), "grid")
        self.assertEqual(listing.calls, calls)
        listing.accepted = False
        self.assertFalse(pane.enterFolder(rows[0]["ref"]))
        self.assertIn("değişti", pane.property("feedback"))
        listing.accepted = True
        self.click("miniExplorerEnter-0")
        self.assertEqual(listing.calls[-1], ("request", rows[0]["ref"]))
        listing.completed.emit("token-2", {"status": "ok", "items": [], "skipped": 0, "truncated": False})
        QTest.qWait(100)
        self.assertEqual(self.find_item("miniExplorerRows").property("count"), 0)
        self.assertEqual(pane.property("viewMode"), "grid")
        self.assertTrue(pane.backFolder())
        listing.completed.emit("token-3", result)
        QTest.qWait(100)
        self.assertEqual(self.find_item("miniExplorerRows").property("count"), 3)
        self.assertEqual(pane.property("viewMode"), "grid")
        self.assertFalse(pane.activateVisible("open", rows[1]["ref"], "token-1"))
        self.assertTrue(pane.enterFolder(rows[0]["ref"]))
        listing.completed.emit("token-4", {"status": "folder-limit", "items": []})
        QTest.qWait(100)
        self.assertEqual(self.find_item("miniExplorerRows").property("count"), 0)
        self.assertIn("512", pane.property("feedback"))
        self.assertTrue(pane.backFolder(), "failed child read permits explicit return")
        listing.completed.emit("token-5", result)
        QTest.qWait(100)
        self.assertTrue(pane.refreshFolder())
        privacy.private = True
        privacy.changed.emit()
        QTest.qWait(100)
        listing.completed.emit("token-6", result)
        QTest.qWait(100)
        self.assertNotEqual(self.window.property("mode"), "miniExplorer")
        privacy.private = False
        privacy.changed.emit()
        self.window.setProperty("mode", "miniExplorer")
        QTest.qWait(350)
        self.assertEqual(self.find_item("miniExplorerRows").property("count"), 0, "no automatic restoration of prior folder")
        self.assertEqual(self.find_item("miniExplorerPane").property("viewMode"), "list")
        self.assertEqual(listing.sequence, 6)

    def test_mini_explorer_forward_uses_current_review_with_bounded_history(self):
        class Privacy(QObject):
            changed = Signal()
            private = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: False, constant=True)

        class Listing(QObject):
            completed = Signal(str, "QVariantMap")
            calls = []
            sequence = 0
            accepted = True
            blocked = Property(bool, lambda self: False, constant=True)

            @Slot(QUrl, result=str)
            def request(self, url):
                self.calls.append(("request", url.toString(QUrl.FullyEncoded)))
                self.sequence += 1
                return f"token-{self.sequence}"

            @Slot(str, "QVariantList", result=bool)
            def verify(self, token, rows):
                self.calls.append(("verify", token, rows))
                return self.accepted

            @Slot()
            def cancel(self):
                self.calls.append(("cancel",))

            def finish(self, *rows, sequence=None, status="ok"):
                self.completed.emit(f"token-{self.sequence if sequence is None else sequence}",
                    {"status": status, "items": list(rows), "skipped": 0, "truncated": False})
                QTest.qWait(80)

        privacy, listing, clips = Privacy(), Listing(), ClipsBoundary()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.engine.rootContext().setContextProperty("prizmaOrganizerFolderListing", listing)
        self.engine.rootContext().setContextProperty("prizmaClips", clips)
        self.window.setWidth(312)
        self.window.setProperty("custom", json.dumps({"textSize": 120}))
        self.window.setProperty("mode", "miniExplorer")
        QTest.qWait(200)
        pane = self.find_item("miniExplorerPane")
        forward = self.find_item("miniExplorerForward")
        self.assertFalse(forward.isEnabled())
        self.assertEqual(listing.calls, [])
        root = "file:///fixture/root"
        child = {"kind":"folder", "name":"Child workspace one", "ref":root + "/Child%20workspace%20one"}
        leaf = {"kind":"folder", "name":"Leaf documentation two", "ref":child["ref"] + "/Leaf%20documentation%20two"}
        deep = {"kind":"folder", "name":"Deep folder with a deliberately very long name", "ref":leaf["ref"] + "/Deep%20folder%20with%20a%20deliberately%20very%20long%20name"}
        sibling = {"kind":"folder", "name":"Sibling", "ref":root + "/Sibling"}
        outside = {"kind":"folder", "name":"outside", "ref":"file:///fixture/root2/outside"}
        self.assertTrue(pane.scanFolder(QUrl(root + "/")))
        self.assertEqual(listing.calls[-1], ("request", root))
        listing.finish(child, sibling, leaf, outside)
        self.assertEqual(self.find_item("miniExplorerRows").property("count"), 2)
        self.assertFalse(pane.enterFolder(outside["ref"]))
        self.assertFalse(pane.enterFolder(leaf["ref"]))
        self.assertEqual(listing.sequence, 1)
        self.assertTrue(pane.enterFolder(child["ref"]))
        listing.finish(leaf)
        self.assertTrue(pane.enterFolder(leaf["ref"]))
        listing.finish()
        self.assertTrue(pane.backFolder())
        listing.finish(leaf)
        self.assertTrue(forward.isEnabled())
        self.assertTrue(pane.backFolder())
        listing.finish(child, sibling)
        self.assertEqual(pane.property("currentFolder"), root)
        listing.accepted = False
        self.assertFalse(pane.forwardFolder())
        self.assertEqual(listing.calls[-1], ("verify", "token-5", [{"kind":"folder", "ref":child["ref"]}]))
        self.assertEqual(listing.sequence, 5, "stale child never starts a read")
        listing.accepted = True
        forward.forceActiveFocus(Qt.TabFocusReason)
        QTest.keyClick(self.window, Qt.Key_Space)
        self.assertEqual(listing.calls[-1], ("request", child["ref"]))
        self.assertFalse(forward.isEnabled())
        listing.finish(child, sibling, sequence=5)
        self.assertEqual(self.find_item("miniExplorerRows").property("count"), 0)
        listing.finish(leaf)
        self.assertEqual(pane.property("currentFolder"), child["ref"])
        self.assertTrue(forward.isEnabled())
        self.assertTrue(pane.forwardFolder())
        listing.finish(deep)
        self.assertEqual(pane.property("currentFolder"), leaf["ref"])
        self.assertFalse(forward.isEnabled())
        self.assertTrue(pane.enterFolder(deep["ref"]))
        listing.finish({"kind":"file", "name":"fixture.pdf", "ref":deep["ref"] + "/fixture.pdf", "size":1})
        viewport = self.find_item("miniExplorerBreadcrumb")
        root_crumb = self.find_item("miniExplorerCrumb-0")
        self.assertGreater(viewport.property("contentWidth"), viewport.width())
        self.assertGreater(viewport.property("contentX"), 0, "current location stays in view")
        self.assertEqual(self.find_item("miniExplorerCurrentCrumb").property("text"), deep["name"])
        self.assertEqual(root_crumb.property("text"), "root")
        label = self.accessible_text(root_crumb)
        self.assertIn("root", label)
        self.assertIn("1", label)
        self.assertNotIn("file:///", label)
        self.assertFalse(pane.jumpAncestor(0, outside["ref"], pane.property("reviewToken")))
        self.assertFalse(pane.jumpAncestor(0, root, "stale-token"))
        count = listing.sequence
        old_token = pane.property("reviewToken")
        self.capture("mini-explorer-breadcrumb-current")
        root_crumb.forceActiveFocus(Qt.TabFocusReason)
        QTest.qWait(60)
        self.assertEqual(viewport.property("contentX"), 0, "keyboard focus reveals earlier crumbs")
        self.assertEqual(listing.sequence, count, "scrolling and focus never scan")
        self.capture("mini-explorer-breadcrumb-root-focus")
        QTest.keyClick(self.window, Qt.Key_Space)
        self.assertEqual(listing.calls[-1], ("request", root))
        self.assertEqual(listing.sequence, count + 1, "direct jump reads only one ancestor")
        self.assertFalse(pane.jumpAncestor(0, root, old_token))
        self.assertEqual(self.find_item("miniExplorerRows").property("count"), 0)
        listing.finish(child, sibling, sequence=count)  # stale completion may not restore deep rows
        self.assertEqual(self.find_item("miniExplorerRows").property("count"), 0)
        listing.finish(child, sibling)
        self.assertTrue(forward.isEnabled())
        self.assertTrue(pane.forwardFolder())
        listing.finish(leaf)
        self.assertTrue(pane.forwardFolder())
        listing.finish(deep)
        self.assertEqual(pane.property("currentFolder"), leaf["ref"])
        self.assertTrue(forward.isEnabled(), "jump preserved the deeper forward chain")
        intermediate = self.find_item("miniExplorerCrumb-1")
        intermediate.forceActiveFocus(Qt.TabFocusReason)
        QTest.qWait(60)
        self.click("miniExplorerCrumb-1")
        self.assertEqual(listing.calls[-1], ("request", child["ref"]))
        listing.finish(leaf)
        self.assertTrue(pane.forwardFolder())
        listing.finish(deep)
        self.assertTrue(pane.jumpAncestor(1, child["ref"], pane.property("reviewToken")))
        listing.finish(status="invalid-folder")
        self.assertFalse(viewport.isVisible())
        self.assertFalse(forward.isEnabled())
        self.assertEqual(self.find_item("miniExplorerRows").property("count"), 0)
        self.assertTrue(pane.backFolder(), "a failed ancestor read can recover only to its visited parent")
        listing.finish(child, sibling)
        self.assertFalse(forward.isEnabled(), "failed ancestor read revokes the forward path")
        self.assertTrue(pane.enterFolder(child["ref"]))
        listing.finish(leaf)
        self.assertTrue(pane.enterFolder(leaf["ref"]))
        listing.finish(deep)
        self.assertTrue(pane.backFolder())
        listing.finish(leaf)
        self.assertTrue(pane.refreshFolder())
        listing.finish()  # The previously visited child is no longer in the refreshed review.
        count = listing.sequence
        self.assertFalse(pane.forwardFolder())
        self.assertEqual(listing.sequence, count)
        self.assertTrue(pane.backFolder())
        listing.finish(child, sibling)
        self.assertTrue(pane.enterFolder(sibling["ref"]))
        listing.finish()
        self.assertFalse(forward.isEnabled(), "a new branch clears the old forward chain")
        self.assertTrue(pane.backFolder())
        listing.finish(child, sibling)
        self.assertTrue(forward.isEnabled())
        self.capture("mini-explorer-forward-narrow")
        for key in ("miniExplorerBack", "miniExplorerForward", "miniExplorerRefresh", "miniExplorerChooseFolder"):
            item = self.find_item(key)
            x = item.mapToScene(QPointF(0,0)).x()
            self.assertGreaterEqual(x, 0, key)
            self.assertLessEqual(x + item.width(), self.window.width(), key)
        self.assertTrue(pane.scanFolder(QUrl("file:///fixture/other")))
        self.assertFalse(forward.isEnabled())
        listing.finish(child, sibling, sequence=listing.sequence - 1)
        self.assertEqual(self.find_item("miniExplorerRows").property("count"), 0)
        privacy.private = True
        privacy.changed.emit()
        QTest.qWait(100)
        listing.finish()
        self.assertNotEqual(self.window.property("mode"), "miniExplorer")
        count = listing.sequence
        privacy.private = False
        privacy.changed.emit()
        self.window.setProperty("mode", "miniExplorer")
        QTest.qWait(200)
        self.assertFalse(self.find_item("miniExplorerForward").isEnabled())
        self.assertFalse(self.find_item("miniExplorerBreadcrumb").isVisible())
        self.assertFalse(self.find_item("miniExplorerPane").jumpAncestor(0, root, old_token))
        self.assertEqual(self.find_item("miniExplorerRows").property("count"), 0)
        self.assertEqual(listing.sequence, count, "privacy release never replays a saved route")

    def test_organizer_selected_folder_listing_reviews_revalidates_and_clears(self):
        class Privacy(QObject):
            changed = Signal()
            private = False
            presenting = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: self.presenting, notify=changed)

        class Listing(QObject):
            changed = Signal()
            completed = Signal(str, "QVariantMap")
            private = False
            calls = []
            sequence = 0
            accepted = True

            def set_blocked(self, value):
                self.private = value
                if value:
                    self.cancel()
                self.changed.emit()
            blocked = Property(bool, lambda self: self.private, set_blocked, notify=changed)

            @Slot(QUrl, result=str)
            def request(self, url):
                self.sequence += 1
                self.calls.append(("request", url.toString()))
                return "token-" + str(self.sequence)

            @Slot()
            def cancel(self):
                self.calls.append(("cancel",))

            @Slot(str, "QVariantList", result=bool)
            def verify(self, token, rows):
                self.calls.append(("verify", token, rows))
                return self.accepted

        privacy, listing = Privacy(), Listing()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.engine.rootContext().setContextProperty("prizmaOrganizerFolderListing", listing)
        original = self.window.property("organizerStore")
        rows = [{"kind": "file", "ref": "file:///fixtures/folder/report.pdf"},
                {"kind": "folder", "ref": "file:///fixtures/folder/code"}]
        result = {"status": "ok", "items": rows, "skipped": 2, "truncated": False}
        try:
            self.window.setProperty("organizerStore", "")
            self.window.setProperty("mode", "organizer")
            QTest.qWait(350)
            pane = self.find_item("desktopOrganizerPane")
            self.assertEqual(listing.calls, [], "opening the page does not scan")
            self.assertFalse(pane.scanFolder(QUrl("https://example.test/files")))
            self.assertTrue(pane.scanFolder(QUrl("file:///fixtures/folder")))
            self.assertTrue(self.find_item("organizerFolderScanning").isVisible())
            self.assertEqual(self.window.property("organizerStore"), "")
            listing.completed.emit("token-1", result)
            QTest.qWait(150)
            self.assertEqual(self.find_item("organizerSmartRows").property("count"), 2)
            self.assertEqual(self.window.property("organizerStore"), "", "preview never writes")
            self.click("organizerSmartRow-0")
            listing.accepted = False
            self.click("organizerSmartApply")
            self.assertEqual(self.window.property("organizerStore"), "")
            self.assertTrue(any(call[0] == "verify" for call in listing.calls))
            self.assertIn("değişti", pane.property("feedback"))
            self.assertTrue(pane.scanFolder(QUrl("file:///fixtures/folder")))
            listing.completed.emit("token-2", result)
            QTest.qWait(100)
            self.click("organizerSmartRow-0")
            self.click("organizerSmartRow-1")
            listing.accepted = True
            self.click("organizerSmartApply")
            state = json.loads(self.window.property("organizerStore"))
            self.assertEqual(sum(len(group["items"]) for group in state["groups"]), 2)
            self.assertEqual(self.desktop.launched, [])
            self.click("organizerSmartUndo")
            self.assertEqual(self.window.property("organizerStore"), "")
            self.assertTrue(pane.scanFolder(QUrl("file:///fixtures/folder")))
            listing.completed.emit("token-3", {"status": "folder-limit", "items": []})
            QTest.qWait(100)
            self.assertIsNone(pane.property("smartPlan"))
            self.assertIn("512", pane.property("feedback"))
            self.assertTrue(pane.scanFolder(QUrl("file:///fixtures/folder")), "failure permits an explicit retry")
            privacy.private = True
            privacy.changed.emit()
            QTest.qWait(100)
            listing.completed.emit("token-4", result)
            QTest.qWait(100)
            self.assertIsNone(pane.property("smartPlan"))
            self.assertFalse(pane.scanFolder(QUrl("file:///fixtures/folder")))
            self.assertEqual(self.window.property("organizerStore"), "")
        finally:
            self.window.setProperty("organizerStore", original)

    def test_desktop_organizer_reference_ui_privacy_and_explicit_open(self):
        class OrganizerTools(QObject):
            privacyChanged = Signal()

            def __init__(self):
                super().__init__()
                self.private = False
                self.presenting = False
                self.opened = []

            clipboardPrivate = Property(bool, lambda self: self.private, notify=privacyChanged)
            presentationMode = Property(bool, lambda self: self.presenting, notify=privacyChanged)

            @Slot(QUrl, result=bool)
            def openLocalFile(self, url):
                self.opened.append(url.toString())
                return True

        tools = self.keep = OrganizerTools()
        self.engine.rootContext().setContextProperty("notchTools", tools)
        previous = self.window.property("organizerStore")
        try:
            self.window.setProperty("organizerStore", "")
            self.window.setProperty("mode", "organizer")
            QTest.qWait(350)
            self.click("organizerNew")
            self.find_item("organizerName").setProperty("text", "Work")
            self.click("organizerNameSave")
            self.click("organizerApps")
            self.click("organizerApp-browser.desktop")
            pane = self.find_item("desktopOrganizerPane")
            # A fixture for the exact dialog-acceptance path; no native dialog,
            # real file probing, Desktop enumeration or OS app opening.
            self.assertTrue(pane.addReference("file", "file:///fixtures/report.txt", "g1"))
            self.assertFalse(pane.addReference("file", "https://example.test/private", "g1"))
            self.assertEqual(self.desktop.launched, [])
            self.assertEqual(tools.opened, [])
            self.capture("organizer-reference-list")
            self.click("organizerOpen-1")
            self.assertEqual(tools.opened, ["file:///fixtures/report.txt"])
            self.click("organizerOpen-0")
            self.assertEqual(self.desktop.launched, ["browser.desktop"])
            self.window.setProperty("mode", "organizer")
            QTest.qWait(300)
            self.click("organizerRename")
            self.find_item("organizerName").setProperty("text", "Writing")
            self.click("organizerNameSave")
            self.assertEqual(json.loads(self.window.property("organizerStore"))["groups"][0]["name"], "Writing")
            pane = self.find_item("desktopOrganizerPane")
            saved = self.window.property("organizerStore")
            tools.private = True
            tools.privacyChanged.emit()
            QTest.qWait(100)
            self.assertIsNone(pane.property("modelState"))
            self.assertFalse(pane.addReference("folder", "file:///fixtures/docs", "g1"))
            self.assertEqual(self.window.property("organizerStore"), saved)
            tools.private = False
            tools.privacyChanged.emit()
            QTest.qWait(100)
            self.click("organizerRemove-1")
            self.assertEqual(len(json.loads(self.window.property("organizerStore"))["groups"][0]["items"]), 1)
            self.click("organizerRemoveGroup")
            self.click("organizerConfirmRemove")
            self.assertEqual(json.loads(self.window.property("organizerStore"))["groups"], [])
            before_smart = self.window.property("organizerStore")
            self.assertTrue(pane.startSmart([{"kind":"file","ref":"file:///fixtures/Report.PDF"},
                                             {"kind":"folder","ref":"file:///fixtures/Code"}]),
                            f"available={pane.property('available')} feedback={pane.property('feedback')}")
            QTest.qWait(80)
            self.assertEqual(self.window.property("organizerStore"), before_smart)
            self.assertEqual(self.find_item("organizerSmartRows").property("count"), 2)
            row = self.find_item("organizerSmartRow-0")
            self.assertEqual(self.find_item("organizerSmartTitle-0").property("color"), row.property("face"))
            self.assertEqual(self.find_item("organizerSmartDetail-0").property("color"), row.property("face"))
            self.capture("organizer-smart-review")
            self.click("organizerSmartRow-1")
            self.click("organizerSmartApply")
            groups = json.loads(self.window.property("organizerStore"))["groups"]
            self.assertEqual(len(groups), 1)
            self.assertEqual(groups[0]["items"][0]["ref"], "file:///fixtures/Report.PDF")
            self.click("organizerSmartUndo")
            self.assertEqual(self.window.property("organizerStore"), before_smart)
            tools.presenting = True
            tools.privacyChanged.emit()
            QTest.qWait(100)
            self.assertNotEqual(self.window.property("mode"), "organizer")
        finally:
            self.window.setProperty("organizerStore", previous)

    def test_organizer_moves_only_selected_reference_after_preview(self):
        class Tools(QObject):
            privacyChanged=Signal()
            private=False
            clipboardPrivate=Property(bool,lambda self:self.private,notify=privacyChanged)
            presentationMode=Property(bool,lambda self:False,constant=True)
            opened=[]
            @Slot(QUrl,result=bool)
            def openLocalFile(self,url):
                self.opened.append(url.toString())
                return True
        tools=Tools()
        self.engine.rootContext().setContextProperty("notchTools",tools)
        previous=self.window.property("organizerStore")
        fixture={"version":1,"nextId":4,"groups":[
            {"id":"g1","name":"Work","items":[{"kind":"file","ref":"file:///fixture/report.txt","label":"report.txt"},{"kind":"app","ref":"browser.desktop","label":"Browser"}]},
            {"id":"g2","name":"Archive","items":[]},
            {"id":"g3","name":"Duplicate","items":[{"kind":"file","ref":"file:///fixture/report.txt","label":"report.txt"}]}
        ]}
        raw=json.dumps(fixture,separators=(",",":"))
        try:
            self.window.setProperty("organizerStore",raw)
            self.window.setProperty("mode","organizer")
            QTest.qWait(400)
            pane=self.window.findChild(QObject,"desktopOrganizerPane")
            self.click("organizerMove-0")
            self.assertEqual(self.window.property("organizerStore"),raw)
            target=self.window.findChild(QObject,"organizerMoveTarget")
            self.assertTrue(target.hasActiveFocus())
            self.assertEqual(target.property("count"),1,"duplicate target excluded")
            self.assertFalse(self.window.findChild(QObject,"organizerMoveApply").isEnabled())
            QTest.keyClick(self.window,Qt.Key_Down)
            QTest.keyClick(self.window,Qt.Key_Return)
            QTest.qWait(150)
            self.assertTrue(self.window.findChild(QObject,"organizerMoveApply").isEnabled())
            self.capture("organizer-move-review")
            QTest.keyClick(self.window,Qt.Key_Tab)
            QTest.keyClick(self.window,Qt.Key_Tab)
            apply=self.window.findChild(QObject,"organizerMoveApply")
            self.assertTrue(apply.hasActiveFocus())
            QTest.keyClick(self.window,Qt.Key_Space)
            QTest.qWait(150)
            result=json.loads(self.window.property("organizerStore"))
            self.assertEqual(result["groups"][0]["items"],[fixture["groups"][0]["items"][1]])
            self.assertEqual(result["groups"][1]["items"],[fixture["groups"][0]["items"][0]])
            self.assertEqual(result["groups"][2],fixture["groups"][2])
            self.assertEqual(tools.opened,[])
            self.assertEqual(self.desktop.launched,[])
            self.window.setProperty("organizerStore",raw)
            QTest.qWait(150)
            pane.choose("g1")
            self.click("organizerMove-0")
            target=self.window.findChild(QObject,"organizerMoveTarget")
            QTest.keyClick(self.window,Qt.Key_Down)
            QTest.keyClick(self.window,Qt.Key_Return)
            QTest.qWait(100)
            changed=json.loads(raw); changed["groups"][2]["name"]="External change"
            changed_raw=json.dumps(changed,separators=(",",":"))
            self.window.setProperty("organizerStore",changed_raw)
            QTest.qWait(100)
            self.assertFalse(pane.applyReferenceMove())
            self.assertEqual(self.window.property("organizerStore"),changed_raw)
            self.click("organizerMove-0")
            self.click("organizerMoveCancel")
            self.assertIsNone(pane.property("moveDraft"))
            self.assertEqual(self.window.property("organizerStore"),changed_raw)
            self.click("organizerMove-0")
            tools.private=True; tools.privacyChanged.emit()
            QTest.qWait(100)
            self.assertFalse(pane.applyReferenceMove())
            self.assertIsNone(pane.property("moveDraft"))
            self.assertEqual(self.window.property("organizerStore"),changed_raw)
            tools.private=False; tools.privacyChanged.emit()
            QTest.qWait(100)
            self.click("organizerMove-0")
            self.window.setProperty("mode","")
            QTest.qWait(350)
            self.window.setProperty("mode","organizer")
            QTest.qWait(350)
            pane=self.window.findChild(QObject,"desktopOrganizerPane")
            self.assertIsNone(pane.property("moveDraft"))
            self.assertFalse(pane.applyReferenceMove())
            self.assertEqual(self.window.property("organizerStore"),changed_raw)
        finally:
            self.window.setProperty("organizerStore",previous)

    def test_desktop_today_quick_routes_open_existing_pages_without_device_actions(self):
        class BoardTools(QObject):
            changed = Signal()
            private = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: False, constant=True)
        class QuickSession(QObject):
            readyChanged = Signal()
            volumeFeedback = Signal(int,bool)
            microphoneFeedback = Signal(bool)
            ready = True
            audioReady = Property(bool, lambda self:self.ready, notify=readyChanged)
            deviceRefreshes = 0
            volume_requests = []
            mute_requests = 0
            devices = Property("QVariantMap", lambda self: {}, constant=True)
            metrics = Property("QVariantMap", lambda self: {"cpu":24,"memory":51,"battery":76}, constant=True)
            media = Property("QVariantMap", lambda self: {}, constant=True)
            volume = Property(int, lambda self:63, constant=True)
            muted = Property(bool, lambda self:False, constant=True)
            @Slot()
            def refreshDevices(self):
                self.deviceRefreshes += 1
            @Slot(int)
            def setVolume(self, value):
                self.volume_requests.append(value)
            @Slot()
            def toggleMute(self):
                self.mute_requests += 1
        class QuickStudio(StudioBoundary):
            refreshes = 0
            selections = []
            @Slot()
            def refreshAudio(self):
                self.refreshes += 1
            @Slot(bool,str)
            def selectAudio(self, input_, name):
                self.selections.append((input_,name))
        tools,session,studio=BoardTools(), QuickSession(), QuickStudio()
        self.engine.rootContext().setContextProperty("notchTools",tools)
        self.engine.rootContext().setContextProperty("prizmaSession",session)
        self.engine.rootContext().setContextProperty("prizmaDeviceStudio",studio)
        keys=("organizerStore","organizerTodaySide","organizerTodayCards","organizerTodayDensity")
        previous={key:self.window.property(key) for key in keys}
        board=None
        try:
            self.window.setProperty("organizerStore",'{"version":1,"nextId":1,"groups":[]}')
            self.window.setProperty("organizerTodaySide","right")
            self.window.setProperty("organizerTodayCards",'["weather","agenda","tasks","focus","media"]')
            self.window.setProperty("organizerTodayDensity","normal")
            self.assertTrue(self.window.openOrganizerBoard())
            QTest.qWait(100)
            board=self.window.findChild(QObject,"desktopOrganizerBoard")
            board.setWidth(752)
            board.setHeight(600)
            QTest.qWait(100)
            rail=board.findChild(QObject,"desktopTodayPane")
            def routes():
                value=rail.property("quickRoutes")
                return value.toVariant() if isinstance(value,QJSValue) else value
            def item(name):
                def walk(parent):
                    for child in parent.childItems():
                        yield child
                        yield from walk(child)
                return next(obj for obj in walk(board.contentItem()) if obj.objectName() == name)
            def click(name):
                button=item(name)
                self.assertTrue(button.isVisible() and button.isEnabled(),name)
                QTest.mouseClick(board,Qt.LeftButton,Qt.NoModifier,
                    button.mapToScene(QPointF(button.width()/2,button.height()/2)).toPoint())
                QTest.qWait(400)
            self.assertEqual(routes(),["controls","mixer","battery"])
            self.assertEqual(studio.refreshes,0)
            self.assertEqual(session.deviceRefreshes,0)
            self.grab(board,"desktop-today-quick-links")
            click("todayQuick_controls")
            self.assertEqual(self.window.property("mode"),"controls")
            self.assertTrue(self.find_item("volumeSlider").isVisible())
            click("todayQuick_mixer")
            self.assertEqual(self.window.property("mode"),"mixer")
            self.assertTrue(studio.open_mixer)
            self.assertGreater(studio.refreshes,0)
            self.window.setProperty("organizerTodayDensity","compact")
            QTest.qWait(100)
            self.assertTrue(item("todayQuick_battery").property("iconOnly"))
            click("todayQuick_battery")
            self.assertEqual(self.window.property("mode"),"battery")
            session.ready=False
            session.readyChanged.emit()
            QTest.qWait(80)
            self.assertEqual(routes(),["battery"])
            self.assertFalse(board.openTodayShortcut("mixer"))
            self.assertFalse(board.openTodayShortcut("controls"))
            self.assertFalse(board.openTodayShortcut("launch"))
            self.assertEqual(self.window.property("mode"),"battery")
            session.ready=True
            session.readyChanged.emit()
            QTest.qWait(80)
            self.window.setProperty("organizerTodayCards",'["weather","agenda","tasks","focus","media","system"]')
            QTest.qWait(80)
            self.assertEqual(routes(),[])
            self.assertFalse(board.openTodayShortcut("controls"))
            self.window.setProperty("mode","")
            self.assertFalse(board.openTodayShortcut("battery"))
            tools.private=True
            tools.changed.emit()
            QTest.qWait(80)
            self.assertFalse(board.isVisible())
            self.assertFalse(board.openTodayShortcut("mixer"))
            self.assertEqual(session.volume_requests,[])
            self.assertEqual(session.mute_requests,0)
            self.assertEqual(studio.levels,[])
            self.assertEqual(studio.muted,[])
            self.assertEqual(studio.selections,[])
            self.assertEqual(self.desktop.launched,[])
        finally:
            if board is not None:
                board.close()
            for key,value in previous.items():
                self.window.setProperty(key,value)

    def test_desktop_today_week_agenda_opens_existing_calendar(self):
        class BoardTools(QObject):
            clipboardPrivate = Property(bool, lambda self: False, constant=True)
            presentationMode = Property(bool, lambda self: False, constant=True)
        tools = BoardTools()
        self.engine.rootContext().setContextProperty("notchTools",tools)
        planner = PlannerBoundary()
        today = QDateTime.currentDateTime().date()
        planner.rows = [
            {"id":"day", "title":"Today fixture", "date":today.toString("yyyy-MM-dd"), "allDay":True},
            {"id":"future", "title":"Future appointment", "date":today.addDays(2).toString("yyyy-MM-dd"),
             "time":"12:00","link":"https://private.invalid"}
        ]
        self.engine.rootContext().setContextProperty("prizmaPlanner",planner)
        keys = ("organizerStore","organizerTodaySide","organizerTodayOrder","organizerTodayCards")
        previous = {key:self.window.property(key) for key in keys}
        board = None
        try:
            self.window.setProperty("organizerStore",'{"version":1,"nextId":1,"groups":[]}')
            self.window.setProperty("organizerTodaySide","right")
            self.window.setProperty("organizerTodayCards",'["weather","focus","tasks","media","system"]')
            self.window.setProperty("mode","organizer")
            self.assertTrue(self.window.openOrganizerBoard())
            QTest.qWait(120)
            board = self.window.findChild(QObject,"desktopOrganizerBoard")
            board.setWidth(704)
            board.setHeight(640)
            QTest.qWait(120)
            rail = board.findChild(QObject,"desktopTodayPane")
            self.assertFalse(rail.property("agendaWeek"))
            def click(name):
                target = board.findChild(QObject,name)
                self.assertTrue(target.isVisible() and target.isEnabled(),name)
                QTest.mouseClick(board,Qt.LeftButton,Qt.NoModifier,
                    target.mapToScene(QPointF(target.width()/2,target.height()/2)).toPoint())
                QTest.qWait(100)
            before_mode=self.window.property("mode")
            click("todayAgendaWeek")
            self.assertTrue(rail.property("agendaWeek"))
            rows=rail.property("weekAgenda")
            rows=rows.toVariant() if isinstance(rows,QJSValue) else rows
            self.assertEqual(len(rows),7)
            self.assertEqual(rows[2]["first"]["title"],"Future appointment")
            self.assertNotIn("link",rows[2]["first"])
            self.assertEqual(self.window.property("mode"),before_mode)
            self.grab(board,"desktop-today-week-board")
            click("todayShortcut_todayAgenda")
            self.assertEqual(self.window.property("mode"),"calendar")
            self.assertEqual(len(planner.rows),2)
            self.assertEqual(planner.joined,[])
        finally:
            if board is not None:
                board.close()
            for key,value in previous.items():
                self.window.setProperty(key,value)

    def test_desktop_today_focus_actions_route_to_exact_existing_countdown(self):
        class BoardTools(QObject):
            privacyChanged = Signal()
            private = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=privacyChanged)
            presentationMode = Property(bool, lambda self: False, constant=True)
        tools = BoardTools()
        self.engine.rootContext().setContextProperty("notchTools", tools)
        keys = ("organizerStore", "organizerTodaySide", "organizerTodayOrder", "organizerTodayCards", "showStopwatch",
                "timerMinutes", "pausedSeconds", "timerDeadline", "focusSessionStarted", "focusProjectName", "timerFinishedUntil", "timerReviewDeadline")
        previous = {k: self.window.property(k) for k in keys}
        board = None
        try:
            self.window.setProperty("organizerStore", '{"version":1,"nextId":1,"groups":[]}')
            self.window.setProperty("organizerTodaySide", "right")
            self.window.setProperty("organizerTodayCards", "[]")
            self.window.setProperty("organizerTodayOrder", '["focus","weather","agenda","tasks","media","system"]')
            self.window.setProperty("mode", "organizer")
            self.window.selectTime(25)
            self.assertTrue(self.window.openOrganizerBoard())
            QTest.qWait(120)
            board = self.window.findChild(QObject, "desktopOrganizerBoard")
            board.setWidth(704)
            QTest.qWait(100)
            def item(name):
                def walk(parent):
                    for child in parent.childItems():
                        yield child
                        yield from walk(child)
                return next(obj for obj in walk(board.contentItem()) if obj.objectName() == name)
            def click(name):
                target = item(name)
                self.assertTrue(target.isVisible() and target.isEnabled(), name)
                point = target.mapToScene(QPointF(target.width()/2,target.height()/2))
                QTest.mouseClick(board, Qt.LeftButton, Qt.NoModifier, point.toPoint())
                QTest.qWait(80)
            self.assertFalse(self.window.property("timerRunning"), "opening the board cannot start focus")
            self.assertEqual(item("todayFocusToggle").property("actionId"), "start")
            self.grab(board, "desktop-today-focus-ready")
            click("todayFocusToggle")
            self.assertTrue(self.window.property("timerRunning"))
            self.assertNotEqual(self.window.property("mode"), "focus", "direct action must not navigate to FocusPane")
            self.window.setProperty("focusProjectName", "Fixture project")
            self.assertEqual(item("todayFocusToggle").property("actionId"), "pause")
            self.assertFalse(board.applyFocusAction("start"))
            self.assertFalse(board.applyFocusAction("reset"))
            self.assertTrue(self.window.property("timerRunning"))
            click("todayFocusToggle")
            self.assertFalse(self.window.property("timerRunning"))
            self.assertTrue(self.window.property("focusSessionStarted"))
            seconds = self.window.property("remainingSeconds")
            self.assertGreater(seconds, 0)
            self.assertEqual(item("todayFocusToggle").property("actionId"), "resume")
            self.grab(board, "desktop-today-focus-paused")
            self.assertFalse(board.applyFocusAction("pause"))
            self.assertFalse(self.window.property("timerRunning"))
            click("todayFocusToggle")
            self.assertTrue(self.window.property("timerRunning"))
            self.assertEqual(self.window.property("focusProjectName"), "Fixture project")
            self.assertLessEqual(self.window.property("remainingSeconds"), seconds)
            self.assertEqual(self.window.property("timerMinutes"), 25)
            self.window.setProperty("showStopwatch", True)
            QTest.qWait(40)
            self.assertFalse(item("todayFocusToggle").isVisible())
            self.assertFalse(board.applyFocusAction("pause"))
            self.assertTrue(self.window.property("timerRunning"))
            self.window.setProperty("showStopwatch", False)
            self.window.setProperty("organizerTodayCards", '["focus"]')
            QTest.qWait(40)
            self.assertFalse(item("todayFocusToggle").isVisible())
            self.assertFalse(board.applyFocusAction("pause"))
            self.window.setProperty("organizerTodayCards", "[]")
            QTest.qWait(40)
            click("todayCardSettings")
            self.assertFalse(board.applyFocusAction("pause"))
            click("todayCardSettings")
            tools.private = True
            tools.privacyChanged.emit()
            QTest.qWait(80)
            self.assertFalse(board.isVisible())
            self.assertFalse(board.applyFocusAction("pause"))
            self.assertTrue(self.window.property("timerRunning"), "privacy blocks the control, not the independent timer")
        finally:
            if board is not None:
                board.close()
            self.window.selectTime(25)
            for k, value in previous.items():
                self.window.setProperty(k, value)

    def test_desktop_board_pointer_reference_drop_requires_atomic_review(self):
        class BoardTools(QObject):
            privacyChanged = Signal()
            private = False
            opened = []
            clipboardPrivate = Property(bool, lambda self: self.private, notify=privacyChanged)
            presentationMode = Property(bool, lambda self: False, constant=True)
            @Slot(QUrl, result=bool)
            def openLocalFile(self, url):
                self.opened.append(url.toString())
                return True
        tools = BoardTools()
        self.engine.rootContext().setContextProperty("notchTools", tools)
        keys = ("organizerStore", "organizerLayout", "organizerTodaySide")
        previous = {k:self.window.property(k) for k in keys}
        report = {"kind":"file","ref":"file:///fixture/Report.txt","label":"Report.txt"}
        fixture = {"version":1,"nextId":5,"groups":[
            {"id":"g1","name":"Source","items":[report,{"kind":"app","ref":"browser.desktop","label":"Firefox"}]},
            {"id":"g2","name":"Target","items":[{"kind":"folder","ref":"file:///fixture/Code","label":"Code"}]},
            {"id":"g3","name":"Duplicate","items":[report]},
            {"id":"g4","name":"Full","items":[{"kind":"file","ref":f"file:///fixture/full{i}.txt","label":f"full{i}.txt"} for i in range(24)]}]}
        board = None
        try:
            original = json.dumps(fixture)
            self.window.setProperty("organizerStore", original)
            writes = []
            self.window.organizerStoreChanged.connect(lambda: writes.append(self.window.property("organizerStore")))
            self.window.setProperty("organizerLayout", '{"version":1,"entries":[{"id":"g1","x":null,"y":null,"size":"regular","collapsed":false,"view":"grid"}]}')
            self.window.setProperty("organizerTodaySide", "off")
            self.assertTrue(self.window.openOrganizerBoard())
            QTest.qWait(150)
            board = self.window.findChild(QObject,"desktopOrganizerBoard")
            board.setWidth(800); board.setHeight(640)
            QTest.qWait(80)
            def item(name):
                def walk(parent):
                    for child in parent.childItems():
                        yield child
                        yield from walk(child)
                return next(obj for obj in walk(board.contentItem()) if obj.objectName() == name)
            def center(name):
                obj = item(name)
                return obj.mapToScene(QPointF(obj.width()/2,obj.height()/2)).toPoint()
            def click(name):
                QTest.mouseClick(board, Qt.LeftButton, Qt.NoModifier, center(name))
                QTest.qWait(80)
            def begin_drag(source, target):
                start, end = center(source), center(target)
                QTest.mousePress(board, Qt.LeftButton, Qt.NoModifier, start)
                for step in range(1,7):
                    QTest.mouseMove(board, start+(end-start)*step/6, delay=20)
                QTest.qWait(30)
                return end
            def finish_drag(end):
                QTest.mouseRelease(board, Qt.LeftButton, Qt.NoModifier, end)
                QTest.qWait(80)
            click("boardOpen-g1-0")
            self.assertEqual(tools.opened,[report["ref"]], "simple click opens exactly one reference")
            end = begin_drag("boardOpen-g1-0", "boardGroup-g2")
            self.assertEqual(board.property("referenceDropTarget"), "g2")
            self.assertEqual(self.window.property("organizerStore"), original)
            self.grab(board,"desktop-board-refdrag-target")
            finish_drag(end)
            self.assertTrue(item("boardMoveReview").isVisible())
            self.assertEqual(item("boardMoveReviewLabel").property("text"), "Report.txt · Source → Target")
            self.assertEqual(self.window.property("organizerStore"), original, "drop is draft only")
            self.grab(board,"desktop-board-refdrag-review")
            click("boardMoveCancel")
            self.assertEqual(self.window.property("organizerStore"), original)
            for target in ("boardGroup-g3", "boardGroup-g4"):
                end = begin_drag("boardOpen-g1-0", target)
                self.assertEqual(board.property("referenceDropTarget"), "", target)
                finish_drag(end)
                self.assertFalse(item("boardMoveReview").isVisible())
                self.assertEqual(self.window.property("organizerStore"), original)
            # A hidden eligible card underneath an ineligible top card must
            # not be chosen by rectangular hit testing.
            before_layout = self.window.property("organizerLayout")
            overlap = json.loads(before_layout)
            overlap["entries"] += [{"id":id,"x":0.45,"y":0,"size":"regular","collapsed":False} for id in ("g2","g3")]
            self.window.setProperty("organizerLayout", json.dumps(overlap))
            QTest.qWait(60)
            end = begin_drag("boardOpen-g1-0", "boardGroup-g2")
            self.assertEqual(board.property("referenceDropTarget"), "")
            finish_drag(end)
            self.assertFalse(item("boardMoveReview").isVisible())
            self.window.setProperty("organizerLayout", before_layout)
            QTest.qWait(60)
            start = center("boardOpen-g1-0")
            outside = QPoint(1, board.height()-1)
            QTest.mousePress(board, Qt.LeftButton, Qt.NoModifier, start)
            QTest.mouseMove(board, outside, delay=30)
            finish_drag(outside)
            self.assertFalse(item("boardMoveReview").isVisible())
            self.assertEqual(writes, [], "outside drop cannot write or open")
            end = begin_drag("boardOpen-g1-0", "boardGroup-g2")
            QTest.keyClick(board, Qt.Key_Escape)
            finish_drag(end)
            self.assertFalse(item("boardMoveReview").isVisible())
            self.assertEqual(self.window.property("organizerStore"), original)
            end = begin_drag("boardOpen-g1-0", "boardGroup-g2")
            finish_drag(end)
            click("boardMoveApply")
            moved = json.loads(self.window.property("organizerStore"))
            self.assertEqual(len(writes), 1, "Apply commits both group arrays with one assignment")
            self.assertFalse(board.applyReferenceMove(), "review is single-use")
            self.assertEqual(len(writes), 1)
            self.assertEqual(moved["groups"][0]["items"], fixture["groups"][0]["items"][1:])
            self.assertEqual(moved["groups"][1]["items"], fixture["groups"][1]["items"] + [report])
            self.assertEqual(tools.opened,[report["ref"]], "drag/drop/apply itself never opens any reference")
            self.assertEqual(self.desktop.launched,[])
            # The reverse move is now draft; unrelated source change invalidates it.
            end = begin_drag("boardOpen-g2-1", "boardGroup-g1")
            finish_drag(end)
            self.assertTrue(item("boardMoveReview").isVisible())
            moved["groups"][2]["name"] = "Changed"
            stale = json.dumps(moved)
            self.window.setProperty("organizerStore", stale)
            QTest.qWait(80)
            self.assertFalse(item("boardMoveReview").isVisible())
            self.assertFalse(board.applyReferenceMove())
            self.assertEqual(self.window.property("organizerStore"),stale)
            end = begin_drag("boardOpen-g2-1", "boardGroup-g1")
            finish_drag(end)
            self.assertTrue(item("boardMoveReview").isVisible())
            tools.private = True
            tools.privacyChanged.emit()
            QTest.qWait(80)
            self.assertFalse(board.isVisible())
            self.assertFalse(board.applyReferenceMove())
            self.assertEqual(self.window.property("organizerStore"),stale)
        finally:
            if board is not None: board.close()
            for k,v in previous.items(): self.window.setProperty(k,v)

    def test_desktop_board_icon_grid_is_per_group_and_routes_exact_references(self):
        class BoardTools(QObject):
            privacyChanged = Signal()
            private = False
            opened = []
            clipboardPrivate = Property(bool, lambda self: self.private, notify=privacyChanged)
            presentationMode = Property(bool, lambda self: False, constant=True)
            @Slot(QUrl, result=bool)
            def openLocalFile(self, url):
                self.opened.append(url.toString())
                return True
        tools = BoardTools()
        self.engine.rootContext().setContextProperty("notchTools", tools)
        keys = ("organizerStore", "organizerLayout", "organizerTodaySide")
        previous = {k:self.window.property(k) for k in keys}
        fixture = {"version":1,"nextId":3,"groups":[
            {"id":"g1","name":"Work","items":[{"kind":"file","ref":"file:///fixture/Report.txt","label":"Report.txt"},
                {"kind":"app","ref":"browser.desktop","label":"Firefox"},{"kind":"folder","ref":"file:///fixture/Code","label":"Code"}]},
            {"id":"g2","name":"Other","items":[{"kind":"file","ref":"file:///fixture/Notes.txt","label":"Notes.txt"}]}]}
        board = None
        try:
            self.window.setProperty("organizerStore", json.dumps(fixture))
            legacy = '{"version":1,"entries":[{"id":"g1","x":null,"y":null,"size":"regular","collapsed":false}]}'
            self.window.setProperty("organizerLayout", legacy)
            self.window.setProperty("organizerTodaySide", "off")
            self.assertTrue(self.window.openOrganizerBoard())
            QTest.qWait(180)
            board = self.window.findChild(QObject,"desktopOrganizerBoard")
            board.setWidth(800)
            QTest.qWait(80)
            def item(name):
                def walk(parent):
                    for child in parent.childItems():
                        yield child
                        yield from walk(child)
                return next(obj for obj in walk(board.contentItem()) if obj.objectName() == name)
            def click(name):
                target = item(name)
                self.assertTrue(target.isVisible() and target.isEnabled(), name)
                QTest.mouseClick(board, Qt.LeftButton, Qt.NoModifier, target.mapToScene(QPointF(target.width()/2,target.height()/2)).toPoint())
                QTest.qWait(80)
            self.assertEqual(self.window.property("organizerLayout"), legacy, "legacy view must not be silently rewritten")
            self.assertEqual(item("boardOpen-g1-0").x(), item("boardOpen-g1-1").x())
            click("boardView-g1")
            view = item("boardContents-g1")
            self.assertTrue(view.property("gridMode"))
            self.assertFalse(item("boardContents-g2").property("gridMode"))
            self.assertEqual(item("boardOpen-g1-0").property("text"), "Report.txt")
            self.assertEqual(item("boardOpen-g1-1").property("text"), "Firefox")
            self.assertEqual(item("boardOpen-g1-2").property("text"), "Code")
            self.assertNotEqual(item("boardOpen-g1-0").x(), item("boardOpen-g1-1").x())
            self.assertEqual(item("boardOpen-g1-0").y(), item("boardOpen-g1-1").y())
            stored = json.loads(self.window.property("organizerLayout"))
            self.assertEqual(stored["entries"][0]["view"], "grid")
            self.assertEqual(stored["entries"][0]["size"], "regular")
            self.assertNotIn("file:", self.window.property("organizerLayout"))
            self.grab(board, "desktop-board-icon-grid")
            click("boardOpen-g1-0")
            self.assertEqual(tools.opened, ["file:///fixture/Report.txt"])
            item("boardOpen-g1-1").forceActiveFocus(Qt.TabFocusReason)
            QTest.keyClick(board, Qt.Key_Space)
            QTest.qWait(50)
            self.assertEqual(self.desktop.launched, ["browser.desktop"])
            click("boardSize-g1")
            self.assertTrue(item("boardContents-g1").property("gridMode"))
            self.assertGreaterEqual(item("boardContents-g1").property("columnCount"), 2)
            click("boardSize-g1")  # large -> compact
            self.assertTrue(item("boardContents-g1").property("gridMode"))
            self.assertEqual(item("boardContents-g1").property("columnCount"), 2)
            self.grab(board, "desktop-board-icon-grid-compact")
            view = item("boardContents-g1")
            self.assertGreater(view.property("contentHeight"), view.height())
            item("boardOpen-g1-2").forceActiveFocus(Qt.TabFocusReason)
            QTest.qWait(60)
            self.assertGreater(view.property("contentY"), 0, "keyboard focus must scroll clipped grid references into view")
            QTest.keyClick(board, Qt.Key_Space)
            QTest.qWait(60)
            self.assertEqual(tools.opened, ["file:///fixture/Report.txt", "file:///fixture/Code"])
            click("boardCollapse-g1")
            self.assertFalse(item("boardContents-g1").isVisible())
            self.assertFalse(item("boardView-g1").isVisible())
            click("boardCollapse-g1")
            self.assertTrue(item("boardContents-g1").property("gridMode"))
            board.setWidth(450)
            QTest.qWait(80)
            card = item("boardGroup-g1")
            self.assertLessEqual(card.x() + card.width(), item("boardViewport").property("contentWidth"))
            self.assertTrue(item("boardContents-g1").property("gridMode"))
            board.setWidth(800)
            QTest.qWait(80)
            board.close()
            QTest.qWait(80)
            self.assertTrue(self.window.openOrganizerBoard())
            QTest.qWait(100)
            self.assertTrue(item("boardContents-g1").property("gridMode"))
            # Enlarged cards may overlap by design; raise the chosen group's
            # own header first just as keyboard users can do.
            item("boardMove-g1").forceActiveFocus(Qt.TabFocusReason)
            QTest.qWait(40)
            click("boardView-g1")
            self.assertFalse(item("boardContents-g1").property("gridMode"))
            click("boardView-g1")
            self.assertTrue(item("boardContents-g1").property("gridMode"))
            click("boardReset-g1")
            self.assertFalse(item("boardContents-g1").property("gridMode"))
            self.assertEqual(json.loads(self.window.property("organizerStore")), fixture)
            tools.private = True
            tools.privacyChanged.emit()
            QTest.qWait(80)
            self.assertFalse(board.isVisible())
        finally:
            if board is not None:
                board.close()
            for k,v in previous.items(): self.window.setProperty(k,v)

    def test_desktop_board_visibility_preserves_layout_and_reference_data(self):
        class BoardTools(QObject):
            privacyChanged = Signal()
            private = False
            opened = []
            clipboardPrivate = Property(bool, lambda self: self.private, notify=privacyChanged)
            presentationMode = Property(bool, lambda self: False, constant=True)
            @Slot(QUrl, result=bool)
            def openLocalFile(self, url):
                self.opened.append(url.toString())
                return True
        tools = self.keep = BoardTools()
        self.engine.rootContext().setContextProperty("notchTools", tools)
        keys = ("organizerStore", "organizerLayout", "organizerTodaySide")
        previous = {k:self.window.property(k) for k in keys}
        fixture = {"version":1,"nextId":3,"groups":[
            {"id":"g1","name":"Work","items":[{"kind":"file","ref":"file:///fixture/Report.txt","label":"Report.txt"}]},
            {"id":"g2","name":"Other","items":[{"kind":"file","ref":"file:///fixture/Notes.txt","label":"Notes.txt"}]}]}
        raw = json.dumps(fixture)
        legacy = {"version":1,"entries":[{"id":"g1","x":0.1,"y":0.2,"size":"compact","collapsed":False,"view":"grid"}]}
        board = None
        try:
            self.window.setProperty("organizerStore", raw)
            self.window.setProperty("organizerLayout", json.dumps(legacy))
            self.window.setProperty("organizerTodaySide", "off")
            self.assertTrue(self.window.openOrganizerBoard())
            QTest.qWait(180)
            board = self.window.findChild(QObject,"desktopOrganizerBoard")
            board.setWidth(800)
            QTest.qWait(80)
            def item(name):
                def walk(parent):
                    for child in parent.childItems():
                        yield child
                        yield from walk(child)
                return next(obj for obj in walk(board.contentItem()) if obj.objectName() == name)
            def click(name):
                target = item(name)
                self.assertTrue(target.isVisible() and target.isEnabled(), name)
                QTest.mouseClick(board, Qt.LeftButton, Qt.NoModifier, target.mapToScene(QPointF(target.width()/2,target.height()/2)).toPoint())
                QTest.qWait(100)
            def snapshot():
                return {"groups":self.window.property("organizerStore"),"layout":self.window.property("organizerLayout")}
            card = item("boardGroup-g1")
            other = item("boardGroup-g2")
            before = (card.x(),card.y(),card.width(),card.height(),other.x(),other.y())
            stale = snapshot()
            self.assertFalse(item("boardRestoreHidden").isVisible())
            click("boardHide-g1")
            self.assertFalse(card.isVisible())
            self.assertTrue(other.isVisible())
            self.assertFalse(board.setGroupHidden("g2", True, stale), "stale layout may not write")
            self.assertFalse(board.setGroupHidden("g2", True, {"groups":"stale","layout":self.window.property("organizerLayout")}),
                "stale group snapshot may not write")
            board.openItem("g1","file","file:///fixture/Report.txt")
            self.assertEqual(tools.opened, [])
            self.assertFalse(board.beginReferenceDrag("g2","file","file:///fixture/Notes.txt",raw), "hidden group cannot be a drag target")
            self.assertEqual(json.loads(self.window.property("organizerLayout"))["entries"][0], {**legacy["entries"][0],"hidden":True})
            self.assertEqual(self.window.property("organizerStore"), raw)
            click("boardRestoreHidden")
            menu = board.findChild(QObject,"boardHiddenMenu")
            self.assertTrue(menu.property("visible"))
            restore = board.findChild(QObject,"boardRestore-g1")
            self.assertIsNotNone(restore)
            self.assertTrue(restore.property("enabled"))
            # Actual keyboard menu navigation and trigger (not invoking the mutator directly).
            QTest.keyClick(board, Qt.Key_Down)
            QTest.keyClick(board, Qt.Key_Return)
            QTest.qWait(150)
            self.assertTrue(card.isVisible(), "restore menu must restore the chosen group")
            self.assertEqual(json.loads(self.window.property("organizerLayout")), legacy)
            self.assertEqual((card.x(),card.y(),card.width(),card.height(),other.x(),other.y()), before)
            click("boardHide-g1")
            click("boardHide-g2")
            self.assertFalse(card.isVisible())
            self.assertFalse(other.isVisible())
            self.assertTrue(item("boardRestoreHidden").isVisible())
            self.grab(board, "desktop-board-groups-hidden")
            click("boardResetAll")
            self.assertFalse(card.isVisible(), "geometry reset must not restore hidden groups")
            self.assertFalse(other.isVisible())
            self.assertEqual(json.loads(self.window.property("organizerLayout"))["entries"][0]["size"],"regular")
            click("boardRestoreHidden")
            restore_all = board.findChild(QObject,"boardRestoreAll")
            self.assertIsNotNone(restore_all)
            self.assertTrue(restore_all.isVisible() and restore_all.isEnabled())
            QTest.mouseClick(board, Qt.LeftButton, Qt.NoModifier, restore_all.mapToScene(QPointF(restore_all.width()/2,restore_all.height()/2)).toPoint())
            QTest.qWait(150)
            self.assertTrue(card.isVisible())
            self.assertTrue(other.isVisible())
            self.assertEqual(self.window.property("organizerStore"), raw)
            self.assertEqual(tools.opened, [])
            # Twelve hidden groups still expose a bounded, keyboard-accessible
            # restore menu at the smallest supported board height.
            many = {"version":1,"nextId":13,"groups":[{"id":f"g{i}","name":f"Group {i}","items":[]} for i in range(1,13)]}
            self.window.setProperty("organizerStore", json.dumps(many))
            self.window.setProperty("organizerLayout", json.dumps({"version":1,"entries":[
                {"id":f"g{i}","x":None,"y":None,"size":"regular","collapsed":False,"hidden":True} for i in range(1,13)]}))
            board.setHeight(300)
            QTest.qWait(100)
            click("boardRestoreHidden")
            menu = board.findChild(QObject,"boardHiddenMenu")
            self.assertTrue(menu.property("visible"))
            self.assertLessEqual(menu.property("height"), board.height()-48)
            self.assertEqual(menu.property("count"), 13)
            for _ in range(13): QTest.keyClick(board, Qt.Key_Down)
            QTest.keyClick(board, Qt.Key_Return)
            QTest.qWait(150)
            self.assertFalse(item("boardRestoreHidden").isVisible(), "restore-all remains keyboard reachable")
            snap = snapshot()
            tools.private = True
            tools.privacyChanged.emit()
            QTest.qWait(100)
            self.assertFalse(board.isVisible())
            self.assertFalse(board.setGroupHidden("g1", True, snap))
        finally:
            if board is not None: board.close()
            for key,value in previous.items(): self.window.setProperty(key,value)

    def test_desktop_board_is_explicit_bounded_and_private(self):
        class BoardTools(QObject):
            privacyChanged = Signal()

            def __init__(self):
                super().__init__()
                self.private = False
                self.presenting = False
                self.opened = []

            clipboardPrivate = Property(bool, lambda self: self.private, notify=privacyChanged)
            presentationMode = Property(bool, lambda self: self.presenting, notify=privacyChanged)

            @Slot(QUrl, result=bool)
            def openLocalFile(self, url):
                self.opened.append(url.toString())
                return True

        tools = self.keep = BoardTools()
        self.engine.rootContext().setContextProperty("notchTools", tools)
        previous = self.window.property("organizerStore")
        previous_layout = self.window.property("organizerLayout")
        previous_today = self.window.property("organizerTodaySide")
        previous_cards = self.window.property("organizerTodayCards")
        previous_order = self.window.property("organizerTodayOrder")
        previous_density = self.window.property("organizerTodayDensity")
        fixture = {"version": 1, "nextId": 3, "groups": [
            {"id": "g1", "name": "Work", "items": [
                {"kind": "file", "ref": "file:///fixtures/Report.txt", "label": "Report.txt"},
                {"kind": "app", "ref": "browser.desktop", "label": "Firefox"}]},
            {"id": "g2", "name": "Projects", "items": [
                {"kind": "folder", "ref": "file:///fixtures/Code", "label": "Code"}]}]}
        try:
            self.window.setProperty("organizerStore", json.dumps(fixture))
            self.window.setProperty("organizerLayout", "")
            self.window.setProperty("organizerTodaySide", "off")
            self.window.setProperty("organizerTodayCards", "")
            self.window.setProperty("organizerTodayOrder", "")
            self.window.setProperty("organizerTodayDensity", "")
            self.window.setProperty("mode", "organizer")
            QTest.qWait(350)
            self.assertIsNone(self.window.findChild(QObject, "desktopOrganizerBoard"))
            self.click("organizerBoardOpen")
            QTest.qWait(350)
            board = self.window.findChild(QObject, "desktopOrganizerBoard")
            self.assertIsNotNone(board)
            self.assertTrue(board.isVisible())
            self.assertEqual(board.property("modality"), Qt.NonModal)
            self.assertFalse(board.flags() & Qt.WindowStaysOnTopHint)
            self.assertIsNone(board.transientParent())
            self.assertEqual(self.window.property("organizerLayout"), "")
            self.assertEqual(tools.opened, [])
            self.assertEqual(self.desktop.launched, [])

            def item(name):
                def walk(parent):
                    for child in parent.childItems():
                        yield child
                        yield from walk(child)
                return next(obj for obj in walk(board.contentItem()) if obj.objectName() == name)

            def center(obj):
                return obj.mapToScene(QPointF(obj.width()/2, obj.height()/2)).toPoint()

            def click_board(name):
                target = item(name)
                self.assertTrue(target.isVisible() and target.isEnabled(), name)
                QTest.mouseClick(board, Qt.LeftButton, Qt.NoModifier, center(target))
                QTest.qWait(100)

            card = item("boardGroup-g1")
            handle = item("boardMove-g1")
            handle.forceActiveFocus()
            QTest.keyClick(board, Qt.Key_Right)
            QTest.qWait(100)
            keyboard = json.loads(self.window.property("organizerLayout"))["entries"][0]
            self.assertGreater(keyboard["x"], 0)
            start = center(handle)
            QTest.mousePress(board, Qt.LeftButton, Qt.NoModifier, start)
            for step in range(1, 5):
                QTest.mouseMove(board, start + QPoint(12*step, 12*step), delay=30)
            QTest.mouseRelease(board, Qt.LeftButton, Qt.NoModifier, start + QPoint(48,48))
            QTest.qWait(100)
            moved = json.loads(self.window.property("organizerLayout"))["entries"][0]
            self.assertGreater(moved["x"], keyboard["x"])
            self.assertGreater(moved["y"], keyboard["y"])
            recorded_layout = self.window.property("organizerLayout")
            board.close()
            QTest.qWait(100)
            self.assertTrue(self.window.openOrganizerBoard())
            QTest.qWait(100)
            self.assertEqual(self.window.property("organizerLayout"), recorded_layout)
            card = item("boardGroup-g1")
            board.setWidth(450)
            QTest.qWait(100)
            viewport = item("boardViewport")
            self.assertLessEqual(card.x() + card.width(), viewport.property("contentWidth"))
            self.assertLessEqual(card.y() + card.height(), viewport.property("contentHeight"))
            board.setWidth(704)
            QTest.qWait(100)
            click_board("boardToday")
            self.assertEqual(self.window.property("organizerTodaySide"), "right")
            self.assertTrue(item("boardTodayRailRight").property("active"))
            self.assertTrue(item("desktopTodayPane").isVisible())
            self.grab(board, "desktop-board-today")
            click_board("todayCardSettings")
            rail = item("desktopTodayPane")
            rail.densityRequested.emit("compact", "wrong-snapshot")
            self.assertEqual(self.window.property("organizerTodayDensity"), "")
            click_board("todayDensityCompact")
            self.assertEqual(self.window.property("organizerTodayDensity"), "compact")
            click_board("todayToggle_media")
            self.assertEqual(self.window.property("organizerTodayCards"), '["media"]')
            click_board("todayMoveUp_system")
            moved_order = '["weather","agenda","tasks","system","media","focus"]'
            self.assertEqual(self.window.property("organizerTodayOrder"), moved_order)
            self.assertEqual(self.window.property("organizerTodayCards"), '["media"]')
            click_board("todayCardSettings")
            self.assertFalse(item("todayMedia").isVisible())
            click_board("boardToday")
            self.assertTrue(item("boardTodayRailLeft").property("active"))
            self.assertTrue(item("desktopTodayPane").property("compactMode"))
            self.assertEqual(self.window.property("organizerTodayDensity"), "compact")
            rail = item("desktopTodayPane")
            rail.densityRequested.emit("normal", "compact")
            self.assertEqual(self.window.property("organizerTodayDensity"), "compact", "closed editor rejects a stale control")
            self.assertEqual(self.window.property("organizerTodayOrder"), moved_order)
            self.assertFalse(item("todayMedia").isVisible())
            click_board("todayCardSettings")
            click_board("todayCardReset")
            self.assertEqual(self.window.property("organizerTodayCards"), "[]")
            self.assertEqual(self.window.property("organizerTodayOrder"), "")
            self.assertEqual(self.window.property("organizerTodayDensity"), "compact")
            click_board("todayDensityNormal")
            self.assertEqual(self.window.property("organizerTodayDensity"), "")
            click_board("todayCardSettings")
            click_board("boardToday")
            self.assertEqual(self.window.property("organizerTodaySide"), "off")
            click_board("boardSize-g1")
            self.assertEqual(json.loads(self.window.property("organizerLayout"))["entries"][0]["size"], "large")
            click_board("boardCollapse-g1")
            self.assertLess(card.height(), 60)
            self.grab(board, "desktop-board-collapsed")
            click_board("boardReset-g1")
            self.assertGreater(card.height(), 150)
            click_board("boardOpen-g1-0")
            self.assertEqual(tools.opened, ["file:///fixtures/Report.txt"])
            click_board("boardOpen-g1-1")
            self.assertEqual(self.desktop.launched, ["browser.desktop"])
            self.assertTrue(board.isVisible())
            self.grab(board, "desktop-board")
            self.assertEqual(json.loads(self.window.property("organizerStore")), fixture)
            click_board("boardResetAll")
            self.assertEqual(json.loads(self.window.property("organizerLayout"))["entries"], [])
            self.window.setProperty("organizerLayout", '{"version":9,"entries":[]}')
            QTest.qWait(60)
            self.assertEqual(self.window.property("organizerLayout"), '{"version":9,"entries":[]}')
            click_board("boardResetAll")
            self.assertEqual(json.loads(self.window.property("organizerLayout"))["entries"], [])
            tools.private = True
            tools.privacyChanged.emit()
            QTest.qWait(100)
            self.assertFalse(board.isVisible())
            self.assertFalse(self.window.openOrganizerBoard())
            tools.private = False
            tools.privacyChanged.emit()
            self.assertTrue(self.window.openOrganizerBoard())
            QTest.qWait(100)
            tools.presenting = True
            tools.privacyChanged.emit()
            QTest.qWait(100)
            self.assertFalse(board.isVisible())
            self.assertFalse(self.window.openOrganizerBoard())
            self.assertEqual(json.loads(self.window.property("organizerStore")), fixture)
        finally:
            board = self.window.findChild(QObject, "desktopOrganizerBoard")
            if board is not None:
                board.close()
            self.window.setProperty("organizerStore", previous)
            self.window.setProperty("organizerLayout", previous_layout)
            self.window.setProperty("organizerTodaySide", previous_today)
            self.window.setProperty("organizerTodayCards", previous_cards)
            self.window.setProperty("organizerTodayOrder", previous_order)
            self.window.setProperty("organizerTodayDensity", previous_density)

    def test_time_limits_page(self):
        class Limits(QObject):
            changed = Signal()
            reached = Signal(str, int, int)
            rows = []
            rules = Property("QVariantList", lambda self: self.rows, notify=changed)

            @Slot(str, str, int)
            def set(self, name, app, minutes):
                self.rows = [row for row in self.rows if row["name"] != name]
                if minutes > 0:
                    self.rows = self.rows + [{"name": name, "app": app, "minutes": minutes, "seconds": 3000}]
                self.changed.emit()

            @Slot()
            def refresh(self):
                pass
        limits = self.keep = Limits()
        self.engine.rootContext().setContextProperty("prizmaTimeLimits", limits)
        self.window.setProperty("mode", "limits")
        QTest.qWait(500)
        self.find_item("limitName").setProperty("text", "YouTube")
        self.click("limitAdd")
        self.assertEqual((limits.rows[0]["name"], limits.rows[0]["minutes"]), ("YouTube", 60))
        self.click("limitMore")
        self.assertEqual(limits.rows[0]["minutes"], 90)
        self.capture("limits")
        self.click("limitDrop")
        self.assertEqual(limits.rows, [])
        self.window.setProperty("mode", "")
        limits.reached.emit("YouTube", 60, 0)
        QTest.qWait(200)
        self.assertIn("YouTube", self.window.property("flashed").toVariant()["text"])
        self.click("activityIsland")
        self.assertEqual(self.window.property("mode"), "limits")

    def test_code_page_draws_and_opens(self):
        class Tools(QObject):
            codeDrawn = Signal(str, str, str)
            codeRead = Signal(str, str)
            colorCopied = Signal(str)
            textCopied = Signal(str)
            failed = Signal(str)
            drawn = []
            scans = []
            copied = []

            @Slot(str, str)
            def drawCode(self, request, text):
                self.drawn.append(text)
                self.codeDrawn.emit(request, text, "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAAAAAA6fptVAAAACklEQVR4nGNgAAAAAgABSK+kcQAAAABJRU5ErkJggg==")

            @Slot(result=str)
            def clipboardText(self):
                return "https://example.com/a"

            @Slot(str)
            def readCode(self, request):
                self.scans.append(request)

            @Slot(str)
            def copyPlain(self, text):
                self.copied.append(text)

        tools, privacy = self.keep = (Tools(), ScreenPrivacyBoundary())
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.engine.rootContext().setContextProperty("prizmaScreenTools", tools)
        self.window.setProperty("mode", "code")
        QTest.qWait(700)
        self.assertEqual(tools.drawn[-1], "https://example.com/a")
        self.assertTrue(self.find_item("codeOpen").isEnabled())
        self.click("codeCopy")
        self.assertEqual(tools.copied, ["https://example.com/a"])
        self.capture("code")
        self.click("codeScan")
        QTest.qWait(400)
        self.assertEqual(len(tools.scans), 1)
        tools.codeRead.emit(tools.scans[-1], "WIFI:S:ev;;")
        QTest.qWait(400)
        self.assertEqual((self.window.property("mode"), self.find_item("codeText").property("text")), ("code", "WIFI:S:ev;;"))
        self.assertFalse(self.find_item("codeOpen").isEnabled(), "only web links are opened")

    def test_code_privacy_revokes_clipboard_reads_and_delayed_results(self):
        class ScreenBoundary(QObject):
            codeDrawn = Signal(str, str, str)
            codeRead = Signal(str, str)
            colorCopied = Signal(str)
            textCopied = Signal(str)
            failed = Signal(str)
            reads = 0
            draws = []
            scans = []
            cancelled = []
            copied = []

            @Slot(result=str)
            def clipboardText(self):
                self.reads += 1
                return "https://fixture.invalid/secret"

            @Slot(str, str)
            def drawCode(self, request, text):
                self.draws.append((request, text))

            @Slot(str)
            def readCode(self, request):
                self.scans.append(request)

            @Slot(str)
            def cancelCodeRead(self, request):
                self.cancelled.append(request)

            @Slot(str)
            def copyPlain(self, text):
                self.copied.append(text)

        png = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAAAAAA6fptVAAAACklEQVR4nGNgAAAAAgABSK+kcQAAAABJRU5ErkJggg=="
        privacy, screen = self.keep = (ScreenPrivacyBoundary(), ScreenBoundary())
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.engine.rootContext().setContextProperty("prizmaScreenTools", screen)
        privacy.private = True
        privacy.changed.emit()
        self.window.setProperty("mode", "code")
        QTest.qWait(400)
        self.assertEqual(screen.reads, 0, "private QR opening must not read the clipboard")
        self.assertEqual(screen.draws, [])
        self.assertEqual(self.window.property("mode"), "")

        privacy.private = False
        privacy.changed.emit()
        self.window.setProperty("mode", "code")
        QTest.qWait(400)
        self.assertEqual(screen.reads, 1)
        old_request, secret = screen.draws[-1]
        screen.codeDrawn.emit(old_request, secret, png)
        QTest.qWait(50)
        self.assertTrue(self.find_item("codeImage").property("source").toString().startswith("data:image/"))
        privacy.private = True
        privacy.changed.emit()
        # While the exit animation still owns a page, it must no longer display
        # the input or image. A reply racing the privacy transition cannot expose it.
        screen.codeDrawn.emit(old_request, secret, png)
        screen.codeRead.emit("unrequested", "fixture-private-scan")
        QTest.qWait(400)
        self.assertEqual(self.window.property("mode"), "")
        self.assertEqual(self.window.property("codeText"), "")
        self.assertIsNone(self.window.property("flashed"))

        privacy.private = False
        privacy.changed.emit()
        QTest.qWait(100)
        self.assertEqual(screen.reads, 1, "leaving privacy is not an explicit reopen")
        self.window.setProperty("mode", "code")
        QTest.qWait(400)
        fresh_request, same_text = screen.draws[-1]
        self.assertNotEqual(fresh_request, old_request)
        self.assertEqual(same_text, secret)
        screen.codeDrawn.emit(old_request, secret, png)
        QTest.qWait(30)
        self.assertFalse(self.find_item("codeImage").property("source").toString(), "same text cannot authorize an old render")
        screen.codeDrawn.emit(fresh_request, same_text, png)
        QTest.qWait(30)
        self.assertTrue(self.find_item("codeImage").property("source").toString())
        self.find_item("codeText").setProperty("text", "new text")
        self.assertFalse(self.find_item("codeImage").property("source").toString(), "editing immediately hides the previous QR image")

        # The 380 ms fold-away delay is not permission to read a screen later.
        self.window.readCode()
        privacy.presenting = True
        privacy.changed.emit()
        QTest.qWait(450)
        self.assertEqual(screen.scans, [])
        privacy.presenting = False
        privacy.changed.emit()
        self.window.readCode()
        QTest.qWait(450)
        scan = screen.scans[-1]
        privacy.presenting = True
        privacy.changed.emit()
        privacy.presenting = False
        privacy.changed.emit()
        self.assertIn(scan, screen.cancelled)
        screen.codeRead.emit(scan, "private-result")
        QTest.qWait(100)
        self.assertEqual(self.window.property("mode"), "")
        self.assertIsNone(self.window.property("flashed"))
        self.window.readCode()
        QTest.qWait(450)
        fresh_scan = screen.scans[-1]
        self.window.setProperty("mode", "record")
        self.assertIn(fresh_scan, screen.cancelled)
        screen.codeRead.emit(fresh_scan, "closed-result")
        QTest.qWait(200)
        self.assertEqual(self.window.property("mode"), "record")
        self.assertIsNone(self.window.property("flashed"))

    def grab(self, window, name):
        if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
            window.grabWindow().save(f"{folder}/{name}.png")

    def test_the_last_moments_are_kept_in_games(self):
        class Recorder(QObject):
            recordingChanged = Signal()
            rememberingChanged = Signal()
            momentSaved = Signal(str)
            momentStateChanged = Signal()
            saving = False
            momentReady = Property(bool, lambda self: self.on, notify=rememberingChanged)
            momentSaving = Property(bool, lambda self: self.saving, notify=momentStateChanged)
            calls, on = [], False
            available = Property(bool, lambda self: True, constant=True)
            recording = Property(bool, lambda self: False, notify=recordingChanged)
            startedAt = Property("qlonglong", lambda self: 0, notify=recordingChanged)
            remembering = Property(bool, lambda self: self.on, notify=rememberingChanged)

            @Slot(str, bool, bool, int)
            def remember(self, output, sound, microphone, seconds):
                self.calls.append((bool(output), seconds))
                self.on = bool(output)
                self.rememberingChanged.emit()

            @Slot()
            def saveMoment(self):
                self.calls.append("save")
                self.saving = True
                self.momentStateChanged.emit()
        recorder = self.keep = Recorder()
        self.desktop.shortcut_report = [{"id": "moment", "sequences": ["Meta+Shift+B"]}]
        self.desktop.set_outputs(["DP-1", "DP-2"])
        self.window.setProperty("recordOutput", "DP-1")
        self.engine.rootContext().setContextProperty("prizmaRecorder", recorder)
        game = GameBoundary()
        self.engine.rootContext().setContextProperty("prizmaGame", game)
        QTest.qWait(100)
        self.window.setProperty("momentMode", "games")
        self.window.setProperty("mode", "record")
        QTest.qWait(1700)
        self.assertNotIn((True, 30), recorder.calls, "outside a game nothing is kept")
        self.assertFalse(self.find_item("momentSave").property("iconOnly"))
        self.assertTrue(self.find_item("momentStatus").isVisible())
        self.assertTrue(self.find_item("momentShortcutSettings").isVisible())
        self.assertIn("Meta+Shift+B", self.find_item("momentShortcutSettings").property("tipText"))
        self.assertFalse(self.find_item("momentSave").isEnabled())
        QMetaObject.invokeMethod(self.window, "saveMoment")
        self.assertNotIn("save", recorder.calls)
        game.set_manual(True)
        self.assertFalse(self.window.property("momentReady"), "game entry waits for real buffer readiness")
        QTest.qWait(1700)
        self.assertTrue(self.window.property("momentReady"))
        game.set_manual(False)
        QTest.qWait(50)
        self.assertFalse(self.window.property("momentReady"), "game exit releases the ready exception immediately")
        self.click("moment-always")
        self.click("momentSeconds")
        QTest.qWait(1700)
        self.assertEqual(recorder.calls[-1], (True, 60))
        self.capture("moment")
        self.click("momentSave")
        self.assertEqual(recorder.calls[-1], "save")
        self.assertFalse(self.find_item("momentSave").isEnabled())
        self.assertTrue(self.window.property("momentSaving"))
        QMetaObject.invokeMethod(self.window, "saveMoment")
        self.assertEqual(recorder.calls.count("save"), 1)
        recorder.saving = False
        recorder.momentStateChanged.emit()
        self.window.setProperty("mode", "")
        recorder.momentSaved.emit("file:///an.mp4")
        QTest.qWait(300)
        self.assertIn("60", self.window.property("flashed").toVariant()["text"])
        self.capture("momentsaved")
        self.window.openSettings(5)
        QTest.qWait(350)
        self.assertTrue(self.find_item("settingsMomentSave").isEnabled())
        self.assertTrue(self.find_item("settingsMomentShortcut").isVisible())
        privacy = ScreenPrivacyBoundary()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        privacy.private = True
        privacy.changed.emit()
        QTest.qWait(300)
        self.assertFalse(self.window.property("momentWanted"))
        self.assertFalse(self.window.property("canSaveMoment"))
        self.assertEqual(recorder.calls[-1][0], False, "privacy cancels buffer immediately")
        QMetaObject.invokeMethod(self.window, "saveMoment")
        self.assertEqual(recorder.calls.count("save"), 1)
        privacy.private = False
        privacy.changed.emit()
        QTest.qWait(1700)
        self.window.setProperty("momentMode", "off")
        QTest.qWait(1700)
        self.assertEqual(recorder.calls[-1][0], False)
        self.window.setProperty("momentMode", "games")
        self.window.setProperty("momentSeconds", 30)

    def test_live_wallpapers_and_the_lock_screen(self):
        class Live(QObject):
            changed = Signal()
            failed = Signal()
            calls = []
            worn = ""
            face = False
            ambient = False
            effect = "off"
            scene = Property(str, lambda self: self.worn, notify=changed)
            video = Property(QUrl, lambda self: QUrl(), notify=changed)

            def set_face(self, value):
                self.face = value
                self.changed.emit()
            lockFace = Property(bool, lambda self: self.face, set_face, notify=changed)

            def set_ambient(self, value):
                self.ambient = value
                self.changed.emit()
            ambientTint = Property(bool, lambda self: self.ambient, set_ambient, notify=changed)

            def set_effect(self, value):
                self.effect = value
                self.changed.emit()
            ambientEffect = Property(str, lambda self: self.effect, set_effect, notify=changed)

            @Slot(str)
            def apply(self, scene):
                self.worn = scene
                self.changed.emit()

            @Slot()
            def remove(self):
                self.worn = ""
                self.changed.emit()

            @Slot(str, bool)
            def setWeather(self, text, english):
                self.calls.append(text)
        live = self.keep = Live()
        self.engine.rootContext().setContextProperty("prizmaLive", live)
        self.window.setProperty("mode", "wallpapers")
        QTest.qWait(600)
        self.click("wallpaperLive")
        QTest.qWait(300)
        self.assertFalse(live.ambient)
        self.click("ambientTintChoice")
        self.assertTrue(live.ambient)
        self.assertEqual(live.worn, "", "preference alone must not apply a wallpaper")
        self.assertEqual(live.effect, "off")
        self.click("ambientEffect-auto")
        self.assertEqual(live.effect, "auto")
        self.assertEqual(live.worn, "")
        self.click("ambientEffect-rain")
        self.assertEqual(live.effect, "rain")
        self.assertEqual(live.worn, "", "weather decoration must not apply a wallpaper")
        self.click("liveScene-waves")
        self.assertEqual(live.worn, "waves")
        self.click("ambientEffect-snow")
        self.assertEqual(live.effect, "snow")
        self.click("lockFaceChoice")
        self.assertTrue(live.face)
        QTest.qWait(150)
        self.capture("live")
        self.click("liveOff")
        self.assertEqual(live.worn, "")
        self.click("ambientTintChoice")
        self.assertFalse(live.ambient)
        self.click("ambientEffect-off")
        self.assertEqual(live.effect, "off")
        self.assertEqual(live.worn, "")

    def test_quick_card_preserves_first_letter_while_covered_island_unfolds(self):
        self.check_quick_card_typing("default")

    def test_compact_quick_card_preserves_typed_keys(self):
        self.check_quick_card_typing("compact")

    def test_smooth_dock_start_preserves_rapid_typed_keys_and_closes_private_search(self):
        privacy, files = ScreenPrivacyBoundary(), FilesBoundary()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.engine.rootContext().setContextProperty("prizmaFiles", files)
        self.window.setProperty("layoutProfile", "smooth")
        self.window.setProperty("reducedMotion", False)
        self.window.setProperty("custom", '{"pace":25}')
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            dock.setProperty("availableWidth", 1540)
            dock.show()
            QTest.qWait(150)
            popup = dock.findChild(QObject, "dockWorkspaceStart")
            quick = dock.findChild(QObject, "dockQuickPopup")
            def within(name):
                def find(parent):
                    if parent.objectName() == name: return parent
                    for child in parent.childItems():
                        result = find(child)
                        if result is not None: return result
                    return None
                return find(popup.property("contentItem"))
            def open_start():
                button = dock.findChild(QObject, "dockStart")
                QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier,
                                 button.mapToScene(QPointF(button.width()/2, button.height()/2)).toPoint())
                # Type as soon as the native popup becomes visible rather than
                # waiting for an arbitrary long animation delay.
                for _ in range(50):
                    QTest.qWait(5)
                    if popup.property("visible") and within("commandQuery") is not None:
                        break
                self.assertTrue(popup.property("visible"))
                self.assertFalse(quick.property("visible"))
                self.assertEqual(self.window.property("mode"), "")
                self.assertFalse(self.window.property("keyboardWanted"))
                query = within("commandQuery")
                self.assertIsNotNone(query)
                self.assertTrue(query.hasActiveFocus(), "visible Smooth Start must already accept typing")
                return query
            query = open_start()
            for letter in "konsole":
                QTest.keyClick(query.window(), letter)
            self.assertEqual(query.property("text"), "konsole")
            QTest.keyClick(query.window(), Qt.Key_Return)
            QTest.qWait(150)
            self.assertEqual(self.desktop.launched, ["terminal.desktop"])
            self.assertFalse(popup.property("visible"))
            query = open_start()
            for letter in "file private":
                QTest.keyClick(query.window(), letter)
            self.assertEqual(query.property("text"), "file private")
            self.assertIn("private", files.asked)
            privacy.private = True; privacy.changed.emit()
            QTest.qWait(120)
            self.assertFalse(popup.property("visible"))
            self.assertEqual(files.asked[-1], "")
            privacy.private = False; privacy.changed.emit()
            QTest.qWait(120)
            self.assertFalse(popup.property("visible"))
            query = open_start()
            self.assertEqual(query.property("text"), "")
            QTest.keyClick(query.window(), Qt.Key_Escape)
            QTest.qWait(120)
            self.assertFalse(popup.property("visible"))
            self.assertEqual(self.window.property("mode"), "")
        finally:
            dock.close()
            dock.deleteLater()

    def test_refract_quick_card_preserves_typed_keys(self):
        self.check_quick_card_typing("refract")

    def test_clone_quick_card_preserves_typed_keys(self):
        self.check_quick_card_typing("clone")

    def check_quick_card_typing(self, profile):
        # Each preset has a fresh PanelTest engine and settings restoration.
        # Workspace has its own dock-local launcher regression above.
        self.worn.setdefault("notchMode", self.window.property("notchMode"))
        self.window.setProperty("layoutProfile", profile)
        self.window.setProperty("notchMode", True)
        self.window.setProperty("reducedMotion", False)
        self.window.setProperty("custom", '{"pace":25}')
        self.session.play(playing=False)
        self.window.setWidth(960)
        QTest.mouseMove(self.window, QPoint(20, 100))
        self.layouts.covered = [self.window.property("outputName")]
        self.layouts.coveredOutputsChanged.emit()
        QTest.qWait(1400)
        self.assertFalse(self.find_item("activityIsland").isVisible())
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        try:
            dock.show()
            QTest.qWait(150)
            button = dock.findChild(QObject, "dockStart")
            popup = dock.findChild(QObject, "dockQuickPopup")
            QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier,
                             button.mapToScene(QPointF(button.width()/2, button.height()/2)).toPoint())
            QTest.qWait(130)
            self.assertTrue(popup.property("visible"))
            QTest.keyClick(popup.property("contentItem").window(), "k")
            self.assertFalse(self.find_item("commandQuery").isVisible())
            self.assertFalse(self.window.property("keyboardWanted"),
                             "the visible quick card owns typing until the search field can take it")
            QTest.keyClick(popup.property("contentItem").window(), "a")
            QTest.qWait(1500)
            self.assertEqual(self.window.property("mode"), "search")
            self.assertTrue(self.window.property("keyboardWanted"))
            query = self.find_item("commandQuery")
            self.assertEqual(query.property("text"), "ka")
            self.window.requestActivate()  # The offscreen fixture has no compositor focus handover.
            QTest.qWait(100)
            self.assertTrue(query.hasActiveFocus())
            QTest.keyClick(query.window(), "t")
            self.assertEqual(query.property("text"), "kat")
        finally:
            dock.close(); dock.deleteLater()

    def test_quick_card_escape_abandons_inactive_search_handoff(self):
        self.worn.setdefault("notchMode", self.window.property("notchMode"))
        self.window.setProperty("notchMode", True)
        self.window.setProperty("reducedMotion", False)
        self.window.setProperty("custom", '{"pace":25}')
        self.session.play(playing=False)
        self.window.setWidth(960)
        QTest.mouseMove(self.window, QPoint(20, 100))
        self.layouts.covered = [self.window.property("outputName")]
        self.layouts.coveredOutputsChanged.emit()
        QTest.qWait(1400)
        self.assertFalse(self.find_item("activityIsland").isVisible())
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        try:
            dock.show()
            QTest.qWait(150)
            button = dock.findChild(QObject, "dockStart")
            popup = dock.findChild(QObject, "dockQuickPopup")
            QTest.mouseClick(dock, Qt.LeftButton, Qt.NoModifier,
                             button.mapToScene(QPointF(button.width()/2, button.height()/2)).toPoint())
            QTest.qWait(130)
            keys = popup.property("contentItem").window()
            QTest.keyClick(keys, "k")
            self.assertTrue(self.window.property("searchHandoffPending"))
            self.desktop.keyboard_requests.clear()
            QTest.keyClick(keys, Qt.Key_Escape)
            QTest.qWait(400)
            self.assertFalse(popup.property("visible"))
            self.assertEqual(self.window.property("mode"), "")
            self.assertFalse(self.window.property("searchHandoffPending"))
            self.assertEqual(self.window.property("typedAhead"), "")
            self.assertNotIn(True, self.desktop.keyboard_requests,
                             "cancelled handoff must not request the keyboard")
            self.window.setProperty("mode", "search")
            QTest.qWait(1500)
            self.assertEqual(self.find_item("commandQuery").property("text"), "")
        finally:
            dock.close(); dock.deleteLater()

    def test_queued_search_keys_do_not_cross_privacy_transition(self):
        self.worn.setdefault("notchMode", self.window.property("notchMode"))
        privacy, files = ScreenPrivacyBoundary(), FilesBoundary()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.engine.rootContext().setContextProperty("prizmaFiles", files)
        self.window.setProperty("notchMode", True)
        self.window.setProperty("reducedMotion", False)
        self.window.setProperty("custom", '{"pace":25}')
        self.session.play(playing=False)
        self.window.setWidth(960)
        QTest.mouseMove(self.window, QPoint(20, 100))
        self.layouts.covered = [self.window.property("outputName")]
        self.layouts.coveredOutputsChanged.emit()
        QTest.qWait(1400)
        self.assertFalse(self.find_item("activityIsland").isVisible())
        self.window.searchFor("k")
        self.window.searchFor("a")
        self.assertEqual(self.window.property("typedAhead"), "ka")
        self.assertFalse(self.find_item("commandQuery").isVisible())
        privacy.private = True
        privacy.changed.emit()
        privacy.private = False
        privacy.changed.emit()
        self.assertEqual(self.window.property("typedAhead"), "")
        QTest.qWait(1500)
        query = self.find_item("commandQuery")
        self.assertEqual(query.property("text"), "")
        self.assertNotIn("ka", files.asked)

    def test_quick_card_above_the_dock(self):
        class Tray(QObject):
            itemsChanged = Signal()
            calls = []
            items = Property("QVariantList", lambda self: [{"id": f":1.{i}/StatusNotifierItem", "name": name, "icon": "firefox", "picture": ""}
                                                           for i, name in enumerate(("Discord", "Notion", "Steam", "Spotify"))], notify=itemsChanged)

            @Slot()
            def refresh(self):
                self.calls.append("refresh")

            @Slot(str)
            def activate(self, identifier):
                self.calls.append(identifier)
        tray = Tray()
        self.engine.rootContext().setContextProperty("prizmaTray", tray)
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        dock.show()
        QTest.qWait(150)
        button = dock.findChild(QObject, "dockStart")
        self.assertTrue(button.isVisible())
        popup = dock.findChild(QObject, "dockQuickPopup")
        # Typing over the card moves to the search with every letter; a space alone or a shortcut does not.
        QMetaObject.invokeMethod(button, "click")
        QTest.qWait(500)
        keys = popup.property("contentItem").window()
        QTest.keyClick(keys, Qt.Key.Key_Space)
        QTest.keyClick(keys, Qt.Key.Key_K, Qt.KeyboardModifier.ControlModifier)
        self.assertEqual(self.window.property("mode"), "")
        for letter in "ka":
            QTest.keyClick(keys, letter)
        QTest.qWait(800)
        self.assertEqual(self.window.property("mode"), "search")
        self.assertFalse(popup.property("visible"))
        self.assertEqual(self.window.findChild(QObject, "commandQuery").property("text"), "ka")
        self.window.setProperty("mode", "")
        QTest.qWait(400)
        tray.calls.clear()
        QMetaObject.invokeMethod(button, "click")
        QTest.qWait(300)
        self.assertTrue(popup.property("visible"))
        self.assertEqual(tray.calls, ["refresh"])
        QTest.qWait(250)
        card = popup.property("contentItem")

        # Looked up inside QML: walking the items from Python trips over ones that were just replaced.
        search = self.engine.evaluate("""(function find(item, name, verb) {
            if (item.objectName === name) { if (verb === "click") item.click(); return verb === "visible" ? item.visible : verb === "count" ? item.count : true }
            for (let i = 0; i < item.children.length; i++) { const found = find(item.children[i], name, verb); if (found !== undefined) return found }
            if (item.contentItem && item.contentItem !== item) { for (let i = 0; i < item.contentItem.children.length; i++) {
                const found = find(item.contentItem.children[i], name, verb); if (found !== undefined) return found } }
        })""")

        def named(name, verb="click"):
            found = search.call([self.engine.newQObject(card), QJSValue(name), QJSValue(verb)])
            self.assertFalse(found.isUndefined() or found.isError(), f"{name}: {found.toString()}")
            return found.toVariant()
        # A section is taken away and brought back; so is a program.
        named("quickEdit")
        named("quickRemove-volume")
        self.assertEqual(self.window.property("quickHidden"), "volume")
        QTest.qWait(50)
        self.assertFalse(named("quickVolume", "visible"))
        if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
            QTest.qWait(250)
            card.window().grabWindow().save(f"{folder}/quickedit.png")
        named("quickAdd-volume")
        QTest.qWait(50)
        self.assertTrue(named("quickVolume", "visible"))
        named("quickProgram2")
        named("quickEdit")
        self.assertEqual(self.window.property("quickHiddenPrograms").toVariant(), ["Steam"])
        self.assertEqual(tray.calls, ["refresh"], "arranging opens nothing")
        self.window.setProperty("quickHiddenPrograms", [])
        named("quickPower")
        QTest.qWait(300)
        self.assertEqual(named("quickChoices", "count"), 4)
        if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
            card.window().grabWindow().save(f"{folder}/quickpower.png")
        named("quickBack")
        QTest.qWait(250)
        # The right-hand readings are removed one at a time.
        self.window.setDockPart("sound", False)
        self.assertFalse(dock.findChild(QObject, "dockSound").isVisible())
        self.assertTrue(dock.findChild(QObject, "dockBattery").isVisible())
        self.window.setProperty("dockHiddenParts", "system")
        self.assertFalse(dock.findChild(QObject, "dockBattery").isVisible())
        self.window.setProperty("dockHiddenParts", "")
        if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
            card.window().grabWindow().save(f"{folder}/quick.png")
        named("quickProgram1")
        self.assertEqual(tray.calls[-1], ":1.1/StatusNotifierItem")
        QTest.qWait(300)
        self.assertFalse(popup.property("visible"))
        dock.close()
        dock.deleteLater()

    def test_today_takes_a_task_in_one_line(self):
        class Planner(PlannerBoundary):
            added = []

            @Slot(str, result=bool)
            def addTask(self, title):
                self.added.append(title)
                return True
        planner = Planner()
        self.engine.rootContext().setContextProperty("prizmaPlanner", planner)
        self.window.setProperty("mode", "overview")
        QTest.qWait(450)
        if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
            self.window.grabWindow().save(f"{folder}/today.png")
        field = self.find_item("overviewQuickAdd")
        for words in ("çöpü at", "20 dk sonra çay"):
            field.setProperty("text", words)
            field.forceActiveFocus()
            QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(planner.added, ["çöpü at"])
        self.assertEqual(planner.rows[0]["title"], "çay")
        self.assertTrue(self.find_item("overviewMedia").isVisible())

    def test_native_linux_notification_center_declares_local_only_provider(self):
        class Hub(QObject):
            historyChanged = Signal()
            history = Property("QVariantList", lambda self: [{"desktop":True,"id":"local-only","source":"Prizma","summary":"Focus done","at":QDateTime.currentMSecsSinceEpoch(),"actionable":False}],notify=historyChanged)
            canListen = Property(bool,lambda self:False,constant=True)
            quiet = Property(bool,lambda self:False,lambda self,value:None)
            navigate = Signal(str)
            failed = Signal(str)
        hub=Hub()
        self.desktop.native=True
        self.desktop.nativeShellChanged.emit()
        self.engine.rootContext().setContextProperty("prizmaNative",hub)
        self.engine.rootContext().setContextProperty("prizmaDesktopFeed",hub)
        self.window.setProperty("clearedHistoryAt",0)
        QTest.qWait(150)
        self.click("notificationCenterButton")
        QTest.qWait(350)
        self.assertTrue(self.find_item("notificationCenterSurface").isVisible())
        self.assertTrue(self.find_item("notificationCenterLocalOnly").isVisible())
        self.assertIn("Sistem bildirimleri desteklenmiyor", self.find_item("notificationCenterLocalOnly").property("text"))
        self.assertEqual(self.find_item("notificationHistoryList").property("count"),1)
        self.assertFalse(self.find_item("windowsNotices").isVisible())
        center=self.find_item("notificationCenterSurface")
        origin=center.mapToScene(QPointF(0,0))
        self.assertGreater(origin.x()+center.width()/2,self.window.width()/2)
        self.assertTrue(any(abs(box["x"]-origin.x())<1 and abs(box["width"]-center.width())<1 for box in self.desktop.surfaces))
        self.click("notificationCenterClose")
        QTest.qWait(350)
        self.assertFalse(self.find_item("notificationCenterSurface").isVisible())

    def test_right_notification_center_opens_from_rail_without_expanding_notch(self):
        now = QDateTime.currentMSecsSinceEpoch()
        feed = NotificationsBoundary([], [{"id":"ai-right","source":"Codex","at":now,"approval":False}])
        self.engine.rootContext().setContextProperty("prizmaPromptNotifications",feed)
        self.window.setProperty("clearedHistoryAt",0)
        self.window.setProperty("reducedMotion",True)
        QTest.qWait(100)
        self.click("notificationCenterButton")
        center=self.find_item("notificationCenterSurface")
        self.assertTrue(center.isVisible())
        self.assertEqual(self.window.property("mode"),"sessions")
        self.assertTrue(self.window.property("sessionHistory"))
        self.assertEqual(self.find_item("notificationHistoryList").property("count"),1)
        origin=center.mapToScene(QPointF(0,0))
        self.assertGreater(origin.x()+center.width()/2,self.window.width()/2)
        self.assertLessEqual(self.window.width()-origin.x()-center.width(),14)
        self.assertGreaterEqual(origin.y(),0)
        self.assertLessEqual(origin.x()+center.width(),self.window.width())
        self.assertTrue(any(abs(box["x"]-origin.x())<1 and abs(box["width"]-center.width())<1 for box in self.desktop.surfaces))
        island=self.find_item("activityIsland")
        self.assertFalse(island.property("expanded"))
        self.click("sessionsTab")
        QTest.qWait(100)
        self.assertFalse(center.isVisible())
        self.assertTrue(island.property("expanded"))
        self.click("notificationHistoryTab")
        QTest.qWait(100)
        self.assertTrue(center.isVisible())
        self.click("notificationCenterClose")
        QTest.qWait(100)
        self.assertFalse(center.isVisible())
        self.assertEqual(self.window.property("mode"),"")
        self.assertFalse(any(abs(box["x"]-origin.x())<1 and abs(box["width"]-center.width())<1 for box in self.desktop.surfaces))
        self.click("notificationCenterButton")
        self.click("notificationHistoryRow")
        self.assertEqual(feed.opened,["ai-right"])
        self.assertFalse(center.isVisible())

    def test_notification_group_expands_exact_rows_and_collapses(self):
        now = QDateTime.currentMSecsSinceEpoch()
        class Feed(QObject):
            history = Property("QVariantList", lambda self: [
                {"desktop": True, "id": 1, "at": now-1000, "source": "Mail", "summary": "Newest", "body": "First", "actionable": False},
                {"desktop": True, "id": 2, "at": now-2000, "source": "Other", "summary": "Interleaved", "body": "Other", "actionable": False},
                {"desktop": True, "id": 3, "at": now-3000, "source": "Mail", "summary": "Older", "body": "Second", "actionable": False},
                {"desktop": True, "id": 4, "at": now-4000, "source": "Mail", "summary": "Oldest", "body": "Third", "actionable": False},
            ], constant=True)
        feed=Feed()
        privacy=ScreenPrivacyBoundary()
        self.engine.rootContext().setContextProperty("notchTools",privacy)
        self.engine.rootContext().setContextProperty("prizmaDesktopFeed",feed)
        self.window.setProperty("clearedHistoryAt",0)
        self.window.setProperty("sessionHistory",True)
        self.window.setProperty("mode","sessions")
        QTest.qWait(400)
        listing=self.find_item("notificationHistoryList")
        self.assertEqual(listing.property("count"),2)
        self.click("noticeGroup")
        self.assertEqual(listing.property("count"),3)
        self.assertEqual(self.find_item("noticeGroupTitle").property("text"),"Mail")
        self.assertIn("3",self.find_item("noticeGroupCount").property("text"))
        self.assertTrue(self.find_item("noticeGroupBack").isVisible())
        self.assertFalse(any(child.isVisible() for child in listing.findChildren(QQuickItem,"noticeGroup")))
        pane=self.find_item("sessionsPane")
        expanded=pane.property("grouped").toVariant()
        self.assertEqual([entry["id"] for entry in expanded],[1,3,4])
        self.assertEqual([entry["body"] for entry in expanded],["First","Second","Third"])
        self.assertEqual([entry["at"] for entry in expanded],[now-1000,now-3000,now-4000])
        self.assertTrue(all(entry["actionable"] is False for entry in expanded))
        self.click("noticeGroupBack")
        self.assertEqual(listing.property("count"),2)
        self.assertFalse(self.find_item("noticeGroupBack").isVisible())
        search=self.find_item("notificationSearch")
        search.setProperty("text","est")
        QTest.qWait(120)
        self.assertEqual(listing.property("count"),1)
        self.click("noticeGroup")
        self.assertEqual([entry["id"] for entry in pane.property("grouped").toVariant()],[1,4])
        self.assertFalse(search.isVisible())
        self.click("noticeGroupBack")
        self.assertEqual(search.property("text"),"est")
        self.assertEqual(listing.property("count"),1)
        self.click("noticeGroup")
        privacy.presenting=True
        privacy.changed.emit()
        QTest.qWait(150)
        # The host may dismiss the entire pane when privacy begins; no
        # stale group objects or strings should survive reopening.
        if self.window.property("mode") == "sessions":
            self.assertFalse(self.find_item("sessionsPane").property("drilling"))
            self.assertEqual(self.find_item("notificationHistoryList").property("count"),0)
        else:
            self.assertEqual(self.window.property("mode"),"")
        privacy.presenting=False
        privacy.changed.emit()
        self.window.setProperty("mode","sessions")
        QTest.qWait(300)
        self.assertFalse(self.find_item("sessionsPane").property("drilling"))
        self.assertEqual(self.find_item("notificationHistoryList").property("count"),2)
        self.assertEqual(self.window.property("clearedHistoryAt"),0)

    def test_notification_search_filters_before_grouping_and_never_clears_history(self):
        now = QDateTime.currentMSecsSinceEpoch()
        class Feed(QObject):
            historyChanged = Signal()
            history = Property("QVariantList", lambda self: [
                {"desktop": True, "id": 1, "at": now-1000, "source": "Mail", "summary": "İstanbul toplantısı", "body": "Test agenda", "actionable": False},
                {"desktop": True, "id": 2, "at": now-2000, "source": "Mail", "summary": "Different notice", "body": "No match", "actionable": False},
            ], notify=historyChanged)
        feed=Feed()
        notifications=NotificationsBoundary([], [
            {"desktop": False,"id":"a", "at":now-3000,"source":"Codex","project":"Prizma","approval":True},
            {"desktop": False,"id":"b", "at":now-4000,"source":"Claude Code","project":"Other","approval":False},
        ])
        self.engine.rootContext().setContextProperty("prizmaDesktopFeed",feed)
        self.engine.rootContext().setContextProperty("prizmaPromptNotifications",notifications)
        self.window.setProperty("clearedHistoryAt",0)
        self.window.setProperty("sessionHistory",True)
        self.window.setProperty("mode","sessions")
        QTest.qWait(400)
        listing=self.find_item("notificationHistoryList")
        self.assertEqual(listing.property("count"),3) # grouped two Mail rows
        search=self.find_item("notificationSearch")
        search.setProperty("text","istanbul agenda")
        QTest.qWait(100)
        self.assertEqual(listing.property("count"),1)
        search.setProperty("text","")
        self.click("noticeFilter-approval")
        self.assertEqual(listing.property("count"),1)
        self.click("noticeFilter-all")
        self.assertEqual(listing.property("count"),3)
        self.assertEqual(self.window.property("clearedHistoryAt"),0)

    def test_ai_completion_quiet_hours_explicit_local_schedule_and_protected_history(self):
        from datetime import datetime
        now = QDateTime.currentMSecsSinceEpoch()
        class Policy(NotificationsBoundary):
            changed = Signal()
            def __init__(self):
                super().__init__([], [
                    {"id":"reply", "at":now-1000,"source":"Codex","project":"Synthetic work","approval":False},
                    {"id":"approve", "at":now-2000,"source":"Claude","project":"Needs review","approval":True},
                ])
                self.values = {}
            def put(self, name, value):
                if self.values.get(name) != value:
                    self.values[name] = value
                    self.changed.emit()
            completionPopups = Property(bool, lambda self: self.values.get("completion",False),
                lambda self,value:self.put("completion",value), notify=changed)
            focusAllowCompletions = Property(bool, lambda self:self.values.get("focusCompletion",False),
                lambda self,value:self.put("focusCompletion",value), notify=changed)
            focusQuiet = Property(bool, lambda self:self.values.get("quiet",False),
                lambda self,value:self.put("quiet",value), notify=changed)
            focusAllowApprovals = Property(bool, lambda self:self.values.get("approval",True),
                lambda self,value:self.put("approval",value), notify=changed)
        class Privacy(QObject):
            changed = Signal()
            presenting = False
            clipboardPrivate = Property(bool, lambda self: False, constant=True)
            presentationMode = Property(bool, lambda self: self.presenting, notify=changed)
        class Feed(QObject):
            history = Property("QVariantList", lambda self: [
                {"desktop":True,"id":1,"at":now-3000,"source":"System","summary":"Critical notice","urgency":2,"actionable":False},
            ],constant=True)
        policy, privacy, feed = Policy(), Privacy(), Feed()
        self.engine.rootContext().setContextProperty("prizmaPromptNotifications",policy)
        self.engine.rootContext().setContextProperty("notchTools",privacy)
        self.engine.rootContext().setContextProperty("prizmaDesktopFeed",feed)
        keys = ("completionQuietHours","completionPopups","focusCompletions","focusApprovals",
                "focusQuietEnabled","clearedHistoryAt","language")
        original = {key:self.window.property(key) for key in keys}
        def at(hour,minute):
            # The existing clock tick catches up normally. Inspect this synthetic
            # local instant synchronously, not a sleep or a real-time boundary.
            stamp = int(datetime(2026,12,27,hour,minute).timestamp()*1000)
            self.window.setProperty("clock", QDateTime.fromMSecsSinceEpoch(stamp))
        try:
            self.window.setProperty("completionQuietHours","")
            self.window.setProperty("completionPopups",True)
            self.window.setProperty("focusCompletions",True)
            self.window.setProperty("focusApprovals",True)
            self.window.setProperty("focusQuietEnabled",False)
            self.window.setProperty("clearedHistoryAt",0)
            self.window.setProperty("settingsSection",7)
            self.window.setProperty("mode","appearance")
            QTest.qWait(350)
            start = self.find_item("completionQuietStart")
            end = self.find_item("completionQuietEnd")
            apply = self.find_item("completionQuietApply")
            self.assertTrue(apply.isVisible() and apply.isEnabled())
            self.assertEqual(start.property("text"),"22:00")
            self.assertEqual(end.property("text"),"08:00")
            self.assertEqual(self.window.property("completionQuietHours"),"")
            self.assertTrue(policy.completionPopups and policy.focusAllowCompletions)
            finder = self.find_item("settingsFinder")
            finder.setProperty("text","quiet hours")
            QTest.qWait(90)
            self.assertGreater(self.find_item("settingsSearchResults").property("count"),0)
            self.assertFalse(apply.isVisible(), "search is navigation, not a live control")
            self.click("settingsResult0")
            QTest.qWait(80)
            self.assertEqual(self.window.property("completionQuietHours"),"", "search never enables a range")
            start = self.find_item("completionQuietStart")
            end = self.find_item("completionQuietEnd")
            apply = self.find_item("completionQuietApply")
            end.setProperty("text","22:00")
            self.assertFalse(apply.isEnabled(), "equal endpoints never silence all day")
            end.setProperty("text","24:00")
            self.assertFalse(apply.isEnabled())
            end.setProperty("text","08:30")
            self.assertEqual(self.window.property("completionQuietHours"),"", "typing is a draft only")
            self.click("completionQuietApply")
            self.assertEqual(self.window.property("completionQuietHours"),"22:00-08:30")
            self.assertFalse(apply.isEnabled(), "already-applied range is not an action")
            for hour,minute,active in ((21,59,False),(22,0,True),(0,0,True),(8,29,True),(8,30,False)):
                at(hour,minute)
                self.assertEqual(self.window.property("completionQuietNow"),active)
                self.assertEqual(policy.completionPopups,not active)
                self.assertEqual(policy.focusAllowCompletions,not active)
                self.assertTrue(policy.focusAllowApprovals, "schedule never modifies approval policy")
                self.assertFalse(policy.focusQuiet, "schedule does not activate focus or desktop quiet")
            self.window.setProperty("focusQuietEnabled",True)
            self.window.setProperty("watchStarted",now)
            at(23,0)
            self.assertTrue(policy.focusQuiet)
            self.assertTrue(policy.focusAllowApprovals)
            self.assertFalse(policy.focusAllowCompletions, "quiet hours also cover focus-allowed completions")
            at(12,0)
            self.assertTrue(policy.focusAllowCompletions, "existing focus preference resumes outside range")
            self.window.setProperty("watchStarted",0)
            privacy.presenting=True
            privacy.changed.emit()
            at(12,0)
            self.assertTrue(policy.focusQuiet)
            self.assertFalse(policy.focusAllowCompletions)
            self.assertFalse(policy.focusAllowApprovals, "existing presentation policy remains")
            privacy.presenting=False
            privacy.changed.emit()
            self.window.setProperty("sessionHistory",True)
            self.window.setProperty("mode","sessions")
            QTest.qWait(350)
            at(23,0)
            self.assertTrue(self.window.property("completionQuietNow"))
            self.assertEqual(self.find_item("notificationHistoryList").property("count"),3)
            self.assertEqual([row["id"] for row in policy.past],["reply","approve"])
            self.assertEqual(policy.opened,[])
            unread = self.window.property("unreadHistoryReplies")
            self.assertEqual([row["id"] for row in (unread.toVariant() if isinstance(unread,QJSValue) else unread)],["reply"])
            self.window.setProperty("settingsSection",7)
            self.window.setProperty("mode","appearance")
            QTest.qWait(350)
            self.assertEqual(self.find_item("completionQuietEnd").property("text"),"08:30")
            self.window.setProperty("language","en")
            QTest.qWait(70)
            self.assertEqual(self.find_item("completionQuietApply").property("text"),"Update hours")
            self.capture("completion-quiet-hours")
            self.click("completionQuietReset")
            self.assertEqual(self.window.property("completionQuietHours"),"")
            self.assertTrue(policy.completionPopups)
            self.assertTrue(policy.focusAllowCompletions)
            self.assertEqual(self.find_item("completionQuietStart").property("text"),"22:00")
            self.assertEqual(self.find_item("completionQuietEnd").property("text"),"08:00")
            self.window.setProperty("completionQuietHours","bad imported value")
            at(23,0)
            self.assertFalse(self.window.property("completionQuietNow"))
            self.assertTrue(policy.completionPopups, "invalid persisted range cannot mute alerts")
        finally:
            self.window.setProperty("watchStarted",0)
            for key,value in original.items(): self.window.setProperty(key,value)

    def test_notification_history_completion_snooze_expires_without_dismissing_protected_rows(self):
        now = QDateTime.currentMSecsSinceEpoch()
        class Privacy(QObject):
            changed = Signal()
            private = False
            presenting = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: self.presenting, notify=changed)
        class Feed(QObject):
            history = Property("QVariantList", lambda self: [
                {"desktop":True, "id":1, "at":now-3000, "source":"System", "summary":"Critical notice", "urgency":2, "actionable":False}
            ], constant=True)
        privacy, feed = Privacy(), Feed()
        notices = NotificationsBoundary([], [
            {"id":"reply", "at":now-1000, "source":"Codex", "project":"Synthetic work", "approval":False},
            {"id":"approve", "at":now-2000, "source":"Codex", "project":"Needs review", "approval":True},
        ])
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.engine.rootContext().setContextProperty("prizmaDesktopFeed", feed)
        self.engine.rootContext().setContextProperty("prizmaPromptNotifications", notices)
        self.window.setProperty("clearedHistoryAt", 0)
        self.window.setProperty("sessionHistory", True)
        self.window.setProperty("mode", "sessions")
        QTest.qWait(400)
        listing = self.find_item("notificationHistoryList")
        self.assertEqual(listing.property("count"), 3)
        self.assertFalse(self.window.property("snoozeBlocked"))
        self.click("noticeSnooze")
        self.assertEqual(listing.property("count"), 2, "approval and critical desktop remain visible")
        self.assertEqual(notices.opened, [], "snooze does not route or dismiss any notice")
        self.assertEqual(len(notices.past), 2)
        self.assertEqual(self.window.property("clearedHistoryAt"), 0)
        self.window.setProperty("mode", "")
        QTest.qWait(150)
        self.window.setProperty("mode", "sessions")
        QTest.qWait(300)
        listing = self.find_item("notificationHistoryList")
        self.assertEqual(listing.property("count"), 2, "temporary state outlives pane unload")
        self.click("notificationSnoozedTab")
        self.assertEqual(listing.property("count"), 1)
        self.click("noticeSnooze")
        self.assertEqual(listing.property("count"), 0, "show now removes exact snooze")
        self.click("notificationSnoozedTab")
        self.assertEqual(listing.property("count"), 3)
        self.click("noticeSnooze")
        self.assertEqual(listing.property("count"), 2)
        QMetaObject.invokeMethod(self.window, "pruneHistorySnoozes", Q_ARG("QVariant", QDateTime.currentMSecsSinceEpoch()+600001))
        QTest.qWait(100)
        self.assertEqual(listing.property("count"), 3, "expired snooze returns to Prizma history without a new notification")
        self.click("noticeSnooze")
        privacy.private = True
        privacy.changed.emit()
        QTest.qWait(120)
        self.assertTrue(self.window.property("snoozeBlocked"))
        self.assertEqual(listing.property("count"), 3)
        self.assertFalse(self.find_item("notificationSnoozedTab").isVisible())
        privacy.private = False
        privacy.changed.emit()
        QTest.qWait(120)
        self.assertEqual(listing.property("count"), 3, "privacy exit never restores snoozes")
        self.click("noticeSnooze")
        privacy.presenting = True
        privacy.changed.emit()
        QTest.qWait(120)
        self.assertTrue(self.window.property("snoozeBlocked"))
        state = self.window.property("historySnoozes")
        self.assertEqual(state.toVariant() if isinstance(state, QJSValue) else state, [], "presentation clears ephemeral snooze identities")
        privacy.presenting = False
        privacy.changed.emit()
        self.window.setProperty("sessionHistory", True)
        self.window.setProperty("mode", "sessions")
        QTest.qWait(300)
        self.assertEqual(self.find_item("notificationHistoryList").property("count"), 3)
        self.assertEqual(notices.opened, [])
        # With only a completion left, the empty state still points to the recoverable snooze.
        only = NotificationsBoundary([], [notices.past[0]])
        class EmptyFeed(QObject):
            history = Property("QVariantList", lambda self: [], constant=True)
        empty = EmptyFeed()
        self.engine.rootContext().setContextProperty("prizmaDesktopFeed", empty)
        self.engine.rootContext().setContextProperty("prizmaPromptNotifications", only)
        QTest.qWait(100)
        self.click("noticeSnooze")
        self.assertEqual(self.find_item("notificationHistoryList").property("count"), 0)
        empty_state = self.find_item("notificationHistoryEmpty")
        self.assertIn(empty_state.property("title"), ("Şimdilik görünür bildirim yok.", "No visible notifications for now."))
        self.assertTrue(self.find_item("notificationSnoozedTab").isVisible())

    def test_local_ai_unread_group_marks_exact_replies_and_keeps_history(self):
        now = QDateTime.currentMSecsSinceEpoch()
        class Privacy(QObject):
            changed = Signal()
            private = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: False, constant=True)
        class Feed(QObject):
            history = Property("QVariantList", lambda self: [
                {"desktop":True,"id":1,"at":now-3000,"source":"System","summary":"Critical","urgency":2,"actionable":False}], constant=True)
        privacy, feed = Privacy(), Feed()
        notices = NotificationsBoundary([], [
            {"id":"reply-a","at":now-1000,"source":"Codex","project":"One","approval":False},
            {"id":"reply-b","at":now-1100,"source":"Codex","project":"Two","approval":False},
            {"id":"reply-c","at":now-1200,"source":"Claude Code","project":"Deferred","approval":False},
            {"id":"approval","at":now-1300,"source":"Codex","project":"Review","approval":True},
        ])
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.engine.rootContext().setContextProperty("prizmaDesktopFeed", feed)
        self.engine.rootContext().setContextProperty("prizmaPromptNotifications", notices)
        self.window.setProperty("clearedHistoryAt",0)
        self.window.setProperty("sessionHistory",True)
        self.window.setProperty("mode","sessions")
        QTest.qWait(400)
        listing=self.find_item("notificationHistoryList")
        self.assertEqual(listing.property("count"),5)
        self.click("noticeFilter-unread")
        self.assertEqual(listing.property("count"),2,"two providers, Codex collapsed")
        self.assertEqual(self.find_item("noticeGroup").property("text"),"+1")
        self.click("noticeGroup")
        self.assertEqual(listing.property("count"),2)
        self.assertEqual(self.find_item("noticeGroupTitle").property("text"),"Codex")
        self.click("noticeMarkRead")
        self.assertEqual(listing.property("count"),1)
        self.click("noticeGroupBack")
        self.assertEqual(listing.property("count"),2)
        self.assertEqual(len(notices.past),4)
        self.assertEqual(notices.opened,[])
        self.window.setProperty("mode","")
        QTest.qWait(150)
        self.window.setProperty("mode","sessions")
        QTest.qWait(300)
        self.click("noticeFilter-unread")
        self.assertEqual(self.find_item("notificationHistoryList").property("count"),2,"read decision survives pane unload")
        self.find_item("notificationSearch").setProperty("text","Two")
        QTest.qWait(100)
        self.click("noticeMarkMatchingRead")
        self.assertEqual(self.find_item("notificationHistoryList").property("count"),0)
        self.find_item("notificationSearch").setProperty("text","")
        QTest.qWait(100)
        self.assertEqual(self.find_item("notificationHistoryList").property("count"),1)
        self.click("noticeSnooze")
        self.assertEqual(self.find_item("notificationHistoryList").property("count"),0)
        self.click("noticeFilter-all")
        self.assertEqual(self.find_item("notificationHistoryList").property("count"),4,"marked replies, approval and critical remain")
        self.click("notificationSnoozedTab")
        self.assertEqual(self.find_item("notificationHistoryList").property("count"),1)
        self.assertFalse(self.find_item("noticeMarkMatchingRead").isVisible())
        privacy.private=True
        privacy.changed.emit()
        QTest.qWait(120)
        entries=self.window.property("historyReadEntries")
        self.assertEqual(entries.toVariant() if isinstance(entries,QJSValue) else entries,[])
        self.assertEqual(notices.opened,[])
        self.assertEqual(self.window.property("clearedHistoryAt"),0)

    def test_notices_of_one_program_share_a_row(self):
        now = QDateTime.currentMSecsSinceEpoch()

        class Feed(QObject):
            historyChanged = Signal()
            history = Property("QVariantList", lambda self: [{"desktop": True, "id": i, "at": now - 1000 * i, "source": "Spectacle" if i < 4 else "Discord",
                "summary": f"Bildirim {i}", "body": "", "actionable": False, "icon": ""} for i in range(1, 6)], notify=historyChanged)
        feed = Feed()
        self.engine.rootContext().setContextProperty("prizmaDesktopFeed", feed)
        self.engine.rootContext().setContextProperty("prizmaPromptNotifications", NotificationsBoundary([], []))
        self.window.setProperty("clearedHistoryAt", 0)
        self.window.setProperty("noticesSeenAt", now - 60000)
        self.window.setProperty("sessionHistory", True)
        self.window.setProperty("mode", "sessions")
        QTest.qWait(450)
        rows = self.find_item("notificationHistoryList")
        self.assertEqual(rows.property("count"), 2)
        self.assertEqual(self.find_item("noticeGroup").property("text"), "+2")
        self.assertTrue(self.find_item("noticeUnread").isVisible())
        self.assertGreater(self.window.property("noticesSeenAt"), now - 60000)
        if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
            self.window.grabWindow().save(f"{folder}/notices.png")
        self.click("noticeGroup")
        self.assertEqual(rows.property("count"), 3)
        self.assertEqual(self.find_item("noticeGroupTitle").property("text"),"Spectacle")

    def test_settings_search_clears_when_privacy_begins(self):
        class SearchPrivacy(QObject):
            changed = Signal()
            private = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: False, constant=True)
        privacy = SearchPrivacy()
        self.engine.rootContext().setContextProperty("notchTools", privacy)
        self.window.setProperty("mode", "appearance")
        QTest.qWait(350)
        finder = self.find_item("settingsFinder")
        finder.setProperty("text", "language")
        QTest.qWait(100)
        self.assertGreater(self.find_item("settingsSearchResults").property("count"), 0)
        privacy.private = True
        privacy.changed.emit()
        QTest.qWait(120)
        self.assertEqual(finder.property("text"), "")
        self.assertFalse(finder.isEnabled())
        self.assertFalse(self.find_item("settingsSearchResults").isVisible())
        privacy.private = False
        privacy.changed.emit()
        QTest.qWait(100)
        self.assertTrue(finder.isEnabled())
        self.assertEqual(finder.property("text"), "")

    def test_settings_search_keyboard_click_and_unsupported_visibility(self):
        self.window.setProperty("mode", "appearance")
        QTest.qWait(350)
        finder = self.find_item("settingsFinder")
        finder.forceActiveFocus()
        finder.setProperty("text", "alt bar")
        QTest.qWait(100)
        results = self.find_item("settingsSearchResults")
        self.assertGreater(results.property("count"), 1)
        QTest.keyClick(self.window, Qt.Key_Down)
        self.assertEqual(results.property("currentIndex"), 1)
        QTest.keyClick(self.window, Qt.Key_Up)
        self.assertEqual(results.property("currentIndex"), 0)
        QTest.keyClick(self.window, Qt.Key_Escape)
        self.assertEqual(finder.property("text"), "")
        finder.setProperty("text", "language")
        QTest.qWait(100)
        previous = self.window.property("language")
        self.click("settingsResult0")
        QTest.qWait(100)
        self.assertTrue(self.find_item("settingsSection3").property("current"))
        self.assertEqual(self.window.property("language"), previous)
        finder.setProperty("text", "prizma-local-mcp --socket")
        QTest.qWait(100)
        self.assertTrue(self.find_item("settingsNothing").isVisible(), "private runtime commands are not indexed")
        self.desktop.fixture_island = True
        self.desktop.shellModeChanged.emit()
        finder.setProperty("text", "Hide the dock when a window reaches it")
        QTest.qWait(100)
        self.assertEqual(results.property("count"), 0, "unsupported dock section is not searchable")

    def test_settings_list_leads_to_sections_and_pages(self):
        self.window.setProperty("mode", "appearance")
        QTest.qWait(450)
        self.click("settingsSection1")
        self.click("openMusic")
        self.assertTrue(self.window.property("openMusic"))
        self.click("openToday")
        self.assertFalse(self.window.property("openMusic"))
        if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
            self.window.grabWindow().save(f"{folder}/settings.png")
        self.find_item("settingsFinder").setProperty("text", "sagdaki hicbir sey")
        QTest.qWait(80)
        self.assertTrue(self.find_item("settingsNothing").isVisible())
        finder = self.find_item("settingsFinder")
        finder.setProperty("text", "Hide the dock when a window reaches it")
        finder.forceActiveFocus()
        QTest.qWait(100)
        self.assertTrue(self.find_item("settingsResult0").isVisible(), "English search matches Turkish setting")
        self.assertFalse(self.find_item("dockAutoHide").isVisible(), "search never exposes live controls")
        self.assertFalse(self.window.property("dockAutoHide"))
        self.capture("settingsfound")
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(140)
        self.assertEqual(finder.property("text"), "")
        self.assertTrue(self.find_item("settingsSection2").property("current"))
        self.assertTrue(self.find_item("dockAutoHide").isVisible(), "navigated to the exact setting")
        self.assertFalse(self.window.property("dockAutoHide"), "Enter only navigates; it never toggles")
        self.click("dockAutoHide")
        self.assertTrue(self.window.property("dockAutoHide"))
        self.window.setProperty("dockAutoHide", False)
        for index in range(9):
            self.click(f"settingsSection{index}")
            self.assertFalse(self.find_item("settingsNothing").isVisible())
            QTest.qWait(60)
            self.capture(f"settings{index}")
        self.click("settingsSection0")
        self.click("settingsPage-wallpapers")
        self.assertEqual(self.window.property("mode"), "wallpapers")

    def test_island_opens_on_today_even_while_something_plays(self):
        self.session.play(title="Şarkı", artist="Biri", duration=182000, position=7000)
        self.window.setProperty("mode", "")
        self.window.openIdleIsland()
        self.assertEqual(self.window.property("mode"), "overview")

    def test_media_cover_fallback_uses_known_source_mark_without_duplicate(self):
        self.window.setProperty("mode", "activity")
        self.desktop.fixture_spotify_icon = True
        for brand, app in (("youtube", "chrome"), ("youtubemusic", "chrome"),
                           ("soundcloud", "chrome"), ("twitch", "firefox"),
                           ("netflix", "firefox"), ("spotify", "spotify"), ("", "spotify")):
            self.session.play(title="Source fixture", brand=brand, app=app, artwork="", duration=180000)
            QTest.qWait(220)
            stand = self.find_item("coverStandIn")
            self.assertTrue(stand.isVisible())
            self.assertTrue(stand.property("hasSourceMark"), (brand, app))
            mark = stand.findChild(QObject, "coverSourceMark")
            self.assertTrue(mark.property("known"), (brand, app))
            self.assertLessEqual(mark.width(), stand.width() * .52, "one compact source mark, not a large second tile")
            if brand in ("youtube", "youtubemusic", "soundcloud", "twitch", "netflix"):
                self.assertEqual(mark.property("brand"), brand)
            else:
                self.assertEqual(mark.property("icon"), "spotify")
            self.assertFalse(self.find_item("mediaSourceBadge").isVisible())
            self.assertFalse(stand.findChild(QObject, "coverFallbackNote").isVisible())
        self.session.play(brand="unknown", app="chrome", artwork="")
        QTest.qWait(220)
        self.assertFalse(stand.property("hasSourceMark"))
        self.assertTrue(stand.findChild(QObject, "coverFallbackNote").isVisible())
        self.desktop.fixture_spotify_icon = False
        self.session.play(brand="spotify", app="spotify", artwork="")
        QTest.qWait(220)
        self.assertFalse(stand.property("hasSourceMark"), "missing system icon uses note")
        import tempfile
        with tempfile.TemporaryDirectory() as folder:
            artwork = Path(folder) / "artwork.png"
            picture = QPixmap(32, 32)
            picture.fill(QColor("#5599cc"))
            self.assertTrue(picture.save(str(artwork)))
            self.session.play(brand="youtube", artwork=QUrl.fromLocalFile(str(artwork)).toString())
            QTest.qWait(450)
            self.assertFalse(stand.isVisible(), "actual artwork still wins")
            self.assertTrue(self.find_item("mediaSourceBadge").isVisible(), "real artwork retains source badge")

    def test_track_without_a_picture_gets_a_coloured_cover(self):
        self.session.play(title="Şarkı", artist="", duration=182000, position=7000, brand="youtube")
        self.window.setProperty("mode", "activity")
        QTest.qWait(450)
        stand = self.find_item("coverStandIn")
        self.assertTrue(stand.isVisible())
        self.assertEqual(stand.property("tone").name(), "#ff0033")
        if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
            self.window.grabWindow().save(f"{folder}/cover.png")

    @unittest.skipUnless(os.environ.get("PRIZMA_UI_CAPTURES"), "set PRIZMA_UI_CAPTURES to a folder")
    def test_capture_every_page(self):
        folder = os.environ["PRIZMA_UI_CAPTURES"]
        self.desktop.set_outputs(["HDMI-A-1", "DP-1"])
        for page in ("activity", "controls", "calendar", "appearance", "rules", "profiles", "sessions", "widgets", "sites",
                     "chat", "studio", "overview", "tools", "wallpapers", "metrics", "tokens", "search", "windows", "day"):
            self.window.setProperty("mode", page)
            QTest.qWait(420)
            self.window.grabWindow().save(f"{folder}/{page}.png")
        self.window.setProperty("mode", "appearance")
        QTest.qWait(400)
        self.click("settingsSection3")
        self.click("panelOutputChoice")
        QTest.qWait(200)
        self.window.grabWindow().save(f"{folder}/combo.png")
        self.layouts.extra_windows = [{"id": f"w{i}", "app": f"app{i}", "title": f"Pencere başlığı {i}", "output": "DP-1"}
                                      for i in range(25)]
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        dock.show()
        QTest.qWait(200)
        dock.grabWindow().save(f"{folder}/dock.png")
        dock.findChild(QObject, "dockOverflowPopup").open()
        QTest.qWait(300)
        dock.findChild(QObject, "dockOverflowItems").window().grabWindow().save(f"{folder}/overflow.png")
        dock.close()
        dock.deleteLater()

    def test_virtual_desktop_buttons_switch_without_closing_the_list(self):
        self.click("windowsButton")
        self.click("virtualDesktop1")
        self.assertEqual(self.layouts.navigation, [("desktop", "second")])
        self.assertEqual(self.window.property("mode"), "windows")

    def test_glass_groups_leave_click_through_gaps(self):
        self.window.setWidth(952)
        QTest.qWait(90)
        left, activity, right, resources, battery, tokens, calendar = self.desktop.surfaces
        self.assertLessEqual(max(group["height"] for group in (left, activity, right)), 34)
        for group in (left, activity, right, resources, battery, tokens):
            self.assertGreater(group["radius"], 0)
            self.assertLessEqual(group["radius"], group["height"] / 3)
        self.assertLessEqual(sum(group["width"] for group in (left, activity, right, resources, battery, tokens)), 765)
        self.assertLess(left["x"] + left["width"], resources["x"])
        self.assertLess(resources["x"] + resources["width"], activity["x"])
        self.assertLess(activity["x"] + activity["width"], battery["x"])
        self.assertLess(activity["x"] + activity["width"], tokens["x"])
        self.assertLess(tokens["x"] + tokens["width"], battery["x"])
        self.assertLess(battery["x"] + battery["width"], right["x"])
        self.assertLess(calendar["x"] + calendar["width"], tokens["x"])
        self.assertLessEqual(left["x"], 32)
        self.assertGreaterEqual(right["x"] + right["width"], self.window.width() - 32)

        self.window.setWidth(460)
        QTest.qWait(90)
        left, activity, right = self.desktop.surfaces
        self.assertLess(left["x"] + left["width"], activity["x"])
        self.assertLess(activity["x"] + activity["width"], right["x"])
        self.assertAlmostEqual(activity["x"] + activity["width"] / 2, self.window.width() / 2)

        self.click("controlsButton")
        self.assertEqual(self.window.property("mode"), "controls")
        QTest.qWait(300)
        page = self.find_item("activityIsland")
        self.assertGreater(page.height(), 300, "the page unfolds from the island")
        self.assertAlmostEqual(page.mapToScene(QPointF(page.width() / 2, 0)).x(), self.window.width() / 2, delta=1)
        self.assertLessEqual(page.width(), self.window.width())

    def test_every_page_opens_in_the_middle(self):
        self.window.setWidth(1280)
        for page in ("search", "windows", "calendar", "controls", "appearance", "profiles", "rules", "widgets", "metrics", "tokens"):
            self.window.setProperty("mode", page)
            QTest.qWait(330)
            island = self.find_item("activityIsland")
            self.assertGreater(island.height(), 200, page)
            self.assertAlmostEqual(island.mapToScene(QPointF(island.width() / 2, 0)).x(), 640, delta=1, msg=page)

    def test_glass_shadow_fades_outside_the_clickable_surface(self):
        surface = self.desktop.surfaces[0]
        frame = self.window.grabWindow()
        self.assertFalse(frame.isNull())
        scale = frame.width() / self.window.width()
        x = round((surface["x"] + surface["width"] / 2) * scale)
        base = surface["y"] + surface["height"]
        near = frame.pixelColor(x, round((base + 2) * scale)).alpha()
        farther = frame.pixelColor(x, round((base + 9) * scale)).alpha()
        self.assertGreater(near, farther)
        self.assertGreater(farther, 0)
        self.assertEqual(frame.pixelColor(x, round((base + 27) * scale)).alpha(), 0)

    def test_native_display_control_keeps_dimming_separate_from_hardware(self):
        class Backend(QObject):
            changed = Signal()

            def __init__(self, rows):
                super().__init__()
                self.rows = rows
                self.writes = []

            devices = Property("QVariantMap", lambda self: {"brightnessDisplays": self.rows}, notify=changed)

            @Slot(int)
            @Slot(int, str)
            def setBrightness(self, value, screen=""):
                self.writes.append((value, screen))

        hardware = Backend([])
        dimmer = Backend([{"id": "1", "label": "Desk", "value": 90}])
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BrightnessTarget.qml")))
        target = component.createWithInitialProperties({"session": hardware, "dimmer": dimmer})
        self.assertIsNotNone(target, component.errorString())
        try:
            self.assertTrue(target.property("dimming"))
            target.adjust(64)
            hardware.rows = [{"id": "internal", "internal": True, "method": "WMI", "value": 40},
                             {"id": "second", "label": "External", "method": "DDC/CI", "value": 80}]
            hardware.changed.emit()
            self.assertEqual(target.property("count"), 4)
            QTest.qWait(20)
            self.assertEqual(target.property("currentIndex"), 3)
            target.adjust(62)
            self.assertEqual(dimmer.writes, [(64, "1"), (62, "1")])
            self.assertEqual(hardware.writes, [])
            target.setProperty("chosen", "second")
            self.assertIn("DDC/CI", target.property("displayText"))
            self.assertEqual(target.property("reading"), 80)
            target.adjust(75)
            target.setProperty("chosen", "")
            self.assertEqual(target.property("reading"), 60)
            target.adjust(50)
            self.assertEqual(hardware.writes, [(75, "second"), (50, "")])
            hardware.rows = []
            hardware.changed.emit()
            self.assertTrue(target.property("dimming"))
        finally:
            target.deleteLater()

    def test_portable_linux_brightness_never_retargets_removed_output(self):
        class Hardware(QObject):
            changed = Signal()
            rows = [{"id": "original", "label": "Panel", "value": 40}]
            writes = []
            devices = Property("QVariantMap", lambda self: {"brightnessDisplays": self.rows}, notify=changed)

            @Slot(int, str)
            def setBrightness(self, value, output):
                self.writes.append((value, output))

        hardware = Hardware()
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(
            str(Path(__file__).resolve().parents[1] / "ui/BrightnessTarget.qml")))
        target = component.createWithInitialProperties({"session": hardware, "strictHardware": True})
        self.assertIsNotNone(target, component.errorString())
        try:
            QTest.qWait(30)
            self.assertEqual(target.property("count"), 1)
            self.assertEqual(target.property("reading"), 40)
            target.adjust(50)
            self.assertEqual(hardware.writes, [(50, "original")])
            hardware.rows = [{"id": "replacement", "label": "Panel", "value": 80}]
            hardware.changed.emit()
            QTest.qWait(30)
            self.assertEqual(target.property("reading"), -1)
            target.adjust(60)
            self.assertEqual(hardware.writes, [(50, "original")])
            target.setProperty("chosen", "replacement")
            target.adjust(65)
            self.assertEqual(hardware.writes, [(50, "original"), (65, "replacement")])
        finally:
            target.deleteLater()

    def test_displays_and_night_light_are_adjusted_in_place(self):
        class ScreenSession(SessionBoundary):
            writes = []
            devices = Property("QVariantMap", lambda self: {"brightnessDisplays": [
                {"id": "internal", "label": "MSI", "value": 84},
                {"id": "external", "label": "KTC", "value": 38}]}, constant=True)

            @Slot(int)
            @Slot(int, str)
            def setBrightness(self, value, display=""):
                self.writes.append((value, display))

        class Night(QObject):
            changed = Signal()
            on = False
            nightAvailable = Property(bool, lambda self: True, constant=True)
            nightLight = Property(bool, lambda self: self.on, notify=changed)

            @Slot()
            def refresh(self):
                pass

            @Slot()
            def toggleNightLight(self):
                self.on = not self.on
                self.changed.emit()

        session, night = ScreenSession(), Night()
        self.engine.rootContext().setContextProperty("prizmaSession", session)
        self.engine.rootContext().setContextProperty("prizmaQuick", night)
        self.window.setProperty("mode", "controls")
        QTest.qWait(450)
        target = self.find_item("brightnessTarget")
        self.assertEqual(target.property("count"), 3)
        self.assertEqual(target.property("reading"), 61)
        target.adjust(55)
        target.setProperty("chosen", "external")
        self.assertEqual(target.property("reading"), 38)
        slider = self.find_item("brightnessSlider")
        point = slider.mapToScene(QPointF(20, slider.height() / 4)).toPoint()
        QTest.mouseClick(self.window, Qt.LeftButton, Qt.NoModifier, point)
        QTest.qWait(90)
        self.assertEqual(session.writes[0], (55, ""))
        self.assertEqual(session.writes[-1][1], "external")
        self.assertAlmostEqual(session.writes[-1][0], 75, delta=1)
        session.writes.clear()
        QTest.mousePress(self.window, Qt.LeftButton, Qt.NoModifier, point)
        for step in range(1, 31):
            end = point + QPoint(0, step * 3)
            QTest.mouseMove(self.window, end)
            QTest.qWait(20)
        self.assertLess(slider.property("value"), 30)
        QTest.mouseRelease(self.window, Qt.LeftButton, Qt.NoModifier, end)
        QTest.qWait(100)
        self.assertEqual(len(session.writes), 1)
        self.assertEqual(session.writes[0][1], "external")
        self.assertAlmostEqual(session.writes[0][0], 75 - 9000 / slider.height(), delta=2)
        self.click("nightLightToggle")
        self.assertTrue(night.on)
        self.assertEqual(self.desktop.launched, [])
        self.click("nightLightToggle")
        self.assertFalse(night.on)

    def test_quick_controls_opens_a_panel_instead_of_launching_settings_immediately(self):
        self.click("controlsButton", "Sistem Ayarları")
        self.assertEqual(self.window.property("mode"), "controls")
        self.assertEqual(self.desktop.launched, [])

    def test_token_widget_keeps_local_and_api_counts_separate_and_has_a_narrow_fallback(self):
        self.window.setWidth(952)
        QTest.qWait(90)
        self.click("tokenUsageButton")
        self.assertEqual(self.window.property("mode"), "tokens")
        self.assertEqual(self.window.property("tokenCount"), 127)
        self.click("accountTokenScope")
        self.assertEqual(self.window.property("tokenCount"), 1050)
        self.click("localTokenScope")
        self.assertEqual(self.window.property("tokenCount"), 127)
        self.window.setWidth(460)
        QTest.qWait(90)
        self.window.setProperty("mode", "")
        QTest.qWait(300)
        self.click("controlsButton")
        QTest.qWait(200)
        self.click("tokensFromControls")
        self.assertEqual(self.window.property("mode"), "tokens")

    def test_notch_clock_action_reservations_survive_hidden_rail_without_binding_loops(self):
        from PySide6.QtCore import qInstallMessageHandler
        messages = []
        previous = qInstallMessageHandler(lambda _type, _context, message: messages.append(message))
        history = NotificationsBoundary([], [])
        class Recording(QObject):
            recording = Property(bool, lambda self: True, constant=True)
            startedAt = Property("qlonglong", lambda self: started, constant=True)
        started = QDateTime.currentMSecsSinceEpoch() - 65000
        recording = Recording()
        try:
            self.window.setProperty("reducedMotion", False)
            self.window.setProperty("notchMode", True)
            self.window.setProperty("slimWhenMaximized", False)
            self.window.setProperty("custom", '{"clock12":true,"clockSeconds":true,"textSize":120}')
            self.session.play(playing=False)
            self.session.headset_closed = True
            self.session.headsetChanged.emit()
            self.engine.rootContext().setContextProperty("prizmaPromptNotifications", history)
            self.engine.rootContext().setContextProperty("prizmaRecorder", recording)
            self.window.setWidth(460)
            self.window.setProperty("mode", "")
            QTest.mouseMove(self.window, QPoint(20, 100))
            QTest.qWait(400)
            island = self.find_item("activityIsland")
            primary = self.find_item("activityButton")
            clock = self.find_item("notchLipTime")
            record = self.find_item("islandRecording")
            mic = self.find_item("islandMicButton")
            hist = self.find_item("islandHistoryButton")
            self.assertTrue(record.isVisible() and mic.isVisible() and hist.isVisible())
            expected = island.property("compactWidth") - 28 - 27 - record.width() - 4
            self.assertAlmostEqual(primary.width(), expected, delta=1)
            before = (island.property("compactWidth"), primary.width())
            self.layouts.covered = [self.window.property("outputName")]
            self.layouts.coveredOutputsChanged.emit()
            self.window.setProperty("peeking", False)
            self.window.setProperty("noticeUntil", 0)
            QTest.qWait(450)
            self.assertTrue(clock.isVisible())
            self.assertEqual((island.property("compactWidth"), primary.width()), before)
            self.window.setProperty("peeking", True)
            QTest.qWait(350)
            self.assertTrue(not clock.isVisible() and record.isVisible() and mic.isVisible() and hist.isVisible())
            self.assertEqual((island.property("compactWidth"), primary.width()), before)
            self.layouts.covered = []
            self.layouts.coveredOutputsChanged.emit()
            now = QDateTime.currentMSecsSinceEpoch()
            active = NotificationsBoundary([{"source":"Codex", "session":"fixture", "active":True, "phase":"tools", "started":now-1000, "updated":now}], [])
            self.engine.rootContext().setContextProperty("prizmaPromptNotifications", active)
            self.window.setWidth(960)
            QTest.qWait(350)
            self.assertTrue(self.find_item("islandFocusButton").isVisible())
            self.assertFalse(hist.isVisible())
            self.assertAlmostEqual(primary.width(), island.property("compactWidth") - 32 - 27 - record.width() - 4, delta=1)
        finally:
            qInstallMessageHandler(previous)
        self.assertFalse([m for m in messages if "Binding loop detected" in m and ("ActivityIsland" in m or "notchLip" in m)], messages)

    def test_hidden_clock_text_disappears_at_start_of_reveal(self):
        from PySide6.QtCore import qInstallMessageHandler
        messages = []
        previous = qInstallMessageHandler(lambda _type, _context, message: messages.append(message))
        try:
            self.window.setProperty("reducedMotion", False)
            self.window.setProperty("notchMode", True)
            self.session.play(playing=False)
            self.window.setWidth(960)
            self.window.setProperty("language", "tr")
            QTest.mouseMove(self.window, QPoint(20, 100))
            self.layouts.covered = [self.window.property("outputName")]
            self.layouts.coveredOutputsChanged.emit()
            self.window.setProperty("peeking", False)
            QTest.qWait(420)
            lip = self.find_item("notchLip")
            time = self.find_item("notchLipTime")
            date = self.find_item("notchLipDate")
            self.assertTrue(lip.isVisible() and time.isVisible() and date.isVisible())
            self.window.setProperty("peeking", True)
            QTest.qWait(1)
            self.assertFalse(time.isVisible() or date.isVisible(), "clock text must not travel into the notch while opening")
            QTest.qWait(65)
            island = self.find_item("activityIsland")
            self.assertGreaterEqual(island.property("morphDuration") or 225, 270, "attached notch geometry uses a gentler transition")
            self.assertGreater(island.opacity(), 0.0)
            self.assertLess(island.opacity(), 1.0, "notch must fade in instead of popping")
            QTest.qWait(300)
            self.assertTrue(island.isVisible())
            self.assertAlmostEqual(island.opacity(), 1.0)
            self.window.setProperty("peeking", False)
            QTest.qWait(65)
            self.assertGreater(time.parentItem().opacity(), 0.0)
            self.assertLess(time.parentItem().opacity(), 1.0, "clock must fade in when notch closes")
            QTest.qWait(350)
            self.assertTrue(time.isVisible() and date.isVisible())
            self.window.setProperty("custom", '{"clock12":true,"clockSeconds":true,"textSize":120}')
            QTest.qWait(35)
            self.assertLessEqual(time.width() + date.width(), lip.width())
        finally:
            qInstallMessageHandler(previous)
        self.assertFalse([m for m in messages if "Binding loop detected" in m and ("notchLip" in m or 'property "text"' in m)], messages)

    def test_hidden_notch_clock_date_hover_click_and_normal_header(self):
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("notchMode", True)
        self.session.play(playing=False)
        self.window.setWidth(960)
        self.window.setProperty("language", "en")
        self.window.setProperty("custom", '{"clock12":true,"clockSeconds":true}')
        QTest.mouseMove(self.window, QPoint(20, 100))
        self.layouts.covered = [self.window.property("outputName")]
        self.layouts.coveredOutputsChanged.emit()
        self.window.setProperty("clock", QDateTime.fromString("2026-12-28T19:32:05", Qt.DateFormat.ISODate))
        QTest.qWait(45)
        lip = self.find_item("notchLip")
        clock = self.find_item("notchLipTime")
        date = self.find_item("notchLipDate")
        island = self.find_item("activityIsland")
        self.assertTrue(lip.isVisible() and clock.isVisible() and date.isVisible())
        self.assertFalse(island.isVisible())
        self.assertEqual(clock.property("text"), "7:32:05 PM")
        self.assertEqual(date.property("text"), "Mon 28 Dec")
        self.assertGreater(date.mapToScene(QPointF()).x(), clock.mapToScene(QPointF(clock.width(), 0)).x())
        self.assertNotEqual(clock.property("color"), date.property("color"))
        self.assertGreater(lip.height(), 16)
        self.assertEqual(len(self.desktop.surfaces), 1)
        region = self.desktop.surfaces[0]
        self.assertAlmostEqual(region["x"], lip.x(), delta=1)
        self.assertAlmostEqual(region["width"], lip.width(), delta=1)
        self.assertAlmostEqual(region["height"], lip.height()-1, delta=1)
        self.capture("hidden-clock-pill")
        QTest.mouseMove(self.window, QPoint(self.window.width()//2, 14))
        QTest.qWait(200)
        self.assertTrue(island.isVisible())
        self.assertFalse(clock.isVisible() or date.isVisible())
        self.assertNotEqual(self.window.property("mode"), "", "idle hover opens the full landing panel directly")
        self.assertGreater(island.height(), 46)
        self.assertTrue(self.window.property("openedByPush"))
        self.assertFalse(self.window.property("keyboardWanted"), "hover does not capture keyboard focus")
        QTest.mouseMove(self.window, QPoint(self.window.width()//2, 65))
        QTest.qWait(500)
        self.assertNotEqual(self.window.property("mode"), "", "moving into the opened panel keeps it open")
        QTest.mouseMove(self.window, QPoint(20, 100))
        QTest.qWait(600)
        self.assertTrue(lip.isVisible())
        self.assertFalse(island.isVisible())
        self.assertEqual(self.window.property("mode"), "")
        QTest.mouseClick(self.window, Qt.LeftButton, Qt.NoModifier, QPoint(self.window.width()//2, 14))
        QTest.qWait(100)
        self.assertNotEqual(self.window.property("mode"), "")
        self.assertEqual(island.property("compactHeight"), 46)
        self.assertFalse(clock.isVisible() or date.isVisible())
        self.capture("normal-revealed-notch")

    def test_notch_keeps_compositor_pointer_inside_after_qt_hover_is_lost(self):
        self.window.setWidth(960)
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("notchMode", True)
        self.session.play(playing=False)
        QTest.mouseMove(self.window, QPoint(20, 100))
        output = self.window.property("outputName")
        self.layouts.covered = [output]
        self.layouts.coveredOutputsChanged.emit()
        self.window.setProperty("openedByPush", True)
        self.window.setProperty("mode", "overview")
        self.window.setProperty("peeking", True)
        QTest.qWait(100)
        screen_height = self.window.screen().geometry().height()
        # The native mask was still unfolding when the pointer jumped in;
        # the Qt HoverHandler has no current inside position yet.
        self.layouts.cursor_at("page:" + output, output, 0.5, 150 / screen_height)
        QTest.qWait(600)
        self.assertTrue(self.window.property("nearIsland"))
        self.assertEqual(self.window.property("mode"), "overview")
        # The coarse zone still says page but the actual position is outside.
        self.desktop.keyboard_requests.clear()
        self.layouts.cursor_at("page:" + output, output, 0.98, 150 / screen_height)
        QTest.qWait(650)
        self.assertFalse(self.window.property("nearIsland"))
        self.assertEqual(self.window.property("mode"), "")
        self.assertNotIn(True, self.desktop.keyboard_requests, "auto-dismiss must never take keyboard focus, even for one frame")

    def test_workspace_focus_loss_outside_exact_edge_dismisses_but_inside_dialog_keeps_page(self):
        self.window.setWidth(960)
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("notchMode", True)
        self.window.selectLayout("workspace")
        self.session.play(playing=False)
        output = self.window.property("outputName")
        self.layouts.covered = [output]
        self.layouts.coveredOutputsChanged.emit()
        self.window.setProperty("peeking", True)
        self.window.setProperty("mode", "dashboard")
        self.window.setProperty("openedByPush", False)
        self.window.requestActivate()
        QTest.qWait(150)
        self.assertTrue(self.window.isActive())
        # Use the actual host's reported input geometry. Avoid walking
        # every dashboard delegate through PySide solely to find the edge.
        self.assertTrue(self.desktop.surfaces)
        left = min(row["x"] for row in self.desktop.surfaces)
        screen_height = self.window.screen().geometry().height()
        self.assertGreater(left, 2)
        # Losing focus to a dialog while the cursor is still inside the
        # island must keep the current page and its navigation state.
        self.layouts.cursor_at("page:" + output, output, (left + 20) / self.window.width(), 150 / screen_height)
        component = QQmlComponent(self.engine)
        component.setData(b"import QtQuick; Window { width: 150; height: 100 }", QUrl())
        other = component.create()
        self.assertIsNotNone(other, component.errorString())
        try:
            other.show()
            other.requestActivate()
            QTest.qWait(250)
            self.assertFalse(self.window.isActive())
            self.assertEqual(self.window.property("mode"), "dashboard")
            self.window.requestActivate()
            QTest.qWait(120)
            self.assertTrue(self.window.isActive())
            # Outside the layout's real left edge, still in the hover
            # tolerance used during unfolding. An external click must close.
            self.layouts.cursor_at("other", output, max(0, left - 4) / self.window.width(), 150 / screen_height)
            self.assertTrue(self.window.property("nearIsland"))
            other.requestActivate()
            QTest.qWait(650)
            self.assertFalse(self.window.isActive())
            self.assertEqual(self.window.property("mode"), "")
        finally:
            other.close()
            self.window.requestActivate()

    def test_hidden_clock_narrow_and_disabled_lip(self):
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("notchMode", True)
        self.session.play(playing=False)
        self.window.setWidth(360)
        self.window.setProperty("language", "tr")
        self.window.setProperty("custom", '{"clock12":true,"clockSeconds":true,"textSize":120,"lipWidth":60}')
        QTest.mouseMove(self.window, QPoint(20, 100))
        self.layouts.covered = [self.window.property("outputName")]
        self.layouts.coveredOutputsChanged.emit()
        self.window.setProperty("clock", QDateTime.fromString("2026-12-28T19:32:05", Qt.DateFormat.ISODate))
        QTest.qWait(45)
        lip = self.find_item("notchLip")
        clock = self.find_item("notchLipTime")
        date = self.find_item("notchLipDate")
        self.assertTrue(clock.isVisible() and date.isVisible())
        self.assertGreaterEqual(clock.mapToItem(lip, QPointF()).x(), 0)
        self.assertLessEqual(date.mapToItem(lip, QPointF(date.width(), 0)).x(), lip.width())
        self.assertIn("28 Ara", date.property("text"))
        self.capture("hidden-clock-narrow")
        self.window.customize("lip", False)
        QTest.qWait(100)
        self.assertFalse(lip.isVisible() or clock.isVisible() or date.isVisible())
        self.assertEqual(len(self.desktop.surfaces), 1)
        self.assertEqual(self.desktop.surfaces[0]["height"], 2)
        QTest.mouseMove(self.window, QPoint(self.window.width()//2, 14))
        QTest.qWait(200)
        self.assertFalse(self.find_item("activityIsland").isVisible())
        QTest.mouseMove(self.window, QPoint(self.window.width()//2, 1))
        QTest.qWait(200)
        self.assertTrue(self.find_item("activityIsland").isVisible())

    def test_fullscreen_keeps_thin_lip_and_urgent_overlay_does_not_show_clock(self):
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("notchMode", True)
        QTest.mouseMove(self.window, QPoint(20, 100))
        self.layouts.covered = [self.window.property("outputName")]
        self.layouts.coveredOutputsChanged.emit()
        self.layouts.fullscreen = [self.window.property("outputName")]
        self.layouts.fullscreenOutputsChanged.emit()
        QTest.qWait(100)
        lip = self.find_item("notchLip")
        self.assertTrue(lip.isVisible())
        self.assertEqual(lip.height(), 7)
        self.assertFalse(self.find_item("notchLipTime").isVisible())
        self.window.flash("heat", "Urgent fixture", -1, "#ffad9d", 1500, {"target":"system", "urgent":True})
        QTest.qWait(100)
        self.assertTrue(self.window.property("overlaid"))
        self.assertFalse(lip.isVisible())
        self.assertEqual(self.desktop.surfaces[0]["x"], -20)
        self.assertTrue(self.desktop.surfaces[0]["inputOnly"])

    def test_visible_notch_keeps_previous_header_geometry(self):
        self.window.setProperty("reducedMotion", True)
        self.window.setWidth(960)
        island = self.find_item("activityIsland")
        clock = self.find_item("notchLipTime")
        self.session.play(title="Sample track", duration=180000, position=15000, playing=True)
        self.window.setProperty("flashed", None)
        QTest.qWait(100)
        self.assertEqual(island.property("compactHeight"), 43)
        self.assertFalse(clock.isVisible())
        now = QDateTime.currentMSecsSinceEpoch()
        self.tokens.current = [{"source":"Codex", "active":True, "phase":"tools", "started":now-5000, "updated":now}]
        self.tokens.activityChanged.emit()
        QTest.qWait(100)
        self.assertEqual(island.property("compactHeight"), 40)
        self.window.setProperty("mode", "overview")
        QTest.qWait(100)
        self.assertEqual(island.property("compactHeight"), 46)
        self.assertFalse(clock.isVisible())

    def test_activity_island_expands_and_opens_the_relevant_panel(self):
        import time
        now = int(time.time() * 1000)
        self.window.setWidth(952)
        island = self.find_item("activityIsland")
        idle_width = island.width()
        self.tokens.current = [{"source": "Codex", "project": "fixture", "phase": "tools", "tools": 2,
                                "active": True, "started": now - 20000, "updated": now, "planTotal": 4, "planDone": 2}]
        self.tokens.activityChanged.emit()
        QTest.qWait(250)
        self.assertGreater(island.width(), idle_width + 60)
        self.assertEqual(self.find_item("islandState").property("text"), "Araç adımı")
        self.assertEqual(self.find_item("islandProgress").property("value"), 0.5)
        self.assertEqual(self.find_item("tokenWidgetReading").property("text"), "127")
        self.click("islandFocusButton")
        self.assertEqual(self.window.property("mode"), "focus")
        QTest.qWait(450)
        self.assertEqual(self.find_item("focusReading").property("text"), "00:00")
        self.click("timerToggle")
        self.assertGreater(self.window.property("watchStarted"), 0)
        self.window.setProperty("mode", "")
        QTest.qWait(1150)
        self.click("islandFocusButton")
        QTest.qWait(450)
        self.click("timerToggle")
        self.assertGreaterEqual(self.window.property("watchElapsed"), 1000)
        self.assertFalse(self.window.property("timerRunning"))
        self.click("timerReset")
        self.assertEqual(self.window.property("watchElapsed"), 0)
        self.click("countdownMode")
        self.assertEqual(self.find_item("focusReading").property("text"), "25:00")
        self.window.setProperty("mode", "")
        QTest.qWait(400)
        self.window.setProperty("sessionHistory", True)
        self.click("activityButton")
        self.assertEqual(self.window.property("mode"), "sessions")
        self.assertFalse(self.window.property("sessionHistory"), "the header of a session leads to it, not to the history")
        QTest.qWait(260)
        self.click("sessionsUsageButton")
        self.assertEqual(self.window.property("mode"), "tokens")
        self.assertIn("2/4 plan adımı", self.find_item("promptStatusLabel").property("text"))
        self.tokens.current = [dict(self.tokens.current[0], phase="finished", active=False)]
        self.tokens.activityChanged.emit()
        self.assertEqual(self.find_item("islandState").property("text"), "Tamamlandı")
        self.assertIn("Tamamlandı", self.find_item("promptStatusLabel").property("text"))
        self.tokens.current = [dict(self.tokens.current[0], updated=now - 15000)]
        self.tokens.activityChanged.emit()
        self.window.setProperty("mode", "")
        QTest.qWait(400)
        self.assertEqual(island.width(), idle_width)

    def test_claude_icon_follows_usage_and_active_prompt(self):
        import time
        self.window.setWidth(952)
        self.tokens.local_rows = [{"name": "Anthropic", "source": "Claude Code", "input": 40, "output": 9}]
        self.tokens.activityChanged.emit()
        QTest.qWait(100)
        self.assertEqual(self.find_item("usageProviderIcon").property("name"), "claude")
        self.assertEqual(self.find_item("tokenWidgetReading").property("text"), "49")
        now = int(time.time() * 1000)
        self.tokens.current = [{"source": "Claude Code", "active": True, "phase": "writing",
                                "started": now - 10000, "updated": now}]
        self.tokens.activityChanged.emit()
        QTest.qWait(260)
        self.assertEqual(self.find_item("promptProviderIcon").property("name"), "claude")
        self.assertEqual(self.find_item("islandState").property("text"), "Yanıt yazılıyor")

    def test_expanded_island_keeps_narrow_panel_regions_disjoint(self):
        import time
        now = int(time.time() * 1000)
        self.window.setWidth(460)
        self.tokens.current = [{"source": "Claude Code", "phase": "writing",
                                "active": True, "started": now - 5000, "updated": now}]
        self.tokens.activityChanged.emit()
        QTest.qWait(250)
        left, island, right = self.desktop.surfaces[:3]
        self.assertLess(left["x"] + left["width"], island["x"])
        self.assertLess(island["x"] + island["width"], right["x"])

    def test_gemini_provider_and_model_are_visible(self):
        import time
        self.window.setWidth(952)
        now = int(time.time() * 1000)
        self.tokens.local_rows = [{"name": "Google Gemini", "source": "Gemini CLI", "input": 100, "output": 25}]
        self.tokens.current = [{"source": "Gemini CLI", "model": "gemini-test", "active": True,
                                "phase": "tools", "started": now - 14000, "updated": now}]
        self.tokens.activityChanged.emit()
        QTest.qWait(260)
        self.assertEqual(self.find_item("usageProviderIcon").property("name"), "gemini")
        self.assertEqual(self.find_item("tokenWidgetReading").property("text"), "125")
        self.assertEqual(self.find_item("promptProviderIcon").property("name"), "gemini")
        self.assertEqual(self.find_item("islandState").property("text"), "Araç adımı")
        self.click("activityButton")
        self.assertEqual(self.window.property("mode"), "sessions")
        # The visible button still changes position during the popover transition.
        QTest.qWait(220)
        self.click("sessionsUsageButton")
        self.assertEqual(self.window.property("mode"), "tokens")
        self.assertEqual(self.find_item("promptSourceLabel").property("text"), "Gemini CLI · gemini-test")

    def test_sound_button_sends_mute_to_session(self):
        self.click("controlsButton")
        self.click("muteButton")
        self.assertEqual(self.session.mute_requests, 1)

    def test_metrics_update_and_open_details_without_taking_space_on_narrow_screens(self):
        self.window.setWidth(952)
        QTest.qWait(90)
        self.assertEqual(self.find_item("cpuReading").property("value"), 24)
        self.session.readings = dict(self.session.readings, cpu=39)
        self.session.metricsChanged.emit()
        self.assertEqual(self.find_item("cpuReading").property("value"), 39)
        self.click("batteryButton")
        self.assertEqual(self.window.property("mode"), "battery")
        self.assertEqual(self.find_item("batteryPercent").property("text"), "76%")

        self.window.setWidth(460)
        QTest.qWait(90)
        self.assertFalse(self.find_item("batteryButton").isVisible())
        self.assertFalse(self.find_item("resourcesButton").isVisible())
        self.window.setProperty("mode", "")
        QTest.qWait(300)
        self.click("controlsButton")
        QTest.qWait(200)
        self.click("metricsFromControls")
        self.assertEqual(self.window.property("mode"), "metrics")
        QTest.qWait(300)
        self.assertEqual(self.find_item("batteryDetail").property("value"), 76)

    def test_music_preferences_are_in_settings_not_player(self):
        class Sources(SessionBoundary):
            mediaSources = Property("QVariantList", lambda self: [{"id": "a", "label": "Alpha"}, {"id": "b", "label": "Beta"}], constant=True)
            selectedMediaSource = Property(str, lambda self: "", constant=True)
            @Slot(str, result=bool)
            def selectMediaSource(self, identifier):
                return True
        session = Sources()
        session.play(sourceId="a", title="Music", duration=180000, position=10000)
        self.engine.rootContext().setContextProperty("prizmaSession", session)
        self.window.setProperty("mode", "activity")
        QTest.qWait(420)
        player = self.find_item("mediaPlayerPane")
        self.assertIsNone(player.findChild(QObject, "mediaSourcePicker"))
        self.assertIsNone(player.findChild(QObject, "coverBackdropToggle"))
        sizes = self.window.property("paneSizes").toVariant()
        self.assertEqual(sizes["activity"][1], 188)
        self.window.openSettings(1)
        QTest.qWait(400)
        self.assertTrue(self.find_item("mediaSourcePicker").isVisible())
        self.assertTrue(self.find_item("coverBackdropSetting").isVisible())

    def test_media_source_picker_contrast_matches_cover_surface_and_theme(self):
        class Sources(SessionBoundary):
            mediaSources = Property("QVariantList", lambda self: [{"id": "a", "label": "Alpha"}, {"id": "b", "label": "Beta"}], constant=True)
            selectedMediaSource = Property(str, lambda self: "", constant=True)
            @Slot(str, result=bool)
            def selectMediaSource(self, identifier):
                return True

        def composite(top, bottom):
            share = top.alphaF()
            return QColor.fromRgbF(*(top_channel * share + bottom_channel * (1 - share)
                                    for top_channel, bottom_channel in zip(top.getRgbF()[:3], bottom.getRgbF()[:3])))

        def luminance(color):
            channels = [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in color.getRgbF()[:3]]
            return sum(x * factor for x, factor in zip(channels, (0.2126, 0.7152, 0.0722)))

        def contrast(ink, background):
            foreground = composite(ink, background)
            light, dark = sorted((luminance(foreground), luminance(background)), reverse=True)
            return (light + 0.05) / (dark + 0.05)

        session = Sources()
        session.play(sourceId="a", title="Cover source", duration=180000, position=10000)
        self.engine.rootContext().setContextProperty("prizmaSession", session)
        self.window.setProperty("reducedMotion", True)
        self.window.openSettings(1)
        QTest.qWait(180)
        picker = self.find_item("mediaSourcePicker")
        for theme, ground in (("inci", "#f2f1fb"), ("paper", "#f7f2e6"), ("hale", "#101215"), ("gece", "#100f22"), ("aurora", "#0b2026")):
            self.window.setProperty("custom", json.dumps({"theme": theme}))
            for cover in (True, False):
                self.window.setProperty("coverBackdrop", cover)
                QTest.qWait(80)
                surface = QColor(ground)
                fill = composite(picker.property("background").property("color"), surface)
                self.assertGreaterEqual(contrast(picker.property("contentItem").property("color"), fill), 4.5, (theme, cover, "closed"))
                popup = next(child for child in picker.findChildren(QObject) if child.metaObject().className().startswith("Popup_QMLTYPE_"))
                self.click("mediaSourcePicker")
                QTest.qWait(100)
                self.assertTrue(popup.property("visible"))
                fill = composite(picker.property("background").property("color"), surface)
                self.assertGreaterEqual(contrast(picker.property("contentItem").property("color"), fill), 4.5, (theme, cover, "open trigger"))
                popup_bg = composite(popup.property("background").property("color"), surface)
                def descendants(item):
                    for child in item.childItems():
                        yield child
                        yield from descendants(child)
                options = [item for item in descendants(popup.property("contentItem"))
                           if item.property("text") in ("Alpha", "Beta", picker.property("currentText")) and item.property("background") is not None]
                self.assertEqual(len(options), 3)
                self.assertTrue(any(option.property("highlighted") for option in options))
                for option in options:
                    bg = composite(option.property("background").property("color"), popup_bg)
                    self.assertGreaterEqual(contrast(option.property("contentItem").property("color"), bg), 4.5, (theme, cover, "popup"))
                if theme in ("inci", "aurora") and cover:
                    self.capture("media-settings-source-" + theme)
                QMetaObject.invokeMethod(popup, "close")
                QTest.qWait(50)

    def test_media_picker_explicit_source_lock_does_not_fall_back(self):
        class Sources(SessionBoundary):
            sourcesChanged = Signal()
            sources = [{"id": "a", "label": "Alpha", "playing": True}, {"id": "b", "label": "Beta", "playing": False}]
            selected = ""
            picks = []
            routed = []
            mediaSources = Property("QVariantList", lambda self: self.sources, notify=sourcesChanged)
            selectedMediaSource = Property(str, lambda self: self.selected, notify=sourcesChanged)

            def __init__(self):
                super().__init__()
                self.play(sourceId="a", trackPath="/a", duration=180000, position=10000, canSeek=True, title="Alpha track")

            @Slot(str, result=bool)
            def selectMediaSource(self, identifier):
                if identifier and identifier not in [row["id"] for row in self.sources]:
                    return False
                self.selected = identifier
                self.picks.append(identifier)
                if identifier == "b":
                    self.playing = {"available": True, "sourceId": "b", "trackPath": "/b", "duration": 0, "position": -1,
                                    "canSeek": False, "playing": False, "playable": True, "title": "Beta track"}
                else:
                    self.playing = {"available": True, "sourceId": "a", "trackPath": "/a", "playing": True,
                                    "pausable": True, "title": "Alpha track", "duration": 180000, "position": 10000, "canSeek": True}
                self.metricsChanged.emit()
                self.sourcesChanged.emit()
                return True

            @Slot(str, str)
            def mediaCommandFor(self, identifier, command):
                self.routed.append((identifier, command))

            @Slot(str, str, "qlonglong")
            def seekMediaFor(self, identifier, track, position):
                self.routed.append((identifier, track, position))
        session = Sources()
        self.engine.rootContext().setContextProperty("prizmaSession", session)
        self.window.openSettings(1)
        QTest.qWait(450)
        picker = self.find_item("mediaSourcePicker")
        self.assertTrue(picker.isVisible())
        self.assertEqual(picker.property("count"), 3)
        QMetaObject.invokeMethod(picker, "activated", Q_ARG(int, 2))
        QTest.qWait(150)
        self.assertEqual(session.picks, ["b"])
        self.window.setProperty("mode", "activity")
        QTest.qWait(400)
        self.assertEqual(self.find_item("mediaTitle").property("text"), "Beta track")
        self.assertFalse(self.find_item("mediaSeek").isVisible(), "unknown timeline stays unavailable")
        self.click("mediaToggle")
        self.assertEqual(session.routed, [("b", "PlayPause")])
        self.assertEqual(session.media_requests, [], "no legacy route for a selected exact source")
        session.sources = [session.sources[0]]
        session.playing = {}
        session.metricsChanged.emit()
        session.sourcesChanged.emit()
        QTest.qWait(120)
        self.assertFalse(self.find_item("mediaToggle").isVisible(), "no other player silently becomes actionable")
        self.window.openSettings(1)
        QTest.qWait(400)
        picker = self.find_item("mediaSourcePicker")
        self.assertTrue(picker.isVisible(), "disconnected lock retains source picker in settings")
        self.assertEqual(picker.property("currentIndex"), -1)
        QMetaObject.invokeMethod(picker, "activated", Q_ARG(int, 0))
        QTest.qWait(150)
        self.assertEqual(session.picks, ["b", ""])
        self.window.setProperty("mode", "activity")
        QTest.qWait(400)
        self.assertEqual(self.find_item("mediaTitle").property("text"), "Alpha track")
        self.click("mediaToggle")
        self.assertEqual(session.routed[-1], ("a", "PlayPause"))
        # A source/track change during a drag must not seek the new source.
        seek = self.find_item("mediaSeek")
        point = seek.mapToScene(QPointF(seek.width() * .6, seek.height() / 2)).toPoint()
        QTest.mousePress(self.window, Qt.LeftButton, Qt.NoModifier, point)
        self.assertTrue(seek.property("pressed"))
        session.play(sourceId="b", trackPath="/b", title="New source", duration=180000, position=15000, canSeek=True)
        QTest.qWait(70)
        QTest.mouseRelease(self.window, Qt.LeftButton, Qt.NoModifier, point)
        QTest.qWait(80)
        self.assertEqual(session.routed[-1], ("a", "PlayPause"))
        self.click("mediaSeek")
        self.assertEqual(session.routed[-1][:2], ("b", "/b"))

    def test_media_seek_cancels_changed_timeline_and_presentation_drag(self):
        class ExactSession(SessionBoundary):
            routed = []
            @Slot(str,str,"qlonglong")
            def seekMediaFor(self,source,track,position):
                self.routed.append((source,track,position))
        session, privacy = self.keep = (ExactSession(),ScreenPrivacyBoundary())
        session.play(sourceId="fixture-source",trackPath="/fixture/track",title="Fixture track",
                     duration=180000,position=10000,canSeek=True)
        self.engine.rootContext().setContextProperty("prizmaSession",session)
        self.engine.rootContext().setContextProperty("notchTools",privacy)
        self.window.setProperty("reducedMotion",True)
        self.window.setProperty("mode","activity")
        QTest.qWait(200)
        def press(name="mediaSeek"):
            seek=next(child for child in self.window.findChildren(QObject,name) if child.isVisible())
            self.assertTrue(seek.isEnabled(),name)
            point=seek.mapToScene(QPointF(seek.width()*.65,seek.height()/2)).toPoint()
            QTest.mousePress(self.window,Qt.LeftButton,Qt.NoModifier,point)
            self.assertTrue(seek.property("pressed"))
            QTest.mouseMove(self.window,point+QPoint(10,0))
            return point+QPoint(10,0)
        def release(point):
            QTest.mouseRelease(self.window,Qt.LeftButton,Qt.NoModifier,point)
            QTest.qWait(130)
        point=press()
        session.play(duration=360000) # Same track, but the ruler changed while held.
        QTest.qWait(55)
        release(point)
        self.assertEqual(session.routed,[],"stale timeline gesture must not seek after duration correction")
        point=press()
        session.play(duration=240000)
        QTest.qWait(25)
        session.play(duration=360000)
        QTest.qWait(25)
        release(point)
        self.assertEqual(session.routed,[],"restoring the old duration must not revive a stale gesture")
        point=press()
        session.play(sourceId="other-source",trackPath="/other/track")
        QTest.qWait(25)
        session.play(sourceId="fixture-source",trackPath="/fixture/track")
        QTest.qWait(25)
        release(point)
        self.assertEqual(session.routed,[],"source roundtrip must not revive a stale gesture")
        point=press()
        session.play(available=False,canSeek=False)
        QTest.qWait(25)
        session.play(available=True,canSeek=True)
        QTest.qWait(25)
        release(point)
        self.assertEqual(session.routed,[],"disconnected/reconnected slider must not commit an old press")
        # An ordinary position refresh has the same ruler and must not abort.
        point=press()
        session.play(position=12000)
        QTest.qWait(55)
        release(point)
        self.assertEqual(len(session.routed),1)
        self.assertEqual(session.routed[-1][:2],("fixture-source","/fixture/track"))
        point=press()
        privacy.presenting=True
        privacy.changed.emit()
        QTest.qWait(55)
        release(point)
        self.assertEqual(len(session.routed),1,"closing media during presentation must cancel the gesture")
        privacy.presenting=False
        privacy.changed.emit()
        self.window.setProperty("mode","activity")
        QTest.qWait(160)
        self.click("mediaSeek")
        self.assertEqual(len(session.routed),2)
        self.window.setProperty("mode","dashboard")
        QTest.qWait(180)
        point=press("dashboardSeek")
        session.play(duration=240000)
        QTest.qWait(55)
        release(point)
        self.assertEqual(len(session.routed),2,"normalized dashboard ruler also rejects a changed scale")
        point=press("dashboardSeek")
        release(point)
        self.assertEqual(len(session.routed),3)
        self.assertGreater(session.routed[-1][2],0)
        self.assertLessEqual(session.routed[-1][2],240000)
        self.assertEqual(session.media_requests,[])

    def test_media_cover_player_has_readable_light_and_cover_modes(self):
        self.wear_design("inci")
        self.session.play(duration=245000, position=97000, canSeek=True, previous=True, next=True,
                          title="A long track title that deserves space", artist="An artist", playing=True)
        self.window.setProperty("coverBackdrop", False)
        self.window.setProperty("mode", "activity")
        QTest.qWait(550)
        title = self.find_item("mediaTitle")
        self.assertEqual(title.property("color"), QColor("#19182b"))
        self.assertGreater(title.width(), 190)
        self.assertEqual(self.find_item("mediaElapsed").property("text"), "1:37")
        self.assertEqual(self.find_item("mediaDuration").property("text"), "-2:28")
        self.window.setProperty("flashed", None)
        QTest.qWait(300)
        self.capture("media-cover-light")
        self.window.openSettings(1)
        QTest.qWait(400)
        self.click("coverBackdropSetting")
        self.window.setProperty("mode", "activity")
        QTest.qWait(400)
        title = self.find_item("mediaTitle")
        self.assertEqual(title.property("color"), QColor("#f5f5f7"))
        self.assertEqual(self.find_item("mediaSeekWave").property("ink"), QColor("#f5f5f7"))
        self.assertTrue(self.find_item("mediaCoverBackdrop").property("active"))
        self.assertEqual(self.find_item("activityIsland").property("headerInk"), QColor("#f5f5f7"))
        self.assertEqual(self.find_item("islandTabs").property("ink"), QColor("#f5f5f7"))
        self.assertEqual(self.find_item("notchGlyph-activity").property("ink"), QColor("#ffffff"))
        self.window.setProperty("flashed", None)
        QTest.mouseMove(self.window, self.find_item("mediaArt").mapToScene(QPointF(10, 10)).toPoint())
        QTest.qWait(350)
        self.capture("media-cover-tinted")
        self.click("mediaPrevious")
        self.click("mediaToggle")
        self.click("mediaNext")
        self.assertEqual(self.session.media_requests[-3:], ["Previous", "PlayPause", "Next"])
        self.click("mediaMute")
        self.assertEqual(self.session.mute_requests, 1)

    def test_media_transport_is_centered_in_player(self):
        self.session.play(title="Track", artist="Artist", duration=180000, position=3000,
                          playing=True, pausable=True, previous=True, next=True)
        self.window.setProperty("mode", "activity")
        QTest.qWait(450)
        player = self.find_item("mediaPlayerPane")
        toggle = self.find_item("mediaToggle")
        center = toggle.mapToItem(player, QPointF(toggle.width()/2, toggle.height()/2))
        self.assertAlmostEqual(center.x(), player.width()/2, delta=1.5)
        previous = self.find_item("mediaPrevious")
        following = self.find_item("mediaNext")
        self.assertAlmostEqual(center.x() - previous.mapToItem(player,QPointF(previous.width()/2,0)).x(),
                               following.mapToItem(player,QPointF(following.width()/2,0)).x() - center.x(), delta=1.5)
        self.capture("media-center")

    def test_media_layout_and_unknown_position_do_not_fabricate_progress(self):
        self.window.setWidth(312)
        self.window.setProperty("custom", '{"theme":"hale","pageSize":90,"textSize":120}')
        self.session.play(duration=200000, position=-1, canSeek=False, previous=True, next=True,
                          title="A much longer title than the island could show\nsecond line", artist="Artist")
        self.window.setProperty("mode", "activity")
        QTest.qWait(500)
        title = self.find_item("mediaTitle")
        art = self.find_item("mediaArt")
        row = self.find_item("mediaTransportRow")
        self.assertGreater(title.width(), 92)
        self.assertLessEqual(row.childrenRect().width(), row.width() + 1)
        self.assertLessEqual(art.width(), 72)
        volume = self.find_item("mediaVolumeRow")
        pane = self.find_item("mediaPlayerPane")
        self.assertLessEqual(volume.mapToItem(pane, QPointF(0, volume.height())).y(), pane.height() + 1)
        self.assertFalse(self.find_item("mediaElapsed").isVisible())
        self.assertFalse(self.find_item("mediaSeek").isVisible())
        self.assertEqual(self.find_item("mediaDuration").property("text"), "3:20")
        self.capture("media-cover-narrow")
        self.session.play(duration=0, position=62000)
        QTest.qWait(150)
        self.assertEqual(self.find_item("mediaElapsed").property("text"), "1:02")
        self.assertFalse(self.find_item("mediaDuration").isVisible())
        self.assertFalse(self.find_item("mediaSeek").isVisible())

    def test_media_play_pause_sends_command_to_active_player(self):
        self.window.setProperty("mode", "activity")
        QTest.qWait(300)
        QTest.qWait(180)
        self.click("mediaToggle")
        self.assertEqual(self.session.media_requests, ["PlayPause"])

    def test_focus_custom_minutes_validates_and_preserves_timer_controls(self):
        self.window.selectTime(25)
        self.window.setProperty("mode", "focus")
        QTest.qWait(500)
        reading = self.find_item("focusReading")
        custom = self.find_item("focusCustomMinutes")
        self.assertFalse(custom.isVisible(), "the compact countdown has no separate input row")
        self.assertEqual(reading.property("text"), "25:00")
        self.assertIsNone(self.window.findChild(QObject, "focusCustomApply"))
        self.capture("focus-inline-ready")
        self.click("focusReading")
        self.assertTrue(custom.isVisible())
        self.assertEqual(custom.property("text"), "25")
        self.capture("focus-inline-edit")
        for value in ("", "0", "181", "abc", "2.5"):
            custom.setProperty("text", value)
            self.assertFalse(custom.property("validMinutes"), value)
            self.assertEqual(self.window.property("timerMinutes"), 25)
        custom.setProperty("text", "")
        QTest.keyClick(self.window, Qt.Key_3)
        QTest.keyClick(self.window, Qt.Key_7)
        self.assertTrue(custom.property("validMinutes"))
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(120)
        self.assertFalse(custom.isVisible())
        self.assertEqual(self.window.property("timerMinutes"), 37)
        self.assertEqual(self.window.property("pausedSeconds"), 2220)
        self.assertFalse(self.window.property("timerRunning"))
        self.click("focusReading")
        custom.setProperty("text", "88")
        QTest.keyClick(self.window, Qt.Key_Escape)
        QTest.qWait(80)
        self.assertEqual(self.window.property("mode"), "focus")
        self.assertFalse(custom.isVisible())
        self.assertEqual(self.window.property("timerMinutes"), 37)
        self.click("focusReading")
        custom.setProperty("text", "90")
        self.click("focusProgress")
        self.assertFalse(custom.isVisible(), "click-away cancels the draft")
        self.assertEqual(self.window.property("timerMinutes"), 37)
        self.click("timerToggle")
        self.assertTrue(self.window.property("timerRunning"))
        self.assertFalse(reading.isEnabled())
        self.assertFalse(custom.isVisible())
        self.click("timerToggle")
        self.assertFalse(self.window.property("timerRunning"))
        self.click("timerReset")
        self.assertEqual(self.window.property("pausedSeconds"), 2220)
        self.click("focusPreset15")
        self.assertEqual(self.window.property("timerMinutes"), 15)
        self.assertEqual(self.window.property("pausedSeconds"), 900)
        reading.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Space)
        QTest.qWait(80)
        self.assertTrue(custom.isVisible(), "keyboard activates inline editor")
        custom.setProperty("text", "180")
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(80)
        self.assertEqual(self.window.property("timerMinutes"), 180)
        self.click("watchMode")
        self.assertFalse(custom.isVisible())
        self.assertFalse(reading.isEnabled())

    def test_timer_starts_and_cancel_stops_it(self):
        self.window.setProperty("mode", "focus")
        QTest.qWait(350)
        QTest.qWait(180)  # The lower controls are clipped until the island unfolds.
        self.click("timerToggle")
        self.assertTrue(self.window.property("timerRunning"))
        self.click("timerReset")
        self.assertFalse(self.window.property("timerRunning"))

    def test_timer_completion_beats_running_ai_and_hidden_track_click(self):
        now = QDateTime.currentMSecsSinceEpoch()
        notifications = NotificationsBoundary([
            {"source":"Codex", "session":"fixture", "project":"Fixture", "active":True,
             "phase":"tools", "started":now-2000, "updated":now}], [])
        self.engine.rootContext().setContextProperty("prizmaPromptNotifications", notifications)
        self.window.setProperty("mode", "")
        QTest.qWait(200)
        self.window.flash("disc", "Fixture song", -1, "", 6000, {"target":"music"})
        self.window.setProperty("timerDeadline", QDateTime.currentMSecsSinceEpoch()-100)
        QTest.qWait(700)
        island = self.find_item("activityIsland")
        self.assertTrue(island.property("timerAttention"))
        self.assertFalse(island.property("showsPrompt"))
        self.assertFalse(island.property("showsTrackCard"))
        self.assertEqual(self.find_item("islandIdleTitle").property("text"), "Süre doldu")
        self.click("activityButton")
        QTest.qWait(250)
        self.assertEqual(self.window.property("mode"), "focus")
        self.assertEqual(self.window.property("timerReviewDeadline"), 0)
        self.assertEqual(notifications.opened, [])
        self.click("timerReset")
        self.assertFalse(self.window.property("timerFinished"))

    def test_timer_review_waits_for_approval_and_urgent_feedback_but_expires(self):
        now = QDateTime.currentMSecsSinceEpoch()
        approval = NotificationsBoundary([
            {"source":"Claude Code", "session":"approval-fixture", "project":"Work", "active":True,
             "phase":"approval", "started":now-3000, "updated":now}], [])
        self.engine.rootContext().setContextProperty("prizmaPromptNotifications", approval)
        self.window.setProperty("mode", "")
        self.window.setProperty("timerDeadline", now-100)
        QTest.qWait(4700)  # Longer than the old four-second visible window.
        island = self.find_item("activityIsland")
        self.assertTrue(self.window.property("timerFinished"))
        self.assertFalse(island.property("timerAttention"))
        self.assertIn("Onay bekliyor", self.find_item("islandState").property("text"))
        self.assertGreater(self.window.property("timerReviewDeadline"), QDateTime.currentMSecsSinceEpoch())
        running = NotificationsBoundary([
            {"source":"Claude Code", "session":"running-fixture", "project":"Work", "active":True,
             "phase":"tools", "started":now-3000, "updated":now}], [])
        self.engine.rootContext().setContextProperty("prizmaPromptNotifications", running)
        QTest.qWait(200)
        self.assertTrue(island.property("timerAttention"))
        self.assertEqual(self.find_item("islandIdleTitle").property("text"), "Süre doldu")
        self.window.flash("heat", "Fixture warning", -1, "#ffad9d", 1500, {"target":"system", "urgent":True})
        QTest.qWait(200)
        self.assertFalse(island.property("timerAttention"))
        self.assertEqual(self.find_item("islandFlashText").property("text"), "Fixture warning")
        self.assertTrue(self.window.property("timerFinished"))
        self.window.setProperty("flashed", None)
        QTest.qWait(200)
        self.assertTrue(island.property("timerAttention"))
        self.window.setProperty("timerReviewDeadline", QDateTime.currentMSecsSinceEpoch()-100)
        QTest.qWait(600)
        self.assertFalse(self.window.property("timerFinished"))
        self.assertTrue(island.property("showsPrompt"))
        self.assertEqual(approval.opened, [])

    def test_focus_completion_returns_the_island_to_its_idle_state(self):
        self.window.setProperty("timerDeadline", QDateTime.currentMSecsSinceEpoch() - 100)
        QTest.qWait(600)
        self.assertEqual(self.window.property("activityTitle"), "Süre doldu")
        self.assertFalse(self.window.property("timerRunning"))
        self.window.setProperty("timerFinishedUntil", QDateTime.currentMSecsSinceEpoch() - 100)
        QTest.qWait(600)
        self.assertNotEqual(self.window.property("activityTitle"), "Süre doldu")
        self.assertEqual(self.window.property("timerText"), "25:00")

    def test_launcher_restart_requests_the_system_dialog(self):
        self.click("launchButton")
        self.click("restartComputer")
        self.assertEqual(self.desktop.restart_requests, 1)
        self.assertEqual(self.desktop.quit_count, 0)

    def test_panel_can_be_closed_from_the_rail(self):
        self.click("quitPanelButton")
        self.assertEqual(self.desktop.quit_count, 1)

    def test_calendar_month_summary_selects_without_opening_editor_and_commits_reviewed_reminder(self):
        class RemindersPlanner(PlannerBoundary):
            def __init__(self):
                super().__init__()
                self.reminders = []

            @Slot(float, str, result=bool)
            def addReminder(self, at, title):
                self.reminders.append((at, title))
                when = QDateTime.fromMSecsSinceEpoch(int(at))
                self.rows += [{"id": "reviewed", "title": title, "kind": "reminder",
                               "at": at, "date": when.toString("yyyy-MM-dd"),
                               "time": when.toString("HH:mm")}]
                self.eventsChanged.emit()
                return True

        planner = RemindersPlanner()
        today = QDateTime.currentDateTime().date()
        wanted = 8 if today.day() != 8 else 9
        date = today.addDays(wanted - today.day())
        planner.rows = [{"id": "present", "title": "Calendar fixture", "date": date.toString("yyyy-MM-dd"),
                         "time": "13:00", "sourceKind": "local"}]
        self.engine.rootContext().setContextProperty("prizmaPlanner", planner)
        self.window.setWidth(720)
        self.window.setProperty("mode", "calendar")
        QTest.qWait(350)
        pane = self.find_item("calendarPane")
        self.assertEqual(pane.property("selectedDay"), today.day())
        self.assertTrue(self.find_item("calendarMonthView").property("wide"))
        self.assertLess(self.find_item("calendarSelectedColumn").x(), self.find_item("calendarMonthGrid").x())
        self.click("calendarDay-" + str(wanted))
        self.assertEqual(pane.property("page"), "month")
        self.assertEqual(pane.property("selectedDay"), wanted)
        self.assertEqual(self.find_item("calendarSelectedNumber").property("text"), str(wanted))
        self.assertTrue(self.find_item("calendarDay-" + str(today.day())).property("today"))
        self.assertTrue(self.find_item("calendarDay-" + str(wanted)).property("selected"))
        self.assertTrue(self.find_item("calendarDot-" + str(wanted)).isVisible())
        self.assertEqual(self.find_item("calendarSummaryTitle0").property("text"), "Calendar fixture")
        self.click("calendarOpenSelectedDay")
        self.assertEqual(pane.property("page"), "day")
        self.assertEqual(self.find_item("calendarEntries").property("count"), 1)
        self.click("plannerMonth")

        quick = self.find_item("calendarQuickReminder")
        quick.setProperty("text", "not a time")
        quick.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(planner.reminders, [])
        self.assertFalse(self.find_item("calendarReminderConfirm").property("enabled"))
        quick.setProperty("text", "yarın 09:30 toplantı")
        QTest.qWait(80)
        self.assertTrue(self.find_item("calendarReminderConfirm").property("enabled"))
        self.assertIn("09:30", self.find_item("calendarReminderPreview").property("text"))
        self.assertEqual(planner.reminders, [], "Preview must never save")
        quick.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Return)
        QTest.qWait(100)
        self.assertEqual(len(planner.reminders), 1)
        self.assertEqual(planner.reminders[0][1], "toplantı")
        tomorrow = today.addDays(1)
        self.assertEqual(pane.property("selectedDate"), tomorrow.toString("yyyy-MM-dd"))
        self.assertEqual(quick.property("text"), "")
        self.assertTrue(self.find_item("calendarDot-" + str(tomorrow.day())).isVisible())
        self.capture("calendar-two-column")

        quick.setProperty("text", "yarın 10:00 private")
        self.engine.rootContext().setContextProperty("prizmaSafeMode", True)
        QTest.qWait(100)
        self.assertEqual(quick.property("text"), "")
        self.assertFalse(quick.isVisible())
        self.engine.rootContext().setContextProperty("prizmaSafeMode", False)
        QTest.qWait(100)
        self.assertEqual(quick.property("text"), "")
        self.assertEqual(len(planner.reminders), 1)
        self.window.setWidth(360)
        QTest.qWait(100)
        self.assertFalse(self.find_item("calendarMonthView").property("wide"))
        self.click("calendarDay-" + str(tomorrow.day()))
        self.assertEqual(pane.property("page"), "day")

    def test_calendar_refract_swaps_columns_but_not_the_week_order(self):
        if self.window.metaObject().indexOfProperty("layoutProfile") < 0:
            self.skipTest("Layout preset integration not present in this isolated checkout")
        previous = self.window.property("layoutProfile")
        try:
            self.window.setWidth(720)
            self.window.setProperty("layoutProfile", "refract")
            self.window.setProperty("mode", "calendar")
            QTest.qWait(350)
            view = self.find_item("calendarMonthView")
            self.assertTrue(view.property("wide"))
            self.assertTrue(view.property("reversed"))
            self.assertGreater(self.find_item("calendarSelectedColumn").x(), self.find_item("calendarMonthGrid").x())
            first = 8 - self.find_item("calendarPane").property("firstDay")
            self.assertLess(self.find_item("calendarDay-" + str(first)).x(),
                            self.find_item("calendarDay-" + str(first + 1)).x())
            self.window.setWidth(360)
            QTest.qWait(150)
            self.assertFalse(view.property("wide"))
            self.assertFalse(view.property("reversed"))
            self.window.setWidth(720)
            self.window.setProperty("layoutProfile", "default")
            QTest.qWait(150)
            self.assertTrue(view.property("wide"))
            self.assertFalse(view.property("reversed"))
            self.assertLess(self.find_item("calendarSelectedColumn").x(), self.find_item("calendarMonthGrid").x())
        finally:
            self.window.setProperty("layoutProfile", previous)

    def test_calendar_can_advance_to_the_next_month(self):
        self.click("calendarButton")
        original = self.window.property("calendarMonth")
        self.click("nextMonth")
        self.assertEqual(self.window.property("calendarMonth"), (original + 1) % 12)

    def test_palette_shortcut_leaves_ctrl_space_free_and_respects_game_mode(self):
        game = GameBoundary()
        self.engine.rootContext().setContextProperty("prizmaGame", game)
        self.window.setProperty("mode", "")
        self.window.requestActivate()
        QTest.qWait(150)
        QTest.keyClick(self.window, Qt.Key_Space, Qt.ControlModifier)
        QTest.qWait(100)
        self.assertEqual(self.window.property("mode"), "", "Ctrl+Space must be free")
        QTest.keyClick(self.window, Qt.Key_K, Qt.MetaModifier | Qt.ShiftModifier)
        QTest.qWait(100)
        self.assertEqual(self.window.property("mode"), "search")
        self.window.setProperty("mode", "")
        game.set_manual(True)
        QTest.qWait(100)
        QTest.keyClick(self.window, Qt.Key_K, Qt.MetaModifier | Qt.ShiftModifier)
        QTest.qWait(100)
        self.assertEqual(self.window.property("mode"), "", "game mode must suppress the local shortcut")

    def test_shortcut_report_shows_reported_duplicates_alternatives_unassigned_and_refresh(self):
        self.desktop.shortcut_report = [
            {"id":"command-palette","keys":"Ctrl+Space","sequences":["Ctrl+Space","Meta+K"]},
            {"id":"clipboard-history","keys":"Meta+K","sequences":["Meta+K"]},
            {"id":"snip","keys":"","sequences":[]},
            {"id":"record","keys":"Ctrl+Space, Ctrl+R","sequences":["Ctrl+Space, Ctrl+R"]},
        ]
        self.window.setProperty("settingsSection", 8)
        self.window.setProperty("mode", "appearance")
        QTest.qWait(400)
        palette = self.find_item("shortcutRow-command-palette")
        self.assertEqual(palette.property("reportState"), "duplicate")
        self.assertIn("Meta+K", palette.property("hint"))
        self.assertIn("Ctrl+", palette.property("hint"))
        self.assertEqual(self.find_item("shortcutRow-clipboard-history").property("reportState"), "duplicate")
        self.assertEqual(self.find_item("shortcutRow-snip").property("reportState"), "unassigned")
        self.assertEqual(self.find_item("shortcutRow-record").property("reportState"), "assigned")
        self.assertEqual(self.find_item("shortcutRow-notes").property("reportState"), "unavailable")
        self.assertEqual(self.desktop.settings_opened, [])
        self.capture("shortcut-reports")
        self.desktop.shortcut_report = [
            {"id":"command-palette","keys":"Ctrl+Space","sequences":["Ctrl+Space"]},
            {"id":"clipboard-history","keys":"","sequences":[]}
        ]
        before = self.desktop.shortcut_reads
        refresh = self.find_item("shortcutRefresh")
        refresh.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Space)
        QTest.qWait(50)
        self.assertGreater(self.desktop.shortcut_reads, before)
        self.assertEqual(palette.property("reportState"), "assigned")
        self.assertEqual(self.find_item("shortcutRow-clipboard-history").property("reportState"), "unassigned")
        self.assertEqual(self.find_item("shortcutRow-snip").property("reportState"), "unavailable")
        self.assertEqual(self.desktop.settings_opened, [])
        self.click("shortcutSettings")
        self.assertEqual(self.desktop.settings_opened, ["shortcuts"])

    def test_appearance_choice_is_saved(self):
        self.click("appearanceButton")
        self.click("appearanceChoice1")
        self.assertEqual(self.desktop.saved_profile, 1)
        self.assertEqual(self.window.property("activeProfile"), 1)

    def test_widget_can_be_dragged_to_the_other_side_and_saved_by_monitor(self):
        self.window.setWidth(952)
        self.click("appearanceButton")
        self.click("settingsSection1")
        self.click("settingsPage-widgets")
        tile = self.find_item("widgetTile-battery")
        target = self.find_item("widgetTile-resources")
        start = tile.mapToScene(QPointF(tile.width() / 2, tile.height() / 2)).toPoint()
        end = target.mapToScene(QPointF(target.width() / 2, 2)).toPoint()
        QTest.mousePress(self.window, Qt.LeftButton, Qt.NoModifier, start)
        QTest.mouseMove(self.window, end, 90)
        QTest.mouseRelease(self.window, Qt.LeftButton, Qt.NoModifier, end)
        QTest.qWait(100)
        self.assertEqual(self.desktop.widget_arrangements[""]["left"], ["battery", "resources"])
        self.assertEqual(self.window.property("widgetLayout").toVariant()["left"], ["battery", "resources"])
        self.assertTrue(self.find_item("widgetTile-battery").hasActiveFocus())
        screen = self.find_item("widgetOutputChoice")
        screen.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Down)
        QTest.qWait(120)
        self.assertEqual(screen.property("currentText"), "DP-2")
        other_tile = self.find_item("widgetTile-calendar")
        other_tile.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Left)
        self.assertEqual(self.desktop.widget_arrangements["DP-2"]["left"], ["resources", "calendar"])
        self.assertEqual(self.desktop.widget_arrangements[""]["left"], ["battery", "resources"])

    def test_widget_arrangement_keyboard_preserves_focus_on_moved_widget(self):
        self.window.setWidth(952)
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("mode", "widgets")
        QTest.qWait(160)
        self.find_item("widgetTile-battery").forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Left)
        QTest.qWait(40)
        self.assertEqual(self.desktop.widget_arrangements[""]["left"], ["resources", "battery"])
        self.assertTrue(self.find_item("widgetTile-battery").hasActiveFocus())
        self.assertEqual(self.find_item("widgetTile-battery").property("index"), 1, "the rendered model must reflect the saved arrangement")
        QTest.keyClick(self.window, Qt.Key_Up)
        QTest.qWait(40)
        self.assertEqual(self.desktop.widget_arrangements[""]["left"], ["battery", "resources"])
        self.assertTrue(self.find_item("widgetTile-battery").hasActiveFocus())
        QTest.keyClick(self.window, Qt.Key_Right)
        QTest.qWait(40)
        self.assertEqual(self.desktop.widget_arrangements[""]["right"], ["tokens", "calendar", "battery"])
        self.assertTrue(self.find_item("widgetTile-battery").hasActiveFocus())
        QTest.keyClick(self.window, Qt.Key_Down)
        self.assertTrue(self.find_item("widgetTile-battery").hasActiveFocus(), "boundary movement must preserve focus")
        self.capture("widget-arrangement-keyboard-focus")
        QTest.keyClick(self.window, Qt.Key_Tab)
        self.assertFalse(self.find_item("widgetTile-battery").hasActiveFocus(), "Tab must remain available")

    def test_widget_arrangement_is_independent_for_each_active_profile_mode(self):
        self.window.setWidth(952)
        self.layouts.set_mode("dev", "Kodla")
        self.window.setProperty("mode", "widgets")
        QTest.qWait(180)
        self.find_item("widgetTile-battery").forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Left)
        self.assertEqual(self.desktop.widget_arrangements["mode/dev/"]["left"], ["resources", "battery"])
        self.assertEqual(self.window.property("widgetLayout").toVariant()["left"], ["resources", "battery"])
        self.layouts.set_mode("debug", "Debug")
        QTest.qWait(150)
        self.find_item("widgetTile-calendar").forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Left)
        self.assertEqual(self.desktop.widget_arrangements["mode/debug/"]["left"], ["resources", "calendar"])
        self.assertEqual(self.window.property("widgetLayout").toVariant()["left"], ["resources", "calendar"])
        self.assertEqual(self.desktop.widget_arrangements["mode/dev/"]["left"], ["resources", "battery"])
        self.assertNotIn("", self.desktop.widget_arrangements)

    def test_appearance_sliders_apply_live_and_save_independent_values(self):
        self.click("appearanceButton")
        self.click("appearanceFine")
        before = self.desktop.surfaces[0]["radius"]
        for name, value in (("cornerRoundness", 51), ("glassTransparency", 8), ("shadowStrength", 66)):
            slider = self.find_item(name + "Slider")
            slider.forceActiveFocus()
            QTest.keyClick(self.window, Qt.Key_Right)
            QTest.qWait(40)
            self.assertEqual(self.desktop.glass_preferences[name], value)
        self.assertGreater(self.desktop.surfaces[0]["radius"], before)
        self.click("appearanceChoice1")
        self.assertEqual(self.desktop.glass_preferences, {
            "cornerRoundness": 51, "glassTransparency": 8, "shadowStrength": 66,
            "rimThickness": 36, "rimTransparency": 68, "rimColor": 0,
        })

    def test_workspace_rules_profile_is_explicit_and_never_applies_from_the_picker(self):
        self.window.setProperty("mode", "rules")
        QTest.qWait(160)
        toggle = self.find_item("monitorSuggestionToggle")
        if not toggle.property("checked"):
            self.click("monitorSuggestionToggle")
        picker = self.find_item("monitorSuggestionProfile")
        self.assertTrue(picker.isEnabled())
        self.assertEqual(picker.property("count"), 2)
        picker.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Down)
        QTest.keyClick(self.window, Qt.Key_Return)
        self.assertEqual(self.window.property("monitorSuggestionProfile"), "saved-work")
        self.assertEqual(self.layouts.restored, [])
        self.window.setProperty("monitorSuggestionProfile", "")

    def test_context_rules_debounce_conflict_review_dedupe_and_privacy(self):
        keys = ("suggestContextBattery", "suggestContextFocus", "suggestContextGame", "suggestContextLate", "focusQuietEnabled")
        original = {key: self.window.property(key) for key in keys}
        def proposal():
            value = self.window.property("contextProposal")
            return value.toVariant() if isinstance(value, QJSValue) else value
        def battery(level, state):
            self.session.readings = {**self.session.readings, "battery":level, "charging":state == "charging", "batteryState":state}
            self.session.metricsChanged.emit()
        class PrivateTools(QObject):
            changed = Signal()
            private = False
            presented = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: self.presented, notify=changed)
        try:
            for key in keys: self.window.setProperty(key, False)
            self.window.setProperty("mode", "appearance")
            QTest.qWait(300)
            self.click("contextRulesShortcut")
            self.assertEqual(self.window.property("mode"), "rules")
            self.click("contextBatteryToggle")
            self.assertTrue(self.window.property("suggestContextBattery"))
            battery(18,"unknown")
            QTest.qWait(1350)
            self.assertFalse(proposal(), "unknown battery never triggers low-battery advice")
            battery(18,"discharging")
            QTest.qWait(350)
            self.assertFalse(proposal(), "unstable readings are debounced")
            battery(35,"discharging")
            QTest.qWait(1350)
            self.assertFalse(proposal(), "transient low reading is ignored")
            self.window.setProperty("suggestContextFocus", True)
            self.window.setProperty("timerDeadline", QDateTime.currentMSecsSinceEpoch()+120000)
            QTest.qWait(1350)
            self.assertEqual(proposal()["rule"], "focus-quiet")
            battery(18,"discharging")
            QTest.qWait(1350)
            self.assertEqual(proposal()["rule"], "low-battery", "highest-priority condition alone is visible")
            self.capture("context-suggestion")
            self.assertEqual(self.layouts.restored, [])
            self.assertFalse(self.window.property("focusQuietEnabled"))
            self.click("contextSuggestionReview")
            self.assertEqual(self.window.property("mode"), "battery")
            QTest.qWait(150)
            self.assertFalse(proposal())
            battery(24,"discharging")
            QTest.qWait(1350)
            self.assertFalse(proposal(), "reviewed battery episode stays suppressed through hysteresis")
            battery(28,"discharging")
            QTest.qWait(1350)
            battery(19,"discharging")
            QTest.qWait(1350)
            self.assertEqual(proposal()["rule"], "low-battery", "confirmed recovery rearms")
            self.keep = PrivateTools()
            self.engine.rootContext().setContextProperty("notchTools", self.keep)
            self.keep.private = True
            self.keep.changed.emit()
            QTest.qWait(90)
            self.assertFalse(proposal(), "private session clears recommendation immediately")
            self.keep.private = False
            self.keep.changed.emit()
            QTest.qWait(1350)
            self.assertFalse(proposal(), "private interruption cannot reissue same episode")
            battery(32,"charging")
            QTest.qWait(1350)
            battery(15,"discharging")
            QTest.qWait(1350)
            self.assertEqual(proposal()["rule"],"low-battery")
            self.keep.presented = True
            self.keep.changed.emit()
            QTest.qWait(90)
            self.assertFalse(proposal(), "presentation suppresses immediately")
            self.keep.presented = False
            self.keep.changed.emit()
            battery(32,"charging")
            QTest.qWait(1350)
            battery(15,"discharging")
            QTest.qWait(1350)
            self.assertEqual(proposal()["rule"],"low-battery")
            self.engine.rootContext().setContextProperty("prizmaSafeMode", True)
            QTest.qWait(90)
            self.assertTrue(self.window.property("safeMode"))
            self.assertFalse(proposal(), "safe mode suppresses immediately")
            self.engine.rootContext().setContextProperty("prizmaSafeMode", False)
            self.assertEqual(self.layouts.restored, [])
            self.assertEqual(self.desktop.launched, [])
            self.assertFalse(self.window.property("focusQuietEnabled"), "review never toggles focus")
        finally:
            if getattr(self,"keep",None):
                self.keep.private = False
                self.keep.presented = False
                self.keep.changed.emit()
            self.window.setProperty("timerDeadline",0)
            for key,value in original.items(): self.window.setProperty(key,value)

    def test_late_theme_context_review_requires_current_condition_and_preserves_undo(self):
        keys = ("suggestContextBattery", "suggestContextFocus", "suggestContextGame", "suggestContextLate")
        original = {key: self.window.property(key) for key in keys}
        # The production clock normally updates every 500 ms. Freeze only this
        # synthetic fixture's existing timer so the hour is deterministic.
        tick = self.window.findChild(QObject, "panelClockTimer")
        self.assertIsNotNone(tick)
        tick.setProperty("running", False)
        class PrivateTools(QObject):
            changed = Signal()
            private = False
            presented = False
            clipboardPrivate = Property(bool, lambda self: self.private, notify=changed)
            presentationMode = Property(bool, lambda self: self.presented, notify=changed)
        def value(key):
            result = self.window.property(key)
            return result.toVariant() if isinstance(result, QJSValue) else result
        def hour(number):
            self.window.setProperty("clock", QDateTime.fromString(f"2026-12-27T{number:02d}:00:00", Qt.ISODate))
        def review():
            self.window.setProperty("mode", "rules")
            QTest.qWait(350)
            self.assertEqual(value("contextProposal")["rule"], "late-light")
            self.click("contextSuggestionReview")
            QTest.qWait(350)
            self.assertEqual(self.window.property("mode"), "appearanceIntent")
            self.assertTrue(self.find_item("intentCandidate-sade").isVisible())
            self.assertTrue(self.find_item("appearanceIntentApply").isEnabled())
        def rearm():
            hour(12)
            QTest.qWait(1300)
            hour(23)
            QTest.qWait(1300)
        try:
            for key in keys: self.window.setProperty(key, False)
            self.desktop.glass_preferences.update(glowStrength=60, blurBehind=1, widgetSpacing=8)
            self.window.setProperty("glassPreferences", dict(self.desktop.glass_preferences))
            self.window.customize("theme", "inci")
            self.window.customize("dockGap", 9)
            before = json.loads(self.window.property("custom"))
            glass = value("glassPreferences")
            preset = self.window.property("activeProfile")
            icons = self.window.property("tabIconStyle")
            self.window.setProperty("suggestContextLate", True)
            rearm()
            review()
            self.assertEqual(json.loads(self.window.property("custom")), before, "review must not mutate appearance")
            self.assertEqual(self.desktop.saved_profile, -1)
            self.capture("late-theme-context-review")
            self.click("appearanceIntentCancel")
            self.assertEqual(json.loads(self.window.property("custom")), before)
            QTest.qWait(1300)
            self.assertFalse(value("contextProposal"), "cancelled episode must not re-offer")
            rearm()
            review()
            hour(12)
            QTest.qWait(100)
            self.assertFalse(self.find_item("appearanceIntentApply").isEnabled())
            self.assertTrue(value("appearanceIntentPlan")["contextInvalidated"])
            hour(23)
            QTest.qWait(100)
            self.assertFalse(self.window.confirmAppearanceIntent(), "expired review never revives")
            self.click("appearanceIntentCancel")
            rearm()
            review()
            self.keep = PrivateTools()
            self.engine.rootContext().setContextProperty("notchTools", self.keep)
            self.keep.private = True
            self.keep.changed.emit()
            QTest.qWait(100)
            self.assertFalse(self.find_item("appearanceIntentApply").isEnabled())
            self.keep.private = False
            self.keep.changed.emit()
            QTest.qWait(100)
            self.assertFalse(self.window.confirmAppearanceIntent(), "privacy interruption permanently invalidates the draft")
            self.click("appearanceIntentCancel")
            rearm()
            review()
            self.window.setProperty("suggestContextLate", False)
            QTest.qWait(100)
            self.assertFalse(self.find_item("appearanceIntentApply").isEnabled())
            self.window.setProperty("suggestContextLate", True)
            QTest.qWait(100)
            self.assertFalse(self.window.confirmAppearanceIntent(), "re-enabling an opt-in cannot revive the stale draft")
            self.click("appearanceIntentCancel")
            rearm()
            review()
            self.click("appearanceIntentApply")
            self.assertEqual(json.loads(self.window.property("custom"))["theme"], "sade")
            self.assertEqual(json.loads(self.window.property("custom"))["dockGap"], 9)
            self.assertTrue(self.find_item("appearanceIntentUndo").isEnabled(), "dark theme naturally clears condition; undo remains valid")
            self.click("appearanceIntentUndo")
            self.assertEqual(json.loads(self.window.property("custom")), before)
            self.assertEqual(value("glassPreferences"), glass)
            self.assertEqual(self.window.property("activeProfile"), preset)
            self.assertEqual(self.window.property("tabIconStyle"), icons)
            self.assertEqual(self.desktop.launched, [])
            self.assertEqual(self.layouts.restored, [])
        finally:
            for key, setting in original.items(): self.window.setProperty(key, setting)
            if getattr(self, "keep", None):
                self.keep.private = False
                self.keep.changed.emit()
            tick.setProperty("running", True)

    def test_known_game_context_review_only_changes_local_effects_and_rejects_stale_episode(self):
        keys = ("suggestContextBattery", "suggestContextFocus", "suggestContextGame", "suggestContextLate", "gameLightEffects", "lowEffects")
        original = {key: self.window.property(key) for key in keys}
        class KnownGame(QObject):
            activeChanged = Signal()
            automaticChanged = Signal()
            ended = Signal("qlonglong")
            on, hand, auto, started = False, False, True, 0
            active = Property(bool, lambda self: self.on, notify=activeChanged)
            manual = Property(bool, lambda self: self.hand, notify=activeChanged)
            automatic = Property(bool, lambda self: self.auto, notify=automaticChanged)
            since = Property("qlonglong", lambda self: self.started, notify=activeChanged)
            def detect(self, active, episode=0, manual=False):
                self.on, self.started, self.hand = active, episode, manual
                self.activeChanged.emit()
        game = KnownGame()
        self.engine.rootContext().setContextProperty("prizmaGame", game)
        def value(key):
            result = self.window.property(key)
            return result.toVariant() if isinstance(result, QJSValue) else result
        def rearm(episode):
            game.detect(False)
            QTest.qWait(1300)
            game.detect(True, episode)
            QTest.qWait(1300)
        def review(episode):
            self.window.setProperty("mode", "rules")
            QTest.qWait(250)
            self.assertEqual(value("contextProposal")["rule"], "known-game")
            self.click("contextSuggestionReview")
            QTest.qWait(250)
            self.assertEqual(self.window.property("mode"), "appearanceIntent")
            self.assertEqual(value("appearanceIntentPlan")["gameEpisode"], episode)
            self.assertTrue(self.find_item("intentGameEffectsBefore").isVisible())
            self.assertTrue(self.find_item("intentGameEffectsAfter").isVisible())
            self.assertTrue(self.find_item("appearanceIntentApply").isEnabled())
            self.assertFalse(self.window.property("gameLightEffects"))
        def stale():
            QTest.qWait(100)
            self.assertFalse(self.find_item("appearanceIntentApply").isEnabled())
            self.assertTrue(value("appearanceIntentPlan")["contextInvalidated"])
            self.assertFalse(self.window.confirmAppearanceIntent())
            self.assertFalse(self.window.property("gameLightEffects"))
        try:
            for key in keys: self.window.setProperty(key, False)
            before = self.window.property("custom")
            preset = self.window.property("activeProfile")
            glass = value("glassPreferences")
            game.detect(True, 100)
            QTest.qWait(1300)
            self.assertFalse(value("contextProposal"), "suggestion requires opt-in")
            self.window.setProperty("suggestContextGame", True)
            game.detect(True, 100, manual=True)
            QTest.qWait(1300)
            self.assertFalse(value("contextProposal"), "manual game mode is not a known detected game")
            game.detect(True, 0)
            QTest.qWait(1300)
            self.window.setProperty("mode", "rules")
            QTest.qWait(250)
            self.assertEqual(value("contextProposal")["rule"], "known-game")
            self.click("contextSuggestionReview")
            self.assertEqual(self.window.property("mode"), "appearance", "unidentified episode remains advice-only")
            self.assertFalse(self.window.property("gameLightEffects"))
            self.assertFalse(value("appearanceIntentPlan"))
            rearm(200)
            review(200)
            self.assertFalse(self.window.property("lightAppearance"))
            self.capture("known-game-context-review")
            self.click("appearanceIntentCancel")
            self.assertFalse(self.window.property("gameLightEffects"))
            rearm(300)
            review(300)
            game.detect(True, 301)  # current-game episode changes without going inactive
            stale()
            game.detect(True, 300)
            stale()
            self.click("appearanceIntentCancel")
            rearm(400)
            review(400)
            self.window.setProperty("lowEffects", True)
            stale()
            self.window.setProperty("lowEffects", False)
            stale()
            self.click("appearanceIntentCancel")
            rearm(500)
            review(500)
            self.window.setProperty("suggestContextGame", False)
            stale()
            self.window.setProperty("suggestContextGame", True)
            stale()
            self.click("appearanceIntentCancel")
            rearm(600)
            review(600)
            self.keep = ScreenPrivacyBoundary()
            self.engine.rootContext().setContextProperty("notchTools", self.keep)
            self.keep.private = True
            self.keep.changed.emit()
            stale()
            self.keep.private = False
            self.keep.changed.emit()
            stale()
            self.click("appearanceIntentCancel")
            rearm(700)
            review(700)
            self.click("appearanceIntentApply")
            self.assertTrue(self.window.property("gameLightEffects"))
            self.assertTrue(self.window.property("lightAppearance"))
            self.assertFalse(self.window.property("lowEffects"))
            self.assertEqual(self.window.property("custom"), before)
            self.assertEqual(self.window.property("activeProfile"), preset)
            self.assertEqual(value("glassPreferences"), glass)
            self.assertTrue(self.find_item("appearanceIntentUndo").isEnabled())
            game.detect(False)
            QTest.qWait(100)
            self.assertFalse(self.window.property("lightAppearance"), "effects are reduced only while a game is active")
            self.assertTrue(self.find_item("appearanceIntentUndo").isEnabled())
            self.click("appearanceIntentUndo")
            self.assertFalse(self.window.property("gameLightEffects"))
            self.assertEqual(self.window.property("custom"), before)
            self.assertEqual(self.desktop.saved_profile, -1)
            self.assertEqual(self.desktop.launched, [])
            self.assertEqual(self.layouts.restored, [])
        finally:
            game.detect(False)
            if getattr(self, "keep", None):
                self.keep.private = False
                self.keep.changed.emit()
            for key, setting in original.items(): self.window.setProperty(key, setting)

    def test_focus_quiet_context_review_only_changes_local_toggle_and_exact_active_session(self):
        keys = ("suggestContextBattery", "suggestContextFocus", "suggestContextGame", "suggestContextLate", "focusQuietEnabled",
                "focusApprovals", "focusCompletions", "focusBuildFailures", "focusObsStatus", "completionQuietHours", "completionPopups")
        original = {key: self.window.property(key) for key in keys}
        def value(key):
            result = self.window.property(key)
            return result.toVariant() if isinstance(result, QJSValue) else result
        def stop():
            self.window.setProperty("watchStarted", 0)
            self.window.setProperty("timerDeadline", 0)
        def session(kind):
            stop()
            QTest.qWait(1300)
            identity = QDateTime.currentMSecsSinceEpoch() + (120000 if kind == "countdown" else -1000)
            self.window.setProperty("timerDeadline" if kind == "countdown" else "watchStarted", identity)
            QTest.qWait(1300)
            return identity
        def review(kind, identity):
            self.window.setProperty("mode", "rules")
            QTest.qWait(250)
            self.assertEqual(value("contextProposal")["rule"], "focus-quiet")
            self.click("contextSuggestionReview")
            QTest.qWait(250)
            self.assertEqual(self.window.property("mode"), "appearanceIntent")
            plan = value("appearanceIntentPlan")
            self.assertEqual(plan["sessionKind"], kind)
            self.assertEqual(plan["sessionId"], identity)
            self.assertFalse(plan["approvals"])
            self.assertTrue(self.find_item("intentFocusQuietBefore").isVisible())
            self.assertTrue(self.find_item("intentFocusQuietAfter").isVisible())
            self.assertTrue(self.find_item("appearanceIntentApply").isEnabled())
            self.assertFalse(self.window.property("focusQuietEnabled"))
        def stale():
            QTest.qWait(100)
            self.assertFalse(self.find_item("appearanceIntentApply").isEnabled())
            self.assertTrue(value("appearanceIntentPlan")["contextInvalidated"])
            self.assertFalse(self.window.confirmAppearanceIntent())
            self.assertFalse(self.window.property("focusQuietEnabled"))
        try:
            for key in keys[:5]: self.window.setProperty(key, False)
            hour = QDateTime.currentDateTime().time().hour()
            quietHours = f"{(hour-1)%24:02d}:00-{(hour+1)%24:02d}:59"
            policies = {"focusApprovals":False, "focusCompletions":True, "focusBuildFailures":False,
                        "focusObsStatus":True, "completionQuietHours":quietHours, "completionPopups":True}
            for key, setting in policies.items(): self.window.setProperty(key, setting)
            self.assertTrue(self.window.property("completionQuietNow"))
            identity = session("countdown")
            self.assertFalse(value("contextProposal"), "focus advice requires opt-in")
            self.window.setProperty("watchStarted", QDateTime.currentMSecsSinceEpoch()-500)
            self.window.setProperty("suggestContextFocus", True)
            QTest.qWait(1300)
            self.window.setProperty("mode", "rules")
            QTest.qWait(250)
            self.assertEqual(value("contextProposal")["rule"], "focus-quiet")
            self.click("contextSuggestionReview")
            self.assertEqual(self.window.property("mode"), "focus", "two simultaneous sessions stay advice-only")
            self.assertFalse(value("appearanceIntentPlan"))
            self.assertFalse(self.window.property("focusQuietEnabled"))
            identity = session("countdown")
            review("countdown", identity)
            self.capture("focus-quiet-context-review")
            self.click("appearanceIntentCancel")
            self.assertFalse(self.window.property("focusQuietEnabled"))
            identity = session("countdown")
            review("countdown", identity)
            self.window.setProperty("timerDeadline", identity+10000)
            stale()
            self.window.setProperty("timerDeadline", identity)
            stale()
            self.click("appearanceIntentCancel")
            identity = session("stopwatch")
            review("stopwatch", identity)
            self.window.setProperty("timerDeadline", QDateTime.currentMSecsSinceEpoch()+120000)
            stale()
            self.window.setProperty("timerDeadline", 0)
            stale()
            self.click("appearanceIntentCancel")
            identity = session("stopwatch")
            review("stopwatch", identity)
            self.window.setProperty("focusApprovals", True)
            stale()
            self.window.setProperty("focusApprovals", False)
            stale()
            self.click("appearanceIntentCancel")
            identity = session("countdown")
            review("countdown", identity)
            self.window.setProperty("suggestContextFocus", False)
            stale()
            self.window.setProperty("suggestContextFocus", True)
            stale()
            self.click("appearanceIntentCancel")
            identity = session("countdown")
            review("countdown", identity)
            self.keep = ScreenPrivacyBoundary()
            self.engine.rootContext().setContextProperty("notchTools", self.keep)
            self.keep.private = True
            self.keep.changed.emit()
            stale()
            self.keep.private = False
            self.keep.changed.emit()
            stale()
            self.click("appearanceIntentCancel")
            # Freeze only the existing clock timer to reproduce the narrow
            # case where actual expiry occurs before the next sampled tick.
            stop()
            QTest.qWait(1300)
            tick = self.window.findChild(QObject, "panelClockTimer")
            self.assertIsNotNone(tick)
            tick.setProperty("running", False)
            try:
                self.window.setProperty("clock", QDateTime.currentDateTime())
                deadline = QDateTime.currentMSecsSinceEpoch()+5500
                self.window.setProperty("timerDeadline", deadline)
                QTest.qWait(1300)
                review("countdown", deadline)
                QTest.qWait(max(0, deadline-QDateTime.currentMSecsSinceEpoch())+100)
                self.assertFalse(self.window.confirmAppearanceIntent(), "actual expiry invalidates a still-sampled countdown")
                stale()
                self.click("appearanceIntentCancel")
            finally:
                stop()
                tick.setProperty("running", True)
            identity = session("stopwatch")
            review("stopwatch", identity)
            self.click("appearanceIntentApply")
            self.assertTrue(self.window.property("focusQuietEnabled"))
            self.assertTrue(self.window.property("focusQuiet"))
            self.assertEqual(self.window.property("watchStarted"), identity)
            self.assertEqual(self.window.property("timerDeadline"), 0)
            for key, setting in policies.items(): self.assertEqual(self.window.property(key), setting)
            self.assertTrue(self.window.property("completionQuietNow"))
            self.assertTrue(self.find_item("appearanceIntentUndo").isEnabled())
            stop()
            QTest.qWait(100)
            self.assertFalse(self.window.property("focusQuiet"))
            self.assertTrue(self.find_item("appearanceIntentUndo").isEnabled())
            self.click("appearanceIntentUndo")
            self.assertFalse(self.window.property("focusQuietEnabled"))
            for key, setting in policies.items(): self.assertEqual(self.window.property(key), setting)
            self.assertEqual(self.desktop.launched, [])
            self.assertEqual(self.layouts.restored, [])
        finally:
            stop()
            if getattr(self, "keep", None):
                self.keep.private = False
                self.keep.changed.emit()
            for key, setting in original.items(): self.window.setProperty(key, setting)

    def test_imported_appearance_trial_never_saves_until_applied(self):
        self.window.setProperty("pendingAppearanceTrial", {"preset": 1, "shadowStrength": 22})
        self.window.setProperty("mode", "appearance")
        QTest.qWait(160)
        self.assertEqual(self.desktop.glass_preferences["shadowStrength"], 65)
        self.assertEqual(self.desktop.saved_profile, -1)
        self.click("appearanceTrialApply")
        self.assertEqual(self.desktop.glass_preferences["shadowStrength"], 22)
        self.assertEqual(self.desktop.saved_profile, 1)

    def test_appearance_trial_does_not_save_until_explicit_apply(self):
        self.click("appearanceButton")
        self.click("appearancePreviewButton")
        self.click("appearanceTrialPlain")
        self.assertEqual(self.desktop.glass_preferences["shadowStrength"], 65)
        self.click("appearanceTrialCancel")
        self.assertEqual(self.desktop.glass_preferences["shadowStrength"], 65)
        self.click("appearancePreviewButton")
        self.click("appearanceTrialPlain")
        self.click("appearanceTrialApply")
        self.assertEqual(self.desktop.glass_preferences["shadowStrength"], 0)

    def test_appearance_blur_preview_changes_only_the_trial_backdrop(self):
        self.assertFalse(self.window.property("blurEnabled"), "nothing shows through black glass")
        self.window.setGlassPreference("glassTransparency", 40)
        self.click("appearanceButton")
        self.click("appearancePreviewButton")
        current = self.find_item("appearanceBackdrop0")
        trial = self.find_item("appearanceBackdrop1")
        self.assertEqual(current.property("source"), trial.property("source"))
        blur = self.find_item("appearanceTrialBlur")
        blur.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Space)
        QTest.qWait(80)
        self.assertNotEqual(current.property("source"), trial.property("source"))
        self.assertTrue(self.window.property("blurEnabled"))
        self.assertNotIn("blurBehind", self.desktop.glass_preferences)
        self.click("appearanceTrialApply")
        self.assertFalse(self.window.property("blurEnabled"))
        self.assertEqual(self.desktop.glass_preferences["blurBehind"], 0)

    def test_appearance_preset_is_staged_and_can_be_discarded(self):
        self.click("appearanceButton")
        self.click("appearancePreviewButton")
        self.click("appearanceChoice1")
        self.assertEqual(self.desktop.saved_profile, -1)
        self.click("appearanceTrialCancel")
        self.assertEqual(self.desktop.saved_profile, -1)
        self.click("appearancePreviewButton")
        self.click("appearanceChoice1")
        self.click("appearanceTrialApply")
        self.assertEqual(self.desktop.saved_profile, 1)

    def test_panel_display_can_be_chosen_and_returned_to_automatic(self):
        self.desktop.set_outputs(["HDMI-A-1", "DP-1"])
        self.click("appearanceButton")
        self.click("settingsSection3")
        choice = self.find_item("panelOutputChoice")
        self.assertTrue(choice.isVisible())
        self.assertEqual(choice.property("displayText"), "Ana ekran (otomatik)")
        if path := os.environ.get("PRIZMA_UI_CAPTURE"):
            QTest.qWait(400)
            self.window.grabWindow().save(path)
        choice.forceActiveFocus()
        for key, output in ((Qt.Key_Down, "HDMI-A-1"), (Qt.Key_Down, "DP-1"), (Qt.Key_Up, "HDMI-A-1"), (Qt.Key_Up, "")):
            QTest.keyClick(self.window, key)
            self.assertEqual(self.desktop.panelOutputChoice, output)
        self.desktop.set_outputs(["HDMI-A-1"])
        self.assertFalse(choice.isVisible())

    def test_glass_rim_preferences_update_the_panel_and_persist(self):
        island = self.find_item("activityIsland")
        self.click("appearanceButton")
        self.click("appearanceFine")
        for name, value in (("rimThickness", 37), ("rimTransparency", 69)):
            slider = self.find_item(name + "Slider")
            slider.forceActiveFocus()
            QTest.keyClick(self.window, Qt.Key_Right)
            self.assertEqual(self.desktop.glass_preferences[name], value)
        self.click("rimColorChoice2")
        self.assertEqual(self.desktop.glass_preferences["rimColor"], 2)
        self.assertEqual(island.property("rimColor"), QColor("#b5d6ff"))
        self.assertAlmostEqual(island.property("rimOpacity"), 0.31)
        self.assertAlmostEqual(island.property("rimWidth"), 0.666)

    def test_selected_control_ink_follows_actual_fill_in_light_and_dark_themes(self):
        day = DayBoundary([])
        self.engine.rootContext().setContextProperty("prizmaDay", day)
        self.window.customize("dockPlace", "centre")
        for design, expected in (("inci", "#ffffff"), ("gece", "#141416")):
            self.wear_design(design)
            self.click("settingsSection2")
            segment = self.find_item("pick-dockPlace-centre")
            self.assertTrue(segment.property("current"))
            label = segment.property("contentItem")
            self.assertEqual(label.property("color"), QColor(expected), design + " segment")
            self.window.setProperty("mode", "day")
            QTest.qWait(400)
            switch = self.find_item("dayLogSwitch")
            self.assertTrue(switch.property("checked"))
            knob = switch.property("indicator").childItems()[0]
            self.assertEqual(knob.property("color"), QColor(expected), design + " switch")
            # A supplied control accent may differ from the global theme.
            switch.setProperty("accent", QColor("#233044"))
            QTest.qWait(180)
            self.assertEqual(knob.property("color"), QColor("#ffffff"), design + " custom switch")
            self.window.setProperty("mode", "search")
            QTest.qWait(400)
            account = self.find_item("launcherAccount")
            initial = next(child for child in account.property("background").childItems() if child.property("text") is not None)
            self.assertEqual(initial.property("color"), QColor(expected), design + " launcher")

    def test_motion_suppression_finishes_active_pane_entrance_immediately(self):
        game = GameBoundary()
        self.engine.rootContext().setContextProperty("prizmaGame", game)
        self.window.setProperty("custom", '{"theme":"klasik","pace":25,"motionPreset":"personal"}')
        self.window.setProperty("reducedMotion", False)
        self.window.setProperty("lowEffects", False)
        self.window.setProperty("gameLightEffects", False)
        for suppress, restore in (
                (lambda: self.window.setProperty("reducedMotion", True), lambda: self.window.setProperty("reducedMotion", False)),
                (lambda: self.window.setProperty("lowEffects", True), lambda: self.window.setProperty("lowEffects", False)),
                (lambda: game.set_manual(True), lambda: game.set_manual(False))):
            self.window.setProperty("mode", "controls")
            QTest.qWait(1200)
            self.window.setProperty("mode", "search")
            QTest.qWait(100)
            pane = self.find_item("commandQuery")
            while pane and "QQuickLoader" not in pane.metaObject().className():
                pane = pane.parentItem()
            self.assertIsNotNone(pane, "search must have a real pane Loader")
            self.assertLess(pane.opacity(), 0.99, "fixture must catch the active entrance")
            suppress()
            self.assertTrue(self.window.property("motionDisabled"))
            self.assertAlmostEqual(pane.opacity(), 1.0, places=5)
            self.window.setProperty("mode", "controls")
            QTest.qWait(80)
            self.assertAlmostEqual(pane.opacity(), 1.0, places=5)
            restore()
            self.assertFalse(self.window.property("motionDisabled"))

    def test_motion_suppression_settles_visible_snap_picker(self):
        self.window.setProperty("custom", '{"theme":"klasik","pace":25,"motionPreset":"personal"}')
        self.window.setProperty("reducedMotion", False)
        self.window.setProperty("lowEffects", False)
        component = QQmlComponent(self.engine)
        component.setData(b'import QtQuick\nimport "."\nSnapOverlay { snap: QtObject { property int zone: 0; property rect target: Qt.rect(0,0,500,400); property rect box: Qt.rect(0,20,200,100); property var zones: [] } }',
                          QUrl.fromLocalFile(str(Path(__file__).resolve().parents[1] / "ui/snap_motion_probe.qml")))
        overlay = component.create()
        self.assertIsNotNone(overlay, component.errorString())
        try:
            card = overlay.findChild(QObject, "snapCard")
            self.assertIsNotNone(card)
            overlay.show()
            QTest.qWait(100)
            self.assertLess(card.property("opacity"), 0.99)
            self.window.setProperty("reducedMotion", True)
            self.assertAlmostEqual(card.property("opacity"), 1.0, places=5)
            overlay.hide()
            overlay.show()
            self.assertAlmostEqual(card.property("opacity"), 1.0, places=5)
        finally:
            overlay.close()
            overlay.deleteLater()

    def test_motion_presets_preserve_custom_pace_and_reduced_motion(self):
        self.window.setProperty("custom", '{"theme":"inci","pace":120}')
        self.window.setProperty("mode", "appearance")
        QTest.qWait(400)
        # Inspect the actual duration function used by island, panel and dock.
        component = QQmlComponent(self.engine)
        component.setData(b'import QtQuick\nimport "."\nQtObject { property int duration: Look.time(300) }',
                          QUrl.fromLocalFile(str(Path(__file__).resolve().parents[1] / "ui/motion_probe.qml")))
        probe = component.create()
        self.assertIsNotNone(probe)
        self.assertEqual(probe.property("duration"), 250)
        self.click("motion-fast")
        self.assertEqual(probe.property("duration"), 200)
        self.assertFalse(self.find_item("custom-pace").isEnabled())
        self.assertEqual(json.loads(self.window.property("custom"))["pace"], 120)
        self.click("motion-slow")
        self.assertEqual(probe.property("duration"), 400)
        self.click("motion-normal")
        self.assertEqual(probe.property("duration"), 300)
        self.click("reduceMotionToggle")
        self.assertEqual(probe.property("duration"), 0)
        self.assertFalse(self.find_item("motion-fast").isEnabled())
        self.click("reduceMotionToggle")
        self.assertEqual(probe.property("duration"), 300)
        self.window.setProperty("lowEffects", True)
        self.assertEqual(probe.property("duration"), 0)
        self.window.setProperty("lowEffects", False)
        self.click("motion-personal")
        self.assertEqual(probe.property("duration"), 250)
        self.assertTrue(self.find_item("custom-pace").isEnabled())
        self.assertEqual(json.loads(self.window.property("custom"))["pace"], 120)
        self.window.customize("motionPreset", "invalid")
        self.assertEqual(probe.property("duration"), 250)
        self.capture("motion-presets")
        self.window.setProperty("custom", '{"theme":"gece","pace":120,"motionPreset":"fast"}')
        QTest.qWait(180)
        self.assertEqual(probe.property("duration"), 200)
        self.assertTrue(self.find_item("motion-fast").property("current"))
        self.capture("motion-fast-dark")
        probe.deleteLater()

    def test_workspace_switcher_carousel_is_opt_in_and_default_payload_is_stable(self):
        self.window.setProperty("layoutProfile", "default")
        QTest.qWait(80)
        before = self.window.property("switcherLook")
        self.assertNotIn("carousel", json.loads(before))
        self.window.setProperty("layoutProfile", "workspace")
        QTest.qWait(80)
        self.assertIs(json.loads(self.window.property("switcherLook"))["carousel"], True)
        self.window.setProperty("layoutProfile", "default")
        QTest.qWait(80)
        self.assertEqual(self.window.property("switcherLook"), before)

    def test_clone_reference_notch_primary_pages_are_compact_and_operable(self):
        class ReferenceSession(SessionBoundary):
            profileChanged = Signal()
            profile = "balanced"
            devices = Property("QVariantMap", lambda self: {"brightness": 70, "wifiReady": True, "wifiOn": True,
                "bluetoothReady": True, "bluetoothOn": False, "powerProfile": self.profile,
                "powerProfiles": ["power-saver", "balanced", "performance"]}, notify=profileChanged)
            @Slot(str)
            def setPowerProfile(self, profile):
                self.profile = profile
                self.profileChanged.emit()
        class ReferenceOverview(OverviewBoundary):
            weather = Property("QVariantMap", lambda self: {"temperature": 11, "condition": "Cloudy", "city": "Fixture", "high": 11, "low": 8}, constant=True)
        self.session = ReferenceSession()
        self.overview = ReferenceOverview()
        self.session.readings.update(gpu=25, cpuTemp=67, gpuTemp=62, rxBytesPerSecond=0, txBytesPerSecond=0)
        self.engine.rootContext().setContextProperty("prizmaSession", self.session)
        self.engine.rootContext().setContextProperty("prizmaOverview", self.overview)
        self.window.setWidth(1200)
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("custom", '{}')
        self.window.setProperty("language", "en")
        # The reference is neutral black. Use the existing explicit Klasik
        # theme, not a silent preference mutation by selecting the layout.
        self.window.setProperty("mode", "appearance")
        QTest.qWait(200)
        self.click("theme-klasik")
        glass = self.window.property("glassPreferences").toVariant()
        old_custom = self.window.property("custom")
        self.assertTrue(self.window.selectLayout("clone"))
        self.assertEqual(self.window.property("glassPreferences").toVariant(), glass)
        self.assertEqual(self.window.property("custom"), old_custom)
        self.assertEqual(glass["glowStrength"], 0)
        self.window.setProperty("mode", "overview")
        QTest.qWait(180)
        island = self.find_item("activityIsland")
        self.assertAlmostEqual(island.width(), 400, delta=2)
        self.assertAlmostEqual(island.height(), 192, delta=12)
        grid = self.find_item("overviewBuiltinGrid")
        cards = [self.find_item(name) for name in ("widgetDate", "widgetFocus", "widgetWeather", "widgetLoad")]
        self.assertTrue(grid.isVisible() and self.find_item("widgetBell").isVisible())
        self.assertAlmostEqual(grid.height(), 152, delta=3)
        self.assertAlmostEqual(cards[0].height(), 72, delta=2)
        self.assertEqual(cards[0].y(), cards[1].y())
        self.assertGreater(cards[2].y(), cards[0].y())
        self.assertGreater(cards[1].x(), cards[0].x())
        self.assertLessEqual(grid.mapToItem(island, QPointF(0,grid.height())).y(), island.height())
        self.capture("clone-overview-reference")
        self.click("widgetTimerToggle")
        self.assertTrue(self.window.property("timerRunning"))
        self.click("widgetTimerToggle")
        self.window.setProperty("mode", "controls")
        QTest.qWait(180)
        self.assertAlmostEqual(island.width(), 400, delta=2)
        self.assertAlmostEqual(island.height(), 204, delta=15)
        brightness = self.find_item("brightnessSlider")
        volume = self.find_item("volumeSlider")
        wifi = self.find_item("wifiToggle")
        bluetooth = self.find_item("bluetoothToggle")
        self.assertAlmostEqual(brightness.height(), 120, delta=4)
        self.assertAlmostEqual(volume.width(), 56, delta=4)
        self.assertLess(brightness.mapToItem(island, QPointF()).x(), volume.mapToItem(island, QPointF()).x())
        self.assertLess(volume.mapToItem(island, QPointF()).x(), wifi.mapToItem(island, QPointF()).x())
        self.assertAlmostEqual(wifi.height(), 56, delta=5)
        self.assertLess(wifi.mapToItem(island, QPointF()).x(), bluetooth.mapToItem(island, QPointF()).x())
        power = self.find_item("powerProfile-balanced")
        self.assertLessEqual(power.mapToItem(island, QPointF(0,power.height())).y(), island.height())
        self.capture("clone-controls-reference")
        self.click("powerProfile-performance")
        self.assertEqual(self.session.profile, "performance")
        self.click("openMixer")
        self.assertEqual(self.window.property("mode"), "mixer", "secondary controls must remain accessible by scrolling")
        self.session.play(title="Fixture music", artist="Fixture artist", duration=180000, position=7000, playing=True, previous=True, next=True, pausable=True)
        self.window.setProperty("flashed", None)
        self.window.setProperty("mode", "activity")
        QTest.qWait(150)
        self.assertAlmostEqual(island.width(), 400, delta=2)
        self.assertAlmostEqual(island.height(), 165, delta=12)
        player = self.find_item("mediaPlayerPane")
        art = self.find_item("mediaArt")
        title = self.find_item("mediaTitle")
        transport = self.find_item("mediaTransportRow")
        self.assertAlmostEqual(art.width(), 64, delta=2)
        self.assertGreater(transport.mapToItem(player, QPointF()).x(), title.mapToItem(player, QPointF()).x() + title.width() - 2)
        self.assertLess(transport.mapToItem(player, QPointF(0,transport.height()/2)).y(), art.height())
        self.assertGreater(self.find_item("mediaSeek").width(), player.width() * .90)
        self.capture("clone-media-reference")
        self.click("mediaToggle")
        self.assertEqual(self.session.media_requests[-1], "PlayPause")
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            self.window.setProperty("mode", "")
            dock.setProperty("availableWidth", 1540)
            dock.show()
            QTest.qWait(250)
            self.assertTrue(dock.property("readingsFirst"))
            self.assertTrue(dock.property("separateReadings"))
            self.assertEqual(dock.property("readingOrder").toVariant()[0], "memory")
            if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                dock.grabWindow().save(f"{folder}/clone-dock-reference.png")
        finally:
            dock.close()
            dock.deleteLater()

    def test_clone_reference_sites_grid_shows_three_cards_and_remains_interactive(self):
        class Library(QObject):
            sites = Property("QVariantList", lambda self: [
                {"name":"YT Music","url":"https://music.youtube.example/","detail":"music.youtube.example"},
                {"name":"YouTube","url":"https://youtube.example/","detail":"youtube.example"},
                {"name":"Spotify","url":"https://spotify.example/","detail":"spotify.example"}], constant=True)
            opened = -1
            @Slot(int, result=bool)
            def openSite(self, index):
                self.opened = index
                return True
        library = Library()
        self.engine.rootContext().setContextProperty("prizmaWorkspaceLibrary", library)
        self.window.setWidth(1200)
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("mode", "appearance")
        QTest.qWait(180)
        self.click("theme-klasik")
        self.assertTrue(self.window.selectLayout("clone"))
        self.window.setProperty("mode", "sites")
        QTest.qWait(180)
        grid = self.find_item("sitesGrid")
        cards = [self.find_item("site" + str(i)) for i in range(3)]
        self.assertAlmostEqual(grid.width()/grid.property("cellWidth"), 3, delta=.1)
        for card in cards:
            self.assertAlmostEqual(card.height(), 45, delta=1)
            self.assertAlmostEqual(card.y(), cards[0].y(), delta=1)
        self.assertGreater(self.find_item("siteAdd").y(), cards[0].height())
        self.capture("clone-sites-reference")
        self.click("site1")
        self.assertEqual(library.opened, 1)
        self.assertEqual(self.window.property("mode"), "")
        self.window.setProperty("mode", "sites")
        QTest.qWait(150)
        self.click("siteAdd")
        self.assertTrue(self.find_item("siteAddress").isVisible())

    def test_clone_reference_narrow_or_large_text_keeps_controls_accessible(self):
        self.window.setWidth(312)
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("custom", '{"textSize":120,"pageSize":90}')
        self.assertTrue(self.window.selectLayout("clone"))
        self.window.setProperty("mode", "overview")
        QTest.qWait(180)
        grid = self.find_item("overviewBuiltinGrid")
        self.assertTrue(grid.property("stackCards"))
        self.assertFalse(self.find_item("widgetBell").isVisible())
        self.assertTrue(self.find_item("overviewCompactBell").isVisible())
        self.assertAlmostEqual(self.find_item("widgetDate").width(), grid.width(), delta=1.5)
        self.assertGreater(self.find_item("widgetFocus").y(), self.find_item("widgetDate").height())
        self.assertTrue(self.find_item("compactTabOverflow").isVisible())
        self.capture("clone-narrow-overview")
        self.window.setProperty("mode", "controls")
        QTest.qWait(180)
        volume = self.find_item("volumeSlider")
        self.assertTrue(volume.property("horizontalBar"))
        self.assertGreater(volume.width(), 4 * volume.height())
        self.click("openMixer")
        self.assertEqual(self.window.property("mode"), "mixer")
        self.session.play(title="A very long synthetic media title that must elide instead of overlap", artist="Long synthetic artist name", duration=180000, position=7000, previous=True, next=True)
        self.window.setProperty("flashed", None)
        self.window.setProperty("mode", "activity")
        QTest.qWait(180)
        player = self.find_item("mediaPlayerPane")
        title = self.find_item("mediaTitle")
        self.assertTrue(title.property("truncated"))
        volume_row = self.find_item("mediaVolumeRow")
        self.assertLessEqual(volume_row.mapToItem(player, QPointF(0,volume_row.height())).y(), player.height() + 1)
        self.capture("clone-narrow-media")
        self.click("mediaToggle")
        self.assertEqual(self.session.media_requests[-1], "PlayPause")

    def test_clone_reference_notification_history_compact_search_and_grouping(self):
        now = QDateTime.currentMSecsSinceEpoch()
        class Feed(QObject):
            history = Property("QVariantList", lambda self: [
                {"desktop": True, "id": i, "at": now - i*1000, "source": source, "summary": summary, "body": "Synthetic notification", "actionable": False}
                for i,source,summary in [(1,"Fixture A","Latest"),(2,"Fixture B","Second"),(3,"Fixture C","Third"),(4,"Fixture A","Older")]], constant=True)
        feed = Feed()
        tools = ScreenPrivacyBoundary()
        self.engine.rootContext().setContextProperty("notchTools", tools)
        self.engine.rootContext().setContextProperty("prizmaDesktopFeed", feed)
        self.window.setProperty("custom", '{}')
        self.window.setWidth(1200)
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("mode", "appearance")
        QTest.qWait(180)
        self.click("theme-klasik")
        self.assertTrue(self.window.selectLayout("clone"))
        self.window.setProperty("clearedHistoryAt",0)
        self.window.setProperty("sessionHistory",True)
        self.window.setProperty("mode","sessions")
        QTest.qWait(180)
        island = self.find_item("activityIsland")
        self.assertTrue(island.property("expanded"))
        self.assertFalse(self.find_item("notificationCenterSurface").isVisible())
        self.assertAlmostEqual(island.width(),400,delta=2)
        self.assertAlmostEqual(island.height(),232,delta=10)
        self.assertFalse(self.find_item("notificationSearch").isVisible())
        self.assertEqual(self.find_item("notificationHistoryList").property("count"),3)
        self.capture("clone-notifications-reference")
        self.click("noticeGroup")
        self.assertEqual(self.find_item("notificationHistoryList").property("count"),2)
        self.click("noticeGroupBack")
        self.click("cloneNoticeFilters")
        self.assertTrue(self.find_item("notificationSearch").isVisible())
        self.find_item("notificationSearch").setProperty("text","Second")
        QTest.qWait(50)
        self.assertEqual(self.find_item("notificationHistoryList").property("count"),1)
        self.click("cloneNoticeFilters")
        self.assertFalse(self.find_item("notificationSearch").isVisible())
        self.assertEqual(self.find_item("notificationHistoryList").property("count"),1)
        self.click("sessionsTab")
        self.assertFalse(self.window.property("sessionHistory"))
        self.click("notificationHistoryTab")
        self.assertTrue(self.window.property("sessionHistory"))

    def test_clone_reference_clipboard_and_call_preserve_live_actions(self):
        class CallStudio(StudioBoundary):
            @Slot()
            def stopMeter(self): pass
            @Slot(bool)
            def muteAudio(self, input): self.muted.append(input)
            @Slot()
            def testSpeaker(self): self.levels.append("speaker")
        studio = CallStudio()
        studio.state = {"apps": ["Fixture call"], "inputMuted":False, "available":True,
                        "inputs":[{"name":"mic","label":"Fixture microphone"}], "input":"mic", "outputs":[{"name":"out","label":"Fixture speakers"}], "output":"out"}
        clips = ClipsBoundary()
        self.engine.rootContext().setContextProperty("prizmaClips", clips)
        self.engine.rootContext().setContextProperty("prizmaDeviceStudio",studio)
        self.window.setProperty("custom", '{}')
        self.window.setWidth(1200)
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("mode", "appearance")
        QTest.qWait(180)
        self.click("theme-klasik")
        self.assertTrue(self.window.selectLayout("clone"))
        self.window.setProperty("mode","clipboard")
        QTest.qWait(180)
        island = self.find_item("activityIsland")
        listing = self.find_item("clipboardList")
        self.assertAlmostEqual(island.width(),400,delta=2)
        self.assertAlmostEqual(listing.width()/self.find_item("clipboardRow0").width(),3.15,delta=.18)
        self.assertTrue(self.find_item("clipboardFilter").hasActiveFocus())
        self.capture("clone-clipboard-reference")
        self.find_item("clipboardFilter").setProperty("text","EXAMPLE")
        QTest.keyClick(self.window,Qt.Key_Return)
        self.assertIn((2,True),clips.calls)
        self.window.setProperty("flashed",None)
        self.window.setProperty("mode","call")
        QTest.qWait(180)
        self.assertAlmostEqual(island.width(),400,delta=2)
        self.assertAlmostEqual(island.height(),186,delta=2)
        camera = self.find_item("callCamera")
        self.assertLessEqual(camera.mapToItem(island,QPointF(0,camera.height())).y(),island.height()-4)
        self.assertAlmostEqual(self.find_item("callMute").width(),84,delta=2)
        self.capture("clone-call-reference")
        self.click("callTestOutput")
        self.assertEqual(studio.levels,["speaker"])
        self.click("callMute")
        self.assertEqual(studio.muted,[True])

    def test_clone_reference_empty_shelf_phone_and_record_deck_keep_real_routes(self):
        class Shelf(ScreenPrivacyBoundary):
            shelfChanged = Signal()
            clipboardPrivacyChanged = Signal()
            shelfEntries = Property("QVariantList", lambda self: [], constant=True)
            phoneAvailable = Property(bool, lambda self: False, constant=True)
            captureAvailable = Property(bool, lambda self: True, constant=True)
            captureBusy = Property(bool, lambda self: False, constant=True)
            clipboardEnabled = Property(bool, lambda self: False, constant=True)
            captures = []
            @Slot(bool)
            def captureScreenshot(self, snip): self.captures.append(snip)
        class Phone(StudioBoundary):
            phones = Property("QVariantList", lambda self: [], constant=True)
            phoneState = Property(str, lambda self: "", constant=True)
            status = Property(str, lambda self: "", constant=True)
            paired = 0
            @Slot()
            def refreshPhones(self): pass
            @Slot()
            def stopMeter(self): pass
            @Slot()
            def openPhoneSettings(self): self.paired += 1
        tools,studio = Shelf(),Phone()
        self.engine.rootContext().setContextProperty("notchTools",tools)
        self.engine.rootContext().setContextProperty("prizmaDeviceStudio",studio)
        self.window.setProperty("custom", '{}')
        self.window.setWidth(1200)
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("mode", "appearance")
        QTest.qWait(180)
        self.click("theme-klasik")
        self.assertTrue(self.window.selectLayout("clone"))
        self.window.setProperty("mode","tools")
        QTest.qWait(180)
        island = self.find_item("activityIsland")
        self.assertAlmostEqual(island.width(),400,delta=2)
        self.assertLess(island.height(),180)
        self.assertTrue(self.find_item("shelfFileAdd").isEnabled())
        self.capture("clone-shelf-reference")
        self.click("shelfSnippets")
        self.assertEqual(self.window.property("mode"),"clipboardSettings")
        self.window.setProperty("mode","phone")
        QTest.qWait(180)
        self.assertAlmostEqual(island.width(),400,delta=2)
        self.assertLess(island.height(),235)
        self.capture("clone-phone-reference")
        self.click("phonePair")
        self.assertEqual(studio.paired,1)
        self.window.setProperty("mode","record")
        QTest.qWait(180)
        self.assertAlmostEqual(island.width(),400,delta=2)
        self.assertLess(island.height(),180)
        shot = self.find_item("deckScreenshot")
        first = self.find_item("deckSlot0")
        last = self.find_item("deckSlot5")
        self.assertLess(shot.mapToItem(island,QPointF()).y(),first.mapToItem(island,QPointF()).y())
        self.assertLessEqual(last.mapToItem(island,QPointF(last.width(),last.height())).y(),island.height())
        self.capture("clone-record-reference")
        self.click("recordMicrophone")
        self.assertTrue(self.window.property("recordMicrophone"))
        self.click("recordMicrophone")
        self.click("deckScreenshot")
        self.assertEqual(tools.captures,[False])

    def test_layout_selection_changes_actual_dock_and_notch_geometry_independently_of_theme(self):
        self.window.setWidth(960)
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("custom", '{}')
        self.window.setProperty("dockStatus", True)
        component = QQmlComponent(self.engine, QUrl.fromLocalFile(str(Path(__file__).resolve().parents[1] / "ui/BottomDock.qml")))
        dock = component.createWithInitialProperties({"island": self.window})
        self.assertIsNotNone(dock, component.errorString())
        try:
            dock.setProperty("availableWidth", 1540)
            dock.show()
            # Showing the separate test dock can steal focus from the rail.
            # Let that transition finish and activate the rail before measuring
            # an expanded page; otherwise the intended outside-focus close
            # leaves an idle header as the first sample in a full suite.
            QTest.qWait(150)
            self.window.requestActivate()
            QTest.qWait(150)
            self.assertTrue(self.window.isActive(), "geometry fixture needs the rail's focus")
            observed = {}
            for profile in ("default", "compact", "workspace", "smooth", "refract", "clone"):
                self.assertTrue(self.window.selectLayout(profile))
                self.window.setProperty("mode", "controls")
                QTest.qWait(150)
                self.assertEqual(self.window.property("mode"), "controls", profile + " must be measured open")
                island = self.find_item("activityIsland")
                self.capture("layout-controls-" + profile)
                if folder := os.environ.get("PRIZMA_UI_CAPTURES"):
                    dock.grabWindow().save(f"{folder}/layout-dock-{profile}.png")
                observed[profile] = (dock.property("iconPixels"), dock.property("islandGap"),
                                     dock.property("separateReadings"), island.width(),
                                     self.window.property("controlsSmoothLayout"),
                                     self.window.property("paneSizes").toVariant()["search"])
            self.assertEqual(len(set(tuple(row[:5]) + (tuple(row[5]),) for row in observed.values())), 6)
            self.assertTrue(observed["smooth"][4], "Smooth layout must select the compact control geometry, even with the Klasik theme")
            self.assertFalse(observed["clone"][4])
            self.assertLess(observed["smooth"][3], observed["default"][3])
            self.assertGreater(observed["workspace"][5][0], observed["default"][5][0])
            self.assertTrue(observed["smooth"][2] and observed["refract"][2] and observed["clone"][2])
            self.window.setProperty("custom", '{"theme":"inci"}')
            self.window.selectLayout("clone")
            QTest.qWait(100)
            self.assertFalse(self.window.property("controlsSmoothLayout"))
            self.window.selectLayout("smooth")
            QTest.qWait(100)
            self.assertTrue(self.window.property("controlsSmoothLayout"))
        finally:
            dock.close()
            dock.deleteLater()

    def test_layout_presets_are_independent_of_theme_and_manual_preferences(self):
        self.window.setProperty("custom", '{"theme":"hale","dockGap":9,"dockIcon":31,"dockTop":true}')
        self.window.setProperty("language", "en")
        self.window.setProperty("mode", "appearance")
        QTest.qWait(300)
        compact = self.find_item("layout-compact")
        self.assertIn("Compact", self.accessible_text(compact))
        self.assertTrue(self.find_item("layout-default").property("chosen"))
        old = self.window.property("custom")
        per_output = self.window.property("dockOutputProfileStore")
        component = QQmlComponent(self.engine)
        component.setData(b'import QtQuick\nimport "."\nQtObject { property string layoutId: Look.layoutId; property string theme: Look.theme.id; property int gap: Look.get("dockGap"); property int icon: Look.get("dockIcon"); property int page: Look.get("pageSize"); property bool compactNav: Look.get("compactNavigation"); property bool dashboard: Look.get("homeDashboard"); property bool splitDock: Look.get("dockIslands"); property bool workspace: Look.workspaceLayout; property bool side: Look.refractLayout; property bool clone: Look.cloneLayout; property bool words: Look.wordNavigation; property bool segmented: Look.segmentedDockLayout }',
                          QUrl.fromLocalFile(str(Path(__file__).resolve().parents[1] / "ui/layout_probe.qml")))
        probe = component.create()
        self.assertIsNotNone(probe)
        self.assertEqual(probe.property("layoutId"), "default")
        compact.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Space)
        QTest.qWait(350)
        self.assertEqual(self.window.property("layoutProfile"), "compact")
        self.assertEqual(probe.property("theme"), "hale")
        self.assertEqual(probe.property("gap"), 9)
        self.assertEqual(probe.property("icon"), 31)
        self.assertEqual(probe.property("page"), 90)
        self.assertTrue(probe.property("compactNav"))
        self.assertFalse(probe.property("splitDock"))
        self.assertFalse(probe.property("dashboard"))
        self.assertEqual(self.window.property("custom"), old)
        self.assertEqual(self.window.property("dockOutputProfileStore"), per_output)
        self.capture("layout-picker-compact")
        self.click("theme-inci")
        QTest.qWait(350)
        self.assertEqual(probe.property("layoutId"), "compact")
        self.assertTrue(probe.property("compactNav"))
        self.assertFalse(probe.property("dashboard"), "explicit geometry wins over the theme's default")
        self.click("layout-workspace")
        QTest.qWait(350)
        self.assertEqual(probe.property("theme"), "inci")
        self.assertTrue(probe.property("workspace"))
        self.assertTrue(probe.property("dashboard"))
        self.assertFalse(probe.property("compactNav"))
        self.assertFalse(probe.property("splitDock"))
        self.assertEqual(probe.property("page"), 115)
        self.assertEqual(probe.property("gap"), 9)
        self.assertEqual(probe.property("icon"), 31)
        self.capture("layout-picker-workspace")
        self.click("layout-smooth")
        QTest.qWait(150)
        self.assertTrue(probe.property("splitDock"))
        self.assertTrue(probe.property("compactNav"))
        self.assertFalse(probe.property("workspace"))
        self.assertEqual(probe.property("page"), 100)
        self.click("layout-refract")
        QTest.qWait(150)
        self.assertTrue(probe.property("side"))
        self.assertTrue(probe.property("splitDock"))
        self.assertTrue(probe.property("dashboard"))
        self.click("layout-workspace")
        QTest.qWait(150)
        self.window.customize("dockGap", 5)
        self.window.customize("pageSize", 115)
        self.click("layout-compact")
        QTest.qWait(150)
        self.assertEqual(probe.property("gap"), 5, "explicit manual value stays explicit even if it matched the old layout")
        self.assertEqual(probe.property("page"), 115)
        self.assertFalse(self.window.selectLayout("../../other"))
        self.assertEqual(self.window.property("layoutProfile"), "compact")
        self.window.setProperty("layoutProfile", "unknown")
        self.assertEqual(probe.property("layoutId"), "default")
        self.assertEqual(self.window.property("layoutProfile"), "unknown", "corrupt saved ID is not silently rewritten")
        self.window.selectLayout("workspace")
        self.engine.rootContext().setContextProperty("prizmaSafeMode", True)
        QTest.qWait(120)
        self.assertEqual(probe.property("layoutId"), "default")
        self.assertEqual(probe.property("gap"), 2)
        self.assertFalse(self.window.selectLayout("compact"))
        self.assertEqual(self.window.property("layoutProfile"), "workspace")
        self.engine.rootContext().setContextProperty("prizmaSafeMode", False)
        QTest.qWait(120)
        self.assertTrue(probe.property("workspace"))
        self.assertEqual(self.window.property("dockOutputProfileStore"), per_output)
        self.assertTrue(self.window.resetLayoutOverrides())
        self.assertEqual(probe.property("gap"), 5)
        self.assertEqual(probe.property("icon"), 34)
        self.assertEqual(json.loads(self.window.property("custom")), {"theme":"inci","dockTop":True})
        self.assertEqual(self.window.property("dockOutputProfileStore"), per_output)
        self.click("theme-tayf")
        QTest.qWait(200)
        self.click("layout-clone")
        QTest.qWait(250)
        self.assertTrue(probe.property("clone"))
        self.assertFalse(probe.property("words"), "clone retains its full icon row with the word-tab theme")
        self.assertFalse(probe.property("compactNav"))
        self.assertFalse(probe.property("dashboard"))
        self.assertTrue(probe.property("splitDock"))
        self.assertTrue(probe.property("segmented"))
        self.assertEqual(probe.property("theme"), "tayf")
        self.assertFalse(self.window.property("controlsRingLevels"))
        self.assertFalse(self.window.property("controlsSmoothLayout"))
        self.capture("layout-picker-clone")
        self.click("layout-default")
        QTest.qWait(100)
        self.assertEqual(probe.property("layoutId"), "default")
        self.assertTrue(probe.property("words"))
        self.assertEqual(probe.property("gap"), 2)
        self.assertEqual(probe.property("page"), 100)
        probe.deleteLater()

    def test_theme_gallery_previews_render_actual_structural_variants(self):
        self.window.setProperty("custom", '{"theme":"hale"}')
        self.window.setProperty("mode", "appearance")
        QTest.qWait(350)
        hale = self.find_item("themePreview-hale")
        self.assertTrue(self.find_item("themePreview-hale-rings").isVisible())
        self.assertTrue(self.find_item("themePreview-monokrom-lines").isVisible())
        self.assertTrue(self.find_item("themePreview-aurora-rings").isVisible())
        self.assertTrue(self.find_item("themePreview-aurora-backdrop").isVisible())
        self.assertEqual(self.find_item("themePreview-paper-caption").property("color"), QColor("#141416"))
        self.assertTrue(self.find_item("themePreview-tayf-lines").isVisible())
        self.assertTrue(self.find_item("themePreview-kesme-cut").isVisible())
        self.assertTrue(self.find_item("themePreview-buzlu-backdrop").isVisible())
        self.assertTrue(self.find_item("themePreview-inci-backdrop").isVisible())
        self.assertFalse(self.find_item("themePreview-klasik-backdrop").isVisible())
        self.assertFalse(self.find_item("themePreview-klasik-rings").isVisible())
        self.assertEqual(self.find_item("themePreview-inci-caption").property("color"), QColor("#141416"))
        self.assertEqual(self.find_item("themePreview-hale-caption").property("color"), QColor("#ffffff"))
        self.assertGreater(hale.width(), 48)
        self.capture("structural-gallery-dark")
        # A preview is a read-only part of a native keyboard-operable button.
        pearl = self.find_item("theme-inci")
        pearl.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Space)
        QTest.qWait(350)
        self.assertTrue(pearl.property("chosen"))
        self.assertEqual(json.loads(self.window.property("custom"))["theme"], "inci")
        self.assertTrue(self.find_item("themePreview-hale-rings").isVisible())
        self.capture("structural-gallery-light")

    def test_pixel_theme_is_opt_in_and_preserves_unrelated_preferences(self):
        original = {"dockGap": 9, "family": "Sans Serif", "motionPreset": "slow"}
        self.window.setProperty("custom", json.dumps(original))
        self.window.setProperty("language", "en")
        self.window.setProperty("reducedMotion", True)
        self.window.setProperty("mode", "appearance")
        QTest.qWait(350)
        self.assertTrue(self.find_item("theme-klasik").property("chosen"))
        pixel = self.find_item("theme-piksel")
        self.assertFalse(pixel.property("chosen"))
        self.assertIn("Pixel", self.accessible_text(pixel))
        specimen = self.find_item("themePreview-piksel")
        self.assertEqual(specimen.property("miniatureRadius"), 1)
        self.assertEqual(specimen.property("color"), QColor("#111b1a"))
        self.assertFalse(self.find_item("themePreview-piksel-backdrop").isVisible())
        pixel.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Space)
        QTest.qWait(350)
        self.assertTrue(self.find_item("theme-piksel").property("chosen"))
        self.assertEqual(json.loads(self.window.property("custom")), {**original, "theme": "piksel"})
        self.assertTrue(self.window.property("reducedMotion"))
        self.capture("optional-pixel-theme")
        self.window.setProperty("mode", "controls")
        QTest.qWait(350)
        self.capture("optional-pixel-controls")
        self.window.setProperty("mode", "appearance")
        QTest.qWait(350)
        classic = self.find_item("theme-klasik")
        classic.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Space)
        QTest.qWait(350)
        self.assertTrue(self.find_item("theme-klasik").property("chosen"))
        self.assertEqual(json.loads(self.window.property("custom")), original)

    def test_liquid_glass_is_explicit_and_has_legible_static_material(self):
        original = {"dockGap":9,"family":"Sans Serif","motionPreset":"slow"}
        self.window.setProperty("custom",json.dumps(original))
        self.window.setProperty("language","en")
        self.window.setProperty("reducedMotion",False)
        self.window.setProperty("lowEffects",False)
        self.window.setProperty("gameLightEffects",True)
        self.window.setProperty("mode","appearance")
        QTest.qWait(350)
        tile=self.find_item("theme-liquid")
        self.assertFalse(tile.property("chosen"))
        self.assertIn("Liquid Glass",self.accessible_text(tile))
        self.assertTrue(self.find_item("themePreview-liquid-backdrop").isVisible())
        tile.forceActiveFocus()
        QTest.keyClick(self.window,Qt.Key_Space)
        QTest.qWait(350)
        self.assertTrue(tile.property("chosen"))
        self.assertEqual(json.loads(self.window.property("custom")), {**original,"theme":"liquid"})
        self.capture("liquid-gallery")
        self.window.setProperty("mode","controls")
        QTest.qWait(350)
        self.assertTrue(self.find_item("activityIsland").property("liquidMaterial"))
        self.capture("liquid-controls")

        # Exercise the same material renderer over two deterministic backgrounds.
        component=QQmlComponent(self.engine)
        component.setData(b'import QtQuick\nimport "."\nWindow { width: 420; height: 150; color: "#080b10"; Rectangle { x: 210; width: 210; height: 150; color: "#ffffff" } Repeater { model: 2; GlassSurface { required property int index; objectName: "lens"+index; x: 15+index*210; y: 20; width: 180; height: 110; radius: 26; deep: true; tint: Look.bright; material: ({simple:false,transparency:0.28,shadow:0,blurred:true}) } } }', QUrl.fromLocalFile(str(Path(__file__).resolve().parents[1]/"ui/liquid_probe.qml")))
        view=component.create()
        self.assertIsNotNone(view, component.errorString())
        try:
            view.show()
            QTest.qWait(200)
            image=view.grabWindow()
            self.assertFalse(image.isNull())
            dark=image.pixelColor(105,75); pale=image.pixelColor(315,75)
            self.assertGreater(pale.lightness(),dark.lightness()+15,"actual material lets background through")
            self.assertLess(pale.lightness(),120,"text contrast retained over white")
            self.assertGreater(image.pixelColor(105,30).lightness(),dark.lightness()+5,"top sheen has visible depth")
            if folder:=os.environ.get("PRIZMA_UI_CAPTURES"): image.save(f"{folder}/liquid-synthetic-backdrops.png")
            self.window.setProperty("reducedMotion",True)
            QTest.qWait(120)
            fallback=view.grabWindow()
            self.assertFalse(self.find_item("activityIsland").property("liquidMaterial"))
            self.assertEqual(fallback.pixelColor(105,75),fallback.pixelColor(315,75),"opaque fallback does not depend on background")
            if folder:=os.environ.get("PRIZMA_UI_CAPTURES"): fallback.save(f"{folder}/liquid-synthetic-fallback.png")
            self.window.setProperty("reducedMotion",False)
            self.window.setProperty("lowEffects",True)
            QTest.qWait(120)
            self.assertFalse(self.find_item("activityIsland").property("liquidMaterial"))
            self.window.setProperty("lowEffects",False)
            self.assertTrue(self.find_item("activityIsland").property("liquidMaterial"))
            game=GameBoundary()
            self.engine.rootContext().setContextProperty("prizmaGame",game)
            game.set_manual(True)
            QTest.qWait(100)
            self.assertFalse(self.find_item("activityIsland").property("liquidMaterial"))
            game.set_manual(False)
            QTest.qWait(100)
            self.assertTrue(self.find_item("activityIsland").property("liquidMaterial"))
            before=self.window.property("custom")
            self.engine.rootContext().setContextProperty("prizmaSafeMode",True)
            QTest.qWait(120)
            self.assertFalse(self.find_item("activityIsland").property("liquidMaterial"))
            self.assertEqual(self.window.property("custom"),before,"safe mode never rewrites selected theme")
            self.engine.rootContext().setContextProperty("prizmaSafeMode",False)
            QTest.qWait(120)
            self.assertTrue(self.find_item("activityIsland").property("liquidMaterial"))
        finally:
            view.close()
            view.deleteLater()
        self.window.setProperty("mode","appearance")
        QTest.qWait(350)
        classic=self.find_item("theme-klasik")
        classic.forceActiveFocus()
        QTest.keyClick(self.window,Qt.Key_Space)
        QTest.qWait(350)
        self.assertTrue(classic.property("chosen"))
        self.assertEqual(json.loads(self.window.property("custom")),original)

    def test_liquid_glass_dock_shape_and_compositor_fallback(self):
        self.window.setProperty("custom",json.dumps({"dockGap":6,"dockRadius":18,"dockIslands":False}))
        self.window.setProperty("reducedMotion",False)
        self.window.setProperty("lowEffects",False)
        dock_component=QQmlComponent(self.engine,QUrl.fromLocalFile(str(Path(__file__).resolve().parents[1]/"ui/BottomDock.qml")))
        dock=dock_component.createWithInitialProperties({"island":self.window})
        self.assertIsNotNone(dock,dock_component.errorString())
        dock.show()
        try:
            QTest.qWait(250)
            tray=dock.findChild(QObject,"dockTray")
            apps=dock.findChild(QObject,"dockAppsSurface")
            shape=lambda:(tray.width(),tray.height(),tray.y(),apps.width(),apps.property("radius"))
            original=shape()
            self.window.setProperty("mode","appearance")
            QTest.qWait(350)
            self.click("theme-liquid")
            QTest.qWait(250)
            self.assertEqual(shape(),original)
            lens=dock.findChild(QObject,"liquidDockMaterial")
            self.assertIsNotNone(lens)
            self.assertTrue(lens.property("liquidMaterial"))
            self.assertTrue(self.window.property("blurEnabled"))
            self.assertAlmostEqual(dock.property("solidity"),0.76,places=2)
            if folder:=os.environ.get("PRIZMA_UI_CAPTURES"): dock.grabWindow().save(f"{folder}/liquid-dock.png")
            self.desktop.fixture_blur_available=False
            self.window.setProperty("lowEffects",True)
            self.window.setProperty("lowEffects",False)
            QTest.qWait(150)
            self.assertFalse(self.window.property("blurEnabled"))
            self.assertEqual(dock.property("solidity"),1.0)
            self.window.setProperty("reducedMotion",True)
            self.assertFalse(lens.property("liquidMaterial"))
            self.assertEqual(shape(),original)
            self.click("theme-klasik")
            QTest.qWait(250)
            self.assertIsNone(dock.findChild(QObject,"liquidDockMaterial"))
            self.assertEqual(shape(),original)
        finally:
            dock.close()
            dock.deleteLater()

    def test_theme_gallery_uses_responsive_four_pixel_grid(self):
        self.window.setProperty("custom", '{"theme":"hale"}')
        self.window.setProperty("mode", "appearance")
        QTest.qWait(400)
        gallery = self.find_item("themeGallery")
        self.assertEqual(gallery.property("columnSpacing"), 8)
        self.assertEqual(gallery.property("rowSpacing"), 8)
        self.assertEqual(gallery.property("columns"), 4 if gallery.width() >= 400 else 3)
        self.capture("visual-gallery-dark")
        self.window.setProperty("custom", '{"theme":"inci","pageSize":90}')
        QTest.qWait(400)
        gallery = self.find_item("themeGallery")
        self.assertEqual(gallery.property("columns"), 4 if gallery.width() >= 400 else 3 if gallery.width() >= 264 else 2)
        chosen = self.find_item("theme-inci")
        self.assertTrue(chosen.property("chosen"))
        self.assertGreater(chosen.width(), 48)
        self.capture("visual-gallery-light")

    def test_wallpaper_accent_is_opt_in_live_and_manual_accent_wins(self):
        self.window.setProperty("custom", '{"theme":"hale"}')
        self.window.setProperty("mode", "appearance")
        QTest.qWait(350)
        self.assertEqual(self.window.property("accent"), QColor("#ffcf70"))
        self.click("custom-wallpaperAccent")
        self.assertTrue(json.loads(self.window.property("custom"))["wallpaperAccent"])
        self.assertEqual(self.window.property("accent"), QColor("#dfa785"))
        self.wallpaper.colors = dict(self.wallpaper.colors, themeAccent="#8acaff")
        self.wallpaper.changed.emit()
        QTest.qWait(90)
        self.assertEqual(self.window.property("accent"), QColor("#8acaff"))
        self.window.customize("accent", "#aa4422")
        self.wallpaper.colors = dict(self.wallpaper.colors, themeAccent="#83eed0")
        self.wallpaper.changed.emit()
        self.assertEqual(self.window.property("accent"), QColor("#aa4422"))
        self.window.customize("accent", "")
        self.assertEqual(self.window.property("accent"), QColor("#83eed0"))
        self.wallpaper.colors = {"accent": "#bbc6d9"}  # legacy default preset is not a known wallpaper
        self.wallpaper.changed.emit()
        self.assertEqual(self.window.property("accent"), QColor("#ffcf70"))
        self.assertTrue(self.find_item("custom-wallpaperAccent").isEnabled(), "can turn off unavailable source")
        self.click("custom-wallpaperAccent")
        self.assertFalse(json.loads(self.window.property("custom")).get("wallpaperAccent", False))
        self.assertEqual(self.window.property("accent"), QColor("#ffcf70"))

    def test_automatic_glass_uses_wallpaper_tones_without_overriding_a_preset(self):
        left = self.find_item("appsGlass")
        right = self.find_item("systemGlass")
        self.assertEqual(left.property("shade"), QColor("#433025"))
        self.assertEqual(right.property("shade"), QColor("#252d3d"))
        self.wallpaper.colors = dict(self.wallpaper.colors, left="#283c29")
        self.wallpaper.changed.emit()
        self.assertEqual(left.property("shade"), QColor("#283c29"))
        self.click("appearanceButton")
        self.click("appearanceChoice1")
        self.assertEqual(left.property("shade"), QColor("#2c2421"))

    def test_profile_save_uses_the_entered_name(self):
        self.click("profilesButton")
        self.click("profileName")
        for key in (Qt.Key_T, Qt.Key_E, Qt.Key_S, Qt.Key_T):
            QTest.keyClick(self.window, key)
        self.click("saveProfile")
        self.assertEqual(self.layouts.saved, ["test"])

    def test_profile_row_restores_the_saved_layout_in_one_click(self):
        self.click("profilesButton")
        self.click("applyProfile0")
        self.assertEqual(self.layouts.restored, ["saved-work"])

    def test_layout_script_is_accepted_by_qt_javascript(self):
        filename = Path(__file__).resolve().parents[1] / "src/kwin/window_layout.js"
        engine = QJSEngine()
        result = engine.evaluate(filename.read_text(), str(filename))
        self.assertFalse(result.isError(), result.toString())


if __name__ == "__main__":
    unittest.main()
