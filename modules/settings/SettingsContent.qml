import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"
import "../../services"
import "../moon"

// Configuracoes trabalhadas estilo Noctalia: secoes com busca, tudo
// persistido em settings.json via Config.set e aplicado na hora.
Item {
    id: root
    property bool open: false
    signal closeRequested()
    signal welcomeRequested()
    function refreshInfo() { listProc.running = true; infoProc.running = true; keybindProc.running = true; refreshCatalogs(); termProc.running = true; captureStatusProc.running = true }
    property var captureTools: ({})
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
    property string section: "tema"
    property string query: ""
    function toggle() { open = !open; if (open) { listProc.running = true; infoProc.running = true } }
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
            audio: I18n.tr("Áudio"), clipboard: "Clipboard",
            battery: I18n.tr("Bateria"), notifications: I18n.tr("Notificações"),
            moon: "Moon", clock: I18n.tr("Relógio"),
            caffeine: I18n.tr("Cafeína"), bluetooth: "Bluetooth", recording: I18n.tr("Gravação de tela"), session: I18n.tr("Sessão") }
        return names[id] || id }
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
        {id:"jp:",name:I18n.tr("Japonês")},
        {id:"cn:",name:I18n.tr("Chinês")},
        {id:"pt:",name:I18n.tr("Português (Portugal)")} ]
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
            } else root.catalogMsg = I18n.tr("Falhou: ") + (r.error || "?")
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
                : (r.error || "")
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
            } else root.termMsg = I18n.tr("Falhou: ") + (r.error || "?")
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
    Component.onCompleted: { listProc.running = true; refreshCatalogs(); termProc.running = true }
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
    readonly property var sections: [
        { id: "tema", glyph: "\uf042", title: I18n.tr("Tema"), keys: "tema wallpaper matugen cores preset cor primaria fundo superficie texto acento claro escuro esquema borda janela border gradiente" },
        { id: "barra", glyph: "\uf0c9", title: I18n.tr("Barra"), keys: "barra posicao espessura margem espacamento capsula raio opacidade logo distro cor tema aleatoria widgets ordem visivel relogio clock hora data segundos formato" },
        { id: "dock", glyph: "\uf2d0", title: I18n.tr("Dock"), keys: "dock mac macos windows gnome ubuntu kde plank lateral pilula transparente rotulos estilo tamanho magnificacao espacamento opacidade blur raio posicao autohide intellihide indicadores labels fixados icones" },
        { id: "desktop", glyph: "\uf00a", title: I18n.tr("Desktop"), keys: "desktop widgets grade encaixe estilo vidro solido minimalista contorno colorido organizar pentad" },
        { id: "paineis", glyph: "\uf24d", title: I18n.tr("Painéis"), keys: "painel menu opacidade blur raio transparencia" },
        { id: "fonte", glyph: "\uf031", title: I18n.tr("Fonte"), keys: "fonte familia tamanho escala tipografia baixar catalogo google nerd instalar previa" },
        { id: "idioma", glyph: "\uf1ab", title: I18n.tr("Idioma"), keys: "idioma linguagem language portugues ingles espanhol frances alemao japones mandarim" },
        { id: "teclado", glyph: "\uf11c", title: I18n.tr("Teclado"), keys: "teclado keyboard layout abnt2 qwerty azerty repeticao repeat delay numlock caps lock compose hyprland" },
        { id: "analisador", glyph: "\uf012", title: I18n.tr("Analisador"), keys: "analisador espectro cores largura medidores lufs true peak fps bandas suavizacao ganho escala fundo modulos agc" },
        { id: "animacoes", glyph: "\uf021", title: I18n.tr("Animações"), keys: "animacao estilo movimento suave rapida elastica" },
        { id: "transparencia", glyph: "\uf042", title: I18n.tr("Transparência"), keys: "transparencia blur opacidade apps janela sombra" },
        { id: "terminal", glyph: "\uf120", title: I18n.tr("Terminal"), keys: "terminal kitty shell zsh bash fish nushell fonte nerd cursor padding plugins starship prompt tema catppuccin tokyo gruvbox nord dracula baixar ligaduras abas scrollback fzf autosuggestions" },
        { id: "aplicativos", glyph: "\uf009", title: I18n.tr("Aplicativos"), keys: "aplicativos temas gtk icones cursor baixar catalogo tela colloid fluent firefox spicetify spotify padrao navegador arquivos editor player imagem" },
        { id: "programacao", glyph: "\uf121", title: I18n.tr("Programação"), keys: "programacao editor neovim nvim git fonte mono codigo" },
        { id: "musica", glyph: "\uf001", title: I18n.tr("Produção Musical"), keys: "musica daw waveform ardour pipewire sample rate buffer quantum plugin audio" },
        { id: "otimizacoes", glyph: "\uf0e7", title: I18n.tr("Otimizações"), keys: "otimizacao performance blur animacoes tearing vfr energia zram memoria cpu" },
        { id: "tela", glyph: "\uf108", title: I18n.tr("Tela"), keys: "tela monitor resolucao escala taxa hz rotacao luz noturna hyprsunset" },
        { id: "captura", glyph: "\uf030", title: I18n.tr("Captura"), keys: "captura print screenshot tela cheia regiao janela anotar satty gravar gravacao wf-recorder grim pasta formato copiar flash som" },
        { id: "atalhos", glyph: "\uf11c", title: I18n.tr("Atalhos"), keys: "atalhos keybinds teclado launcher overview menu notificacoes configuracoes lock cafeina dock analisador captura print hyprland conflito" },
        { id: "moon", glyph: "\uf186", title: "Moon", keys: "moon muse assistente chat conversa api modelo chave ponte comando ia inteligencia configurar" },
        { id: "sistema", glyph: "\uf013", title: I18n.tr("Sistema"), keys: "notificacoes nao perturbe cafeina servidor restaurar padroes backup importar exportar posicao tempo toast boas-vindas welcome onboarding configuracao inicial" }
    ]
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
        {id:"launcher",title:"Launcher",sub:I18n.tr("Abre o launcher de apps")},
        {id:"overview",title:"Overview",sub:I18n.tr("Janelas e workspaces")},
        {id:"panel",title:I18n.tr("Menu central"),sub:I18n.tr("Painel único da Sirius")},
        {id:"notifications",title:I18n.tr("Notificações"),sub:I18n.tr("Central de notificações")},
        {id:"settings",title:I18n.tr("Configurações"),sub:I18n.tr("Configurações da Sirius")},
        {id:"lock",title:I18n.tr("Bloquear"),sub:I18n.tr("Lockscreen da Sirius")},
        {id:"caffeine",title:I18n.tr("Cafeína"),sub:I18n.tr("Segura idle e suspensão")},
        {id:"dock",title:"Dock",sub:I18n.tr("Mostrar ou ocultar a dock")},
        {id:"analyzer",title:I18n.tr("Analisador"),sub:I18n.tr("Mostrar ou ocultar o analisador")},
        {id:"tasks",title:I18n.tr("Gerenciador de tarefas"),sub:I18n.tr("Processos estilo Windows")},
        {id:"captureFull",title:I18n.tr("Captura: tela cheia"),sub:I18n.tr("Salva e copia a tela inteira")},
        {id:"captureRegion",title:I18n.tr("Captura: região"),sub:I18n.tr("Arraste para selecionar")},
        {id:"captureWindow",title:I18n.tr("Captura: janela ativa"),sub:I18n.tr("Só a janela focada")},
        {id:"captureAnnotate",title:I18n.tr("Captura: anotar"),sub:I18n.tr("Captura e abre no satty")},
        {id:"captureRecord",title:I18n.tr("Gravação de tela"),sub:I18n.tr("Inicia ou para a gravação")}]
    Process { id: keybindProc
        command: ["python3", Quickshell.shellDir + "/scripts/keybinds.py", "status"]
        stdout: StdioCollector { onStreamFinished: {
            try { root.keybindStatus = JSON.parse(text) } catch(e) {} } } }
    Timer { id: keybindRefresh; interval: 900; onTriggered: keybindProc.running = true }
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
        Layout.fillWidth: true; spacing: 14
        visible: root.sectionVisible(root.sections.find(s => s.id === sid) || { title: title, keys: "" })
        readonly property string desc: ({
            tema: I18n.tr("Cores vindas do wallpaper, de um preset ou das suas próprias cores."),
            barra: I18n.tr("Cápsulas do topo: tamanho, logo da distro e widgets."),
            dock: I18n.tr("Estilo e comportamento da dock; cada estilo guarda as próprias opções."),
            desktop: I18n.tr("Widgets no desktop, em grade, estilo Pentad."),
            paineis: I18n.tr("Superfícies translúcidas dos menus."),
            fonte: I18n.tr("Fontes instaladas e catálogo pra baixar, com prévia de verdade."),
            idioma: I18n.tr("Idioma de toda a interface."),
            teclado: I18n.tr("Layout, repetição e teclas especiais do Hyprland."),
            analisador: I18n.tr("Espectro e medidores do centro da barra."),
            animacoes: I18n.tr("Ritmo e física dos movimentos da shell."),
            transparencia: I18n.tr("Opacidade e blur das janelas, no geral e por app."),
            terminal: I18n.tr("Kitty, shell, temas, fontes, prompt e plugins — com catálogo pra baixar."),
            aplicativos: I18n.tr("Temas GTK, ícones e cursor — instalados e catálogo pra baixar."),
            programacao: I18n.tr("Editor, fonte mono e Neovim."),
            musica: I18n.tr("DAW, PipeWire e plugins."),
            otimizacoes: I18n.tr("Performance versus qualidade visual."),
            tela: I18n.tr("Resolução, escala e luz noturna do monitor."),
            captura: I18n.tr("Print, região, janela, anotação e gravação — sem slurp."),
            atalhos: I18n.tr("Atalhos da Sirius e do Hyprland."),
            moon: I18n.tr("Moon (Muse) pela ponte, ou outra IA por API/comando."),
            sistema: I18n.tr("Notificações, cafeína e restauração.")
        })[sid] || ""
        ColumnLayout { spacing: 2
            Label { text: parent.parent.desc; visible: text !== ""
                font.pixelSize: 12; color: Theme.textVariant
                wrapMode: Text.WordWrap; Layout.fillWidth: true } }
    }
    component Card: Rectangle {
        default property alias items: cardCol.data
        Layout.fillWidth: true; radius: Design.radiusLg; color: Design.surface1
        border.width: 1; border.color: Design.hairline
        implicitHeight: cardCol.implicitHeight + 32
        ColumnLayout { id: cardCol; anchors.fill: parent; anchors.margins: 16; spacing: 14 }
    }
    component ToggleRow: Item {
        id: trow
        property string title: ""; property string sub: ""; property bool on: false
        signal tapped()
        Layout.fillWidth: true
        implicitHeight: Math.max(52, trowLayout.implicitHeight)
        scale: trowMa.pressed ? Motion.rowPressScale : 1
        Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
        RowLayout { id: trowLayout; anchors.fill: parent; spacing: 12
            ColumnLayout { Layout.fillWidth: true; spacing: 1
                Label { text: trow.title; font.pixelSize: 13; font.weight: Font.Medium; Layout.fillWidth: true }
                Label { text: trow.sub; visible: text !== ""; font.pixelSize: 11
                    color: Theme.textVariant; Layout.fillWidth: true; wrapMode: Text.WordWrap } }
            Rectangle { width: 46; height: 26; radius: 13
                Layout.alignment: Qt.AlignVCenter
                color: trow.on ? Theme.primary : Design.veil(0.14)
                Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                Rectangle { width: 20; height: 20; radius: 10
                    color: trow.on ? Theme.onPrimaryColor : Theme.textColor
                    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                    anchors.verticalCenter: parent.verticalCenter
                    x: 3
                    transform: Translate { x: trow.on ? 20 : 0
                        Behavior on x { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } } } } } }
        // Linha toda clicavel, nao so o switch
        MouseArea { id: trowMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
            onClicked: trow.tapped() }
    }
    component SliderRow: ColumnLayout {
        id: sliderRow
        property string title: ""; property real value: 0
        property real min: 0; property real max: 1; property real step: 0.01
        property string unit: ""; property int decimals: 0
        signal changed(real v)
        Layout.fillWidth: true; spacing: 6
        RowLayout { Layout.fillWidth: true
            Label { text: parent.parent.title; font.pixelSize: 13; Layout.fillWidth: true }
            Label { text: parent.parent.value.toFixed(parent.parent.decimals) + parent.parent.unit
                font.pixelSize: 12; color: Theme.textVariant } }
        // Trilho fino + preenchimento + puxador (thumb) visivel: sem ele
        // o slider parecia barra de progresso (critica do Claude).
        Item { id: track; Layout.fillWidth: true; height: 24
            readonly property real frac: Math.max(0, Math.min(1,
                (sliderRow.value - sliderRow.min)
                / Math.max(0.0001, sliderRow.max - sliderRow.min)))
            Rectangle { anchors.verticalCenter: parent.verticalCenter
                x: 9; width: parent.width - 18; height: 6; radius: 3
                color: Design.veil(sliderMa.containsMouse || sliderMa.pressed ? 0.16 : 0.10)
                Behavior on color { ColorAnimation { duration: Motion.fast
                    easing.type: Motion.easeOut } }
                Rectangle { height: parent.height; radius: 3; color: Theme.primary
                    width: Math.max(height, parent.width * track.frac)
                    Behavior on width { NumberAnimation {
                        duration: sliderMa.pressed ? 0 : Motion.hover
                        easing.type: Motion.easeSettle } } } }
            Rectangle { id: thumb; width: 18; height: 18; radius: 9
                anchors.verticalCenter: parent.verticalCenter
                x: track.frac * (parent.width - 18)
                color: Design.ink
                border.width: 1; border.color: Design.hairline
                scale: sliderMa.pressed ? 1.25
                    : sliderMa.containsMouse ? 1.12 : 1
                Behavior on scale { NumberAnimation { duration: Motion.hover
                    easing.type: Motion.easeSettle } }
                Behavior on x { NumberAnimation {
                    duration: sliderMa.pressed ? 0 : Motion.hover
                    easing.type: Motion.easeSettle } }
                Rectangle { anchors.centerIn: parent
                    width: 6; height: 6; radius: 3; color: Theme.primary } }
            MouseArea { id: sliderMa; anchors.fill: parent; hoverEnabled: true
                cursorShape: Qt.PointingHandCursor; preventStealing: true
                function apply(mx) {
                    const p = sliderRow
                    const usable = Math.max(1, width - 18)
                    let v = p.min + Math.max(0, Math.min(1, (mx - 9) / usable))
                        * (p.max - p.min)
                    v = Math.round(v / p.step) * p.step
                    p.changed(Math.max(p.min, Math.min(p.max, v)))
                }
                onPressed: mouse => apply(mouse.x)
                onPositionChanged: mouse => { if (pressed) apply(mouse.x) } } }
    }
    component ChoiceRow: ColumnLayout {
        property string title: ""; property var model: []; property string current: ""
        signal selected(string id)
        Layout.fillWidth: true; spacing: 10
        Label { text: parent.title; font.pixelSize: 13; font.weight: Font.Medium }
        Flow { Layout.fillWidth: true; spacing: 8
            Repeater { model: parent.parent.model
                Rectangle { required property var modelData
                    readonly property bool selected: parent.parent.current === modelData.id
                    width: chipLabel.implicitWidth + 28; height: 36; radius: 18
                    color: selected ? Theme.primary
                        : chipHover.hovered ? Design.veil(0.12) : Design.veil(0.06)
                    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                    scale: chipMa.pressed ? Motion.pressScale : chipHover.hovered ? Motion.hoverScale : 1
                    Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                    HoverHandler { id: chipHover }
                    Label { id: chipLabel; anchors.centerIn: parent; text: modelData.name; font.pixelSize: 12
                        font.weight: parent.selected ? Font.Bold : Font.Normal
                        color: parent.selected ? Theme.onPrimaryColor : Design.ink }
                    MouseArea { id: chipMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; preventStealing: true
                        onClicked: parent.parent.parent.selected(modelData.id) } } } }
    }
    component ColorRow: RowLayout {
        id: crow
        property string title: ""; property string value: "#ffffff"
        property bool ready: false
        signal changed(string v)
        Layout.fillWidth: true; spacing: 10
        Component.onCompleted: { hexInput.text = value; ready = true }
        // Hex acompanha swatch/valor externo (digitar quebrava o binding)
        onValueChanged: if (ready && !hexInput.activeFocus) hexInput.text = value
        Rectangle { width: 34; height: 34; radius: 10; color: crow.value
            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } } }
        Label { text: crow.title; font.pixelSize: 13; Layout.fillWidth: true }
        Row { spacing: 5
            Repeater { model: ["#ffb4a3","#7ee7e0","#fabd2f","#cba6f7","#7aa2f7","#88c0d0","#ebbcba","#a3be8c","#f7768e","#e6e0e9","#211a1e","#100d10"]
                Rectangle { required property string modelData
                    width: 18; height: 18; radius: 9; color: modelData
                    scale: swatchMa.pressed ? Motion.pressScale
                        : swatchMa.containsMouse ? Motion.hoverScale : 1
                    Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                    MouseArea { id: swatchMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                        preventStealing: true
                        onClicked: crow.changed(modelData) } } } }
        Rectangle { width: 92; height: 32; radius: 10; color: Design.inset
            TextInput { id: hexInput; anchors.fill: parent; anchors.leftMargin: 10
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.textColor
                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12
                onActiveFocusChanged: if (activeFocus) selectAll()
                onEditingFinished: {
                    if (/^#[0-9a-fA-F]{6}$/.test(text)) crow.changed(text.toLowerCase())
                    else text = crow.value }
                onAccepted: focus = false } }
    }


    component SiriusSearch: Rectangle {
        property string placeholder: ""
        signal edited(string t)
        Layout.fillWidth: true; height: 40; radius: Design.radiusMd
        color: Design.inset; border.width: 1; border.color: Design.hairline
        RowLayout { anchors.fill: parent; anchors.leftMargin: 12
            anchors.rightMargin: 12; spacing: 8
            Label { text: "\uf002"; font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 13; color: Theme.textVariant }
            TextInput { id: searchInput; Layout.fillWidth: true
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.textColor; font.family: Config.fontFamily
                font.pixelSize: 13
                onTextChanged: parent.parent.edited(text.trim())
                Label { anchors.verticalCenter: parent.verticalCenter
                    visible: opacity > 0.01; opacity: searchInput.text === "" ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                    text: parent.parent.parent.placeholder
                    color: Theme.textVariant; font.pixelSize: 13 } } }
    }
    component SiriusButton: Rectangle {
        property string text: ""; property bool primary: false
        property bool enabledBtn: true
        signal tapped()
        width: btnLabel.implicitWidth + 26; height: 34; radius: 17
        opacity: enabledBtn ? 1 : 0.45
        Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
        color: primary ? Qt.rgba(Theme.primary.r, Theme.primary.g,
                    Theme.primary.b, 0.34)
            : btnMa.containsMouse && enabledBtn ? Design.veil(0.12) : Design.veil(0.07)
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        scale: btnMa.pressed && enabledBtn ? Motion.pressScale
            : btnMa.containsMouse && enabledBtn ? Motion.cardHoverScale : 1
        Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
        Label { id: btnLabel; anchors.centerIn: parent
            text: parent.text; font.pixelSize: 12; font.weight: Font.Medium }
        MouseArea { id: btnMa; anchors.fill: parent; hoverEnabled: true
            cursorShape: Qt.PointingHandCursor; preventStealing: true
            onClicked: if (parent.enabledBtn) parent.tapped() }
    }

    Flickable { anchors.fill: parent; anchors.rightMargin: 10
            clip: true; contentWidth: width; contentHeight: content.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            ColumnLayout { id: content; width: parent.width; spacing: 18

                Section { sid: "tema"; title: I18n.tr("Tema")
                    Card {
                        ChoiceRow { title: I18n.tr("Fonte do tema"); current: Config.themeSource
                            model: [{id:"wallpaper",name:"Wallpaper"},{id:"preset",name:I18n.tr("Pré-programado")},{id:"custom",name:I18n.tr("Meu tema")}]
                            onSelected: id => Config.set("themeSource", id) }
                        ChoiceRow { title: I18n.tr("Esquema matugen"); current: Config.scheme
                            visible: Config.themeSource === "wallpaper"
                            model: [{id:"scheme-tonal-spot",name:I18n.tr("Tonal Spot")},{id:"scheme-vibrant",name:I18n.tr("Vibrant")},
                                    {id:"scheme-expressive",name:I18n.tr("Expressive")},{id:"scheme-fidelity",name:I18n.tr("Fidelity")}]
                            onSelected: id => { Config.set("scheme", id)
                                if (Wallpaper.current) Wallpaper.set(Wallpaper.current) } }
                        ChoiceRow { title: I18n.tr("Aparência"); current: Config.mode
                            model: [{id:"dark",name:I18n.tr("Escuro")},{id:"light",name:I18n.tr("Claro")}]
                            onSelected: id => { Config.set("mode", id)
                                if (Config.themeSource === "wallpaper" && Wallpaper.current)
                                    Wallpaper.set(Wallpaper.current) } }
                    }
                    Card { // borda das janelas segue o tema da shell
                        Label { text: I18n.tr("Borda das janelas"); font.pixelSize: 13; font.weight: Font.Medium }
                        ChoiceRow { title: I18n.tr("Modo da borda"); current: Config.sysBorderMode
                            model: [{id:"tema",name:I18n.tr("Do tema")},{id:"fixa",name:I18n.tr("Cor fixa")},
                                    {id:"sem",name:I18n.tr("Sem borda")},{id:"sistema",name:I18n.tr("Do sistema")}]
                            onSelected: id => Config.sysSet("sysBorderMode", id, ["apply-hypr"]) }
                        Label { text: I18n.tr("Do tema: gradiente da cor primária ao acento, muda junto com wallpaper, preset e claro/escuro. Do sistema: a Sirius não mexe e vale o seu hyprland.lua.")
                            font.pixelSize: 11; color: Theme.textVariant
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        SliderRow { title: I18n.tr("Espessura da borda"); min: 0; max: 4; step: 1; unit: " px"
                            visible: Config.sysBorderMode === "tema" || Config.sysBorderMode === "fixa"
                            value: Config.sysBorderSize
                            onChanged: v => Config.sysSet("sysBorderSize", Math.round(v), ["apply-hypr"]) }
                        ToggleRow { title: I18n.tr("Gradiente na borda ativa")
                            sub: I18n.tr("Primária ao acento a 45°. Desligado: primária sólida.")
                            visible: Config.sysBorderMode === "tema"
                            on: Config.sysBorderGradient
                            onTapped: Config.sysSet("sysBorderGradient", !Config.sysBorderGradient, ["apply-hypr"]) }
                        ColorRow { title: I18n.tr("Cor da borda"); value: Config.sysBorderColor
                            visible: Config.sysBorderMode === "fixa"
                            onChanged: v => Config.sysSet("sysBorderColor", v, ["apply-hypr"]) }
                    }
                    Card { // wallpaper independe da fonte do tema
                        RowLayout { Layout.fillWidth: true
                            Label { text: "Wallpaper"; font.pixelSize: 13; font.weight: Font.Medium; Layout.fillWidth: true }
                            Label { text: root.wallpapers.length + " " + I18n.tr("wallpapers encontrados")
                                font.pixelSize: 11; color: Theme.textVariant }
                            SiriusButton { text: I18n.tr("Aleatório")
                                enabledBtn: root.wallpapers.length > 0
                                onTapped: { const w = root.wallpapers[
                                        Math.floor(Math.random() * root.wallpapers.length)]
                                    Config.set("wallpaper", w); Wallpaper.set(w) } }
                            SiriusButton { text: I18n.tr("Abrir pasta")
                                onTapped: Quickshell.execDetached(
                                    ["xdg-open", Config.wallpaperDir]) } }
                        Label { text: I18n.tr("Pasta de wallpapers") + " · " + I18n.tr("Subpastas incluídas")
                            font.pixelSize: 11; color: Theme.textVariant }
                        RowLayout { Layout.fillWidth: true; spacing: 8
                            Rectangle { Layout.fillWidth: true; height: 34; radius: 10; color: Design.inset
                                TextInput { id: wallpaperDirInput; anchors.fill: parent
                                    anchors.leftMargin: 10; anchors.rightMargin: 10
                                    verticalAlignment: TextInput.AlignVCenter; clip: true
                                    color: Theme.textColor; font.pixelSize: 12
                                    text: Config.wallpaperDir
                                    onActiveFocusChanged: if (activeFocus) selectAll()
                                    onAccepted: { root.setWallpaperDir(text); focus = false } } }
                            Rectangle { width: applyDirLabel.implicitWidth + 24; height: 34; radius: 17
                                color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.32)
                                Label { id: applyDirLabel; anchors.centerIn: parent
                                    text: I18n.tr("Aplicar"); font.pixelSize: 12 }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; preventStealing: true
                                    onClicked: root.setWallpaperDir(wallpaperDirInput.text) } }
                            Rectangle { width: pickDirLabel.implicitWidth + 24; height: 34; radius: 17
                                color: Design.veil(0.06)
                                Label { id: pickDirLabel; anchors.centerIn: parent
                                    text: I18n.tr("Escolher pasta"); font.pixelSize: 12 }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; preventStealing: true
                                    onClicked: dirPicker.running = true } } }
                        Flow { Layout.fillWidth: true; spacing: 8
                            visible: (Config.wallpaperRecentDirs || []).length > 1
                            Label { text: I18n.tr("Recentes"); font.pixelSize: 11; color: Theme.textVariant
                                height: 28; verticalAlignment: Text.AlignVCenter }
                            Repeater { model: Config.wallpaperRecentDirs
                                Rectangle { required property string modelData
                                    width: recentLabel.implicitWidth + 20; height: 28; radius: 14
                                    color: Config.wallpaperDir === modelData
                                        ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.32)
                                        : Design.veil(0.06)
                                    Label { id: recentLabel; anchors.centerIn: parent; font.pixelSize: 11
                                        text: modelData.replace(Quickshell.env("HOME"), "~") }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; preventStealing: true
                                        onClicked: root.setWallpaperDir(modelData) } } } }
                        Label { visible: root.wallpapers.length === 0
                            text: I18n.tr("Nenhum wallpaper nesta pasta")
                            font.pixelSize: 12; color: Theme.textVariant }
                        GridLayout { columns: 4; columnSpacing: 8; rowSpacing: 8; Layout.fillWidth: true
                            Repeater { model: root.wallpapers
                                Rectangle { required property string modelData
                                    readonly property bool selected: Wallpaper.current === modelData
                                    Layout.fillWidth: true; Layout.preferredHeight: 62
                                    radius: 10; clip: true; color: Design.inset
                                    scale: wpMa.pressed ? Motion.pressScale
                                        : wpMa.containsMouse ? Motion.hoverScale : 1
                                    Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                                    Image { anchors.fill: parent
                                        fillMode: Image.PreserveAspectCrop; asynchronous: true
                                        sourceSize.width: 360
                                        source: "file://" + parent.modelData }
                                    Rectangle { anchors.fill: parent; color: "transparent"; radius: 10
                                        border.width: parent.selected ? 2 : 0
                                        border.color: Design.ink }
                                    Rectangle { visible: parent.selected
                                        anchors.top: parent.top; anchors.right: parent.right
                                        anchors.margins: 5; width: 20; height: 20; radius: 10
                                        color: Theme.primary
                                        Label { anchors.centerIn: parent; text: "\u2713"
                                            font.pixelSize: 11; font.bold: true
                                            color: Theme.onPrimaryColor } }
                                    Rectangle { visible: subLabel.text !== ""
                                        anchors.left: parent.left; anchors.bottom: parent.bottom
                                        anchors.margins: 4; radius: 6; color: Qt.rgba(0,0,0,0.55)
                                        width: subLabel.implicitWidth + 10; height: 16
                                        Label { id: subLabel; anchors.centerIn: parent; font.pixelSize: 9
                                            text: { const rel = modelData.slice(Config.wallpaperDir.length + 1)
                                                const i = rel.lastIndexOf("/")
                                                return i > 0 ? rel.slice(0, i) : "" } } }
                                    MouseArea { id: wpMa; anchors.fill: parent; hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor; preventStealing: true
                                        onClicked: { Config.set("wallpaper", parent.modelData); Wallpaper.set(parent.modelData) } } } } }
                    }
                    Card { visible: Config.themeSource === "preset"
                        Label { text: I18n.tr("Temas pré-programados"); font.pixelSize: 13; font.weight: Font.Medium }
                        Repeater { model: Theme.presets
                            Rectangle { required property var modelData
                                Layout.fillWidth: true; height: 58; radius: 14
                                color: Config.themePreset === modelData.id
                                    ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22)
                                    : Design.veil(0.05)
                                RowLayout { anchors.fill: parent; anchors.margins: 12; spacing: 12
                                    Row { spacing: 4
                                        Repeater { model: [modelData.background, modelData.surface, modelData.primary, modelData.tertiary, modelData.text]
                                            Rectangle { required property string modelData
                                                width: 20; height: 20; radius: 10; color: modelData } } }
                                    ColumnLayout { Layout.fillWidth: true; spacing: 1
                                        Label { text: modelData.name; font.pixelSize: 13; font.weight: Font.Medium }
                                        Label { text: modelData.desc; font.pixelSize: 11; color: Theme.textVariant } } }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; preventStealing: true
                                    onClicked: Config.set("themePreset", modelData.id) } } }
                    }
                    Card { visible: Config.themeSource === "custom"
                        Label { text: I18n.tr("Minhas cores"); font.pixelSize: 13; font.weight: Font.Medium }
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
                    Card {
                        ChoiceRow { title: I18n.tr("Estilo da barra"); current: Config.barStyle
                            model: Config.barStyles
                            onSelected: id => Config.setBarStyle(id) }
                        Label { text: I18n.tr("Cada estilo guarda as próprias opções abaixo.")
                            font.pixelSize: 11; color: Theme.textVariant }
                        ChoiceRow { title: I18n.tr("Posição"); current: Config.barPosition
                            model: [{id:"top",name:I18n.tr("Topo")},{id:"bottom",name:I18n.tr("Base")}]
                            onSelected: id => Config.set("barPosition", id) }
                        SliderRow { title: I18n.tr("Espessura"); min: 34; max: 64; step: 1; unit: " px"
                            value: Config.barOpt("thickness"); onChanged: v => Config.setBarOpt("thickness", Math.round(v)) }
                        SliderRow { title: I18n.tr("Margem da borda"); min: 0; max: 28; step: 1; unit: " px"
                            value: Config.barOpt("margin"); onChanged: v => Config.setBarOpt("margin", Math.round(v)) }
                        SliderRow { title: I18n.tr("Margem lateral"); min: 0; max: 240; step: 1; unit: " px"
                            value: Config.barOpt("sideMargin"); onChanged: v => Config.setBarOpt("sideMargin", Math.round(v)) }
                        SliderRow { title: I18n.tr("Espaçamento"); min: 2; max: 20; step: 1; unit: " px"
                            value: Config.barOpt("spacing"); onChanged: v => Config.setBarOpt("spacing", Math.round(v)) }
                        SliderRow { title: I18n.tr("Raio"); min: 0; max: 40; step: 1; unit: " px"
                            value: Config.barOpt("radius"); onChanged: v => Config.setBarOpt("radius", Math.round(v)) }
                        SliderRow { title: I18n.tr("Opacidade do fundo"); min: 0; max: 1; step: 0.01; decimals: 2
                            value: Config.barOpt("opacity"); onChanged: v => Config.setBarOpt("opacity", v) }
                        ToggleRow { title: I18n.tr("Restaurar padrão do estilo"); on: false
                            onTapped: Config.resetBarStyle() }
                        ChoiceRow { title: I18n.tr("Logo de distro"); current: Config.logoDistro
                            model: Config.logoDistros
                            onSelected: id => Config.setLogo(id) }
                        ChoiceRow { title: I18n.tr("Cor da logo"); current: Config.logoColorMode
                            model: [{id:"original",name:I18n.tr("Original da distro")},
                                {id:"tema",name:I18n.tr("Seguir o tema")},
                                {id:"escolhida",name:I18n.tr("Cor escolhida")},
                                {id:"aleatoria",name:I18n.tr("Aleatória")}]
                            onSelected: id => Config.set("logoColorMode", id) }
                        ColorRow { title: I18n.tr("Cor escolhida"); value: Config.logoColor
                            visible: Config.logoColorMode === "escolhida"
                            onChanged: v => Config.set("logoColor", v) }
                        RowLayout { Layout.fillWidth: true; spacing: 10
                            visible: Config.logoColorMode === "aleatoria"
                            Rectangle { width: 34; height: 34; radius: 10
                                color: Config.logoRandomColor }
                            Label { text: Config.logoRandomColor; font.pixelSize: 13
                                font.family: "JetBrainsMono Nerd Font"
                                Layout.fillWidth: true }
                            Rectangle { width: genLabel.implicitWidth + 28; height: 34; radius: 17
                                color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.32)
                                Label { id: genLabel; anchors.centerIn: parent
                                    text: I18n.tr("Gerar cor aleatória"); font.pixelSize: 13 }
                                MouseArea { anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor; preventStealing: true
                                    onClicked: Config.randomLogoColor() } } }
                    }
                    Card {
                        Label { text: I18n.tr("Widgets visíveis e ordem"); font.pixelSize: 13; font.weight: Font.Medium }
                        Label { text: I18n.tr("Setas reordenam os widgets da direita da barra.")
                            font.pixelSize: 11; color: Theme.textVariant }
                        Repeater { model: ["logo","workspaces","system","analyzer"]
                            ToggleRow { required property string modelData
                                title: root.widgetName(modelData); on: Config.widgetVisible(modelData)
                                onTapped: Config.setWidgetVisible(modelData, !Config.widgetVisible(modelData)) } }
                        Repeater { model: Config.widgetOrder
                            RowLayout { required property string modelData; Layout.fillWidth: true; spacing: 8
                                ToggleRow { title: root.widgetName(modelData); Layout.fillWidth: true
                                    on: Config.widgetVisible(modelData)
                                    onTapped: Config.setWidgetVisible(modelData, !Config.widgetVisible(modelData)) }
                                Rectangle { width: 30; height: 30; radius: 15
                                    color: Design.veil(0.06); Layout.alignment: Qt.AlignVCenter
                                    Label { anchors.centerIn: parent; text: "↑"; font.pixelSize: 15 }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; preventStealing: true
                                        onClicked: Config.moveWidget(modelData, -1) } }
                                Rectangle { width: 30; height: 30; radius: 15
                                    color: Design.veil(0.06); Layout.alignment: Qt.AlignVCenter
                                    Label { anchors.centerIn: parent; text: "↓"; font.pixelSize: 15 }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; preventStealing: true
                                        onClicked: Config.moveWidget(modelData, 1) } } } }
                    }
                    Card {
                        Label { text: I18n.tr("Relógio"); font.pixelSize: 13; font.weight: Font.Medium }
                        ChoiceRow { title: I18n.tr("Formato do relógio"); current: Config.clockFormat
                            model: [{id:"24",name:I18n.tr("24 horas")},{id:"12",name:I18n.tr("12 horas")}]
                            onSelected: id => Config.set("clockFormat", id) }
                        ToggleRow { title: I18n.tr("Mostrar data"); on: Config.clockShowDate
                            onTapped: Config.set("clockShowDate", !Config.clockShowDate) }
                        ToggleRow { title: I18n.tr("Mostrar segundos"); on: Config.clockShowSeconds
                            onTapped: Config.set("clockShowSeconds", !Config.clockShowSeconds) }
                    }
                }

                Section { sid: "dock"; title: "Dock"
                    Card {
                        ToggleRow { title: "Dock"; sub: I18n.tr("Cada estilo guarda as próprias opções abaixo.")
                            on: Config.dockEnabled
                            onTapped: Config.set("dockEnabled", !Config.dockEnabled) }
                        ChoiceRow { title: I18n.tr("Estilo"); current: Config.dockStyle
                            model: Config.dockStyles
                            onSelected: id => Config.setDockStyle(id) }
                        ChoiceRow { title: I18n.tr("Posição"); current: Config.dockOpt("position")
                            model: [{id:"bottom",name:I18n.tr("Base")},{id:"top",name:I18n.tr("Topo")},
                                    {id:"left",name:I18n.tr("Esquerda")},{id:"right",name:I18n.tr("Direita")}]
                            onSelected: id => Config.setDockOpt("position", id) }
                        SliderRow { title: I18n.tr("Tamanho dos ícones"); min: 24; max: 64; step: 1; unit: " px"
                            value: Config.dockOpt("iconSize")
                            onChanged: v => Config.setDockOpt("iconSize", Math.round(v)) }
                        SliderRow { title: I18n.tr("Magnificação"); min: 0; max: 1; step: 0.01; decimals: 2
                            value: Config.dockOpt("magnification")
                            onChanged: v => Config.setDockOpt("magnification", v) }
                        SliderRow { title: I18n.tr("Espaçamento"); min: 0; max: 24; step: 1; unit: " px"
                            value: Config.dockOpt("spacing")
                            onChanged: v => Config.setDockOpt("spacing", Math.round(v)) }
                        SliderRow { title: I18n.tr("Opacidade do fundo"); min: 0; max: 1; step: 0.01; decimals: 2
                            value: Config.dockOpt("opacity")
                            onChanged: v => Config.setDockOpt("opacity", v) }
                        SliderRow { title: I18n.tr("Raio dos cantos"); min: 0; max: 40; step: 1; unit: " px"
                            value: Config.dockOpt("radius")
                            onChanged: v => Config.setDockOpt("radius", Math.round(v)) }
                        ToggleRow { title: I18n.tr("Blur do compositor"); on: Config.dockOpt("blur")
                            onTapped: Config.setDockOpt("blur", !Config.dockOpt("blur")) }
                        ChoiceRow { title: I18n.tr("Ocultar automaticamente"); current: Config.dockOpt("autohide")
                            model: [{id:"off",name:I18n.tr("Nunca")},{id:"autohide",name:"Autohide"},
                                    {id:"intellihide",name:"Intellihide"}]
                            onSelected: id => Config.setDockOpt("autohide", id) }
                        SliderRow { title: I18n.tr("Delay pra ocultar"); min: 0; max: 3000; step: 100; unit: " ms"
                            value: Config.dockOpt("autohideDelay")
                            onChanged: v => Config.setDockOpt("autohideDelay", Math.round(v)) }
                        ToggleRow { title: I18n.tr("Indicadores de janela aberta"); on: Config.dockOpt("indicators")
                            onTapped: Config.setDockOpt("indicators", !Config.dockOpt("indicators")) }
                        ToggleRow { title: I18n.tr("Rótulos"); sub: I18n.tr("Nome do app sempre visível; desligado, aparece no hover.")
                            on: Config.dockOpt("labels")
                            onTapped: Config.setDockOpt("labels", !Config.dockOpt("labels")) }
                        ToggleRow { title: I18n.tr("Mostrar fixados")
                            sub: I18n.tr(I18n.tr("Botão direito num app aberto fixa; num fixado, desafixa. Arrastar fixado reordena."))
                            on: Config.dockOpt("pinned")
                            onTapped: Config.setDockOpt("pinned", !Config.dockOpt("pinned")) }
                        ToggleRow { title: I18n.tr("Mostrar abertos"); on: Config.dockOpt("showOpen")
                            onTapped: Config.setDockOpt("showOpen", !Config.dockOpt("showOpen")) }
                        ChoiceRow { title: I18n.tr("Windows: alinhamento dos ícones")
                            visible: Config.dockStyle === "windows"
                            current: Config.dockOpt("winAlign")
                            model: [{id:"center",name:I18n.tr("Centro")},{id:"left",name:I18n.tr("Esquerda")}]
                            onSelected: id => Config.setDockOpt("winAlign", id) }
                        ToggleRow { title: I18n.tr("Windows: botão Iniciar")
                            visible: Config.dockStyle === "windows"
                            on: Config.dockOpt("winStart")
                            onTapped: Config.setDockOpt("winStart", !Config.dockOpt("winStart")) }
                        ToggleRow { title: I18n.tr("Windows: busca")
                            visible: Config.dockStyle === "windows"
                            on: Config.dockOpt("winSearch")
                            onTapped: Config.setDockOpt("winSearch", !Config.dockOpt("winSearch")) }
                        ToggleRow { title: I18n.tr("Windows: bandeja do sistema")
                            visible: Config.dockStyle === "windows"
                            on: Config.dockOpt("winTray")
                            onTapped: Config.setDockOpt("winTray", !Config.dockOpt("winTray")) }
                        ToggleRow { title: I18n.tr("Windows: relógio e data")
                            visible: Config.dockStyle === "windows"
                            on: Config.dockOpt("winClock")
                            onTapped: Config.setDockOpt("winClock", !Config.dockOpt("winClock")) }
                        ToggleRow { title: I18n.tr("Windows: prévia da janela no hover")
                            visible: Config.dockStyle === "windows"
                            on: Config.dockOpt("winPreview")
                            onTapped: Config.setDockOpt("winPreview", !Config.dockOpt("winPreview")) }
                        ToggleRow { title: I18n.tr("Windows: reservar espaço na tela")
                            visible: Config.dockStyle === "windows"
                            on: Config.dockOpt("winReserve")
                            onTapped: Config.setDockOpt("winReserve", !Config.dockOpt("winReserve")) }
                        ToggleRow { title: I18n.tr("Restaurar padrão deste estilo"); on: false
                            onTapped: Config.resetDockStyle() }
                    }
                }

                Section { sid: "paineis"; title: I18n.tr("Painéis")
                    Card {
                        Rectangle { Layout.fillWidth: true; height: 92
                            radius: Config.panelRadius; color: Theme.panelColor
                            border.width: 1; border.color: Design.hairline
                            ColumnLayout { anchors.centerIn: parent; spacing: 2
                                Label { text: I18n.tr("Painéis"); font.pixelSize: 15
                                    font.weight: Font.DemiBold
                                    Layout.alignment: Qt.AlignHCenter }
                                Label { font.pixelSize: 11; color: Theme.textVariant
                                    Layout.alignment: Qt.AlignHCenter
                                    text: I18n.tr("Opacidade") + " " + Config.panelOpacity.toFixed(2)
                                        + " · " + I18n.tr("Raio dos cantos") + " " + Config.panelRadius + " px"
                                        + " · " + I18n.tr("Blur do compositor") + " "
                                        + (Config.panelBlur ? I18n.tr("Ligado") : I18n.tr("Desligado")) } } }
                        SliderRow { title: I18n.tr("Opacidade"); min: 0.3; max: 1; step: 0.01; decimals: 2
                            value: Config.panelOpacity; onChanged: v => Config.set("panelOpacity", v) }
                        SliderRow { title: I18n.tr("Raio dos cantos"); min: 0; max: 36; step: 1; unit: " px"
                            value: Config.panelRadius; onChanged: v => Config.set("panelRadius", Math.round(v)) }
                        ToggleRow { title: I18n.tr("Blur do compositor")
                            sub: I18n.tr(I18n.tr("Desligar troca o namespace das superfícies pra fora da regra de blur do Hyprland."))
                            on: Config.panelBlur
                            onTapped: Config.set("panelBlur", !Config.panelBlur) }
                    }
                }


                Section { sid: "desktop"; title: I18n.tr("Desktop")
                    Card {
                        ToggleRow { title: I18n.tr("Widgets no desktop")
                            sub: I18n.tr("Botão direito no desktop abre o menu de widgets.")
                            on: Config.desktopEnabled
                            onTapped: Config.set("desktopEnabled", !Config.desktopEnabled) }
                        ToggleRow { title: I18n.tr("Mostrar grade")
                            sub: I18n.tr("Grade de encaixe")
                            on: Config.desktopGridShow
                            onTapped: Config.set("desktopGridShow", !Config.desktopGridShow) }
                        ChoiceRow { title: I18n.tr("Estilo dos widgets"); current: Config.desktopStyle
                            model: [{id:"vidro",name:I18n.tr("Vidro")},{id:"solido",name:I18n.tr("Sólido")},
                                    {id:"minimalista",name:I18n.tr("Minimalista")},{id:"contorno",name:I18n.tr("Contorno")},
                                    {id:"colorido",name:I18n.tr("Colorido")}]
                            onSelected: id => Config.set("desktopStyle", id) }
                        SiriusActionRow { title: I18n.tr("Editar widgets")
                            onTapped: Quickshell.execDetached(["qs","-c","sirius-shell","ipc","call","sirius-desktop","edit"]) }
                        SiriusActionRow { title: I18n.tr("Organizar widgets")
                            onTapped: Quickshell.execDetached(["qs","-c","sirius-shell","ipc","call","sirius-desktop","organize"]) }
                        SiriusActionRow { title: I18n.tr("Restaurar layout")
                            onTapped: Quickshell.execDetached(["qs","-c","sirius-shell","ipc","call","sirius-desktop","reset"]) }
                    }
                }

                Section { sid: "fonte"; title: I18n.tr("Fonte")
                    Card {
                        ChoiceRow { title: I18n.tr("Aplicar em"); current: root.fontTarget
                            model: [{id:"interface",name:I18n.tr("Interface")},
                                    {id:"terminal",name:I18n.tr("Terminal")},
                                    {id:"mono",name:I18n.tr("Fonte mono")}]
                            onSelected: id => root.fontTarget = id }
                        SliderRow { title: I18n.tr("Escala da interface")
                            min: 0.8; max: 1.35; step: 0.01; decimals: 2
                            value: Config.fontScale
                            onChanged: v => Config.set("fontScale", v) }
                        Label { text: I18n.tr("Prévia: \u201cVocê não é o primeiro a passar por aqui\u201d — 0123456789")
                            wrapMode: Text.WordWrap; Layout.fillWidth: true
                            font.family: root.currentFont()
                            font.pixelSize: Math.round(16 * Config.fontScale) }
                        Label { text: I18n.tr("Em uso: ") + root.currentFont()
                            font.pixelSize: 11; color: Theme.textVariant }
                        Label { text: root.catalogMsg; visible: text !== ""
                            font.pixelSize: 12; color: Theme.primary
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    Card {
                        RowLayout { Layout.fillWidth: true
                            Label { text: I18n.tr("Instaladas")
                                font.pixelSize: 13; font.weight: Font.Medium
                                Layout.fillWidth: true }
                            Label { text: root.fontData.installed.length + " " + I18n.tr("famílias")
                                font.pixelSize: 11; color: Theme.textVariant } }
                        SiriusSearch { placeholder: I18n.tr("Buscar fonte instalada ou no catálogo…")
                            onEdited: t => { root.fontQuery = t; root.fontLimit = 12 } }
                        Flow { Layout.fillWidth: true; spacing: 8
                            Repeater { model: root.fontData.installed.filter(f =>
                                    root.fontQuery === "" || f.family.toLowerCase()
                                        .includes(root.fontQuery.toLowerCase()))
                                Rectangle { required property var modelData
                                    width: instLabel.implicitWidth + 24; height: 34
                                    radius: 17
                                    color: root.currentFont() === modelData.family
                                        ? Qt.rgba(Theme.primary.r, Theme.primary.g,
                                            Theme.primary.b, 0.34)
                                        : Design.veil(0.06)
                                    Label { id: instLabel; anchors.centerIn: parent
                                        text: modelData.family + (modelData.mono ? " · mono" : "")
                                        font.family: modelData.family; font.pixelSize: 12 }
                                    MouseArea { anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        preventStealing: true
                                        onClicked: root.applyFont(modelData.family) } } } }
                    }
                    Card {
                        RowLayout { Layout.fillWidth: true
                            Label { text: I18n.tr("Catálogo pra baixar")
                                font.pixelSize: 13; font.weight: Font.Medium
                                Layout.fillWidth: true }
                            Label { text: "Google Fonts · Nerd Fonts"
                                font.pixelSize: 11; color: Theme.textVariant } }
                        ChoiceRow { title: I18n.tr("Categoria"); current: root.fontCat
                            model: [{id:"todas",name:I18n.tr("Todas")},
                                    {id:"sans",name:"Sans"},
                                    {id:"serif",name:"Serif"},
                                    {id:"mono",name:"Mono"},
                                    {id:"nerd",name:"Nerd Font"}]
                            onSelected: id => { root.fontCat = id; root.fontLimit = 12 } }
                        Label { visible: root.fontData.catalog.length === 0
                            text: I18n.tr("Carregando catálogo…")
                            font.pixelSize: 12; color: Theme.textVariant }
                        Repeater { model: root.fontData.catalog.filter(f =>
                                (root.fontCat === "todas" || f.category === root.fontCat)
                                && (root.fontQuery === "" || f.family.toLowerCase()
                                    .includes(root.fontQuery.toLowerCase())))
                                .slice(0, root.fontLimit)
                            Rectangle { required property var modelData
                                Layout.fillWidth: true; radius: Design.radiusMd
                                color: Design.veil(0.04)
                                implicitHeight: fontRow.implicitHeight + 20
                                FontLoader { id: previewLoader
                                    source: modelData.installed ? "" : modelData.preview }
                                RowLayout { id: fontRow; anchors.fill: parent
                                    anchors.margins: 10; spacing: 12
                                    ColumnLayout { Layout.fillWidth: true; spacing: 2
                                        Label { text: modelData.family
                                            font.pixelSize: 13; font.weight: Font.Medium }
                                        Label { text: I18n.tr("Você não é o primeiro a passar por aqui")
                                            elide: Text.ElideRight; Layout.fillWidth: true
                                            font.pixelSize: 15
                                            font.family: modelData.installed
                                                ? modelData.family
                                                : (previewLoader.name || Config.fontFamily) }
                                        Label { text: modelData.source + " · " + modelData.category
                                                + (modelData.installed
                                                    ? " · " + I18n.tr("instalada") : "")
                                            font.pixelSize: 11; color: Theme.textVariant } }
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
                            font.pixelSize: 11; color: Theme.textVariant
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                }

                Section { sid: "idioma"; title: I18n.tr("Idioma")
                    Card {
                        RowLayout { Layout.fillWidth: true; spacing: 14
                            Rectangle { width: 56; height: 56; radius: 18; color: Design.veil(0.07)
                                Label { anchors.centerIn: parent; text: "\uf1ab"
                                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 20
                                    color: Theme.primary } }
                            ColumnLayout { Layout.fillWidth: true; spacing: 2
                                Label { font.pixelSize: 17; font.weight: Font.DemiBold
                                    text: (I18n.languages.find(l => l.id === Config.language) || {}).name || Config.language }
                                Label { text: I18n.tr("Idioma de toda a interface.")
                                    font.pixelSize: 12; color: Theme.textVariant } } }
                        ChoiceRow { title: I18n.tr("Idioma da interface"); current: Config.language
                            model: I18n.languages
                            onSelected: id => Config.set("language", id) }
                    }
                }

                Section { sid: "teclado"; title: I18n.tr("Teclado")
                    Card {
                        KeyboardLayoutList { title: I18n.tr("Layout principal")
                            current: root.keyboardLayoutId(); model: root.keyboardLayouts
                            onSelected: id => Config.setKeyboardLayout(id) }
                        KeyboardLayoutList { visible: Config.sysKeyboardLayout !== "sistema"
                            title: I18n.tr("Layout secundário")
                            current: Config.sysKeyboardSecondary
                            model: [{id:"",name:I18n.tr("Nenhum")}].concat(root.keyboardLayouts.slice(1))
                            onSelected: id => Config.sysSet("sysKeyboardSecondary", id, ["apply-hypr"]) }
                        ChoiceRow { visible: Config.sysKeyboardSecondary !== ""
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
                            font.pixelSize: 12; font.weight: Font.Medium; color: Theme.primary }
                        Label { text: I18n.tr("Aplicado no Hyprland pelo arquivo gerenciado da Sirius. “Sistema” não sobrescreve seu hyprland.lua.")
                            font.pixelSize: 11; color: Theme.textVariant
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    Card {
                        SliderRow { title: I18n.tr("Repetição ao segurar")
                            min: 0; max: 60; step: 1; unit: " /s"
                            value: Config.sysKeyboardRepeatRate >= 0
                                ? Config.sysKeyboardRepeatRate : 25
                            onChanged: v => Config.sysSet("sysKeyboardRepeatRate",
                                Math.round(v), ["apply-hypr"]) }
                        SliderRow { title: I18n.tr("Atraso antes de repetir")
                            min: 0; max: 1000; step: 25; unit: " ms"
                            value: Config.sysKeyboardRepeatDelay >= 0
                                ? Config.sysKeyboardRepeatDelay : 600
                            onChanged: v => Config.sysSet("sysKeyboardRepeatDelay",
                                Math.round(v), ["apply-hypr"]) }
                        ChoiceRow { title: I18n.tr("Num Lock ao entrar")
                            current: Config.sysKeyboardNumlock
                            model: [{id:"sistema",name:I18n.tr("Sistema")},
                                    {id:"ligado",name:I18n.tr("Ligado")},
                                    {id:"desligado",name:I18n.tr("Desligado")}]
                            onSelected: id => Config.sysSet("sysKeyboardNumlock", id, ["apply-hypr"]) }
                        ChoiceRow { title: I18n.tr("Atalhos pelo símbolo da tecla")
                            current: Config.sysKeyboardResolveBinds
                            model: [{id:"sistema",name:I18n.tr("Sistema")},
                                    {id:"ligado",name:I18n.tr("Ligado")},
                                    {id:"desligado",name:I18n.tr("Desligado")}]
                            onSelected: id => Config.sysSet("sysKeyboardResolveBinds", id, ["apply-hypr"]) }
                    }
                    Card {
                        ChoiceRow { title: I18n.tr("Função do Caps Lock")
                            current: Config.sysKeyboardCaps
                            model: [{id:"padrao",name:I18n.tr("Caps Lock normal")},
                                    {id:"escape",name:I18n.tr("Esc extra")},
                                    {id:"ctrl",name:I18n.tr("Ctrl extra")},
                                    {id:"super",name:I18n.tr("Super extra")},
                                    {id:"backspace",name:I18n.tr("Backspace extra")},
                                    {id:"none",name:I18n.tr("Desativado")}]
                            onSelected: id => Config.sysSet("sysKeyboardCaps", id, ["apply-hypr"]) }
                        ChoiceRow { title: I18n.tr("Tecla Compose")
                            current: Config.sysKeyboardCompose
                            model: [{id:"padrao",name:I18n.tr("Padrão")},
                                    {id:"ralt",name:I18n.tr("Alt direito")},
                                    {id:"menu",name:I18n.tr("Menu")},
                                    {id:"rctrl",name:I18n.tr("Ctrl direito")}]
                            onSelected: id => Config.sysSet("sysKeyboardCompose", id, ["apply-hypr"]) }
                    }
                    Card {
                        Label { text: I18n.tr("Teste de digitação")
                            font.pixelSize: 13; font.weight: Font.Medium }
                        Rectangle { Layout.fillWidth: true; height: 40
                            radius: Design.radiusMd; color: Design.inset
                            border.width: 1; border.color: Design.hairline
                            TextInput { id: keyboardTestInput; anchors.fill: parent
                                anchors.leftMargin: 12; anchors.rightMargin: 12
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.textColor; font.family: Config.fontFamily
                                font.pixelSize: 13; clip: true
                                Label { anchors.verticalCenter: parent.verticalCenter
                                    visible: keyboardTestInput.text === ""
                                    text: I18n.tr("Digite aqui pra testar o layout e a repetição…")
                                    color: Theme.textVariant; font.pixelSize: 13 } } }
                        ToggleRow { title: I18n.tr("Restaurar teclado do sistema")
                            sub: I18n.tr("Remove as opções gerenciadas pela Sirius e volta ao hyprland.lua.")
                            on: false; onTapped: Config.resetKeyboard() }
                    }
                }

                Section { sid: "analisador"; title: I18n.tr("Analisador")
                    Card {
                        ToggleRow { title: I18n.tr("Analisador de espectro")
                            sub: I18n.tr("Processos cava/meter do analisador integrado.")
                            on: Config.analyzerEnabled
                            onTapped: Config.set("analyzerEnabled", !Config.analyzerEnabled) }
                        ToggleRow { title: I18n.tr("Medidores LUFS / True Peak"); on: Config.analyzerMeters
                            onTapped: Config.set("analyzerMeters", !Config.analyzerMeters) }
                        SliderRow { title: I18n.tr("Largura"); min: 260; max: 520; step: 10; unit: " px"
                            value: Config.analyzerWidth; onChanged: v => Config.set("analyzerWidth", Math.round(v)) }
                        ChoiceRow { title: I18n.tr("Estilo"); current: Config.analyzerStyle
                            model: [{id:"espectro",name:I18n.tr("Espectro")},{id:"fft",name:"FFT"},
                                    {id:"barras",name:I18n.tr("Barras")},{id:"espelhado",name:I18n.tr("Espelhado")},
                                    {id:"pontos",name:I18n.tr("Pontos")},{id:"ondas",name:I18n.tr("Ondas")},
                                    {id:"espectrograma",name:I18n.tr("Espectrograma")},
                                    {id:"waveform",name:"Waveform"},{id:"linha",name:I18n.tr("Linha")},
                                    {id:"circular",name:"Circular"},{id:"minimalista",name:I18n.tr("Minimalista")}]
                            onSelected: id => Config.set("analyzerStyle", id) }
                        ChoiceRow { title: "FPS"; current: String(Config.analyzerFps)
                            model: [15,24,30,45,60,90,120].map(v => ({id:String(v),name:String(v)}))
                            onSelected: id => Config.set("analyzerFps", parseInt(id)) }
                        ChoiceRow { title: I18n.tr("Bandas"); current: String(Config.analyzerBands)
                            model: [32,48,64,96,128].map(v => ({id:String(v),name:String(v)}))
                            onSelected: id => Config.set("analyzerBands", parseInt(id)) }
                        SliderRow { title: I18n.tr("Suavização"); min: 0; max: 90; step: 5; unit: "%"
                            value: Config.analyzerSmoothing; onChanged: v => Config.set("analyzerSmoothing", Math.round(v)) }
                        SliderRow { title: I18n.tr("Ganho"); min: 50; max: 200; step: 5; unit: "%"
                            value: Config.analyzerGain; onChanged: v => Config.set("analyzerGain", Math.round(v)) }
                        ToggleRow { title: I18n.tr("Ganho automático (AGC)"); on: Config.analyzerAgc
                            onTapped: Config.set("analyzerAgc", !Config.analyzerAgc) }
                        ToggleRow { title: "Peak hold"; on: Config.analyzerPeakHold
                            onTapped: Config.set("analyzerPeakHold", !Config.analyzerPeakHold) }
                        ToggleRow { title: I18n.tr("Modo honesto")
                            sub: I18n.tr("Espectro sem maquiagem: sem reforço de pontas, inclinação, AGC, sensibilidade inflada, suavização, hold ou piso artificial.")
                            on: Config.analyzerHonest
                            onTapped: Config.set("analyzerHonest", !Config.analyzerHonest) }
                        ToggleRow { title: I18n.tr("Zerar LUFS integrado")
                            sub: I18n.tr("Reinicia a medição integrada (I/LRA) do zero.")
                            on: false
                            onTapped: Quickshell.execDetached(["qs", "-c", "sirius-shell",
                                "ipc", "call", "sirius-analyzer", "resetLufs"]) }
                        ChoiceRow { title: I18n.tr("Escala"); current: Config.analyzerScale
                            model: [{id:"db30",name:"30 dB"},{id:"db42",name:"42 dB"},
                                    {id:"db60",name:"60 dB"},{id:"linear",name:I18n.tr("Linear")}]
                            onSelected: id => Config.set("analyzerScale", id) }
                        ChoiceRow { title: I18n.tr("Frequência mínima"); current: String(Config.analyzerLowFreq)
                            model: [{id:"20",name:"20 Hz"},{id:"30",name:"30 Hz"},{id:"50",name:"50 Hz"}]
                            onSelected: id => Config.set("analyzerLowFreq", parseInt(id)) }
                        ChoiceRow { title: I18n.tr("Frequência máxima"); current: String(Config.analyzerHighFreq)
                            model: [{id:"12000",name:"12 kHz"},{id:"16000",name:"16 kHz"},{id:"20000",name:"20 kHz"}]
                            onSelected: id => Config.set("analyzerHighFreq", parseInt(id)) }
                        ChoiceRow { title: I18n.tr("Fundo do analisador"); current: Config.analyzerBackground
                            model: [{id:"automatico",name:I18n.tr("Automático")},{id:"preto",name:I18n.tr("Preto")},{id:"tema",name:I18n.tr("Do tema")},
                                    {id:"transparente",name:I18n.tr("Transparente")}]
                            onSelected: id => Config.set("analyzerBackground", id) }
                        SliderRow { title: I18n.tr("Opacidade do fundo"); min: 0; max: 100; step: 5; unit: "%"
                            value: Config.analyzerBgOpacity; onChanged: v => Config.set("analyzerBgOpacity", Math.round(v)) }
                        Label { text: I18n.tr("Módulos laterais (clique: fora → esquerda → direita)")
                            font.pixelSize: 12; color: Theme.textVariant }
                        Flow { Layout.fillWidth: true; spacing: 8
                            Repeater { model: [{id:"tp",name:"True Peak"},{id:"lufs",name:"LUFS"},
                                {id:"correlacao",name:I18n.tr("Correlação φ")},{id:"pico-lr",name:"Pico L/R"},
                                {id:"rms",name:"RMS"},{id:"lufs-m",name:I18n.tr("LUFS momentâneo")},{id:"lufs-i",name:I18n.tr("LUFS integrado")},{id:"faixa",name:I18n.tr("Faixa")},{id:"mini",name:I18n.tr("Espectro mini")}]
                                Rectangle { required property var modelData
                                    readonly property string side: Config.analyzerModulesLeft.includes(modelData.id)
                                        ? "esq" : Config.analyzerModulesRight.includes(modelData.id) ? "dir" : ""
                                    width: modLabel.implicitWidth + 24; height: 32; radius: 16
                                    color: side !== "" ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.32)
                                        : Design.veil(0.06)
                                    Label { id: modLabel; anchors.centerIn: parent; font.pixelSize: 12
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
                        ChoiceRow { title: I18n.tr("Cores"); current: Config.analyzerColorMode
                            model: [{id:"minimeters",name:"MiniMeters"},{id:"tema",name:I18n.tr("Do tema")},{id:"custom",name:I18n.tr("Minhas cores")}]
                            onSelected: id => Config.set("analyzerColorMode", id) }
                        ColumnLayout { visible: Config.analyzerColorMode === "custom"; spacing: 10
                            ColorRow { title: I18n.tr("Baixo"); value: Config.analyzerColors.low
                                onChanged: v => Config.setAnalyzerColor("low", v) }
                            ColorRow { title: I18n.tr("Médio"); value: Config.analyzerColors.mid
                                onChanged: v => Config.setAnalyzerColor("mid", v) }
                            ColorRow { title: I18n.tr("Pico"); value: Config.analyzerColors.high
                                onChanged: v => Config.setAnalyzerColor("high", v) } }
                    }
                }

                Section { sid: "animacoes"; title: I18n.tr("Animações")
                    Card {
                        Rectangle { Layout.fillWidth: true; height: 84; radius: Design.radiusMd
                            color: Design.inset
                            Label { anchors.left: parent.left; anchors.leftMargin: 16
                                anchors.verticalCenter: parent.verticalCenter
                                text: I18n.tr("Estilo"); font.pixelSize: 13; font.weight: Font.Medium }
                            Rectangle { id: previewDot; width: 20; height: 20; radius: 10; color: Theme.primary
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
                        Flow { Layout.fillWidth: true; spacing: 8
                            Repeater { model: Motion.styles
                                Rectangle { required property var modelData
                                    width: animLabel.implicitWidth + 24; height: 34; radius: 17
                                    color: Config.animationStyle === modelData.id
                                        ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.32)
                                        : Design.veil(0.06)
                                    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                                    scale: animMa.pressed ? Motion.pressScale
                                        : animMa.containsMouse ? Motion.hoverScale : 1
                                    Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                                    Label { id: animLabel; anchors.centerIn: parent
                                        text: modelData.name; font.pixelSize: 12 }
                                    MouseArea { id: animMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; preventStealing: true
                                        onClicked: { Config.set("animationStyle", modelData.id); previewAnim.restart() } } } } }
                        Repeater { model: Motion.styles
                            Label { required property var modelData
                                visible: Config.animationStyle === modelData.id
                                text: modelData.desc; font.pixelSize: 11; color: Theme.textVariant } }
                    }
                }

                Section { sid: "transparencia"; title: I18n.tr("Transparência e Blur")
                    Card {
                        SliderRow { title: I18n.tr("Opacidade dos apps (ativo)"); min: 0.5; max: 1; step: 0.01; decimals: 2
                            value: Config.sysAppsOpacity
                            onChanged: v => Config.sysSet("sysAppsOpacity", v, ["apply-hypr"]) }
                        SliderRow { title: I18n.tr("Opacidade dos apps (inativo)"); min: 0.5; max: 1; step: 0.01; decimals: 2
                            value: Config.sysAppsOpacityInactive
                            onChanged: v => Config.sysSet("sysAppsOpacityInactive", v, ["apply-hypr"]) }
                        ToggleRow { title: I18n.tr("Blur do compositor"); sub: I18n.tr("Blur atrás de janelas e painéis translúcidos.")
                            on: Config.sysBlurEnabled
                            onTapped: Config.sysSet("sysBlurEnabled", !Config.sysBlurEnabled, ["apply-hypr"]) }
                        SliderRow { title: I18n.tr("Tamanho do blur"); min: 1; max: 12; step: 1; unit: " px"
                            value: Config.sysBlurSize
                            onChanged: v => Config.sysSet("sysBlurSize", Math.round(v), ["apply-hypr"]) }
                        SliderRow { title: I18n.tr("Passes do blur"); min: 1; max: 5; step: 1
                            value: Config.sysBlurPasses
                            onChanged: v => Config.sysSet("sysBlurPasses", Math.round(v), ["apply-hypr"]) }
                        ToggleRow { title: I18n.tr("Sombras das janelas"); on: Config.sysShadows
                            onTapped: Config.sysSet("sysShadows", !Config.sysShadows, ["apply-hypr"]) }
                    }
                    Card {
                        Label { text: I18n.tr("Transparência por app (1.00 = sem regra)"); font.pixelSize: 13; font.weight: Font.Medium }
                        Repeater { model: root.knownApps
                            SliderRow { required property var modelData
                                title: modelData.name; min: 0.5; max: 1; step: 0.01; decimals: 2
                                value: Config.sysAppOpacity[modelData.cls] ?? 1
                                onChanged: v => { Config.setAppOpacity(modelData.cls, v); Config.sysRun(["apply-hypr"]) } } }
                        Label { text: I18n.tr("Abertos agora: ") + (root.sysInfo.openApps || []).join(", ")
                            font.pixelSize: 11; color: Theme.textVariant; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                }

                Section { sid: "terminal"; title: I18n.tr("Terminal")
                    // Previa ao vivo: tema + fonte + prompt escolhidos
                    Card {
                        RowLayout { Layout.fillWidth: true
                            Label { text: I18n.tr("Prévia"); font.pixelSize: 13
                                font.weight: Font.Medium; Layout.fillWidth: true }
                            Label { text: root.termMsg; visible: text !== ""
                                font.pixelSize: 11; color: Theme.primary
                                elide: Text.ElideRight
                                Layout.maximumWidth: 340 } }
                        Rectangle { Layout.fillWidth: true; radius: Design.radiusMd
                            color: root.termColor(0, "#131318")
                            border.width: 1; border.color: Design.hairline
                            implicitHeight: previewCol.implicitHeight + 24
                            ColumnLayout { id: previewCol
                                anchors.fill: parent; anchors.margins: 12
                                spacing: 3
                                Row { spacing: 6
                                    Repeater { model: ["#f38ba8", "#a6e3a1", "#f9e2af"]
                                        Rectangle { required property string modelData
                                            width: 10; height: 10; radius: 5
                                            color: modelData } }
                                    Label { text: "kitty · " + root.termShellName()
                                        font.pixelSize: 11
                                        color: root.termColor(1, "#e4e1e9")
                                        opacity: 0.65 } }
                                Label { Layout.fillWidth: true
                                    textFormat: Text.RichText
                                    font.family: Config.sysTermFont
                                    font.pixelSize: 13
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
                                    font.pixelSize: 13
                                    text: "<font color=\"" + root.termColor(6, "#89b4fa")
                                        + "\">󰉋 Músicas</font>  <font color=\""
                                        + root.termColor(4, "#a6e3a1")
                                        + "\">󰈙 main.qml</font>  <font color=\""
                                        + root.termColor(3, "#f38ba8")
                                        + "\">󰈔 capa.png</font>  <font color=\""
                                        + root.termColor(7, "#94e2d5")
                                        + "\">󰆍 kitty.conf</font>" }
                                Label { Layout.fillWidth: true
                                    textFormat: Text.RichText
                                    font.family: Config.sysTermFont
                                    font.pixelSize: 13
                                    text: "<font color=\"" + root.termColor(6, "#89b4fa")
                                        + "\">~/sirius</font> <font color=\""
                                        + root.termColor(4, "#a6e3a1")
                                        + "\">❯</font> <font color=\""
                                        + root.termColor(1, "#e4e1e9")
                                        + "\">Você não é o primeiro a passar por aqui</font>" } } }
                        Label { text: root.termThemeName() + " · "
                                + Config.sysTermFont + " · "
                                + root.termPresetName()
                            font.pixelSize: 11; color: Theme.textVariant }
                    }
                    Card {
                        Label { text: I18n.tr("Shell"); font.pixelSize: 13
                            font.weight: Font.Medium }
                        Repeater { model: root.termData.shells
                            RowLayout { required property var modelData
                                Layout.fillWidth: true; spacing: 10
                                ColumnLayout { Layout.fillWidth: true; spacing: 1
                                    Label { text: modelData.name
                                        font.pixelSize: 13
                                        font.weight: Font.Medium }
                                    Label { text: I18n.tr(modelData.desc)
                                        font.pixelSize: 11
                                        color: Theme.textVariant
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
                            font.pixelSize: 11; color: Theme.textVariant
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    Card {
                        RowLayout { Layout.fillWidth: true
                            Label { text: I18n.tr("Emulador de terminal")
                                font.pixelSize: 13; font.weight: Font.Medium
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
                                Layout.fillWidth: true; spacing: 10
                                ColumnLayout { Layout.fillWidth: true
                                    spacing: 1
                                    Label { text: modelData.name
                                        font.pixelSize: 13
                                        font.weight: Font.Medium }
                                    Label { text: I18n.tr(modelData.desc)
                                        font.pixelSize: 11
                                        color: Theme.textVariant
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
                            font.pixelSize: 11; color: Theme.textVariant
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    Card {
                        RowLayout { Layout.fillWidth: true
                            Label { text: I18n.tr("Tema do terminal")
                                font.pixelSize: 13; font.weight: Font.Medium
                                Layout.fillWidth: true }
                            Label { text: "kitty-themes"
                                font.pixelSize: 11; color: Theme.textVariant } }
                        SiriusSearch { placeholder: I18n.tr("Buscar tema…")
                            onEdited: t => { root.termQuery = t
                                root.termThemeLimit = 8 } }
                        Label { visible: root.termData.themes.length === 0
                            text: I18n.tr("Carregando catálogo…")
                            font.pixelSize: 12; color: Theme.textVariant }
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
                                    : Design.veil(0.04)
                                implicitHeight: themeRow.implicitHeight + 20
                                RowLayout { id: themeRow; anchors.fill: parent
                                    anchors.margins: 10; spacing: 12
                                    Rectangle { width: 74; height: 44; radius: 8
                                        color: modelData.colors.length
                                            ? modelData.colors[0] : "#26262e"
                                        Row { anchors.centerIn: parent
                                            spacing: 3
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
                                        spacing: 1
                                        Label { text: modelData.name
                                            font.pixelSize: 13
                                            font.weight: Font.Medium }
                                        Label { font.pixelSize: 11
                                            color: Theme.textVariant
                                            text: modelData.id === "atual"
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
                            font.pixelSize: 11; color: Theme.textVariant
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    Card {
                        RowLayout { Layout.fillWidth: true
                            Label { text: I18n.tr("Fonte do terminal")
                                font.pixelSize: 13; font.weight: Font.Medium
                                Layout.fillWidth: true }
                            Label { text: "Nerd Fonts · Google Fonts"
                                font.pixelSize: 11; color: Theme.textVariant } }
                        ChoiceRow { title: I18n.tr("Instaladas")
                            current: Config.sysTermFont
                            model: root.fontData.installed.filter(f => f.mono)
                                .map(f => ({ id: f.family, name: f.family }))
                            onSelected: id => Config.sysSet("sysTermFont",
                                id, ["apply-kitty"]) }
                        Label { text: I18n.tr("Catálogo pra baixar")
                            font.pixelSize: 12; color: Theme.textVariant }
                        Repeater { model: root.fontData.catalog.filter(f =>
                                f.category === "nerd" || f.category === "mono")
                                .slice(0, root.termFontLimit)
                            Rectangle { required property var modelData
                                Layout.fillWidth: true; radius: Design.radiusMd
                                color: Design.veil(0.04)
                                implicitHeight: termFontRow.implicitHeight + 20
                                FontLoader { id: termPreviewLoader
                                    source: modelData.installed
                                        ? "" : modelData.preview }
                                RowLayout { id: termFontRow
                                    anchors.fill: parent; anchors.margins: 10
                                    spacing: 12
                                    ColumnLayout { Layout.fillWidth: true
                                        spacing: 1
                                        Label { text: modelData.family
                                            font.pixelSize: 13
                                            font.weight: Font.Medium }
                                        Label { elide: Text.ElideRight
                                            Layout.fillWidth: true
                                            font.pixelSize: 14
                                            font.family: modelData.installed
                                                ? modelData.family
                                                : (termPreviewLoader.name
                                                    || Config.sysTermFont)
                                            text: "AaBb 0123 󰉋  () => !=  ❯" }
                                        Label { font.pixelSize: 11
                                            color: Theme.textVariant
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
                    Card {
                        Label { text: I18n.tr("Aparência e comportamento")
                            font.pixelSize: 13; font.weight: Font.Medium }
                        SliderRow { title: I18n.tr("Tamanho da fonte")
                            min: 9; max: 20; step: 0.5; decimals: 1
                            value: Config.sysTermFontSize
                            onChanged: v => Config.sysSet("sysTermFontSize",
                                v, ["apply-kitty"]) }
                        SliderRow { title: I18n.tr("Opacidade")
                            min: 0.1; max: 1; step: 0.01; decimals: 2
                            value: Config.sysTermOpacity
                            onChanged: v => Config.sysSet("sysTermOpacity",
                                v, ["apply-kitty"]) }
                        SliderRow { title: I18n.tr("Blur do terminal")
                            min: 0; max: 64; step: 1; unit: " px"
                            value: Config.sysTermBlur
                            onChanged: v => Config.sysSet("sysTermBlur",
                                Math.round(v), ["apply-kitty"]) }
                        ChoiceRow { title: "Cursor"
                            current: Config.sysTermCursor
                            model: [{id:"block",name:I18n.tr("Bloco")},
                                {id:"beam",name:I18n.tr("Barra")},
                                {id:"underline",name:I18n.tr("Sublinhado")}]
                            onSelected: id => Config.sysSet("sysTermCursor",
                                id, ["apply-kitty"]) }
                        SliderRow { title: "Padding"
                            min: 0; max: 32; step: 1; unit: " px"
                            value: Config.sysTermPadding
                            onChanged: v => Config.sysSet("sysTermPadding",
                                Math.round(v), ["apply-kitty"]) }
                        ToggleRow { title: I18n.tr("Ligaduras")
                            sub: I18n.tr("=>, != e -> viram um glifo só.")
                            on: Config.sysTermLigatures
                            onTapped: Config.sysSet("sysTermLigatures",
                                !Config.sysTermLigatures, ["apply-kitty"]) }
                        SliderRow { title: I18n.tr("Rastro do cursor")
                            min: 0; max: 10; step: 1
                            value: Config.sysTermCursorTrail
                            onChanged: v => Config.sysSet(
                                "sysTermCursorTrail", Math.round(v),
                                ["apply-kitty"]) }
                        ToggleRow { title: I18n.tr("Cursor piscando")
                            on: Config.sysTermCursorBlink
                            onTapped: Config.sysSet("sysTermCursorBlink",
                                !Config.sysTermCursorBlink, ["apply-kitty"]) }
                        SliderRow { title: I18n.tr("Altura da linha")
                            min: 100; max: 160; step: 5; unit: "%"
                            value: Config.sysTermLineHeight
                            onChanged: v => Config.sysSet(
                                "sysTermLineHeight", Math.round(v),
                                ["apply-kitty"]) }
                        ChoiceRow { title: I18n.tr("Abas")
                            current: Config.sysTermTabBar
                            model: [{id:"hidden",name:I18n.tr("Ocultas")},
                                {id:"powerline",name:"Powerline"},
                                {id:"slant",name:I18n.tr("Inclinadas")},
                                {id:"fade",name:"Fade"},
                                {id:"separator",name:I18n.tr("Separador")}]
                            onSelected: id => Config.sysSet("sysTermTabBar",
                                id, ["apply-kitty"]) }
                        ToggleRow { title: I18n.tr("Esconder decorações")
                            sub: I18n.tr("Sem barra de título do Kitty.")
                            on: Config.sysTermDecorations
                            onTapped: Config.sysSet("sysTermDecorations",
                                !Config.sysTermDecorations, ["apply-kitty"]) }
                        SliderRow { title: I18n.tr("Histórico de rolagem")
                            min: 0; max: 50000; step: 1000
                            unit: I18n.tr(" linhas")
                            value: Config.sysTermScrollback
                            onChanged: v => Config.sysSet(
                                "sysTermScrollback", Math.round(v),
                                ["apply-kitty"]) }
                        ToggleRow { title: I18n.tr("Sino sonoro")
                            on: Config.sysTermBell
                            onTapped: Config.sysSet("sysTermBell",
                                !Config.sysTermBell, ["apply-kitty"]) }
                        ToggleRow { title: I18n.tr("Copiar ao selecionar")
                            on: Config.sysTermCopySelect
                            onTapped: Config.sysSet("sysTermCopySelect",
                                !Config.sysTermCopySelect, ["apply-kitty"]) }
                    }
                    Card {
                        Label { text: I18n.tr("Prompt (Starship)")
                            font.pixelSize: 13; font.weight: Font.Medium }
                        Flow { Layout.fillWidth: true; spacing: 8
                            Repeater { model: root.termData.presets
                                Rectangle { required property var modelData
                                    width: presetLabel.implicitWidth + 24
                                    height: 32; radius: 16
                                    color: Config.sysStarshipPreset
                                            === modelData.id
                                        ? Qt.rgba(Theme.primary.r,
                                            Theme.primary.g, Theme.primary.b,
                                            0.32)
                                        : Design.veil(0.06)
                                    opacity: root.termBusy === "" ? 1 : 0.55
                                    Label { id: presetLabel
                                        anchors.centerIn: parent
                                        text: modelData.name
                                        font.pixelSize: 12 }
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
                            font.pixelSize: 11; color: Theme.textVariant
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    Card {
                        Label { text: I18n.tr("Plugins do zsh")
                            font.pixelSize: 13; font.weight: Font.Medium }
                        ToggleRow { title: I18n.tr("Autosuggestions")
                            on: Config.sysZshAutosuggestions
                            onTapped: { const v = !Config.sysZshAutosuggestions
                                Config.sysSet("sysZshAutosuggestions", v,
                                    ["zsh-plugin", "autosuggestions",
                                     (v ? "on" : "off")]) } }
                        ToggleRow { title: I18n.tr("Syntax highlighting")
                            on: Config.sysZshSyntax
                            onTapped: { const v = !Config.sysZshSyntax
                                Config.sysSet("sysZshSyntax", v,
                                    ["zsh-plugin", "syntax-highlighting",
                                     (v ? "on" : "off")]) } }
                        ToggleRow { title: I18n.tr("Starship (prompt)")
                            on: Config.sysZshStarship
                            onTapped: { const v = !Config.sysZshStarship
                                Config.sysSet("sysZshStarship", v,
                                    ["zsh-plugin", "starship",
                                     (v ? "on" : "off")]) } }
                        ToggleRow { title: "fzf"; on: Config.sysZshFzf
                            onTapped: { const v = !Config.sysZshFzf
                                Config.sysSet("sysZshFzf", v,
                                    ["zsh-plugin", "fzf",
                                     (v ? "on" : "off")]) } }
                        Label { text: I18n.tr("Pra baixar (via zinit, bloco gerenciado no .zshrc)")
                            font.pixelSize: 12; color: Theme.textVariant }
                        Repeater { model: root.termData.zshPlugins
                            ToggleRow { required property var modelData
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
                            font.pixelSize: 11; color: Theme.textVariant
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    Card {
                        Label { text: I18n.tr("Plugins do fish")
                            font.pixelSize: 13; font.weight: Font.Medium }
                        Repeater { model: root.termData.fishPlugins
                            ToggleRow { required property var modelData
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
                            font.pixelSize: 11; color: Theme.textVariant
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                }

                Section { sid: "aplicativos"; title: I18n.tr("Aplicativos e Temas")
                    Card {
                        Label { text: I18n.tr("Temas do sistema"); font.pixelSize: 13; font.weight: Font.Medium }
                        ChoiceRow { title: I18n.tr("Tema GTK"); current: Config.sysGtkTheme
                            model: root.themeData.gtk.map(n => ({ id: n, name: n }))
                            onSelected: id => Config.sysSet("sysGtkTheme", id, ["gtk","gtk",id]) }
                        ChoiceRow { title: I18n.tr("Ícones"); current: Config.sysIconTheme
                            model: root.themeData.icons.map(n => ({ id: n, name: n }))
                            onSelected: id => Config.sysSet("sysIconTheme", id, ["gtk","icons",id]) }
                        ChoiceRow { title: "Cursor"; current: Config.sysCursorTheme
                            model: root.themeData.cursors.map(n => ({ id: n, name: n }))
                            onSelected: id => Config.sysSet("sysCursorTheme", id, ["gtk","cursor",id]) }
                        Label { text: I18n.tr("Listas lidas do sistema: tudo que estiver em ~/.local/share ou /usr/share aparece aqui.")
                            font.pixelSize: 11; color: Theme.textVariant
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        ToggleRow { title: I18n.tr("Firefox dinâmico (pywalfox)")
                            sub: I18n.tr("Segue o tema da Sirius (wallpaper, preset ou custom). Desligar move o native host pra .sirius-off.")
                            on: Config.sysFirefoxDynamic
                            onTapped: { const v = !Config.sysFirefoxDynamic
                                Config.sysSet("sysFirefoxDynamic", v, ["browser-theme", "firefox", (v ? "on" : "off")]) } }
                        RowLayout { Layout.fillWidth: true; spacing: 12
                            visible: !(root.sysInfo.browsers || {}).firefox
                            Label { text: I18n.tr("Não instalado")
                                font.pixelSize: 11; color: Theme.textVariant
                                Layout.fillWidth: true }
                            SiriusButton { primary: true
                                text: root.browserBusy === "firefox"
                                    ? I18n.tr("Baixando…") : I18n.tr("Instalar")
                                enabledBtn: root.browserBusy === ""
                                onTapped: root.browserInstall("firefox") } }
                        ToggleRow { title: I18n.tr("Zen dinâmico (pywalfox)")
                            sub: I18n.tr("Segue o tema da Sirius, igual ao Firefox. Desligar move o native host pra .sirius-off.")
                            on: Config.sysZenDynamic
                            onTapped: { const v = !Config.sysZenDynamic
                                Config.sysSet("sysZenDynamic", v, ["browser-theme", "zen", (v ? "on" : "off")]) } }
                        RowLayout { Layout.fillWidth: true; spacing: 12
                            visible: !(root.sysInfo.browsers || {}).zen
                            Label { text: I18n.tr("Não instalado")
                                font.pixelSize: 11; color: Theme.textVariant
                                Layout.fillWidth: true }
                            SiriusButton { primary: true
                                text: root.browserBusy === "zen"
                                    ? I18n.tr("Baixando…") : I18n.tr("Instalar")
                                enabledBtn: root.browserBusy === ""
                                onTapped: root.browserInstall("zen") } }
                        ToggleRow { title: I18n.tr("Chromium dinâmico (tema gerado)")
                            sub: I18n.tr("Tema gerado em ~/.local/share/sirius-shell/chromium-theme — carregue uma vez em chrome://extensions (modo desenvolvedor). Atualiza ao reabrir o navegador.")
                            on: Config.sysChromiumDynamic
                            onTapped: { const v = !Config.sysChromiumDynamic
                                Config.sysSet("sysChromiumDynamic", v, ["browser-theme", "chromium", (v ? "on" : "off")]) } }
                        RowLayout { Layout.fillWidth: true; spacing: 12
                            visible: !(root.sysInfo.browsers || {}).chromium
                            Label { text: I18n.tr("Não instalado")
                                font.pixelSize: 11; color: Theme.textVariant
                                Layout.fillWidth: true }
                            SiriusButton { primary: true
                                text: root.browserBusy === "chromium"
                                    ? I18n.tr("Baixando…") : I18n.tr("Instalar")
                                enabledBtn: root.browserBusy === ""
                                onTapped: root.browserInstall("chromium") } }
                        Label { visible: root.browserMsg !== ""
                            text: root.browserMsg
                            font.pixelSize: 11; color: Theme.textVariant
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        ChoiceRow { title: I18n.tr("Tema do Spotify"); current: Config.sysSpicetifyTheme
                            model: [{id:"sirius",name:"Sirius Editorial"}]
                            onSelected: id => Config.sysSet("sysSpicetifyTheme", id, ["spicetify-theme"]) }
                        Label { text: I18n.tr("Sirius Editorial é minimalista, só CSS e segue a paleta da Sirius. Aplicar reinicia o Spotify.")
                            font.pixelSize: 11; color: Theme.textVariant; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        ColumnLayout { visible: Config.sysSpicetifyTheme === "sirius"
                            Layout.fillWidth: true; spacing: 12
                            ToggleRow { title: I18n.tr("Seguir paleta da Sirius")
                                sub: I18n.tr("Wallpaper, preset ou cores próprias. Trocar o wallpaper regenera a paleta sem reiniciar o Spotify.")
                                on: Config.sysSpicetifyFollow
                                onTapped: Config.sysSet("sysSpicetifyFollow", !Config.sysSpicetifyFollow, ["spicetify-theme"]) }
                            ChoiceRow { title: I18n.tr("Densidade"); current: Config.sysSpicetifyStyle
                                model: [{id:"editorial",name:I18n.tr("Editorial")},{id:"compacto",name:I18n.tr("Compacto")},{id:"arejado",name:I18n.tr("Arejado")}]
                                onSelected: id => Config.sysSet("sysSpicetifyStyle", id, ["spicetify-theme"]) }
                            ChoiceRow { title: I18n.tr("Cantos"); current: Config.sysSpicetifyCorners
                                model: [{id:"suaves",name:I18n.tr("Suaves")},{id:"retos",name:I18n.tr("Retos")}]
                                onSelected: id => Config.sysSet("sysSpicetifyCorners", id, ["spicetify-theme"]) }
                            ChoiceRow { title: I18n.tr("Fonte"); current: Config.sysSpicetifyFont
                                model: [{id:"geist",name:"Geist"},{id:"inter",name:"Inter"},{id:"space-grotesk",name:"Space Grotesk"}]
                                onSelected: id => Config.sysSet("sysSpicetifyFont", id, ["spicetify-theme"]) }
                            ToggleRow { title: I18n.tr("Ocultar extras")
                                sub: I18n.tr("Esconde podcasts, vídeos e feed de amigos quando o Spotify mostra.")
                                on: Config.sysSpicetifyHideExtras
                                onTapped: Config.sysSet("sysSpicetifyHideExtras", !Config.sysSpicetifyHideExtras, ["spicetify-theme"]) }
                        }
                    }
                    Card {
                        RowLayout { Layout.fillWidth: true
                            Label { text: I18n.tr("Catálogo de ícones pra baixar")
                                font.pixelSize: 13; font.weight: Font.Medium
                                Layout.fillWidth: true }
                            Label { text: root.catalogMsg; visible: text !== ""
                                font.pixelSize: 11; color: Theme.primary } }
                        Repeater { model: root.iconCatalog
                            Rectangle { required property var modelData
                                Layout.fillWidth: true; radius: Design.radiusMd
                                color: Design.veil(0.04)
                                implicitHeight: iconRow.implicitHeight + 20
                                RowLayout { id: iconRow; anchors.fill: parent
                                    anchors.margins: 10; spacing: 12
                                    ColumnLayout { Layout.fillWidth: true; spacing: 2
                                        Label { text: modelData.name; font.pixelSize: 13
                                            font.weight: Font.Medium }
                                        Label { text: modelData.desc
                                                + (modelData.installed
                                                    ? " · " + I18n.tr("instalado") : "")
                                            font.pixelSize: 11; color: Theme.textVariant } }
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
                            font.pixelSize: 11; color: Theme.textVariant
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    Card {
                        Label { text: I18n.tr("Apps padrão"); font.pixelSize: 13; font.weight: Font.Medium }
                        ChoiceRow { title: I18n.tr("Navegador"); current: Config.sysDefaultBrowser
                            model: [{id:"firefox.desktop",name:I18n.tr("Firefox")}]
                            onSelected: id => Config.sysSet("sysDefaultBrowser", id, ["default-app","browser",id]) }
                        ChoiceRow { title: I18n.tr("Terminal"); current: Config.sysDefaultTerminal
                            model: root.termData.emulators.filter(e => e.installed)
                                .map(e => ({ id: e.desktop, name: e.name }))
                            onSelected: id => {
                                const emu = root.termData.emulators
                                    .find(e => e.desktop === id)
                                if (emu) root.termRun(["emulator-default",
                                    emu.id], "emu-" + emu.id,
                                    "emudefault:" + emu.id + ":" + id) } }
                        ChoiceRow { title: I18n.tr("Arquivos"); current: Config.sysDefaultFiles
                            model: [{id:"org.gnome.Nautilus.desktop",name:I18n.tr("Nautilus")}]
                            onSelected: id => Config.sysSet("sysDefaultFiles", id, ["default-app","files",id]) }
                        ChoiceRow { title: I18n.tr("Editor de texto"); current: Config.sysDefaultEditor
                            model: [{id:"micro.desktop",name:"micro"},{id:"org.neovim.nvim.desktop",name:I18n.tr("Neovim")}]
                            onSelected: id => Config.sysSet("sysDefaultEditor", id, ["default-app","editor",id]) }
                        ChoiceRow { title: I18n.tr("Player"); current: Config.sysDefaultPlayer
                            model: [{id:"mpv.desktop",name:"mpv"}]
                            onSelected: id => Config.sysSet("sysDefaultPlayer", id, ["default-app","player",id]) }
                        ChoiceRow { title: I18n.tr("Imagens"); current: Config.sysDefaultImage
                            model: [{id:"imv.desktop",name:"imv"}]
                            onSelected: id => Config.sysSet("sysDefaultImage", id, ["default-app","image",id]) }
                        Label { text: I18n.tr("Só lista o que está instalado. O terminal padrão vale pro Super+Q e pra shell; mais opções e downloads na seção Terminal.")
                            font.pixelSize: 11; color: Theme.textVariant; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                }

                Section { sid: "programacao"; title: I18n.tr("Programação")
                    Card {
                        ChoiceRow { title: I18n.tr("Editor padrão"); current: Config.sysDefaultEditor
                            model: [{id:"micro.desktop",name:"micro"},{id:"org.neovim.nvim.desktop",name:I18n.tr("Neovim")}]
                            onSelected: id => Config.sysSet("sysDefaultEditor", id, ["default-app","editor",id]) }
                        ChoiceRow { title: I18n.tr("Fonte mono do sistema"); current: Config.sysMonoFont
                            model: root.fontData.installed.filter(f => f.mono)
                                .map(f => ({ id: f.family, name: f.family }))
                            onSelected: id => Config.sysSet("sysMonoFont", id, ["gtk","mono",id + " 11"]) }
                    }
                    Card {
                        ToggleRow { title: I18n.tr("Neovim transparente")
                            sub: I18n.tr(I18n.tr("Fundo none via lua/sirius-managed.lua, sem mexer no tema."))
                            on: Config.sysNvimTransparent
                            onTapped: { const v = !Config.sysNvimTransparent
                                Config.sysSet("sysNvimTransparent", v, ["nvim-transparent", (v ? "on" : "off")]) } }
                        Label { text: I18n.tr("Git: ") + ((root.sysInfo.gitName || I18n.tr("sem nome")) + " <" + (root.sysInfo.gitEmail || I18n.tr("sem email")) + ">")
                            font.pixelSize: 12; color: Theme.textVariant; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        Label { text: I18n.tr("Nome/email do git são só leitura aqui, pra não trocar identidade sem querer.")
                            font.pixelSize: 11; color: Theme.textVariant; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                }

                Section { sid: "musica"; title: I18n.tr("Produção Musical")
                    Card {
                        ChoiceRow { title: I18n.tr("DAW padrão"); current: Config.sysDaw
                            model: [{id:"waveform14.desktop",name:I18n.tr("Waveform 14")},{id:"ardour9.desktop",name:I18n.tr("Ardour 9")}]
                            onSelected: id => Config.set("sysDaw", id) }
                        // Consumidor real do sysDaw: abre a DAW escolhida
                        // pelo mesmo lancamento do launcher/dock. Sem a
                        // DAW instalada, o botao desabilita em vez de fingir.
                        SiriusButton { text: I18n.tr("Abrir DAW padrão")
                            enabledBtn: !!DesktopEntries.byId(Config.sysDaw)
                            onTapped: Config.launchApp(DesktopEntries.byId(Config.sysDaw)) }
                        ChoiceRow { title: I18n.tr("Sample rate (PipeWire)"); current: String(Config.sysSampleRate)
                            model: [{id:"44100",name:I18n.tr("44.1 kHz")},{id:"48000",name:I18n.tr("48 kHz")},{id:"96000",name:I18n.tr("96 kHz")}]
                            onSelected: id => Config.sysSet("sysSampleRate", parseInt(id),
                                ["pipewire", id, String(Config.sysQuantum)]) }
                        ChoiceRow { title: I18n.tr("Buffer / quantum"); current: String(Config.sysQuantum)
                            model: [{id:"128",name:"128"},{id:"256",name:"256"},{id:"512",name:"512"},
                                    {id:"1024",name:"1024"},{id:"2048",name:"2048"}]
                            onSelected: id => Config.sysSet("sysQuantum", parseInt(id),
                                ["pipewire", String(Config.sysSampleRate), id]) }
                        Label { text: I18n.tr("Buffer aplica na hora (force-quantum). Sample rate persiste em pipewire.conf.d e vale no próximo login do PipeWire. Buffer menor = menos latência, mais CPU.")
                            font.pixelSize: 11; color: Theme.textVariant; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        Label { text: I18n.tr("Saída atual: ") + (root.sysInfo.sink || "—")
                            font.pixelSize: 12; color: Theme.textVariant; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        Label { text: I18n.tr("Plugins: ") + (root.sysInfo.pluginPaths || []).join("  ·  ")
                            font.pixelSize: 12; color: Theme.textVariant; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                }

                Section { sid: "otimizacoes"; title: I18n.tr("Otimizações")
                    Card {
                        ChoiceRow { title: I18n.tr("Perfil"); current: Config.sysPerfProfile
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
                        ToggleRow { title: I18n.tr("Animações do Hyprland"); on: Config.sysHyprAnimations
                            onTapped: Config.sysSet("sysHyprAnimations", !Config.sysHyprAnimations, ["apply-hypr"]) }
                        ToggleRow { title: I18n.tr("Tearing (allow_tearing)")
                            sub: I18n.tr(I18n.tr("Menos latência em fullscreen, pode rasgar a imagem. TV 60Hz: ganho pequeno."))
                            on: Config.sysTearing
                            onTapped: Config.sysSet("sysTearing", !Config.sysTearing, ["apply-hypr"]) }
                    }
                    Card {
                        Label { text: I18n.tr("Memória: ") + (root.sysInfo.mem || "—")
                            font.pixelSize: 12; color: Theme.textVariant; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        Label { text: "zram: " + (root.sysInfo.zram || "—") + I18n.tr(" (tamanho, dados, comprimido)")
                            font.pixelSize: 12; color: Theme.textVariant; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        Label { text: I18n.tr("Governor da CPU: ") + (root.sysInfo.governor || "—") + I18n.tr(" (trocar pede sudo, fica manual)")
                            font.pixelSize: 12; color: Theme.textVariant; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                }

                Section { sid: "tela"; title: I18n.tr("Tela")
                    Card {
                        ChoiceRow { title: I18n.tr("Resolução / taxa (HDMI-A-1)"); current: Config.sysMonitorMode
                            model: [{id:"1920x1080@60",name:I18n.tr("1080p 60")},{id:"1920x1080@50",name:I18n.tr("1080p 50")},
                                    {id:"1920x1080@30",name:I18n.tr("1080p 30")},{id:"1280x720@60",name:I18n.tr("720p 60")}]
                            onSelected: id => Config.sysSet("sysMonitorMode", id,
                                ["monitor", id, String(Config.sysMonitorScale), String(Config.sysMonitorTransform)]) }
                        ChoiceRow { title: I18n.tr("Escala"); current: String(Config.sysMonitorScale)
                            model: [{id:"1",name:"100%"},{id:"1.25",name:"125%"},{id:"1.5",name:"150%"},{id:"2",name:"200%"}]
                            onSelected: id => Config.sysSet("sysMonitorScale", parseFloat(id),
                                ["monitor", Config.sysMonitorMode, id, String(Config.sysMonitorTransform)]) }
                        ChoiceRow { title: I18n.tr("Rotação"); current: String(Config.sysMonitorTransform)
                            model: [{id:"0",name:I18n.tr("Normal")},{id:"1",name:"90°"},{id:"2",name:"180°"},{id:"3",name:"270°"}]
                            onSelected: id => Config.sysSet("sysMonitorTransform", parseInt(id),
                                ["monitor", Config.sysMonitorMode, String(Config.sysMonitorScale), id]) }
                        Label { text: I18n.tr("Aplica na hora via hyprctl. Não persiste no hyprland.lua — reboot volta pra 1080p60 escala 1.")
                            font.pixelSize: 11; color: Theme.textVariant; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    Card {
                        ToggleRow { title: I18n.tr("Luz noturna (hyprsunset)"); on: Config.sysNightLight
                            onTapped: { const v = !Config.sysNightLight
                                Config.sysSet("sysNightLight", v,
                                    ["nightlight", (v ? "on" : "off"), String(Config.sysNightTemp)]) } }
                        SliderRow { title: I18n.tr("Temperatura"); min: 2500; max: 6500; step: 100; unit: " K"
                            value: Config.sysNightTemp
                            onChanged: v => { Config.set("sysNightTemp", Math.round(v))
                                if (Config.sysNightLight)
                                    Config.sysRun(["nightlight", "on", String(Math.round(v))]) } }
                    }
                }



                Section { sid: "captura"; title: I18n.tr("Captura")
                    Card {
                        Label { text: I18n.tr("Pasta de destino")
                            font.pixelSize: 13; font.weight: Font.Medium }
                        Label { text: I18n.tr("Vazia usa a pasta de imagens do sistema (XDG) + Screenshots. Preenchida é a pasta exata.")
                            font.pixelSize: 11; color: Theme.textVariant
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        RowLayout { Layout.fillWidth: true; spacing: 8
                            Rectangle { Layout.fillWidth: true; height: 34; radius: 10; color: Design.inset
                                TextInput { id: captureDirInput; anchors.fill: parent
                                    anchors.leftMargin: 10; anchors.rightMargin: 10
                                    verticalAlignment: TextInput.AlignVCenter; clip: true
                                    color: Theme.textColor; font.pixelSize: 12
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
                            font.pixelSize: 11; color: Theme.textVariant
                            elide: Text.ElideMiddle; Layout.fillWidth: true }
                        ChoiceRow { title: I18n.tr("Formato da imagem"); current: Config.captureFormat
                            model: [{id:"png",name:"PNG"},{id:"jpeg",name:"JPEG"},{id:"ppm",name:"PPM"}]
                            onSelected: id => Config.set("captureFormat", id) }
                        ToggleRow { title: I18n.tr("Copiar ao capturar")
                            sub: I18n.tr("A imagem vai pra área de transferência junto com o arquivo.")
                            on: Config.captureCopy
                            onTapped: Config.set("captureCopy", !Config.captureCopy) }
                        ToggleRow { title: I18n.tr("Anotar direto no satty")
                            sub: I18n.tr("Toda captura abre no satty pra anotar.")
                            on: Config.captureAnnotate
                            onTapped: Config.set("captureAnnotate", !Config.captureAnnotate) }
                        ToggleRow { title: I18n.tr("Flash ao capturar")
                            on: Config.captureFlash
                            onTapped: Config.set("captureFlash", !Config.captureFlash) }
                        ToggleRow { title: I18n.tr("Som ao capturar")
                            on: Config.captureSound
                            onTapped: Config.set("captureSound", !Config.captureSound) }
                        ToggleRow { title: I18n.tr("Gravar com áudio")
                            sub: I18n.tr("A gravação de tela inclui o áudio do sistema.")
                            on: Config.captureRecordAudio
                            onTapped: Config.set("captureRecordAudio", !Config.captureRecordAudio) }
                    }
                    Card {
                        Label { text: I18n.tr("Testar agora")
                            font.pixelSize: 13; font.weight: Font.Medium }
                        Flow { Layout.fillWidth: true; spacing: 8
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
                            font.pixelSize: 11; color: Theme.textVariant }
                    }
                    Card {
                        Label { text: I18n.tr("Ferramentas")
                            font.pixelSize: 13; font.weight: Font.Medium }
                        Repeater { model: [
                                {id:"grim", sub:I18n.tr("Captura a imagem (obrigatório)")},
                                {id:"wl-copy", sub:I18n.tr("Copia pra área de transferência")},
                                {id:"satty", sub:I18n.tr("Anotação da captura")},
                                {id:"wf-recorder", sub:I18n.tr("Gravação de tela")}]
                            RowLayout { required property var modelData
                                Layout.fillWidth: true; spacing: 10
                                ColumnLayout { Layout.fillWidth: true; spacing: 1
                                    Label { text: modelData.id; font.pixelSize: 13
                                        font.weight: Font.Medium }
                                    Label { text: modelData.sub; font.pixelSize: 11
                                        color: Theme.textVariant } }
                                Label { text: root.captureTools[modelData.id]
                                        ? I18n.tr("Instalado") : I18n.tr("Não instalado")
                                    font.pixelSize: 11; color: Theme.textVariant }
                                SiriusButton { text: I18n.tr("Instalar")
                                    visible: !root.captureTools[modelData.id]
                                    onTapped: root.captureInstall(modelData.id) }
                            } }
                    }
                }

                Section { sid: "atalhos"; title: I18n.tr("Atalhos")
                    Card {
                        Label { text: I18n.tr("Clique num atalho e pressione a combinação. Esc cancela, Backspace limpa. Combo em conflito não é aplicado — ou usa Substituir pra desativar a antiga (restaurável) e ficar com a da Sirius.")
                            font.pixelSize: 11; color: Theme.textVariant
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        Repeater { model: root.keybindActions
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
                        ToggleRow { title: I18n.tr("Restaurar atalhos padrão"); on: false
                            onTapped: {
                                const defaults = { launcher:"SUPER+SPACE", overview:"SUPER+TAB",
                                    panel:"SUPER+SHIFT+SPACE", notifications:"SUPER+SHIFT+N",
                                    settings:"SUPER+SHIFT+X", lock:"SUPER+L",
                                    caffeine:"SUPER+SHIFT+C", dock:"SUPER+SHIFT+D",
                                    analyzer:"SUPER+SHIFT+A" }
                                for (const k in defaults) Config.setKeybind(k, defaults[k])
                                keybindRefresh.restart() } }
                    }
                    Card {
                        Label { text: I18n.tr("Atalhos do Hyprland"); font.pixelSize: 13; font.weight: Font.Medium }
                        Label { text: I18n.tr("Lidos de ~/.dotfiles/hypr/keybinds.lua — somente leitura, igual ao menu Super+H.")
                            font.pixelSize: 11; color: Theme.textVariant
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        Rectangle { Layout.fillWidth: true; height: 38; radius: 12; color: Design.inset
                            TextInput { id: hyprSearch; anchors.fill: parent
                                anchors.leftMargin: 12; anchors.rightMargin: 12
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.textColor; font.family: Config.fontFamily; font.pixelSize: 13
                                onTextChanged: root.keybindQuery = text.trim()
                                Label { anchors.verticalCenter: parent.verticalCenter
                                    visible: hyprSearch.text === ""
                                    text: I18n.tr("Buscar atalho ou ação…"); color: Theme.textVariant } } }
                        Repeater { model: root.filteredHyprBinds
                            RowLayout { required property var modelData
                                Layout.fillWidth: true; spacing: 12
                                Label { text: modelData.combo; font.pixelSize: 12
                                    font.family: "JetBrainsMono Nerd Font"
                                    Layout.preferredWidth: 210 }
                                Label { text: modelData.action + (modelData.disabled ? " · " + I18n.tr("desativado pela Sirius") : ""); font.pixelSize: 12
                                    color: Theme.textVariant; elide: Text.ElideRight
                                    Layout.fillWidth: true } } }
                        Label { visible: root.filteredHyprBinds.length === 0
                            text: I18n.tr("Nenhum atalho encontrado.")
                            font.pixelSize: 11; color: Theme.textVariant }
                    }
                }

                Section { sid: "moon"; title: "Moon"
                    MoonConfig { }
                }

                Section { sid: "sistema"; title: I18n.tr("Sistema")
                    Card {
                        ToggleRow { title: I18n.tr("Não perturbe"); on: Config.dnd
                            onTapped: Config.set("dnd", !Config.dnd) }
                        ToggleRow { title: I18n.tr("Cafeína"); sub: I18n.tr("Segura idle e suspensão enquanto ativa.")
                            on: Caffeine.active; onTapped: Caffeine.toggle() }
                        ToggleRow { title: I18n.tr("Servidor de notificações da Sirius")
                            sub: I18n.tr("A Sirius recebe as notificações do sistema.")
                            on: Config.notificationsEnabled
                            onTapped: Config.set("notificationsEnabled", !Config.notificationsEnabled) }
                        ChoiceRow { title: I18n.tr("Posição das notificações"); current: Config.notifPosition
                            model: [{id:"top-right",name:I18n.tr("Superior direita")},
                                    {id:"top-left",name:I18n.tr("Superior esquerda")},
                                    {id:"bottom-right",name:I18n.tr("Inferior direita")},
                                    {id:"bottom-left",name:I18n.tr("Inferior esquerda")}]
                            onSelected: id => Config.set("notifPosition", id) }
                        SliderRow { title: I18n.tr("Tempo na tela"); min: 0; max: 15; step: 1; unit: " s"
                            value: Config.notifTimeout
                            onChanged: v => Config.set("notifTimeout", Math.round(v)) }
                        Label { text: I18n.tr("0 = fica até clicar. Vale pros toasts; a central continua no topo.")
                            font.pixelSize: 11; color: Theme.textVariant; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    Card {
                        ToggleRow { title: I18n.tr("Boas-vindas")
                            sub: I18n.tr("Refazer a configuração inicial: idioma, aparência, barra, dock, terminal, teclado e Moon.")
                            on: false
                            onTapped: root.welcomeRequested() }
                    }
                    Card {
                        Label { text: I18n.tr("Atalhos"); font.pixelSize: 13; font.weight: Font.Medium }
                        Label { text: I18n.tr("Editáveis em Configurações → Atalhos.")
                            font.pixelSize: 11; color: Theme.textVariant; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                    Card {
                        Label { text: I18n.tr("Suas configurações"); font.pixelSize: 13; font.weight: Font.Medium }
                        ToggleRow { title: I18n.tr("Exportar backup")
                            sub: I18n.tr("Copia o settings.json pra ~/Documentos com a data no nome.")
                            on: false
                            onTapped: Quickshell.execDetached(["sh", "-c",
                                "mkdir -p ~/Documentos && cp " + Quickshell.shellDir
                                + "/config/settings.json ~/Documentos/sirius-settings-$(date +%Y%m%d-%H%M).json"]) }
                        ToggleRow { title: I18n.tr("Importar backup")
                            sub: I18n.tr("Escolhe um settings.json exportado e aplica na hora.")
                            on: false
                            onTapped: importPicker.running = true }
                        Label { text: root.importMsg; visible: text !== ""
                            font.pixelSize: 12; color: Theme.primary
                            wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        ToggleRow { title: I18n.tr("Abrir pasta da Sirius")
                            sub: Quickshell.shellDir
                            on: false
                            onTapped: Quickshell.execDetached(
                                ["xdg-open", Quickshell.shellDir]) }
                        ToggleRow { title: root.resetConfirm
                                ? I18n.tr("Toque de novo pra confirmar o reset")
                                : I18n.tr("Restaurar padrões")
                            sub: I18n.tr("Apaga o settings.json e o backup e recarrega a Sirius nos padrões. Não dá pra desfazer.")
                            on: false
                            onTapped: {
                                if (root.resetConfirm) Config.resetToDefaults()
                                else { root.resetConfirm = true
                                    resetConfirmTimer.restart() } } }
                    }
                    Card {
                        ToggleRow { title: I18n.tr("Restaurar padrões visuais")
                            sub: I18n.tr("Tema wallpaper, barra no topo, dock na base, painéis e fonte padrão.")
                            on: false
                            onTapped: {
                                Config.set("themeSource", "wallpaper"); Config.set("barPosition", "top")
                                Config.set("barStyle", "capsulas"); Config.set("barStyleSettings", {})
                                Config.set("dockStyleSettings", {}); Config.set("animationStyle", "suave")
                                Config.set("analyzerModulesLeft", ["tp"])
                                Config.set("analyzerModulesRight", ["lufs"])
                                Config.set("barThickness", 46); Config.set("barMargin", 8)
                                Config.set("barSideMargin", 10); Config.set("barSpacing", 8)
                                Config.set("capsuleRadius", 17); Config.set("capsuleOpacity", 1)
                                Config.set("dockEnabled", true); Config.set("dockStyle", "mac")
                                Config.set("dockPosition", "bottom")
                                Config.set("dockIconSize", 38); Config.set("dockMagnification", 0.55)
                                Config.set("panelOpacity", 0.72); Config.set("panelRadius", 24)
                                Config.set("panelBlur", true); Config.set("fontFamily", "Geist")
                                Config.set("fontScale", 1); Config.set("analyzerColorMode", "minimeters")
                                Config.set("analyzerWidth", 380); Config.set("analyzerMeters", true)
                                Config.set("analyzerFps", 60); Config.set("analyzerBands", 96)
                                Config.set("analyzerSmoothing", 55); Config.set("analyzerGain", 100)
                                Config.set("analyzerAgc", true); Config.set("analyzerPeakHold", true)
                                Config.set("analyzerScale", "db42"); Config.set("analyzerBackground", "automatico")
                                Config.set("analyzerBgOpacity", 100); Config.set("analyzerLowFreq", 20)
                                Config.set("analyzerHighFreq", 20000); Config.set("analyzerStyle", "espectro")
                                Config.set("widgetVisibility", {})
                                Config.set("widgetOrder", ["media","tray","privacy","network","audio",
                                    "clipboard","battery","notifications","moon","clock","caffeine","session"])
                            } }
                    }
                }
                Item { Layout.preferredHeight: 8 }
            }
        }
}
