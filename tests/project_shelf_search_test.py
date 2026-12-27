"""Exercise project shelf search against two unrelated fixture projects."""
import unittest

from PySide6.QtCore import QObject, Property, Signal, Slot, QUrl
from shiboken6 import isValid

from panel_ui import PanelTest, QTest


class ShelfBoundary(QObject):
    shelfChanged = Signal()
    clipboardPrivacyChanged = Signal()

    def __init__(self):
        super().__init__()
        self.presenting = False
        self.reads = []
        self.adds = []

    presentationMode = Property(bool, lambda self: self.presenting, notify=clipboardPrivacyChanged)
    shelfEntries = Property("QVariantList", lambda self: [], constant=True)

    @Slot(str,"QVariantList",result=int)
    def addProjectShelfFiles(self,path,urls):
        self.adds.append((path,urls))
        return len(urls)
    @Slot("QVariantList",result=int)
    def addShelfFiles(self,urls):
        self.adds.append(("",urls))
        return len(urls)

    @Slot(str, result="QVariantList")
    def projectShelf(self, path):
        self.reads.append(path)
        labels = ["Readme", "Fixture note"] if path == "/fixture/first" else ["Other"]
        return [{"id": label, "name": label, "path": label, "kind": "note", "exists": True}
                for label in labels]


class ProjectShelfSearchTest(PanelTest):
    def test_pending_shelf_file_picker_is_revoked_by_presentation_and_project_change(self):
        tools = ShelfBoundary()
        self.engine.rootContext().setContextProperty("notchTools", tools)
        self.layouts.project = {"path": "/fixture/first", "name": "First"}
        self.layouts.projectChanged.emit()
        self.window.setProperty("mode", "tools")
        QTest.qWait(350)
        self.click("projectShelfTab")
        self.click("shelfFileAdd")
        picker = self.window.findChild(QObject,"shelfFilePicker")
        self.assertIsNotNone(picker)
        self.assertTrue(picker.property("visible"))
        pane=self.find_item("notchToolsPane")
        tools.presenting = True
        tools.clipboardPrivacyChanged.emit()
        # Synchronous privacy transition must close the existing picker.
        self.assertFalse(picker.property("visible"),"presentation must close a live file picker")
        self.assertFalse(self.find_item("shelfFileAdd").isVisible())
        tools.presenting = False
        tools.clipboardPrivacyChanged.emit()
        # Open a new review before QObject deferred destruction and deliver a
        # queued acceptance for the old review with a concrete synthetic URL.
        pane.openShelfPicker()
        current=pane.property("activeShelfPicker")
        self.assertIsNotNone(current)
        self.assertNotEqual(current,picker)
        self.assertTrue(isValid(picker))
        pane.acceptShelfPicker(picker,[QUrl("file:///fixture/stale.txt")])
        picker.accepted.emit()
        QTest.qWait(100)
        self.assertEqual(tools.adds,[],"privacy exit/reopen must not revive a canceled selection")
        self.assertTrue(current.property("visible"))
        self.layouts.project={"path":"/fixture/second","name":"Second"}
        self.layouts.projectChanged.emit()
        self.assertFalse(current.property("visible"),"stale project context must revoke the picker")
        self.assertTrue(isValid(current))
        pane.acceptShelfPicker(current,[QUrl("file:///fixture/wrong-project.txt")])
        current.accepted.emit()
        QTest.qWait(80)
        self.assertEqual(tools.adds,[])
        self.assertIsNone(self.window.findChild(QObject,"shelfFilePicker"))
        self.click("shelfFileAdd")
        picker = self.window.findChild(QObject,"shelfFilePicker")
        self.assertTrue(picker.property("visible"))
        pane.acceptShelfPicker(picker,[QUrl("file:///fixture/example.txt")])
        QTest.qWait(80)
        self.assertEqual(len(tools.adds),1)
        self.assertEqual(tools.adds[0],("/fixture/second",[QUrl("file:///fixture/example.txt")]))
        self.assertIsNone(self.window.findChild(QObject,"shelfFilePicker"))

    def test_search_is_scoped_and_cleared_on_privacy_change(self):
        tools = ShelfBoundary()
        self.engine.rootContext().setContextProperty("notchTools", tools)
        self.layouts.project = {"path": "/fixture/first", "name": "First"}
        self.layouts.projectChanged.emit()
        self.window.setProperty("mode", "tools")
        QTest.qWait(350)
        self.click("projectShelfTab", "Proje rafı")
        search = self.find_item("projectShelfSearch")
        rows = self.find_item("projectShelfEntries")
        self.assertEqual(rows.property("count"), 2)
        search.setProperty("text", "README")
        self.assertEqual(rows.property("count"), 1)
        self.assertEqual(set(tools.reads), {"/fixture/first"})

        self.layouts.project = {"path": "/fixture/second", "name": "Second"}
        self.layouts.projectChanged.emit()
        self.assertEqual(search.property("text"), "")
        self.assertEqual(rows.property("count"), 1)
        search.setProperty("text", "Other")
        reads_before_presentation = len(tools.reads)
        tools.presenting = True
        tools.clipboardPrivacyChanged.emit()
        self.assertFalse(search.isVisible())
        self.assertEqual(search.property("text"), "")
        self.assertEqual(rows.property("count"), 0)
        self.assertEqual(len(tools.reads), reads_before_presentation)


if __name__ == "__main__":
    unittest.main(defaultTest=["ProjectShelfSearchTest.test_search_is_scoped_and_cleared_on_privacy_change", "ProjectShelfSearchTest.test_pending_shelf_file_picker_is_revoked_by_presentation_and_project_change"])
