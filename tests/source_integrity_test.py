"""Fast source-only checks for mistakes that can hide in parallel feature merges."""
import ast
from collections import Counter
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


def duplicates(values):
    return sorted(key for key, count in Counter(values).items() if count > 1)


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
