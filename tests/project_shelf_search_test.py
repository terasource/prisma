"""Exercise project shelf search against two unrelated fixture projects."""
import unittest

from PySide6.QtCore import QObject, Property, Signal, Slot

from panel_ui import PanelTest, QTest


class ShelfBoundary(QObject):
    shelfChanged = Signal()
    clipboardPrivacyChanged = Signal()

    def __init__(self):
        super().__init__()
        self.presenting = False
        self.reads = []

    presentationMode = Property(bool, lambda self: self.presenting, notify=clipboardPrivacyChanged)
    shelfEntries = Property("QVariantList", lambda self: [], constant=True)

    @Slot(str, result="QVariantList")
    def projectShelf(self, path):
        self.reads.append(path)
        labels = ["Readme", "Fixture note"] if path == "/fixture/first" else ["Other"]
        return [{"id": label, "name": label, "path": label, "kind": "note", "exists": True}
                for label in labels]


class ProjectShelfSearchTest(PanelTest):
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
    unittest.main(defaultTest="ProjectShelfSearchTest.test_search_is_scoped_and_cleared_on_privacy_change")
