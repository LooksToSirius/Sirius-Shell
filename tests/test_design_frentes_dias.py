"""Frentes de design de dias: morfose, widgets, overview, foco,
multi-monitor. Logica pura em Node, contratos estaticos em QML.

Executado na integracao com aprovacao do Rafael.
"""
import json
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def node(expr):
    # Os .js da shell comecam com ".pragma library" do QML, que o
    # Node nao conhece. O hook tira a linha e carrega o resto igual.
    hook = """
const fs = require('fs'); const Module = require('module');
const orig = Module._extensions['.js'];
Module._extensions['.js'] = function (mod, filename) {
  const src = fs.readFileSync(filename, 'utf8')
    .replace(/^\\.pragma.*$/m, '');
  mod._compile(src, filename);
};
"""
    out = subprocess.run(
        ["node", "-e", hook + expr], capture_output=True, text=True,
        cwd=ROOT, timeout=30)
    if out.returncode != 0:
        raise AssertionError(out.stderr)
    return json.loads(out.stdout)


class TestMorph(unittest.TestCase):
    def test_rect_endpoints_and_overshoot(self):
        r = node("""
const m = require('./services/morph.js');
const a = {x:0,y:64,width:680,height:580,radius:24};
const b = {x:430,y:64,width:1060,height:820,radius:24};
console.log(JSON.stringify({
  start: m.rect(a,b,0), end: m.rect(a,b,1),
  mid: m.rect(a,b,0.5), born0: m.born(0,0.16,0.42),
  born1: m.born(1,0.16,0.42),
  pairs: [m.canMorph('panel','launcher'),
          m.canMorph('launcher','panel'),
          m.canMorph('panel','panel'),
          m.canMorph('panel','overview')]}))""")
        self.assertEqual(r["start"]["width"], 680)
        self.assertEqual(r["end"]["width"], 1060)
        self.assertEqual(r["mid"]["width"], 870)
        self.assertEqual(r["born0"], 0)
        self.assertEqual(r["born1"], 1)
        self.assertEqual(r["pairs"], [True, True, False, False])


class TestBarLayout(unittest.TestCase):
    def test_normalize_migrates_legacy_and_locks_analyzer(self):
        r = node("""
const b = require('./config/barlayout.js');
const legacy = b.normalize(null, ['clock','media','lixo','clock']);
const moved = b.move(legacy, 'clock', 0);
const locked = b.move(legacy, 'analyzer', 0);
console.log(JSON.stringify({legacy, moved, locked,
  reset: b.defaults()}))""")
        # Formato Lego (v2): entries com id proprio, centro vazio,
        # migracao do legado sem perder nem duplicar widget.
        self.assertEqual([e["id"] for e in r["legacy"]["left"]],
                         ["logo", "workspaces", "system"])
        self.assertEqual(r["legacy"]["center"], [])
        self.assertEqual([e["id"] for e in r["legacy"]["right"][:2]],
                         ["clock", "recording"])
        self.assertNotIn("lixo",
                         [e["id"] for e in r["legacy"]["right"]])
        self.assertEqual(len(r["legacy"]["right"]), 13)
        self.assertEqual(r["moved"]["right"][0]["id"], "clock")
        for zone in ("left", "center", "right"):
            self.assertNotIn("analyzer",
                             [e["id"] for e in r["locked"][zone]])


class TestFocus(unittest.TestCase):
    def test_visual_order_and_wrap(self):
        r = node("""
const f = require('./components/focus.js');
const items = [{id:'b',x:300,y:10},{id:'a',x:10,y:12},
               {id:'c',x:10,y:80}];
console.log(JSON.stringify({
  order: f.sortFocusable(items).map(i => i.id),
  next: f.nextIndex(3, 2, 1), prev: f.nextIndex(3, 0, -1),
  none: f.nextIndex(0, -1, 1)}))""")
        self.assertEqual(r["order"], ["a", "b", "c"])
        self.assertEqual((r["next"], r["prev"], r["none"]), (0, 2, -1))


class TestScreens(unittest.TestCase):
    def test_host_and_fallback(self):
        r = node("""
const s = require('./services/screens.js');
console.log(JSON.stringify({
  host: s.isHost(['DP-1','HDMI-1'], 'DP-1'),
  guest: s.isHost(['DP-1','HDMI-1'], 'HDMI-1'),
  active: s.activeName(['DP-1','HDMI-1'], 'HDMI-1'),
  gone: s.activeName(['DP-1'], 'HDMI-1')}))""")
        self.assertEqual(r, {"host": True, "guest": False,
                             "active": "HDMI-1", "gone": "DP-1"})


class TestContracts(unittest.TestCase):
    def read(self, rel):
        return (ROOT / rel).read_text(encoding="utf-8")

    def test_no_plugins_no_star_no_media_capsule(self):
        shell = self.read("shell.qml")
        self.assertNotIn("plugin", shell.lower())
        bar = self.read("modules/bar/Bar.qml")
        self.assertIn("hostPanels", bar)
        self.assertIn("BarStats", bar)

    def test_morph_surfaces_registered(self):
        for rel, name in [
                ("modules/panel/Panel.qml", "panel"),
                ("modules/launcher/Launcher.qml", "launcher"),
                ("modules/powermenu/PowerMenu.qml", "powermenu")]:
            self.assertIn('surfaceName: "%s"' % name, self.read(rel))

    def test_focus_components(self):
        for rel in ["components/SiriusActionRow.qml",
                    "components/SiriusShortcutTile.qml",
                    "components/SiriusSegmented.qml",
                    "components/SiriusSliderRow.qml",
                    "components/CloseButton.qml"]:
            self.assertIn("activeFocusOnTab", self.read(rel), rel)
            self.assertTrue("FocusRing" in self.read(rel) or "Design.focusRing" in self.read(rel), rel)

    def test_overview_drag_and_keyboard(self):
        ov = self.read("modules/overview/Overview.qml")
        self.assertIn("sirius-window", ov)
        self.assertIn("move-window", ov)
        self.assertIn("ControlModifier", ov)

    def test_multi_monitor_single_service(self):
        shell = self.read("shell.qml")
        self.assertEqual(shell.count("Variants {"), 2)
        self.assertIn("serviceHost: root.hostPanels",
                      self.read("modules/bar/Bar.qml"))
        self.assertIn("singleton BarStats",
                      self.read("services/qmldir"))


if __name__ == "__main__":
    unittest.main()
