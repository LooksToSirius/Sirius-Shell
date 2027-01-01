"""Ajustes por widget + widget de comando (auditoria P0 2 e 3).

Logica pura em Node (config/widgetopts.js, config/barlayout.js),
contratos estaticos em QML: pagina de ajustes pela engrenagem,
acoes de clique/scroll com UI, comando declarativo com intervalo
minimo, timeout e nada rodando sem widget na barra.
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


class TestActions(unittest.TestCase):
    def test_defaults_preserve_current_behavior(self):
        r = node("""
const w = require('./config/widgetopts.js');
console.log(JSON.stringify({
  logo: w.resolveAction({}, 'logo', 'left'),
  mediaRight: w.resolveAction({}, 'media', 'right'),
  audioScroll: w.resolveAction({}, 'audio', 'scrollUp'),
  wsScroll: w.resolveAction({}, 'workspaces', 'scrollDown'),
  clockMiddle: w.resolveAction({}, 'clock', 'middle'),
  command: w.resolveAction({}, 'command#2', 'left')}))""")
        self.assertEqual(r["logo"], "startmenu")
        self.assertEqual(r["mediaRight"], "next")
        self.assertEqual(r["audioScroll"], "volume-up")
        self.assertEqual(r["wsScroll"], "workspace-next")
        self.assertEqual(r["clockMiddle"], "")
        self.assertEqual(r["command"], "run-command")

    def test_stored_wins_none_is_choice_duplicate_inherits(self):
        r = node("""
const w = require('./config/widgetopts.js');
const widgets = { clock: { actions: { left: 'settings' } },
  'clock#2': { actions: { left: 'none' } },
  audio: { actions: { scrollUp: 'next' } } };
console.log(JSON.stringify({
  own: w.resolveAction(widgets, 'clock#2', 'left'),
  inherited: w.resolveAction(widgets, 'clock#3', 'left'),
  scroll: w.resolveAction(widgets, 'audio', 'scrollUp'),
  storedEmpty: w.storedAction(widgets, 'clock#3', 'left')}))""")
        self.assertEqual(r["own"], "none")
        self.assertEqual(r["inherited"], "settings")
        self.assertEqual(r["scroll"], "next")
        self.assertEqual(r["storedEmpty"], "")

    def test_opts_merge_instance_over_type(self):
        r = node("""
const w = require('./config/widgetopts.js');
const widgets = { clock: { opts: { color: '#111111', scale: 120 } },
  'clock#2': { opts: { color: '#222222' } } };
console.log(JSON.stringify(w.optsOf(widgets, 'clock#2')))""")
        self.assertEqual(r, {"color": "#222222", "scale": 120})


class TestCommandWidget(unittest.TestCase):
    def test_interval_and_timeout_clamped_conservative(self):
        r = node("""
const w = require('./config/widgetopts.js');
console.log(JSON.stringify({
  low: w.commandInterval(0), def: w.commandInterval(undefined),
  high: w.commandInterval(99999), tDef: w.commandTimeout(undefined),
  tHigh: w.commandTimeout(999), tLow: w.commandTimeout(0)}))""")
        self.assertEqual(r["low"], 2)       # minimo, sem loop apertado
        self.assertEqual(r["def"], 30)      # padrao calmo
        self.assertEqual(r["high"], 3600)   # teto alto opt-in
        self.assertEqual(r["tDef"], 5)
        self.assertEqual(r["tHigh"], 30)
        self.assertEqual(r["tLow"], 1)

    def test_command_is_a_bar_type_and_duplicates(self):
        r = node("""
const b = require('./config/barlayout.js');
let l = b.defaults();
l = b.add(l, 'command', 'center');
const id = l.center[0].id;
l = b.duplicate(l, id);
l = b.normalize(JSON.parse(JSON.stringify(l)));
console.log(JSON.stringify({ types: b.TYPES,
  center: l.center.map(e => e.id + ':' + e.type) }))""")
        self.assertIn("command", r["types"])
        self.assertEqual(r["center"],
                         ["command:command", "command#2:command"])

    def test_service_runs_nothing_without_visible_widget(self):
        svc = read("services/CommandWidgets.qml")
        # So instancia visivel, modo comando e comando nao vazio
        # viram job; o resto nao spawna processo nenhum.
        self.assertIn('e.type !== "command"', svc)
        self.assertIn("Config.widgetVisible(e.id)", svc)
        self.assertIn('command.trim() === ""', svc)
        self.assertIn('"timeout"', svc)
        self.assertIn("if (!proc.running)", svc)  # sem sobreposicao
        self.assertIn("singleton CommandWidgets",
                      read("services/qmldir"))


class TestClockSpec(unittest.TestCase):
    def test_global_12_24_and_free(self):
        r = node("""
const w = require('./config/widgetopts.js');
console.log(JSON.stringify({
  global: w.clockSpec({}, {format:'12', showDate:true, seconds:false}),
  own24: w.clockSpec({clockMode:'24', clockSeconds:true},
                     {format:'12', showDate:true, seconds:false}),
  free: w.clockSpec({clockMode:'free', clockFree:'ddd dd/MM HH:mm:ss'},
                    {}),
  freeEmpty: w.clockSpec({clockMode:'free', clockFree:''}, {})}))""")
        self.assertEqual(r["global"],
                         {"format": "h:mm AP", "showDate": True,
                          "seconds": False})
        self.assertEqual(r["own24"]["format"], "HH:mm:ss")
        self.assertEqual(r["free"]["format"], "ddd dd/MM HH:mm:ss")
        self.assertTrue(r["free"]["seconds"])
        self.assertEqual(r["freeEmpty"]["format"], "HH:mm")


class TestUiContracts(unittest.TestCase):
    def test_gear_opens_editor_and_actions_have_ui(self):
        row = read("components/BarWidgetRow.qml")
        settings = read("modules/settings/SettingsContent.qml")
        self.assertIn("signal settings()", row)
        self.assertIn("Ajustes do widget", row)
        editor = read("components/WidgetEditor.qml")
        self.assertIn("widgetEditorComp", settings)
        for gesture in ("left", "right", "middle",
                        "scrollUp", "scrollDown"):
            self.assertIn(f'gesture: "{gesture}"', editor)
        self.assertIn("Config.setWidgetAction",
                      read("components/WidgetActionRow.qml"))
        self.assertIn("Config.setWidgetOpt", editor)
        self.assertIn("resetWidgetSettings", editor)

    def test_per_widget_formats_wired_in_bar(self):
        bar = read("modules/bar/Bar.qml")
        for needle in ("clockSpec", "wsStyle", "sysFormat",
                       "mediaCover", "mediaWidth", "showPercent",
                       "showName", "trayIconSize", "trayHidden",
                       "commandComp", "wheelAct", "run-command",
                       "workspace-next", "toggle-bluetooth"):
            self.assertIn(needle, bar)
        # Analisador continua travado no centro.
        self.assertIn("anchors.horizontalCenter: parent.horizontalCenter",
                      bar)

    def test_config_helpers_and_duplicate_copies_settings(self):
        config = read("config/Config.qml")
        for needle in ("function setWidgetOpt", "function setWidgetAction",
                       "function widgetOpts", "function barTypeVisible",
                       "function anyWidgetOpt"):
            self.assertIn(needle, config)
        dup = config[config.index("function duplicateWidget"):]
        self.assertIn("all[e.id] = cloneValue(widgets[name])", dup)

    def test_bluetooth_name_is_opt_in(self):
        stats = read("services/BarStats.qml")
        self.assertIn('anyWidgetOpt("bluetooth", "showName")', stats)


if __name__ == "__main__":
    unittest.main()
