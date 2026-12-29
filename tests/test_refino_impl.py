import importlib.util
import os
import tempfile
import unittest

ROOT = os.path.join(os.path.dirname(__file__), "..")


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class TestBrightnessWatch(unittest.TestCase):
    def test_read_pct_and_find(self):
        mod = load("bw", os.path.join(ROOT, "scripts/brightness-watch.py"))
        with tempfile.TemporaryDirectory() as d:
            dev = os.path.join(d, "intel_backlight")
            os.makedirs(dev)
            open(os.path.join(dev, "brightness"), "w").write("50\n")
            open(os.path.join(dev, "max_brightness"), "w").write("200\n")
            self.assertEqual(mod.find_backlight(d), dev)
            self.assertAlmostEqual(mod.read_pct(dev), 0.25)
            self.assertIsNone(mod.find_backlight(os.path.join(d, "nope")))


class TestDockDelegate(unittest.TestCase):
    def test_open_groups_delegate_types(self):
        # Regressao: openGroups() devolve objetos {appId,count,activated};
        # o delegate nao-fundido atribuia o objeto a appId (QString) e
        # usava index sem declarar -> warnings no log.
        src = open(os.path.join(ROOT, "modules/dock/Dock.qml")).read()
        self.assertNotIn("appId: modelData; pinned: false", src)
        self.assertIn("appId: modelData.appId; pinned: false", src)

    def test_analyzer_lufs_index_declared(self):
        src = open(os.path.join(ROOT, "modules/analyzer/Analyzer.qml")).read()
        self.assertIn("Repeater { model: 15\n                        Rectangle { required property int index", src)


if __name__ == "__main__":
    unittest.main()
