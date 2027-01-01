"""Dashboards integrados: submenu + dono unico de preset.

Botao direito no desktop -> Dashboards -> Classico, Terminal,
Musica, Minimalista, Nenhum (check no ativo). Um dono so
(Config.dashboardPreset): exclusao mutua generalizada entre os 4,
trocar/reaplicar nao sobrescreve o layout guardado do usuario e
"Nenhum" restaura esse guardado (nunca um padrao, nunca o layout
de outro preset). Chaves legadas (home* e as de cada frente
isolada) migram pro dono na carga; com dashboardPreset presente
elas sao inertes. Strings novas nos 7 idiomas (pt-BR e a fonte,
7 dicionarios).
"""
import copy
import re
import shutil
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONFIG = (ROOT / "config" / "Config.qml").read_text(encoding="utf-8")
DESKTOP = (ROOT / "modules" / "desktop" / "Desktop.qml").read_text(
    encoding="utf-8")
SETTINGS = (ROOT / "modules" / "settings" / "SettingsContent.qml"
            ).read_text(encoding="utf-8")
I18N = (ROOT / "config" / "I18n.qml").read_text(encoding="utf-8")

PRESETS = ("classico", "terminal", "musica", "minimal")


class Owner:
    """Espelho da maquina de estados de Config.setDashboardPreset."""

    def __init__(self):
        self.preset = ""
        self.widgets = [{"uid": "user-1", "type": "clock"}]
        self.desktop_enabled = False
        self.previous = None
        self.previous_desktop_enabled = True
        self.layout = []

    def set_preset(self, preset):
        if preset != "" and preset not in PRESETS:
            return
        if preset == "":
            if self.preset == "":
                return
            if isinstance(self.previous, list):
                self.widgets = copy.deepcopy(self.previous)
            self.desktop_enabled = self.previous_desktop_enabled
            self.previous = None
            self.layout = []
            self.preset = ""
            return
        layout = [{"uid": f"dash-{preset}"}]
        if self.preset == "":
            self.previous = copy.deepcopy(self.widgets)
            self.previous_desktop_enabled = self.desktop_enabled
        self.layout = layout
        self.widgets = copy.deepcopy(layout)
        self.desktop_enabled = True
        self.preset = preset

    def set_enabled(self, preset, on):
        if on:
            self.set_preset(preset)
        elif self.preset == preset:
            self.set_preset("")


class SingleOwnerSemantics(unittest.TestCase):
    def test_switch_chain_restores_user_layout(self):
        owner = Owner()
        user = copy.deepcopy(owner.widgets)
        owner.set_preset("classico")
        self.assertEqual(owner.previous, user)
        self.assertTrue(owner.desktop_enabled)
        for preset in ("terminal", "musica", "minimal", "classico"):
            owner.set_preset(preset)
            self.assertEqual(owner.preset, preset)
            # Trocar nao guarda o layout do preset anterior.
            self.assertEqual(owner.previous, user)
        owner.set_preset("")
        self.assertEqual(owner.widgets, user)
        self.assertFalse(owner.desktop_enabled)
        self.assertIsNone(owner.previous)

    def test_reapply_overwrites_edits_keeps_saved(self):
        owner = Owner()
        user = copy.deepcopy(owner.widgets)
        owner.set_preset("terminal")
        owner.widgets.append({"uid": "editado-a-mao"})
        owner.set_preset("terminal")
        self.assertEqual(owner.widgets, [{"uid": "dash-terminal"}])
        self.assertEqual(owner.previous, user)

    def test_none_and_invalid_are_noops(self):
        owner = Owner()
        owner.set_preset("")
        owner.set_preset("bogus")
        self.assertEqual(owner.preset, "")
        self.assertEqual(owner.widgets, [{"uid": "user-1",
                                          "type": "clock"}])
        owner.set_preset("musica")
        owner.set_preset("bogus")
        self.assertEqual(owner.preset, "musica")

    def test_wrapper_off_inactive_is_noop(self):
        owner = Owner()
        owner.set_enabled("classico", True)
        owner.set_enabled("terminal", False)
        owner.set_enabled("minimal", False)
        self.assertEqual(owner.preset, "classico")
        owner.set_enabled("classico", False)
        self.assertEqual(owner.preset, "")

    def test_only_owner_writes_preset(self):
        # dashboardPreset so e escrito dentro de setDashboardPreset
        # (ligar e limpar); nenhum alias *Enabled e escrito.
        self.assertEqual(CONFIG.count('set("dashboardPreset"'), 2)
        self.assertIsNone(re.search(
            r'set\("(home|dashClassico|dashTerminal|musicDash|'
            r'dashMinimal)Enabled"', CONFIG))
        for alias, preset in (("homeEnabled", "classico"),
                              ("dashClassicoEnabled", "classico"),
                              ("dashTerminalEnabled", "terminal"),
                              ("musicDashEnabled", "musica"),
                              ("dashMinimalEnabled", "minimal")):
            self.assertIn(
                f'readonly property bool {alias}: '
                f'dashboardPreset === "{preset}"', CONFIG)


class SubmenuWiring(unittest.TestCase):
    def test_root_item_opens_dashboards_section(self):
        self.assertIn('label: I18n.tr("Dashboards")', DESKTOP)
        # Raiz do desktop E menu do widget (preset que cobre a
        # grade toda nao deixa vazio pro botao direito).
        self.assertEqual(DESKTOP.count('action: "go-dashboards"'), 2)
        self.assertIn('menuSection === "dashboards"', DESKTOP)
        self.assertIn('if (action === "go-dashboards")', DESKTOP)

    def test_five_items_with_check_on_active(self):
        for label, preset in (("Clássico", "classico"),
                              ("Terminal", "terminal"),
                              ("Música", "musica"),
                              ("Minimalista", "minimal")):
            self.assertIn(f'label: I18n.tr("{label}")', DESKTOP)
            self.assertIn(f'action: "dashboard:{preset}"', DESKTOP)
            self.assertIn(
                f'check: Config.dashboardPreset === "{preset}"', DESKTOP)
        self.assertIn('label: I18n.tr("Nenhum")', DESKTOP)
        self.assertIn('action: "dashboard:nenhum"', DESKTOP)
        self.assertIn('check: Config.dashboardPreset === ""', DESKTOP)

    def test_right_click_handler_opens_root_menu(self):
        self.assertIn(
            "acceptedButtons: Qt.LeftButton | Qt.RightButton", DESKTOP)
        self.assertIn("if (mouse.button === Qt.RightButton)", DESKTOP)
        self.assertIn('root.openMenu(mouse.x, mouse.y, "")', DESKTOP)

    def test_action_and_ipc_go_through_owner_with_real_grid(self):
        self.assertIn('action.startsWith("dashboard:")', DESKTOP)
        self.assertIn('id === "nenhum" ? "" : id', DESKTOP)
        self.assertIn("root.cols(screenW)", DESKTOP)
        self.assertIn("function dashboard(id: string)", DESKTOP)
        for fn in ("home", "classico", "terminal", "musica",
                   "dashminimal"):
            self.assertIn(f"function {fn}()", DESKTOP)

    def test_settings_switches_are_projections(self):
        for title, alias in (("Dashboard Clássico",
                              "dashClassicoEnabled"),
                             ("Dashboard Terminal",
                              "dashTerminalEnabled"),
                             ("Dashboard Música", "musicDashEnabled"),
                             ("Dashboard Minimalista",
                              "dashMinimalEnabled")):
            self.assertIn(f'I18n.tr("{title}")', SETTINGS)
            self.assertIn(f"on: Config.{alias}", SETTINGS)


class MigrationAndI18n(unittest.TestCase):
    def test_migration_wired_on_load_and_external_edit(self):
        self.assertIn("function migrateDashboardPreset(c)", CONFIG)
        self.assertEqual(CONFIG.count("root.migrateDashboardPreset(c)"), 2)
        # Legado so migra sem dashboardPreset no arquivo; com ele
        # presente (mesmo "") a chave antiga e inerte.
        self.assertIn("c.dashboardPreset === undefined && hasLegacy",
                      CONFIG)
        # Terminal sobre a home herda o guardado pre-home.
        self.assertIn("c.dashTerminalPreviousHomeEnabled", CONFIG)
        self.assertIn("Array.isArray(c.homePreviousLayout)", CONFIG)

    def test_new_strings_in_all_dicts(self):
        for key in ("Dashboards", "Clássico", "Música",
                    "Dashboard Clássico", "Dashboard Terminal",
                    "Dashboard Música", "Dashboard Minimalista",
                    "Tarefas"):
            self.assertEqual(I18N.count(f'"{key}":'), 7, key)


def extract_function(name):
    """Corpo de uma function do Config.qml, dedentado pra JS puro."""
    start = CONFIG.index(f"    function {name}(")
    brace = CONFIG.index("{", start)
    depth = 0
    for i in range(brace, len(CONFIG)):
        if CONFIG[i] == "{":
            depth += 1
        elif CONFIG[i] == "}":
            depth -= 1
            if depth == 0:
                body = CONFIG[start:i + 1]
                return "\n".join(
                    line[4:] if line.startswith("    ") else line
                    for line in body.splitlines())
    raise AssertionError(name)


@unittest.skipUnless(shutil.which("node"), "node ausente")
class OwnerExecutedInNode(unittest.TestCase):
    """Executa as functions reais do Config.qml (nao um espelho)."""

    def test_state_machine_and_migration(self):
        functions = "\n".join(extract_function(name) for name in (
            "_dashClassicoLayout", "dashClassicoLayoutFor",
            "homeLayoutFor", "dashTerminalLayoutFor",
            "musicDashLayoutFor", "dashMinimalLayoutFor",
            "dashboardLayoutFor", "setDashboardPreset",
            "setDashClassicoEnabled", "setHomeEnabled",
            "setDashTerminalEnabled", "setMusicDashEnabled",
            "setDashMinimalEnabled", "migrateDashboardPreset"))
        harness = r"""
let dashboardPreset = "", dashboardLayout = []
let dashboardPreviousLayout = null
let dashboardPreviousDesktopEnabled = true
let desktopWidgets = [{uid: "user-1", type: "clock"}]
let desktopEnabled = false
const dashboardPresets = ["classico", "terminal", "musica", "minimal"]
let data = {}
const saveTimer = { restart() {} }
function cloneValue(v) {
    return v === undefined ? undefined : JSON.parse(JSON.stringify(v))
}
function set(key, value) {
    if (key === "dashboardPreset") dashboardPreset = value
    else if (key === "dashboardLayout") dashboardLayout = value
    else if (key === "dashboardPreviousLayout")
        dashboardPreviousLayout = value
    else if (key === "dashboardPreviousDesktopEnabled")
        dashboardPreviousDesktopEnabled = value
    else if (key === "desktopWidgets") desktopWidgets = value
    else if (key === "desktopEnabled") desktopEnabled = value
    else throw new Error("set desconhecido: " + key)
    const next = {}; for (const k in data) next[k] = data[k]
    next[key] = value; data = next
    syncAliases()
}
let homeEnabled = false, dashClassicoEnabled = false
let dashTerminalEnabled = false, musicDashEnabled = false
let dashMinimalEnabled = false
function syncAliases() {
    homeEnabled = dashClassicoEnabled = dashboardPreset === "classico"
    dashTerminalEnabled = dashboardPreset === "terminal"
    musicDashEnabled = dashboardPreset === "musica"
    dashMinimalEnabled = dashboardPreset === "minimal"
}
const root = {
    get dashboardPreset() { return dashboardPreset },
    set dashboardPreset(v) { dashboardPreset = v },
    get dashboardLayout() { return dashboardLayout },
    set dashboardLayout(v) { dashboardLayout = v },
    get dashboardPreviousLayout() { return dashboardPreviousLayout },
    set dashboardPreviousLayout(v) { dashboardPreviousLayout = v },
    get dashboardPreviousDesktopEnabled() {
        return dashboardPreviousDesktopEnabled },
    set dashboardPreviousDesktopEnabled(v) {
        dashboardPreviousDesktopEnabled = v },
    get dashboardPresets() { return dashboardPresets },
    get data() { return data },
    set data(v) { data = v }
}
__FUNCTIONS__
function eq(a, b, msg) {
    if (JSON.stringify(a) !== JSON.stringify(b))
        throw new Error(msg + ": " + JSON.stringify(a)
                        + " != " + JSON.stringify(b))
}
const user = cloneValue(desktopWidgets)
// none -> classico guarda o layout do usuario
setDashboardPreset("classico", 13, 8)
eq(dashboardPreset, "classico", "preset classico")
eq(dashboardPreviousLayout, user, "guardado")
eq(desktopWidgets.map(w => w.uid),
   ["dash-classico-clock", "dash-classico-system",
    "dash-classico-fetch", "dash-classico-cmatrix",
    "dash-classico-media", "dash-classico-analyzer"], "uids classico")
if (!homeEnabled || !dashClassicoEnabled) throw new Error("alias home")
// troca em cadeia: guardado intacto, exclusao total
setDashboardPreset("terminal", 13, 8)
eq(desktopWidgets.map(w => w.type),
   ["system", "cmatrix", "system", "pipes"], "terminal")
eq(desktopWidgets.map(w => w.mode || ""),
   ["fetch", "", "htop", ""], "modos terminal")
eq(dashboardPreviousLayout, user, "guardado na troca")
if (dashClassicoEnabled || !dashTerminalEnabled)
    throw new Error("exclusao terminal")
setMusicDashEnabled(true, 13, 8)
eq(dashboardPreset, "musica", "wrapper musica")
setDashMinimalEnabled(true, 13, 8)
eq(desktopWidgets.map(w => w.uid),
   ["dash-minimal-clock", "dash-minimal-weather"], "minimal")
eq(dashboardPreviousLayout, user, "guardado minimal")
// desligar inativo nao mexe; reaplicar sobrescreve edicao manual
setDashTerminalEnabled(false, 13, 8)
eq(dashboardPreset, "minimal", "off inativo")
desktopWidgets = desktopWidgets.concat([{uid: "editado"}])
setDashboardPreset("minimal", 13, 8)
eq(desktopWidgets.length, 2, "reaplicar")
eq(dashboardPreviousLayout, user, "guardado reaplicar")
// nenhum restaura usuario + desktopEnabled guardado (false)
setDashboardPreset("", 13, 8)
eq(desktopWidgets, user, "restaura usuario")
eq(desktopEnabled, false, "restaura desktopEnabled")
eq(dashboardPreviousLayout, null, "limpa guardado")
setDashboardPreset("", 13, 8)
setDashboardPreset("bogus", 13, 8)
eq(dashboardPreset, "", "noop nenhum/invalido")
// home legado = classico, toggle pelos wrappers
setHomeEnabled(true, 13, 8)
eq(dashboardPreset, "classico", "home liga classico")
setHomeEnabled(false, 13, 8)
eq(desktopWidgets, user, "home desliga restaura")
// migracao: home legado ligado
data = {homeEnabled: true, homeLayout: [{uid: "home-clock"}],
        homePreviousLayout: user, homePreviousDesktopEnabled: false}
migrateDashboardPreset(cloneValue(data))
syncAliases()
eq(dashboardPreset, "classico", "migra home")
eq(dashboardPreviousLayout, user, "migra guardado")
if ("homeEnabled" in data) throw new Error("legado fora do data")
eq(data.dashboardPreset, "classico", "migra persiste dono")
// migracao: terminal sobre home herda pre-home
dashboardPreset = ""; data = {
    dashTerminalEnabled: true, dashTerminalPreviousHomeEnabled: true,
    dashTerminalPreviousLayout: [{uid: "home-clock"}],
    homePreviousLayout: user, homePreviousDesktopEnabled: false}
migrateDashboardPreset(cloneValue(data))
eq(dashboardPreset, "terminal", "migra terminal")
eq(dashboardPreviousLayout, user, "terminal herda pre-home")
// dashboardPreset presente: legado inerte, mesmo ligado
data = {dashboardPreset: "", homeEnabled: true,
        homePreviousLayout: [{uid: "x"}]}
dashboardPreset = ""
migrateDashboardPreset(cloneValue(data))
eq(dashboardPreset, "", "legado inerte com dono presente")
// arquivo legado sem nenhum ligado zera o dono
dashboardPreset = "terminal"; data = {homeEnabled: false}
migrateDashboardPreset(cloneValue(data))
eq(dashboardPreset, "", "legado desligado vira nenhum")
// preset invalido vira nenhum
dashboardPreset = "bogus"; data = {dashboardPreset: "bogus"}
migrateDashboardPreset(cloneValue(data))
eq(dashboardPreset, "", "invalido vira nenhum")
console.log("node-ok")
"""
        script = harness.replace("__FUNCTIONS__", functions)
        result = subprocess.run(
            ["node", "-e", script], capture_output=True, text=True,
            timeout=30)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("node-ok", result.stdout)


def extract_from(text, name):
    """Corpo de uma function de um .qml, dedentado pra JS puro."""
    start = text.index(f"    function {name}(")
    brace = text.index("{", start)
    depth = 0
    for i in range(brace, len(text)):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                body = text[start:i + 1]
                return "\n".join(
                    line[4:] if line.startswith("    ") else line
                    for line in body.splitlines())
    raise AssertionError(name)


CONFIG_STATE_JS = r"""
let dashboardPreset = "", dashboardLayout = []
let dashboardPreviousLayout = null
let dashboardPreviousDesktopEnabled = true
let desktopWidgets = [{uid: "user-1", type: "clock", col: 0, row: 0,
                       w: 3, h: 2, style: "padrao", text: ""},
                      {uid: "user-2", type: "notes", col: 11, row: 0,
                       w: 2, h: 2, style: "padrao", text: "oi"}]
let desktopEnabled = true
const dashboardPresets = ["classico", "terminal", "musica", "minimal"]
let data = {}
const saveTimer = { restart() {} }
function cloneValue(v) {
    return v === undefined ? undefined : JSON.parse(JSON.stringify(v))
}
function set(key, value) {
    if (key === "dashboardPreset") dashboardPreset = value
    else if (key === "dashboardLayout") dashboardLayout = value
    else if (key === "dashboardPreviousLayout")
        dashboardPreviousLayout = value
    else if (key === "dashboardPreviousDesktopEnabled")
        dashboardPreviousDesktopEnabled = value
    else if (key === "desktopWidgets") desktopWidgets = value
    else if (key === "desktopEnabled") desktopEnabled = value
    else throw new Error("set desconhecido: " + key)
    const next = {}; for (const k in data) next[k] = data[k]
    next[key] = value; data = next
    syncAliases()
}
let homeEnabled = false, dashClassicoEnabled = false
let dashTerminalEnabled = false, musicDashEnabled = false
let dashMinimalEnabled = false
function syncAliases() {
    homeEnabled = dashClassicoEnabled = dashboardPreset === "classico"
    dashTerminalEnabled = dashboardPreset === "terminal"
    musicDashEnabled = dashboardPreset === "musica"
    dashMinimalEnabled = dashboardPreset === "minimal"
}
function eq(a, b, msg) {
    if (JSON.stringify(a) !== JSON.stringify(b))
        throw new Error(msg + ": " + JSON.stringify(a)
                        + " != " + JSON.stringify(b))
}
"""


def config_functions_js():
    return "\n".join(extract_function(name) for name in (
        "_dashClassicoLayout", "dashClassicoLayoutFor", "homeLayoutFor",
        "dashTerminalLayoutFor", "musicDashLayoutFor",
        "dashMinimalLayoutFor", "dashboardLayoutFor",
        "setDashboardPreset", "setDashClassicoEnabled",
        "setHomeEnabled", "setDashTerminalEnabled",
        "setMusicDashEnabled", "setDashMinimalEnabled"))


def run_node(testcase, script):
    result = subprocess.run(["node", "-e", script],
                            capture_output=True, text=True, timeout=30)
    testcase.assertEqual(result.returncode, 0, result.stderr)
    return result.stdout


@unittest.skipUnless(shutil.which("node"), "node ausente")
class LayoutsAppliedInNode(unittest.TestCase):
    """Cada layout aplica de verdade e nao sobrepoe, executando
    as functions reais do Config.qml em varias grades."""

    def test_each_layout_applies_exact_and_no_overlap(self):
        body = r"""
const user = cloneValue(desktopWidgets)
// Geometria exata na referencia 1920x1080 (grade 13x8).
const expected = {
  classico: [["dash-classico-clock","clock",0,0,5,2,"padrao"],
             ["dash-classico-system","system",0,2,5,2,"padrao"],
             ["dash-classico-fetch","system",0,4,5,2,"padrao"],
             ["dash-classico-cmatrix","cmatrix",9,0,4,3,"padrao"],
             ["dash-classico-media","media",9,3,4,2,"padrao"],
             ["dash-classico-analyzer","analyzer",4,6,5,2,"padrao"]],
  terminal: [["dash-terminal-fetch","system",0,0,5,3,"solido"],
             ["dash-terminal-cmatrix","cmatrix",5,0,8,3,"solido"],
             ["dash-terminal-htop","system",0,3,8,5,"solido"],
             ["dash-terminal-pipes","pipes",8,3,5,5,"solido"]],
  musica: [["dash-musica-media","media",0,0,8,5,"padrao"],
           ["dash-musica-clock","clock",8,0,5,2,"padrao"],
           ["dash-musica-analyzer","analyzer",0,5,13,3,"padrao"]],
  minimal: [["dash-minimal-clock","clock",4,1,5,3,"minimalista"],
            ["dash-minimal-weather","weather",5,5,3,2,"minimalista"]]
}
for (const id of dashboardPresets) {
    const got = dashboardLayoutFor(id, 13, 8).map(w =>
        [w.uid, w.type, w.col, w.row, w.w, w.h, w.style])
    eq(got, expected[id], "geometria 13x8 " + id)
}
function assertNoOverlap(id, cols, rows, layout) {
    const cells = {}
    const uids = new Set()
    for (const w of layout) {
        if (uids.has(w.uid)) throw new Error(id + " uid duplicado")
        uids.add(w.uid)
        for (const k of ["col", "row", "w", "h"])
            if (!Number.isInteger(w[k]))
                throw new Error(id + " " + w.uid + " " + k + " nao inteiro")
        if (w.w <= 0 || w.h <= 0 || w.col < 0 || w.row < 0
                || w.col + w.w > cols || w.row + w.h > rows)
            throw new Error(id + " " + w.uid + " fora da grade "
                            + cols + "x" + rows + ": "
                            + JSON.stringify(w))
        for (let x = w.col; x < w.col + w.w; x++)
            for (let y = w.row; y < w.row + w.h; y++) {
                const key = x + "," + y
                if (cells[key])
                    throw new Error(id + " sobrepoe " + cells[key]
                                    + " x " + w.uid + " em " + key
                                    + " grade " + cols + "x" + rows)
                cells[key] = w.uid
            }
    }
}
// Aplica cada preset em cada grade real: desktopWidgets vira o
// layout, guardado do usuario intacto, sem sobreposicao.
const grids = [[13,8],[9,5],[11,6],[16,9],[20,10],[10,6],[14,8]]
for (const [cols, rows] of grids) {
    for (const id of dashboardPresets) {
        setDashboardPreset(id, cols, rows)
        eq(dashboardPreset, id, "preset aplicado " + id)
        eq(desktopWidgets, dashboardLayoutFor(id, cols, rows),
           "widgets aplicados " + id + " " + cols + "x" + rows)
        eq(dashboardLayout, desktopWidgets, "dashboardLayout " + id)
        eq(dashboardPreviousLayout, user,
           "guardado intacto " + id + " " + cols + "x" + rows)
        if (!desktopEnabled) throw new Error("desktop ligado " + id)
        assertNoOverlap(id, cols, rows, desktopWidgets)
        console.log("APLICOU " + id + " " + cols + "x" + rows + " "
            + desktopWidgets.map(w => w.uid + "@" + w.col + "," + w.row
                                 + " " + w.w + "x" + w.h).join(" "))
    }
    setDashboardPreset("", cols, rows)
    eq(desktopWidgets, user, "nenhum restaura " + cols + "x" + rows)
}
console.log("layouts-ok")
"""
        script = CONFIG_STATE_JS + config_functions_js() + body
        out = run_node(self, script)
        self.assertIn("layouts-ok", out)
        # 4 presets x 7 grades aplicados de verdade.
        self.assertEqual(out.count("APLICOU "), 28)


@unittest.skipUnless(shutil.which("node"), "node ausente")
class RightClickMenuInNode(unittest.TestCase):
    """Botao direito -> menu -> submenu Dashboards -> aplica,
    executando openMenu/menuItems/menuAction reais do Desktop.qml
    ligados ao setDashboardPreset real do Config.qml."""

    def test_right_click_flow_applies_each_dashboard(self):
        desktop_js = "\n".join(extract_from(DESKTOP, name) for name in (
            "cols", "rows", "openMenu", "menuItems", "menuAction"))
        body = r"""
// Estado e constantes reais do Desktop.qml (grade/menu).
const marginX = 28, topY = 76, cellW = 124, cellH = 104, gap = 14
const pitchX = cellW + gap, pitchY = cellH + gap
let menuOpen = false, menuEnteredOnce = false
let menuX = 0, menuY = 0, menuSection = "root", menuUid = ""
let editMode = false, removingUid = ""
const catalog = [], styles = []
const I18n = { tr: s => s }
const removeMenuTimer = { start() {} }
const wallpaperRandom = { running: false }
const Quickshell = { execDetached() {} }
function addWidget() {} function organize() {}
function updateWidget() { return false }
function tryPlace() { return false }
const root = { cols: cols, rows: rows }
const Config = {
    get dashboardPreset() { return dashboardPreset },
    get desktopWidgets() { return desktopWidgets },
    desktopEnabled: true, desktopIconsEnabled: false,
    desktopGridShow: false, desktopStyle: "vidro",
    sysDefaultTerminal: "kitty",
    setDashboardPreset: setDashboardPreset, set: set
}
__DESKTOP_FUNCTIONS__
eq([cols(1920), rows(1080)], [13, 8], "grade 1920x1080")
eq([cols(1366), rows(768)], [9, 5], "grade 1366x768")
const user = cloneValue(desktopWidgets)
function rightClickDashboards() {
    // O handler do MouseArea chama exatamente isto no botao direito.
    openMenu(300, 200, "")
    if (!menuOpen || menuSection !== "root")
        throw new Error("menu raiz nao abriu")
    const rootItems = menuItems()
    const entry = rootItems.find(i => i.action === "go-dashboards")
    if (!entry || entry.label !== "Dashboards")
        throw new Error("sem item Dashboards: "
                        + JSON.stringify(rootItems))
    menuAction(entry.action, 1920, 1080)
    if (!menuOpen || menuSection !== "dashboards")
        throw new Error("submenu nao abriu")
    return menuItems()
}
let items = rightClickDashboards()
eq(items.map(i => i.label),
   ["Voltar", "Clássico", "Terminal", "Música", "Minimalista",
    "Nenhum"], "itens do submenu")
eq(items.filter(i => i.check).map(i => i.action),
   ["dashboard:nenhum"], "check inicial em Nenhum")
const expectedUids = {
    classico: ["dash-classico-clock", "dash-classico-system",
               "dash-classico-fetch", "dash-classico-cmatrix",
               "dash-classico-media", "dash-classico-analyzer"],
    terminal: ["dash-terminal-fetch", "dash-terminal-cmatrix",
               "dash-terminal-htop", "dash-terminal-pipes"],
    musica: ["dash-musica-media", "dash-musica-clock",
             "dash-musica-analyzer"],
    minimal: ["dash-minimal-clock", "dash-minimal-weather"]
}
for (const id of ["classico", "terminal", "musica", "minimal"]) {
    items = rightClickDashboards()
    const item = items.find(i => i.action === "dashboard:" + id)
    if (!item) throw new Error("sem item " + id)
    menuAction(item.action, 1920, 1080)
    if (menuOpen) throw new Error("menu nao fechou em " + id)
    eq(dashboardPreset, id, "menu aplicou " + id)
    eq(desktopWidgets.map(w => w.uid), expectedUids[id],
       "widgets do menu " + id)
    eq(desktopWidgets, dashboardLayoutFor(id, 13, 8),
       "layout do menu " + id)
    eq(dashboardPreviousLayout, user, "guardado via menu " + id)
    items = rightClickDashboards()
    eq(items.filter(i => i.check).map(i => i.action),
       ["dashboard:" + id], "check unico em " + id)
    console.log("MENU APLICOU " + id + " -> "
                + desktopWidgets.map(w => w.uid).join(","))
    menuAction("go-root", 1920, 1080)
    eq(menuSection, "root", "voltar ao raiz")
    menuOpen = false
}
// Botao direito num widget (grade coberta) tambem chega no
// submenu: menu do widget -> Dashboards -> aplica.
openMenu(400, 300, "dash-minimal-clock")
eq(menuSection, "widget", "menu do widget")
items = menuItems()
const viaWidget = items.find(i => i.action === "go-dashboards")
if (!viaWidget) throw new Error("menu do widget sem Dashboards: "
                                + JSON.stringify(items))
menuAction(viaWidget.action, 1920, 1080)
eq(menuSection, "dashboards", "submenu via widget")
menuAction("dashboard:classico", 1920, 1080)
eq(dashboardPreset, "classico", "aplicou via widget")
eq(desktopWidgets.map(w => w.uid), expectedUids.classico,
   "widgets via widget")
console.log("MENU APLICOU classico via widget -> "
            + desktopWidgets.map(w => w.uid).join(","))
// Grade menor pela tela real do menu (1366x768 = 9x5).
items = rightClickDashboards()
menuAction("dashboard:terminal", 1366, 768)
eq(desktopWidgets, dashTerminalLayoutFor(9, 5), "menu 1366x768")
console.log("MENU APLICOU terminal 9x5 -> "
            + desktopWidgets.map(w => w.uid + "@" + w.col + "," + w.row
                                 + " " + w.w + "x" + w.h).join(" "))
// Nenhum pelo menu restaura o layout do usuario.
items = rightClickDashboards()
menuAction(items.find(i => i.action === "dashboard:nenhum").action,
           1920, 1080)
eq(dashboardPreset, "", "nenhum pelo menu")
eq(desktopWidgets, user, "nenhum restaura usuario")
eq(dashboardPreviousLayout, null, "guardado limpo")
items = rightClickDashboards()
eq(items.filter(i => i.check).map(i => i.action),
   ["dashboard:nenhum"], "check volta pra Nenhum")
console.log("menu-ok")
"""
        script = (CONFIG_STATE_JS + config_functions_js()
                  + body.replace("__DESKTOP_FUNCTIONS__", desktop_js))
        out = run_node(self, script)
        self.assertIn("menu-ok", out)
        self.assertEqual(out.count("MENU APLICOU "), 6)


if __name__ == "__main__":
    unittest.main()
