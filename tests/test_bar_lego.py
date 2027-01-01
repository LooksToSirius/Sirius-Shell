"""Barra como Lego (auditoria de menus, P0 frente 2a): widget cruza
zona, duplica com id proprio, espacador/separador/texto, autohide e
intellihide desligados por padrao, largura/alinhamento, layout por
monitor e migracao do layout atual sem mudar nada visualmente.
Logica pura em Node, contratos estaticos em QML."""
import importlib.util
import json
import os
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def node(expr):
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


def ids(layout, zone):
    return [e["id"] for e in layout[zone]]


class TestMigration(unittest.TestCase):
    def test_current_layout_migrates_unchanged(self):
        # Layout atual do autor: sem barLayout gravado, so defaults
        # (e visibilidade por nome, que o id = type preserva).
        r = node("""
const b = require('./config/barlayout.js');
console.log(JSON.stringify({
  fresh: b.normalize(null, null),
  legacyZones: b.normalize({left:['logo','workspaces','system'],
    right:['media','tray','clock']}),
  defaults: b.defaults()}))""")
        self.assertEqual(r["fresh"], r["defaults"])
        self.assertEqual(ids(r["fresh"], "left"),
                         ["logo", "workspaces", "system"])
        self.assertEqual(r["fresh"]["center"], [])
        self.assertEqual(len(r["fresh"]["right"]), 13)
        # Legado parcial: o que falta entra, ordem gravada fica.
        right = ids(r["legacyZones"], "right")
        self.assertEqual(right[0], "media")
        self.assertEqual(len(right), 13)
        self.assertEqual(len(set(right)), 13)

    def test_v2_respects_removal_and_repairs_ids(self):
        r = node("""
const b = require('./config/barlayout.js');
console.log(JSON.stringify(b.normalize({v:2,
  left:[{id:'clock#2',type:'clock'},{id:'clock#2',type:'clock'},
        {id:'analyzer',type:'analyzer'},{id:'x',type:'lixo'}],
  center:[], right:[]})))""")
        self.assertEqual(ids(r, "left"), ["clock#2", "clock"])
        self.assertEqual(r["right"], [])  # removido nao volta sozinho


class TestLegoMoves(unittest.TestCase):
    def test_cross_zone_duplicate_remove_add(self):
        r = node("""
const b = require('./config/barlayout.js');
let l = b.defaults();
l = b.move(l, 'clock', 'left', 0);
l = b.duplicate(l, 'clock');
l = b.add(l, 'spacer', 'center');
l = b.add(l, 'separator', 'center');
l = b.add(l, 'text', 'center');
l = b.setEntry(l, 'text', {text:'oi'});
l = b.setEntry(l, 'spacer', {size: 500});
const dupRemoved = b.remove(l, 'clock#2');
const analyzer = b.duplicate(l, 'analyzer');
console.log(JSON.stringify({l, dupRemoved, analyzer}))""")
        self.assertEqual(ids(r["l"], "left")[:2], ["clock", "clock#2"])
        center = r["l"]["center"]
        self.assertEqual([e["type"] for e in center],
                         ["spacer", "separator", "text"])
        self.assertEqual(center[2]["text"], "oi")
        self.assertEqual(center[0]["size"], 96)  # clamp
        self.assertNotIn("clock#2", ids(r["dupRemoved"], "left"))
        self.assertEqual(r["analyzer"], r["l"])  # analisador nao duplica

    def test_keyboard_and_drag_cross_zones(self):
        r = node("""
const b = require('./config/barlayout.js');
const down = b.moveBy(b.defaults(), 'system', 1);
const up = b.moveBy(down, 'system', -1);
const drag = b.flatMove(b.defaults(), 'logo', 5);
const zone = b.moveToZone(b.defaults(), 'session', 'left');
// Zona vazia e um slot: arrastar o System pra baixo cai no
// centro vazio, nao pula pra direita; Media pra cima idem.
const dragSystem = b.flatMove(b.defaults(), 'system', 1);
const dragMedia = b.flatMove(b.defaults(), 'media', -1);
console.log(JSON.stringify({down, up, drag, zone,
  dragSystem, dragMedia}))""")
        self.assertEqual(ids(r["down"], "center"), ["system"])
        self.assertEqual(ids(r["up"], "left"),
                         ["logo", "workspaces", "system"])
        self.assertEqual(ids(r["dragSystem"], "center"), ["system"])
        self.assertEqual(ids(r["dragMedia"], "center"), ["media"])
        # logo arrastado 5 posicoes (centro vazio conta um slot)
        self.assertIn("logo", ids(r["drag"], "right"))
        self.assertEqual(ids(r["zone"], "left")[-1], "session")

    def test_groups_and_flanks_keep_default_visual(self):
        r = node("""
const b = require('./config/barlayout.js');
const d = b.defaults();
console.log(JSON.stringify({
  right: b.groups(d.right, 'right', false)
    .map(g => g.key + ':' + g.entries.map(e => e.id).join(',')),
  leftMac: b.groups(d.left, 'left', true).map(g => g.key),
  flank: b.flankSplit([{id:'a'},{id:'b'},{id:'c'}])}))""")
        self.assertEqual(r["right"], [
            "media:media",
            "status:recording,tray,_filete,privacy,network,"
            "bluetooth,audio,clipboard",
            "alert:battery,notifications",
            "clock:clock,caffeine,session"])
        self.assertEqual(r["leftMac"],
                         ["logo", "workspaces", "_appname", "system"])
        self.assertEqual([e["id"] for e in r["flank"]["left"]],
                         ["a", "b"])
        self.assertEqual([e["id"] for e in r["flank"]["right"]], ["c"])


class TestIntellihide(unittest.TestCase):
    def test_overlap_only_active_workspace_of_screen(self):
        r = node("""
const b = require('./config/barlayout.js');
const bar = {x:0, y:8, w:1900, h:46};
const win = (m, ws, y) => ({monitor:m, workspace:ws,
  x:10, y:y, w:800, h:600});
console.log(JSON.stringify({
  touching: b.windowOverlapsBar([win('DP-1',1,8)], 'DP-1', 1, bar),
  below: b.windowOverlapsBar([win('DP-1',1,80)], 'DP-1', 1, bar),
  otherWs: b.windowOverlapsBar([win('DP-1',2,8)], 'DP-1', 1, bar),
  otherScreen: b.windowOverlapsBar(
    [win('HDMI-1',1,8)], 'DP-1', 1, bar),
  empty: b.windowOverlapsBar([], 'DP-1', 1, bar)}))""")
        self.assertEqual(r, {"touching": True, "below": False,
                             "otherWs": False, "otherScreen": False,
                             "empty": False})

    def test_ws_events_parse_windows(self):
        spec = importlib.util.spec_from_file_location(
            "ws_events", ROOT / "scripts" / "ws-events.py")
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        windows, active = mod.parse_windows(
            [{"monitor": 1, "workspace": {"id": 2}, "at": [1930, 0],
              "size": [100, 100], "mapped": True},
             {"monitor": 0, "workspace": {"id": 1}, "at": [0, 0],
              "size": [10, 10], "mapped": False}],
            [{"id": 0, "name": "DP-1", "x": 0, "y": 0,
              "activeWorkspace": {"id": 1}},
             {"id": 1, "name": "HDMI-1", "x": 1920, "y": 0,
              "activeWorkspace": {"id": 2}}])
        self.assertEqual(len(windows), 1)
        self.assertEqual(windows[0]["monitor"], "HDMI-1")
        self.assertEqual(windows[0]["x"], 10)  # local ao monitor
        self.assertEqual(active, {"DP-1": 1, "HDMI-1": 2})


class TestContracts(unittest.TestCase):
    def read(self, rel):
        return (ROOT / rel).read_text(encoding="utf-8")

    def test_conservative_defaults(self):
        cfg = self.read("config/Config.qml")
        self.assertIn('property string barAutohide: "off"', cfg)
        self.assertIn("property int barWidthPercent: 100", cfg)
        self.assertIn("barLayoutsByScreen", cfg)
        for key in ('"barAutohide"', '"barWidthPercent"',
                    '"barAlign"', '"barLayoutsByScreen"'):
            self.assertIn(key, cfg)

    def test_bar_renders_zones_and_analyzer_locked(self):
        bar = self.read("modules/bar/Bar.qml")
        for token in ("BarZoneRow", "flankSplit", "entryVisible",
                      "edgeStrip", "intellihideBlocked",
                      "Config.layoutFor", "barWidthPercent"):
            self.assertIn(token, bar)
        # Analisador continua fora do layout, travado no centro.
        self.assertIn("anchors.horizontalCenter: parent.horizontalCenter",
                      bar)
        layout = self.read("config/barlayout.js")
        self.assertIn('LOCKED = ["analyzer"]', layout)

    def test_settings_editor(self):
        st = self.read("modules/settings/SettingsContent.qml")
        for token in ("barEditScreen", "duplicateWidget",
                      "removeWidget", "addWidget", "barAutohide",
                      "Screens.multi"):
            self.assertIn(token, st)
        row = self.read("components/BarWidgetRow.qml")
        for token in ("cycleZone", "Keys.onLeftPressed",
                      "Keys.onDeletePressed"):
            self.assertIn(token, row)

    def test_intellihide_costs_nothing_when_off(self):
        stats = self.read("services/BarStats.qml")
        self.assertIn('Config.barAutohide === "intellihide"', stats)
        ws = self.read("scripts/ws-events.py")
        self.assertIn('"--windows" in sys.argv', ws)


if __name__ == "__main__":
    unittest.main()
