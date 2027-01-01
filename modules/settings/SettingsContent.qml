import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.SystemTray
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"
import "../../services"
import "../../config/widgetopts.js" as WidgetOpts

// Configuracoes trabalhadas estilo Noctalia: secoes com busca, tudo
// persistido em settings.json via Config.set e aplicado na hora.
Item {
    id: root
    property bool open: false
    signal closeRequested()
    signal welcomeRequested()
    function refreshInfo() { listProc.running = true; infoProc.running = true; keybindProc.running = true; refreshCatalogs(); termProc.running = true; ffProc.running = true; captureStatusProc.running = true; imeStatusProc.running = true }
    property var captureTools: ({})
    // Editor Lego da barra: monitor em edicao ("" = layout geral)
    // e zona onde o "adicionar widget" coloca a instancia nova.
    property string barEditScreen: ""
    property string barAddZone: "right"
    // Widget com a pagina de ajustes aberta (engrenagem na
    // lista); "" = nenhuma. So um editor instancia por vez.
    property string barWidgetEditId: ""
    // Previa de tema sob o mouse: passar o mouse numa opcao mostra
    // como fica antes de aplicar; clicar aplica de verdade.
    property var previewPreset: null
    property string previewBarStyle: ""
    property string previewMaterial: ""
    property string previewDesktopStyle: ""
    property string previewFont: ""
    property string previewGtk: ""
    property string previewIcons: ""
    property string previewCursor: ""
    property string previewAnalyzerStyle: ""
    property string previewAnalyzerColor: ""
    property string previewAnalyzerBg: ""
    property string previewSpotifyStyle: ""
    property string previewSpotifyCorners: ""
    property string previewSpotifyFont: ""
    function presetPalette(preset) {
        return Config.mode === "light" && preset.light
            ? preset.light : preset }
    function materialName(id) {
        const names = { opaco: I18n.tr("Opaco"), mica: I18n.tr("Mica"),
            translucido: I18n.tr("Translúcido"), vidro: I18n.tr("Vidro fosco"),
            tingido: I18n.tr("Tingido"), acrilico: I18n.tr("Acrílico"),
            aurora: I18n.tr("Aurora"), gotas: I18n.tr("Gotas"),
            fluido: I18n.tr("Fluido"), geada: I18n.tr("Geada"),
            nevoa: I18n.tr("Névoa"), miragem: I18n.tr("Miragem"),
            prisma: I18n.tr("Prisma"), ondulacao: I18n.tr("Ondulação"),
            agua: I18n.tr("Água") }
        return names[id] || id }
    readonly property var barEditLayout: Config.layoutFor(barEditScreen)
    function barZoneTitle(zone) {
        return zone === "left" ? I18n.tr("Esquerda")
            : zone === "center" ? I18n.tr("Centro") : I18n.tr("Direita")
    }
    // Zona vazia conta um slot na leitura achatada: e o destino
    // de quem arrasta o ultimo da esquerda pra baixo (System
    // cai no centro, nao pula pra direita).
    function barFlatIndex(zone, index) {
        const l = barEditLayout
        return (zone === "left" ? 0
            : zone === "center" ? Math.max(1, l.left.length)
            : Math.max(1, l.left.length)
                + Math.max(1, l.center.length)) + index
    }
    function barFlatCount() {
        const l = barEditLayout
        return Math.max(1, l.left.length)
            + Math.max(1, l.center.length)
            + Math.max(1, l.right.length)
    }
    // Y de cada slot do arrasto, relativo a linha pega, medido
    // na geometria real (cabecalho de zona e linha do
    // analisador entram na conta). Sem isso a linha arrastada
    // ficava sobre o rotulo CENTER.
    function barSlotOffsets(zone, index) {
        const zones = ["left", "center", "right"]
        const ys = []
        let ownY = 0
        for (let z = 0; z < zones.length; z++) {
            const col = zoneRepeater.itemAt(z)
            if (!col) continue
            const entries = barEditLayout[zones[z]]
            if (entries.length === 0) {
                ys.push(col.mapToItem(barWidgetsCard, 0, col.height).y
                    + Design.space8)
                continue
            }
            for (let i = 0; i < entries.length; i++) {
                const item = col.widgetRep.itemAt(i)
                const y = item
                    ? item.mapToItem(barWidgetsCard, 0, 0).y : 0
                ys.push(y)
                if (zones[z] === zone && i === index) ownY = y
            }
        }
        return ys.map(y => y - ownY)
    }
    function barZoneOf(id) {
        for (const zone of ["left", "center", "right"])
            if (barEditLayout[zone].some(e => e.id === id)) return zone
        return ""
    }
    function barMoveZone(id, dir) {
        const zones = ["left", "center", "right"]
        const zi = zones.indexOf(barZoneOf(id)) + dir
        if (zi < 0 || zi >= zones.length) return
        Config.moveWidgetZone(id, zones[zi], barEditScreen)
    }
    function barCycleZone(id) {
        const zones = ["left", "center", "right"]
        const zi = (zones.indexOf(barZoneOf(id)) + 1) % zones.length
        Config.moveWidgetZone(id, zones[zi], barEditScreen)
    }
    function barAddableTypes() {
        const present = {}
        for (const zone of ["left", "center", "right"])
            for (const e of barEditLayout[zone]) present[e.type] = true
        const builtin = ["logo","workspaces","system","media",
            "recording","tray","privacy","network","bluetooth",
            "audio","clipboard","battery","notifications","clock",
            "caffeine","session"]
        return builtin.filter(t => !present[t])
            .concat(["spacer", "separator", "text", "command"])
    }
    property string captureResolvedDir: ""
    Process { id: captureStatusProc
        command: ["python3", Quickshell.shellDir + "/scripts/capture.py",
            "status", "--dir", Config.captureDir]
        stdout: StdioCollector { onStreamFinished: {
            try { const r = JSON.parse(text)
                root.captureTools = r.tools || {}
                root.captureResolvedDir = r.dir || "" } catch(e) {} } } }
    Process { id: captureInstallProc
        stdout: StdioCollector { onStreamFinished: captureStatusProc.running = true } }
    function captureInstall(tool) {
        captureInstallProc.command = ["python3",
            Quickshell.shellDir + "/scripts/capture.py",
            "install", "--tool", tool]
        captureInstallProc.running = true
    }
    function captureTest(action) {
        root.closeRequested()
        Quickshell.execDetached(["qs", "-c", "sirius-shell", "ipc",
            "call", "sirius", action])
    }
    // ---- Metodo de entrada (IME fcitx5) via scripts/ime.py ----
    // Estado honesto: instalado != rodando != ativado pela Sirius.
    property var imeStatus: ({ installed: {}, missing: [], running: false, enabled: false })
    property string imeMsg: ""
    Process { id: imeStatusProc
        command: ["python3", Quickshell.shellDir + "/scripts/ime.py", "status"]
        stdout: StdioCollector { onStreamFinished: {
            try { root.imeStatus = JSON.parse(text) } catch(e) {} } } }
    Process { id: imeProc
        stdout: StdioCollector { onStreamFinished: {
            let r = {}
            try { r = JSON.parse(text) } catch(e) {}
            if (r.error === "not-installed")
                root.imeMsg = I18n.tr("Instale o fcitx5 antes de ativar.")
            else if (r.error === "no-terminal" || r.error === "no-pacman")
                root.imeMsg = I18n.tr("Não consegui abrir um terminal. Instale com: sudo pacman -S fcitx5 fcitx5-mozc fcitx5-rime fcitx5-configtool")
            else if (r.pacman)
                root.imeMsg = I18n.tr("Terminal aberto com o pacman — a instalação só termina lá.")
            else if (r.enabled === true)
                root.imeMsg = I18n.tr("Ativado. Reinicie a sessão (saia e entre de novo) pra valer.")
            else if (r.enabled === false)
                root.imeMsg = I18n.tr("Desativado. O arquivo gerenciado foi removido; vale na próxima sessão.")
            imeStatusProc.running = true } } }
    function imeRun(action) {
        imeMsg = ""
        imeProc.command = ["python3",
            Quickshell.shellDir + "/scripts/ime.py", action]
        imeProc.running = true
    }
    property string section: "tema"
    property string contextSel: "trabalho"
    function contextName(pr) { return pr.name ? pr.name : I18n.tr({trabalho:"Trabalho",pessoal:"Pessoal",jogos:"Jogos",dormir:"Dormir"}[pr.id] || "Novo perfil") }
    readonly property var contextCurrent: (Config.contextProfiles || []).find(pr => pr.id === contextSel) || (Config.contextProfiles || [])[0] || null
    property string query: ""
    function toggle() { open = !open; if (open) { listProc.running = true; infoProc.running = true; spiceProc.running = true } }
    property var wallpapers: []
    property var sysInfo: ({})
    readonly property var knownApps: [
        {cls:"firefox",name:I18n.tr("Firefox")},{cls:"kitty",name:I18n.tr("Kitty")},
        {cls:"org.gnome.Nautilus",name:I18n.tr("Nautilus")},{cls:"spotify",name:"Spotify"},
        {cls:"mpv",name:"mpv"},{cls:"org.qutebrowser.qutebrowser",name:"qutebrowser"}]
    Process { id: infoProc
        command: ["python3", Quickshell.shellDir + "/scripts/system.py", "info"]
        stdout: StdioCollector { onStreamFinished: {
            try { root.sysInfo = JSON.parse(text) } catch(e) {} } } }
    // ---- Catalogo baixavel (fontes + icones) via scripts/catalog.py ----
    property var fontData: ({ installed: [], catalog: [] })
    property var themeData: ({ gtk: [], icons: [], cursors: [] })
    property var iconCatalog: []
    property string fontQuery: ""
    property string fontCat: "todas"
    property string fontTarget: "interface"
    property int fontLimit: 12
    property string catalogBusy: ""
    property string catalogMsg: ""
    property string pendingApplyFamily: ""
    function refreshCatalogs() {
        fontProc.running = true; themeProc.running = true; iconProc.running = true }
    function currentFont() {
        return fontTarget === "terminal" ? Config.sysTermFont
            : fontTarget === "mono" ? Config.sysMonoFont : Config.fontFamily }
    function applyFont(family) {
        if (fontTarget === "terminal")
            Config.sysSet("sysTermFont", family, ["apply-kitty"])
        else if (fontTarget === "mono")
            Config.sysSet("sysMonoFont", family, ["gtk", "mono", family + " 11"])
        else Config.set("fontFamily", family)
        catalogMsg = I18n.tr("Fonte aplicada: ") + family }
    function catalogRun(args, busyId, applyFamily) {
        if (catalogBusy !== "") return
        catalogBusy = busyId; catalogMsg = ""
        pendingApplyFamily = applyFamily || ""
        installProc.command = ["python3",
            Quickshell.shellDir + "/scripts/catalog.py"].concat(args)
        installProc.running = true }
    function widgetName(id) {
        const names = { logo: "Logo", workspaces: "Workspaces",
            system: I18n.tr("Sistema"), analyzer: I18n.tr("Analisador"),
            media: I18n.tr("Mídia"), tray: I18n.tr("Bandeja"),
            privacy: I18n.tr("Privacidade"), network: I18n.tr("Rede"),
            audio: I18n.tr("Áudio"), clipboard: I18n.tr("Clipboard"),
            battery: I18n.tr("Bateria"), notifications: I18n.tr("Notificações"),
clock: I18n.tr("Relógio"),
            caffeine: I18n.tr("Cafeína"), bluetooth: "Bluetooth", recording: I18n.tr("Gravação de tela"), session: I18n.tr("Sessão"),
            spacer: I18n.tr("Espaçador"), separator: I18n.tr("Separador"),
            text: I18n.tr("Texto livre"),
            command: I18n.tr("Texto/comando") }
        const parts = String(id).split("#")
        const base = names[parts[0]] || parts[0]
        return parts.length > 1 ? base + " " + parts[1] : base }
    function wOpt(id, key, fallback) {
        return Config.widgetOpt(id, key, fallback) }
    readonly property var keyboardLayouts: [
        {id:"sistema",name:I18n.tr("Sistema (Hyprland)")},
        {id:"br:abnt2",name:I18n.tr("Português (Brasil) ABNT2")},
        {id:"br:",name:I18n.tr("Português (Brasil)")},
        {id:"us:",name:I18n.tr("Inglês (EUA)")},
        {id:"us:intl",name:I18n.tr("Inglês (EUA, internacional)")},
        {id:"gb:",name:I18n.tr("Inglês (Reino Unido)")},
        {id:"es:",name:I18n.tr("Espanhol")},
        {id:"latam:",name:I18n.tr("Espanhol (América Latina)")},
        {id:"fr:",name:I18n.tr("Francês")},
        {id:"de:",name:I18n.tr("Alemão")},
        {id:"it:",name:I18n.tr("Italiano")},
        {id:"pt:",name:I18n.tr("Português (Portugal)")} ]
    // jp/cn NAO sao layouts: sem IME (fcitx5), jp so muda pontuacao e
    // cn digita igual ao us. Vivem na secao Metodo de entrada (IME)
    // de Configuracoes -> Teclado (scripts/ime.py), nao nesta lista.
    function keyboardLayoutId() {
        return Config.sysKeyboardLayout === "sistema" ? "sistema"
            : Config.sysKeyboardLayout + ":" + Config.sysKeyboardVariant }
    Process { id: fontProc
        command: ["python3", Quickshell.shellDir + "/scripts/catalog.py", "fonts"]
        stdout: StdioCollector { onStreamFinished: {
            try { root.fontData = JSON.parse(text) } catch(e) {} } } }
    Process { id: themeProc
        command: ["python3", Quickshell.shellDir + "/scripts/catalog.py", "themes"]
        stdout: StdioCollector { onStreamFinished: {
            try { root.themeData = JSON.parse(text) } catch(e) {} } } }
    // ---- Spotify/Spicetify (scripts/spicetify.py status) ----
    property var spiceData: ({ themes: [] })
    Process { id: spiceProc
        command: ["python3", Quickshell.shellDir + "/scripts/spicetify.py", "status"]
        stdout: StdioCollector { onStreamFinished: {
            try { root.spiceData = JSON.parse(text) } catch(e) {} } } }
    // ---- Atualizacoes (scripts/update.py): aviso + botao, nunca sozinho ----
    property var updateData: ({ current: "", latest: "", available: false })
    property bool updateBusy: false
    property string updateMsg: ""
    Process { id: updateCheckProc
        command: ["python3", Quickshell.shellDir + "/scripts/update.py", "check", "--force"]
        stdout: StdioCollector { onStreamFinished: {
            root.updateBusy = false
            try { root.updateData = JSON.parse(text) } catch(e) {}
            root.updateMsg = root.updateData.error
                ? I18n.tr("Não consegui verificar agora.")
                : root.updateData.available
                    ? I18n.tr("Versão nova disponível: ") + root.updateData.latest
                    : I18n.tr("Você está na versão mais recente.") } } }
    Process { id: updateApplyProc
        command: ["python3", Quickshell.shellDir + "/scripts/update.py", "apply"]
        stdout: StdioCollector { onStreamFinished: {
            root.updateBusy = false
            let r = {}
            try { r = JSON.parse(text) } catch(e) {}
            root.updateMsg = r.ok
                ? I18n.tr("Atualizado. Reinicie a Sirius para terminar.")
                : I18n.tr("Falhou: ") + (r.error || "?")
            if (r.ok) root.updateData = ({ current: r.current,
                latest: r.latest, available: false }) } } }
    Process { id: iconProc
        command: ["python3", Quickshell.shellDir + "/scripts/catalog.py", "icons"]
        stdout: StdioCollector { onStreamFinished: {
            try { root.iconCatalog = JSON.parse(text).catalog || [] } catch(e) {} } } }
    Process { id: installProc
        stdout: StdioCollector { onStreamFinished: {
            let r = {}
            try { r = JSON.parse(text) } catch(e) {}
            root.catalogBusy = ""
            if (r.ok) {
                root.catalogMsg = I18n.tr("Pronto.")
                if (root.pendingApplyFamily !== "")
                    root.applyFont(root.pendingApplyFamily)
            } else root.catalogMsg = I18n.tr("Falhou: ") + I18n.trError(r.error || "?")
            root.pendingApplyFamily = ""
            root.refreshCatalogs() } } }
    // ---- Terminal (scripts/terminal.py) ----
    property var termData: ({ themes: [], presets: [], zshPlugins: [],
        fishPlugins: [], shells: [], emulators: [] })
    property string termBusy: ""
    property string termMsg: ""
    property string termQuery: ""
    property int termThemeLimit: 8
    property int termFontLimit: 8
    property string termPending: ""
    property string browserBusy: ""
    property string browserMsg: ""
    Process { id: browserInstallProc
        stdout: StdioCollector { onStreamFinished: {
            let r = {}
            try { r = JSON.parse(text) } catch(e) {}
            root.browserBusy = ""
            root.browserMsg = r.ok
                ? (r.pacman
                    ? I18n.tr("Abri o Kitty com o pacman — digite sua senha lá e depois volte aqui.")
                    : I18n.tr("Pronto."))
                : I18n.trError(r.error || "")
            root.refreshInfo() } } }
    function browserInstall(bid) {
        if (root.browserBusy !== "") return
        root.browserBusy = bid; root.browserMsg = ""
        browserInstallProc.command = ["python3",
            Quickshell.shellDir + "/scripts/system.py",
            "browser-install", bid]
        browserInstallProc.running = true }
    Process { id: termProc
        command: ["python3", Quickshell.shellDir + "/scripts/terminal.py",
            "catalog"]
        stdout: StdioCollector { onStreamFinished: {
            try { root.termData = JSON.parse(text) } catch(e) {} } } }
    Process { id: termInstallProc
        stdout: StdioCollector { onStreamFinished: {
            let r = {}
            try { r = JSON.parse(text) } catch(e) {}
            root.termBusy = ""
            if (r.ok) {
                root.termMsg = r.pacman
                    ? I18n.tr("Abri o Kitty com o pacman — digite sua senha lá e depois volte aqui.")
                    : I18n.tr("Pronto.")
                const p = root.termPending
                if (p.startsWith("theme:"))
                    Config.sysSet("sysTermTheme", p.slice(6), ["apply-kitty"])
                else if (p.startsWith("preset:"))
                    Config.set("sysStarshipPreset", p.slice(7))
                else if (p.startsWith("shell:"))
                    Config.sysSet("sysTermShell", p.slice(6), ["apply-kitty"])
                else if (p === "zshplugin" && r.enabled)
                    Config.set("sysZshPlugins", r.enabled)
                else if (p.startsWith("emudefault:")) {
                    const parts = p.split(":")
                    Config.set("sysTermEmulator", parts[1])
                    Config.set("sysDefaultTerminal", parts[2])
                }
                else if (p.startsWith("fishplugin:")) {
                    const parts = p.split(":")
                    let list = (Config.sysFishPlugins || []).filter(
                        x => x !== parts[1])
                    if (parts[2] === "on") list.push(parts[1])
                    Config.set("sysFishPlugins", list)
                }
            } else root.termMsg = I18n.tr("Falhou: ") + I18n.trError(r.error || "?")
            root.termPending = ""
            termProc.running = true } } }
    function termRun(args, busyId, pending) {
        if (termBusy !== "") return
        termBusy = busyId; termMsg = ""; termPending = pending || ""
        termInstallProc.command = ["python3",
            Quickshell.shellDir + "/scripts/terminal.py"].concat(args)
        termInstallProc.running = true }
    function termFontInstall(font) {
        // Baixar fonte do terminal ja aplica no terminal
        root.fontTarget = "terminal"
        root.catalogRun(["font-install", font.id], font.id, font.family) }
    function termTheme() {
        const list = termData.themes || []
        for (const th of list)
            if (th.file === Config.sysTermTheme) return th
        return null }
    function termColor(index, fallback) {
        const th = termTheme()
        return (th && th.colors && th.colors[index]) || fallback }
    function termThemeName() {
        const th = termTheme()
        return th ? th.name : I18n.tr("Atual (sem tema da Sirius)") }
    function termPresetName() {
        const list = termData.presets || []
        for (const pr of list)
            if (pr.id === Config.sysStarshipPreset) return pr.name
        return "Starship" }
    function termShellName() {
        const list = termData.shells || []
        for (const sh of list)
            if (sh.path === Config.sysTermShell) return sh.name
        return Config.sysTermShell.split("/").pop() }
    // ---- Fastfetch (scripts/fastfetch.py) ----
    property var ffData: ({ arts: [], count: 0, installed: false,
        current: ({}) })
    property string ffQuery: ""
    property string ffCat: "todas"
    property string ffBusy: ""
    property string ffMsg: ""
    property int ffLimit: 24
    property var ffPreviews: ({})
    property string ffPreviewId: ""
    property string ffPreviewText: ""
    property string ffPreviewImage: ""
    property int ffPreviewW: 0
    property int ffPreviewH: 0
    property string ffPendingApply: ""
    Process { id: ffProc
        command: ["python3", Quickshell.shellDir + "/scripts/fastfetch.py",
            "catalog"]
        stdout: StdioCollector { onStreamFinished: {
            try { root.ffData = JSON.parse(text) } catch(e) {}
            root.ffRefreshPreviews()
            if (root.ffPreviewId === "")
                root.ffShowPreview(root.ffSelectedId()) } } }
    Process { id: ffPreviewsProc
        stdout: StdioCollector { onStreamFinished: {
            try {
                const got = JSON.parse(text).previews || {}
                const merged = {}
                for (const k in root.ffPreviews) merged[k] = root.ffPreviews[k]
                for (const k in got) merged[k] = got[k]
                root.ffPreviews = merged
            } catch(e) {} } } }
    Process { id: ffPreviewProc
        stdout: StdioCollector { onStreamFinished: {
            try {
                const r = JSON.parse(text)
                root.ffPreviewId = r.id || ""
                root.ffPreviewText = r.text || ""
                root.ffPreviewImage = r.image || ""
                root.ffPreviewW = r.w || 0
                root.ffPreviewH = r.h || 0
            } catch(e) {} } } }
    Process { id: ffActionProc
        stdout: StdioCollector { onStreamFinished: {
            let r = {}
            try { r = JSON.parse(text) } catch(e) {}
            root.ffBusy = ""
            root.ffMsg = r.ok ? I18n.tr("Pronto.")
                : I18n.tr("Falhou: ") + I18n.trError(r.error || "?")
            ffProc.running = true
            if (r.ok && root.ffPendingApply !== "") {
                const id = root.ffPendingApply
                root.ffPendingApply = ""
                root.ffApply(id)
            } else root.ffPendingApply = "" } } }
    function ffSelectedId() {
        if (Config.sysFastfetchRandom) return "random"
        if (Config.sysFastfetchArt !== "") return Config.sysFastfetchArt
        const cur = ffData.current || {}
        if (cur.type === "none") return "none"
        if (cur.type === "builtin" && cur.source)
            return "distro:" + cur.source
        return "builtin:auto"
    }
    function ffFiltered() {
        const q = ffQuery.toLowerCase()
        return (ffData.arts || []).filter(a =>
            (ffCat === "todas" || a.cat === ffCat)
            && (q === "" || a.name.toLowerCase().includes(q)
                || a.id.toLowerCase().includes(q)))
    }
    function ffVisible() { return ffFiltered().slice(0, ffLimit) }
    function ffRefreshPreviews() {
        const missing = ffVisible().map(a => a.id)
            .filter(id => ffPreviews[id] === undefined)
        if (missing.length === 0) return
        ffPreviewsProc.command = ["python3",
            Quickshell.shellDir + "/scripts/fastfetch.py",
            "previews", missing.join(",")]
        ffPreviewsProc.running = true
    }
    function ffShowPreview(id) {
        if (id === "random" || id === "") return
        ffPreviewProc.command = ["python3",
            Quickshell.shellDir + "/scripts/fastfetch.py", "preview", id]
        ffPreviewProc.running = true
    }
    function ffRun(args, busyId) {
        if (ffBusy !== "") return
        ffBusy = busyId; ffMsg = ""
        ffActionProc.command = ["python3",
            Quickshell.shellDir + "/scripts/fastfetch.py"].concat(args)
        ffActionProc.running = true
    }
    function ffApply(id) {
        Config.set("sysFastfetchRandom", false)
        Config.set("sysFastfetchArt", id)
        root.ffShowPreview(id)
        root.ffRun(["apply", id, Config.sysFastfetchColor], "apply")
    }
    function ffApplyCurrent() {
        if (Config.sysFastfetchRandom)
            root.ffRun(["apply-random", Config.sysFastfetchColor],
                "random")
        else root.ffApply(root.ffSelectedId())
    }
    Process { id: ffUploadPicker
        command: ["zenity", "--file-selection",
                  "--title=" + I18n.tr("Enviar minha arte"),
                  "--file-filter=" + I18n.tr("Artes")
                      + " | *.txt *.ansi *.png *.jpg *.jpeg *.webp *.svg",
                  "--filename=" + Quickshell.env("HOME") + "/"]
        stdout: StdioCollector { onStreamFinished: {
            const f = text.trim()
            if (!f) return
            root.ffPendingApply = ""
            root.ffBusy = "upload"; root.ffMsg = ""
            ffUploadProc.command = ["python3",
                Quickshell.shellDir + "/scripts/fastfetch.py",
                "upload", f]
            ffUploadProc.running = true } } }
    Process { id: ffUploadProc
        stdout: StdioCollector { onStreamFinished: {
            let r = {}
            try { r = JSON.parse(text) } catch(e) {}
            root.ffBusy = ""
            if (r.ok && r.id) {
                root.ffCat = "minha"
                root.ffPendingApply = r.id
                ffProc.running = true
                // ffActionProc nao rodou: aplica direto apos o catalogo
                root.ffApply(r.id)
                root.ffPendingApply = ""
            } else root.ffMsg = I18n.tr("Falhou: ") + I18n.trError(r.error || "?") } } }
    Component.onCompleted: { listProc.running = true; refreshCatalogs(); termProc.running = true; ffProc.running = true }
    // Todos os wallpapers da pasta escolhida, recursivo (subpastas
    // incluidas), sem corte — antes era `ls *.png | head -24` e a
    // maioria nao aparecia.
    Process { id: listProc
        command: ["sh", "-c",
            "find \"$1\" -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \\) 2>/dev/null | sort",
            "sh", Config.wallpaperDir]
        stdout: StdioCollector { onStreamFinished: root.wallpapers = text.trim().split("\n").filter(s => s) } }
    Connections { target: Config
        function onWallpaperDirChanged() { listProc.running = true } }
    function setWallpaperDir(dir) {
        let d = (dir || "").trim()
        if (d === "~") d = Quickshell.env("HOME")
        else if (d.startsWith("~/")) d = Quickshell.env("HOME") + d.slice(1)
        while (d.length > 1 && d.endsWith("/")) d = d.slice(0, -1)
        if (!d) return
        const recents = [d].concat((Config.wallpaperRecentDirs || []).filter(x => x !== d)).slice(0, 6)
        Config.set("wallpaperRecentDirs", recents)
        Config.set("wallpaperDir", d)
    }
    Process { id: dirPicker
        command: ["zenity", "--file-selection", "--directory",
                  "--title=" + I18n.tr("Pasta de wallpapers"),
                  "--filename=" + Config.wallpaperDir + "/"]
        stdout: StdioCollector { onStreamFinished: {
            const d = text.trim(); if (d) root.setWallpaperDir(d) } } }

    property string importMsg: ""
    property bool resetConfirm: false
    Timer { id: resetConfirmTimer; interval: 4000
        onTriggered: root.resetConfirm = false }
    Process { id: importPicker
        command: ["zenity", "--file-selection",
                  "--title=" + I18n.tr("Importar backup"),
                  "--filename=" + Quickshell.env("HOME") + "/Documentos/"]
        stdout: StdioCollector { onStreamFinished: {
            const f = text.trim()
            if (!f) return
            importProc.command = ["python3", "-c",
                "import json,sys,shutil\n"
                + "src,dst=sys.argv[1],sys.argv[2]\n"
                + "d=json.load(open(src))\n"
                + "assert isinstance(d,dict)\n"
                + "shutil.copyfile(src,dst+'.bak-pre-import')\n"
                + "shutil.copyfile(src,dst)\n"
                + "print('ok')",
                f, Quickshell.shellDir + "/config/settings.json"]
            importProc.running = true } } }
    Process { id: importProc
        stdout: StdioCollector { onStreamFinished: {
            root.importMsg = text.trim() === "ok"
                ? I18n.tr("Backup importado.")
                : I18n.tr("Falhou: ") + I18n.tr("arquivo inválido") } } }
    // Categorias estilo macOS/Digit: a sidebar agrupa as secoes
    // nestas categorias. A lista `sections` continua plana pra
    // busca global e IPC nao mudarem.
    // Categorias/secoes moram no SettingsCatalog (singleton leve):
    // a sidebar le o catalogo sem instanciar este conteudo pesado.
    readonly property var categories: SettingsCatalog.categories
    function sectionsIn(cat) { return SettingsCatalog.sectionsIn(cat) }
    // Papeis de cor dos tokens visuais (Design.rolePalette da o
    // valor de seguir a paleta; Config.roleColors guarda so o
    // desvio, entao restaurar e esvaziar o mapa).
    readonly property var roleColorDefs: [
        { id: "error", title: I18n.tr("Erro") },
        { id: "success", title: I18n.tr("Sucesso") },
        { id: "warning", title: I18n.tr("Aviso") },
        { id: "border", title: I18n.tr("Borda") },
        { id: "hover", title: I18n.tr("Hover") },
        { id: "selection", title: I18n.tr("Seleção") },
        { id: "textSecondary", title: I18n.tr("Texto secundário") },
        { id: "card", title: I18n.tr("Fundo do card") } ]
    function categoryTitle(secId) {
        return SettingsCatalog.categoryTitle(secId) }
    readonly property var sections: SettingsCatalog.sections
    function previewActive(sid) {
        // Preview so existe na secao visivel: sete ThemePreview
        // instanciados atras de secoes invisiveis custavam cena,
        // texturas e sondagem de icones sem ninguem ver.
        return open && sectionVisible(
            sections.find(s => s.id === sid) || { title: "", keys: "" })
    }
    function sectionVisible(s) {
        if (query === "") return section === s.id
        const norm = x => x.toLowerCase()
            .replace(/[áàâãä]/g, "a").replace(/[éèêë]/g, "e")
            .replace(/[íìîï]/g, "i").replace(/[óòôõö]/g, "o")
            .replace(/[úùûü]/g, "u").replace(/ç/g, "c")
        const q = norm(query)
        return norm(s.title).includes(q) || s.keys.includes(q)
    }

    // ---- Atalhos (Sirius editavel + Hyprland somente leitura) ----
    property var keybindStatus: ({ shell: [], hypr: [] })
    property string keybindQuery: ""
    property string capturingId: ""
    readonly property bool capturing: capturingId !== ""
    readonly property var keybindActions: [
        {id:"launcher",title:I18n.tr("Launcher"),sub:I18n.tr("Abre o launcher de apps")},
        {id:"overview",title:I18n.tr("Overview"),sub:I18n.tr("Janelas e workspaces")},
        {id:"panel",title:I18n.tr("Menu central"),sub:I18n.tr("Painel único da Sirius")},
        {id:"notifications",title:I18n.tr("Notificações"),sub:I18n.tr("Central de notificações")},
        {id:"settings",title:I18n.tr("Configurações"),sub:I18n.tr("Configurações da Sirius")},
        {id:"binds",title:I18n.tr("Painel de atalhos"),sub:I18n.tr("Abre Configurações em Atalhos")},
        {id:"lock",title:I18n.tr("Bloquear"),sub:I18n.tr("Lockscreen da Sirius")},
        {id:"caffeine",title:I18n.tr("Cafeína"),sub:I18n.tr("Segura idle e suspensão")},
        {id:"analyzer",title:I18n.tr("Analisador"),sub:I18n.tr("Mostrar ou ocultar o analisador")},
        {id:"tasks",title:I18n.tr("Gerenciador de tarefas"),sub:I18n.tr("Processos estilo Windows")},
        {id:"captureFull",title:I18n.tr("Captura: tela cheia"),sub:I18n.tr("Salva e copia a tela inteira")},
        {id:"captureRegion",title:I18n.tr("Captura: região"),sub:I18n.tr("Arraste para selecionar")},
        {id:"captureWindow",title:I18n.tr("Captura: janela ativa"),sub:I18n.tr("Só a janela focada")},
        {id:"captureAnnotate",title:I18n.tr("Captura: anotar"),sub:I18n.tr("Captura e abre no satty")},
        {id:"captureRecord",title:I18n.tr("Gravação de tela"),sub:I18n.tr("Inicia ou para a gravação")},
        {id:"wallpaper",title:I18n.tr("Seletor de wallpaper"),sub:I18n.tr("Abre o seletor de wallpaper")},
        {id:"player",title:"Sirius Player",sub:I18n.tr("Abre o player expandido")},
        {id:"clipboard",title:I18n.tr("Clipboard"),sub:I18n.tr("Histórico de cópias")},
        {id:"playPause",title:I18n.tr("Tocar/pausar"),sub:I18n.tr("Toca ou pausa a faixa atual")},
        {id:"nextTrack",title:I18n.tr("Próxima faixa"),sub:I18n.tr("Avança para a próxima faixa")},
        {id:"prevTrack",title:I18n.tr("Faixa anterior"),sub:I18n.tr("Volta para a faixa anterior")}]
    Process { id: keybindProc
        command: ["python3", Quickshell.shellDir + "/scripts/keybinds.py", "status"]
        stdout: StdioCollector { onStreamFinished: {
            try { root.keybindStatus = JSON.parse(text) } catch(e) {} } } }
    // Super+H le os binds atuais, nunca uma foto velha: o combo
    // editavel vem de Config.keybinds (binding vivo) e o status
    // (conflito, aplicado, lista do Hyprland) rele de keybinds.py
    // sempre que Config muda, venha a troca da captura aqui, do
    // IPC ou de edicao externa do settings.json. Entrar na secao
    // pela sidebar tambem rele, sem depender de refreshInfo.
    function refreshKeybinds() {
        if (keybindProc.running) keybindRefresh.restart()
        else keybindProc.running = true
    }
    Timer { id: keybindRefresh; interval: 900
        onTriggered: root.refreshKeybinds() }
    Connections { target: Config
        function onKeybindsChanged() { keybindRefresh.restart() }
        function onKeybindOverridesChanged() { keybindRefresh.restart() } }
    Connections { target: root
        function onSectionChanged() {
            if (root.open && root.section === "atalhos") root.refreshKeybinds() }
        function onOpenChanged() {
            if (root.open && root.section === "atalhos") root.refreshKeybinds() } }
    function bindInfo(id) {
        const list = keybindStatus.shell || []
        for (const b of list) if (b.id === id) return b
        return { combo: (Config.keybinds || {})[id] || "", conflict: "", applied: false }
    }
    readonly property var filteredHyprBinds: {
        const q = keybindQuery.toLowerCase()
        const list = keybindStatus.hypr || []
        if (q === "") return list
        return list.filter(b => b.combo.toLowerCase().includes(q)
            || b.action.toLowerCase().includes(q))
    }
    // Internos fixos (antes so no painel Super+H): teclas dentro
    // dos paineis, espelho do codigo de cada modulo.
    readonly property var internalBinds: [
        { combo: "ESC", action: I18n.tr("Fecha o painel aberto") },
        { combo: "SPACE", action: I18n.tr("Tocar/pausar (player aberto)") },
        { combo: "↑ / ↓", action: I18n.tr("Navegar nos resultados (launcher)") },
        { combo: "RETURN", action: I18n.tr("Abrir o item selecionado (launcher)") },
        { combo: "← / → · RETURN", action: I18n.tr("Navegar e confirmar (menu de energia)") },
        { combo: "← / → · H / L", action: I18n.tr("Trocar de wallpaper (seletor)") },
        { combo: "HOME / END", action: I18n.tr("Primeiro/último wallpaper (seletor)") },
        { combo: "RETURN", action: I18n.tr("Aplicar o wallpaper (seletor)") },
        { combo: "RETURN", action: I18n.tr("Avançar o passo (boas-vindas)") },
        { combo: "ESC", action: I18n.tr("Cancelar a captura de atalho (Configurações)") },
        { combo: "BACKSPACE", action: I18n.tr("Limpar o atalho capturado (Configurações)") },
        { combo: "ESC", action: I18n.tr("Cancelar a seleção de captura") } ]
    function bindMatches(combo, text) {
        if (keybindQuery === "") return true
        const q = keybindQuery.toLowerCase()
        return (combo || "").toLowerCase().includes(q)
            || (text || "").toLowerCase().includes(q)
    }
    readonly property var filteredKeybindActions: keybindActions.filter(a =>
        bindMatches((Config.keybinds || {})[a.id] || "", a.title + " " + a.sub))
    readonly property var filteredInternalBinds: internalBinds.filter(b =>
        bindMatches(b.combo, b.action))
    function comboFromEvent(event) {
        const mods = []
        if (event.modifiers & Qt.MetaModifier) mods.push("SUPER")
        if (event.modifiers & Qt.ControlModifier) mods.push("CTRL")
        if (event.modifiers & Qt.AltModifier) mods.push("ALT")
        if (event.modifiers & Qt.ShiftModifier) mods.push("SHIFT")
        const special = {}
        special[Qt.Key_Space] = "SPACE"; special[Qt.Key_Tab] = "TAB"
        special[Qt.Key_Return] = "RETURN"; special[Qt.Key_Enter] = "RETURN"
        special[Qt.Key_Left] = "LEFT"; special[Qt.Key_Right] = "RIGHT"
        special[Qt.Key_Up] = "UP"; special[Qt.Key_Down] = "DOWN"
        special[Qt.Key_Home] = "HOME"; special[Qt.Key_End] = "END"
        special[Qt.Key_PageUp] = "PRIOR"; special[Qt.Key_PageDown] = "NEXT"
        special[Qt.Key_Insert] = "INSERT"; special[Qt.Key_Print] = "PRINT"
        special[Qt.Key_Comma] = "COMMA"; special[Qt.Key_Period] = "PERIOD"
        special[Qt.Key_Slash] = "SLASH"; special[Qt.Key_Minus] = "MINUS"
        special[Qt.Key_Equal] = "EQUAL"; special[Qt.Key_BracketLeft] = "BRACKETLEFT"
        special[Qt.Key_BracketRight] = "BRACKETRIGHT"
        special[Qt.Key_Semicolon] = "SEMICOLON"; special[Qt.Key_Apostrophe] = "APOSTROPHE"
        special[Qt.Key_Backslash] = "BACKSLASH"; special[Qt.Key_QuoteLeft] = "GRAVE"
        // Teclas de midia: sem isto, capturar playPause/nextTrack/
        // prevTrack pressionando a propria tecla nao gerava combo
        // (event.text vem vazio) e a linha ficava ineditavel nela.
        special[Qt.Key_MediaPlay] = "XF86AUDIOPLAY"
        special[Qt.Key_MediaPause] = "XF86AUDIOPAUSE"
        special[Qt.Key_MediaTogglePlayPause] = "XF86AUDIOPLAY"
        special[Qt.Key_MediaNext] = "XF86AUDIONEXT"
        special[Qt.Key_MediaPrevious] = "XF86AUDIOPREV"
        special[Qt.Key_MediaStop] = "XF86AUDIOSTOP"
        let key = special[event.key] || ""
        if (!key && event.key >= Qt.Key_F1 && event.key <= Qt.Key_F35)
            key = "F" + (event.key - Qt.Key_F1 + 1)
        if (!key && event.text && event.text.trim() !== "")
            key = event.text.trim().toUpperCase()
        if (!key) return ""
        return mods.concat([key]).join("+")
    }
    function finishCapture(combo) {
        if (capturingId === "") return
        Config.setKeybind(capturingId, combo)
        capturingId = ""; keybindRefresh.restart()
    }

    component Section: ColumnLayout {
        property string sid: ""; property string title: ""
        Layout.fillWidth: true; spacing: Design.space14
        visible: root.sectionVisible(root.sections.find(s => s.id === sid) || { title: title, keys: "" })
        readonly property string desc: ({
            tema: I18n.tr("Cores vindas do wallpaper, de um preset ou das suas próprias cores."),
            barra: I18n.tr("Cápsulas do topo: tamanho, logo da distro e widgets."),
            desktop: I18n.tr("Widgets no desktop, em grade, estilo Pentad."),
            paineis: I18n.tr("Menus, janelas e animações."),
            tokens: I18n.tr("Densidade, raios, larguras, animação, ícones, cores por papel, sombra e borda. O padrão é exatamente o visual atual."),
            perfil: I18n.tr("Foto e nome do menu de início, lidos do seu sistema."),
            fonte: I18n.tr("Fontes instaladas e catálogo pra baixar, com prévia de verdade."),
            teclado: I18n.tr("Layout, repetição e teclas especiais do Hyprland."),
            analisador: I18n.tr("Espectro e medidores do centro da barra."),
            terminal: I18n.tr("Kitty, shell, temas, fontes, prompt e plugins — com catálogo pra baixar."),
            aplicativos: I18n.tr("Temas GTK, ícones e cursor — instalados e catálogo pra baixar."),
            musica: I18n.tr("DAW, PipeWire e plugins."),
            otimizacoes: I18n.tr("Performance versus qualidade visual."),
            jogos: I18n.tr("GameMode, Gamescope, MangoHud, Proton e ferramentas pra baixar."),
            tela: I18n.tr("Resolução, escala e luz noturna do monitor."),
            captura: I18n.tr("Print, região, janela, anotação e gravação — sem slurp."),
            atalhos: I18n.tr("Atalhos da Sirius e do Hyprland."),
            perfis: I18n.tr("Um toque aplica o conjunto. Sair restaura como estava."),
            sistema: I18n.tr("Idioma, notificações, cafeína e restauração.")
        })[sid] || ""
        ColumnLayout { spacing: Design.space2
            Label { text: parent.parent.desc; visible: text !== ""
                font.pixelSize: Design.textSmall; color: Design.muted
                wrapMode: Text.WordWrap; Layout.fillWidth: true } }
    }
    Component { id: widgetEditorComp
        WidgetEditor {} }

    component SiriusButton: Rectangle {
        property string text: ""; property bool primary: false
        property bool enabledBtn: true
        signal tapped()
        width: btnLabel.implicitWidth + 26; height: 34; radius: Design.radiusPill
        opacity: enabledBtn ? 1 : 0.45
        Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
        color: primary ? Qt.rgba(Theme.primary.r, Theme.primary.g,
                    Theme.primary.b, 0.34)
            : btnMa.containsMouse && enabledBtn ? Design.surface3 : Design.surface2
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        scale: btnMa.pressed && enabledBtn ? Motion.pressScale
            : btnMa.containsMouse && enabledBtn ? Motion.cardHoverScale : 1
        Behavior on scale { NumberAnimation { duration: btnMa.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeSettle } }
        Label { id: btnLabel; anchors.centerIn: parent
            text: parent.text; font.pixelSize: Design.textSmall; font.weight: Design.weightLabel }
        MouseArea { id: btnMa; anchors.fill: parent; hoverEnabled: true
            cursorShape: Qt.PointingHandCursor; preventStealing: true
            onClicked: if (parent.enabledBtn) parent.tapped() }
    }

    Flickable { id: settingsFlick; anchors.fill: parent; anchors.rightMargin: Design.space10
            clip: true; contentWidth: width; contentHeight: content.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            // Secao nova comeca no topo, sem herdar o scroll da anterior.
            Connections { target: root
                function onSectionChanged() { settingsFlick.contentY = 0 } }
            ColumnLayout { id: content; width: parent.width; spacing: Design.space18

                Section { sid: "tema"; title: I18n.tr("Tema")
                    SiriusCard {
                        RowLayout { Layout.fillWidth: true
                            Label { text: I18n.tr("Prévia")
                                font.pixelSize: Design.textBody
                                font.weight: Design.weightLabel
                                Layout.fillWidth: true }
                            Label { text: I18n.tr("Passe o mouse pra ver antes de aplicar; clique pra valer.")
                                font.pixelSize: Design.textCaption
                                color: Design.muted } }
                        Loader { Layout.fillWidth: true
                            active: root.previewActive("tema")
                            sourceComponent: Component {
                            ThemePreview { mode: "shell"
                                paletteOverride: root.previewPreset
                                    ? root.presetPalette(root.previewPreset) : null
                                caption: root.previewPreset
                                    ? root.previewPreset.name : "" } } }
                    }
                    SiriusCard {
                        SiriusChoiceRow { title: I18n.tr("Fonte do tema"); current: Config.themeSource
                            model: [{id:"wallpaper",name:I18n.tr("Wallpaper")},{id:"preset",name:I18n.tr("Pré-programado")},{id:"custom",name:I18n.tr("Meu tema")}]
                            onSelected: id => Config.set("themeSource", id) }
                        SiriusChoiceRow { title: I18n.tr("Esquema matugen"); current: Config.scheme
                            visible: Config.themeSource === "wallpaper"
                            model: [{id:"scheme-tonal-spot",name:I18n.tr("Tonal Spot")},{id:"scheme-vibrant",name:I18n.tr("Vibrant")},
                                    {id:"scheme-expressive",name:I18n.tr("Expressive")},{id:"scheme-fidelity",name:I18n.tr("Fidelity")}]
                            onSelected: id => { Config.set("scheme", id)
                                if (Wallpaper.current) Wallpaper.set(Wallpaper.current) } }
                        SiriusChoiceRow { title: I18n.tr("Aparência"); current: Config.mode
                            model: [{id:"dark",name:I18n.tr("Escuro")},{id:"light",name:I18n.tr("Claro")}]
                            onSelected: id => { Config.set("mode", id)
                                if (Config.themeSource === "wallpaper" && Wallpaper.current)
                                    Wallpaper.set(Wallpaper.current) } }
                    }
                    SiriusCard { // borda das janelas segue o tema da shell
                        Label { text: I18n.tr("Borda das janelas"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        SiriusChoiceRow { title: I18n.tr("Modo da borda"); current: Config.sysBorderMode
                            model: [{id:"tema",name:I18n.tr("Do tema")},{id:"fixa",name:I18n.tr("Cor fixa")},
                                    {id:"sem",name:I18n.tr("Sem borda")},{id:"sistema",name:I18n.tr("Do sistema")}]
                            onSelected: id => Config.sysSet("sysBorderMode", id, ["apply-hypr"]) }
                        Label { text: I18n.tr("Do tema: gradiente da cor primária ao acento, muda junto com wallpaper, preset e claro/escuro. Do sistema: a Sirius não mexe e vale o seu hyprland.lua.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        SiriusSliderRow { title: I18n.tr("Espessura da borda"); min: 0; max: 4; step: 1; unit: " px"
                            visible: Config.sysBorderMode === "tema" || Config.sysBorderMode === "fixa"
                            value: Config.sysBorderSize
                            onChanged: v => Config.sysSet("sysBorderSize", Math.round(v), ["apply-hypr"]) }
                        SiriusSwitchRow { title: I18n.tr("Gradiente na borda ativa")
                            sub: I18n.tr("Primária ao acento a 45°. Desligado: primária sólida.")
                            visible: Config.sysBorderMode === "tema"
                            on: Config.sysBorderGradient
                            onTapped: Config.sysSet("sysBorderGradient", !Config.sysBorderGradient, ["apply-hypr"]) }
                        ColorRow { title: I18n.tr("Cor da borda"); value: Config.sysBorderColor
                            visible: Config.sysBorderMode === "fixa"
                            onChanged: v => Config.sysSet("sysBorderColor", v, ["apply-hypr"]) }
                    }
                    SiriusCard { // wallpaper independe da fonte do tema
                        RowLayout { Layout.fillWidth: true
                            Label { text: I18n.tr("Wallpaper"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel; Layout.fillWidth: true }
                            Label { text: root.wallpapers.length + " " + I18n.tr("wallpapers encontrados")
                                font.pixelSize: Design.textCaption; color: Design.muted }
                            SiriusButton { text: I18n.tr("Aleatório")
                                enabledBtn: root.wallpapers.length > 0
                                onTapped: { const w = root.wallpapers[
                                        Math.floor(Math.random() * root.wallpapers.length)]
                                    Config.set("wallpaper", w); Config.set("wallpaperShader", ""); Wallpaper.set(w) } }
                            SiriusButton { text: I18n.tr("Abrir pasta")
                                onTapped: Quickshell.execDetached(
                                    ["xdg-open", Config.wallpaperDir]) } }
                        Label { text: I18n.tr("Pasta de wallpapers") + " · " + I18n.tr("Subpastas incluídas")
                            font.pixelSize: Design.textCaption; color: Design.muted }
                        RowLayout { Layout.fillWidth: true; spacing: Design.space8
                            Rectangle { Layout.fillWidth: true; height: 34; radius: Design.radiusSm; color: Design.inset
                                TextInput { id: wallpaperDirInput; anchors.fill: parent
                                    anchors.leftMargin: Design.space10; anchors.rightMargin: Design.space10
                                    verticalAlignment: TextInput.AlignVCenter; clip: true
                                    color: Theme.textColor; font.pixelSize: Design.textSmall
                                    text: Config.wallpaperDir
                                    onActiveFocusChanged: if (activeFocus) selectAll()
                                    onAccepted: { root.setWallpaperDir(text); focus = false } } }
                            Rectangle { width: applyDirLabel.implicitWidth + 24; height: 34; radius: Design.radiusPill
                                color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.32)
                                Label { id: applyDirLabel; anchors.centerIn: parent
                                    text: I18n.tr("Aplicar"); font.pixelSize: Design.textSmall }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; preventStealing: true
                                    onClicked: root.setWallpaperDir(wallpaperDirInput.text) } }
                            Rectangle { width: pickDirLabel.implicitWidth + 24; height: 34; radius: Design.radiusPill
                                color: Design.veilFaint
                                Label { id: pickDirLabel; anchors.centerIn: parent
                                    text: I18n.tr("Escolher pasta"); font.pixelSize: Design.textSmall }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; preventStealing: true
                                    onClicked: dirPicker.running = true } } }
                        Flow { Layout.fillWidth: true; spacing: Design.space8
                            visible: (Config.wallpaperRecentDirs || []).length > 1
                            Label { text: I18n.tr("Recentes"); font.pixelSize: Design.textCaption; color: Design.muted
                                height: 28; verticalAlignment: Text.AlignVCenter }
                            Repeater { model: Config.wallpaperRecentDirs
                                Rectangle { required property string modelData
                                    width: recentLabel.implicitWidth + 20; height: 28; radius: Design.radiusPill
                                    color: Config.wallpaperDir === modelData
                                        ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.32)
                                        : Design.veilFaint
                                    Label { id: recentLabel; anchors.centerIn: parent; font.pixelSize: Design.textCaption
                                        text: modelData.replace(Quickshell.env("HOME"), "~") }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; preventStealing: true
                                        onClicked: root.setWallpaperDir(modelData) } } } }
                        Label { visible: root.wallpapers.length === 0
                            text: I18n.tr("Nenhum wallpaper nesta pasta")
                            font.pixelSize: Design.textSmall; color: Design.muted }
                        GridLayout { columns: 4; columnSpacing: 8; rowSpacing: 8; Layout.fillWidth: true
                            Repeater { model: root.wallpapers
                                Rectangle { required property string modelData
                                    readonly property bool selected: Wallpaper.current === modelData
                                    Layout.fillWidth: true; Layout.preferredHeight: 62
                                    radius: Design.radiusSm; clip: true; color: Design.inset
                                    scale: wpMa.pressed ? Motion.pressScale
                                        : wpMa.containsMouse ? Motion.hoverScale : 1
                                    Behavior on scale { NumberAnimation { duration: wpMa.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeSettle } }
                                    Image { anchors.fill: parent
                                        fillMode: Image.PreserveAspectCrop; asynchronous: true
                                        sourceSize.width: 360
                                        source: "file://" + parent.modelData }
                                    Rectangle { anchors.fill: parent; color: "transparent"; radius: Design.radiusSm
                                        border.width: parent.selected ? 2 : 0
                                        border.color: Design.ink }
                                    Rectangle { visible: parent.selected
                                        anchors.top: parent.top; anchors.right: parent.right
                                        anchors.margins: Design.space5; width: 20; height: 20; radius: Design.radiusPill
                                        color: Theme.primary
                                        Label { anchors.centerIn: parent; text: "\u2713"
                                            font.pixelSize: Design.textCaption; font.bold: true
                                            color: Theme.onPrimaryColor } }
                                    Rectangle { visible: subLabel.text !== ""
                                        anchors.left: parent.left; anchors.bottom: parent.bottom
                                        anchors.margins: Design.space4; radius: 6; color: Qt.rgba(0,0,0,0.55)
                                        width: subLabel.implicitWidth + 10; height: 16
                                        Label { id: subLabel; anchors.centerIn: parent; font.pixelSize: Design.textMicro
                                            text: { const rel = modelData.slice(Config.wallpaperDir.length + 1)
                                                const i = rel.lastIndexOf("/")
                                                return i > 0 ? rel.slice(0, i) : "" } } }
                                    MouseArea { id: wpMa; anchors.fill: parent; hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor; preventStealing: true
                                        onClicked: { Config.set("wallpaper", parent.modelData); Config.set("wallpaperShader", ""); Wallpaper.set(parent.modelData) } } } } }
                    }
                    SiriusCard { // wallpaper animado por shader
                        Label { text: I18n.tr("Wallpaper animado"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Label { text: Config.wallpaperShader
                                ? I18n.tr("Shader em uso, reage à música pelas bandas do analisador. Pausa em tela cheia e na tela bloqueada.")
                                : I18n.tr("Escolha um wallpaper Sirius animado no seletor (Super+W) para ligar o shader.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        SiriusSwitchRow { title: I18n.tr("Animação ligada")
                            sub: I18n.tr("Desligado fica o quadro estático do mesmo shader.")
                            on: Config.wallpaperAnimated
                            onTapped: Config.set("wallpaperAnimated", !Config.wallpaperAnimated) }
                        SiriusChoiceRow { title: I18n.tr("Quadros por segundo"); current: String(Config.wallpaperFps)
                            visible: Config.wallpaperAnimated
                            model: [{id:"30",name:"30 FPS"},{id:"60",name:"60 FPS"}]
                            onSelected: id => Config.set("wallpaperFps", parseInt(id)) }
                        SiriusSwitchRow { title: I18n.tr("Reagir à música")
                            sub: I18n.tr("Usa as bandas do analisador, sem captura nova. Silêncio volta ao movimento calmo.")
                            visible: Config.wallpaperAnimated
                            on: Config.wallpaperReactive
                            onTapped: Config.set("wallpaperReactive", !Config.wallpaperReactive) }
                        SiriusSliderRow { title: I18n.tr("Intensidade da reação"); min: 0; max: 100; step: 5; unit: "%"
                            visible: Config.wallpaperAnimated && Config.wallpaperReactive
                            value: Config.wallpaperIntensity
                            onChanged: v => Config.set("wallpaperIntensity", Math.round(v)) }
                    }
                    SiriusCard { visible: Config.themeSource === "preset"
                        Label { text: I18n.tr("Temas pré-programados"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Repeater { model: Theme.presets
                            Rectangle { required property var modelData
                                Layout.fillWidth: true; height: 58; radius: Design.radiusMd
                                color: Config.themePreset === modelData.id
                                    ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22)
                                    : Design.veilFaint
                                RowLayout { anchors.fill: parent; anchors.margins: Design.space12; spacing: Design.space12
                                    Row { spacing: Design.space4
                                        Repeater { model: [modelData.background, modelData.surface, modelData.primary, modelData.tertiary, modelData.text]
                                            Rectangle { required property string modelData
                                                width: 20; height: 20; radius: Design.radiusPill; color: modelData } } }
                                    ColumnLayout { Layout.fillWidth: true; spacing: Design.space1
                                        Label { text: modelData.name; font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                                        Label { text: modelData.desc; font.pixelSize: Design.textCaption; color: Design.muted } } }
                                MouseArea { anchors.fill: parent; hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor; preventStealing: true
                                    onEntered: root.previewPreset = modelData
                                    onExited: if (root.previewPreset === modelData)
                                        root.previewPreset = null
                                    onClicked: Config.set("themePreset", modelData.id) } } }
                    }
                    SiriusCard { visible: Config.themeSource === "custom"
                        Label { text: I18n.tr("Minhas cores"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        ColorRow { title: I18n.tr("Primária"); value: Config.customColors.primary
                            onChanged: v => Config.setCustomColor("primary", v) }
                        ColorRow { title: I18n.tr("Fundo"); value: Config.customColors.background
                            onChanged: v => Config.setCustomColor("background", v) }
                        ColorRow { title: I18n.tr("Superfície"); value: Config.customColors.surface
                            onChanged: v => Config.setCustomColor("surface", v) }
                        ColorRow { title: I18n.tr("Texto"); value: Config.customColors.text
                            onChanged: v => Config.setCustomColor("text", v) }
                        ColorRow { title: I18n.tr("Acento"); value: Config.customColors.accent
                            onChanged: v => Config.setCustomColor("accent", v) }
                    }
                }

                Section { sid: "barra"; title: I18n.tr("Barra")
                    SiriusCard {
                        Label { text: I18n.tr("Prévia")
                            font.pixelSize: Design.textBody
                            font.weight: Design.weightLabel }
                        Loader { Layout.fillWidth: true
                            active: root.previewActive("barra")
                            sourceComponent: Component {
                            ThemePreview { mode: "bar"
                                barStyleOverride: root.previewBarStyle
                                caption: { const st = Config.barStyles.find(
                                        b => b.id === (root.previewBarStyle
                                            || Config.barStyle))
                                    return st ? st.name : "" } } } }
                    }
                    SiriusCard {
                        SiriusChoiceRow { title: I18n.tr("Estilo da barra"); current: Config.barStyle
                            model: Config.barStyles
                            onHovered: id => root.previewBarStyle = id
                            onSelected: id => Config.setBarStyle(id) }
                        Label { text: I18n.tr("Cada estilo guarda as próprias opções abaixo.")
                            font.pixelSize: Design.textCaption; color: Design.muted }
                        SiriusChoiceRow { title: I18n.tr("Posição"); current: Config.barPosition
                            model: [{id:"top",name:I18n.tr("Topo")},{id:"bottom",name:I18n.tr("Base")}]
                            onSelected: id => Config.set("barPosition", id) }
                        SiriusSliderRow { title: I18n.tr("Espessura"); min: 34; max: 64; step: 1; unit: " px"
                            value: Config.barOpt("thickness"); onChanged: v => Config.setBarOpt("thickness", Math.round(v)) }
                        SiriusSliderRow { title: I18n.tr("Margem da borda"); min: 0; max: 28; step: 1; unit: " px"
                            value: Config.barOpt("margin"); onChanged: v => Config.setBarOpt("margin", Math.round(v)) }
                        SiriusSliderRow { title: I18n.tr("Margem lateral"); min: 0; max: 240; step: 1; unit: " px"
                            value: Config.barOpt("sideMargin"); onChanged: v => Config.setBarOpt("sideMargin", Math.round(v)) }
                        SiriusSliderRow { title: I18n.tr("Espaçamento"); min: 2; max: 20; step: 1; unit: " px"
                            value: Config.barOpt("spacing"); onChanged: v => Config.setBarOpt("spacing", Math.round(v)) }
                        SiriusSliderRow { title: I18n.tr("Raio"); min: 0; max: 40; step: 1; unit: " px"
                            value: Config.barOpt("radius"); onChanged: v => Config.setBarOpt("radius", Math.round(v)) }
                        SiriusSliderRow { title: I18n.tr("Opacidade do fundo"); min: 0; max: 1; step: 0.01; decimals: 2
                            value: Config.barOpt("opacity"); onChanged: v => Config.setBarOpt("opacity", v) }
                        SiriusSwitchRow { title: I18n.tr("Restaurar padrão do estilo"); on: false
                            onTapped: Config.resetBarStyle() }
                        SiriusChoiceRow { title: I18n.tr("Logo de distro"); current: Config.logoDistro
                            model: [{id:"",name:I18n.tr("Automática")}].concat(Config.logoDistros)
                            onSelected: id => Config.setLogo(id) }
                        SiriusChoiceRow { title: I18n.tr("Cor da logo"); current: Config.logoColorMode
                            model: [{id:"original",name:I18n.tr("Original da distro")},
                                {id:"tema",name:I18n.tr("Seguir o tema")},
                                {id:"escolhida",name:I18n.tr("Cor escolhida")},
                                {id:"aleatoria",name:I18n.tr("Aleatória")}]
                            onSelected: id => Config.set("logoColorMode", id) }
                        ColorRow { title: I18n.tr("Cor escolhida"); value: Config.logoColor
                            visible: Config.logoColorMode === "escolhida"
                            onChanged: v => Config.set("logoColor", v) }
                        RowLayout { Layout.fillWidth: true; spacing: Design.space10
                            visible: Config.logoColorMode === "aleatoria"
                            Rectangle { width: 34; height: 34; radius: Design.radiusSm
                                color: Config.logoRandomColor }
                            Label { text: Config.logoRandomColor; font.pixelSize: Design.textBody
                                font.family: "JetBrainsMono Nerd Font"
                                Layout.fillWidth: true }
                            Rectangle { width: genLabel.implicitWidth + 28; height: 34; radius: Design.radiusPill
                                color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.32)
                                Label { id: genLabel; anchors.centerIn: parent
                                    text: I18n.tr("Gerar cor aleatória"); font.pixelSize: Design.textBody }
                                MouseArea { anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor; preventStealing: true
                                    onClicked: Config.randomLogoColor() } } }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Comportamento da barra"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        SiriusChoiceRow { title: I18n.tr("Ocultar a barra"); current: Config.barAutohide
                            model: [{id:"off",name:I18n.tr("Nunca")},
                                {id:"autohide",name:I18n.tr("Automaticamente")},
                                {id:"intellihide",name:I18n.tr("Quando uma janela encostar")}]
                            onSelected: id => Config.set("barAutohide", id) }
                        Label { text: I18n.tr("A barra some e volta ao encostar o mouse na borda da tela. Desligado é o padrão.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            Layout.fillWidth: true; wrapMode: Text.WordWrap }
                        SiriusSliderRow { title: I18n.tr("Tempo até ocultar"); min: 0; max: 3000; step: 100; unit: " ms"
                            visible: Config.barAutohide !== "off"
                            value: Config.barAutohideDelay
                            onChanged: v => Config.set("barAutohideDelay", Math.round(v)) }
                        SiriusSliderRow { title: I18n.tr("Largura da barra"); min: 40; max: 100; step: 1; unit: "%"
                            value: Config.barWidthPercent
                            onChanged: v => Config.set("barWidthPercent", Math.round(v)) }
                        SiriusChoiceRow { title: I18n.tr("Alinhamento da barra"); current: Config.barAlign
                            visible: Config.barWidthPercent < 100
                            model: [{id:"left",name:I18n.tr("Esquerda")},
                                {id:"center",name:I18n.tr("Centro")},
                                {id:"right",name:I18n.tr("Direita")}]
                            onSelected: id => Config.set("barAlign", id) }
                    }
                    SiriusCard {
                        id: barWidgetsCard
                        Label { text: I18n.tr("Widgets da barra"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Label { text: I18n.tr("Monte a barra como quiser: arraste entre as zonas, duplique, remova e adicione. O analisador fica travado no centro.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            Layout.fillWidth: true; wrapMode: Text.WordWrap }
                        Label { text: I18n.tr("A engrenagem abre os ajustes de cada widget: formato, cor, tamanho e ações de clique e scroll.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            Layout.fillWidth: true; wrapMode: Text.WordWrap }
                        SiriusChoiceRow { title: I18n.tr("Monitor"); current: root.barEditScreen
                            visible: Screens.multi
                            model: [{id:"",name:I18n.tr("Todos (layout geral)")}]
                                .concat(Screens.names.map(n => ({id:n, name:n})))
                            onSelected: id => root.barEditScreen = id }
                        Label { visible: Screens.multi && root.barEditScreen !== ""
                                && !Config.hasScreenLayout(root.barEditScreen)
                            text: I18n.tr("A primeira mudança cria o layout próprio deste monitor. Os outros seguem o layout geral.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            Layout.fillWidth: true; wrapMode: Text.WordWrap }
                        SiriusSwitchRow { title: I18n.tr("Usar layout geral neste monitor")
                            visible: Screens.multi && root.barEditScreen !== ""
                                && Config.hasScreenLayout(root.barEditScreen)
                            on: false
                            onTapped: Config.clearScreenLayout(root.barEditScreen) }
                        Repeater { id: zoneRepeater
                            model: [{zone:"left"},{zone:"center"},{zone:"right"}]
                            delegate: ColumnLayout {
                                id: zoneCol
                                required property var modelData
                                readonly property string zone: modelData.zone
                                property var widgetRep: widgetRepeater
                                Layout.fillWidth: true
                                spacing: Design.space8
                                Label { text: root.barZoneTitle(zoneCol.zone).toUpperCase()
                                    font.pixelSize: Design.textMicro; font.weight: Design.weightStrong
                                    color: Design.faint; font.letterSpacing: Design.letterSpacingEyebrow }
                                SiriusSwitchRow { title: root.widgetName("analyzer")
                                    visible: zoneCol.zone === "center"
                                    sub: I18n.tr("Analisador travado no centro; widgets do centro ficam ao redor dele.")
                                    on: Config.widgetVisible("analyzer")
                                    onTapped: Config.setWidgetVisible("analyzer",
                                        !Config.widgetVisible("analyzer")) }
                                Repeater { id: widgetRepeater
                                    model: root.barEditLayout[zoneCol.zone]
                                    delegate: ColumnLayout {
                                        required property var modelData
                                        required property int index
                                        Layout.fillWidth: true
                                        spacing: Design.space4
                                        BarWidgetRow {
                                            id: widgetRow
                                            widgetId: modelData.id
                                            title: root.widgetName(modelData.id)
                                            flatIndex: root.barFlatIndex(zoneCol.zone, index)
                                            flatCount: root.barFlatCount()
                                            on: Config.widgetVisible(modelData.id)
                                            onToggled: Config.setWidgetVisible(modelData.id,
                                                !Config.widgetVisible(modelData.id))
                                            onMoveSteps: steps => Config.moveWidgetFlat(
                                                modelData.id, steps, root.barEditScreen)
                                            onMoveZone: dir => root.barMoveZone(modelData.id, dir)
                                            onCycleZone: root.barCycleZone(modelData.id)
                                            onDuplicate: Config.duplicateWidget(
                                                modelData.id, root.barEditScreen)
                                            onRemove: Config.removeWidget(
                                                modelData.id, root.barEditScreen)
                                            onDragAboutToStart:
                                                widgetRow.slotOffsets =
                                                    root.barSlotOffsets(
                                                        zoneCol.zone, index)
                                            onSettings:
                                                root.barWidgetEditId =
                                                    root.barWidgetEditId
                                                        === modelData.id
                                                    ? "" : modelData.id }
                                        Loader { Layout.fillWidth: true
                                            property string wid: modelData.id
                                            property string wtype: modelData.type
                                            active: root.barWidgetEditId
                                                === modelData.id
                                            sourceComponent: widgetEditorComp
                                            onLoaded: {
                                                item.widgetId = wid
                                                item.widgetType = wtype
                                                item.widgetTitle =
                                                    root.widgetName(wid) } }
                                        RowLayout { Layout.fillWidth: true; spacing: Design.space8
                                            visible: modelData.type === "text"
                                            Label { text: I18n.tr("Texto do widget")
                                                font.pixelSize: Design.textCaption; color: Design.muted }
                                            Rectangle { Layout.fillWidth: true; height: 34
                                                radius: Design.radiusSm; color: Design.inset
                                                TextInput { anchors.fill: parent
                                                    anchors.leftMargin: Design.space10
                                                    anchors.rightMargin: Design.space10
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    clip: true; color: Theme.textColor
                                                    font.pixelSize: Design.textSmall
                                                    text: modelData.text || ""
                                                    onAccepted: Config.setWidgetEntry(
                                                        modelData.id, {text: text},
                                                        root.barEditScreen)
                                                    onActiveFocusChanged: if (!activeFocus)
                                                        Config.setWidgetEntry(modelData.id,
                                                            {text: text}, root.barEditScreen) } } }
                                        SiriusSliderRow { title: I18n.tr("Largura do espaçador")
                                            visible: modelData.type === "spacer"
                                            min: 2; max: 96; step: 1; unit: " px"
                                            value: modelData.size || 16
                                            onChanged: v => Config.setWidgetEntry(
                                                modelData.id, {size: Math.round(v)},
                                                root.barEditScreen) }
                                    } }
                            } }
                        Label { text: I18n.tr("Adicionar widget")
                            font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        SiriusChoiceRow { title: I18n.tr("Zona"); current: root.barAddZone
                            model: [{id:"left",name:I18n.tr("Esquerda")},
                                {id:"center",name:I18n.tr("Centro")},
                                {id:"right",name:I18n.tr("Direita")}]
                            onSelected: id => root.barAddZone = id }
                        Flow { Layout.fillWidth: true; spacing: Design.space8
                            Repeater { model: root.barAddableTypes()
                                delegate: SiriusChip {
                                    required property string modelData
                                    text: "+ " + root.widgetName(modelData)
                                    onTapped: Config.addWidget(modelData,
                                        root.barAddZone, root.barEditScreen) } } }
                        SiriusSwitchRow { title: I18n.tr("Restaurar layout")
                            on: false
                            onTapped: Config.resetBarLayout(root.barEditScreen) }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Bateria"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Label { text: I18n.tr("Sem bateria real, nenhum ícone aparece. A bateria mostrada na barra é escolhida no menu de bateria.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            Layout.fillWidth: true; wrapMode: Text.WordWrap }
                        SiriusSwitchRow { title: I18n.tr("Baterias de dispositivos")
                            sub: I18n.tr("Celular, controle, fone, mouse e teclado conectados")
                            on: Config.batteryShowDevices
                            onTapped: Config.set("batteryShowDevices", !Config.batteryShowDevices) }
                        SiriusSwitchRow { title: I18n.tr("Mostrar percentual")
                            on: Config.batteryShowPercent
                            onTapped: Config.set("batteryShowPercent", !Config.batteryShowPercent) }
                        SiriusSwitchRow { title: I18n.tr("Alertas de bateria fraca")
                            sub: I18n.tr("Som quando a bateria do notebook estiver fraca ou crítica")
                            on: Config.batteryLowAlerts
                            onTapped: Config.set("batteryLowAlerts", !Config.batteryLowAlerts) }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Relógio"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        SiriusChoiceRow { title: I18n.tr("Formato do relógio"); current: Config.clockFormat
                            model: [{id:"24",name:I18n.tr("24 horas")},{id:"12",name:I18n.tr("12 horas")}]
                            onSelected: id => Config.set("clockFormat", id) }
                        SiriusSwitchRow { title: I18n.tr("Mostrar data"); on: Config.clockShowDate
                            onTapped: Config.set("clockShowDate", !Config.clockShowDate) }
                        SiriusSwitchRow { title: I18n.tr("Mostrar segundos"); on: Config.clockShowSeconds
                            onTapped: Config.set("clockShowSeconds", !Config.clockShowSeconds) }
                    }
                }

                Section { sid: "perfil"; title: I18n.tr("Perfil")
                    SiriusCard {
                        RowLayout { Layout.fillWidth: true; spacing: Design.space16
                            ProfileAvatar { size: 72 }
                            ColumnLayout { Layout.fillWidth: true; spacing: Design.space2
                                Label { text: Profile.displayName
                                    font.pixelSize: Design.textHeadingSm
                                    font.weight: Design.weightStrong; color: Design.ink
                                    elide: Text.ElideRight; Layout.fillWidth: true }
                                Label { text: Profile.machineLine; visible: text !== ""
                                    font.pixelSize: Design.textSmall; color: Design.muted
                                    elide: Text.ElideRight; Layout.fillWidth: true }
                                Label { visible: Profile.avatarMode === "photo"
                                        && Profile.avatarPath === ""
                                    text: I18n.tr("Sem foto: a inicial do nome aparece no lugar.")
                                    font.pixelSize: Design.textCaption; color: Design.faint
                                    wrapMode: Text.WordWrap; Layout.fillWidth: true } } }
                        Label { text: I18n.tr("Nome exibido")
                            font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        SiriusSearchField { id: profileNameField
                            placeholder: Profile.systemName
                            Component.onCompleted: text = Config.profileDisplayName
                            onAccepted: Config.set("profileDisplayName", text.trim()) }
                        RowLayout { spacing: Design.space8
                            SiriusButton { text: I18n.tr("Salvar")
                                onTapped: Config.set("profileDisplayName", profileNameField.text.trim()) }
                            SiriusButton { text: I18n.tr("Usar dados do sistema")
                                onTapped: { profileNameField.text = ""
                                    Config.set("profileDisplayName", "")
                                    Config.set("profileAvatarMode", "photo")
                                    Config.set("profileAvatarLogo", "")
                                    Config.set("profileAvatarPath", ""); Profile.refresh() } } }
                    }
                }
                Section { sid: "paineis"; title: I18n.tr("Painéis")
                    SiriusCard {
                        Label { text: I18n.tr("Menus"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Loader { Layout.fillWidth: true
                            active: root.previewActive("paineis")
                            sourceComponent: Component {
                            ThemePreview { mode: "panel"
                                materialOverride: root.previewMaterial
                                caption: root.materialName(root.previewMaterial
                                    || Config.panelMaterialEffective) } } }
                        Label { font.pixelSize: Design.textCaption; color: Design.muted
                            text: I18n.tr("Opacidade") + " " + Config.panelOpacity.toFixed(2)
                                + " · " + I18n.tr("Raio dos cantos") + " " + Config.panelRadius + " px"
                                + " · " + I18n.tr("Blur do compositor") + " "
                                + (Config.panelBlur ? I18n.tr("Ligado") : I18n.tr("Desligado")) }
                        SiriusChoiceRow { title: I18n.tr("Tom das superfícies"); current: Config.surfaceTone
                            model: [{id:"cinza",name:I18n.tr("Cinza tingido")},{id:"preto-profundo",name:I18n.tr("Preto profundo")}]
                            onSelected: id => Config.set("surfaceTone", id) }
                        SiriusChoiceRow { title: I18n.tr("Material dos menus")
                            current: Config.panelMaterialEffective
                            model: [{id:"opaco",name:I18n.tr("Opaco")},
                                {id:"mica",name:I18n.tr("Mica")},
                                {id:"translucido",name:I18n.tr("Translúcido")},
                                {id:"vidro",name:I18n.tr("Vidro fosco")},
                                {id:"tingido",name:I18n.tr("Tingido")},
                                {id:"acrilico",name:I18n.tr("Acrílico")},
                                {id:"aurora",name:I18n.tr("Aurora")},
                                {id:"gotas",name:I18n.tr("Gotas")},
                                {id:"fluido",name:I18n.tr("Fluido")},
                                {id:"geada",name:I18n.tr("Geada")},
                                {id:"nevoa",name:I18n.tr("Névoa")},
                                {id:"miragem",name:I18n.tr("Miragem")},
                                {id:"prisma",name:I18n.tr("Prisma")},
                                {id:"ondulacao",name:I18n.tr("Ondulação")},
                                {id:"agua",name:I18n.tr("Água")}]
                            onHovered: id => root.previewMaterial = id
                            onSelected: id => Config.setPanelMaterial(id) }
                        Label { text: I18n.tr("Opaco e mica são os mais leves, sem blur. Vidro fosco e tingido borram o fundo; acrílico, aurora, gotas, fluido, geada, névoa, miragem, prisma, ondulação e água são variantes do Hyprland, valem pro compositor inteiro e custam mais GPU. A opacidade abaixo controla a força.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        SiriusChoiceRow { title: I18n.tr("Blur atrás de")
                            current: Config.panelBlurScope
                            model: [{id:"ambos",name:I18n.tr("Menus e barra")},
                                {id:"menus",name:I18n.tr("Só menus")},
                                {id:"barra",name:I18n.tr("Só barra")},
                                {id:"nenhum",name:I18n.tr("Nenhum")}]
                            onSelected: id => Config.set("panelBlurScope", id) }
                        SiriusSliderRow { title: I18n.tr("Opacidade"); min: 0.3; max: 1; step: 0.01; decimals: 2
                            value: Config.panelOpacity; onChanged: v => Config.set("panelOpacity", v) }
                        SiriusSliderRow { title: I18n.tr("Raio dos cantos"); min: 0; max: 36; step: 1; unit: " px"
                            value: Config.panelRadius; onChanged: v => Config.set("panelRadius", Math.round(v)) }
                        SiriusSwitchRow { title: I18n.tr("Blur do compositor")
                            sub: I18n.tr(I18n.tr("Desligar troca o namespace das superfícies pra fora da regra de blur do Hyprland."))
                            on: Config.panelBlur
                            onTapped: Config.set("panelBlur", !Config.panelBlur) }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Janelas e apps"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        SiriusSliderRow { title: I18n.tr("Opacidade dos apps (ativo)"); min: 0.5; max: 1; step: 0.01; decimals: 2
                            value: Config.sysAppsOpacity
                            onChanged: v => Config.sysSet("sysAppsOpacity", v, ["apply-hypr"]) }
                        SiriusSliderRow { title: I18n.tr("Opacidade dos apps (inativo)"); min: 0.5; max: 1; step: 0.01; decimals: 2
                            value: Config.sysAppsOpacityInactive
                            onChanged: v => Config.sysSet("sysAppsOpacityInactive", v, ["apply-hypr"]) }
                        SiriusSwitchRow { title: I18n.tr("Blur do compositor"); sub: I18n.tr("Blur atrás de janelas e painéis translúcidos.")
                            on: Config.sysBlurEnabled
                            onTapped: Config.sysSet("sysBlurEnabled", !Config.sysBlurEnabled, ["apply-hypr"]) }
                        SiriusSliderRow { title: I18n.tr("Tamanho do blur"); min: 1; max: 20; step: 1; unit: " px"
                            value: Config.sysBlurSize
                            onChanged: v => Config.sysSet("sysBlurSize", Math.round(v), ["apply-hypr"]) }
                        SiriusSliderRow { title: I18n.tr("Passes do blur"); min: 1; max: 10; step: 1
                            value: Config.sysBlurPasses
                            onChanged: v => Config.sysSet("sysBlurPasses", Math.round(v), ["apply-hypr"]) }
                        SiriusSliderRow { title: I18n.tr("Ruído do blur"); min: 0; max: 0.2; step: 0.001; decimals: 3
                            value: Config.sysBlurNoise
                            onChanged: v => Config.sysSet("sysBlurNoise", v, ["apply-hypr"]) }
                        SiriusSliderRow { title: I18n.tr("Contraste do blur"); min: 0.5; max: 1.5; step: 0.01; decimals: 2
                            value: Config.sysBlurContrast
                            onChanged: v => Config.sysSet("sysBlurContrast", v, ["apply-hypr"]) }
                        SiriusSliderRow { title: I18n.tr("Brilho do blur"); min: 0.5; max: 1.5; step: 0.01; decimals: 2
                            value: Config.sysBlurBrightness
                            onChanged: v => Config.sysSet("sysBlurBrightness", v, ["apply-hypr"]) }
                        SiriusSliderRow { title: I18n.tr("Saturação do blur"); min: 0; max: 1; step: 0.01; decimals: 2
                            value: Config.sysBlurVibrancy
                            onChanged: v => Config.sysSet("sysBlurVibrancy", v, ["apply-hypr"]) }
                        SiriusSliderRow { title: I18n.tr("Saturação nas áreas escuras"); min: 0; max: 1; step: 0.01; decimals: 2
                            value: Config.sysBlurVibrancyDarkness
                            onChanged: v => Config.sysSet("sysBlurVibrancyDarkness", v, ["apply-hypr"]) }
                        SiriusSliderRow { title: I18n.tr("Limiar de alfa do blur"); min: 0; max: 0.9; step: 0.01; decimals: 2
                            value: Config.sysBlurIgnoreAlpha
                            onChanged: v => Config.sysSet("sysBlurIgnoreAlpha", v, ["apply-hypr"]) }
                        SiriusSwitchRow { title: I18n.tr("Blur enxerga através das janelas")
                            sub: I18n.tr("Janelas flutuantes borram o fundo ignorando as janelas em mosaico. Mais leve.")
                            on: Config.sysBlurXray
                            onTapped: Config.sysSet("sysBlurXray", !Config.sysBlurXray, ["apply-hypr"]) }
                        SiriusSwitchRow { title: I18n.tr("Blur nos popups")
                            sub: I18n.tr("Menus de contexto e popups dos apps também borram o fundo.")
                            on: Config.sysBlurPopups
                            onTapped: Config.sysSet("sysBlurPopups", !Config.sysBlurPopups, ["apply-hypr"]) }
                        SiriusSwitchRow { title: I18n.tr("Blur proporcional")
                            sub: I18n.tr("A força do blur acompanha a opacidade de cada pixel.")
                            on: Config.sysBlurProportional
                            onTapped: Config.sysSet("sysBlurProportional", !Config.sysBlurProportional, ["apply-hypr"]) }
                        SiriusSwitchRow { title: I18n.tr("Blur no workspace especial")
                            sub: I18n.tr("Borra o fundo atrás do workspace especial. Caro em GPU.")
                            on: Config.sysBlurSpecial
                            onTapped: Config.sysSet("sysBlurSpecial", !Config.sysBlurSpecial, ["apply-hypr"]) }
                        SiriusSwitchRow { title: I18n.tr("Sombras das janelas"); on: Config.sysShadows
                            onTapped: Config.sysSet("sysShadows", !Config.sysShadows, ["apply-hypr"]) }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Transparência por app (1.00 = sem regra)"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Repeater { model: root.knownApps
                            SiriusSliderRow { required property var modelData
                                title: modelData.name; min: 0.5; max: 1; step: 0.01; decimals: 2
                                value: Config.sysAppOpacity[modelData.cls] ?? 1
                                onChanged: v => { Config.setAppOpacity(modelData.cls, v); Config.sysRun(["apply-hypr"]) } } }
                        Label { text: I18n.tr("Abertos agora: ") + (root.sysInfo.openApps || []).join(", ")
                            font.pixelSize: Design.textCaption; color: Design.muted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Animações"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Rectangle { Layout.fillWidth: true; height: 84; radius: Design.radiusMd
                            color: Design.inset
                            Label { anchors.left: parent.left; anchors.leftMargin: Design.space16
                                anchors.verticalCenter: parent.verticalCenter
                                text: I18n.tr("Estilo"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                            Rectangle { id: previewDot; width: 20; height: 20; radius: Design.radiusPill; color: Theme.primary
                                anchors.centerIn: parent
                                transform: Translate { id: previewShift }
                                ParallelAnimation { id: previewAnim
                                    NumberAnimation { target: previewDot; property: "scale"
                                        from: Motion.revealScale; to: 1; duration: Motion.enter
                                        easing.type: Motion.easeReveal; easing.overshoot: Motion.overshoot }
                                    NumberAnimation { target: previewDot; property: "opacity"
                                        from: 0.25; to: 1; duration: Motion.enter; easing.type: Motion.easeOut }
                                    NumberAnimation { target: previewShift; property: "y"
                                        from: Motion.revealShift; to: 0; duration: Motion.enter
                                        easing.type: Motion.easeReveal; easing.overshoot: Motion.overshoot } } } }
                        Flow { Layout.fillWidth: true; spacing: Design.space8
                            Repeater { model: Motion.styles
                                Rectangle { required property var modelData
                                    width: animLabel.implicitWidth + 24; height: 34; radius: Design.radiusPill
                                    color: Config.animationStyle === modelData.id
                                        ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.32)
                                        : Design.veilFaint
                                    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                                    scale: animMa.pressed ? Motion.pressScale
                                        : animMa.containsMouse ? Motion.hoverScale : 1
                                    Behavior on scale { NumberAnimation { duration: animMa.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeSettle } }
                                    Label { id: animLabel; anchors.centerIn: parent
                                        text: modelData.name; font.pixelSize: Design.textSmall }
                                    MouseArea { id: animMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; preventStealing: true
                                        onClicked: { Config.set("animationStyle", modelData.id); previewAnim.restart() } } } } }
                        Repeater { model: Motion.styles
                            Label { required property var modelData
                                visible: Config.animationStyle === modelData.id
                                text: modelData.desc; font.pixelSize: Design.textCaption; color: Design.muted } }
                    }
                }



                Section { sid: "tokens"; title: I18n.tr("Tokens visuais")
                    SiriusCard {
                        Label { text: I18n.tr("Prévia"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Rectangle { Layout.fillWidth: true
                            implicitHeight: tokensPreviewCol.implicitHeight
                                + Design.panelPad * 2
                            radius: Config.panelRadius; color: Theme.panelColor
                            border.width: Design.panelBorderWidth
                            border.color: Design.panelBorderColor
                            ColumnLayout { id: tokensPreviewCol
                                anchors.fill: parent
                                anchors.margins: Design.panelPad
                                spacing: Design.space10
                                RowLayout { Layout.fillWidth: true; spacing: Design.rowGap
                                    Label { text: I18n.tr("Painéis")
                                        font.pixelSize: Design.textTitle
                                        font.weight: Design.weightStrong }
                                    Label { text: I18n.tr("Texto secundário")
                                        font.pixelSize: Design.textCaption
                                        color: Design.muted; Layout.fillWidth: true }
                                    Repeater { model: [Design.danger, Design.success, Design.warning]
                                        Rectangle { required property var modelData
                                            width: 12; height: 12
                                            radius: Design.radiusPill
                                            color: modelData } } }
                                Rectangle { Layout.fillWidth: true; height: 44
                                    radius: Design.radiusLg; color: Design.surface1
                                    border.width: 1; border.color: Design.hairline
                                    RowLayout { anchors.fill: parent
                                        anchors.leftMargin: Design.cardPad
                                        anchors.rightMargin: Design.cardPad
                                        spacing: Design.rowGap
                                        Label { text: "\uf111"
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: Design.iconLg
                                            color: Design.ink }
                                        Rectangle { width: 92; height: Design.chipH
                                            radius: Design.radiusPill
                                            color: Design.activeBgStrong
                                            Label { anchors.centerIn: parent
                                                text: I18n.tr("Seleção")
                                                font.pixelSize: Design.textCaption } }
                                        Rectangle { width: 72; height: Design.chipH
                                            radius: Design.radiusPill
                                            color: Design.hoverBg
                                            Label { anchors.centerIn: parent
                                                text: I18n.tr("Hover")
                                                font.pixelSize: Design.textCaption } }
                                        Item { Layout.fillWidth: true } } } } }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Densidade e espaçamento"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        SiriusChoiceRow { title: I18n.tr("Densidade"); current: Config.density
                            model: [{id:"compacta",name:I18n.tr("Compacta")},
                                {id:"normal",name:I18n.tr("Normal")},
                                {id:"confortavel",name:I18n.tr("Confortável")}]
                            onSelected: id => Config.set("density", id) }
                        SiriusSliderRow { title: I18n.tr("Espaçamento"); min: 70; max: 140; step: 1; unit: "%"
                            value: Config.spacingScale
                            onChanged: v => Config.set("spacingScale", Math.round(v)) }
                        Label { text: I18n.tr("A densidade muda respiros e alturas das linhas; o espaçamento afina por cima dela. Normal em 100% é o visual de sempre.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        SiriusActionRow { title: I18n.tr("Restaurar padrão deste grupo")
                            onTapped: Config.resetVisualGroup("density") }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Raios por superfície"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        SiriusSliderRow { title: I18n.tr("Raio do painel"); min: 0; max: 36; step: 1; unit: " px"
                            value: Config.panelRadius
                            onChanged: v => Config.set("panelRadius", Math.round(v)) }
                        SiriusSliderRow { title: I18n.tr("Raio do card"); min: 0; max: 32; step: 1; unit: " px"
                            value: Config.cardRadius
                            onChanged: v => Config.set("cardRadius", Math.round(v)) }
                        SiriusSliderRow { title: I18n.tr("Raio da cápsula"); min: 0; max: 40; step: 1; unit: " px"
                            value: Config.barOpt("radius")
                            onChanged: v => Config.setBarOpt("radius", Math.round(v)) }
                        SiriusActionRow { title: I18n.tr("Restaurar padrão deste grupo")
                            onTapped: Config.resetVisualGroup("radius") }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Larguras dos painéis"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        SiriusSliderRow { title: I18n.tr("Menu principal"); min: 720; max: 1600; step: 10; unit: " px"
                            value: Config.panelWidth
                            onChanged: v => Config.set("panelWidth", Math.round(v)) }
                        SiriusSliderRow { title: I18n.tr("Menu de início"); min: 900; max: 1800; step: 10; unit: " px"
                            value: Config.panelWidthHome
                            onChanged: v => Config.set("panelWidthHome", Math.round(v)) }
                        SiriusSliderRow { title: I18n.tr("Menu compacto"); min: 400; max: 800; step: 10; unit: " px"
                            value: Config.compactWidth
                            onChanged: v => Config.set("compactWidth", Math.round(v)) }
                        Label { text: I18n.tr("A largura nunca passa da tela: em monitor menor, o menu encolhe até caber.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        SiriusActionRow { title: I18n.tr("Restaurar padrão deste grupo")
                            onTapped: Config.resetVisualGroup("width") }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Velocidade das animações"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        SiriusChoiceRow { title: I18n.tr("Animações"); current: Config.animationStyle
                            model: Motion.styles.map(s => ({id: s.id, name: s.name}))
                            onSelected: id => Config.set("animationStyle", id) }
                        SiriusSliderRow { title: I18n.tr("Velocidade global"); min: 50; max: 200; step: 5; unit: "%"
                            value: Config.animSpeed
                            onChanged: v => Config.set("animSpeed", Math.round(v)) }
                        SiriusSliderRow { title: I18n.tr("Velocidade ao abrir"); min: 50; max: 200; step: 5; unit: "%"
                            value: Config.animEnterSpeed
                            onChanged: v => Config.set("animEnterSpeed", Math.round(v)) }
                        SiriusSliderRow { title: I18n.tr("Velocidade ao fechar"); min: 50; max: 200; step: 5; unit: "%"
                            value: Config.animExitSpeed
                            onChanged: v => Config.set("animExitSpeed", Math.round(v)) }
                        Label { text: I18n.tr("100% é a duração do estilo escolhido; 200% abre e fecha na metade do tempo.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        SiriusActionRow { title: I18n.tr("Restaurar padrão deste grupo")
                            onTapped: Config.resetVisualGroup("animation") }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Tamanho dos ícones"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        SiriusSliderRow { title: I18n.tr("Escala dos ícones"); min: 70; max: 150; step: 1; unit: "%"
                            value: Config.iconScale
                            onChanged: v => Config.set("iconScale", Math.round(v)) }
                        Label { text: I18n.tr("Vale pros ícones da interface, por cima da escala da fonte.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        SiriusActionRow { title: I18n.tr("Restaurar padrão deste grupo")
                            onTapped: Config.resetVisualGroup("icon") }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Cores por papel"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Label { text: I18n.tr("Seguir a paleta é o padrão. Hover, seleção, borda e fundo do card entram como véu translúcido, pra não virar bloco sólido.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        Repeater { model: root.roleColorDefs
                            ColumnLayout { required property var modelData
                                Layout.fillWidth: true; spacing: Design.space6
                                readonly property bool follows:
                                    !(Config.roleColors || {})[modelData.id]
                                SiriusSwitchRow { title: modelData.title
                                    sub: I18n.tr("Seguir a paleta")
                                    on: parent.follows
                                    onTapped: Config.setRoleColor(modelData.id,
                                        parent.follows
                                            ? Design.roleHex(modelData.id) : "") }
                                ColorRow { title: modelData.title
                                    visible: !parent.follows
                                    value: Design.roleHex(modelData.id)
                                    onChanged: v => Config.setRoleColor(
                                        modelData.id, v) } } }
                        SiriusActionRow { title: I18n.tr("Restaurar padrão deste grupo")
                            onTapped: Config.resetVisualGroup("colors") }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Sombra e borda do painel"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        SiriusSwitchRow { title: I18n.tr("Sombra dos painéis")
                            on: Config.shadowEnabled
                            onTapped: Config.set("shadowEnabled", !Config.shadowEnabled) }
                        SiriusSliderRow { title: I18n.tr("Tamanho da sombra"); min: 0; max: 60; step: 1; unit: " px"
                            value: Config.shadowSize
                            onChanged: v => Config.set("shadowSize", Math.round(v)) }
                        SiriusSliderRow { title: I18n.tr("Deslocamento da sombra"); min: 0; max: 32; step: 1; unit: " px"
                            value: Config.shadowOffset
                            onChanged: v => Config.set("shadowOffset", Math.round(v)) }
                        SiriusSliderRow { title: I18n.tr("Espessura da borda"); min: 0; max: 4; step: 1; unit: " px"
                            value: Config.panelBorderWidth
                            onChanged: v => Config.set("panelBorderWidth", Math.round(v)) }
                        SiriusSwitchRow { title: I18n.tr("Cor da borda")
                            sub: I18n.tr("Seguir a paleta")
                            on: Config.panelBorderColor === ""
                            onTapped: Config.set("panelBorderColor",
                                Config.panelBorderColor === ""
                                    ? Design.roleHex("border") : "") }
                        ColorRow { title: I18n.tr("Cor da borda")
                            visible: Config.panelBorderColor !== ""
                            value: Config.panelBorderColor || Design.roleHex("border")
                            onChanged: v => Config.set("panelBorderColor", v) }
                        SiriusActionRow { title: I18n.tr("Restaurar padrão deste grupo")
                            onTapped: Config.resetVisualGroup("shadow") }
                    }
                }

                Section { sid: "desktop"; title: I18n.tr("Desktop")
                    SiriusCard {
                        SiriusSwitchRow { title: I18n.tr("Dashboard Clássico")
                            sub: I18n.tr("Relógio gigante, sistema, fetch, cmatrix, player e espectro nas posições da foto. Desligar restaura seu layout anterior.")
                            on: Config.dashClassicoEnabled
                            onTapped: Quickshell.execDetached(["qs","-c","sirius-shell","ipc","call","sirius-desktop","classico"]) }
                        SiriusSwitchRow { title: I18n.tr("Dashboard Terminal")
                            sub: I18n.tr("Fetch, cmatrix, htop e pipes em janelas de terminal lado a lado. Desligar restaura seu layout anterior.")
                            on: Config.dashTerminalEnabled
                            onTapped: Quickshell.execDetached(["qs","-c","sirius-shell","ipc","call","sirius-desktop","terminal"]) }
                        SiriusSwitchRow { title: I18n.tr("Dashboard Música")
                            sub: I18n.tr("Player com capa em destaque, espectro em faixa larga e relógio. Desligar restaura seu layout anterior.")
                            on: Config.musicDashEnabled
                            onTapped: Quickshell.execDetached(["qs","-c","sirius-shell","ipc","call","sirius-desktop","musica"]) }
                        SiriusSwitchRow { title: I18n.tr("Dashboard Minimalista")
                            sub: I18n.tr("Só relógio e clima, centralizados e com muito respiro — feito pra print. Desligar restaura seu layout anterior.")
                            on: Config.dashMinimalEnabled
                            onTapped: Quickshell.execDetached(["qs","-c","sirius-shell","ipc","call","sirius-desktop","dashminimal"]) }
                        SiriusSwitchRow { title: I18n.tr("Prateleira de arquivos")
                            sub: I18n.tr("Aba na borda direita: solte arquivos pra guardar, enviar pro celular pelo KDE Connect ou copiar o caminho.")
                            on: Config.shelfEnabled
                            onTapped: Config.set("shelfEnabled", !Config.shelfEnabled) }
                        SiriusSwitchRow { title: I18n.tr("Widgets no desktop")
                            sub: I18n.tr("Botão direito no desktop abre o menu de widgets.")
                            on: Config.desktopEnabled
                            onTapped: Config.set("desktopEnabled", !Config.desktopEnabled) }
                        SiriusSwitchRow { title: I18n.tr("Mostrar grade")
                            sub: I18n.tr("Grade de encaixe")
                            on: Config.desktopGridShow
                            onTapped: Config.set("desktopGridShow", !Config.desktopGridShow) }
                        SiriusChoiceRow { title: I18n.tr("Estilo dos widgets"); current: Config.desktopStyle
                            model: [{id:"vidro",name:I18n.tr("Vidro")},{id:"solido",name:I18n.tr("Sólido")},
                                    {id:"minimalista",name:I18n.tr("Minimalista")},{id:"contorno",name:I18n.tr("Contorno")},
                                    {id:"colorido",name:I18n.tr("Colorido")}]
                            onHovered: id => root.previewDesktopStyle = id
                            onSelected: id => Config.set("desktopStyle", id) }
                        Loader { Layout.fillWidth: true
                            active: root.previewActive("desktop")
                            sourceComponent: Component {
                            ThemePreview { mode: "desktop"
                                desktopStyleOverride: root.previewDesktopStyle } } }
                        SiriusActionRow { title: I18n.tr("Editar widgets")
                            onTapped: Quickshell.execDetached(["qs","-c","sirius-shell","ipc","call","sirius-desktop","edit"]) }
                        SiriusActionRow { title: I18n.tr("Organizar widgets")
                            onTapped: Quickshell.execDetached(["qs","-c","sirius-shell","ipc","call","sirius-desktop","organize"]) }
                        SiriusActionRow { title: I18n.tr("Restaurar layout")
                            onTapped: Quickshell.execDetached(["qs","-c","sirius-shell","ipc","call","sirius-desktop","reset"]) }
                    }
                    SiriusCard {
                        SiriusSwitchRow { title: I18n.tr("Ícones da área de trabalho")
                            sub: I18n.tr("Apps fixados, pastas e arquivos sobre o wallpaper, como no Windows. Desligado por padrão; botão direito no desktop adiciona e organiza.")
                            on: Config.desktopIconsEnabled
                            onTapped: Config.set("desktopIconsEnabled", !Config.desktopIconsEnabled) }
                        SiriusSwitchRow { title: I18n.tr("Alinhar ícones à grade")
                            sub: I18n.tr("Ícones encaixam na grade ao arrastar. Desligado, ficam onde você soltar.")
                            on: Config.desktopIconsSnap
                            onTapped: Quickshell.execDetached(["qs","-c","sirius-shell","ipc","call","sirius-desktop","iconsSnap"]) }
                        SiriusSliderRow { title: I18n.tr("Tamanho dos ícones")
                            min: 32; max: 96; step: 4; unit: " px"
                            value: Config.desktopIconSize
                            onChanged: v => Config.set("desktopIconSize", Math.round(v)) }
                        SiriusSliderRow { title: I18n.tr("Espaçamento dos ícones")
                            min: 8; max: 40; step: 2; unit: " px"
                            value: Config.desktopIconSpacing
                            onChanged: v => Config.set("desktopIconSpacing", Math.round(v)) }
                        SiriusActionRow { title: I18n.tr("Adicionar aplicativo…")
                            onTapped: Quickshell.execDetached(["qs","-c","sirius-shell","ipc","call","sirius-desktop","iconsAddApp"]) }
                        SiriusActionRow { title: I18n.tr("Adicionar pasta…")
                            onTapped: Quickshell.execDetached(["qs","-c","sirius-shell","ipc","call","sirius-desktop","iconsAddFolder"]) }
                        SiriusActionRow { title: I18n.tr("Adicionar arquivo…")
                            onTapped: Quickshell.execDetached(["qs","-c","sirius-shell","ipc","call","sirius-desktop","iconsAddFile"]) }
                        SiriusActionRow { title: I18n.tr("Organizar ícones")
                            onTapped: Quickshell.execDetached(["qs","-c","sirius-shell","ipc","call","sirius-desktop","iconsOrganize"]) }
                    }
                    SiriusCard {
                        SiriusChoiceRow { title: I18n.tr("Chuva Matrix"); current: Config.cmatrixColor
                            model: [{id:"tema",name:I18n.tr("Do tema")},{id:"verde",name:I18n.tr("Verde clássico")}]
                            onSelected: id => Config.set("cmatrixColor", id) }
                        SiriusSliderRow { title: I18n.tr("Velocidade da chuva")
                            min: 0.3; max: 2.5; step: 0.1; decimals: 1; unit: "x"
                            value: Config.cmatrixSpeed
                            onChanged: v => Config.set("cmatrixSpeed", v) }
                        SiriusSliderRow { title: I18n.tr("Densidade da chuva")
                            min: 0.15; max: 1; step: 0.05; decimals: 2
                            value: Config.cmatrixDensity
                            onChanged: v => Config.set("cmatrixDensity", v) }
                        SiriusSliderRow { title: I18n.tr("Velocidade dos canos")
                            min: 0.3; max: 2.5; step: 0.1; decimals: 1; unit: "x"
                            value: Config.pipesSpeed
                            onChanged: v => Config.set("pipesSpeed", v) }
                        SiriusSliderRow { title: I18n.tr("Densidade dos canos")
                            min: 0.1; max: 1; step: 0.05; decimals: 2
                            value: Config.pipesDensity
                            onChanged: v => Config.set("pipesDensity", v) }
                        SiriusSliderRow { title: I18n.tr("Tamanho dos caracteres")
                            min: 9; max: 28; step: 1; unit: " px"
                            value: Config.cmatrixSize
                            onChanged: v => Config.set("cmatrixSize", Math.round(v)) }
                    }
                }

                Section { sid: "fonte"; title: I18n.tr("Fonte")
                    SiriusCard {
                        SiriusChoiceRow { title: I18n.tr("Aplicar em"); current: root.fontTarget
                            model: [{id:"interface",name:I18n.tr("Interface")},
                                    {id:"terminal",name:I18n.tr("Terminal")},
                                    {id:"mono",name:I18n.tr("Fonte mono")}]
                            onSelected: id => root.fontTarget = id }
                        SiriusSliderRow { title: I18n.tr("Escala da interface")
                            min: 0.8; max: 1.35; step: 0.01; decimals: 2
                            value: Config.fontScale
                            onChanged: v => Config.set("fontScale", v) }
                        Label { text: I18n.tr("Prévia: \u201cVocê não é o primeiro a passar por aqui\u201d — 0123456789")
                            wrapMode: Text.WordWrap; Layout.fillWidth: true
                            font.family: root.previewFont !== ""
                                ? root.previewFont : root.currentFont()
                            font.pixelSize: Math.round(16 * Config.fontScale) }
                        Label { text: I18n.tr("Em uso: ")
                                + (root.previewFont !== ""
                                    ? root.previewFont : root.currentFont())
                            font.pixelSize: Design.textCaption; color: Design.muted }
                        Label { text: root.catalogMsg; visible: text !== ""
                            font.pixelSize: Design.textSmall; color: Theme.primary
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    SiriusCard {
                        RowLayout { Layout.fillWidth: true
                            Label { text: I18n.tr("Instaladas")
                                font.pixelSize: Design.textBody; font.weight: Design.weightLabel
                                Layout.fillWidth: true }
                            Label { text: root.fontData.installed.length + " " + I18n.tr("famílias")
                                font.pixelSize: Design.textCaption; color: Design.muted } }
                        SiriusSearchField { placeholder: I18n.tr("Buscar fonte instalada ou no catálogo…")
                            onEdited: t => { root.fontQuery = t; root.fontLimit = 12 } }
                        Flow { Layout.fillWidth: true; spacing: Design.space8
                            Repeater { model: root.fontData.installed.filter(f =>
                                    root.fontQuery === "" || f.family.toLowerCase()
                                        .includes(root.fontQuery.toLowerCase()))
                                Rectangle { required property var modelData
                                    width: instLabel.implicitWidth + 24; height: 34
                                    radius: Design.radiusLg
                                    color: root.currentFont() === modelData.family
                                        ? Qt.rgba(Theme.primary.r, Theme.primary.g,
                                            Theme.primary.b, 0.34)
                                        : Design.veilFaint
                                    Label { id: instLabel; anchors.centerIn: parent
                                        text: modelData.family + (modelData.mono ? " · mono" : "")
                                        font.family: modelData.family; font.pixelSize: Design.textSmall }
                                    MouseArea { anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        preventStealing: true
                                        onEntered: root.previewFont = modelData.family
                                        onExited: if (root.previewFont === modelData.family)
                                            root.previewFont = ""
                                        onClicked: root.applyFont(modelData.family) } } } }
                    }
                    SiriusCard {
                        RowLayout { Layout.fillWidth: true
                            Label { text: I18n.tr("Catálogo pra baixar")
                                font.pixelSize: Design.textBody; font.weight: Design.weightLabel
                                Layout.fillWidth: true }
                            Label { text: "Google Fonts · Nerd Fonts"
                                font.pixelSize: Design.textCaption; color: Design.muted } }
                        SiriusChoiceRow { title: I18n.tr("Categoria"); current: root.fontCat
                            model: [{id:"todas",name:I18n.tr("Todas")},
                                    {id:"sans",name:"Sans"},
                                    {id:"serif",name:"Serif"},
                                    {id:"mono",name:"Mono"},
                                    {id:"nerd",name:"Nerd Font"}]
                            onSelected: id => { root.fontCat = id; root.fontLimit = 12 } }
                        SiriusLoading { visible: root.fontData.catalog.length === 0; skeleton: true
                            text: I18n.tr("Carregando catálogo…") }
                        Repeater { model: root.fontData.catalog.filter(f =>
                                (root.fontCat === "todas" || f.category === root.fontCat)
                                && (root.fontQuery === "" || f.family.toLowerCase()
                                    .includes(root.fontQuery.toLowerCase())))
                                .slice(0, root.fontLimit)
                            Rectangle { required property var modelData
                                Layout.fillWidth: true; radius: Design.radiusMd
                                color: Design.surface1
                                implicitHeight: fontRow.implicitHeight + 20
                                FontLoader { id: previewLoader
                                    source: modelData.installed ? "" : modelData.preview }
                                RowLayout { id: fontRow; anchors.fill: parent
                                    anchors.margins: Design.space10; spacing: Design.space12
                                    ColumnLayout { Layout.fillWidth: true; spacing: Design.space2
                                        Label { text: modelData.family
                                            font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                                        Label { text: I18n.tr("Você não é o primeiro a passar por aqui")
                                            elide: Text.ElideRight; Layout.fillWidth: true
                                            font.pixelSize: Design.textTitle
                                            font.family: modelData.installed
                                                ? modelData.family
                                                : (previewLoader.name || Config.fontFamily) }
                                        Label { text: modelData.source + " · " + modelData.category
                                                + (modelData.installed
                                                    ? " · " + I18n.tr("instalada") : "")
                                            font.pixelSize: Design.textCaption; color: Design.muted } }
                                    SiriusButton {
                                        text: root.currentFont() === modelData.family
                                            ? I18n.tr("Em uso")
                                            : modelData.installed ? I18n.tr("Aplicar")
                                            : root.catalogBusy === modelData.id
                                                ? I18n.tr("Baixando…") : I18n.tr("Baixar")
                                        primary: !modelData.installed
                                        enabledBtn: root.catalogBusy === ""
                                            && root.currentFont() !== modelData.family
                                        onTapped: modelData.installed
                                            ? root.applyFont(modelData.family)
                                            : root.catalogRun(
                                                ["font-install", modelData.id],
                                                modelData.id, modelData.family) }
                                    SiriusButton { visible: modelData.downloaded
                                        text: "✕"; enabledBtn: root.catalogBusy === ""
                                        onTapped: root.catalogRun(
                                            ["font-remove", modelData.id],
                                            modelData.id, "") } } } }
                        SiriusButton { text: I18n.tr("Mostrar mais")
                            visible: root.fontData.catalog.filter(f =>
                                (root.fontCat === "todas" || f.category === root.fontCat)
                                && (root.fontQuery === "" || f.family.toLowerCase()
                                    .includes(root.fontQuery.toLowerCase())))
                                .length > root.fontLimit
                            onTapped: root.fontLimit += 12 }
                        Label { text: I18n.tr("Baixa pra ~/.local/share/fonts/Sirius, sem sudo. Baixar já aplica no alvo escolhido; o ✕ remove só o que a Sirius baixou.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                }

                Section { sid: "teclado"; title: I18n.tr("Teclado")
                    SiriusCard {
                        KeyboardLayoutList { title: I18n.tr("Layout principal")
                            current: root.keyboardLayoutId(); model: root.keyboardLayouts
                            onSelected: id => Config.setKeyboardLayout(id) }
                        KeyboardLayoutList { visible: Config.sysKeyboardLayout !== "sistema"
                            title: I18n.tr("Layout secundário")
                            current: Config.sysKeyboardSecondary
                            model: [{id:"",name:I18n.tr("Nenhum")}].concat(root.keyboardLayouts.slice(1))
                            onSelected: id => Config.sysSet("sysKeyboardSecondary", id, ["apply-hypr"]) }
                        SiriusChoiceRow { visible: Config.sysKeyboardSecondary !== ""
                            title: I18n.tr("Atalho pra trocar de layout")
                            current: Config.sysKeyboardSwitch
                            model: [{id:"alt_shift",name:"Alt+Shift"},
                                    {id:"ctrl_shift",name:"Ctrl+Shift"},
                                    {id:"win_space",name:I18n.tr("Super+Espaço")},
                                    {id:"shifts",name:I18n.tr("Ambos os Shifts")}]
                            onSelected: id => Config.sysSet("sysKeyboardSwitch", id, ["apply-hypr"]) }
                        Label { text: Config.sysKeyboardManaged
                                ? I18n.tr("Gerenciado pela Sirius")
                                : I18n.tr("Usando a configuração do Hyprland")
                            font.pixelSize: Design.textSmall; font.weight: Design.weightLabel; color: Theme.primary }
                        Label { text: I18n.tr("Aplicado no Hyprland pelo arquivo gerenciado da Sirius. “Sistema” não sobrescreve seu hyprland.lua.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Método de entrada (IME)")
                            font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Label { text: I18n.tr("Japonês e chinês não são layouts: precisam do fcitx5 pra compor kana e hanzi. Sem ele, jp/cn digitam igual ao inglês — por isso saíram da lista de layouts.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        Repeater { model: [
                                {key:"fcitx5", name:"fcitx5"},
                                {key:"mozc", name:I18n.tr("Japonês (fcitx5 + Mozc)")},
                                {key:"rime", name:I18n.tr("Chinês (fcitx5 + Rime)")}]
                            RowLayout { required property var modelData
                                Layout.fillWidth: true; spacing: Design.space10
                                Label { text: modelData.name
                                    Layout.fillWidth: true; font.pixelSize: Design.textBody }
                                Label { text: (root.imeStatus.installed || {})[modelData.key]
                                        ? I18n.tr("Instalado") : I18n.tr("Não instalado")
                                    font.pixelSize: Design.textCaption; color: Design.muted } } }
                        Label { text: (root.imeStatus.running
                                    ? I18n.tr("Rodando") : I18n.tr("Não está rodando"))
                                + " · " + (root.imeStatus.enabled
                                    ? I18n.tr("Ativado pela Sirius — vale na próxima sessão")
                                    : I18n.tr("Não ativado pela Sirius"))
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        Flow { Layout.fillWidth: true; spacing: Design.space8
                            SiriusButton { text: I18n.tr("Instalar"); primary: true
                                visible: (root.imeStatus.missing || []).length > 0
                                onTapped: root.imeRun("install") }
                            SiriusButton { text: root.imeStatus.enabled
                                    ? I18n.tr("Desativar") : I18n.tr("Ativar")
                                primary: !root.imeStatus.enabled
                                enabledBtn: root.imeStatus.enabled
                                    || !!(root.imeStatus.installed || {}).fcitx5
                                onTapped: root.imeRun(root.imeStatus.enabled
                                    ? "disable" : "enable") }
                            SiriusButton { text: I18n.tr("Verificar de novo")
                                onTapped: imeStatusProc.running = true } }
                        Label { text: I18n.tr("Instalar abre o terminal com o pacman pra você digitar a senha. Depois de instalar, toque em Verificar de novo.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        Label { text: I18n.tr("Ativar grava as variáveis de ambiente (GTK_IM_MODULE etc.) e o autostart do fcitx5 no arquivo gerenciado da Sirius. Saia e entre de novo na sessão pra valer em todos os apps. Desativar remove os dois.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        Label { visible: root.imeMsg !== ""; text: root.imeMsg
                            font.pixelSize: Design.textCaption; color: Theme.primary
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    SiriusCard {
                        SiriusSliderRow { title: I18n.tr("Repetição ao segurar")
                            min: 0; max: 60; step: 1; unit: " /s"
                            value: Config.sysKeyboardRepeatRate >= 0
                                ? Config.sysKeyboardRepeatRate : 25
                            onChanged: v => Config.sysSet("sysKeyboardRepeatRate",
                                Math.round(v), ["apply-hypr"]) }
                        SiriusSliderRow { title: I18n.tr("Atraso antes de repetir")
                            min: 0; max: 1000; step: 25; unit: " ms"
                            value: Config.sysKeyboardRepeatDelay >= 0
                                ? Config.sysKeyboardRepeatDelay : 600
                            onChanged: v => Config.sysSet("sysKeyboardRepeatDelay",
                                Math.round(v), ["apply-hypr"]) }
                        SiriusChoiceRow { title: I18n.tr("Num Lock ao entrar")
                            current: Config.sysKeyboardNumlock
                            model: [{id:"sistema",name:I18n.tr("Sistema")},
                                    {id:"ligado",name:I18n.tr("Ligado")},
                                    {id:"desligado",name:I18n.tr("Desligado")}]
                            onSelected: id => Config.sysSet("sysKeyboardNumlock", id, ["apply-hypr"]) }
                        SiriusSwitchRow { title: I18n.tr("Avisar Caps e Num Lock")
                            sub: I18n.tr("Mostra um aviso na tela ao ativar ou desativar.")
                            on: Config.lockOsdEnabled
                            onTapped: Config.set("lockOsdEnabled", !Config.lockOsdEnabled) }
                        SiriusChoiceRow { title: I18n.tr("Atalhos pelo símbolo da tecla")
                            current: Config.sysKeyboardResolveBinds
                            model: [{id:"sistema",name:I18n.tr("Sistema")},
                                    {id:"ligado",name:I18n.tr("Ligado")},
                                    {id:"desligado",name:I18n.tr("Desligado")}]
                            onSelected: id => Config.sysSet("sysKeyboardResolveBinds", id, ["apply-hypr"]) }
                    }
                    SiriusCard {
                        SiriusChoiceRow { title: I18n.tr("Função do Caps Lock")
                            current: Config.sysKeyboardCaps
                            model: [{id:"padrao",name:I18n.tr("Caps Lock normal")},
                                    {id:"escape",name:I18n.tr("Esc extra")},
                                    {id:"ctrl",name:I18n.tr("Ctrl extra")},
                                    {id:"super",name:I18n.tr("Super extra")},
                                    {id:"backspace",name:I18n.tr("Backspace extra")},
                                    {id:"none",name:I18n.tr("Desativado")}]
                            onSelected: id => Config.sysSet("sysKeyboardCaps", id, ["apply-hypr"]) }
                        SiriusChoiceRow { title: I18n.tr("Tecla Compose")
                            current: Config.sysKeyboardCompose
                            model: [{id:"padrao",name:I18n.tr("Padrão")},
                                    {id:"ralt",name:I18n.tr("Alt direito")},
                                    {id:"menu",name:I18n.tr("Menu")},
                                    {id:"rctrl",name:I18n.tr("Ctrl direito")}]
                            onSelected: id => Config.sysSet("sysKeyboardCompose", id, ["apply-hypr"]) }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Teste de digitação")
                            font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Rectangle { Layout.fillWidth: true; height: 40
                            radius: Design.radiusMd; color: Design.inset
                            border.width: 1; border.color: Design.hairline
                            TextInput { id: keyboardTestInput; anchors.fill: parent
                                anchors.leftMargin: Design.space12; anchors.rightMargin: Design.space12
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.textColor; font.family: Config.fontFamily
                                font.pixelSize: Design.textBody; clip: true
                                Label { anchors.verticalCenter: parent.verticalCenter
                                    visible: keyboardTestInput.text === ""
                                    text: I18n.tr("Digite aqui pra testar o layout e a repetição…")
                                    color: Design.muted; font.pixelSize: Design.textBody } } }
                        SiriusSwitchRow { title: I18n.tr("Restaurar teclado do sistema")
                            sub: I18n.tr("Remove as opções gerenciadas pela Sirius e volta ao hyprland.lua.")
                            on: false; onTapped: Config.resetKeyboard() }
                    }
                }

                Section { sid: "analisador"; title: I18n.tr("Analisador")
                    SiriusCard {
                        Label { text: I18n.tr("Prévia")
                            font.pixelSize: Design.textBody
                            font.weight: Design.weightLabel }
                        Loader { Layout.fillWidth: true
                            active: root.previewActive("analisador")
                            sourceComponent: Component {
                            ThemePreview { mode: "analyzer"
                                analyzerStyleOverride: root.previewAnalyzerStyle
                                analyzerColorOverride: root.previewAnalyzerColor
                                analyzerBgOverride: root.previewAnalyzerBg } } }
                    }
                    SiriusCard {
                        SiriusSwitchRow { title: I18n.tr("Analisador de espectro")
                            sub: I18n.tr("Processos cava/meter do analisador integrado.")
                            on: Config.analyzerEnabled
                            onTapped: Config.set("analyzerEnabled", !Config.analyzerEnabled) }
                        SiriusSwitchRow { title: I18n.tr("Sirius Player ao clicar no analisador")
                            sub: I18n.tr("Clique esquerdo expande o player; direito abre o menu Mídia.")
                            on: Config.playerEnabled
                            onTapped: Config.set("playerEnabled", !Config.playerEnabled) }
                        SiriusSwitchRow { title: I18n.tr("Avisar ao trocar de faixa")
                            on: Config.playerTrackOsd
                            onTapped: Config.set("playerTrackOsd", !Config.playerTrackOsd) }
                        SiriusSwitchRow { title: I18n.tr("Medidores LUFS / True Peak"); on: Config.analyzerMeters
                            onTapped: Config.set("analyzerMeters", !Config.analyzerMeters) }
                        SiriusSliderRow { title: I18n.tr("Largura"); min: 260; max: 520; step: 10; unit: " px"
                            value: Config.analyzerWidth; onChanged: v => Config.set("analyzerWidth", Math.round(v)) }
                        SiriusChoiceRow { title: I18n.tr("Estilo"); current: Config.analyzerStyle
                            model: [{id:"espectro",name:I18n.tr("Espectro")},{id:"fft",name:"FFT"},
                                    {id:"barras",name:I18n.tr("Barras")},{id:"espelhado",name:I18n.tr("Espelhado")},
                                    {id:"pontos",name:I18n.tr("Pontos")},{id:"ondas",name:I18n.tr("Ondas")},
                                    {id:"espectrograma",name:I18n.tr("Espectrograma")},
                                    {id:"waveform",name:"Waveform"},{id:"linha",name:I18n.tr("Linha")},
                                    {id:"circular",name:"Circular"},{id:"minimalista",name:I18n.tr("Minimalista")}]
                            onHovered: id => root.previewAnalyzerStyle = id
                            onSelected: id => Config.set("analyzerStyle", id) }
                        SiriusChoiceRow { title: "FPS"; current: String(Config.analyzerFps)
                            model: [15,24,30,45,60,90,120].map(v => ({id:String(v),name:String(v)}))
                            onSelected: id => Config.set("analyzerFps", parseInt(id)) }
                        SiriusChoiceRow { title: I18n.tr("Bandas"); current: String(Config.analyzerBands)
                            model: [32,48,64,96,128].map(v => ({id:String(v),name:String(v)}))
                            onSelected: id => Config.set("analyzerBands", parseInt(id)) }
                        SiriusSliderRow { title: I18n.tr("Suavização"); min: 0; max: 90; step: 5; unit: "%"
                            value: Config.analyzerSmoothing; onChanged: v => Config.set("analyzerSmoothing", Math.round(v)) }
                        SiriusSliderRow { title: I18n.tr("Ganho"); min: 50; max: 200; step: 5; unit: "%"
                            value: Config.analyzerGain; onChanged: v => Config.set("analyzerGain", Math.round(v)) }
                        SiriusSwitchRow { title: I18n.tr("Ganho automático (AGC)"); on: Config.analyzerAgc
                            onTapped: Config.set("analyzerAgc", !Config.analyzerAgc) }
                        SiriusSwitchRow { title: "Peak hold"; on: Config.analyzerPeakHold
                            onTapped: Config.set("analyzerPeakHold", !Config.analyzerPeakHold) }
                        SiriusSwitchRow { title: I18n.tr("Modo honesto")
                            sub: I18n.tr("Espectro sem maquiagem: sem reforço de pontas, inclinação, AGC, sensibilidade inflada, suavização, hold ou piso artificial.")
                            on: Config.analyzerHonest
                            onTapped: Config.set("analyzerHonest", !Config.analyzerHonest) }
                        SiriusSwitchRow { title: I18n.tr("Zerar LUFS integrado")
                            sub: I18n.tr("Reinicia a medição integrada (I/LRA) do zero.")
                            on: false
                            onTapped: Quickshell.execDetached(["qs", "-c", "sirius-shell",
                                "ipc", "call", "sirius-analyzer", "resetLufs"]) }
                        SiriusChoiceRow { title: I18n.tr("Escala"); current: Config.analyzerScale
                            model: [{id:"db30",name:"30 dB"},{id:"db42",name:"42 dB"},
                                    {id:"db60",name:"60 dB"},{id:"linear",name:I18n.tr("Linear")}]
                            onSelected: id => Config.set("analyzerScale", id) }
                        SiriusChoiceRow { title: I18n.tr("Frequência mínima"); current: String(Config.analyzerLowFreq)
                            model: [{id:"20",name:"20 Hz"},{id:"30",name:"30 Hz"},{id:"50",name:"50 Hz"}]
                            onSelected: id => Config.set("analyzerLowFreq", parseInt(id)) }
                        SiriusChoiceRow { title: I18n.tr("Frequência máxima"); current: String(Config.analyzerHighFreq)
                            model: [{id:"12000",name:"12 kHz"},{id:"16000",name:"16 kHz"},{id:"20000",name:"20 kHz"}]
                            onSelected: id => Config.set("analyzerHighFreq", parseInt(id)) }
                        SiriusChoiceRow { title: I18n.tr("Fundo do analisador"); current: Config.analyzerBackground
                            model: [{id:"automatico",name:I18n.tr("Automático")},{id:"preto",name:I18n.tr("Preto")},{id:"tema",name:I18n.tr("Do tema")},
                                    {id:"transparente",name:I18n.tr("Transparente")}]
                            onHovered: id => root.previewAnalyzerBg = id
                            onSelected: id => Config.set("analyzerBackground", id) }
                        SiriusSliderRow { title: I18n.tr("Opacidade do fundo"); min: 0; max: 100; step: 5; unit: "%"
                            value: Config.analyzerBgOpacity; onChanged: v => Config.set("analyzerBgOpacity", Math.round(v)) }
                        Label { text: I18n.tr("Módulos laterais (clique: fora → esquerda → direita)")
                            font.pixelSize: Design.textSmall; color: Design.muted }
                        Flow { Layout.fillWidth: true; spacing: Design.space8
                            Repeater { model: [{id:"tp",name:"True Peak"},{id:"lufs",name:"LUFS"},
                                {id:"correlacao",name:I18n.tr("Correlação φ")},{id:"pico-lr",name:I18n.tr("Pico L/R")},
                                {id:"rms",name:"RMS"},{id:"lufs-m",name:I18n.tr("LUFS momentâneo")},{id:"lufs-i",name:I18n.tr("LUFS integrado")},{id:"faixa",name:I18n.tr("Faixa")},{id:"mini",name:I18n.tr("Espectro mini")}]
                                Rectangle { required property var modelData
                                    readonly property string side: Config.analyzerModulesLeft.includes(modelData.id)
                                        ? "esq" : Config.analyzerModulesRight.includes(modelData.id) ? "dir" : ""
                                    width: modLabel.implicitWidth + 24; height: 32; radius: Design.radiusPill
                                    color: side !== "" ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.32)
                                        : Design.veilFaint
                                    Label { id: modLabel; anchors.centerIn: parent; font.pixelSize: Design.textSmall
                                        text: modelData.name + (parent.side ? " · " + parent.side : "") }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; preventStealing: true
                                        onClicked: {
                                            const id = modelData.id
                                            let L = Config.analyzerModulesLeft.filter(m => m !== id)
                                            let R = Config.analyzerModulesRight.filter(m => m !== id)
                                            if (parent.side === "") L.push(id)
                                            else if (parent.side === "esq") R.push(id)
                                            Config.set("analyzerModulesLeft", L)
                                            Config.set("analyzerModulesRight", R) } } } } }
                        SiriusChoiceRow { title: I18n.tr("Cores"); current: Config.analyzerColorMode
                            model: [{id:"minimeters",name:"MiniMeters"},{id:"tema",name:I18n.tr("Do tema")},{id:"custom",name:I18n.tr("Minhas cores")}]
                            onHovered: id => root.previewAnalyzerColor = id
                            onSelected: id => Config.set("analyzerColorMode", id) }
                        ColumnLayout { visible: Config.analyzerColorMode === "custom"; spacing: Design.space10
                            ColorRow { title: I18n.tr("Baixo"); value: Config.analyzerColors.low
                                onChanged: v => Config.setAnalyzerColor("low", v) }
                            ColorRow { title: I18n.tr("Médio"); value: Config.analyzerColors.mid
                                onChanged: v => Config.setAnalyzerColor("mid", v) }
                            ColorRow { title: I18n.tr("Pico"); value: Config.analyzerColors.high
                                onChanged: v => Config.setAnalyzerColor("high", v) } }
                    }
                }

                Section { sid: "sons"; title: I18n.tr("Sons")
                    SiriusCard {
                        SiriusChoiceRow { title: I18n.tr("Perfil de sons")
                            current: Config.soundProfile
                            model: [{id:"silencioso",name:I18n.tr("Silencioso")},
                                    {id:"essencial",name:I18n.tr("Essencial")},
                                    {id:"expressivo",name:I18n.tr("Expressivo")}]
                            onSelected: id => Config.set("soundProfile", id) }
                        Label { text: I18n.tr("Essencial: login, notificação, erro, captura, bateria e volume. Expressivo soma painel, workspace e toggle. Silencioso não carrega o motor de sons.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        SiriusSliderRow { title: I18n.tr("Volume dos sons")
                            min: 0; max: 100; step: 1; unit: "%"
                            value: Config.soundVolume
                            onChanged: v => Config.set("soundVolume", Math.round(v)) }
                        SiriusActionRow { title: I18n.tr("Ouvir")
                            sub: I18n.tr("Tema sonoro") + ": Sirius"
                            onTapped: Sounds.preview("message-new-instant") }
                    }
                    SiriusCard {
                        SiriusSwitchRow { title: I18n.tr("Notificações")
                            on: Config.soundCatNotifications
                            onTapped: Config.set("soundCatNotifications",
                                !Config.soundCatNotifications) }
                        SiriusSwitchRow { title: I18n.tr("Alertas")
                            on: Config.soundCatAlerts
                            onTapped: Config.set("soundCatAlerts",
                                !Config.soundCatAlerts) }
                        SiriusSwitchRow { title: I18n.tr("Sistema")
                            on: Config.soundCatSystem
                            onTapped: Config.set("soundCatSystem",
                                !Config.soundCatSystem) }
                        SiriusSwitchRow { title: I18n.tr("Interface")
                            sub: I18n.tr("Painel, workspace e toggle, no perfil Expressivo.")
                            on: Config.soundCatInterface
                            onTapped: Config.set("soundCatInterface",
                                !Config.soundCatInterface) }
                        SiriusSwitchRow { title: I18n.tr("Silenciar em tela cheia")
                            sub: I18n.tr("Em tela cheia e gravação, só alertas soam, com volume reduzido.")
                            on: Config.soundFullscreenMute
                            onTapped: Config.set("soundFullscreenMute",
                                !Config.soundFullscreenMute) }
                    }
                    SiriusCard {
                        SiriusActionRow { title: I18n.tr("Ouvir") + ": " + I18n.tr("Notificações")
                            onTapped: Sounds.preview("message-new-instant") }
                        SiriusActionRow { title: I18n.tr("Ouvir") + ": " + I18n.tr("Alertas")
                            onTapped: Sounds.preview("dialog-warning") }
                        SiriusActionRow { title: I18n.tr("Ouvir") + ": " + I18n.tr("Sistema")
                            onTapped: Sounds.preview("desktop-login") }
                        SiriusActionRow { title: I18n.tr("Ouvir") + ": " + I18n.tr("Interface")
                            onTapped: Sounds.play("x-sirius-panel-open",
                                { force: true, pan: 0 }) }
                    }
                }

                Section { sid: "terminal"; title: I18n.tr("Terminal")
                    // Previa ao vivo: tema + fonte + prompt escolhidos
                    SiriusCard {
                        RowLayout { Layout.fillWidth: true
                            Label { text: I18n.tr("Prévia"); font.pixelSize: Design.textBody
                                font.weight: Design.weightLabel; Layout.fillWidth: true }
                            Label { text: root.termMsg; visible: text !== ""
                                font.pixelSize: Design.textCaption; color: Theme.primary
                                elide: Text.ElideRight
                                Layout.maximumWidth: 340 } }
                        Rectangle { Layout.fillWidth: true; radius: Design.radiusMd
                            color: root.termColor(0, "#131318")
                            border.width: 1; border.color: Design.hairline
                            implicitHeight: previewCol.implicitHeight + 24
                            ColumnLayout { id: previewCol
                                anchors.fill: parent; anchors.margins: Design.space12
                                spacing: Design.space3
                                Row { spacing: Design.space6
                                    Repeater { model: ["#f38ba8", "#a6e3a1", "#f9e2af"]
                                        Rectangle { required property string modelData
                                            width: 10; height: 10; radius: 5
                                            color: modelData } }
                                    Label { text: "kitty · " + root.termShellName()
                                        font.pixelSize: Design.textCaption
                                        color: root.termColor(1, "#e4e1e9")
                                        opacity: 0.65 } }
                                Label { Layout.fillWidth: true
                                    textFormat: Text.RichText
                                    font.family: Config.sysTermFont
                                    font.pixelSize: Design.textBody
                                    text: "<font color=\"" + root.termColor(6, "#89b4fa")
                                        + "\">~/sirius</font> <font color=\""
                                        + root.termColor(5, "#f5c2e7")
                                        + "\"> main</font> <font color=\""
                                        + root.termColor(4, "#a6e3a1")
                                        + "\">❯</font> <font color=\""
                                        + root.termColor(1, "#e4e1e9")
                                        + "\">ls --icons</font>" }
                                Label { Layout.fillWidth: true
                                    textFormat: Text.RichText
                                    font.family: Config.sysTermFont
                                    font.pixelSize: Design.textBody
                                    text: "<font color=\"" + root.termColor(6, "#89b4fa")
                                        + "\">󰉋 " + I18n.tr("Músicas") + "</font>  <font color=\""
                                        + root.termColor(4, "#a6e3a1")
                                        + "\">󰈙 main.qml</font>  <font color=\""
                                        + root.termColor(3, "#f38ba8")
                                        + "\">󰈔 capa.png</font>  <font color=\""
                                        + root.termColor(7, "#94e2d5")
                                        + "\">󰆍 kitty.conf</font>" }
                                Label { Layout.fillWidth: true
                                    textFormat: Text.RichText
                                    font.family: Config.sysTermFont
                                    font.pixelSize: Design.textBody
                                    text: "<font color=\"" + root.termColor(6, "#89b4fa")
                                        + "\">~/sirius</font> <font color=\""
                                        + root.termColor(4, "#a6e3a1")
                                        + "\">❯</font> <font color=\""
                                        + root.termColor(1, "#e4e1e9")
                                        + "\">" + I18n.tr("Você não é o primeiro a passar por aqui") + "</font>" } } }
                        Label { text: root.termThemeName() + " · "
                                + Config.sysTermFont + " · "
                                + root.termPresetName()
                            font.pixelSize: Design.textCaption; color: Design.muted }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Shell"); font.pixelSize: Design.textBody
                            font.weight: Design.weightLabel }
                        Repeater { model: root.termData.shells
                            RowLayout { required property var modelData
                                Layout.fillWidth: true; spacing: Design.space10
                                ColumnLayout { Layout.fillWidth: true; spacing: Design.space1
                                    Label { text: modelData.name
                                        font.pixelSize: Design.textBody
                                        font.weight: Design.weightLabel }
                                    Label { text: I18n.tr(modelData.desc)
                                        font.pixelSize: Design.textCaption
                                        color: Design.muted
                                        wrapMode: Text.WordWrap
                                        Layout.fillWidth: true } }
                                SiriusButton {
                                    text: Config.sysTermShell === modelData.path
                                        ? I18n.tr("Em uso")
                                        : modelData.installed
                                            ? I18n.tr("Usar")
                                            : root.termBusy === "shell-" + modelData.id
                                                ? I18n.tr("Baixando…")
                                                : I18n.tr("Baixar")
                                    primary: !modelData.installed
                                    enabledBtn: root.termBusy === ""
                                        && Config.sysTermShell !== modelData.path
                                    onTapped: modelData.installed
                                        ? Config.sysSet("sysTermShell",
                                            modelData.path, ["apply-kitty"])
                                        : root.termRun(["shell-install",
                                            modelData.id],
                                            "shell-" + modelData.id,
                                            "shell:" + modelData.path) } } }
                        Label { text: I18n.tr("Vale pra novos terminais Kitty. Shell de login (chsh) pede senha, fica manual.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    SiriusCard {
                        RowLayout { Layout.fillWidth: true
                            Label { text: I18n.tr("Emulador de terminal")
                                font.pixelSize: Design.textBody; font.weight: Design.weightLabel
                                Layout.fillWidth: true }
                            SiriusButton { text: I18n.tr("Atualizar")
                                enabledBtn: root.termBusy === ""
                                onTapped: termProc.running = true } }
                        Repeater { model: root.termData.emulators
                            RowLayout { required property var modelData
                                readonly property bool isDefault:
                                    Config.sysTermEmulator === modelData.id
                                    || Config.sysDefaultTerminal
                                        === modelData.desktop
                                Layout.fillWidth: true; spacing: Design.space10
                                ColumnLayout { Layout.fillWidth: true
                                    spacing: Design.space1
                                    Label { text: modelData.name
                                        font.pixelSize: Design.textBody
                                        font.weight: Design.weightLabel }
                                    Label { text: I18n.tr(modelData.desc)
                                        font.pixelSize: Design.textCaption
                                        color: Design.muted
                                        wrapMode: Text.WordWrap
                                        Layout.fillWidth: true } }
                                SiriusButton {
                                    text: parent.isDefault
                                        ? I18n.tr("Padrão")
                                        : modelData.installed
                                            ? I18n.tr("Usar como padrão")
                                            : root.termBusy
                                                    === "emu-" + modelData.id
                                                ? I18n.tr("Baixando…")
                                                : modelData.method
                                                        === "appimage"
                                                    ? I18n.tr("Baixar")
                                                    : I18n.tr("Instalar")
                                    primary: !modelData.installed
                                    enabledBtn: root.termBusy === ""
                                        && !parent.isDefault
                                    onTapped: modelData.installed
                                        ? root.termRun(["emulator-default",
                                            modelData.id],
                                            "emu-" + modelData.id,
                                            "emudefault:" + modelData.id
                                                + ":" + modelData.desktop)
                                        : modelData.method === "appimage"
                                            ? root.termRun(
                                                ["emulator-install",
                                                 modelData.id],
                                                "emu-" + modelData.id, "")
                                            : root.termRun(
                                                ["emulator-pacman",
                                                 modelData.id],
                                                "emu-" + modelData.id, "") } } }
                        Label { text: I18n.tr("O padrão vale pro Super+Q, pro menu do desktop e pros apps que pedem terminal. Instalar via pacman abre o Kitty pra você digitar a senha; WezTerm baixa o AppImage oficial sem sudo.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    SiriusCard {
                        RowLayout { Layout.fillWidth: true
                            Label { text: I18n.tr("Tema do terminal")
                                font.pixelSize: Design.textBody; font.weight: Design.weightLabel
                                Layout.fillWidth: true }
                            Label { text: "kitty-themes"
                                font.pixelSize: Design.textCaption; color: Design.muted } }
                        SiriusSearchField { placeholder: I18n.tr("Buscar tema…")
                            onEdited: t => { root.termQuery = t
                                root.termThemeLimit = 8 } }
                        SiriusLoading { visible: root.termData.themes.length === 0; skeleton: true
                            text: I18n.tr("Carregando catálogo…") }
                        Repeater { model: root.termData.themes.filter(t =>
                                root.termQuery === "" || t.name.toLowerCase()
                                    .includes(root.termQuery.toLowerCase()))
                                .slice(0, root.termThemeLimit)
                            Rectangle { id: themeCard
                                required property var modelData
                                readonly property bool active:
                                    modelData.id === "atual"
                                        ? (!Config.sysTermTheme
                                            || Config.sysTermTheme === "atual")
                                        : Config.sysTermTheme
                                            === modelData.file
                                Layout.fillWidth: true; radius: Design.radiusMd
                                color: active
                                    ? Qt.rgba(Theme.primary.r, Theme.primary.g,
                                        Theme.primary.b, 0.18)
                                    : Design.surface1
                                implicitHeight: themeRow.implicitHeight + 20
                                RowLayout { id: themeRow; anchors.fill: parent
                                    anchors.margins: Design.space10; spacing: Design.space12
                                    Rectangle { width: 74; height: 44; radius: Design.radiusXs
                                        color: modelData.colors.length
                                            ? modelData.colors[0] : "#26262e"
                                        Row { anchors.centerIn: parent
                                            spacing: Design.space3
                                            Repeater { model: [3, 4, 5, 6, 7]
                                                Rectangle {
                                                    required property int modelData
                                                    width: 9; height: 9
                                                    radius: 4.5
                                                    color: themeCard.modelData
                                                            .colors.length
                                                        ? themeCard.modelData
                                                            .colors[modelData]
                                                        : "#555560" } } } }
                                    ColumnLayout { Layout.fillWidth: true
                                        spacing: Design.space1
                                        Label { text: I18n.tr(modelData.name)
                                            font.pixelSize: Design.textBody
                                            font.weight: Design.weightLabel }
                                        Label { font.pixelSize: Design.textCaption
                                            color: Design.muted
                                            text: modelData.id === "sirius"
                                                ? I18n.tr("Seguir paleta da Sirius")
                                                : modelData.id === "atual"
                                                    ? I18n.tr("As cores que o Kitty já usa hoje")
                                                    : modelData.installed
                                                        ? I18n.tr("baixado")
                                                        : I18n.tr("pra baixar") } }
                                    SiriusButton {
                                        text: themeCard.active
                                            ? I18n.tr("Em uso")
                                            : modelData.installed
                                                ? I18n.tr("Aplicar")
                                                : root.termBusy === modelData.id
                                                    ? I18n.tr("Baixando…")
                                                    : I18n.tr("Baixar")
                                        primary: !modelData.installed
                                        enabledBtn: root.termBusy === ""
                                            && !themeCard.active
                                        onTapped: modelData.installed
                                            ? Config.sysSet("sysTermTheme",
                                                modelData.id === "atual"
                                                    ? "atual" : modelData.file,
                                                ["apply-kitty"])
                                            : root.termRun(["theme-install",
                                                modelData.id], modelData.id,
                                                "theme:" + modelData.file) }
                                    SiriusButton { visible: modelData.installed
                                            && modelData.id !== "atual"
                                            && modelData.id !== "sirius"
                                            && !themeCard.active
                                        text: "✕"
                                        enabledBtn: root.termBusy === ""
                                        onTapped: root.termRun(
                                            ["theme-remove", modelData.id],
                                            modelData.id, "") } } } }
                        SiriusButton { text: I18n.tr("Mostrar mais")
                            visible: root.termData.themes.filter(t =>
                                root.termQuery === "" || t.name.toLowerCase()
                                    .includes(root.termQuery.toLowerCase()))
                                .length > root.termThemeLimit
                            onTapped: root.termThemeLimit += 8 }
                        Label { text: I18n.tr("Baixa do repositório oficial kitty-themes pra ~/.dotfiles/kitty/themes/sirius. Baixar já aplica; o ✕ remove só o que a Sirius baixou.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    SiriusCard {
                        RowLayout { Layout.fillWidth: true
                            Label { text: I18n.tr("Fonte do terminal")
                                font.pixelSize: Design.textBody; font.weight: Design.weightLabel
                                Layout.fillWidth: true }
                            Label { text: "Nerd Fonts · Google Fonts"
                                font.pixelSize: Design.textCaption; color: Design.muted } }
                        SiriusChoiceRow { title: I18n.tr("Instaladas")
                            current: Config.sysTermFont
                            model: root.fontData.installed.filter(f => f.mono)
                                .map(f => ({ id: f.family, name: f.family }))
                            onSelected: id => Config.sysSet("sysTermFont",
                                id, ["apply-kitty"]) }
                        Label { text: I18n.tr("Catálogo pra baixar")
                            font.pixelSize: Design.textSmall; color: Design.muted }
                        Repeater { model: root.fontData.catalog.filter(f =>
                                f.category === "nerd" || f.category === "mono")
                                .slice(0, root.termFontLimit)
                            Rectangle { required property var modelData
                                Layout.fillWidth: true; radius: Design.radiusMd
                                color: Design.surface1
                                implicitHeight: termFontRow.implicitHeight + 20
                                FontLoader { id: termPreviewLoader
                                    source: modelData.installed
                                        ? "" : modelData.preview }
                                RowLayout { id: termFontRow
                                    anchors.fill: parent; anchors.margins: Design.space10
                                    spacing: Design.space12
                                    ColumnLayout { Layout.fillWidth: true
                                        spacing: Design.space1
                                        Label { text: modelData.family
                                            font.pixelSize: Design.textBody
                                            font.weight: Design.weightLabel }
                                        Label { elide: Text.ElideRight
                                            Layout.fillWidth: true
                                            font.pixelSize: Design.textBodyLg
                                            font.family: modelData.installed
                                                ? modelData.family
                                                : (termPreviewLoader.name
                                                    || Config.sysTermFont)
                                            text: "AaBb 0123 󰉋  () => !=  ❯" }
                                        Label { font.pixelSize: Design.textCaption
                                            color: Design.muted
                                            text: modelData.source + " · "
                                                + modelData.category
                                                + (modelData.installed
                                                    ? " · " + I18n.tr("instalada")
                                                    : "") } }
                                    SiriusButton {
                                        text: Config.sysTermFont
                                                === modelData.family
                                            ? I18n.tr("Em uso")
                                            : modelData.installed
                                                ? I18n.tr("Aplicar")
                                                : root.catalogBusy === modelData.id
                                                    ? I18n.tr("Baixando…")
                                                    : I18n.tr("Baixar")
                                        primary: !modelData.installed
                                        enabledBtn: root.catalogBusy === ""
                                            && Config.sysTermFont
                                                !== modelData.family
                                        onTapped: modelData.installed
                                            ? Config.sysSet("sysTermFont",
                                                modelData.family,
                                                ["apply-kitty"])
                                            : root.termFontInstall(modelData) }
                                    SiriusButton { visible: modelData.downloaded
                                        text: "✕"
                                        enabledBtn: root.catalogBusy === ""
                                        onTapped: root.catalogRun(
                                            ["font-remove", modelData.id],
                                            modelData.id, "") } } } }
                        SiriusButton { text: I18n.tr("Mostrar mais")
                            visible: root.fontData.catalog.filter(f =>
                                f.category === "nerd"
                                || f.category === "mono").length
                                > root.termFontLimit
                            onTapped: root.termFontLimit += 8 }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Aparência e comportamento")
                            font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        SiriusSliderRow { title: I18n.tr("Tamanho da fonte")
                            min: 9; max: 20; step: 0.5; decimals: 1
                            value: Config.sysTermFontSize
                            onChanged: v => Config.sysSet("sysTermFontSize",
                                v, ["apply-kitty"]) }
                        SiriusSliderRow { title: I18n.tr("Opacidade")
                            min: 0.1; max: 1; step: 0.01; decimals: 2
                            value: Config.sysTermOpacity
                            onChanged: v => Config.sysSet("sysTermOpacity",
                                v, ["apply-kitty"]) }
                        SiriusSliderRow { title: I18n.tr("Blur do terminal")
                            min: 0; max: 64; step: 1; unit: " px"
                            value: Config.sysTermBlur
                            onChanged: v => Config.sysSet("sysTermBlur",
                                Math.round(v), ["apply-kitty"]) }
                        SiriusChoiceRow { title: "Cursor"
                            current: Config.sysTermCursor
                            model: [{id:"block",name:I18n.tr("Bloco")},
                                {id:"beam",name:I18n.tr("Barra")},
                                {id:"underline",name:I18n.tr("Sublinhado")}]
                            onSelected: id => Config.sysSet("sysTermCursor",
                                id, ["apply-kitty"]) }
                        SiriusSliderRow { title: "Padding"
                            min: 0; max: 32; step: 1; unit: " px"
                            value: Config.sysTermPadding
                            onChanged: v => Config.sysSet("sysTermPadding",
                                Math.round(v), ["apply-kitty"]) }
                        SiriusSwitchRow { title: I18n.tr("Ligaduras")
                            sub: I18n.tr("=>, != e -> viram um glifo só.")
                            on: Config.sysTermLigatures
                            onTapped: Config.sysSet("sysTermLigatures",
                                !Config.sysTermLigatures, ["apply-kitty"]) }
                        SiriusSliderRow { title: I18n.tr("Rastro do cursor")
                            min: 0; max: 10; step: 1
                            value: Config.sysTermCursorTrail
                            onChanged: v => Config.sysSet(
                                "sysTermCursorTrail", Math.round(v),
                                ["apply-kitty"]) }
                        SiriusSwitchRow { title: I18n.tr("Cursor piscando")
                            on: Config.sysTermCursorBlink
                            onTapped: Config.sysSet("sysTermCursorBlink",
                                !Config.sysTermCursorBlink, ["apply-kitty"]) }
                        SiriusSliderRow { title: I18n.tr("Altura da linha")
                            min: 100; max: 160; step: 5; unit: "%"
                            value: Config.sysTermLineHeight
                            onChanged: v => Config.sysSet(
                                "sysTermLineHeight", Math.round(v),
                                ["apply-kitty"]) }
                        SiriusChoiceRow { title: I18n.tr("Abas")
                            current: Config.sysTermTabBar
                            model: [{id:"hidden",name:I18n.tr("Ocultas")},
                                {id:"powerline",name:"Powerline"},
                                {id:"slant",name:I18n.tr("Inclinadas")},
                                {id:"fade",name:"Fade"},
                                {id:"separator",name:I18n.tr("Separador")}]
                            onSelected: id => Config.sysSet("sysTermTabBar",
                                id, ["apply-kitty"]) }
                        SiriusSwitchRow { title: I18n.tr("Esconder decorações")
                            sub: I18n.tr("Sem barra de título do Kitty.")
                            on: Config.sysTermDecorations
                            onTapped: Config.sysSet("sysTermDecorations",
                                !Config.sysTermDecorations, ["apply-kitty"]) }
                        SiriusSliderRow { title: I18n.tr("Histórico de rolagem")
                            min: 0; max: 50000; step: 1000
                            unit: I18n.tr(" linhas")
                            value: Config.sysTermScrollback
                            onChanged: v => Config.sysSet(
                                "sysTermScrollback", Math.round(v),
                                ["apply-kitty"]) }
                        SiriusSwitchRow { title: I18n.tr("Sino sonoro")
                            on: Config.sysTermBell
                            onTapped: Config.sysSet("sysTermBell",
                                !Config.sysTermBell, ["apply-kitty"]) }
                        SiriusSwitchRow { title: I18n.tr("Copiar ao selecionar")
                            on: Config.sysTermCopySelect
                            onTapped: Config.sysSet("sysTermCopySelect",
                                !Config.sysTermCopySelect, ["apply-kitty"]) }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Prompt (Starship)")
                            font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Flow { Layout.fillWidth: true; spacing: Design.space8
                            Repeater { model: root.termData.presets
                                Rectangle { required property var modelData
                                    width: presetLabel.implicitWidth + 24
                                    height: 32; radius: Design.radiusPill
                                    color: Config.sysStarshipPreset
                                            === modelData.id
                                        ? Qt.rgba(Theme.primary.r,
                                            Theme.primary.g, Theme.primary.b,
                                            0.32)
                                        : Design.veilFaint
                                    opacity: root.termBusy === "" ? 1 : 0.55
                                    Label { id: presetLabel
                                        anchors.centerIn: parent
                                        text: I18n.tr(modelData.name)
                                        font.pixelSize: Design.textSmall }
                                    MouseArea { anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        preventStealing: true
                                        onClicked: if (root.termBusy === ""
                                                && Config.sysStarshipPreset
                                                    !== modelData.id)
                                            root.termRun(["starship-apply",
                                                modelData.id],
                                                "preset-" + modelData.id,
                                                "preset:" + modelData.id) } } } }
                        Label { text: I18n.tr("Aplicar um preset substitui o starship.toml; seu prompt atual fica guardado e volta no “Meu prompt atual”. Vale pra novos shells.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Plugins do zsh")
                            font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        SiriusSwitchRow { title: I18n.tr("Autosuggestions")
                            on: Config.sysZshAutosuggestions
                            onTapped: { const v = !Config.sysZshAutosuggestions
                                Config.sysSet("sysZshAutosuggestions", v,
                                    ["zsh-plugin", "autosuggestions",
                                     (v ? "on" : "off")]) } }
                        SiriusSwitchRow { title: I18n.tr("Syntax highlighting")
                            on: Config.sysZshSyntax
                            onTapped: { const v = !Config.sysZshSyntax
                                Config.sysSet("sysZshSyntax", v,
                                    ["zsh-plugin", "syntax-highlighting",
                                     (v ? "on" : "off")]) } }
                        SiriusSwitchRow { title: I18n.tr("Starship (prompt)")
                            on: Config.sysZshStarship
                            onTapped: { const v = !Config.sysZshStarship
                                Config.sysSet("sysZshStarship", v,
                                    ["zsh-plugin", "starship",
                                     (v ? "on" : "off")]) } }
                        SiriusSwitchRow { title: "fzf"; on: Config.sysZshFzf
                            onTapped: { const v = !Config.sysZshFzf
                                Config.sysSet("sysZshFzf", v,
                                    ["zsh-plugin", "fzf",
                                     (v ? "on" : "off")]) } }
                        Label { text: I18n.tr("Pra baixar (via zinit, bloco gerenciado no .zshrc)")
                            font.pixelSize: Design.textSmall; color: Design.muted }
                        Repeater { model: root.termData.zshPlugins
                            SiriusSwitchRow { required property var modelData
                                title: modelData.name
                                    + (modelData.downloaded ? ""
                                        : " · " + I18n.tr("pra baixar"))
                                sub: I18n.tr(modelData.desc)
                                on: modelData.on
                                onTapped: if (root.termBusy === "")
                                    root.termRun(["zsh-plugin", modelData.id,
                                        modelData.on ? "off" : "on"],
                                        "zsh-" + modelData.id,
                                        "zshplugin") } }
                        Label { text: I18n.tr("Vale pra novos shells. Desligar tira a linha do bloco gerenciado; o plugin baixado continua em ~/.local/share/zinit.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Plugins do fish")
                            font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Repeater { model: root.termData.fishPlugins
                            SiriusSwitchRow { required property var modelData
                                title: modelData.name
                                    + (modelData.downloaded ? ""
                                        : " · " + I18n.tr("pra baixar"))
                                sub: I18n.tr(modelData.desc)
                                on: modelData.on
                                onTapped: if (root.termBusy === "")
                                    root.termRun(["fish-plugin", modelData.id,
                                        modelData.on ? "off" : "on"],
                                        "fish-" + modelData.id,
                                        "fishplugin:" + modelData.id + ":"
                                            + (modelData.on ? "off" : "on")) } }
                        Label { text: I18n.tr("Baixa pra ~/.config/fish/conf.d como sirius-<plugin>.fish; desligar renomeia pra .off. Vale pra novos fish.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    SiriusCard {
                        RowLayout { Layout.fillWidth: true
                            Label { text: I18n.tr("Arte do fastfetch")
                                font.pixelSize: Design.textBody
                                font.weight: Design.weightLabel
                                Layout.fillWidth: true }
                            Label { text: root.ffMsg !== "" ? root.ffMsg
                                    : (root.ffData.count || 0) + " "
                                        + I18n.tr("artes")
                                font.pixelSize: Design.textCaption
                                color: Theme.primary
                                elide: Text.ElideRight
                                Layout.maximumWidth: 340 } }
                        Label { text: I18n.tr("Logos de distro e artes ASCII prontos pra escolher. Vale pro próximo terminal.")
                            font.pixelSize: Design.textCaption
                            color: Design.muted; wrapMode: Text.WordWrap
                            Layout.fillWidth: true }
                        Label { visible: !root.ffData.installed
                            text: I18n.tr("Fastfetch não está instalado. A escolha fica guardada e vale quando instalar.")
                            font.pixelSize: Design.textCaption
                            color: Design.muted; wrapMode: Text.WordWrap
                            Layout.fillWidth: true }
                        Rectangle { Layout.fillWidth: true
                            radius: Design.radiusMd
                            color: root.termColor(0, "#131318")
                            border.width: 1; border.color: Design.hairline
                            implicitHeight: Math.max(96,
                                ffPreviewLabel.implicitHeight + 24)
                            clip: true
                            Label { id: ffPreviewLabel
                                anchors.centerIn: parent
                                visible: root.ffPreviewImage === ""
                                text: root.ffPreviewText
                                font.family: Config.sysTermFont
                                font.pixelSize: Math.max(6, Math.min(13,
                                    560 / Math.max(20, root.ffPreviewW),
                                    190 / Math.max(8, root.ffPreviewH)))
                                lineHeight: 0.95
                                color: Theme.primary }
                            Image { anchors.centerIn: parent
                                visible: root.ffPreviewImage !== ""
                                source: root.ffPreviewImage === "" ? ""
                                    : "file://" + root.ffPreviewImage
                                fillMode: Image.PreserveAspectFit
                                width: 220; height: 150
                                sourceSize.width: 440
                                sourceSize.height: 300 } }
                        Flow { Layout.fillWidth: true; spacing: Design.space8
                            SiriusChip { text: I18n.tr("Padrão da distro")
                                selected: root.ffSelectedId()
                                    === "builtin:auto"
                                onTapped: root.ffApply("builtin:auto") }
                            SiriusChip { text: I18n.tr("Sem logo")
                                selected: root.ffSelectedId() === "none"
                                onTapped: root.ffApply("none") } }
                        SiriusChoiceRow { title: I18n.tr("Cores da arte")
                            current: Config.sysFastfetchColor
                            model: [
                                {id:"paleta",name:I18n.tr("Paleta da Sirius")},
                                {id:"distro",name:I18n.tr("Cores da distro")},
                                {id:"mono",name:I18n.tr("Uma cor só")}]
                            onSelected: id => {
                                Config.set("sysFastfetchColor", id)
                                root.ffApplyCurrent() } }
                        SiriusSwitchRow {
                            title: I18n.tr("Aleatória a cada terminal")
                            sub: I18n.tr("Sorteia uma arte de texto a cada abertura.")
                            on: Config.sysFastfetchRandom
                            onTapped: {
                                const v = !Config.sysFastfetchRandom
                                Config.set("sysFastfetchRandom", v)
                                if (v) root.ffRun(["apply-random",
                                    Config.sysFastfetchColor], "random")
                                else root.ffApply(
                                    Config.sysFastfetchArt !== ""
                                        ? Config.sysFastfetchArt
                                        : "builtin:auto") } }
                        SiriusSearchField {
                            placeholder: I18n.tr("Buscar arte ou distro…")
                            onEdited: t => { root.ffQuery = t
                                root.ffLimit = 24
                                root.ffRefreshPreviews() } }
                        SiriusSegmented { Layout.fillWidth: true
                            selectedId: root.ffCat
                            model: [
                                {id:"todas",name:I18n.tr("Todas")},
                                {id:"distro",name:I18n.tr("Distros")},
                                {id:"pequena",name:I18n.tr("Pequenas")},
                                {id:"minha",name:I18n.tr("Minhas artes")}]
                            onSelected: id => { root.ffCat = id
                                root.ffLimit = 24
                                root.ffRefreshPreviews() } }
                        Label { visible: root.ffFiltered().length === 0
                            text: I18n.tr("Nenhuma arte encontrada.")
                            font.pixelSize: Design.textCaption
                            color: Design.muted }
                        Flow { Layout.fillWidth: true; spacing: Design.space8
                            Repeater { model: root.ffVisible()
                                Rectangle { required property var modelData
                                    readonly property bool isSel:
                                        root.ffSelectedId() === modelData.id
                                    width: 168; height: 118
                                    radius: Design.radiusMd
                                    color: isSel ? Design.activeBgStrong
                                        : ffHover.hovered
                                            ? Design.surface2
                                            : Design.inset
                                    border.width: isSel || activeFocus
                                        ? 2 : 1
                                    border.color: isSel || activeFocus
                                        ? Theme.primary : Design.hairline
                                    clip: true
                                    activeFocusOnTab: true
                                    Accessible.role: Accessible.Button
                                    Accessible.name: modelData.name
                                    Accessible.selected: isSel
                                    Keys.onReturnPressed:
                                        root.ffApply(modelData.id)
                                    Keys.onSpacePressed:
                                        root.ffApply(modelData.id)
                                    HoverHandler { id: ffHover
                                        onHoveredChanged: if (hovered)
                                            root.ffShowPreview(
                                                modelData.id) }
                                    Label { anchors.centerIn: parent
                                        anchors.verticalCenterOffset: -12
                                        visible: modelData.image === ""
                                        text: root.ffPreviews[modelData.id]
                                            || ""
                                        font.family: Config.sysTermFont
                                        font.pixelSize: Math.max(3,
                                            Math.min(8,
                                                250 / Math.max(12,
                                                    modelData.w),
                                                74 / Math.max(6,
                                                    modelData.h)))
                                        lineHeight: 0.95
                                        color: Theme.primary }
                                    Image { anchors.centerIn: parent
                                        anchors.verticalCenterOffset: -12
                                        visible: modelData.image !== ""
                                        source: modelData.image === "" ? ""
                                            : "file://" + modelData.image
                                        fillMode: Image.PreserveAspectFit
                                        width: 120; height: 72
                                        sourceSize.width: 240
                                        sourceSize.height: 144 }
                                    Label { anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        anchors.margins: Design.space6
                                        text: modelData.name
                                        font.pixelSize: Design.textCaption
                                        font.weight: isSel
                                            ? Design.weightLabel
                                            : Font.Normal
                                        color: Design.ink
                                        elide: Text.ElideRight
                                        horizontalAlignment:
                                            Text.AlignHCenter }
                                    MouseArea { anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked:
                                            root.ffApply(modelData.id) } } } }
                        RowLayout { Layout.fillWidth: true
                            spacing: Design.space8
                            SiriusButton {
                                visible: root.ffFiltered().length
                                    > root.ffLimit
                                text: I18n.tr("Mostrar mais")
                                onTapped: { root.ffLimit += 24
                                    root.ffRefreshPreviews() } }
                            Item { Layout.fillWidth: true }
                            Label { font.pixelSize: Design.textCaption
                                color: Design.muted
                                text: root.ffFiltered().length + " "
                                    + I18n.tr("artes") } }
                        SiriusActionRow {
                            title: I18n.tr("Enviar minha arte")
                            sub: I18n.tr("Arquivo .txt ou .ansi com arte ASCII, ou imagem. Fica só na sua máquina.")
                            onTapped: ffUploadPicker.running = true }
                        SiriusActionRow {
                            title: root.ffBusy === "sync"
                                ? I18n.tr("Baixando…")
                                : I18n.tr("Sincronizar repositório")
                            sub: I18n.tr("Baixa os logos oficiais mais novos do GitHub do fastfetch.")
                            onTapped: if (root.ffBusy === "")
                                root.ffRun(["sync"], "sync") }
                        SiriusActionRow {
                            visible: root.ffSelectedId()
                                .startsWith("user:")
                            title: I18n.tr("Remover esta arte")
                            onTapped: {
                                const id = root.ffSelectedId()
                                Config.set("sysFastfetchArt",
                                    "builtin:auto")
                                root.ffRun(["remove", id], "remove") } }
                        Label { text: I18n.tr("Artes do repositório oficial do fastfetch (MIT). Suas artes ficam só na sua máquina.")
                            font.pixelSize: Design.textCaption
                            color: Design.muted; wrapMode: Text.WordWrap
                            Layout.fillWidth: true }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Programação"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        SiriusChoiceRow { title: I18n.tr("Fonte mono do sistema"); current: Config.sysMonoFont
                            model: root.fontData.installed.filter(f => f.mono)
                                .map(f => ({ id: f.family, name: f.family }))
                            onSelected: id => Config.sysSet("sysMonoFont", id, ["gtk","mono",id + " 11"]) }
                    }
                    SiriusCard {
                        SiriusSwitchRow { title: I18n.tr("Neovim transparente")
                            sub: I18n.tr(I18n.tr("Fundo none via lua/sirius-managed.lua, sem mexer no tema."))
                            on: Config.sysNvimTransparent
                            onTapped: { const v = !Config.sysNvimTransparent
                                Config.sysSet("sysNvimTransparent", v, ["nvim-transparent", (v ? "on" : "off")]) } }
                        Label { text: I18n.tr("Git: ") + ((root.sysInfo.gitName || I18n.tr("sem nome")) + " <" + (root.sysInfo.gitEmail || I18n.tr("sem email")) + ">")
                            font.pixelSize: Design.textSmall; color: Design.muted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        Label { text: I18n.tr("Nome/email do git são só leitura aqui, pra não trocar identidade sem querer.")
                            font.pixelSize: Design.textCaption; color: Design.muted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                }
                Section { sid: "aplicativos"; title: I18n.tr("Aplicativos e Temas")
                    SiriusCard {
                        Label { text: I18n.tr("Busca federada"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        SiriusSwitchRow { title: I18n.tr("Arquivos na busca")
                            sub: I18n.tr("Procura arquivos na sua pasta pessoal pelo launcher.")
                            on: Config.searchFilesEnabled
                            onTapped: Config.set("searchFilesEnabled", !Config.searchFilesEnabled) }
                        SiriusSwitchRow { title: I18n.tr("Web na busca")
                            sub: I18n.tr("Último resultado abre a busca no navegador.")
                            on: Config.searchWebEnabled
                            onTapped: Config.set("searchWebEnabled", !Config.searchWebEnabled) }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Temas do sistema"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Loader { Layout.fillWidth: true
                            active: root.previewActive("aplicativos")
                            sourceComponent: Component {
                            ThemePreview { mode: "apps"
                                gtkName: root.previewGtk !== ""
                                    ? root.previewGtk : Config.sysGtkTheme
                                iconName: root.previewIcons !== ""
                                    ? root.previewIcons : Config.sysIconTheme
                                cursorName: root.previewCursor !== ""
                                    ? root.previewCursor : Config.sysCursorTheme } } }
                        SiriusChoiceRow { title: I18n.tr("Tema GTK"); current: Config.sysGtkTheme
                            model: root.themeData.gtk.map(n => ({ id: n, name: n }))
                            onHovered: id => root.previewGtk = id
                            onSelected: id => Config.sysSet("sysGtkTheme", id, ["gtk","gtk",id]) }
                        SiriusChoiceRow { title: I18n.tr("Ícones"); current: Config.sysIconTheme
                            model: root.themeData.icons.map(n => ({ id: n, name: n }))
                            onHovered: id => root.previewIcons = id
                            onSelected: id => Config.sysSet("sysIconTheme", id, ["gtk","icons",id]) }
                        SiriusChoiceRow { title: "Cursor"; current: Config.sysCursorTheme
                            model: root.themeData.cursors.map(n => ({ id: n, name: n }))
                            onHovered: id => root.previewCursor = id
                            onSelected: id => Config.sysSet("sysCursorTheme", id, ["gtk","cursor",id]) }
                        Label { text: I18n.tr("Listas lidas do sistema: tudo que estiver em ~/.local/share ou /usr/share aparece aqui.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        SiriusSwitchRow { title: I18n.tr("Firefox dinâmico (pywalfox)")
                            sub: I18n.tr("Segue o tema da Sirius (wallpaper, preset ou custom). Desligar move o native host pra .sirius-off.")
                            on: Config.sysFirefoxDynamic
                            onTapped: { const v = !Config.sysFirefoxDynamic
                                Config.sysSet("sysFirefoxDynamic", v, ["browser-theme", "firefox", (v ? "on" : "off")]) } }
                        RowLayout { Layout.fillWidth: true; spacing: Design.space12
                            visible: !(root.sysInfo.browsers || {}).firefox
                            Label { text: I18n.tr("Não instalado")
                                font.pixelSize: Design.textCaption; color: Design.muted
                                Layout.fillWidth: true }
                            SiriusButton { primary: true
                                text: root.browserBusy === "firefox"
                                    ? I18n.tr("Baixando…") : I18n.tr("Instalar")
                                enabledBtn: root.browserBusy === ""
                                onTapped: root.browserInstall("firefox") } }
                        SiriusSwitchRow { title: I18n.tr("Zen dinâmico (pywalfox)")
                            sub: I18n.tr("Segue o tema da Sirius, igual ao Firefox. Desligar move o native host pra .sirius-off.")
                            on: Config.sysZenDynamic
                            onTapped: { const v = !Config.sysZenDynamic
                                Config.sysSet("sysZenDynamic", v, ["browser-theme", "zen", (v ? "on" : "off")]) } }
                        RowLayout { Layout.fillWidth: true; spacing: Design.space12
                            visible: !(root.sysInfo.browsers || {}).zen
                            Label { text: I18n.tr("Não instalado")
                                font.pixelSize: Design.textCaption; color: Design.muted
                                Layout.fillWidth: true }
                            SiriusButton { primary: true
                                text: root.browserBusy === "zen"
                                    ? I18n.tr("Baixando…") : I18n.tr("Instalar")
                                enabledBtn: root.browserBusy === ""
                                onTapped: root.browserInstall("zen") } }
                        SiriusSwitchRow { title: I18n.tr("Chromium dinâmico (tema gerado)")
                            sub: I18n.tr("Tema gerado em ~/.local/share/sirius-shell/chromium-theme — carregue uma vez em chrome://extensions (modo desenvolvedor). Atualiza ao reabrir o navegador.")
                            on: Config.sysChromiumDynamic
                            onTapped: { const v = !Config.sysChromiumDynamic
                                Config.sysSet("sysChromiumDynamic", v, ["browser-theme", "chromium", (v ? "on" : "off")]) } }
                        RowLayout { Layout.fillWidth: true; spacing: Design.space12
                            visible: !(root.sysInfo.browsers || {}).chromium
                            Label { text: I18n.tr("Não instalado")
                                font.pixelSize: Design.textCaption; color: Design.muted
                                Layout.fillWidth: true }
                            SiriusButton { primary: true
                                text: root.browserBusy === "chromium"
                                    ? I18n.tr("Baixando…") : I18n.tr("Instalar")
                                enabledBtn: root.browserBusy === ""
                                onTapped: root.browserInstall("chromium") } }
                        Label { visible: root.browserMsg !== ""
                            text: root.browserMsg
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        SiriusChoiceRow { title: I18n.tr("Tema do Spotify"); current: Config.sysSpicetifyTheme
                            model: (root.spiceData.themes && root.spiceData.themes.length
                                ? root.spiceData.themes : [{id:"sirius",name:"Sirius Editorial"}])
                                .map(t => ({ id: t.id, name: t.name }))
                            onSelected: id => Config.sysSet("sysSpicetifyTheme", id, ["spicetify-theme"]) }
                        Label { text: I18n.tr("Nosso tema ou um tema seu já instalado no Spicetify. Ajustes aplicam em tempo real, sem reiniciar o Spotify.")
                            font.pixelSize: Design.textCaption; color: Design.muted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        SiriusChoiceRow { title: I18n.tr("Esquema de cores"); current: Config.sysSpicetifyScheme
                            visible: Config.sysSpicetifyTheme !== "sirius"
                            model: (((root.spiceData.themes || []).find(t => t.id === Config.sysSpicetifyTheme) || {}).schemes || [])
                                .map(n => ({ id: n, name: n }))
                            onSelected: id => Config.sysSet("sysSpicetifyScheme", id, ["spicetify-theme"]) }
                        ColumnLayout { visible: Config.sysSpicetifyTheme === "sirius"
                            Layout.fillWidth: true; spacing: Design.space12
                            Loader { Layout.fillWidth: true
                                active: root.previewActive("aplicativos")
                                sourceComponent: Component {
                                ThemePreview { mode: "spotify"
                                    spotifyStyleOverride: root.previewSpotifyStyle
                                    spotifyCornersOverride: root.previewSpotifyCorners
                                    spotifyFontOverride: root.previewSpotifyFont } } }
                            SiriusSwitchRow { title: I18n.tr("Seguir paleta da Sirius")
                                sub: I18n.tr("Wallpaper, preset ou cores próprias. Trocar o wallpaper regenera a paleta sem reiniciar o Spotify.")
                                on: Config.sysSpicetifyFollow
                                onTapped: Config.sysSet("sysSpicetifyFollow", !Config.sysSpicetifyFollow, ["spicetify-theme"]) }
                            SiriusChoiceRow { title: I18n.tr("Cor de destaque"); current: Config.sysSpicetifyAccent
                                model: [{id:"paleta",name:I18n.tr("Da paleta")},{id:"verde",name:I18n.tr("Verde")},{id:"azul",name:I18n.tr("Azul")},{id:"rosa",name:I18n.tr("Rosa")},{id:"ambar",name:I18n.tr("Âmbar")},{id:"violeta",name:I18n.tr("Violeta")},{id:"vermelho",name:I18n.tr("Vermelho")}]
                                onSelected: id => Config.sysSet("sysSpicetifyAccent", id, ["spicetify-theme"]) }
                            SiriusChoiceRow { title: I18n.tr("Tom das superfícies"); current: Config.sysSpicetifyTone
                                model: [{id:"paleta",name:I18n.tr("Da paleta")},{id:"preto",name:I18n.tr("Preto profundo")},{id:"cinza",name:I18n.tr("Cinza tingido")}]
                                onSelected: id => Config.sysSet("sysSpicetifyTone", id, ["spicetify-theme"]) }
                            SiriusChoiceRow { title: I18n.tr("Material"); current: Config.sysSpicetifyMaterial
                                model: [{id:"vidro",name:I18n.tr("Vidro")},{id:"translucido",name:I18n.tr("Translúcido")},{id:"solido",name:I18n.tr("Sólido")}]
                                onSelected: id => Config.sysSet("sysSpicetifyMaterial", id, ["spicetify-theme"]) }
                            SiriusChoiceRow { title: I18n.tr("Densidade"); current: Config.sysSpicetifyStyle
                                model: [{id:"editorial",name:I18n.tr("Editorial")},{id:"compacto",name:I18n.tr("Compacto")},{id:"arejado",name:I18n.tr("Arejado")}]
                                onHovered: id => root.previewSpotifyStyle = id
                                onSelected: id => Config.sysSet("sysSpicetifyStyle", id, ["spicetify-theme"]) }
                            SiriusChoiceRow { title: I18n.tr("Cantos"); current: Config.sysSpicetifyCorners
                                model: [{id:"suaves",name:I18n.tr("Suaves")},{id:"retos",name:I18n.tr("Retos")}]
                                onHovered: id => root.previewSpotifyCorners = id
                                onSelected: id => Config.sysSet("sysSpicetifyCorners", id, ["spicetify-theme"]) }
                            SiriusChoiceRow { title: I18n.tr("Fonte"); current: Config.sysSpicetifyFont
                                model: [{id:"geist",name:"Geist"},{id:"inter",name:"Inter"},{id:"space-grotesk",name:"Space Grotesk"}]
                                onHovered: id => root.previewSpotifyFont = id
                                onSelected: id => Config.sysSet("sysSpicetifyFont", id, ["spicetify-theme"]) }
                            SiriusSwitchRow { title: I18n.tr("Ocultar extras")
                                sub: I18n.tr("Esconde podcasts, vídeos e feed de amigos quando o Spotify mostra.")
                                on: Config.sysSpicetifyHideExtras
                                onTapped: Config.sysSet("sysSpicetifyHideExtras", !Config.sysSpicetifyHideExtras, ["spicetify-theme"]) }
                            SiriusButton { text: I18n.tr("Voltar ao padrão")
                                onTapped: {
                                    Config.set("sysSpicetifyFollow", true)
                                    Config.set("sysSpicetifyAccent", "paleta")
                                    Config.set("sysSpicetifyTone", "paleta")
                                    Config.set("sysSpicetifyMaterial", "vidro")
                                    Config.set("sysSpicetifyStyle", "editorial")
                                    Config.set("sysSpicetifyCorners", "suaves")
                                    Config.set("sysSpicetifyFont", "geist")
                                    Config.sysSet("sysSpicetifyHideExtras", false, ["spicetify-theme"]) } }
                        }
                    }
                    SiriusCard {
                        RowLayout { Layout.fillWidth: true
                            Label { text: I18n.tr("Catálogo de ícones pra baixar")
                                font.pixelSize: Design.textBody; font.weight: Design.weightLabel
                                Layout.fillWidth: true }
                            Label { text: root.catalogMsg; visible: text !== ""
                                font.pixelSize: Design.textCaption; color: Theme.primary } }
                        Repeater { model: root.iconCatalog
                            Rectangle { required property var modelData
                                Layout.fillWidth: true; radius: Design.radiusMd
                                color: Design.surface1
                                implicitHeight: iconRow.implicitHeight + 20
                                RowLayout { id: iconRow; anchors.fill: parent
                                    anchors.margins: Design.space10; spacing: Design.space12
                                    ColumnLayout { Layout.fillWidth: true; spacing: Design.space2
                                        Label { text: modelData.name; font.pixelSize: Design.textBody
                                            font.weight: Design.weightLabel }
                                        Label { text: I18n.tr(modelData.desc)
                                                + (modelData.installed
                                                    ? " · " + I18n.tr("instalado") : "")
                                            font.pixelSize: Design.textCaption; color: Design.muted } }
                                    SiriusButton {
                                        text: modelData.installed ? I18n.tr("Aplicar")
                                            : root.catalogBusy === modelData.id
                                                ? I18n.tr("Baixando…") : I18n.tr("Baixar")
                                        primary: !modelData.installed
                                        enabledBtn: root.catalogBusy === ""
                                        onTapped: {
                                            if (modelData.installed) {
                                                const found = root.themeData.icons.find(
                                                    n => n.startsWith(modelData.check))
                                                if (found) Config.sysSet("sysIconTheme",
                                                    found, ["gtk", "icons", found])
                                            } else root.catalogRun(
                                                ["icon-install", modelData.id],
                                                modelData.id, "") } } } } }
                        Label { text: I18n.tr("Instala em ~/.local/share/icons, sem sudo. Depois de baixar, as variantes aparecem na lista de Ícones acima.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Apps padrão"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        SiriusChoiceRow { title: I18n.tr("Navegador"); current: Config.sysDefaultBrowser
                            model: [{id:"firefox.desktop",name:I18n.tr("Firefox")}]
                            onSelected: id => Config.sysSet("sysDefaultBrowser", id, ["default-app","browser",id]) }
                        SiriusChoiceRow { title: I18n.tr("Terminal"); current: Config.sysDefaultTerminal
                            model: root.termData.emulators.filter(e => e.installed)
                                .map(e => ({ id: e.desktop, name: e.name }))
                            onSelected: id => {
                                const emu = root.termData.emulators
                                    .find(e => e.desktop === id)
                                if (emu) root.termRun(["emulator-default",
                                    emu.id], "emu-" + emu.id,
                                    "emudefault:" + emu.id + ":" + id) } }
                        SiriusChoiceRow { title: I18n.tr("Arquivos"); current: Config.sysDefaultFiles
                            model: [{id:"org.gnome.Nautilus.desktop",name:I18n.tr("Nautilus")}]
                            onSelected: id => Config.sysSet("sysDefaultFiles", id, ["default-app","files",id]) }
                        SiriusChoiceRow { title: I18n.tr("Editor de texto"); current: Config.sysDefaultEditor
                            model: [{id:"micro.desktop",name:"micro"},{id:"org.neovim.nvim.desktop",name:I18n.tr("Neovim")}]
                            onSelected: id => Config.sysSet("sysDefaultEditor", id, ["default-app","editor",id]) }
                        SiriusChoiceRow { title: I18n.tr("Player"); current: Config.sysDefaultPlayer
                            model: [{id:"mpv.desktop",name:"mpv"}]
                            onSelected: id => Config.sysSet("sysDefaultPlayer", id, ["default-app","player",id]) }
                        SiriusChoiceRow { title: I18n.tr("Imagens"); current: Config.sysDefaultImage
                            model: [{id:"imv.desktop",name:"imv"}]
                            onSelected: id => Config.sysSet("sysDefaultImage", id, ["default-app","image",id]) }
                        Label { text: I18n.tr("Só lista o que está instalado. O terminal padrão vale pro Super+Q e pra shell; mais opções e downloads na seção Terminal.")
                            font.pixelSize: Design.textCaption; color: Design.muted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                }

                Section { sid: "musica"; title: I18n.tr("Produção Musical")
                    SiriusCard {
                        SiriusSwitchRow { title: I18n.tr("Mostrar produção musical")
                            sub: I18n.tr("DAW, PipeWire e plugins. Desligado, a seção fica só neste interruptor.")
                            on: Config.musicSectionEnabled
                            onTapped: Config.set("musicSectionEnabled", !Config.musicSectionEnabled) }
                        ColumnLayout { visible: Config.musicSectionEnabled
                            Layout.fillWidth: true; spacing: Design.space12
                        SiriusChoiceRow { title: I18n.tr("DAW padrão"); current: Config.sysDaw
                            model: [{id:"waveform14.desktop",name:I18n.tr("Waveform 14")},{id:"ardour9.desktop",name:I18n.tr("Ardour 9")}]
                            onSelected: id => Config.set("sysDaw", id) }
                        // Consumidor real do sysDaw: abre a DAW escolhida
                        // pelo mesmo lancamento do launcher. Sem a
                        // DAW instalada, o botao desabilita em vez de fingir.
                        SiriusButton { text: I18n.tr("Abrir DAW padrão")
                            enabledBtn: !!DesktopEntries.byId(Config.sysDaw)
                            onTapped: Config.launchApp(DesktopEntries.byId(Config.sysDaw)) }
                        SiriusChoiceRow { title: I18n.tr("Sample rate (PipeWire)"); current: String(Config.sysSampleRate)
                            model: [{id:"44100",name:I18n.tr("44.1 kHz")},{id:"48000",name:I18n.tr("48 kHz")},{id:"96000",name:I18n.tr("96 kHz")}]
                            onSelected: id => Config.sysSet("sysSampleRate", parseInt(id),
                                ["pipewire", id, String(Config.sysQuantum)]) }
                        SiriusChoiceRow { title: I18n.tr("Buffer / quantum"); current: String(Config.sysQuantum)
                            model: [{id:"128",name:"128"},{id:"256",name:"256"},{id:"512",name:"512"},
                                    {id:"1024",name:"1024"},{id:"2048",name:"2048"}]
                            onSelected: id => Config.sysSet("sysQuantum", parseInt(id),
                                ["pipewire", String(Config.sysSampleRate), id]) }
                        Label { text: I18n.tr("Buffer aplica na hora (force-quantum). Sample rate persiste em pipewire.conf.d e vale no próximo login do PipeWire. Buffer menor = menos latência, mais CPU.")
                            font.pixelSize: Design.textCaption; color: Design.muted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        Label { text: I18n.tr("Saída atual: ") + (root.sysInfo.sink || "—")
                            font.pixelSize: Design.textSmall; color: Design.muted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        Label { text: I18n.tr("Plugins: ") + (root.sysInfo.pluginPaths || []).join("  ·  ")
                            font.pixelSize: Design.textSmall; color: Design.muted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        }
                    }
                }

                Section { sid: "otimizacoes"; title: I18n.tr("Otimizações")
                    SiriusCard {
                        SiriusChoiceRow { title: I18n.tr("Perfil"); current: Config.sysPerfProfile
                            model: [{id:"performance",name:I18n.tr("Performance")},{id:"equilibrado",name:I18n.tr("Equilibrado")},
                                    {id:"qualidade",name:I18n.tr("Qualidade")}]
                            onSelected: id => {
                                Config.set("sysPerfProfile", id)
                                if (id === "performance") {
                                    Config.set("sysBlurPasses", 1); Config.set("sysBlurSize", 2)
                                    Config.set("sysShadows", false); Config.set("sysHyprAnimations", false)
                                } else if (id === "qualidade") {
                                    Config.set("sysBlurPasses", 3); Config.set("sysBlurSize", 6)
                                    Config.set("sysShadows", true); Config.set("sysHyprAnimations", true)
                                } else {
                                    Config.set("sysBlurPasses", 2); Config.set("sysBlurSize", 2)
                                    Config.set("sysShadows", true); Config.set("sysHyprAnimations", true)
                                }
                                Config.sysRun(["apply-hypr"]) } }
                        SiriusSwitchRow { title: I18n.tr("Animações do Hyprland"); on: Config.sysHyprAnimations
                            onTapped: Config.sysSet("sysHyprAnimations", !Config.sysHyprAnimations, ["apply-hypr"]) }
                        SiriusSwitchRow { title: I18n.tr("Tearing (allow_tearing)")
                            sub: I18n.tr(I18n.tr("Menos latência em fullscreen, pode rasgar a imagem. TV 60Hz: ganho pequeno."))
                            on: Config.sysTearing
                            onTapped: Config.sysSet("sysTearing", !Config.sysTearing, ["apply-hypr"]) }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Memória: ") + (root.sysInfo.mem || "—")
                            font.pixelSize: Design.textSmall; color: Design.muted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        Label { text: "zram: " + (root.sysInfo.zram || "—") + I18n.tr(" (tamanho, dados, comprimido)")
                            font.pixelSize: Design.textSmall; color: Design.muted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        Label { text: I18n.tr("Governor da CPU: ") + (root.sysInfo.governor || "—") + I18n.tr(" (trocar pede sudo, fica manual)")
                            font.pixelSize: Design.textSmall; color: Design.muted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                }

                Section { sid: "jogos"; title: I18n.tr("Jogos")
                    Binding { target: Games; property: "tabOpen"
                        value: parent.visible && Config.gamesSectionEnabled }
                    SiriusCard {
                        SiriusSwitchRow { title: I18n.tr("Mostrar jogos")
                            sub: I18n.tr("GameMode, Gamescope, MangoHud e Proton. Desligado, a seção fica só neste interruptor.")
                            on: Config.gamesSectionEnabled
                            onTapped: Config.set("gamesSectionEnabled", !Config.gamesSectionEnabled) }
                        ColumnLayout { visible: Config.gamesSectionEnabled
                            Layout.fillWidth: true; spacing: Design.space12
                        SiriusSwitchRow { title: I18n.tr("Modo jogo"); on: Config.gameModeEnabled
                            onTapped: Games.toggle() }
                        SiriusSwitchRow { title: I18n.tr("Não perturbe enquanto joga"); on: Config.gameDnd
                            onTapped: Config.set("gameDnd", !Config.gameDnd) }
                        SiriusSwitchRow { title: I18n.tr("Cafeína enquanto joga"); on: Config.gameCaffeine
                            onTapped: Config.set("gameCaffeine", !Config.gameCaffeine) }
                        SiriusSwitchRow { title: I18n.tr("Reduzir animações"); on: Config.gameReduceAnimations
                            onTapped: Config.set("gameReduceAnimations", !Config.gameReduceAnimations) }
                        SiriusSwitchRow { title: I18n.tr("Desligar analisador"); on: Config.gameAnalyzerOff
                            onTapped: Config.set("gameAnalyzerOff", !Config.gameAnalyzerOff) }
                        }
                    }
                    GamesSection { id: gamesSection; visible: Config.gamesSectionEnabled }
                }

                Section { sid: "perfis"; title: I18n.tr("Perfis de contexto")
                    SiriusCard {
                        Flow { Layout.fillWidth: true; spacing: Design.space8
                            Repeater { model: Config.contextProfiles
                                SiriusButton { required property var modelData
                                    text: root.contextName(modelData)
                                        + (Config.contextActive === modelData.id ? " \u2022" : "")
                                    primary: root.contextSel === modelData.id
                                    onTapped: root.contextSel = modelData.id } } }
                        RowLayout { Layout.fillWidth: true; spacing: Design.space8
                            SiriusButton { text: Config.contextActive === root.contextSel
                                    ? I18n.tr("Desativar perfil") : I18n.tr("Ativar perfil")
                                primary: true
                                onTapped: ContextProfiles.toggle(root.contextSel) }
                            SiriusButton { text: I18n.tr("Novo perfil")
                                onTapped: root.contextSel = ContextProfiles.add() }
                            SiriusButton { text: I18n.tr("Excluir perfil")
                                enabledBtn: (Config.contextProfiles || []).length > 1
                                onTapped: { ContextProfiles.remove(root.contextSel)
                                    root.contextSel = (Config.contextProfiles[0] || {}).id || "" } } }
                    }
                    SiriusCard { visible: root.contextCurrent !== null
                        Label { text: I18n.tr("Nome do perfil")
                            font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Rectangle { Layout.fillWidth: true; height: 34; radius: Design.radiusSm; color: Design.inset
                            TextInput { anchors.fill: parent; anchors.leftMargin: Design.space10
                                anchors.rightMargin: Design.space10; clip: true
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.textColor; font.pixelSize: Design.textSmall
                                text: root.contextCurrent ? root.contextName(root.contextCurrent) : ""
                                onEditingFinished: if (root.contextCurrent)
                                    ContextProfiles.update(root.contextCurrent.id, { name: text.trim() }) } }
                        SiriusSwitchRow { title: I18n.tr("Não perturbe")
                            on: root.contextCurrent ? root.contextCurrent.dnd : false
                            onTapped: ContextProfiles.update(root.contextCurrent.id,
                                { dnd: !root.contextCurrent.dnd }) }
                        SiriusSwitchRow { title: I18n.tr("Cafeína")
                            on: root.contextCurrent ? root.contextCurrent.caffeine : false
                            onTapped: ContextProfiles.update(root.contextCurrent.id,
                                { caffeine: !root.contextCurrent.caffeine }) }
                        SiriusSwitchRow { title: I18n.tr("Analisador ligado")
                            on: root.contextCurrent ? root.contextCurrent.analyzer : false
                            onTapped: ContextProfiles.update(root.contextCurrent.id,
                                { analyzer: !root.contextCurrent.analyzer }) }
                        SiriusSwitchRow { title: I18n.tr("Widgets do desktop")
                            on: root.contextCurrent ? root.contextCurrent.desktop : false
                            onTapped: ContextProfiles.update(root.contextCurrent.id,
                                { desktop: !root.contextCurrent.desktop }) }
                        SiriusChoiceRow { title: I18n.tr("Animações")
                            current: root.contextCurrent ? root.contextCurrent.animations : "manter"
                            model: [{id:"manter",name:I18n.tr("Manter")},
                                    {id:"suave",name:I18n.tr("Suave")},
                                    {id:"desligada",name:I18n.tr("Desligada")}]
                            onSelected: id => ContextProfiles.update(root.contextCurrent.id,
                                { animations: id }) }
                        SiriusChoiceRow { title: I18n.tr("Desativar sozinho")
                            current: String(root.contextCurrent ? root.contextCurrent.timerMinutes : 0)
                            model: [{id:"0",name:I18n.tr("Nunca")},{id:"30",name:"30 min"},
                                    {id:"60",name:"1 h"},{id:"120",name:"2 h"}]
                            onSelected: id => ContextProfiles.update(root.contextCurrent.id,
                                { timerMinutes: parseInt(id) }) }
                        RowLayout { Layout.fillWidth: true; spacing: Design.space8
                            SiriusButton { text: I18n.tr("Usar wallpaper atual")
                                onTapped: ContextProfiles.update(root.contextCurrent.id,
                                    { wallpaper: Config.wallpaper }) }
                            SiriusButton { text: I18n.tr("Manter wallpaper")
                                onTapped: ContextProfiles.update(root.contextCurrent.id,
                                    { wallpaper: "" }) } }
                        Label { text: root.contextCurrent && root.contextCurrent.wallpaper
                                ? root.contextCurrent.wallpaper : I18n.tr("Wallpaper não muda neste perfil.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                }

                Section { sid: "tela"; title: I18n.tr("Tela")
                    SiriusCard {
                        SiriusChoiceRow { title: I18n.tr("Resolução / taxa (HDMI-A-1)"); current: Config.sysMonitorMode
                            model: [{id:"1920x1080@60",name:I18n.tr("1080p 60")},{id:"1920x1080@50",name:I18n.tr("1080p 50")},
                                    {id:"1920x1080@30",name:I18n.tr("1080p 30")},{id:"1280x720@60",name:I18n.tr("720p 60")}]
                            onSelected: id => Config.sysSet("sysMonitorMode", id,
                                ["monitor", id, String(Config.sysMonitorScale), String(Config.sysMonitorTransform)]) }
                        SiriusChoiceRow { title: I18n.tr("Escala"); current: String(Config.sysMonitorScale)
                            model: [{id:"1",name:"100%"},{id:"1.25",name:"125%"},{id:"1.5",name:"150%"},{id:"2",name:"200%"}]
                            onSelected: id => Config.sysSet("sysMonitorScale", parseFloat(id),
                                ["monitor", Config.sysMonitorMode, id, String(Config.sysMonitorTransform)]) }
                        SiriusChoiceRow { title: I18n.tr("Rotação"); current: String(Config.sysMonitorTransform)
                            model: [{id:"0",name:I18n.tr("Normal")},{id:"1",name:"90°"},{id:"2",name:"180°"},{id:"3",name:"270°"}]
                            onSelected: id => Config.sysSet("sysMonitorTransform", parseInt(id),
                                ["monitor", Config.sysMonitorMode, String(Config.sysMonitorScale), id]) }
                        Label { text: I18n.tr("Aplica na hora via hyprctl. Não persiste no hyprland.lua — reboot volta pra 1080p60 escala 1.")
                            font.pixelSize: Design.textCaption; color: Design.muted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    SiriusCard {
                        SiriusSwitchRow { title: I18n.tr("Luz noturna (hyprsunset)"); on: Config.sysNightLight
                            onTapped: { const v = !Config.sysNightLight
                                Config.sysSet("sysNightLight", v,
                                    ["nightlight", (v ? "on" : "off"), String(Config.sysNightTemp)]) } }
                        SiriusSliderRow { title: I18n.tr("Temperatura"); min: 2500; max: 6500; step: 100; unit: " K"
                            value: Config.sysNightTemp
                            onChanged: v => { Config.set("sysNightTemp", Math.round(v))
                                if (Config.sysNightLight)
                                    Config.sysRun(["nightlight", "on", String(Math.round(v))]) } }
                    }
                }



                Section { sid: "captura"; title: I18n.tr("Captura")
                    SiriusCard {
                        Label { text: I18n.tr("Pasta de destino")
                            font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Label { text: I18n.tr("Vazia usa a pasta de imagens do sistema (XDG) + Screenshots. Preenchida é a pasta exata.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        RowLayout { Layout.fillWidth: true; spacing: Design.space8
                            Rectangle { Layout.fillWidth: true; height: 34; radius: Design.radiusSm; color: Design.inset
                                TextInput { id: captureDirInput; anchors.fill: parent
                                    anchors.leftMargin: Design.space10; anchors.rightMargin: Design.space10
                                    verticalAlignment: TextInput.AlignVCenter; clip: true
                                    color: Theme.textColor; font.pixelSize: Design.textSmall
                                    text: Config.captureDir
                                    onActiveFocusChanged: if (activeFocus) selectAll()
                                    onAccepted: { Config.set("captureDir", text.trim()); captureStatusProc.running = true; focus = false } } }
                            SiriusButton { text: I18n.tr("Aplicar")
                                onTapped: { Config.set("captureDir", captureDirInput.text.trim()); captureStatusProc.running = true } }
                            SiriusButton { text: I18n.tr("Padrão do sistema")
                                onTapped: { Config.set("captureDir", ""); captureDirInput.text = ""; captureStatusProc.running = true } }
                        }
                        Label { text: I18n.tr("Salvando em: ") + root.captureResolvedDir
                            visible: root.captureResolvedDir !== ""
                            font.pixelSize: Design.textCaption; color: Design.muted
                            elide: Text.ElideMiddle; Layout.fillWidth: true }
                        SiriusChoiceRow { title: I18n.tr("Formato da imagem"); current: Config.captureFormat
                            model: [{id:"png",name:"PNG"},{id:"jpeg",name:"JPEG"},{id:"ppm",name:"PPM"}]
                            onSelected: id => Config.set("captureFormat", id) }
                        SiriusSwitchRow { title: I18n.tr("Copiar ao capturar")
                            sub: I18n.tr("A imagem vai pra área de transferência junto com o arquivo.")
                            on: Config.captureCopy
                            onTapped: Config.set("captureCopy", !Config.captureCopy) }
                        SiriusSwitchRow { title: I18n.tr("Anotar direto no satty")
                            sub: I18n.tr("Toda captura abre no satty pra anotar.")
                            on: Config.captureAnnotate
                            onTapped: Config.set("captureAnnotate", !Config.captureAnnotate) }
                        SiriusSwitchRow { title: I18n.tr("Flash ao capturar")
                            on: Config.captureFlash
                            onTapped: Config.set("captureFlash", !Config.captureFlash) }
                        SiriusSwitchRow { title: I18n.tr("Som ao capturar")
                            on: Config.captureSound
                            onTapped: Config.set("captureSound", !Config.captureSound) }
                        SiriusSwitchRow { title: I18n.tr("Gravar com áudio")
                            sub: I18n.tr("A gravação de tela inclui o áudio do sistema.")
                            on: Config.captureRecordAudio
                            onTapped: Config.set("captureRecordAudio", !Config.captureRecordAudio) }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Testar agora")
                            font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Flow { Layout.fillWidth: true; spacing: Design.space8
                            SiriusButton { text: I18n.tr("Tela cheia")
                                onTapped: root.captureTest("captureFull") }
                            SiriusButton { text: I18n.tr("Região")
                                onTapped: root.captureTest("captureRegion") }
                            SiriusButton { text: I18n.tr("Janela ativa")
                                onTapped: root.captureTest("captureWindow") }
                            SiriusButton { text: I18n.tr("Gravar / parar")
                                onTapped: root.captureTest("captureRecord") }
                        }
                        Label { text: I18n.tr("Atalhos editáveis em Configurações → Atalhos.")
                            font.pixelSize: Design.textCaption; color: Design.muted }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Ferramentas")
                            font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Repeater { model: [
                                {id:"grim", sub:I18n.tr("Captura a imagem (obrigatório)")},
                                {id:"wl-copy", sub:I18n.tr("Copia pra área de transferência")},
                                {id:"satty", sub:I18n.tr("Anotação da captura")},
                                {id:"wf-recorder", sub:I18n.tr("Gravação de tela")}]
                            RowLayout { required property var modelData
                                Layout.fillWidth: true; spacing: Design.space10
                                ColumnLayout { Layout.fillWidth: true; spacing: Design.space1
                                    Label { text: modelData.id; font.pixelSize: Design.textBody
                                        font.weight: Design.weightLabel }
                                    Label { text: modelData.sub; font.pixelSize: Design.textCaption
                                        color: Design.muted } }
                                Label { text: root.captureTools[modelData.id]
                                        ? I18n.tr("Instalado") : I18n.tr("Não instalado")
                                    font.pixelSize: Design.textCaption; color: Design.muted }
                                SiriusButton { text: I18n.tr("Instalar")
                                    visible: !root.captureTools[modelData.id]
                                    onTapped: root.captureInstall(modelData.id) }
                            } }
                    }
                }

                Section { sid: "atalhos"; title: I18n.tr("Atalhos")
                    SiriusSearchField { placeholder: I18n.tr("Buscar atalho ou ação…")
                        onEdited: t => root.keybindQuery = t.trim() }
                    SiriusCard {
                        Label { text: I18n.tr("SIRIUS — EDITÁVEIS"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Label { text: I18n.tr("Clique num atalho e pressione a combinação. Esc cancela, Backspace limpa. Combo em conflito não é aplicado — ou usa Substituir pra desativar a antiga (restaurável) e ficar com a da Sirius.")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        Repeater { model: root.filteredKeybindActions
                            ShortcutRow { required property var modelData
                                actionId: modelData.id; title: modelData.title; sub: modelData.sub
                                combo: (Config.keybinds || {})[modelData.id] || ""
                                conflict: root.bindInfo(modelData.id).conflict || ""
                                conflictAction: root.bindInfo(modelData.id).conflictAction || ""
                                overridden: root.bindInfo(modelData.id).overridden || false
                                replacedAction: root.bindInfo(modelData.id).replacedAction || ""
                                applied: root.bindInfo(modelData.id).applied || false
                                capturing: root.capturingId === modelData.id
                                onCaptureRequested: root.capturingId = modelData.id
                                onCaptured: combo => root.finishCapture(combo)
                                onCancelled: root.capturingId = ""
                                onCleared: { root.capturingId = modelData.id; root.finishCapture("") }
                                onReplaceRequested: { Config.setKeybindOverride(modelData.id,
                                    root.bindInfo(modelData.id).combo,
                                    root.bindInfo(modelData.id).conflictAction)
                                    keybindRefresh.restart() }
                                onRestoreRequested: { Config.clearKeybindOverride(modelData.id)
                                    keybindRefresh.restart() } } }
                        SiriusSwitchRow { title: I18n.tr("Restaurar atalhos padrão"); on: false
                            onTapped: {
                                // Todas as 20 binds, igual a
                                // Config.defaultKeybinds/keybinds.py:
                                // antes restaurar so voltava 10 e o
                                // resto ficava como estava, calado.
                                const defaults = { launcher:"SUPER+SPACE", overview:"SUPER+TAB",
                                    panel:"SUPER+SHIFT+SPACE", notifications:"SUPER+SHIFT+N",
                                    settings:"SUPER+COMMA", binds:"SUPER+H", lock:"SUPER+L",
                                    caffeine:"SUPER+SHIFT+C",
                                    analyzer:"SUPER+SHIFT+A", tasks:"CTRL+SHIFT+ESCAPE",
                                    captureFull:"PRINT", captureRegion:"SUPER+CTRL+P",
                                    captureWindow:"SUPER+SHIFT+PRINT",
                                    captureAnnotate:"SUPER+SHIFT+P",
                                    captureRecord:"SUPER+SHIFT+R", wallpaper:"SUPER+W",
                                    player:"SUPER+SHIFT+M", clipboard:"SUPER+SHIFT+V", playPause:"XF86AUDIOPLAY",
                                    nextTrack:"XF86AUDIONEXT", prevTrack:"XF86AUDIOPREV" }
                                for (const k in defaults) Config.setKeybind(k, defaults[k])
                                keybindRefresh.restart() } }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("HYPRLAND — FIXOS"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Label { text: I18n.tr("Lidos de ~/.dotfiles/hypr/keybinds.lua — somente leitura.")
                            .replace("~/.dotfiles/hypr/keybinds.lua",
                                root.keybindStatus.keybindsFile
                                || "~/.config/hypr/keybinds.lua")
                            font.pixelSize: Design.textCaption; color: Design.muted
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        Repeater { model: root.filteredHyprBinds
                            RowLayout { required property var modelData
                                Layout.fillWidth: true; spacing: Design.space12
                                Label { text: modelData.combo; font.pixelSize: Design.textSmall
                                    font.family: "JetBrainsMono Nerd Font"
                                    Layout.preferredWidth: 210 }
                                Label { text: modelData.action + (modelData.disabled ? " · " + I18n.tr("desativado pela Sirius") : ""); font.pixelSize: Design.textSmall
                                    color: Design.muted; elide: Text.ElideRight
                                    Layout.fillWidth: true } } }
                        Label { visible: root.filteredHyprBinds.length === 0
                            text: I18n.tr("Nenhum atalho encontrado.")
                            font.pixelSize: Design.textCaption; color: Design.muted }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("INTERNOS DA SIRIUS — FIXOS"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Repeater { model: root.filteredInternalBinds
                            RowLayout { required property var modelData
                                Layout.fillWidth: true; spacing: Design.space12
                                Label { text: modelData.combo; font.pixelSize: Design.textSmall
                                    font.family: "JetBrainsMono Nerd Font"
                                    Layout.preferredWidth: 210 }
                                Label { text: modelData.action; font.pixelSize: Design.textSmall
                                    color: Design.muted; elide: Text.ElideRight
                                    Layout.fillWidth: true } } }
                        Label { visible: root.filteredInternalBinds.length === 0
                            text: I18n.tr("Nenhum atalho encontrado.")
                            font.pixelSize: Design.textCaption; color: Design.muted }
                    }
                }


                Section { sid: "sistema"; title: I18n.tr("Geral")
                    SiriusCard {
                        SiriusLogo { markSize: 44; text: "Sirius Shell"; fontSize: Design.textHeading }
                        Label { text: I18n.tr("Shell de Hyprland com analisador de áudio profissional. Measured, not decorated.")
                            font.pixelSize: Design.textCaption; color: Design.muted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        Label { text: I18n.tr("Autor: LooksToSirius · Licença GPL-3.0")
                            font.pixelSize: Design.textCaption; color: Design.muted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Atualizações"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Label { text: I18n.tr("A Sirius nunca atualiza sozinha. Suas configurações são preservadas.")
                            font.pixelSize: Design.textCaption; color: Design.muted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        Label { text: root.updateMsg; visible: text !== ""
                            font.pixelSize: Design.textSmall; color: Theme.primary
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        SiriusSwitchRow { title: I18n.tr("Verificar atualizações")
                            on: false
                            onTapped: { if (!root.updateBusy) {
                                root.updateBusy = true; updateCheckProc.running = true } } }
                        SiriusSwitchRow { title: root.updateBusy
                                ? I18n.tr("Atualizando…") : I18n.tr("Atualizar agora")
                            sub: root.updateData.available
                                ? I18n.tr("Versão nova disponível: ") + root.updateData.latest : ""
                            visible: root.updateData.available === true
                            on: false
                            onTapped: { if (!root.updateBusy) {
                                root.updateBusy = true; updateApplyProc.running = true } } }
                    }
                    SiriusCard {
                        RowLayout { Layout.fillWidth: true; spacing: Design.space14
                            Rectangle { width: 56; height: 56; radius: Design.radiusLg; color: Design.surface2
                                Label { anchors.centerIn: parent; text: "\uf1ab"
                                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: Design.textHeading
                                    color: Theme.primary } }
                            ColumnLayout { Layout.fillWidth: true; spacing: Design.space2
                                Label { font.pixelSize: Design.textTitleLg; font.weight: Design.weightStrong
                                    text: (I18n.languages.find(l => l.id === Config.language) || {}).name || Config.language }
                                Label { text: I18n.tr("Idioma de toda a interface.")
                                    font.pixelSize: Design.textSmall; color: Design.muted } } }
                        SiriusChoiceRow { title: I18n.tr("Idioma da interface"); current: Config.language
                            model: I18n.languages
                            onSelected: id => Config.set("language", id) }
                    }
                    SiriusCard {
                        SiriusSwitchRow { title: I18n.tr("Não perturbe"); on: Config.dnd
                            onTapped: Config.set("dnd", !Config.dnd) }
                        SiriusSwitchRow { title: I18n.tr("Cafeína"); sub: I18n.tr("Segura idle e suspensão enquanto ativa.")
                            on: Caffeine.active; onTapped: Caffeine.toggle() }
                        SiriusSwitchRow { title: I18n.tr("Servidor de notificações da Sirius")
                            sub: I18n.tr("A Sirius recebe as notificações do sistema.")
                            on: Config.notificationsEnabled
                            onTapped: Config.set("notificationsEnabled", !Config.notificationsEnabled) }
                        SiriusChoiceRow { title: I18n.tr("Posição das notificações"); current: Config.notifPosition
                            model: [{id:"top-right",name:I18n.tr("Superior direita")},
                                    {id:"top-left",name:I18n.tr("Superior esquerda")},
                                    {id:"bottom-right",name:I18n.tr("Inferior direita")},
                                    {id:"bottom-left",name:I18n.tr("Inferior esquerda")}]
                            onSelected: id => Config.set("notifPosition", id) }
                        SiriusSliderRow { title: I18n.tr("Tempo na tela"); min: 0; max: 15; step: 1; unit: " s"
                            value: Config.notifTimeout
                            onChanged: v => Config.set("notifTimeout", Math.round(v)) }
                        Label { text: I18n.tr("0 = fica até clicar. Vale pros toasts; o histórico fica na aba Notificações.")
                            font.pixelSize: Design.textCaption; color: Design.muted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    SiriusCard {
                        SiriusSwitchRow { title: I18n.tr("Boas-vindas")
                            sub: I18n.tr("Refazer a configuração inicial: idioma, tema e wallpaper, barra e analisador, área de trabalho e sons, terminal, teclado.")
                            on: false
                            onTapped: root.welcomeRequested() }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Atalhos"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        Label { text: I18n.tr("Editáveis em Configurações → Atalhos.")
                            font.pixelSize: Design.textCaption; color: Design.muted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    SiriusCard {
                        Label { text: I18n.tr("Suas configurações"); font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                        SiriusSwitchRow { title: I18n.tr("Exportar backup")
                            sub: I18n.tr("Copia o settings.json pra ~/Documentos com a data no nome.")
                            on: false
                            onTapped: Quickshell.execDetached(["sh", "-c",
                                "mkdir -p ~/Documentos && cp " + Quickshell.shellDir
                                + "/config/settings.json ~/Documentos/sirius-settings-$(date +%Y%m%d-%H%M).json"]) }
                        SiriusSwitchRow { title: I18n.tr("Importar backup")
                            sub: I18n.tr("Escolhe um settings.json exportado e aplica na hora.")
                            on: false
                            onTapped: importPicker.running = true }
                        Label { text: root.importMsg; visible: text !== ""
                            font.pixelSize: Design.textSmall; color: Theme.primary
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        SiriusSwitchRow { title: I18n.tr("Abrir pasta da Sirius")
                            sub: Quickshell.shellDir
                            on: false
                            onTapped: Quickshell.execDetached(
                                ["xdg-open", Quickshell.shellDir]) }
                        SiriusSwitchRow { title: root.resetConfirm
                                ? I18n.tr("Toque de novo pra confirmar o reset")
                                : I18n.tr("Restaurar padrões")
                            sub: I18n.tr("Apaga o settings.json e o backup e recarrega a Sirius nos padrões. Não dá pra desfazer.")
                            on: false
                            onTapped: {
                                if (root.resetConfirm) Config.resetToDefaults()
                                else { root.resetConfirm = true
                                    resetConfirmTimer.restart() } } }
                    }
                    SiriusCard {
                        SiriusSwitchRow { title: I18n.tr("Restaurar padrões visuais")
                            sub: I18n.tr("Tema wallpaper, barra no topo, painéis e fonte padrão.")
                            on: false
                            onTapped: {
                                Config.set("themeSource", "wallpaper"); Config.set("barPosition", "top")
                                Config.set("barStyle", "capsulas"); Config.set("barStyleSettings", {})
                                Config.set("animationStyle", "suave")
                                Config.set("analyzerModulesLeft", ["tp"])
                                Config.set("analyzerModulesRight", ["lufs"])
                                Config.set("barThickness", 46); Config.set("barMargin", 8)
                                Config.set("barSideMargin", 10); Config.set("barSpacing", 8)
                                Config.set("capsuleRadius", 17); Config.set("capsuleOpacity", 1)
                                Config.set("panelOpacity", 0.72); Config.set("panelRadius", 24)
                                Config.set("panelBlur", true); Config.set("surfaceTone", "cinza")
                                Config.set("panelGlass", false); Config.set("panelMaterial", "")
                                Config.set("panelBlurScope", "ambos"); Config.set("fontFamily", "Geist")
                                Config.set("fontScale", 1); Config.set("analyzerColorMode", "minimeters")
                                Config.set("analyzerWidth", 380); Config.set("analyzerMeters", true)
                                Config.set("analyzerFps", 60); Config.set("analyzerBands", 96)
                                Config.set("analyzerSmoothing", 55); Config.set("analyzerGain", 100)
                                Config.set("analyzerAgc", true); Config.set("analyzerPeakHold", true)
                                Config.set("analyzerScale", "db42"); Config.set("analyzerBackground", "automatico")
                                Config.set("analyzerBgOpacity", 100); Config.set("analyzerLowFreq", 20)
                                Config.set("analyzerHighFreq", 20000); Config.set("analyzerStyle", "espectro")
                                Config.set("widgetVisibility", {})
                                Config.resetBarLayout()
                            } }
                    }
                }
                Item { Layout.preferredHeight: 8 }
            }
        }
    SiriusScrollBar { anchors.right: parent.right; anchors.top: parent.top
        anchors.bottom: parent.bottom; target: settingsFlick }
}
