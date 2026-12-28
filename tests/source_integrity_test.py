"""Fast source-only checks for mistakes that can hide in parallel feature merges."""
import ast
import json
from collections import Counter
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


def duplicates(values):
    return sorted(key for key, count in Counter(values).items() if count > 1)


# A deliberately small lexical scan, not a QML/JavaScript parser: only calls
# with one plain string argument. Skip comments, other strings and templates
# so examples of calls in those tokens cannot become translation requirements.
_QML_LITERAL = r"""(?:"(?:[^"\\\r\n]|\\.)*"|'(?:[^'\\\r\n]|\\.)*')"""
_QML_TOKEN = re.compile(
    r"\bLanguage\.text\s*\(\s*(?P<literal>" + _QML_LITERAL + r")\s*\)"
    + r"|//[^\n]*|/\*[\s\S]*?\*/|" + _QML_LITERAL + r"|\x60(?:[^\x60\\]|\\.)*\x60"
)
_TURKISH_DIACRITIC = re.compile(r"[çğıöşüÇĞİÖŞÜ]")


def direct_turkish_labels(source):
    for token in _QML_TOKEN.finditer(source):
        literal = token.group("literal")
        if literal is None:
            continue
        # Escaped strings are beyond this bounded check; the ordinary JS
        # localization tests remain responsible for richer expressions.
        if "\\" in literal:
            continue
        label = literal[1:-1]
        if _TURKISH_DIACRITIC.search(label):
            yield label


class SourceIntegrityTest(unittest.TestCase):
    def test_shared_qml_resource_list_is_complete_and_unique(self):
        cmake = (ROOT / "CMakeLists.txt").read_text()
        resource_block = re.search(r"set\(panel_files\s+(.*?)\n\)", cmake, re.S)
        self.assertIsNotNone(resource_block)
        resources = resource_block.group(1).split()
        self.assertEqual(duplicates(resources), [])
        self.assertEqual([path for path in resources if not (ROOT / path).is_file()], [])
        shared = {str(path.relative_to(ROOT)) for path in (ROOT / "ui").iterdir()
                  if path.suffix in {".qml", ".js"}} - {"ui/NativeTry.qml"}
        self.assertEqual(sorted(shared - set(resources)), [])
        native = (ROOT / "src/native/platform.cmake").read_text()
        self.assertIn('FILES ${panel_files}', native)
        self.assertIn('FILES ui/NativeTry.qml', native)

    def test_command_palette_default_does_not_reserve_ctrl_space(self):
        kde = (ROOT / "src/main.cpp").read_text()
        main = (ROOT / "ui/Main.qml").read_text()
        tour = (ROOT / "ui/TourPane.qml").read_text()
        self.assertIn("KGlobalAccel::setGlobalShortcut(palette, QKeySequence(Qt::META | Qt::SHIFT | Qt::Key_K))", kde)
        self.assertRegex(main, r'Shortcut\s*\{[^}]*!shell\.gameMode[^}]*sequence: "Meta\+Shift\+K"[^}]*shell\.toggle\("search"\)')
        self.assertNotIn('"Ctrl+Space"', tour)
        self.assertIn('"Meta+Shift+K"', tour)

    def test_game_replay_shortcut_has_a_separate_readiness_lifetime(self):
        kde = (ROOT / "src/main.cpp").read_text()
        self.assertIn('window->property("momentReady")', kde)
        self.assertIn('SIGNAL(momentReadyChanged())', kde)
        block = kde.split("const auto syncMomentShortcut", 1)[1].split("const auto syncShortcuts", 1)[0]
        self.assertIn('game.active()', block)
        self.assertIn('momentReady', block)
        self.assertIn('Qt::Key_B', block)
        self.assertIn('if (wanted == (existing != nullptr)) return;', block)
        extras = kde.split('const auto syncShortcuts', 1)[1].split('syncShortcuts();', 1)[0]
        self.assertIn('if (game.active()) return;', extras)
        self.assertNotIn('"prizma-moment"', extras)

    def test_prisma_display_name_preserves_existing_settings_identity(self):
        for filename in ("src/main.cpp", "src/native/main.cpp"):
            source = (ROOT / filename).read_text()
            self.assertRegex(source, r'setApplicationDisplayName\((?:QStringLiteral\()?"Prisma"')
            self.assertRegex(source, r'setOrganizationName\((?:QStringLiteral\()?"Prizma"')
        self.assertIn('title: "Prisma"', (ROOT / "ui/Main.qml").read_text())
        self.assertIn("Name=Prisma\n", (ROOT / "integration/prizma-preview.desktop.in").read_text())
        self.assertIn('"Prizma/2 "', (ROOT / "ui/ThemePacks.js").read_text())

    def test_local_mcp_packaging_contract(self):
        cmake = (ROOT / "CMakeLists.txt").read_text()
        self.assertRegex(cmake, r'install\(PROGRAMS scripts/local-agent-mcp\.js DESTINATION \$\{CMAKE_INSTALL_BINDIR\} RENAME prizma-local-mcp\)')
        manifest = (ROOT / "scripts/release_manifest.py").read_text()
        self.assertIn('"bin/prizma-local-mcp"', manifest)
        packaging = (ROOT / "packaging/arch/PKGBUILD").read_text()
        self.assertRegex(packaging, r"(?s)optdepends=\(.*?'nodejs:[^']+'")
        native = (ROOT / "src/native/platform.cmake").read_text()
        self.assertNotIn("prizma-local-mcp", native)

    def test_translation_dictionary_has_single_definition_per_key(self):
        source = (ROOT / "ui/Language.js").read_text()
        dictionary = source.split("const english = {", 1)[1].split("\n}", 1)[0]
        keys = re.findall(r'^\s*"((?:[^"\\]|\\.)+)"\s*:', dictionary, re.M)
        self.assertGreater(len(keys), 100)
        self.assertEqual(duplicates(keys), [])

    def test_direct_turkish_labels_exist_in_english_dictionary(self):
        source = (ROOT / "ui/Language.js").read_text()
        dictionary = source.split("const english = {", 1)[1].split("\n}", 1)[0]
        keys = {json.loads(key) for key in re.findall(r'^\s*("(?:[^"\\]|\\.)+")\s*:', dictionary, re.M)}
        missing = []
        for path in sorted((ROOT / "ui").glob("*.qml")):
            for label in sorted(set(direct_turkish_labels(path.read_text())) - keys):
                missing.append(f"{path.name}: {label}")
        # Proper names deliberately wrapped in Language.text can explicitly
        # map to themselves. ASCII brands, punctuation and dynamic expressions
        # are not inferred to be Turkish here.
        self.assertEqual(missing, [])

    def test_direct_label_scan_ignores_comments_and_expressions(self):
        fixture = """
        // Language.text("Yanlış")
        /* Language.text("Örnek") */
        example = 'Language.text("Gölge")'
        text: Language.text("Görevler")
        label: Language.text('Çıkış')
        dynamic: Language.text("İş" + action)
        conditional: Language.text(flag ? "Aç" : "Kapat")
        brand: Language.text("GitHub")
        formatting: Language.text("%1 · %2/%3")
        """
        self.assertEqual(list(direct_turkish_labels(fixture)), ["Görevler", "Çıkış"])

    def test_contributor_documentation_and_templates_are_discoverable(self):
        documents = ("README.md", "README.en.md", "CONTRIBUTING.md", "SECURITY.md",
                     "docs/PLATFORM_SUPPORT.md", "docs/THEME_PACKS.md")
        missing = []
        for filename in documents:
            path = ROOT / filename
            for link in re.findall(r"\]\(([^)\s]+)\)", path.read_text()):
                target = link.split("#", 1)[0]
                if not target or "://" in target:
                    continue
                if not (path.parent / target).exists():
                    missing.append(f"{filename}: {target}")
        self.assertEqual(missing, [])
        for filename in ("bug_report.md", "feature_request.md"):
            template = (ROOT / ".github/ISSUE_TEMPLATE" / filename).read_text()
            self.assertTrue(template.startswith("---\n"), filename)
            front_matter = template.split("---", 2)[1]
            self.assertRegex(front_matter, r"(?m)^name: .+")
            self.assertRegex(front_matter, r"(?m)^about: .+")
        self.assertIn("SECURITY.md", (ROOT / ".github/ISSUE_TEMPLATE/bug_report.md").read_text())
        self.assertIn("## Review checklist", (ROOT / ".github/PULL_REQUEST_TEMPLATE.md").read_text())
        self.assertIn("## First pack workflow", (ROOT / "docs/THEME_PACKS.md").read_text())

    def test_qml_import_qualifiers_are_unique(self):
        for path in (ROOT / "ui").glob("*.qml"):
            qualifiers = re.findall(r'^import\s+[^\n]*\s+as\s+(\w+)\s*$', path.read_text(), re.M)
            self.assertEqual(duplicates(qualifiers), [], path.name)

    def test_panel_fixture_methods_do_not_shadow_each_other(self):
        tree = ast.parse((ROOT / "tests/panel_ui.py").read_text())
        for cls in ast.walk(tree):
            if isinstance(cls, ast.ClassDef):
                names = [method.name for method in cls.body if isinstance(method, (ast.FunctionDef, ast.AsyncFunctionDef))]
                self.assertEqual(duplicates(names), [], cls.name)


if __name__ == "__main__":
    unittest.main()
