import importlib.util
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET

SCRIPT = pathlib.Path(__file__).resolve().parents[1] / "import-firmware-translations.py"
spec = importlib.util.spec_from_file_location("firmware_import", SCRIPT)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class ImportTests(unittest.TestCase):
    def test_engineering_defaults_use_english_but_reject_references_and_bad_formats(self):
        with tempfile.TemporaryDirectory(dir=os.environ.get("RUVOYAH_TEST_TEMP")) as temp:
            root = pathlib.Path(temp)
            repo = root / "repo"
            repo.mkdir()
            (repo / "overlay-packages.txt").write_text("ru.voyah.overlay.developeroptions\n")
            manifest = repo / "source code/ruvoyahoverlaydeveloperoptions/app/src/main/AndroidManifest.xml"
            manifest.parent.mkdir(parents=True)
            manifest.write_text(
                '<manifest xmlns:android="http://schemas.android.com/apk/res/android">'
                '<overlay android:targetPackage="com.example.engineering"/></manifest>')
            manual = repo / "translations/developeroptions/strings.xml"
            manual.parent.mkdir(parents=True)
            manual.write_text("<resources/>")
            app = root / "decoded/Engineering"
            (app / "res/values").mkdir(parents=True)
            (app / "res/values-zh-rCN").mkdir()
            (app / "AndroidManifest.xml").write_text('<manifest package="com.example.engineering"/>')
            (app / "res/values/strings.xml").write_text(
                '<resources><string name="count">Count: %d</string>'
                '<string name="bad">Count: %s</string>'
                '<string-array name="labels"><item>Off</item><item>On</item></string-array>'
                '<string-array name="refs"><item>@string/hidden</item></string-array>'
                '</resources>')
            (app / "res/values-zh-rCN/strings.xml").write_text(
                '<resources><string name="count">数量：%d</string>'
                '<string name="bad">数量：%d</string>'
                '<string-array name="labels"><item>关</item><item>开</item></string-array>'
                '<string-array name="refs"><item>设置</item></string-array>'
                '</resources>', encoding="utf-8")
            subprocess.run(
                [sys.executable, str(SCRIPT), "--repo-root", str(repo),
                 "--decoded-root", str(root / "decoded"), "--report", str(root / "report.json"),
                 "--write", "--validate"], check=True, capture_output=True)
            imported = {n.get("name"): n for n in ET.parse(manual.with_name("imported.xml")).getroot()}
            self.assertEqual(set(imported), {"count", "labels"})
            self.assertEqual(imported["count"].text, "Count: %d")
            self.assertEqual([n.text for n in imported["labels"]], ["Off", "On"])

    def test_exact_format_signatures(self):
        self.assertEqual(module.signature("%1$d / %2$s"), module.signature("%2$s / %1$d"))
        self.assertNotEqual(module.signature("%s"), module.signature("%d"))
        self.assertEqual(module.signature("%1$d %%"), [("1", "d")])
        self.assertEqual(module.signature("%s %% %s"), [("1", "s"), ("2", "s")])
        self.assertEqual(module.signature("%s %<s"), [("1", "s"), ("1", "s")])
        self.assertEqual(module.signature("%2$s %s"), [("1", "s"), ("2", "s")])
        self.assertNotEqual(module.signature("%1$tY"), module.signature("%1$tH"))
        self.assertEqual(module.signature("^1 then ^2"), module.signature("^2 then ^1"))
        self.assertNotEqual(module.signature("^1"), module.signature("^2"))
        self.assertEqual(module.signature("^^1"), [])

    def test_offline_import_preserves_manual_and_rejects_unsafe_candidates(self):
        with tempfile.TemporaryDirectory(dir=os.environ.get("RUVOYAH_TEST_TEMP")) as temp:
            root = pathlib.Path(temp)
            repo = root / "repo"
            decoded = root / "decoded"
            repo.mkdir()
            (repo / "overlay-packages.txt").write_text("ru.voyah.overlay.example\n", encoding="utf-8")
            manifest = repo / "source code/ruvoyahoverlayexample/app/src/main/AndroidManifest.xml"
            manifest.parent.mkdir(parents=True)
            manifest.write_text(
                '<manifest xmlns:android="http://schemas.android.com/apk/res/android">'
                '<overlay android:targetPackage="com.example.target"/></manifest>', encoding="utf-8")
            canonical = repo / "translations/example/strings.xml"
            canonical.parent.mkdir(parents=True)
            canonical.write_text(
                '<resources><string name="manual">Ручной перевод</string>'
                '<string name="memory_source">Сохранить</string>'
                '<string name="screen_warning">Предупреждение %d</string>'
                '<string name="tts_warning">Не использовать %s</string></resources>', encoding="utf-8")
            app = decoded / "Example"
            (app / "res/values-ru").mkdir(parents=True)
            (app / "res/values").mkdir()
            (app / "AndroidManifest.xml").write_text('<manifest package="com.example.target"/>')
            (app / "res/values/strings.xml").write_text(
                '<resources><string name="manual">Manual</string>'
                '<string name="memory_source">Save</string><string name="memory_copy">Save</string>'
                '<string name="native">Cancel</string><string name="bad_format">%d events</string>'
                '<string name="voyah_voice_cancel">Cancel</string>'
                '<string name="config_label">Cancel</string>'
                '<string name="voyah_yt_voice_subscribe">Save</string>'
                '<string name="priority_command">\\@priority(value=[51])电台</string>'
                '<string name="regional_only">Regional text</string>'
                '<string name="runtime_command">Save</string>'
                '<string name="screen_warning">警告 %d</string>'
                '<string name="tts_warning">@string/screen_warning</string>'
                '<string-array name="vehicle_info_test_array"><item>有</item><item>无</item></string-array>'
                '<string-array name="vehicle_info_partial_array"><item>有</item><item>未知</item></string-array>'
                '</resources>', encoding="utf-8")
            (app / "res/values-en").mkdir()
            (app / "res/values-en/strings.xml").write_text(
                '<resources><string name="screen_warning">Stock speech EN %d</string></resources>')
            (repo / "translations/vehicle-config-labels.json").write_text(json.dumps({
                "apps": ["example"], "resource_prefix": "vehicle_info_", "labels": {"有": "Есть", "无": "Нет"}
            }), encoding="utf-8")
            (repo / "translations/resource-import-policy.json").write_text(json.dumps({
                "example": {
                    "only_keys_from": "example",
                    "allow_prefixes": [
                        "native", "memory_copy", "vehicle_info_", "regional_only",
                        "bad_format", "config_label", "voyah_voice_", "voyah_yt_voice_", "priority_command"
                    ]
                }
            }), encoding="utf-8")
            (repo / "translations/stock-speech-policy.json").write_text(
                json.dumps({"example": ["tts_"]}), encoding="utf-8")
            (app / "res/values-ru/strings.xml").write_text(
                '<resources><string name="manual">Не перезаписывать</string>'
                '<string name="native">Отмена</string><string name="bad_format">%s событий</string>'
                '<string name="voyah_voice_cancel">Отмена</string>'
                '<string name="config_label">Отмена</string>'
                '<string name="voyah_yt_voice_subscribe">Сохранить</string>'
                '<string name="priority_command">Радио</string></resources>', encoding="utf-8")
            before = canonical.read_bytes()
            (app / "res/values-ru-rRU").mkdir()
            (app / "res/values-ru-rRU/strings.xml").write_text(
                '<resources><string name="regional_only">Региональный текст</string></resources>', encoding="utf-8")
            subprocess.run(
                [sys.executable, str(SCRIPT), "--repo-root", str(repo), "--decoded-root", str(decoded),
                 "--report", str(root / "report.json"), "--write", "--validate"], check=True, capture_output=True)
            self.assertEqual(canonical.read_bytes(), before)
            imported = {
                n.get("name"): n
                for n in ET.parse(canonical.with_name("imported.xml")).getroot()
            }
            self.assertEqual(
                {name: n.text for name, n in imported.items() if n.tag == "string"},
                {"memory_copy": "Сохранить", "native": "Отмена", "regional_only": "Региональный текст"})
            self.assertEqual([n.text for n in imported["vehicle_info_test_array"]], ["Есть", "Нет"])
            self.assertNotIn("vehicle_info_partial_array", imported)
            preserved = ET.parse(canonical.with_name("kept-original.xml")).getroot()
            self.assertEqual([(n.get("name"), n.text) for n in preserved], [("tts_warning", "警告 %d")])
            preserved_en = ET.parse(canonical.with_name("kept-original-en.xml")).getroot()
            self.assertEqual([(n.get("name"), n.text) for n in preserved_en], [("tts_warning", "Stock speech EN %d")])
            imported_before = canonical.with_name("imported.xml").read_bytes()
            canonical.write_text(
                '<resources><string name="manual">Ручной перевод</string>'
                '<string name="memory_source">Сохранить</string>'
                '<string name="missing_target">Нет целевого ключа</string></resources>', encoding="utf-8")
            failed = subprocess.run(
                [sys.executable, str(SCRIPT), "--repo-root", str(repo), "--decoded-root", str(decoded),
                 "--report", str(root / "failed-report.json"), "--write", "--validate"], capture_output=True)
            self.assertNotEqual(failed.returncode, 0)
            self.assertEqual(canonical.with_name("imported.xml").read_bytes(), imported_before)
            canonical.write_bytes(before)
            stock_file = app / "res/values/strings.xml"
            stock_document = ET.parse(stock_file)
            ET.SubElement(stock_document.getroot(), "string", name="tts_loop").text = "@string/tts_loop"
            stock_document.write(stock_file, encoding="utf-8")
            cycle = subprocess.run(
                [sys.executable, str(SCRIPT), "--repo-root", str(repo), "--decoded-root", str(decoded),
                 "--report", str(root / "cycle-report.json"), "--write", "--validate"], capture_output=True)
            self.assertNotEqual(cycle.returncode, 0)
            self.assertIn(b"unresolved stock speech alias", cycle.stderr)
            self.assertEqual(canonical.with_name("imported.xml").read_bytes(), imported_before)


if __name__ == "__main__":
    unittest.main()
