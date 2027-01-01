import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import "../../theme"
import "../../config"
import "../../components"
import "../../services"
import "desktopicons.js" as Icons

// Desktop estilo Pentad: widgets sobre o wallpaper em grade com encaixe,
// arrastar/redimensionar, menu de botao direito e estilos por widget.
// Camada Background: fica atras das janelas, nunca rouba clique de app.
Scope {
    id: root

    // ---- grade ----
    readonly property int marginX: 28
    readonly property int topY: 76
    readonly property int cellW: 124
    readonly property int cellH: 104
    readonly property int gap: 14
    readonly property int pitchX: cellW + gap
    readonly property int pitchY: cellH + gap
    function cols(screenW) { return Math.max(4, Math.floor((screenW - marginX * 2 + gap) / pitchX)) }
    function rows(screenH) { return Math.max(3, Math.floor((screenH - topY - marginX + gap) / pitchY)) }
    function cellX(col) { return marginX + col * pitchX }
    function cellY(row) { return topY + row * pitchY }
    function spanW(w) { return w * cellW + (w - 1) * gap }
    function spanH(h) { return h * cellH + (h - 1) * gap }

    property bool editMode: false
    property string dragUid: ""
    property string removingUid: ""
    // UIDs ja vistos: widget novo entra animado; salvar/mover/organizar
    // recria delegates sem reanimar os existentes (sem pulo coletivo).
    property var seenWidgetUids: ({})

    readonly property var catalog: [
        { type: "clock",    glyph: "\uf017", name: I18n.tr("Relógio"),    w: 3, h: 2 },
        { type: "weather",  glyph: "\uf0c2", name: I18n.tr("Clima"),      w: 2, h: 2 },
        { type: "media",    glyph: "\uf001", name: I18n.tr("Mídia"),      w: 3, h: 2 },
        { type: "system",   glyph: "\uf0e4", name: I18n.tr("Sistema"),    w: 2, h: 2 },
        { type: "calendar", glyph: "\uf073", name: I18n.tr("Calendário"), w: 2, h: 2 },
        { type: "notes",    glyph: "\uf249", name: I18n.tr("Notas"),      w: 2, h: 2 },
        { type: "analyzer", glyph: "\uf080", name: I18n.tr("Analisador"), w: 2, h: 1 },
        // Enfeite: fora da lista principal de adicionar, na
        // categoria propria. Fetch/htop nao sao tipos: sao modos
        // do widget Sistema (tiles|fetch|htop).
        { type: "cmatrix",  glyph: "\uf120", name: I18n.tr("Chuva Matrix"), w: 2, h: 2, cat: "enfeite" },
        { type: "pipes",    glyph: "\uf0e8", name: I18n.tr("Canos"),        w: 2, h: 2, cat: "enfeite" }
    ]
    readonly property var styles: [
        { id: "vidro",       name: I18n.tr("Vidro") },
        { id: "solido",      name: I18n.tr("Sólido") },
        { id: "minimalista", name: I18n.tr("Minimalista") },
        { id: "contorno",    name: I18n.tr("Contorno") },
        { id: "colorido",    name: I18n.tr("Colorido") }
    ]

    function clone(list) { return JSON.parse(JSON.stringify(list || [])) }
    function save(list) { Config.set("desktopWidgets", list) }
    function overlaps(list, uid, col, row, w, h) {
        for (const it of list) {
            if (it.uid === uid) continue
            if (col < it.col + it.w && col + w > it.col
                    && row < it.row + it.h && row + h > it.row) return true
        }
        return false
    }
    function findSpot(list, w, h, screenW, screenH) {
        for (let r = 0; r <= rows(screenH) - h; r++)
            for (let c = 0; c <= cols(screenW) - w; c++)
                if (!overlaps(list, "", c, r, w, h)) return { col: c, row: r }
        return null
    }
    function addWidget(type, screenW, screenH, nearX, nearY) {
        // fetch/htop antigos (IPC/scripts) viram Sistema no modo.
        let mode = ""
        if (type === "fetch" || type === "htop") { mode = type; type = "system" }
        const cat = catalog.find(c => c.type === type)
        if (!cat) return
        const w = mode === "htop" ? 4 : mode === "fetch" ? 3 : cat.w
        const h = mode === "htop" ? 3 : cat.h
        const list = clone(Config.desktopWidgets)
        // Nasce onde o usuario clicou com o direito, se couber;
        // senao primeira vaga livre.
        let spot = null
        if (nearX !== undefined && nearX > 0) {
            const c = Math.max(0, Math.min(cols(screenW) - w,
                Math.round((nearX - marginX) / pitchX)))
            const r = Math.max(0, Math.min(rows(screenH) - h,
                Math.round((nearY - topY) / pitchY)))
            if (!overlaps(list, "", c, r, w, h)) spot = { col: c, row: r }
        }
        if (!spot) spot = findSpot(list, w, h, screenW, screenH)
        if (!spot) return
        list.push({ uid: type + "-" + Date.now(), type: type,
                    col: spot.col, row: spot.row, w: w, h: h,
                    style: "padrao", text: "", mode: mode })
        save(list)
    }
    function removeWidget(uid) {
        save(clone(Config.desktopWidgets).filter(w => w.uid !== uid))
    }
    function updateWidget(uid, patch) {
        const list = clone(Config.desktopWidgets)
        const it = list.find(w => w.uid === uid)
        if (!it) return false
        for (const k in patch) it[k] = patch[k]
        save(list)
        return true
    }
    function tryPlace(uid, col, row, w, h, screenW, screenH) {
        col = Math.max(0, Math.min(cols(screenW) - w, col))
        row = Math.max(0, Math.min(rows(screenH) - h, row))
        if (overlaps(Config.desktopWidgets, uid, col, row, w, h)) return false
        return updateWidget(uid, { col: col, row: row, w: w, h: h })
    }
    function organize(screenW, screenH) {
        const list = clone(Config.desktopWidgets)
            .sort((a, b) => (a.row - b.row) || (a.col - b.col))
        const placed = []
        for (const it of list) {
            const spot = findSpot(placed, it.w, it.h, screenW, screenH)
            if (spot) { it.col = spot.col; it.row = spot.row }
            placed.push(it)
        }
        save(list)
    }
    function resetLayout() { save(clone(Config.desktopDefaultWidgets)) }

    // ---- icones da area de trabalho ----
    // Opt-in (Config.desktopIconsEnabled, padrao desligado): apps
    // fixados, pastas e arquivos em grade propria sobre o
    // wallpaper, na mesma janela dos widgets pra nao brigar por
    // clique com outra superficie Background. Modelo puro em
    // desktopicons.js; camada visual em DesktopIconLayer.qml.
    property bool iconPickerOpen: false
    property string selectedIconUid: ""
    property string renamingIconUid: ""
    property real pendingIconX: -1
    property real pendingIconY: -1
    property bool pickerLoaded: false
    onIconPickerOpenChanged: if (iconPickerOpen) pickerLoaded = true
    Timer { interval: 800
        running: root.pickerLoaded && !root.iconPickerOpen
        onTriggered: root.pickerLoaded = false }
    function iconByUid(uid) {
        return Config.desktopIcons.find(i => i.uid === uid) || null
    }
    function saveIcons(list) { Config.set("desktopIcons", list) }
    function iconScreenW() { return deskWin.width > 640 ? deskWin.width : 1920 }
    function iconScreenH() { return deskWin.height > 480 ? deskWin.height : 1080 }
    function addIcon(kind, ref, name, icon) {
        const existing = Config.desktopIcons.find(
            i => i.kind === kind && i.ref === ref)
        if (existing) {
            if (!Config.desktopIconsEnabled)
                Config.set("desktopIconsEnabled", true)
            root.selectedIconUid = existing.uid
            return true
        }
        const item = Icons.makeItemAt(Config.desktopIcons, kind, ref, name,
                                    icon, Date.now(), iconScreenW(),
                                    iconScreenH(), Config.desktopIconSize,
                                    Config.desktopIconSpacing,
                                    pendingIconX, pendingIconY)
        pendingIconX = -1; pendingIconY = -1
        if (!item) return false
        if (!Config.desktopIconsEnabled)
            Config.set("desktopIconsEnabled", true)
        saveIcons(clone(Config.desktopIcons).concat([item]))
        return true
    }
    function addAppIcon(entry) {
        if (entry) addIcon("app", entry.id, entry.name, entry.icon)
    }
    function addPathIcon(kind, path) {
        if (path) addIcon(kind, path, Icons.basename(path),
                          Icons.iconForPath(path, kind === "folder"))
    }
    function removeIcon(uid) {
        saveIcons(clone(Config.desktopIcons).filter(i => i.uid !== uid))
        if (root.selectedIconUid === uid)
            root.selectedIconUid = ""
    }
    function renameIcon(uid, name) {
        const clean = (name || "").trim()
        root.renamingIconUid = ""
        if (!clean) return
        const list = clone(Config.desktopIcons)
        const it = list.find(i => i.uid === uid)
        if (!it || it.name === clean) return
        it.name = clean
        saveIcons(list)
    }
    function openIcon(uid) {
        const it = iconByUid(uid)
        if (!it) return
        if (it.kind === "app") Config.launchApp(DesktopEntries.byId(it.ref))
        else Quickshell.execDetached(["xdg-open", it.ref])
    }
    function openIconLocation(uid) {
        const it = iconByUid(uid)
        if (it && it.kind !== "app")
            Quickshell.execDetached(["xdg-open", Icons.parentDir(it.ref)])
    }
    function dropIcon(uid, x, y) {
        const list = Config.desktopIconsSnap
            ? (() => { const c = Icons.nearestCell(x, y, iconScreenW(),
                        iconScreenH(), Config.desktopIconSize,
                        Config.desktopIconSpacing)
                       return Icons.placeAt(Config.desktopIcons, uid,
                        c.col, c.row, iconScreenW(), iconScreenH(),
                        Config.desktopIconSize,
                        Config.desktopIconSpacing) })()
            : Icons.placeFree(Config.desktopIcons, uid, x, y,
                              iconScreenW(), iconScreenH(),
                              Config.desktopIconSize,
                              Config.desktopIconSpacing)
        if (list) saveIcons(list)
    }
    function organizeIcons() {
        saveIcons(Icons.organize(Config.desktopIcons, iconScreenW(),
                                 iconScreenH(), Config.desktopIconSize,
                                 Config.desktopIconSpacing))
    }
    function setIconsSnap(on) {
        Config.set("desktopIconsSnap", on)
        if (on) saveIcons(Icons.snapAll(Config.desktopIcons,
                                        iconScreenW(), iconScreenH(),
                                        Config.desktopIconSize,
                                        Config.desktopIconSpacing))
    }
    Process {
        id: iconFolderPicker
        command: ["zenity", "--file-selection", "--directory",
                  "--title=" + I18n.tr("Escolher pasta"),
                  "--filename=" + Quickshell.env("HOME") + "/"]
        stdout: StdioCollector { onStreamFinished: {
            const d = text.trim()
            if (d) root.addPathIcon("folder", d) } }
    }
    Process {
        id: iconFilePicker
        command: ["zenity", "--file-selection", "--multiple",
                  "--separator=\n",
                  "--title=" + I18n.tr("Escolher arquivo"),
                  "--filename=" + Quickshell.env("HOME") + "/"]
        stdout: StdioCollector { onStreamFinished: {
            for (const f of text.split("\n"))
                if (f.trim()) root.addPathIcon("file", f.trim()) } }
    }

    // Persiste o layout padrao na primeira vez
    Connections {
        target: Config
        function onLoadedChanged() {
            if (Config.loaded && Config.data.desktopWidgets === undefined)
                root.save(root.clone(Config.desktopWidgets))
        }
    }

    IpcHandler {
        target: "sirius-desktop"
        function toggle() { Config.set("desktopEnabled", !Config.desktopEnabled) }
        // Dashboards: a grade real vem da janela do desktop
        // (Configuracoes nao conhece o tamanho da tela). Um dono
        // so no Config (dashboardPreset): cada toggle liga o seu
        // ou volta pro layout guardado; dashboard <id> seleciona
        // direto (classico|terminal|musica|minimal|nenhum).
        function home() { Config.setHomeEnabled(!Config.homeEnabled,
                              root.cols(deskWin.width > 640 ? deskWin.width : 1920),
                              root.rows(deskWin.height > 480 ? deskWin.height : 1080)) }
        function classico() { Config.setDashClassicoEnabled(
                              !Config.dashClassicoEnabled,
                              root.cols(deskWin.width > 640 ? deskWin.width : 1920),
                              root.rows(deskWin.height > 480 ? deskWin.height : 1080)) }
        function terminal() { Config.setDashTerminalEnabled(
                              !Config.dashTerminalEnabled,
                              root.cols(deskWin.width > 640 ? deskWin.width : 1920),
                              root.rows(deskWin.height > 480 ? deskWin.height : 1080)) }
        function musica() { Config.setMusicDashEnabled(!Config.musicDashEnabled,
                              root.cols(deskWin.width > 640 ? deskWin.width : 1920),
                              root.rows(deskWin.height > 480 ? deskWin.height : 1080)) }
        function dashminimal() { Config.setDashMinimalEnabled(
                              !Config.dashMinimalEnabled,
                              root.cols(deskWin.width > 640 ? deskWin.width : 1920),
                              root.rows(deskWin.height > 480 ? deskWin.height : 1080)) }
        function dashboard(id: string) { Config.setDashboardPreset(
                              id === "nenhum" ? "" : id,
                              root.cols(deskWin.width > 640 ? deskWin.width : 1920),
                              root.rows(deskWin.height > 480 ? deskWin.height : 1080)) }
        function edit() { root.editMode = !root.editMode }
        function menu() { root.openMenu(960, 420, "") }
        function add(type: string) { root.addWidget(type, 1920, 1080) }
        function organize() { root.organize(1920, 1080) }
        function style(id: string) { Config.set("desktopStyle", id) }
        function reset() { root.resetLayout() }
        function remove(uid: string) { root.removeWidget(uid) }
        function closemenu() { root.menuOpen = false }
        function icons() {
            Config.set("desktopIconsEnabled", !Config.desktopIconsEnabled)
        }
        function iconsAddApp() { root.iconPickerOpen = true }
        function iconsAddFolder() { iconFolderPicker.running = true }
        function iconsAddFile() { iconFilePicker.running = true }
        function iconsOrganize() { root.organizeIcons() }
        function iconsSnap() {
            root.setIconsSnap(!Config.desktopIconsSnap) }
    }

    // ---- menu de contexto ----
    property bool menuOpen: false
    property bool menuEnteredOnce: false
    property real menuX: 0
    property real menuY: 0
    property string menuSection: "root"
    property string menuUid: ""
    function openMenu(x, y, uid) {
        menuX = x; menuY = y; menuUid = uid || ""
        menuSection = uid ? "widget" : "root"
        menuOpen = true; menuEnteredOnce = true
    }
    function openIconMenu(x, y, uid) {
        menuX = x; menuY = y; menuUid = uid || ""
        menuSection = "icon"
        menuOpen = true; menuEnteredOnce = true
    }
    function menuItems() {
        const items = []
        if (menuSection === "root") {
            // Adicionar direto no menu raiz: nada de cacar submenu
            // pra por um app na area de trabalho.
            items.push({ label: I18n.tr("Adicionar aplicativo…"), glyph: "\uf067", action: "icons-add-app" })
            items.push({ label: I18n.tr("Adicionar pasta…"), glyph: "\uf07b", action: "icons-add-folder" })
            items.push({ label: I18n.tr("Adicionar arquivo…"), glyph: "\uf15b", action: "icons-add-file" })
            if (Config.desktopEnabled) {
                items.push({ label: I18n.tr("Adicionar widget"), glyph: "\uf067", action: "go-add" })
                items.push({ label: I18n.tr("Estilo dos widgets"), glyph: "\uf042", action: "go-style" })
                items.push({ label: I18n.tr("Dashboards"), glyph: "\uf009", action: "go-dashboards" })
                items.push({ label: editMode ? I18n.tr("Concluir edição")
                                             : I18n.tr("Editar widgets"),
                             glyph: "\uf044", action: "edit" })
                items.push({ label: I18n.tr("Organizar widgets"), glyph: "\uf00a", action: "organize" })
                items.push({ label: I18n.tr("Mostrar grade"), glyph: "\uf00a",
                             action: "grid", check: Config.desktopGridShow })
            }
            items.push({ label: I18n.tr("Ícones da área de trabalho"), glyph: "\uf009", action: "go-icons" })
            items.push({ label: I18n.tr("Wallpaper aleatório"), glyph: "\uf074", action: "wallpaper-random" })
            items.push({ label: I18n.tr("Trocar wallpaper…"), glyph: "\uf03e", action: "wallpaper-settings" })
            items.push({ label: I18n.tr("Abrir terminal"), glyph: "\uf120", action: "terminal" })
            items.push({ label: I18n.tr("Configurações"), glyph: "\uf013", action: "settings" })
            if (Config.desktopEnabled)
                items.push({ label: I18n.tr("Ocultar widgets"), glyph: "\uf070", action: "hide" })
        } else if (menuSection === "dashboards") {
            items.push({ label: I18n.tr("Voltar"), glyph: "\uf053", action: "go-root" })
            items.push({ label: I18n.tr("Clássico"), glyph: "\uf015",
                         action: "dashboard:classico",
                         check: Config.dashboardPreset === "classico" })
            items.push({ label: I18n.tr("Terminal"), glyph: "\uf120",
                         action: "dashboard:terminal",
                         check: Config.dashboardPreset === "terminal" })
            items.push({ label: I18n.tr("Música"), glyph: "\uf001",
                         action: "dashboard:musica",
                         check: Config.dashboardPreset === "musica" })
            items.push({ label: I18n.tr("Minimalista"), glyph: "\uf017",
                         action: "dashboard:minimal",
                         check: Config.dashboardPreset === "minimal" })
            items.push({ label: I18n.tr("Nenhum"), glyph: "\uf05e",
                         action: "dashboard:nenhum",
                         check: Config.dashboardPreset === "" })
        } else if (menuSection === "add") {
            items.push({ label: I18n.tr("Voltar"), glyph: "\uf053", action: "go-root" })
            for (const c of catalog)
                if (c.cat !== "enfeite")
                    items.push({ label: c.name, glyph: c.glyph, action: "add:" + c.type })
            items.push({ label: I18n.tr("Enfeite"), glyph: "\uf1fc", action: "go-add-enfeite" })
        } else if (menuSection === "add-enfeite") {
            items.push({ label: I18n.tr("Voltar"), glyph: "\uf053", action: "go-add" })
            for (const c of catalog)
                if (c.cat === "enfeite")
                    items.push({ label: c.name, glyph: c.glyph, action: "add:" + c.type })
        } else if (menuSection === "style") {
            items.push({ label: I18n.tr("Voltar"), glyph: "\uf053", action: "go-root" })
            for (const s of styles)
                items.push({ label: s.name, glyph: "\uf042", action: "style:" + s.id,
                             check: Config.desktopStyle === s.id })
        } else if (menuSection === "widget") {
            // Dashboards tambem daqui: preset que cobre a grade
            // toda (Terminal) nao deixa vazio pra clicar com o
            // botao direito, e o seletor nao pode ficar preso.
            items.push({ label: I18n.tr("Dashboards"), glyph: "\uf009", action: "go-dashboards" })
            const menuWidget = Config.desktopWidgets.find(w => w.uid === menuUid)
            if (menuWidget && menuWidget.type === "system")
                items.push({ label: I18n.tr("Modo do Sistema"), glyph: "\uf0e4", action: "go-widget-mode" })
            items.push({ label: I18n.tr("Estilo deste widget"), glyph: "\uf042", action: "go-widget-style" })
            items.push({ label: I18n.tr("Tamanho"), glyph: "\uf065", action: "go-widget-size" })
            items.push({ label: I18n.tr("Duplicar"), glyph: "\uf0c5", action: "duplicate" })
            items.push({ label: I18n.tr("Remover widget"), glyph: "\uf1f8", action: "remove" })
        } else if (menuSection === "widget-mode") {
            items.push({ label: I18n.tr("Voltar"), glyph: "\uf053", action: "go-widget" })
            const curMode = (Config.desktopWidgets.find(w => w.uid === menuUid) || {}).mode || "tiles"
            items.push({ label: I18n.tr("Tiles"), glyph: "\uf0e4",
                         action: "wmode:tiles", check: curMode === "tiles" || curMode === "" })
            items.push({ label: I18n.tr("Fetch do sistema"), glyph: "\uf05a",
                         action: "wmode:fetch", check: curMode === "fetch" })
            items.push({ label: "htop", glyph: "\uf0c9",
                         action: "wmode:htop", check: curMode === "htop" })
        } else if (menuSection === "widget-style") {
            items.push({ label: I18n.tr("Voltar"), glyph: "\uf053", action: "go-widget" })
            const cur = (Config.desktopWidgets.find(w => w.uid === menuUid) || {}).style
            items.push({ label: I18n.tr("Padrão"), glyph: "\uf042",
                         action: "wstyle:padrao", check: cur === "padrao" })
            for (const s of styles)
                items.push({ label: s.name, glyph: "\uf042", action: "wstyle:" + s.id,
                             check: cur === s.id })
        } else if (menuSection === "widget-size") {
            items.push({ label: I18n.tr("Voltar"), glyph: "\uf053", action: "go-widget" })
            const sizes = [[2,1],[2,2],[3,1],[3,2],[3,3],[4,2],[4,3],[5,2],[5,3]]
            const cur = Config.desktopWidgets.find(w => w.uid === menuUid)
            for (const sz of sizes)
                items.push({ label: sz[0] + " × " + sz[1], glyph: "\uf065",
                             action: "wsize:" + sz[0] + "x" + sz[1],
                             check: cur && cur.w === sz[0] && cur.h === sz[1] })
        } else if (menuSection === "icons") {
            items.push({ label: I18n.tr("Voltar"), glyph: "\uf053", action: "go-root" })
            items.push({ label: I18n.tr("Adicionar aplicativo…"), glyph: "\uf067", action: "icons-add-app" })
            items.push({ label: I18n.tr("Adicionar pasta…"), glyph: "\uf07b", action: "icons-add-folder" })
            items.push({ label: I18n.tr("Adicionar arquivo…"), glyph: "\uf15b", action: "icons-add-file" })
            items.push({ label: I18n.tr("Mostrar ícones"), glyph: "\uf06e",
                         action: "icons-toggle",
                         check: Config.desktopIconsEnabled })
            items.push({ label: I18n.tr("Alinhar ícones à grade"), glyph: "\uf00a",
                         action: "icons-snap",
                         check: Config.desktopIconsSnap })
            items.push({ label: I18n.tr("Tamanho dos ícones"), glyph: "\uf065", action: "go-icon-size" })
            items.push({ label: I18n.tr("Organizar ícones"), glyph: "\uf0dc", action: "icons-organize" })
            if (Config.desktopIconsEnabled)
                items.push({ label: I18n.tr("Ocultar ícones"), glyph: "\uf070", action: "icons-toggle" })
        } else if (menuSection === "icon-size") {
            items.push({ label: I18n.tr("Voltar"), glyph: "\uf053", action: "go-icons" })
            const sizes = [[32, I18n.tr("Pequeno")], [48, I18n.tr("Médio")],
                           [64, I18n.tr("Grande")], [96, I18n.tr("Enorme")]]
            for (const sz of sizes)
                items.push({ label: sz[1], glyph: "\uf065",
                             action: "iconsize:" + sz[0],
                             check: Config.desktopIconSize === sz[0] })
        } else if (menuSection === "icon") {
            const it = iconByUid(menuUid)
            items.push({ label: I18n.tr("Abrir"), glyph: "\uf04b", action: "icon-open" })
            if (it && it.kind !== "app")
                items.push({ label: I18n.tr("Abrir local do arquivo"), glyph: "\uf07b", action: "icon-location" })
            items.push({ label: I18n.tr("Renomear"), glyph: "\uf044", action: "icon-rename" })
            items.push({ label: I18n.tr("Organizar ícones"), glyph: "\uf0dc", action: "icons-organize" })
            items.push({ label: I18n.tr("Ocultar ícones"), glyph: "\uf070", action: "icons-toggle" })
            items.push({ label: I18n.tr("Remover da área de trabalho"), glyph: "\uf1f8", action: "icon-remove" })
        }
        return items
    }
    function menuAction(action, screenW, screenH) {
        if (action === "go-add") { menuSection = "add"; return }
        if (action === "go-add-enfeite") { menuSection = "add-enfeite"; return }
        if (action === "go-style") { menuSection = "style"; return }
        if (action === "go-dashboards") { menuSection = "dashboards"; return }
        if (action === "go-root") { menuSection = "root"; return }
        if (action === "go-widget") { menuSection = "widget"; return }
        if (action === "go-widget-style") { menuSection = "widget-style"; return }
        if (action === "go-widget-mode") { menuSection = "widget-mode"; return }
        if (action === "go-widget-size") { menuSection = "widget-size"; return }
        if (action === "go-icons") { menuSection = "icons"; return }
        if (action === "go-icon-size") { menuSection = "icon-size"; return }
        menuOpen = false
        if (action.startsWith("dashboard:")) {
            const id = action.slice(10)
            Config.setDashboardPreset(id === "nenhum" ? "" : id,
                                      root.cols(screenW),
                                      root.rows(screenH))
        }
        else if (action.startsWith("add:"))
            addWidget(action.slice(4), screenW, screenH, menuX, menuY)
        else if (action.startsWith("style:")) Config.set("desktopStyle", action.slice(6))
        else if (action.startsWith("wmode:"))
            updateWidget(menuUid, { mode: action.slice(6) === "tiles" ? "" : action.slice(6) })
        else if (action.startsWith("wstyle:"))
            updateWidget(menuUid, { style: action.slice(7) })
        else if (action.startsWith("wsize:")) {
            const p = action.slice(6).split("x").map(Number)
            const cur = Config.desktopWidgets.find(w => w.uid === menuUid)
            if (cur) tryPlace(menuUid, cur.col, cur.row, p[0], p[1], screenW, screenH)
        }
        else if (action === "edit") editMode = !editMode
        else if (action === "organize") organize(screenW, screenH)
        else if (action === "grid")
            Config.set("desktopGridShow", !Config.desktopGridShow)
        else if (action === "wallpaper-random") wallpaperRandom.running = true
        else if (action === "wallpaper-settings")
            Quickshell.execDetached(["qs", "-c", "sirius-shell", "ipc",
                                     "call", "sirius", "panel", "tema"])
        else if (action === "terminal") Quickshell.execDetached(
            ["gio", "launch", Config.sysDefaultTerminal])
        else if (action === "settings")
            Quickshell.execDetached(["qs", "-c", "sirius-shell", "ipc",
                                     "call", "sirius", "settings"])
        else if (action === "hide") Config.set("desktopEnabled", false)
        else if (action === "icons-add-app") {
            pendingIconX = menuX; pendingIconY = menuY
            iconPickerOpen = true
        }
        else if (action === "icons-add-folder") {
            pendingIconX = menuX; pendingIconY = menuY
            iconFolderPicker.running = true
        }
        else if (action === "icons-add-file") {
            pendingIconX = menuX; pendingIconY = menuY
            iconFilePicker.running = true
        }
        else if (action === "icons-toggle")
            Config.set("desktopIconsEnabled", !Config.desktopIconsEnabled)
        else if (action === "icons-snap") setIconsSnap(!Config.desktopIconsSnap)
        else if (action === "icons-organize") organizeIcons()
        else if (action.startsWith("iconsize:"))
            Config.set("desktopIconSize", Number(action.slice(9)))
        else if (action === "icon-open") openIcon(menuUid)
        else if (action === "icon-location") openIconLocation(menuUid)
        else if (action === "icon-rename") {
            root.renamingIconUid = menuUid
        }
        else if (action === "icon-remove") removeIcon(menuUid)
        else if (action === "remove") {
            removingUid = menuUid; removeMenuTimer.start()
        }
        else if (action === "duplicate") {
            const cur = Config.desktopWidgets.find(w => w.uid === menuUid)
            if (cur) {
                const list = clone(Config.desktopWidgets)
                const spot = findSpot(list, cur.w, cur.h, screenW, screenH)
                if (spot) {
                    const copy = clone([cur])[0]
                    copy.uid = cur.type + "-" + Date.now()
                    copy.col = spot.col; copy.row = spot.row
                    list.push(copy); save(list)
                }
            }
        }
    }
    Timer { id: removeMenuTimer; interval: Math.max(1, Motion.exit)
        onTriggered: { root.removeWidget(root.removingUid); root.removingUid = "" } }
    Process {
        id: wallpaperRandom
        command: ["sh", "-c",
            "find \"$1\" -type f "
            + "\\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \\) "
            + "| shuf -n 1", "sh", Config.wallpaperDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim()
                if (p) { Config.set("wallpaper", p); Wallpaper.set(p) }
            }
        }
    }

    // ================= camada dos widgets =================
    PanelWindow {
        id: deskWin
        visible: Config.desktopEnabled || Config.desktopIconsEnabled
                 || desk.opacity > 0.01
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: Config.panelBlur
            && Config.desktopWidgets.length > 0
            ? "sirius:desktop" : "siriusnoblur:desktop"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        color: "transparent"

        Item {
            id: desk
            anchors.fill: parent
            enabled: Config.desktopEnabled || Config.desktopIconsEnabled
            opacity: Config.desktopEnabled || Config.desktopIconsEnabled
                     ? 1 : 0
            transform: Translate { y: Config.desktopEnabled
                                       || Config.desktopIconsEnabled
                                       ? 0 : Motion.itemShift
                Behavior on y { NumberAnimation {
                    duration: Config.desktopEnabled
                              || Config.desktopIconsEnabled
                              ? Motion.enter : Motion.exit
                    easing.type: Config.desktopEnabled
                                 || Config.desktopIconsEnabled
                                 ? Motion.easeSettle : Motion.easeExit } } }
            Behavior on opacity { NumberAnimation {
                duration: Config.desktopEnabled
                          || Config.desktopIconsEnabled
                          ? Motion.enter : Motion.exit
                easing.type: Config.desktopEnabled
                             || Config.desktopIconsEnabled
                             ? Motion.easeOut : Motion.easeExit } }
            // Icone selecionado: Enter abre, Delete tira da area de
            // trabalho (nunca apaga arquivo). So com a janela do
            // desktop focada (clique no vazio/icone) e fora do rename.
            Shortcut { sequence: "Return"
                enabled: Config.desktopIconsEnabled
                         && root.selectedIconUid !== ""
                         && root.renamingIconUid === ""
                onActivated: root.openIcon(root.selectedIconUid) }
            Shortcut { sequence: "Delete"
                enabled: Config.desktopIconsEnabled
                         && root.selectedIconUid !== ""
                         && root.renamingIconUid === ""
                onActivated: root.removeIcon(root.selectedIconUid) }

            // Clique no vazio: direito abre menu, esquerdo sai da edicao
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton)
                        root.openMenu(mouse.x, mouse.y, "")
                    else {
                        if (root.editMode) root.editMode = false
                        root.selectedIconUid = ""
                    }
                }
            }

            // Grade (pontos nos encaixes) ao editar/arrastar
            Canvas {
                id: gridCanvas
                anchors.fill: parent
                visible: opacity > 0.01
                opacity: Config.desktopEnabled
                         && (root.editMode || root.dragUid !== ""
                             || root.menuOpen
                             || Config.desktopGridShow) ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                onWidthChanged: if (opacity > 0.01) requestPaint()
                onHeightChanged: if (opacity > 0.01) requestPaint()
                onOpacityChanged: if (opacity > 0.01) requestPaint()
                onPaint: {
                    // Grade invisivel nao pinta canvas fullscreen:
                    // o backing store so nasce editando/arrastando.
                    if (opacity <= 0.01) return
                    const ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.strokeStyle = Design.veil(0.28)
                    ctx.lineWidth = 1
                    const cs = root.cols(width), rs = root.rows(height)
                    for (let c = 0; c < cs; c++)
                        for (let r = 0; r < rs; r++) {
                            ctx.beginPath()
                            ctx.rect(root.cellX(c), root.cellY(r),
                                          root.cellW, root.cellH)
                            ctx.stroke()
                        }
                }
            }

            Repeater {
                model: Config.desktopEnabled ? Config.desktopWidgets : []
                delegate: Item {
                    id: holder
                    required property var modelData
                    required property int index
                    property bool dragging: false
                    property bool entered: root.seenWidgetUids[modelData.uid] === true
                    property int entranceDelay: entered ? 0
                        : Math.min(index, 7) * Motion.stagger
                    Timer { interval: holder.entranceDelay + Motion.content + 50
                        running: holder.entranceDelay > 0
                        onTriggered: holder.entranceDelay = 0 }
                    property bool placed: false
                    property bool localRemoving: false
                    readonly property bool removing: localRemoving || root.removingUid === modelData.uid
                    property bool resizing: false
                    property real pressGX: 0
                    property real pressGY: 0
                    property real origX: 0
                    property real origY: 0
                    property int origW: modelData.w
                    property int origH: modelData.h
                    z: dragging || resizing ? 10 : 1
                    scale: removing ? Motion.exitScale
                        : !entered ? Motion.revealScale
                        : dragging ? Motion.cardHoverScale : 1
                    Behavior on scale { SequentialAnimation {
                        PauseAnimation { duration: holder.removing || holder.dragging
                            ? 0 : holder.entranceDelay }
                        NumberAnimation { duration: holder.removing ? Motion.exit
                                : holder.dragging ? Motion.hover : Motion.content
                            easing.type: holder.removing ? Motion.easeExit : Motion.easeSettle } } }
                    transform: Translate { y: holder.entered && !holder.removing ? 0 : Motion.itemShift
                        Behavior on y { SequentialAnimation {
                            PauseAnimation { duration: holder.removing
                                ? 0 : holder.entranceDelay }
                            NumberAnimation { duration: holder.removing ? Motion.exit : Motion.content
                                easing.type: holder.removing ? Motion.easeExit : Motion.easeSettle } } } }
                    Behavior on x { enabled: holder.placed && !holder.dragging
                        NumberAnimation { duration: Motion.content
                            easing.type: Motion.easeSettle } }
                    Behavior on y { enabled: holder.placed && !holder.dragging
                        NumberAnimation { duration: Motion.content
                            easing.type: Motion.easeSettle } }
                    Behavior on width { enabled: holder.placed && !holder.resizing
                        NumberAnimation { duration: Motion.content
                            easing.type: Motion.easeSettle } }
                    Behavior on height { enabled: holder.placed && !holder.resizing
                        NumberAnimation { duration: Motion.content
                            easing.type: Motion.easeSettle } }
                    function sync() {
                        x = root.cellX(modelData.col)
                        y = root.cellY(modelData.row)
                        width = root.spanW(modelData.w)
                        height = root.spanH(modelData.h)
                    }
                    Component.onCompleted: {
                        sync()
                        root.seenWidgetUids[modelData.uid] = true
                        entered = true
                        Qt.callLater(() => holder.placed = true)
                    }
                    // Remocao suave: so este widget anima a saida; os
                    // outros nem se mexem (sem reflow, sem salto).
                    opacity: removing || !entered ? 0 : 1
                    Behavior on opacity { SequentialAnimation {
                        PauseAnimation { duration: holder.removing
                            ? 0 : holder.entranceDelay }
                        NumberAnimation { duration: holder.removing ? Motion.exit : Motion.content
                            easing.type: holder.removing ? Motion.easeExit : Motion.easeOut } } }
                    Timer { id: removeTimer; interval: Math.max(1, Motion.exit)
                        onTriggered: root.removeWidget(holder.modelData.uid) }

                    DesktopWidget {
                        anchors.fill: parent
                        uid: holder.modelData.uid
                        type: holder.modelData.type
                        mode: holder.modelData.mode || ""
                        editMode: root.editMode
                        noteText: holder.modelData.text || ""
                        styleId: holder.modelData.style
                                 && holder.modelData.style !== "padrao"
                            ? holder.modelData.style : Config.desktopStyle
                        onNoteEdited: text => {
                            if (text !== (holder.modelData.text || ""))
                                root.updateWidget(holder.modelData.uid,
                                                  { text: text })
                        }
                        onContextMenu: (mx, my) => {
                            const p = mapToItem(desk, mx, my)
                            root.openMenu(p.x, p.y, holder.modelData.uid)
                        }
                        onDragPressed: (mx, my) => {
                            const p = mapToItem(desk, mx, my)
                            holder.pressGX = p.x; holder.pressGY = p.y
                            holder.origX = holder.x; holder.origY = holder.y
                        }
                        onDragMoved: (mx, my) => {
                            const p = mapToItem(desk, mx, my)
                            const dx = p.x - holder.pressGX
                            const dy = p.y - holder.pressGY
                            if (!holder.dragging
                                    && Math.abs(dx) + Math.abs(dy) < 7) return
                            holder.dragging = true
                            root.dragUid = holder.modelData.uid
                            holder.x = holder.origX + dx
                            holder.y = holder.origY + dy
                        }
                        onDragReleased: {
                            if (!holder.dragging) return
                            holder.dragging = false
                            root.dragUid = ""
                            const col = Math.round(
                                (holder.x - root.marginX) / root.pitchX)
                            const row = Math.round(
                                (holder.y - root.topY) / root.pitchY)
                            if (!root.tryPlace(holder.modelData.uid, col, row,
                                    holder.modelData.w, holder.modelData.h,
                                    desk.width, desk.height))
                                holder.sync()
                        }
                    }

                    // Remover (modo edicao)
                    Rectangle {
                        visible: opacity > 0.01
                        opacity: root.editMode ? 1 : 0
                        scale: removeMa.pressed ? Motion.pressScale
                            : root.editMode ? 1 : Motion.exitScale
                        Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                        Behavior on scale { NumberAnimation { duration: removeMa.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeSettle } }
                        width: 24; height: 24; radius: 12; z: 20
                        anchors.right: parent.right; anchors.top: parent.top
                        anchors.rightMargin: -8; anchors.topMargin: -8
                        color: Design.danger
                        Icon { glyph: "\uf00d"; anchors.centerIn: parent
                               color: "#ffffff"; font.pixelSize: 11 }
                        MouseArea { id: removeMa; anchors.fill: parent
                            enabled: root.editMode
                            onClicked: { holder.localRemoving = true; removeTimer.start() } }
                    }
                    // Redimensionar (canto inferior direito)
                    Item {
                        width: 30; height: 30; z: 20
                        anchors.right: parent.right; anchors.bottom: parent.bottom
                        opacity: root.editMode || resizeArea.containsMouse ? 1 : 0
                        scale: resizeArea.pressed ? Motion.pressScale
                            : root.editMode || resizeArea.containsMouse ? 1 : Motion.exitScale
                        Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                        Behavior on scale { NumberAnimation { duration: resizeArea.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeSettle } }
                        Icon { glyph: "\uf065"; anchors.centerIn: parent
                               color: Design.muted; font.pixelSize: 12
                               rotation: 90 }
                        MouseArea {
                            id: resizeArea
                            anchors.fill: parent; hoverEnabled: true
                            property real startGX: 0
                            property real startGY: 0
                            onPressed: mouse => {
                                const p = mapToItem(desk, mouse.x, mouse.y)
                                startGX = p.x; startGY = p.y
                                holder.origW = holder.modelData.w
                                holder.origH = holder.modelData.h
                                holder.resizing = true
                                root.dragUid = holder.modelData.uid
                            }
                            onPositionChanged: mouse => {
                                if (!holder.resizing) return
                                const p = mapToItem(desk, mouse.x, mouse.y)
                                const w = Math.max(1, Math.min(6,
                                    holder.origW + Math.round(
                                        (p.x - startGX) / root.pitchX)))
                                const h = Math.max(1, Math.min(4,
                                    holder.origH + Math.round(
                                        (p.y - startGY) / root.pitchY)))
                                holder.width = root.spanW(w)
                                holder.height = root.spanH(h)
                                holder.origW = w; holder.origH = h
                                startGX = p.x; startGY = p.y
                            }
                            onReleased: {
                                holder.resizing = false
                                root.dragUid = ""
                                if (!root.tryPlace(holder.modelData.uid,
                                        holder.modelData.col,
                                        holder.modelData.row,
                                        holder.origW, holder.origH,
                                        desk.width, desk.height))
                                    holder.sync()
                            }
                        }
                    }
                }
            }

            // Icones sobre os widgets. Componente direto, sem
            // Loader: com Loader a camada nao instanciava e os
            // icones gravados ficavam invisiveis.
            // Icones inline: o componente separado instanciava
            // delegates com tamanho zero e os icones gravados
            // ficavam invisiveis.
            Repeater {
                model: Config.desktopIconsEnabled ? Config.desktopIcons : []
                delegate: Item {
                    id: iconHolder
                    required property var modelData
                    required property int index
                    property bool dragging: false
                    property real dragX: 0
                    property real dragY: 0
                    property real pressX: 0
                    property real pressY: 0
                    readonly property real targetX: Config.desktopIconsSnap
                        ? Icons.cellX(modelData.col || 0,
                                      Config.desktopIconSize,
                                      Config.desktopIconSpacing)
                        : (modelData.x || 0)
                    readonly property real targetY: Config.desktopIconsSnap
                        ? Icons.cellY(modelData.row || 0,
                                      Config.desktopIconSize,
                                      Config.desktopIconSpacing)
                        : (modelData.y || 0)
                    x: dragging ? dragX : targetX
                    y: dragging ? dragY : targetY
                    width: Icons.cellW(Config.desktopIconSize)
                    height: Icons.cellH(Config.desktopIconSize)
                    z: dragging ? 15 : 5
                    Rectangle {
                        anchors.fill: parent
                        radius: Design.radiusMd
                        color: root.selectedIconUid === iconHolder.modelData.uid
                            ? Qt.rgba(Theme.primary.r, Theme.primary.g,
                                      Theme.primary.b, 0.30)
                            : iconArea.containsMouse ? Design.veil(0.10)
                                                     : "transparent"
                    }
                    Image {
                        width: Config.desktopIconSize
                        height: Config.desktopIconSize
                        anchors.top: parent.top; anchors.topMargin: 6
                        anchors.horizontalCenter: parent.horizontalCenter
                        source: Quickshell.iconPath(
                            iconHolder.modelData.icon || "",
                            iconHolder.modelData.kind === "folder" ? "folder"
                            : iconHolder.modelData.kind === "file"
                                ? "text-x-generic"
                                : "application-x-executable")
                        sourceSize.width: Config.desktopIconSize * 2
                        sourceSize.height: Config.desktopIconSize * 2
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                    }
                    Label {
                        visible: root.renamingIconUid !== iconHolder.modelData.uid
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 2
                        anchors.left: parent.left; anchors.right: parent.right
                        anchors.leftMargin: 4; anchors.rightMargin: 4
                        text: iconHolder.modelData.name || ""
                        color: "#ffffff"
                        style: Text.Raised
                        styleColor: Qt.rgba(0, 0, 0, 0.65)
                        font.pixelSize: Design.textCaption
                        font.weight: Design.weightLabel
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                    TextInput {
                        visible: root.renamingIconUid === iconHolder.modelData.uid
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 2
                        anchors.left: parent.left; anchors.right: parent.right
                        text: iconHolder.modelData.name || ""
                        color: Design.ink
                        font.family: Config.fontFamily
                        font.pixelSize: Design.textCaption
                        horizontalAlignment: Text.AlignHCenter
                        selectByMouse: true
                        onVisibleChanged: if (visible) {
                            text = iconHolder.modelData.name || ""
                            forceActiveFocus(); selectAll()
                        }
                        Keys.onReturnPressed: root.renameIcon(
                            iconHolder.modelData.uid, text)
                        Keys.onEnterPressed: root.renameIcon(
                            iconHolder.modelData.uid, text)
                        Keys.onEscapePressed: root.renamingIconUid = ""
                    }
                    MouseArea {
                        id: iconArea
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        hoverEnabled: true
                        enabled: root.renamingIconUid !== iconHolder.modelData.uid
                        onPressed: mouse => {
                            root.selectedIconUid = iconHolder.modelData.uid
                            const p = mapToItem(desk, mouse.x, mouse.y)
                            iconHolder.pressX = p.x; iconHolder.pressY = p.y
                            iconHolder.dragX = iconHolder.x
                            iconHolder.dragY = iconHolder.y
                        }
                        onPositionChanged: mouse => {
                            if (!pressed
                                    || (pressedButtons & Qt.LeftButton) === 0)
                                return
                            const p = mapToItem(desk, mouse.x, mouse.y)
                            const dx = p.x - iconHolder.pressX
                            const dy = p.y - iconHolder.pressY
                            if (!iconHolder.dragging
                                    && Math.abs(dx) + Math.abs(dy) < 7) return
                            iconHolder.dragging = true
                            iconHolder.dragX = iconHolder.targetX + dx
                            iconHolder.dragY = iconHolder.targetY + dy
                        }
                        onReleased: {
                            if (!iconHolder.dragging) return
                            iconHolder.dragging = false
                            root.dropIcon(iconHolder.modelData.uid,
                                          iconHolder.dragX, iconHolder.dragY)
                        }
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) {
                                const p = mapToItem(desk, mouse.x, mouse.y)
                                root.openIconMenu(p.x, p.y,
                                                  iconHolder.modelData.uid)
                            }
                        }
                        onDoubleClicked: mouse => {
                            if (mouse.button === Qt.LeftButton)
                                root.openIcon(iconHolder.modelData.uid)
                        }
                    }
                }
            }
        }
    }

    // ================= menu de contexto =================
    PanelWindow {
        id: menuWin
        visible: root.menuOpen || root.iconPickerOpen
                 || menuCard.opacity > 0.01
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: Config.panelBlur ? "sirius:desktop-menu"
                                                  : "desktop-menu-noblur"
        WlrLayershell.keyboardFocus: root.menuOpen || root.iconPickerOpen
                                     ? WlrKeyboardFocus.Exclusive
                                     : WlrKeyboardFocus.None
        color: "transparent"
        Shortcut { sequence: "Escape"
            enabled: root.menuOpen || root.iconPickerOpen
            onActivated: { root.menuOpen = false
                           root.iconPickerOpen = false } }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: { root.menuOpen = false
                         root.iconPickerOpen = false }
        }
        Rectangle {
            id: menuCard
            width: 268
            height: menuCol.height + Design.space8 * 2
            Behavior on height { NumberAnimation { duration: Motion.content
                easing.type: Motion.easeSettle } }
            radius: Design.radiusLg
            color: Theme.panelColor
            x: Math.max(8, Math.min(root.menuX, menuWin.width - width - 8))
            y: Math.max(8, Math.min(root.menuY, menuWin.height - height - 8))
            opacity: root.menuOpen ? 1 : 0
            scale: root.menuOpen ? 1
                : (root.menuEnteredOnce ? Motion.exitScale : Motion.revealScale)
            transformOrigin: Item.TopLeft
            transform: Translate { y: root.menuOpen ? 0
                : (root.menuEnteredOnce ? Motion.exitShift : Motion.revealShift)
                Behavior on y { NumberAnimation {
                    duration: root.menuOpen ? Motion.enter : Motion.exit
                    easing.type: root.menuOpen ? Motion.easeReveal : Motion.easeExit
                    easing.overshoot: root.menuOpen ? Motion.overshoot : 0 } } }
            Behavior on opacity { NumberAnimation {
                duration: root.menuOpen ? Motion.enter : Motion.exit
                easing.type: root.menuOpen ? Motion.easeOut : Motion.easeExit } }
            Behavior on scale { NumberAnimation {
                duration: root.menuOpen ? Motion.enter : Motion.exit
                easing.type: root.menuOpen ? Motion.easeReveal : Motion.easeExit
                easing.overshoot: root.menuOpen ? Motion.overshoot : 0 } }
            MouseArea { anchors.fill: parent; enabled: root.menuOpen } // engole clique dentro
            Column {
                id: menuCol
                anchors.left: parent.left; anchors.right: parent.right
                anchors.top: parent.top; anchors.margins: Design.space8
                spacing: 2
                Repeater {
                    model: root.menuItems()
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        width: menuCol.width; height: 38
                        radius: Design.radiusSm
                        color: itemArea.containsMouse ? Design.hoverBg
                                                     : "transparent"
                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                        property bool entered: false
                        Component.onCompleted: entered = true
                        opacity: entered && root.menuOpen ? 1 : 0
                        scale: itemArea.pressed ? Motion.rowPressScale : 1
                        transform: Translate { x: entered && root.menuOpen ? 0 : -Motion.itemShift
                            Behavior on x { SequentialAnimation {
                                PauseAnimation { duration: entered && root.menuOpen
                                    ? Math.min(index, 7) * Motion.stagger : 0 }
                                NumberAnimation { duration: root.menuOpen ? Motion.content : Motion.exit
                                    easing.type: Motion.easeSettle } } } }
                        Behavior on opacity { SequentialAnimation {
                            PauseAnimation { duration: entered && root.menuOpen
                                ? Math.min(index, 7) * Motion.stagger : 0 }
                            NumberAnimation { duration: root.menuOpen ? Motion.content : Motion.exit
                                easing.type: Motion.easeOut } } }
                        Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: Design.space12
                            anchors.rightMargin: Design.space12
                            spacing: Design.space12
                            Icon { glyph: modelData.glyph; color: Design.muted
                                   anchors.verticalCenter: parent.verticalCenter }
                            Label {
                                text: modelData.label
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 64
                                elide: Text.ElideRight
                            }
                            Icon {
                                glyph: "\uf00c"; color: Design.accent
                                visible: modelData.check === true
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                        MouseArea {
                            id: itemArea; anchors.fill: parent
                            hoverEnabled: true; enabled: root.menuOpen
                            onClicked: root.menuAction(modelData.action,
                                                       menuWin.width,
                                                       menuWin.height)
                        }
                    }
                }
            }
        }
        Loader {
            anchors.fill: parent
            active: root.pickerLoaded
            sourceComponent: Component {
                DesktopIconPicker {
                    open: root.iconPickerOpen
                    onPicked: entry => {
                        root.iconPickerOpen = false
                        root.addAppIcon(entry)
                    }
                    onClosed: root.iconPickerOpen = false
                }
            }
        }
    }
}
