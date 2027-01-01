import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Effects
import "../../theme"
import "../../config"
import "../../components"
import "../../services"
import "../../config/barlayout.js" as BarLayout
import "../../config/widgetopts.js" as WidgetOpts
import "../launcher"
import "../notifications"
import "../powermenu"
import "../panel"
import "../overview"
import "../welcome"
import "../taskmanager"
import "../capture"
import "../wallpaper"
// Barra NO TOPO em capsulas individuais (componente Capsule unico,
// altura derivada da thickness). Acoes por gesto vem do settings.json.
PanelWindow {
    id: root
    // Multi-monitor: uma barra por tela (Variants no shell.qml).
    // So a do monitor primario hospeda paineis, IPC, atalhos e
    // processos; as outras sao superficie e roteiam o clique.
    property var screenOverride: null
    property bool hostPanels: true
    screen: screenOverride
    anchors.top: Config.barPosition !== "bottom"
    anchors.bottom: Config.barPosition === "bottom"
    anchors.left: true; anchors.right: true
    // Com autohide a janela encosta na borda (margem zero) pra
    // faixa de revelacao de 3px funcionar; a margem vira respiro
    // interno do conteudo e a barra fica no mesmo lugar.
    margins.top: Config.barAutohide !== "off" ? 0 : Config.barOpt("margin")
    margins.bottom: Config.barAutohide !== "off" ? 0 : Config.barOpt("margin")
    margins.left: Config.barOpt("sideMargin"); margins.right: Config.barOpt("sideMargin")
    // Fullscreen de verdade (video, jogo) esconde a barra inteira e
    // libera o espaco exclusivo. Estado vem do toplevel Wayland
    // (evento, sem polling); maximizada nao e fullscreen e nao
    // esconde. Limitado ao monitor desta janela via t.screens.
    readonly property bool fullscreenActive: {
        const tops = ToplevelManager.toplevels.values || []
        for (const t of tops) {
            if (!t || !t.fullscreen) continue
            const scr = t.screens || []
            if (scr.length === 0 || scr.indexOf(root.screen) >= 0)
                return true
        }
        return false
    }
    readonly property bool barHidden: fullscreenActive
    onFullscreenActiveChanged: if (fullscreenActive) closeOthers("")
    // Ao esconder (fullscreen), primeiro fade/slide da
    // barra; so depois a janela encolhe. Ao voltar, expande e o
    // conteudo entra animado.
    property bool barCollapsed: false
    onBarHiddenChanged: {
        if (barHidden) collapseTimer.restart()
        else { collapseTimer.stop(); barCollapsed = false }
    }
    Timer { id: collapseTimer; interval: Math.max(1, Motion.exit)
        onTriggered: if (root.barHidden) root.barCollapsed = true }
    // Janela mais alta que a barra pro tooltip caber abaixo da
    // capsula; mascara limita o clique ao conteudo, o resto atravessa.
    implicitHeight: barCollapsed ? 1
        : Config.barOpt("thickness") + Design.space48
            + (Config.barAutohide !== "off" ? Config.barOpt("margin") : 0)
    mask: Region { item: root.autoHidden ? edgeStrip : barContent }
    // Espaco exclusivo: janelas nao ficam embaixo da barra, em
    // qualquer estilo. O compositor soma a margem ao exclusiveZone,
    // entao aqui vai so a espessura. Em fullscreen ninguem
    // reserva.
    // Com autohide/intellihide a barra sobrepoe ao revelar: nao
    // reserva espaco, senao cada hover empurraria as janelas.
    exclusiveZone: barHidden || Config.barAutohide !== "off"
        ? 0 : Config.barOpt("thickness")
    color: "transparent"
    WlrLayershell.namespace: Config.barBlurActive ? "sirius:bar" : "siriusnoblur:bar"
    IdleInhibitor { window: root
        enabled: Caffeine.active && root.hostPanels }
    Connections { target: Screens
        function onOpenRequested(name, screenName) {
            if (root.hostPanels) root.openOnly(name)
        } }
    Launcher { id: launcher; screenOverride: Screens.activeScreen
        onOpenSection: section => openOnly(section)
        onOpenBinds: openOnly("binds") }
    Notifications { id: notifications; serviceHost: root.hostPanels
        // Central unica: a aba do menu. centerOpen segue a aba
        // pra toast nao aparecer por cima do historico.
        centerOpen: panel.open && panel.tab === "notifications"
        onRequestOpenHistory: openOnly("notifications") }
    PowerMenu { id: powerMenu; screenOverride: Screens.activeScreen }
    // Superficies pesadas e raras nascem sob demanda e morrem
    // segundos depois de fechar: overview (previews screencopy),
    // tarefas (lista de processos), wallpaper (miniaturas) e
    // boas-vindas nao moram na RAM com a shell em repouso.
    property real overviewTriggerX: -1
    function ensureSurface(loader) {
        if (!loader.active) loader.active = true
        return loader.item
    }
    Loader { id: overviewLoader; active: false
        sourceComponent: Component { Overview {
            triggerX: root.overviewTriggerX } } }
    Loader { id: taskManagerLoader; active: false
        sourceComponent: Component { TaskManager {} } }
    Capture { id: capture }
    Loader { id: wallpaperPickerLoader; active: false
        sourceComponent: Component { WallpaperPicker {} } }
    Timer { interval: 4000
        running: overviewLoader.item && !overviewLoader.item.open
        onTriggered: { overviewLoader.active = false; gc() } }
    Timer { interval: 4000
        running: taskManagerLoader.item && !taskManagerLoader.item.open
        onTriggered: { taskManagerLoader.active = false; gc() } }
    Timer { interval: 4000
        running: wallpaperPickerLoader.item
            && !wallpaperPickerLoader.item.open
        onTriggered: { wallpaperPickerLoader.active = false; gc() } }
    Panel { id: panel; screenOverride: Screens.activeScreen; notifHistory: notifications.history
        // alias pro IPC: function panel() sombreia o id panel
        onClearNotifications: notifications.history = []
        onClearNotificationGroup: app => notifications.history =
            notifications.history.filter(h => h.app !== app)
        onOpenPlayerRequested: openOnly("player")
        onWelcomeRequested: openOnly("welcome") }
    Loader { id: welcomeLoader
        // Primeira execucao: nasce pra abrir sozinho; depois de
        // concluir/pular/dispensar, descarrega e so volta sob
        // demanda (Configuracoes ou IPC).
        active: root.hostPanels && !Config.welcomeDone
        sourceComponent: Component { Welcome {
            onOpenSettingsRequested: openOnly("settings") } } }
    Timer { interval: 4000
        running: welcomeLoader.item && !welcomeLoader.item.open
        onTriggered: { welcomeLoader.active = false; gc() } }
    // Um painel aberto por vez: abrir qualquer menu fecha os outros
    // (open=false dispara a animacao de saida de cada um).
    function closeOthers(except) {
        if (except !== "launcher") launcher.open = false
        if (except !== "powermenu") powerMenu.open = false
        if (except !== "panel") panel.open = false
        if (except !== "overview" && overviewLoader.item)
            overviewLoader.item.open = false
        if (except !== "welcome" && welcomeLoader.item)
            welcomeLoader.item.open = false
        if (except !== "tasks" && taskManagerLoader.item)
            taskManagerLoader.item.open = false
        if (except !== "wallpaper" && wallpaperPickerLoader.item)
            wallpaperPickerLoader.item.open = false
        if (except !== "player") PlayerState.close()
    }
    // Foco restaurado ao fechar a ultima superficie: janela que
    // nasce com painel aberto nao recebe foco, e ao fechar o
    // painel nenhuma janela fica ativa (Super+C fecha a ativa e
    // nao tinha alvo; digitar tambem ia pro vazio). Se ja houver
    // janela focada, o hypr.py nao rouba o foco.
    readonly property bool anySurfaceOpen: panel.open || launcher.open
        || powerMenu.open
        || (overviewLoader.item && overviewLoader.item.open)
        || (welcomeLoader.item && welcomeLoader.item.open)
        || (taskManagerLoader.item && taskManagerLoader.item.open)
        || (wallpaperPickerLoader.item && wallpaperPickerLoader.item.open)
        || PlayerState.open
    onAnySurfaceOpenChanged: {
        if (anySurfaceOpen) { revealed = true; hideTimer.stop() }
        else {
            if (hostPanels) focusRestoreTimer.restart()
            maybeHide()
        }
    }
    Timer { id: focusRestoreTimer; interval: 120
        onTriggered: Quickshell.execDetached(["python3",
            Quickshell.shellDir + "/scripts/hypr.py", "focus-top"]) }
    // Origem espacial (D7): centro da capsula clicada, consumido
    // uma vez; teclado/IPC abrem sem gatilho (centro-topo).
    property real pendingTriggerX: -1
    // Morfose entre superficies irmas: a barra e quem sabe o que
    // esta aberto e a geometria global de cada superficie. Trocar
    // painel <-> launcher <-> power <-> notificacoes interpola o
    // retangulo em vez de fechar uma e abrir outra. Player ja tem
    // a morfose propria a partir do analisador e nao entra aqui.
    readonly property string currentSurface:
        panel.open ? "panel" : launcher.open ? "launcher"
        : powerMenu.open ? "powermenu" : ""
    function surfaceRect(name) {
        const sw = root.screen ? root.screen.width : 1920
        const sh = root.screen ? root.screen.height : 1080
        const top = Design.surfaceTop
        const r = Config.panelRadius
        if (name === "panel") {
            const w = Math.min(Design.widthPanelHome, sw - Design.space24 * 2)
            return { x: Math.max(Design.surfaceSide, (sw - w) / 2), y: top,
                width: w, height: Math.min(820, sh - top - Design.space24),
                radius: r }
        }
        if (name === "launcher") {
            const w = Math.min(Design.widthLauncher, sw - Design.space24)
            return { x: Math.max(Design.surfaceSide, (sw - w) / 2), y: top,
                width: w, height: Math.min(580, sh - top - Design.space24),
                radius: r }
        }
        if (name === "powermenu") {
            const w = Math.min(Design.widthPower, sw - Design.space24 * 2)
            return { x: Math.max(Design.surfaceSide, (sw - w) / 2), y: top,
                width: w, height: 196, radius: r }
        }
        return null
    }
    function canonicalSurface(name, panelTabs) {
        if (panelTabs.includes(name)) return "panel"
        return name
    }
    function openOnly(name) {
        const actionMap = { "controlcenter": "home",
            "controlcenter-media": "media", "menu-network": "network",
            "menu-bluetooth": "bluetooth", "menu-audio": "audio",
            "menu-battery": "battery", "menu-system": "system",
            "menu-clipboard": "clipboard", "menu-privacy": "privacy",
            "menu-clock": "calendar", "overview": "overview",
            "workspace": "overview",
            // Secoes fundidas (auditoria de menus): nome antigo
            // continua abrindo a casa nova, sem quebrar atalho/IPC.
            "transparencia": "paineis", "animacoes": "paineis",
            "idioma": "sistema", "programacao": "terminal",
            "binds": "atalhos" }
        if (actionMap[name]) name = actionMap[name]
        const tx = pendingTriggerX; pendingTriggerX = -1
        panel.triggerX = tx; launcher.triggerX = tx
notifications.triggerX = tx
        powerMenu.triggerX = tx; root.overviewTriggerX = tx
        const panelTabs = ["home","media","audio","display","system","network","bluetooth","weather","calendar","notifications","clipboard","battery","privacy","settings","settings-tab","tema","barra","paineis","perfil","desktop","fonte","analisador","sons","terminal","aplicativos","musica","jogos","perfis","otimizacoes","tela","captura","sistema","atalhos","teclado"]
        const dest = canonicalSurface(name, panelTabs)
        const from = currentSurface
        // So morfoseia quando o destino vai ABRIR vindo de outra
        // superficie aberta. Toggle que fecha e abertura do zero
        // seguem a coreografia comum de cada superficie.
        if (from !== "" && from !== dest)
            SurfaceMorph.begin(from, dest, surfaceRect(from),
                surfaceRect(dest),
                root.screen ? root.screen.name : "")
        else if (from === dest)
            SurfaceMorph.cancel()
        closeOthers(panelTabs.includes(name) ? "panel" : name)
        // Modulo da barra clicado abre a propria superficie
        // compacta ancorada na capsula; teclado/IPC (sem
        // gatilho) e logo/settings abrem o menu completo.
        const moduleTabs = ["media","audio","system","network",
            "bluetooth","weather","calendar","notifications",
            "clipboard","battery","privacy"]
        if (tx >= 0 && moduleTabs.includes(name)) {
            panel.toggleModule(name)
            Sounds.panelSound(panel.open, tx,
                root.screen ? root.screen.width : 1920)
            return
        }
        switch (name) {
        case "startmenu": panel.toggle("home"); break
        case "launcher": launcher.toggle(); break
        case "powermenu": powerMenu.toggle(); break
        case "overview": ensureSurface(overviewLoader).toggle(); break
        case "settings": panel.toggle("settings"); break
        case "atalhos": panel.toggle("atalhos"); break
        case "notifications": panel.toggle("notifications"); break
        case "welcome": ensureSurface(welcomeLoader).toggle(); break
        case "tasks": ensureSurface(taskManagerLoader).toggle(); break
        case "wallpaper": ensureSurface(wallpaperPickerLoader).toggle(); break
        case "binds": panel.toggle("atalhos"); break
        case "player": PlayerState.toggle(); break
        default: panel.toggle(name); break
        }
        // Som espacial do modulo clicado (expressivo): abrir sobe,
        // fechar desce, panorama pela posicao na barra.
        Sounds.panelSound(currentSurface !== "" || panel.open
            || launcher.open
            || (overviewLoader.item && overviewLoader.item.open), tx,
            root.screen ? root.screen.width : 1920)
    }
    // GlobalShortcut/IpcHandler sem enabled nesta versao do Quickshell:
    // Loader so no monitor principal registra atalhos e IPC.
    Loader { active: root.hostPanels
        sourceComponent: Component { Item {
    GlobalShortcut { appid: "sirius"; name: "launcher"; description: I18n.tr("Sirius: launcher"); onPressed: openOnly("launcher") }
    GlobalShortcut { appid: "sirius"; name: "overview"; description: I18n.tr("Sirius: overview"); onPressed: openOnly("overview") }
    GlobalShortcut { appid: "sirius"; name: "panel"; description: I18n.tr("Sirius: menu central"); onPressed: openOnly("home") }
    GlobalShortcut { appid: "sirius"; name: "notifications"; description: I18n.tr("Sirius: notificações"); onPressed: openOnly("notifications") }
    GlobalShortcut { appid: "sirius"; name: "settings"; description: I18n.tr("Sirius: configurações"); onPressed: openOnly("settings") }
    GlobalShortcut { appid: "sirius"; name: "binds"; description: I18n.tr("Sirius: painel de atalhos"); onPressed: openOnly("binds") }
    GlobalShortcut { appid: "sirius"; name: "lock"; description: I18n.tr("Sirius: bloquear"); onPressed: runAction("lock") }
    GlobalShortcut { appid: "sirius"; name: "caffeine"; description: I18n.tr("Sirius: cafeína"); onPressed: Caffeine.toggle() }
    GlobalShortcut { appid: "sirius"; name: "tasks"; description: I18n.tr("Sirius: gerenciador de tarefas"); onPressed: openOnly("tasks") }
    GlobalShortcut { appid: "sirius"; name: "analyzer"; description: I18n.tr("Sirius: analisador"); onPressed: Config.set("analyzerEnabled", !Config.analyzerEnabled) }
    GlobalShortcut { appid: "sirius"; name: "captureFull"; description: I18n.tr("Sirius: captura tela cheia"); onPressed: { capture.full() } }
    GlobalShortcut { appid: "sirius"; name: "captureRegion"; description: I18n.tr("Sirius: captura região"); onPressed: { capture.region() } }
    GlobalShortcut { appid: "sirius"; name: "captureWindow"; description: I18n.tr("Sirius: captura janela"); onPressed: { capture.window() } }
    GlobalShortcut { appid: "sirius"; name: "captureAnnotate"; description: I18n.tr("Sirius: captura e anota"); onPressed: { capture.annotateFull() } }
    GlobalShortcut { appid: "sirius"; name: "captureRecord"; description: I18n.tr("Sirius: gravação de tela"); onPressed: { capture.recordToggle() } }
    GlobalShortcut { appid: "sirius"; name: "player"; description: I18n.tr("Sirius: player"); onPressed: openOnly("player") }
    GlobalShortcut { appid: "sirius"; name: "playPause"; description: I18n.tr("Sirius: tocar/pausar"); onPressed: runAction("play-pause") }
    GlobalShortcut { appid: "sirius"; name: "nextTrack"; description: I18n.tr("Sirius: próxima faixa"); onPressed: runAction("next") }
    GlobalShortcut { appid: "sirius"; name: "prevTrack"; description: I18n.tr("Sirius: faixa anterior"); onPressed: runAction("previous") }
    GlobalShortcut { appid: "sirius"; name: "wallpaper"; description: I18n.tr("Sirius: seletor de wallpaper"); onPressed: openOnly("wallpaper") }
    // Sem combo padrao: Super+B e Super+V podem ja estar em uso no Hyprland.
    // Proposta registrada no README da frente: SUPER+SHIFT+V, o usuario decide
    // em Configuracoes > Atalhos (conflito nunca e aplicado sozinho).
    GlobalShortcut { appid: "sirius"; name: "clipboard"; description: I18n.tr("Sirius: clipboard"); onPressed: openOnly("clipboard") }
    IpcHandler { target: "sirius"
        function launcher() { openOnly("launcher") }
        function controlcenter() { openOnly("home") }
        function notifications() { openOnly("notifications") }
        function powermenu() { openOnly("powermenu") }
        function overview() { openOnly("overview") }
        function tasks() { openOnly("tasks") }
        function wallpaper() { openOnly("wallpaper") }
        function player() { openOnly("player") }
        function captureFull() { capture.full() }
        function captureRegion() { capture.region() }
        function captureWindow() { capture.window() }
        function captureAnnotate() { capture.annotateFull() }
        function captureRecord() { capture.recordToggle() }
        function captureRecordRegion() { capture.recordRegion() }
        function settings() { openOnly("settings") }
        function welcome() { openOnly("welcome") }
        function welcomeStep(n: int) { closeOthers("welcome"); ensureSurface(welcomeLoader).show(n) }
        function welcomeClose() { if (welcomeLoader.item) welcomeLoader.item.dismiss() }
        function atalhos() { openOnly("atalhos") }
        function keybinds() { openOnly("atalhos") }
        function binds() { openOnly("binds") }
        function caffeine() { Caffeine.toggle() }
        function analyzer() { Config.set("analyzerEnabled", !Config.analyzerEnabled) }
        function lock() { runAction("lock") }
        function keybind(action: string, combo: string) { Config.setKeybind(action, combo) }
        function menu(name: string) { closeOthers("panel"); root.openOnly(name) }
        function panel(name: string) { closeOthers("panel"); root.openOnly(name) }
        function section(name: string) { closeOthers("panel"); root.openOnly(name) }
        function barStyle(id: string) { Config.setBarStyle(id) } }
    // Atalhos (Super+H): lista unica em Configuracoes > Atalhos.
    // IPC antigo continua valendo, abrindo a secao com busca.
    IpcHandler { target: "sirius-binds"
        function toggle() { openOnly("binds") }
        function open() { closeOthers("panel"); panel.show("atalhos") }
        function close() { if (panel.tab === "cfg:atalhos") panel.open = false } }
        } } }
    function runAction(action, widget) {
        switch (action) {
        case "launcher": openOnly("launcher"); break
        case "startmenu": openOnly("startmenu"); break
        case "controlcenter": openOnly("home"); break
        case "controlcenter-media": openOnly("media"); break
        case "notifications": openOnly("notifications"); break
        case "dnd": Config.set("dnd", !Config.dnd); break
        case "caffeine": Caffeine.toggle(); break
        case "powermenu": openOnly("powermenu"); break
        case "settings": openOnly("settings"); break
        case "atalhos": case "keybinds": openOnly("atalhos"); break
        case "binds": openOnly("binds"); break
        case "analyzer": Config.set("analyzerEnabled", !Config.analyzerEnabled); break
        case "lock": Quickshell.execDetached(["qs", "-c", "sirius-shell",
            "ipc", "call", "sirius-lock", "lock"]); break
        case "mute": if (sink && sink.audio) sink.audio.muted = !sink.audio.muted; break
        case "toggle-wifi": Quickshell.execDetached(["sh", "-c",
            "nmcli radio wifi | grep -q enabled && nmcli radio wifi off || nmcli radio wifi on"]); break
        case "menu-network": openOnly("network"); break
        case "menu-bluetooth": openOnly("bluetooth"); break
        case "menu-audio": openOnly("audio"); break
        case "menu-battery": openOnly("battery"); break
        case "menu-system": openOnly("system"); break
        case "menu-clipboard": openOnly("clipboard"); break
        case "menu-privacy": openOnly("privacy"); break
        case "menu-clock": openOnly("calendar"); break
        case "overview": case "workspace": openOnly("overview"); break
        case "tasks": openOnly("tasks"); break
        case "wallpaper": openOnly("wallpaper"); break
        case "capture-full": capture.full(); break
        case "capture-region": capture.region(); break
        case "capture-window": capture.window(); break
        case "capture-annotate": capture.annotateFull(); break
        case "capture-record": capture.recordToggle(); break
        case "player": openOnly("player"); break
        case "play-pause": if (player) player.togglePlaying(); break
        case "next": if (player) player.next(); break
        case "previous": if (player) player.previous(); break
        case "clipboard": Quickshell.execDetached(["python3",
            Quickshell.shellDir + "/scripts/clipboard.py", "copy-latest"]); break
        case "none": case "": break
        case "volume-up": case "volume-down":
            if (sink && sink.audio)
                sink.audio.volume = Math.max(0, Math.min(1,
                    sink.audio.volume
                    + (action === "volume-up" ? 0.05 : -0.05)))
            break
        case "workspace-next": case "workspace-prev": {
            const cur = root.focusedWsId > 0 ? root.focusedWsId : 1
            const target = Math.max(1, Math.min(10,
                cur + (action === "workspace-next" ? 1 : -1)))
            Quickshell.execDetached(["python3",
                Quickshell.shellDir + "/scripts/hypr.py",
                "workspace", String(target)])
            break }
        case "toggle-bluetooth": Quickshell.execDetached(["sh", "-c",
            "bluetoothctl show | grep -q 'Powered: yes' && bluetoothctl power off || bluetoothctl power on"]); break
        case "run-command": {
            // Comando proprio do widget (pagina de ajustes):
            // roda solto, como o clique de qualquer widget
            // declarativo. Sem comando gravado, nao faz nada.
            const cmd = widget
                ? String(Config.widgetOpt(widget, "clickCommand", ""))
                : ""
            if (cmd.trim() !== "")
                Quickshell.execDetached(["sh", "-c", cmd])
            break }
        }
    }
    property var lastCapsule: null
    // Ajustes por instancia (pagina de ajustes do widget):
    // cor e escala valem pra todos; o resto e por tipo.
    function wOpt(entry, key, fallback) {
        return Config.widgetOpt(entry.id || "", key, fallback)
    }
    function wScale(entry) {
        return WidgetOpts.widgetScale(root.wOpt(entry, "scale", 100))
    }
    function wFont(entry, base) {
        return Math.max(8, Math.round(base * root.wScale(entry)))
    }
    function wColor(entry, fallback) {
        const c = WidgetOpts.cleanColor(root.wOpt(entry, "color", ""))
        return c !== "" ? c : fallback
    }
    function dispatch(widget, gesture, item) {
        lastCapsule = item || null
        pendingTriggerX = item
            ? item.mapToItem(null, item.width / 2, 0).x
                + Config.barOpt("sideMargin")
            : -1
        Screens.noteActivity(root.screen ? root.screen.name : "")
        const action = Config.actionFor(widget, gesture)
        // Acao que abre superficie roteia pro monitor anfitriao;
        // acao local (volume, comando, workspace) roda aqui
        // mesmo, em qualquer monitor.
        const opens = ["launcher", "startmenu", "controlcenter",
            "controlcenter-media", "notifications", "powermenu",
            "settings", "atalhos", "keybinds", "binds",
            "menu-network", "menu-bluetooth", "menu-audio",
            "menu-battery", "menu-system", "menu-clipboard",
            "menu-privacy", "menu-clock", "overview", "workspace",
            "tasks", "wallpaper", "player"]
        if (root.hostPanels || opens.indexOf(action) < 0)
            runAction(action, widget)
        else Screens.requestOpen(action,
            root.screen ? root.screen.name : "")
    }
    function act(widget, mouse, item) {
        const g = mouse.button === Qt.RightButton ? "right"
            : mouse.button === Qt.MiddleButton ? "middle" : "left"
        dispatch(widget, g, item)
    }
    function wheelAct(widget, wheel, item) {
        if (!wheel.angleDelta || wheel.angleDelta.y === 0) return
        dispatch(widget,
            wheel.angleDelta.y > 0 ? "scrollUp" : "scrollDown", item)
    }
    // Coleta unica em services/BarStats: barra secundaria le os
    // mesmos numeros sem spawnar processo proprio.
    readonly property string networkName: BarStats.networkName
    readonly property string cpuInfo: BarStats.cpuInfo
    readonly property string ramInfo: BarStats.ramInfo
    readonly property real cpuPct: BarStats.cpuPct
    readonly property real ramPct: BarStats.ramPct
    readonly property string gpuInfo: BarStats.gpuInfo
    readonly property string batteryInfo: BarStats.batteryInfo
    readonly property var batteryDevice: BarStats.batteryBarDevice
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var player: PlayerService.player
    // Tray estavel: item registrado aparece, sempre. Esconder o
    // Spotify quando a capsula de midia surgia fazia o icone
    // "desaparecer" da barra com a musica tocando; duplicar com a
    // capsula e escolha de quem liga o widget de midia.
    readonly property bool trayHasVisible: SystemTray.items.values.length > 0

    // Layout efetivo deste monitor (proprio ou geral). Binding
    // reavalia quando barLayout/barLayoutsByScreen mudam, porque
    // layoutFor le as duas propriedades.
    readonly property var layout: Config.layoutFor(
        root.screen ? root.screen.name : "")
    // Visibilidade de cada instancia SEMPRE pela condicao-fonte,
    // nunca por cap.visible: em QML, visible lido e a
    // visibilidade EFETIVA (filho de pai invisivel le false) e
    // ilha que depende de filho cai pra false e nunca mais volta
    // (foi assim que a ilha de status sumiu uma vez).
    function anyTypeVisible(types) {
        for (const zone of ["left", "center", "right"])
            for (const e of root.layout[zone])
                if (types.includes(e.type) && root.entryVisible(e))
                    return true
        return false
    }
    function entryVisible(entry) {
        if (!entry || !entry.type) return false
        if (entry.type === "_appname") return true
        if (entry.type === "_filete")
            return root.anyTypeVisible(["tray", "recording"])
                && root.anyTypeVisible(["privacy", "network",
                    "bluetooth", "audio", "clipboard"])
        if (!Config.widgetVisible(entry.id)) return false
        switch (entry.type) {
        case "media": return root.player !== null
        case "tray": {
            const hidden = Config.widgetOpt(entry.id,
                "trayHidden", [])
            return SystemTray.items.values.some(it =>
                hidden.indexOf(String(it.id || it.title || "")) < 0) }
        case "battery": return BarStats.batteryHasAny
        case "recording": return capture.recording
        default: return true
        }
    }
    // Autohide/intellihide (desligado por padrao). Revela na
    // borda da tela, com o mouse sobre a barra, com painel aberto
    // ou gravando. Intellihide so some quando uma janela do
    // workspace ativo deste monitor invade a faixa da barra.
    readonly property string autohideMode: Config.barAutohide
    property bool revealed: true
    property bool barHovered: false
    readonly property bool autoHidden:
        autohideMode !== "off" && !revealed
    readonly property bool effectiveHidden: barHidden || autoHidden
    readonly property var barRect: {
        const sw = root.screen ? root.screen.width : 1920
        const sh = root.screen ? root.screen.height : 1080
        const w = (sw - Config.barOpt("sideMargin") * 2)
            * Math.max(30, Math.min(100, Config.barWidthPercent)) / 100
        const x = Config.barOpt("sideMargin")
            + (Config.barAlign === "left" ? 0
               : Config.barAlign === "right"
                 ? sw - Config.barOpt("sideMargin") * 2 - w
                 : (sw - Config.barOpt("sideMargin") * 2 - w) / 2)
        const y = Config.barPosition === "bottom"
            ? sh - Config.barOpt("margin") - Config.barOpt("thickness")
            : Config.barOpt("margin")
        return { x: x, y: y, w: w, h: Config.barOpt("thickness") }
    }
    readonly property bool intellihideBlocked:
        autohideMode === "intellihide" && BarLayout.windowOverlapsBar(
            BarStats.windows, root.screen ? root.screen.name : "",
            BarStats.activeWsByScreen[
                root.screen ? root.screen.name : ""],
            root.barRect)
    function maybeHide() {
        if (autohideMode === "off" || barHovered || anySurfaceOpen
                || capture.recording) {
            revealed = true; hideTimer.stop(); return
        }
        if (autohideMode === "intellihide" && !intellihideBlocked) {
            revealed = true; hideTimer.stop(); return
        }
        hideTimer.restart()
    }
    onBarHoveredChanged: if (barHovered) {
        revealed = true; hideTimer.stop()
    } else maybeHide()
    onAutohideModeChanged: { revealed = true; maybeHide() }
    onIntellihideBlockedChanged: maybeHide()
    Timer { id: hideTimer
        interval: Math.max(0, Config.barAutohideDelay)
        onTriggered: if (!root.barHovered
                && root.autohideMode !== "off"
                && !root.anySurfaceOpen && !capture.recording
                && (root.autohideMode === "autohide"
                    || root.intellihideBlocked))
            root.revealed = false }
    // Workspaces: atual pelo focusedWorkspace, ocupados pelas janelas
    // do Hyprland (toplevel.workspace) e pelos toplevels de cada
    // workspace. Sem refresh* no boot os modelos do Quickshell 0.3.2
    // podem nascer vazios e o destaque nunca aparece; depois do
    // refresh eles acompanham os eventos sozinhos.
    // Fonte confiavel: hyprctl JSON a 1 Hz. O modulo Hyprland do
    // Quickshell nao populava focusedWorkspace/workspaces nesta
    // maquina (sem destaque nenhum na barra), entao a barra le
    // direto do compositor, como o resto da shell faz com /proc.
    readonly property int focusedWsId: BarStats.focusedWsId
    readonly property var occupiedWs: BarStats.occupiedWs
    property var urgentWs: ({})
    Component.onCompleted: {
        Hyprland.refreshWorkspaces()
        Hyprland.refreshToplevels()
        maybeHide()
    }
    // Largura de ilha com guarda anti-NaN (ver Capsule.qml): sem isso,
    // um implicitWidth invalido some com a direita inteira em silencio.
    function groupWidth(row, island) {
        const w = row.implicitWidth
        return (isFinite(w) ? w : 0)
            + (island && Config.barStyle === "capsulas" ? 8 : 0)
    }
    // Vigia das zonas: se alguma fileira ficar sem largura/posicao
    // valida, registra e forca relayout. Instrumentacao minima
    // para a proxima ocorrencia ter evidencia.
    Timer { interval: 30000; running: true; repeat: true
        onTriggered: {
            if (root.effectiveHidden) return
            const rows = [leftZone, centerLeftZone,
                centerRightZone, rightZone]
            for (const row of rows) {
                if (!isFinite(row.width) || !isFinite(row.x)) {
                    console.warn("[sirius:bar] zona invalida:"
                        + " zone=" + row.zone
                        + " width=" + row.width + " x=" + row.x
                        + " tray=" + root.trayHasVisible
                        + " player=" + (root.player !== null))
                    row.visible = false; row.visible = true
                }
            }
        } }
    // Faixa de revelacao na borda da tela: com a barra escondida
    // pelo autohide, a mascara da janela e so esta faixa de 3px;
    // encostar o mouse nela revela a barra.
    Item {
        id: edgeStrip
        x: barContent.x; width: barContent.width; height: 3
        y: Config.barPosition === "bottom" ? parent.height - height : 0
        MouseArea { anchors.fill: parent; hoverEnabled: true
            onEntered: root.revealed = true
            onClicked: root.revealed = true }
    }
    Item {
        id: barContent
        // Largura menor que a tela com alinhamento: 100% (padrao)
        // e a barra de sempre, encostada nas margens laterais.
        width: parent.width
            * Math.max(30, Math.min(100, Config.barWidthPercent)) / 100
        x: Config.barAlign === "left" ? 0
            : Config.barAlign === "right" ? parent.width - width
            : (parent.width - width) / 2
        anchors.top: Config.barPosition !== "bottom" ? parent.top : undefined
        anchors.bottom: Config.barPosition === "bottom" ? parent.bottom : undefined
        // Com autohide a janela encosta na borda (margem zero) pra
        // faixa de revelacao funcionar; a margem vira respiro
        // interno e a barra fica no mesmo lugar de sempre.
        anchors.topMargin: root.autohideMode !== "off"
            ? Config.barOpt("margin") : 0
        anchors.bottomMargin: root.autohideMode !== "off"
            ? Config.barOpt("margin") : 0
        height: Config.barOpt("thickness")
        visible: !root.effectiveHidden || opacity > 0.01
        opacity: root.effectiveHidden ? 0 : 1
        // Slide pra fora da tela: embaixo o sinal inverte (exitShift
        // e negativo, pensado pra barra no topo).
        transform: Translate { y: root.effectiveHidden
            ? (Config.barPosition === "bottom" ? -Motion.exitShift
               : Motion.exitShift) : 0
            Behavior on y { NumberAnimation {
                duration: root.effectiveHidden ? Motion.exit : Motion.enter
                easing.type: root.effectiveHidden ? Motion.easeExit : Motion.easeReveal
                easing.overshoot: root.effectiveHidden ? 0 : Motion.overshoot } } }
        Behavior on opacity { NumberAnimation {
            duration: root.effectiveHidden ? Motion.exit : Motion.enter
            easing.type: root.effectiveHidden ? Motion.easeExit : Motion.easeOut } }
        HoverHandler { id: barHover
            onHoveredChanged: root.barHovered = hovered }
        // Fundo do estilo: faixa continua (solida/macos/gnome), pilula
        // flutuante unica, ou tres ilhas (esquerda/centro/direita).
        readonly property color barBg: Qt.rgba(Theme.capsuleColor.r,
            Theme.capsuleColor.g, Theme.capsuleColor.b, Config.barOpt("opacity"))
        Rectangle { anchors.fill: parent; z: -1
            visible: opacity > 0.01
            opacity: ["solida","macos","gnome","flutuante"].includes(Config.barStyle) ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
            radius: Config.barStyle === "flutuante" ? Config.barOpt("radius") : 0
            Behavior on radius { NumberAnimation { duration: Motion.content; easing.type: Motion.easeSettle } }
            color: parent.barBg
            Behavior on color { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } }
            Rectangle { anchors.left: parent.left; anchors.right: parent.right
                anchors.bottom: parent.bottom; height: 1; color: Design.hairline
                visible: opacity > 0.01
                opacity: Config.barStyle !== "flutuante" ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } } } }
        Rectangle { z: -1; visible: opacity > 0.01
            opacity: Config.barStyle === "ilhas" ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
            anchors.fill: leftZone; anchors.margins: -7
            radius: Config.barOpt("radius"); color: parent.barBg
            Behavior on color { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } } }
        Rectangle { z: -1; visible: opacity > 0.01
            opacity: Config.barStyle === "ilhas" ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
            anchors.fill: rightZone; anchors.margins: -7
            radius: Config.barOpt("radius"); color: parent.barBg
            Behavior on color { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } } }
        // Zonas do Lego: esquerda, centro (flanqueando o
        // analisador) e direita. Qualquer widget em qualquer zona,
        // duplicado quantas vezes a pessoa montar.
        BarZoneRow { id: leftZone; zone: "left"; entries: root.layout.left
            entryVisibleFn: root.entryVisible
            groupWidthFn: root.groupWidth
            componentForFn: root.componentFor
            anchors.left: parent.left
            // Ilha desenha 7px alem da zona; sem recuo a ponta sai
            // da janela da barra e o compositor corta o arredondado.
            anchors.leftMargin: Config.barStyle === "ilhas" ? 7 : 0
            anchors.verticalCenter: parent.verticalCenter }
        BarZoneRow { id: centerLeftZone; zone: "center"
            entryVisibleFn: root.entryVisible
            groupWidthFn: root.groupWidth
            componentForFn: root.componentFor
            entries: BarLayout.flankSplit(root.layout.center).left
            anchors.right: analyzerCap.left
            anchors.rightMargin: Config.barOpt("spacing")
            anchors.verticalCenter: parent.verticalCenter }
        Capsule {
            id: analyzerCap
            objectName: "analyzer"; tooltip: I18n.tr("Analisador"); island: Config.barStyle === "ilhas"
            // Quem desenha o fundo e a janela do analisador (preto/
            // tema/transparente + opacidade). Pintar a capsula aqui
            // por baixo fazia transparente e opacidade nao mudarem
            // nada na tela.
            bgOverride: "transparent"
            visible: Config.widgetVisible("analyzer") && Config.analyzerEnabled
                && opacity > 0.01
            opacity: { const t = Math.max(0, Math.min(1,
                    1 - PlayerState.morph / 0.06)); return t * t * (3 - 2 * t) }
            // Escondido, a largura colapsa e os widgets do centro
            // se encontram no meio da tela. Visivel, o analisador
            // fica travado no centro, como sempre.
            width: Config.widgetVisible("analyzer")
                && Config.analyzerEnabled
                ? Config.analyzerTotalWidth() : 0
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            onClicked: mouse => root.act("analyzer", mouse, this)
            onWheel: wheel => root.wheelAct("analyzer", wheel, this)
            Text { visible: opacity > 0.01
                opacity: Config.analyzerEnabled ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
                text: I18n.tr("analisador"); color: Design.faint; font.family: Config.fontFamily
                    font.pixelSize: Design.textSmall }
        }
        BarZoneRow { id: centerRightZone; zone: "center"
            entryVisibleFn: root.entryVisible
            groupWidthFn: root.groupWidth
            componentForFn: root.componentFor
            entries: BarLayout.flankSplit(root.layout.center).right
            anchors.left: analyzerCap.right
            anchors.leftMargin: Config.barOpt("spacing")
            anchors.verticalCenter: parent.verticalCenter }
        BarZoneRow { id: rightZone; zone: "right"; entries: root.layout.right
            entryVisibleFn: root.entryVisible
            groupWidthFn: root.groupWidth
            componentForFn: root.componentFor
            anchors.right: parent.right
            anchors.rightMargin: Config.barStyle === "ilhas" ? 7 : 0
            anchors.verticalCenter: parent.verticalCenter }
    }

    function componentFor(type) {
        const map = { logo: logoComp, workspaces: workspacesComp,
            system: systemComp, media: mediaComp,
            recording: recordingComp, tray: trayComp,
            privacy: privacyComp, network: networkComp,
            bluetooth: bluetoothComp, audio: audioComp,
            clipboard: clipboardComp, battery: batteryComp,
            notifications: notificationsComp, clock: clockComp,
            caffeine: caffeineComp, session: sessionComp,
            spacer: spacerComp, separator: separatorComp,
            text: textComp, command: commandComp, _appname: appnameComp,
            _filete: fileteComp }
        return map[type] || null
    }

    Component { id: logoComp
        Capsule { property var entry: ({})
            objectName: entry.id || "logo"
            tooltip: I18n.tr("Menu de início"); hoverScaleEnabled: false
            onClicked: mouse => root.act(entry.id || "logo", mouse, this)
            onWheel: wheel => root.wheelAct(entry.id || "logo", wheel, this)
            Item {
                width: Math.round(18 * root.wScale(entry))
                height: width
                readonly property bool tinted: Config.logoColorMode !== "original"
                    || root.wColor(entry, "") !== ""
                readonly property color tint: root.wColor(entry, "") !== ""
                    ? root.wColor(entry, "")
                    : Config.logoColorMode === "tema" ? Theme.primary
                    : Config.logoColorMode === "aleatoria" ? Config.logoRandomColor
                    : Config.logoColor
                Image { id: logoImg; anchors.fill: parent
                    source: Config.logoSource(Profile.effectiveLogo)
                    sourceSize.width: 36; sourceSize.height: 36
                    fillMode: Image.PreserveAspectFit
                    visible: opacity > 0.01; opacity: parent.tinted ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } } }
                MultiEffect { anchors.fill: parent; source: logoImg
                    visible: opacity > 0.01; opacity: parent.tinted ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
                    colorization: 1.0
                    colorizationColor: parent.tint
                    Behavior on colorizationColor { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } } } } } }
    // Workspaces: clique esquerdo num numero VAI pra ele,
    // nunca abre overview (overview e so o atalho Super+Tab).
    // A acao configuravel da capsula vale pros outros botoes e,
    // se a pessoa gravar uma acao de clique esquerdo, pro fundo
    // da capsula; o esquerdo no fundo sem acao gravada nao faz
    // nada, pra nao competir com o MouseArea de cada numero.
    // Estilo por instancia: pilula (padrao), numero ou ponto.
    Component { id: workspacesComp
        Capsule { id: wsCap; property var entry: ({})
            objectName: entry.id || "workspaces"
            readonly property string wsStyle: root.wOpt(entry, "wsStyle", "pill")
            readonly property int wsCount: Math.max(1, Math.min(10,
                Math.round(root.wOpt(entry, "wsCount", 10))))
            readonly property bool wsOnlyOccupied:
                root.wOpt(entry, "wsOnlyOccupied", false)
            onClicked: mouse => {
                if (mouse.button !== Qt.LeftButton
                        || Config.storedAction(entry.id || "workspaces",
                            "left") !== "")
                    root.act(entry.id || "workspaces", mouse, this)
            }
            onWheel: wheel => root.wheelAct(
                entry.id || "workspaces", wheel, this)
            Row { spacing: Design.space4
            Repeater { model: wsCap.wsCount
                Item { required property int index
                    readonly property int wsId: index + 1
                    readonly property bool active: root.focusedWsId === wsId
                    readonly property bool occupied: root.occupiedWs[wsId] === true
                    readonly property bool urgent: root.urgentWs[wsId] === true
                    readonly property string style:
                        wsCap.wsStyle
                    visible: !wsCap.wsOnlyOccupied
                        || active || occupied || urgent
                    // Largura por estado, animada (L3): ativo
                    // 46 pill primary, ocupado 30, vazio 22 faint.
                    // A pill ativa "viaja" ao trocar de workspace.
                    // Numero e ponto sao compactos e fixos.
                    width: Math.round((style === "dot"
                        ? (active ? 22 : 14)
                        : style === "number" ? 20
                        : active ? 46 : (occupied || urgent) ? 30 : 22)
                        * root.wScale(entry))
                    height: Math.round(22
                        * root.wScale(entry))
                    Behavior on width { NumberAnimation { duration: Motion.content
                        easing.type: Motion.easeSettle } }
                    Rectangle { anchors.fill: parent; radius: height / 2
                        visible: parent.style === "pill"
                            || (parent.style === "dot" && parent.active)
                        color: parent.active
                            ? root.wColor(
                                entry,
                                Theme.primary)
                            : (parent.occupied || parent.urgent)
                              ? Design.activeBgStrong : Design.surface2
                        opacity: parent.active || parent.occupied
                            || parent.urgent ? 1 : 0.55
                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                        Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeOut } } }
                    Rectangle { anchors.centerIn: parent
                        visible: parent.style === "dot" && !parent.active
                        width: parent.occupied || parent.urgent ? 8 : 6
                        height: width; radius: width / 2
                        color: parent.urgent ? Theme.error
                            : parent.occupied ? Design.ink : Design.faint
                        opacity: parent.occupied || parent.urgent ? 1 : 0.6 }
                    Text { anchors.centerIn: parent; text: parent.wsId
                        visible: parent.style !== "dot"
                        color: parent.active && parent.style === "pill"
                            ? Theme.onPrimaryColor
                            : parent.active
                              ? root.wColor(
                                    entry,
                                    Theme.primary)
                            : parent.occupied || parent.urgent
                              ? Design.ink : Design.faint
                        opacity: parent.active || parent.occupied
                            || parent.urgent ? 1 : 0.75
                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                        font.family: Config.fontFamily
                        font.pixelSize: root.wFont(
                            entry,
                            Design.textCaption)
                        font.weight: parent.active || parent.occupied ? Design.weightStrong : Design.weightBody }
                    Rectangle { width: 4; height: 4; radius: 2
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 1
                        visible: parent.style === "pill"
                            && (parent.occupied || parent.urgent)
                            && !parent.active
                        color: parent.urgent ? Theme.error : Theme.primary }
                    MouseArea { anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton
                        // Via scripts/hypr.py: descobre a assinatura
                        // do Hyprland na hora. hyprctl direto morre
                        // em silencio se a shell subiu sem
                        // HYPRLAND_INSTANCE_SIGNATURE (bug recorrente:
                        // clicar workspace nao mudava de desktop).
                        onClicked: Quickshell.execDetached(["python3",
                            Quickshell.shellDir + "/scripts/hypr.py",
                            "workspace", String(parent.wsId)]) } } } } } }
    Component { id: appnameComp
        Capsule { property var entry: ({})
            objectName: "appname"
            Label { font.pixelSize: Design.textSmall; font.weight: Config.barStyle === "macos" ? Design.weightStrong : Design.weightBody
                width: Math.min(implicitWidth, 180); elide: Text.ElideRight
                text: { const tops = ToplevelManager.toplevels.values || []
                    for (const t of tops) if (t.activated) return t.title || ""
                    return "Sirius" } } } }
    // Sistema: metricas e formato por instancia. Formato
    // completo e o de sempre (icone, percentual e medidor).
    Component { id: systemComp
        Capsule { id: sysCap; property var entry: ({})
            objectName: entry.id || "system"
            tooltip: I18n.tr("Telemetria")
            readonly property string fmt: root.wOpt(entry, "sysFormat", "full")
            readonly property bool showCpu: root.wOpt(entry, "sysCpu", true)
            readonly property bool showRam: root.wOpt(entry, "sysRam", true)
            readonly property bool showGpu: root.wOpt(entry, "sysGpu", true)
            onClicked: mouse => root.act(entry.id || "system", mouse, this)
            onWheel: wheel => root.wheelAct(entry.id || "system", wheel, this)
            Icon { glyph: "\uf2db"; visible: sysCap.showCpu
                color: root.wColor(entry, Design.ink)
                font.pixelSize: root.wFont(entry, Design.textSmall) }
            Label { text: root.cpuInfo; tabular: true
                visible: sysCap.showCpu && sysCap.fmt !== "meter"
                    && sysCap.fmt !== "icon"
                color: root.wColor(entry, Design.ink)
                font.pixelSize: root.wFont(entry, Design.textCaption) }
            SiriusMiniMeter { pct: root.cpuPct
                visible: sysCap.showCpu && sysCap.fmt !== "text"
                    && sysCap.fmt !== "icon"
                anchors.verticalCenter: parent.verticalCenter }
            Icon { glyph: "\uf1c0"; visible: sysCap.showRam
                color: root.wColor(entry, Design.ink)
                font.pixelSize: root.wFont(entry, Design.iconSm) }
            Label { text: root.ramInfo; tabular: true
                visible: sysCap.showRam && sysCap.fmt !== "meter"
                    && sysCap.fmt !== "icon"
                color: root.wColor(entry, Design.ink)
                font.pixelSize: root.wFont(entry, Design.textCaption) }
            SiriusMiniMeter { pct: root.ramPct
                visible: sysCap.showRam && sysCap.fmt !== "text"
                    && sysCap.fmt !== "icon"
                anchors.verticalCenter: parent.verticalCenter }
            Icon { glyph: "\uf26c"
                visible: sysCap.showGpu && root.gpuInfo !== ""
                color: root.wColor(entry, Design.ink)
                font.pixelSize: root.wFont(entry, Design.iconSm) }
            Label { text: root.gpuInfo; tabular: true
                visible: sysCap.showGpu && root.gpuInfo !== ""
                    && sysCap.fmt !== "icon"
                color: root.wColor(entry, Design.ink)
                font.pixelSize: root.wFont(entry, Design.textCaption) } } }
    Component { id: mediaComp
        Capsule { id: mediaCap; property var entry: ({})
            grouped: true; hPad: Math.round(10 * root.wScale(entry))
            objectName: entry.id || "media"
            tooltip: I18n.tr("Mídia")
            readonly property bool showCover: root.wOpt(entry, "mediaCover", true)
            readonly property int maxWidth: Math.max(40, Math.min(360,
                Math.round(root.wOpt(entry, "mediaWidth", 140))))
            readonly property string fmt: root.wOpt(entry, "mediaFormat", "title")
            onClicked: mouse => root.act(entry.id || "media", mouse, this)
            onWheel: wheel => root.wheelAct(entry.id || "media", wheel, this)
            // Capa MPRIS 20x20 (L3); sem arte, badge com glifo.
            Rectangle { width: Math.round(20 * root.wScale(entry))
                height: width; radius: 6; clip: true
                visible: mediaCap.showCover
                color: Design.surface2
                anchors.verticalCenter: parent.verticalCenter
                Image { anchors.fill: parent; fillMode: Image.PreserveAspectCrop
                    source: root.player ? (root.player.trackArtUrl || "") : ""
                    visible: source !== "" && status === Image.Ready }
                Icon { anchors.centerIn: parent; glyph: "\uf001"
                    font.pixelSize: Design.iconSm; color: Design.muted
                    visible: !root.player || !root.player.trackArtUrl } }
            Icon { glyph: root.player && root.player.isPlaying ? "\uf04c" : "\uf04b"
                color: root.wColor(entry, Theme.primary)
                font.pixelSize: root.wFont(entry, Design.textSmall) }
            Label { font.pixelSize: root.wFont(entry, Design.textSmall)
                color: root.wColor(entry, Design.ink)
                width: Math.min(implicitWidth, mediaCap.maxWidth)
                elide: Text.ElideRight
                text: {
                    if (!root.player) return ""
                    const title = root.player.trackTitle || ""
                    const artist = root.player.trackArtist || ""
                    if (mediaCap.fmt === "artist") return artist || title
                    if (mediaCap.fmt === "both")
                        return artist && title
                            ? artist + " · " + title : title || artist
                    return title
                } } } }
    Component { id: trayComp
        Capsule { id: trayCap; property var entry: ({})
            grouped: true; hPad: Math.round(10 * root.wScale(entry))
            objectName: entry.id || "tray"
            readonly property int iconSize: Math.max(10, Math.min(32,
                Math.round(root.wOpt(entry, "trayIconSize", 16)
                    * root.wScale(entry))))
            readonly property var hiddenIds:
                root.wOpt(entry, "trayHidden", [])
            onClicked: mouse => root.act(entry.id || "tray", mouse, this)
            onWheel: wheel => root.wheelAct(entry.id || "tray", wheel, this)
            Row { spacing: Design.space6
                Repeater { model: SystemTray.items
                    // cache/asynchronous/sourceSize nao sao
                    // enfeite: com o padrao (cache ligado,
                    // carga assincrona) o slot do tray era
                    // reservado mas o icone nunca pintava
                    // nesta maquina (item registrado no
                    // watcher, imagem Ready, opacidade 1,
                    // slot vazio; retangulo no lugar
                    // pintava). Icone pequeno decodifica
                    // na hora, sem custo perceptivel.
                    // Sem fade a partir de opacidade 0:
                    // reload nao pode deixar icone preso
                    // invisivel.
                    Image { required property var modelData
                        readonly property string trayKey:
                            String(modelData.id || modelData.title || "")
                        visible: trayCap.hiddenIds
                            .indexOf(trayKey) < 0
                        width: visible ? trayCap.iconSize : 0
                        height: trayCap.iconSize
                        source: modelData.icon; fillMode: Image.PreserveAspectFit
                        cache: false; asynchronous: false; sourceSize.width: 48; sourceSize.height: 48
                        MouseArea { anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => mouse.button === Qt.RightButton
                                ? modelData.secondaryActivate() : modelData.activate() } } } } } }
    Component { id: recordingComp
        Capsule { property var entry: ({})
            grouped: true; hPad: Math.round(10 * root.wScale(entry))
            objectName: entry.id || "recording"
            onClicked: mouse => root.act(entry.id || "recording", mouse, this)
            onWheel: wheel => root.wheelAct(entry.id || "recording", wheel, this)
            Rectangle { width: 9; height: 9; radius: 5
                color: root.wColor(entry, Theme.error)
                // Indicador funcional: o ponto + o cronometro
                // ja dizem "gravando", entao em
                // minimalista/desligada o pulso para (ponto
                // fixo) e com a barra escondida (fullscreen)
                // nao roda invisivel. Meio-ciclo
                // derivado do slow pra manter os 600ms do
                // suave sem numero fora do Motion (token
                // pulse pedido ao coordenador). Ao parar,
                // opacidade volta a 1: sem isso o ponto
                // congelava no meio do fade.
                SequentialAnimation on opacity {
                    running: capture.recording
                        && Motion.continuous && !root.barHidden
                    loops: Animation.Infinite
                    onRunningChanged: if (!running)
                        parent.opacity = 1
                    NumberAnimation { to: 0.25
                        duration: Motion.pulse
                        easing.type: Motion.easeInOut }
                    NumberAnimation { to: 1
                        duration: Motion.pulse
                        easing.type: Motion.easeInOut } } }
            Label { font.pixelSize: root.wFont(entry, Design.textCaption)
                font.bold: true
                color: root.wColor(entry, Design.ink)
                tabular: true
                text: Math.floor(capture.recordSeconds / 60) + ":"
                    + String(capture.recordSeconds % 60).padStart(2, "0") } } }
    // Filete interno do grupo de status (bandeja/gravacao |
    // conectividade), inserido pelo modelo de layout.
    Component { id: fileteComp
        Rectangle { property var entry: ({})
            objectName: "_filete"; width: 1; height: 18
            y: (Config.barCapsuleHeight() - height) / 2
            color: Design.hairline } }
    Component { id: privacyComp
        Capsule { property var entry: ({})
            grouped: true; hPad: Math.round(10 * root.wScale(entry))
            objectName: entry.id || "privacy"
            tooltip: I18n.tr("Privacidade")
            onClicked: mouse => root.act(entry.id || "privacy", mouse, this)
            onWheel: wheel => root.wheelAct(entry.id || "privacy", wheel, this)
            Icon { glyph: "\uf06e"
                color: root.wColor(entry, Design.muted)
                font.pixelSize: root.wFont(entry, Design.iconSize) } } }
    Component { id: networkComp
        Capsule { property var entry: ({})
            grouped: true; hPad: Math.round(10 * root.wScale(entry))
            objectName: entry.id || "network"
            tooltip: I18n.tr("Rede")
                + (root.networkName !== "" ? " · " + root.networkName : "")
            onClicked: mouse => root.act(entry.id || "network", mouse, this)
            onWheel: wheel => root.wheelAct(entry.id || "network", wheel, this)
            Icon { glyph: root.networkName !== "" ? "\uf1eb" : "\uf00d"
                color: root.wColor(entry, Design.ink)
                font.pixelSize: root.wFont(entry, Design.iconSize) }
            Label { visible: root.wOpt(entry, "showName", false)
                    && root.networkName !== ""
                text: root.networkName
                color: root.wColor(entry, Design.ink)
                font.pixelSize: root.wFont(entry, Design.textSmall)
                width: Math.min(implicitWidth, 140); elide: Text.ElideRight } } }
    Component { id: bluetoothComp
        Capsule { property var entry: ({})
            grouped: true; hPad: Math.round(10 * root.wScale(entry))
            objectName: entry.id || "bluetooth"
            tooltip: I18n.tr("Bluetooth")
                + (BarStats.bluetoothName !== ""
                    ? " · " + BarStats.bluetoothName : "")
            onClicked: mouse => root.act(entry.id || "bluetooth", mouse, this)
            onWheel: wheel => root.wheelAct(entry.id || "bluetooth", wheel, this)
            Icon { glyph: "\uf294"
                color: root.wColor(entry, Design.ink)
                font.pixelSize: root.wFont(entry, Design.iconSize) }
            Label { visible: root.wOpt(entry, "showName", false)
                    && BarStats.bluetoothName !== ""
                text: BarStats.bluetoothName
                color: root.wColor(entry, Design.ink)
                font.pixelSize: root.wFont(entry, Design.textSmall)
                width: Math.min(implicitWidth, 140); elide: Text.ElideRight } } }
    Component { id: audioComp
        Capsule { property var entry: ({})
            grouped: true; hPad: Math.round(10 * root.wScale(entry))
            objectName: entry.id || "audio"
            tooltip: I18n.tr("Áudio")
            onClicked: mouse => root.act(entry.id || "audio", mouse, this)
            onWheel: wheel => root.wheelAct(entry.id || "audio", wheel, this)
            Icon { glyph: root.sink && root.sink.audio && root.sink.audio.muted ? "\uf026" : "\uf028"
                color: root.wColor(entry, Design.ink)
                font.pixelSize: root.wFont(entry, Design.iconSize) }
            Label { visible: root.wOpt(entry, "showPercent", false)
                tabular: true
                color: root.wColor(entry, Design.ink)
                font.pixelSize: root.wFont(entry, Design.textCaption)
                text: root.sink && root.sink.audio
                    ? Math.round(root.sink.audio.volume * 100) + "%" : "" } } }
    Component { id: clipboardComp
        Capsule { property var entry: ({})
            grouped: true; hPad: Math.round(10 * root.wScale(entry))
            objectName: entry.id || "clipboard"
            tooltip: I18n.tr("Área de transferência")
            onClicked: mouse => root.act(entry.id || "clipboard", mouse, this)
            onWheel: wheel => root.wheelAct(entry.id || "clipboard", wheel, this)
            Icon { glyph: "\uf0ea"
                color: root.wColor(entry, Design.ink)
                font.pixelSize: root.wFont(entry, Design.iconSize) } } }
    Component { id: batteryComp
        Capsule { property var entry: ({})
            grouped: true; hPad: Math.round(10 * root.wScale(entry))
            objectName: entry.id || "battery"
            tooltip: I18n.tr("Bateria") + (root.batteryDevice
                ? " · " + (root.batteryDevice.main
                    ? I18n.tr("Bateria do notebook")
                    : root.batteryDevice.name)
                  + " · " + root.batteryInfo : "")
            onClicked: mouse => root.act(entry.id || "battery", mouse, this)
            onWheel: wheel => root.wheelAct(entry.id || "battery", wheel, this)
            Icon { glyph: root.batteryDevice
                    ? BarStats.batteryGlyph(root.batteryDevice.kind)
                    : "\uf240"
                color: root.wColor(entry, Design.ink)
                font.pixelSize: root.wFont(entry, Design.textSmall) }
            Icon { glyph: "\uf0e7"; visible: !!(root.batteryDevice
                    && root.batteryDevice.charging)
                font.pixelSize: root.wFont(entry, Design.textCaption)
                color: Theme.primary }
            Label { font.pixelSize: root.wFont(entry, Design.textCaption)
                font.weight: Design.weightStrong
                color: root.wColor(entry, Design.ink)
                tabular: true
                visible: root.wOpt(entry, "showPercent",
                    Config.batteryShowPercent)
                text: root.batteryInfo } } }
    Component { id: notificationsComp
        Capsule { property var entry: ({})
            grouped: true; hPad: Math.round(10 * root.wScale(entry))
            objectName: entry.id || "notifications"
            tooltip: I18n.tr("Notificações")
            onClicked: mouse => root.act(
                entry.id || "notifications", mouse, this)
            onWheel: wheel => root.wheelAct(
                entry.id || "notifications", wheel, this)
            Icon { glyph: Config.dnd ? "\uf1f6" : "\uf0f3"
                font.pixelSize: root.wFont(entry, Design.iconSize)
                color: root.wColor(entry,
                    notifications.history.length > 0
                        ? Theme.primary : Design.ink) } } }
    // Relogio por instancia: formato livre Qt, 12/24h, data e
    // segundos proprios; sem ajuste, segue o global de sempre.
    Component { id: clockComp
        Capsule { id: clockCap; property var entry: ({})
            grouped: true; hPad: Math.round(10 * root.wScale(entry))
            objectName: entry.id || "clock"
            tooltip: I18n.tr("Relógio")
            readonly property var spec: WidgetOpts.clockSpec(
                Config.widgetOpts(entry.id || "clock"),
                { format: Config.clockFormat,
                  showDate: Config.clockShowDate,
                  seconds: Config.clockShowSeconds })
            onClicked: mouse => root.act(entry.id || "clock", mouse, this)
            onWheel: wheel => root.wheelAct(entry.id || "clock", wheel, this)
            Label { visible: Config.barStyle === "macos"
                    || clockCap.spec.showDate
                text: I18n.dateString(clock.date, "ddd d MMM")
                font.pixelSize: root.wFont(entry, Design.textBodyLg)
                color: root.wColor(entry, Design.muted) }
            Label { font.pixelSize: root.wFont(entry, Design.textBodyLg)
                font.weight: Design.weightStrong; tabular: true
                color: root.wColor(entry, Design.ink)
                text: Qt.formatDateTime(clock.date, clockCap.spec.format)
                SystemClock { id: clock
                    precision: clockCap.spec.seconds
                        ? SystemClock.Seconds : SystemClock.Minutes } } } }
    Component { id: caffeineComp
        Capsule { property var entry: ({})
            grouped: true; hPad: Math.round(10 * root.wScale(entry))
            objectName: entry.id || "caffeine"
            tooltip: I18n.tr("Cafeína")
            onClicked: mouse => root.act(entry.id || "caffeine", mouse, this)
            onWheel: wheel => root.wheelAct(entry.id || "caffeine", wheel, this)
            Icon { glyph: "\uf0f4"
                font.pixelSize: root.wFont(entry, Design.iconSize)
                color: root.wColor(entry,
                    Caffeine.active ? Theme.primary : Design.faint) } } }
    Component { id: sessionComp
        Capsule { property var entry: ({})
            grouped: true; hPad: Math.round(10 * root.wScale(entry))
            objectName: entry.id || "session"
            tooltip: I18n.tr("Sessão")
            onClicked: mouse => root.act(entry.id || "session", mouse, this)
            onWheel: wheel => root.wheelAct(entry.id || "session", wheel, this)
            Icon { glyph: "\uf011"
                color: root.wColor(entry, Design.ink)
                font.pixelSize: root.wFont(entry, Design.iconSize) } } }
    // Lego livre: espacador (largura ajustavel), separador e
    // texto da pessoa. Sem capsula de fundo pro espacador e o
    // separador; o texto ganha capsula como qualquer widget.
    Component { id: spacerComp
        Item { property var entry: ({})
            objectName: entry.id || "spacer"
            width: entry.size || 16
            height: Config.barCapsuleHeight()
            MouseArea { anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                    | Qt.MiddleButton
                onClicked: mouse => root.act(
                    entry.id || "spacer", mouse, parent)
                onWheel: wheel => root.wheelAct(
                    entry.id || "spacer", wheel, parent) } } }
    Component { id: separatorComp
        Item { property var entry: ({})
            objectName: entry.id || "separator"
            width: 9; height: Config.barCapsuleHeight()
            Rectangle { width: 1
                height: Math.round(18 * root.wScale(entry))
                anchors.centerIn: parent
                color: root.wColor(entry, Design.hairline) }
            MouseArea { anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                    | Qt.MiddleButton
                onClicked: mouse => root.act(
                    entry.id || "separator", mouse, parent)
                onWheel: wheel => root.wheelAct(
                    entry.id || "separator", wheel, parent) } } }
    Component { id: textComp
        Capsule { property var entry: ({})
            objectName: entry.id || "text"
            onClicked: mouse => root.act(entry.id || "text", mouse, this)
            onWheel: wheel => root.wheelAct(entry.id || "text", wheel, this)
            Label { text: entry.text || ""
                color: root.wColor(entry, Design.ink)
                font.pixelSize: root.wFont(entry, Design.textSmall)
                width: Math.min(implicitWidth,
                    Math.max(40, Math.min(480, Math.round(
                        root.wOpt(entry, "maxWidth", 220)))))
                elide: Text.ElideRight } } }
    // Widget declarativo de texto/comando, sem plugin: texto
    // fixo ou a primeira linha da saida de um comando da
    // pessoa, coletada uma vez em services/CommandWidgets
    // (intervalo minimo, timeout, nada roda se ausente).
    // Rotulo opcional antes do valor; clique roda o comando
    // proprio gravado na pagina de ajustes, se houver.
    Component { id: commandComp
        Capsule { id: cmdCap; property var entry: ({})
            objectName: entry.id || "command"
            readonly property var opts: Config.widgetOpts(
                entry.id || "command")
            readonly property string mode: opts.mode || "command"
            readonly property var result: mode === "command"
                ? CommandWidgets.outputFor(entry.id || "command")
                : null
            readonly property string value: mode === "text"
                ? String(opts.text || "")
                : result ? result.text
                : String(opts.command || "").trim() === ""
                    ? I18n.tr("Texto/comando") : "…"
            tooltip: String(opts.label || "")
                + (result && !result.ok
                    ? (opts.label ? " · " : "")
                        + I18n.tr("O comando falhou ou estourou o tempo limite.")
                    : "")
            onClicked: mouse => root.act(entry.id || "command", mouse, this)
            onWheel: wheel => root.wheelAct(entry.id || "command", wheel, this)
            Label { visible: String(cmdCap.opts.label || "") !== ""
                text: String(cmdCap.opts.label || "")
                color: Design.muted
                font.pixelSize: root.wFont(entry, Design.textCaption) }
            Label { text: cmdCap.value
                color: root.wColor(entry, Design.ink)
                font.pixelSize: root.wFont(entry, Design.textSmall)
                width: Math.min(implicitWidth,
                    Math.max(40, Math.min(480, Math.round(
                        root.wOpt(entry, "maxWidth", 220)))))
                elide: Text.ElideRight } } }
}
