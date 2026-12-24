"""Check staged widget spacing through the appearance panel."""
import unittest

from panel_ui import PanelTest, QTest, Qt


class AppearanceSpacingTest(PanelTest):
    def test_trial_spacing_moves_only_trial_widgets(self):
        self.window.setWidth(400)
        self.window.setProperty("mode", "appearance")
        QTest.qWait(350)
        self.click("appearancePreviewButton")
        current = self.find_item("appearanceBackdrop0Widgets")
        trial = self.find_item("appearanceBackdrop1Widgets")
        original_width = current.width()
        self.assertEqual(trial.width(), original_width)
        self.find_item("widgetSpacingSlider").forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Right)
        QTest.qWait(80)
        self.assertEqual(current.property("spacing"), 8)
        self.assertEqual(trial.property("spacing"), 9)
        self.assertGreater(trial.width(), original_width)
        self.assertNotIn("widgetSpacing", self.desktop.glass_preferences)
        self.click("appearanceTrialApply")
        self.assertEqual(self.desktop.glass_preferences["widgetSpacing"], 9)


if __name__ == "__main__":
    unittest.main(defaultTest="AppearanceSpacingTest.test_trial_spacing_moves_only_trial_widgets")
