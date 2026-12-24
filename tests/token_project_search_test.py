"""Search local project usage without loading a provider or account."""
import unittest

from PySide6.QtCore import Property

from panel_ui import PanelTest, QTest, TokenBoundary


class ProjectTokens(TokenBoundary):
    projects = Property("QVariantList", lambda self: [
        {"name": "Alpha", "attributed": True, "input": 100, "output": 50, "sessions": [
            {"name": "1", "source": "Codex", "input": 40, "output": 40},
            {"name": "1", "source": "Claude Code", "input": 60, "output": 10},
        ]},
        {"name": "Beta", "attributed": True, "input": 30, "output": 20, "sessions": [
            {"name": "1", "source": "Codex", "input": 30, "output": 20},
        ]},
    ], constant=True)


class TokenProjectSearchTest(PanelTest):
    def test_search_reveals_only_matching_sessions_and_clears_in_api_view(self):
        tokens = ProjectTokens()
        self.engine.rootContext().setContextProperty("prizmaTokens", tokens)
        self.window.setProperty("mode", "tokens")
        QTest.qWait(350)
        self.click("projectTokenScope")
        search = self.find_item("projectTokenSearch")
        rows = self.find_item("tokenUsageRows")
        self.assertEqual(rows.property("count"), 2)
        search.setProperty("text", "cLaUdE #9")
        self.assertEqual(rows.property("count"), 0)
        search.setProperty("text", "cLaUdE")
        QTest.qWait(60)
        self.assertEqual(rows.property("count"), 1)
        self.assertIn("Claude Code #1", self.find_item("tokenSessionDetail").property("text"))
        search.setProperty("text", "beta")
        self.assertEqual(rows.property("count"), 1)
        self.click("accountTokenScope")
        self.assertEqual(search.property("text"), "")
        self.assertFalse(search.isVisible())


if __name__ == "__main__":
    unittest.main(defaultTest="TokenProjectSearchTest.test_search_reveals_only_matching_sessions_and_clears_in_api_view")
