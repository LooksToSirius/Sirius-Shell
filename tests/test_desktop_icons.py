"""Icones da area de trabalho: modelo puro em Node + contratos.

Opt-in desligado por padrao (custo zero), grade com encaixe e
troca de lugar, posicao livre, organizar coluna por coluna,
dedupe/teto ao adicionar e fiacao menu/settings/IPC no QML.
"""
import json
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


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


class TestGridModel(unittest.TestCase):
    def test_geometry_and_column_first_fill(self):
        r = node("""
const I = require('./modules/desktop/desktopicons.js');
const a = I.makeItem([], 'app', 'firefox.desktop', 'Firefox',
                     'firefox', 1, 1920, 1080, 48, 18);
const b = I.makeItem([a], 'folder', '/home/u/Docs', 'Docs',
                     'folder', 2, 1920, 1080, 48, 18);
console.log(JSON.stringify({
  cols: I.cols(1920, 48, 18), rows: I.rows(1080, 48, 18),
  a: [a.col, a.row], b: [b.col, b.row],
  ax: a.x, ay: a.y,
  nearest: I.nearestCell(99999, -50, 1920, 1080, 48, 18)}))""")
        self.assertEqual(r["a"], [0, 0])
        self.assertEqual(r["b"], [0, 1])  # coluna por coluna
        self.assertEqual((r["ax"], r["ay"]), (28, 76))
        self.assertEqual(r["nearest"],
                         {"col": r["cols"] - 1, "row": 0})

    def test_place_swaps_with_occupant(self):
        r = node("""
const I = require('./modules/desktop/desktopicons.js');
const list = [
  {uid:'a', kind:'app', ref:'a.desktop', name:'A', col:0, row:0, x:24, y:76},
  {uid:'b', kind:'app', ref:'b.desktop', name:'B', col:0, row:1, x:24, y:180}];
const next = I.placeAt(list, 'a', 0, 1, 1920, 1080, 48, 18);
console.log(JSON.stringify(next.map(i => [i.uid, i.col, i.row])))""")
        self.assertEqual(r, [["a", 0, 1], ["b", 0, 0]])

    def test_free_position_clamps_and_updates_cell(self):
        r = node("""
const I = require('./modules/desktop/desktopicons.js');
const list = [{uid:'a', kind:'file', ref:'/x.txt', name:'x',
               col:0, row:0, x:24, y:76}];
const next = I.placeFree(list, 'a', 99999, -10, 1920, 1080, 48, 18);
console.log(JSON.stringify(next[0]))""")
        self.assertLessEqual(r["x"], 1920 - 84)
        self.assertEqual(r["y"], 0)
        self.assertGreater(r["col"], 0)

    def test_organize_alphabetical_column_first(self):
        r = node("""
const I = require('./modules/desktop/desktopicons.js');
const mk = (uid, name) => ({uid, kind:'app', ref:uid, name,
                            col:5, row:5, x:0, y:0});
const next = I.organize([mk('c','Charlie'), mk('a','Alpha'),
                         mk('b','Bravo')], 1920, 1080, 48, 18);
console.log(JSON.stringify(next.map(i => [i.name, i.col, i.row])))""")
        self.assertEqual(r, [["Alpha", 0, 0], ["Bravo", 0, 1],
                             ["Charlie", 0, 2]])

    def test_snap_all_never_stacks(self):
        r = node("""
const I = require('./modules/desktop/desktopicons.js');
const mk = uid => ({uid, kind:'app', ref:uid, name:uid,
                    col:0, row:0, x:30, y:80});
const next = I.snapAll([mk('a'), mk('b'), mk('c')],
                       1920, 1080, 48, 18);
const cells = next.map(i => i.col + ',' + i.row);
console.log(JSON.stringify({cells, uniq: new Set(cells).size}))""")
        self.assertEqual(r["uniq"], 3)

    def test_add_dedupes_caps_and_names_paths(self):
        r = node("""
const I = require('./modules/desktop/desktopicons.js');
const a = I.makeItem([], 'file', '/home/u/foto.png', '', '', 1,
                     1920, 1080, 48, 18);
const dup = I.makeItem([a], 'file', '/home/u/foto.png', '', '', 2,
                       1920, 1080, 48, 18);
const full = Array.from({length: I.MAX_ITEMS}, (_, i) =>
  ({uid:'u'+i, kind:'app', ref:'r'+i, name:'n', col:0, row:0}));
const capped = I.makeItem(full, 'app', 'x.desktop', 'X', '', 3,
                          1920, 1080, 48, 18);
console.log(JSON.stringify({
  name: a.name, icon: a.icon, dup, capped,
  parent: I.parentDir('/home/u/foto.png'),
  folderIcon: I.iconForPath('/home/u/Docs', true)}))""")
        self.assertEqual(r["name"], "foto.png")
        self.assertEqual(r["icon"], "image-x-generic")
        self.assertIsNone(r["dup"])
        self.assertIsNone(r["capped"])
        self.assertEqual(r["parent"], "/home/u")
        self.assertEqual(r["folderIcon"], "folder")


    def test_add_at_clicked_cell(self):
        r = node("""
const I = require('./modules/desktop/desktopicons.js');
const at = I.makeItemAt([], 'app', 'firefox.desktop', 'Firefox',
                        'firefox', 1, 1920, 1080, 48, 18, 700, 400);
const busy = I.makeItemAt([at], 'app', 'steam.desktop', 'Steam',
                          'steam', 2, 1920, 1080, 48, 18, 700, 400);
const none = I.makeItemAt([], 'app', 'x.desktop', 'X', 'x', 3,
                          1920, 1080, 48, 18, -1, -1);
console.log(JSON.stringify({at: [at.col, at.row],
  busy: [busy.col, busy.row], none: [none.col, none.row]}))""")
        self.assertNotEqual(r["at"], [0, 0])
        self.assertNotEqual(r["busy"], r["at"])
        self.assertEqual(r["none"], [0, 0])


class TestWiring(unittest.TestCase):
    def test_off_by_default_and_persisted(self):
        config = read("config/Config.qml")
        self.assertIn("property bool desktopIconsEnabled: false", config)
        self.assertIn("property var desktopIcons: []", config)
        for key in ("desktopIconsEnabled", "desktopIcons",
                    "desktopIconSize", "desktopIconSpacing",
                    "desktopIconsSnap"):
            self.assertIn(f'"{key}"', config, key)

    def test_zero_cost_when_off(self):
        desktop = read("modules/desktop/Desktop.qml")
        self.assertIn("model: Config.desktopIconsEnabled ? Config.desktopIcons : []", desktop)
        self.assertIn("Config.desktopEnabled || Config.desktopIconsEnabled",
                      desktop)

    def test_menu_settings_ipc(self):
        desktop = read("modules/desktop/Desktop.qml")
        for label in ("Ícones da área de trabalho", "Adicionar aplicativo…",
                      "Adicionar pasta…", "Adicionar arquivo…",
                      "Mostrar ícones", "Ocultar ícones",
                      "Alinhar ícones à grade", "Organizar ícones",
                      "Renomear", "Remover da área de trabalho"):
            self.assertIn(f'I18n.tr("{label}")', desktop, label)
        for fn in ("icons", "iconsAddApp", "iconsAddFolder",
                   "iconsAddFile", "iconsOrganize", "iconsSnap"):
            self.assertIn(f"function {fn}()", desktop, fn)
        settings = read("modules/settings/SettingsContent.qml")
        self.assertIn('I18n.tr("Ícones da área de trabalho")', settings)
        self.assertIn('Config.set("desktopIconSize"', settings)
        self.assertIn('Config.set("desktopIconSpacing"', settings)

    def test_open_paths(self):
        desktop = read("modules/desktop/Desktop.qml")
        self.assertIn("Config.launchApp(DesktopEntries.byId(it.ref))",
                      desktop)
        self.assertIn('Quickshell.execDetached(["xdg-open", it.ref])',
                      desktop)
        layer = read("modules/desktop/DesktopIconLayer.qml")
        self.assertIn("onDoubleClicked", layer)
        self.assertIn("Quickshell.iconPath(", layer)


if __name__ == "__main__":
    unittest.main()
