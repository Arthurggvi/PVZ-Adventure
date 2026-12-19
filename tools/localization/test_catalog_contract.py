"""Offline contract regression tests."""
import tempfile
import unittest
from pathlib import Path

from build_english import build
from catalog_contract import merge_catalog, validated_translations, validate_format


class CatalogContractTest(unittest.TestCase):
    def test_merge(self):
        old = [{"key": "a", "zh_CN": "旧", "en": "Old"},
               {"key": "b", "zh_CN": "同", "en": "Same"},
               {"key": "c", "zh_CN": "删", "en": "Removed"}]
        rows, stale = merge_catalog({"a": "新", "b": "同", "d": "新条"}, old)
        self.assertEqual([row["en"] for row in rows], ["", "Same", ""])
        self.assertEqual([row["key"] for row in stale], ["a", "c"])

    def test_format(self):
        validate_format("第 %d 层 · %.1f%%", "Floor %d · %.1f%%")
        validate_format("{a} 对 {b}", "{b} for {a}")
        with self.assertRaises(ValueError):
            validate_format("%d · %s", "%s · %d")
        with self.assertRaises(ValueError):
            validate_format("{a}", "No value")
        with self.assertRaises(ValueError):
            validate_format("%02d", "%d")

    def test_build(self):
        rows = [{"key": "round", "zh_CN": "第%d轮", "en": "Round %d"},
                {"key": "missing", "zh_CN": "空", "en": ""}]
        with self.assertRaises(ValueError):
            validated_translations(rows)
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "en.po"
            self.assertEqual(build(rows, path, False), 1)
            content = path.read_text(encoding="utf-8")
            self.assertIn('msgid "round"', content)
            self.assertIn('msgstr "Round %d"', content)
            self.assertNotIn('msgid "missing"', content)


if __name__ == "__main__":
    unittest.main()
