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
    margins.top: Config.barOpt("margin"); margins.bottom: Config.barOpt("margin")
    margins.left: Config.barOpt("sideMargin"); margins.right: Config.barOpt("sideMargin")
    // Dock fundida (Base inferior): a barra de
    // cima sai e tudo integra na dock. Conteudo some; IPC e paineis
    // continuam vivos. Sair do estilo restaura a barra como estava
    // (nenhuma setting da barra e tocada).
    readonly property bool winMode: Config.dockFused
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
    readonly property bool barHidden: winMode || fullscreenActive
    onFullscreenActiveChanged: if (fullscreenActive) closeOthers("")
    // Ao esconder (dock Base ou fullscreen), primeiro fade/slide da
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
    mask: Region { item: barContent }
    // Espaco exclusivo: janelas nao ficam embaixo da barra, em
    // qualquer estilo. O compositor soma a margem ao exclusiveZone,
    // entao aqui vai so a espessura. Com a dock Base a barra sai e
    // quem reserva e a dock; em fullscreen ninguem reserva.
    exclusiveZone: barHidden ? 0 : Config.barOpt("thickness")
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
    Overview { id: overview }
    TaskManager { id: taskManager }
    Capture { id: capture }
    WallpaperPicker { id: wallpaperPicker }
    Panel { id: panel; screenOverride: Screens.activeScreen; notifHistory: notifications.history
        // alias pro IPC: function panel() sombreia o id panel
        onClearNotifications: notifications.history = []
        onClearNotificationGroup: app => notifications.history =
            notifications.history.filter(h => h.app !== app)
        onOpenPlayerRequested: openOnly("player")
        onWelcomeRequested: openOnly("welcome") }
    Welcome { id: welcome
        onOpenSettingsRequested: openOnly("settings") }
    // Um painel aberto por vez: abrir qualquer menu fecha os outros
    // (open=false dispara a animacao de saida de cada um).
    function closeOthers(except) {
        if (except !== "launcher") launcher.open = false
        if (except !== "powermenu") powerMenu.open = false
        if (except !== "panel") panel.open = false
        if (except !== "overview") overview.open = false
        if (except !== "welcome") welcome.open = false
        if (except !== "tasks") taskManager.open = false
        if (except !== "wallpaper") wallpaperPicker.open = false
        if (except !== "player") PlayerState.close()
    }
    // Foco restaurado ao fechar a ultima superficie: janela que
    // nasce com painel aberto nao recebe foco, e ao fechar o
    // painel nenhuma janela fica ativa (Super+C fecha a ativa e
    // nao tinha alvo; digitar tambem ia pro vazio). Se ja houver
    // janela focada, o hypr.py nao rouba o foco.
    readonly property bool anySurfaceOpen: panel.open || launcher.open
        || powerMenu.open || overview.open
        || welcome.open || taskManager.open || wallpaperPicker.open
        || PlayerState.open
    onAnySurfaceOpenChanged: if (!anySurfaceOpen && hostPanels)
        focusRestoreTimer.restart()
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
        powerMenu.triggerX = tx; overview.triggerX = tx
        const panelTabs = ["home","media","audio","display","system","network","bluetooth","weather","calendar","notifications","clipboard","battery","privacy","settings","settings-tab","tema","barra","dock","paineis","perfil","desktop","fonte","analisador","sons","terminal","aplicativos","musica","jogos","perfis","otimizacoes","tela","captura","sistema","atalhos","teclado"]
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
        case "overview": overview.toggle(); break
        case "settings": panel.toggle("settings"); break
        case "atalhos": panel.toggle("atalhos"); break
        case "notifications": panel.toggle("notifications"); break
        case "welcome": welcome.toggle(); break
        case "tasks": taskManager.toggle(); break
        case "wallpaper": wallpaperPicker.toggle(); break
        case "binds": panel.toggle("atalhos"); break
        case "player": PlayerState.toggle(); break
        default: panel.toggle(name); break
        }
        // Som espacial do modulo clicado (expressivo): abrir sobe,
        // fechar desce, panorama pela posicao na barra.
        Sounds.panelSound(currentSurface !== "" || panel.open
            || launcher.open || overview.open, tx,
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
    GlobalShortcut { appid: "sirius"; name: "dock"; description: I18n.tr("Sirius: dock"); onPressed: Config.set("dockEnabled", !Config.dockEnabled) }
    GlobalShortcut { appid: "sirius"; name: "tasks"; description: I18n.tr("Sirius: gerenciador de tarefas"); onPressed: openOnly("tasks") }
    GlobalShortcut { appid: "sirius"; name: "analyzer"; description: I18n.tr("Sirius: analisador"); onPressed: Config.set("analyzerEnabled", !Config.analyzerEnabled) }
    GlobalShortcut { appid: "sirius"; name: "captureFull"; description: I18n.tr("Sirius: captura tela cheia"); onPressed: { closeOthers(""); capture.full() } }
    GlobalShortcut { appid: "sirius"; name: "captureRegion"; description: I18n.tr("Sirius: captura região"); onPressed: { closeOthers(""); capture.region() } }
    GlobalShortcut { appid: "sirius"; name: "captureWindow"; description: I18n.tr("Sirius: captura janela"); onPressed: { closeOthers(""); capture.window() } }
    GlobalShortcut { appid: "sirius"; name: "captureAnnotate"; description: I18n.tr("Sirius: captura e anota"); onPressed: { closeOthers(""); capture.annotateFull() } }
    GlobalShortcut { appid: "sirius"; name: "captureRecord"; description: I18n.tr("Sirius: gravação de tela"); onPressed: { closeOthers(""); capture.recordToggle() } }
    GlobalShortcut { appid: "sirius"; name: "player"; description: I18n.tr("Sirius: player"); onPressed: openOnly("player") }
    GlobalShortcut { appid: "sirius"; name: "playPause"; description: I18n.tr("Sirius: tocar/pausar"); onPressed: runAction("play-pause") }
    GlobalShortcut { appid: "sirius"; name: "nextTrack"; description: I18n.tr("Sirius: próxima faixa"); onPressed: runAction("next") }
    GlobalShortcut { appid: "sirius"; name: "prevTrack"; description: I18n.tr("Sirius: faixa anterior"); onPressed: runAction("previous") }
    GlobalShortcut { appid: "sirius"; name: "wallpaper"; description: I18n.tr("Sirius: seletor de wallpaper"); onPressed: openOnly("wallpaper") }
    // Sem combo padrao: Super+B e Super+V sao do Rafael no Hyprland.
    // Proposta registrada no README da frente: SUPER+SHIFT+V, ele decide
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
        function captureFull() { closeOthers(""); capture.full() }
        function captureRegion() { closeOthers(""); capture.region() }
        function captureWindow() { closeOthers(""); capture.window() }
        function captureAnnotate() { closeOthers(""); capture.annotateFull() }
        function captureRecord() { closeOthers(""); capture.recordToggle() }
        function captureRecordRegion() { closeOthers(""); capture.recordRegion() }
        function settings() { openOnly("settings") }
        function welcome() { openOnly("welcome") }
        function welcomeStep(n: int) { closeOthers("welcome"); welcome.show(n) }
        function welcomeClose() { welcome.dismiss() }
        function atalhos() { openOnly("atalhos") }
        function keybinds() { openOnly("atalhos") }
        function binds() { openOnly("binds") }
        function caffeine() { Caffeine.toggle() }
        function dock() { Config.set("dockEnabled", !Config.dockEnabled) }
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
    function runAction(action) {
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
        case "dock": Config.set("dockEnabled", !Config.dockEnabled); break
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
        case "capture-full": closeOthers(""); capture.full(); break
        case "capture-region": closeOthers(""); capture.region(); break
        case "capture-window": closeOthers(""); capture.window(); break
        case "capture-annotate": closeOthers(""); capture.annotateFull(); break
        case "capture-record": closeOthers(""); capture.recordToggle(); break
        case "player": openOnly("player"); break
        case "play-pause": if (player) player.togglePlaying(); break
        case "next": if (player) player.next(); break
        case "previous": if (player) player.previous(); break
        case "clipboard": Quickshell.execDetached(["python3",
            Quickshell.shellDir + "/scripts/clipboard.py", "copy-latest"]); break
        }
    }
    property var lastCapsule: null
    function act(widget, mouse, item) {
        const g = mouse.button === Qt.RightButton ? "right"
            : mouse.button === Qt.MiddleButton ? "middle" : "left"
        lastCapsule = item || null
        pendingTriggerX = item
            ? item.mapToItem(null, item.width / 2, 0).x
                + Config.barOpt("sideMargin")
            : -1
        Screens.noteActivity(root.screen ? root.screen.name : "")
        const action = Config.actionFor(widget, g)
        if (root.hostPanels) runAction(action)
        else Screens.requestOpen(action,
            root.screen ? root.screen.name : "")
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
    readonly property bool batteryExpected:
        Config.widgetVisible("battery") && BarStats.batteryHasAny
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var player: PlayerService.player
    // Tray estavel: item registrado aparece, sempre. Esconder o
    // Spotify quando a capsula de midia surgia fazia o icone
    // "desaparecer" da barra com a musica tocando; duplicar com a
    // capsula e escolha de quem liga o widget de midia.
    readonly property bool trayHasVisible: SystemTray.items.values.length > 0

    // Visibilidade das ilhas SEMPRE pela condicao-fonte, nunca por
    // cap.visible: em QML, visible lido e a visibilidade EFETIVA
    // (filho de pai invisivel le false). Ilha visivel = filhos
    // visiveis e circular: quando applyWidgetOrder reatribui
    // children, os filhos leem false por um instante, a ilha cai
    // pra false e nunca mais volta (foi assim que a ilha de status
    // sumiu quando recordCap entrou fora da ordem declarada).
    readonly property bool mediaExpected:
        Config.widgetVisible("media") && root.player !== null
    // L3: status em duas capsulas — conectividade e alerta — cada
    // uma visivel pela SUA condicao-fonte (nunca cap.visible).
    readonly property bool connectivityExpected:
        (Config.widgetVisible("tray") && root.trayHasVisible)
        || capture.recording
        || Config.widgetVisible("privacy")
        || Config.widgetVisible("network")
        || Config.widgetVisible("bluetooth")
        || Config.widgetVisible("audio")
        || Config.widgetVisible("clipboard")
    readonly property bool alertExpected:
        root.batteryExpected
        || Config.widgetVisible("notifications")
    readonly property bool statusExpected:
        connectivityExpected || alertExpected
    readonly property bool clockExpected:
        Config.widgetVisible("clock")
        || Config.widgetVisible("caffeine") || Config.widgetVisible("session")
    function applyWidgetOrder() {
        const layout = Config.barLayout || {}
        const order = (layout.left || []).concat(layout.right || [])
        for (const row of [leftRow, mediaRow, statusRow, alertRow, clockRow]) {
            const kids = []
            for (let i = 0; i < row.children.length; i++) kids.push(row.children[i])
            kids.sort((a, b) => {
                const ia = order.indexOf(a.objectName); const ib = order.indexOf(b.objectName)
                return (ia < 0 ? 99 : ia) - (ib < 0 ? 99 : ib)
            })
            // Reatribuir children sem necessidade e suspeito no sumico
            // da direita (so as fileiras da direita passam por aqui):
            // so mexe se a ordem realmente mudou.
            let same = kids.length === row.children.length
            for (let i = 0; same && i < kids.length; i++)
                if (kids[i] !== row.children[i]) same = false
            if (!same) row.children = kids
        }
    }
    Connections { target: Config
        function onWidgetOrderChanged() { root.applyWidgetOrder() }
        function onBarLayoutChanged() { root.applyWidgetOrder() } }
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
        applyWidgetOrder()
        Hyprland.refreshWorkspaces()
        Hyprland.refreshToplevels()
    }
    // Largura de ilha com guarda anti-NaN (ver Capsule.qml): sem isso,
    // um implicitWidth invalido some com a direita inteira em silencio.
    function islandWidth(row) {
        const w = row.implicitWidth
        return (isFinite(w) ? w : 0) + (Config.barStyle === "capsulas" ? 8 : 0)
    }
    // Vigia da direita: se as ilhas deveriam aparecer mas a fileira
    // esta sem largura/posicao valida, registra e forca relayout.
    // Instrumentacao minima para a proxima ocorrencia ter evidencia.
    Timer { interval: 30000; running: true; repeat: true
        onTriggered: {
            if (root.barHidden) return
            const expected = mediaIsland.visible || statusIsland.visible
                || alertIsland.visible || clockIsland.visible
            const islandDown = (root.connectivityExpected && !statusIsland.visible)
                || (root.alertExpected && !alertIsland.visible)
                || (root.mediaExpected && !mediaIsland.visible)
                || (root.clockExpected && !clockIsland.visible)
            const broken = !isFinite(rightRow.width) || !isFinite(rightRow.x)
                || (expected && rightRow.width <= 0) || islandDown
            if (broken) {
                console.warn("[sirius:bar] direita da barra invalida:"
                    + " width=" + rightRow.width + " x=" + rightRow.x
                    + " media=" + mediaIsland.visible
                    + " status=" + statusIsland.visible
                    + " alert=" + alertIsland.visible
                    + " clock=" + clockIsland.visible
                    + " tray=" + root.trayHasVisible
                    + " player=" + (root.player !== null))
                root.applyWidgetOrder()
                // Recupera ilha presa invisivel recolocando o binding
                // pela condicao-fonte (nunca por cap.visible).
                if (root.connectivityExpected && !statusIsland.visible)
                    statusIsland.visible = Qt.binding(() => root.connectivityExpected)
                if (root.alertExpected && !alertIsland.visible)
                    alertIsland.visible = Qt.binding(() => root.alertExpected)
                if (root.mediaExpected && !mediaIsland.visible)
                    mediaIsland.visible = Qt.binding(() => root.mediaExpected)
                if (root.clockExpected && !clockIsland.visible)
                    clockIsland.visible = Qt.binding(() => root.clockExpected)
                rightRow.visible = false; rightRow.visible = true
            }
        } }
    Item {
        id: barContent
        anchors.left: parent.left; anchors.right: parent.right
        anchors.top: Config.barPosition !== "bottom" ? parent.top : undefined
        anchors.bottom: Config.barPosition === "bottom" ? parent.bottom : undefined
        height: Config.barOpt("thickness")
        visible: !root.barHidden || opacity > 0.01
        opacity: root.barHidden ? 0 : 1
        // Slide pra fora da tela: embaixo o sinal inverte (exitShift
        // e negativo, pensado pra barra no topo).
        transform: Translate { y: root.barHidden
            ? (Config.barPosition === "bottom" ? -Motion.exitShift
               : Motion.exitShift) : 0
            Behavior on y { NumberAnimation {
                duration: root.barHidden ? Motion.exit : Motion.enter
                easing.type: root.barHidden ? Motion.easeExit : Motion.easeReveal
                easing.overshoot: root.barHidden ? 0 : Motion.overshoot } } }
        Behavior on opacity { NumberAnimation {
            duration: root.barHidden ? Motion.exit : Motion.enter
            easing.type: root.barHidden ? Motion.easeExit : Motion.easeOut } }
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
            anchors.fill: leftRow; anchors.margins: -7
            radius: Config.barOpt("radius"); color: parent.barBg
            Behavior on color { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } } }
        Rectangle { z: -1; visible: opacity > 0.01
            opacity: Config.barStyle === "ilhas" ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
            anchors.fill: rightRow; anchors.margins: -7
            radius: Config.barOpt("radius"); color: parent.barBg
            Behavior on color { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } } }
        Row {
            id: leftRow
            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: Config.barOpt("spacing")
            Capsule { objectName: "logo"; tooltip: I18n.tr("Menu de início"); hoverScaleEnabled: false; visible: Config.widgetVisible("logo")
                onClicked: mouse => root.act("logo", mouse, this)
                Item {
                    width: 18; height: 18
                    readonly property bool tinted: Config.logoColorMode !== "original"
                    readonly property color tint: Config.logoColorMode === "tema" ? Theme.primary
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
                        Behavior on colorizationColor { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } } } } }
            // Workspaces: clique esquerdo num numero VAI pra ele,
            // nunca abre overview (overview e so o atalho Super+Tab).
            // A acao configuravel da capsula vale pros outros botoes;
            // o esquerdo no fundo da capsula nao faz nada, pra nao
            // competir com o MouseArea de cada numero.
            Capsule { objectName: "workspaces"; visible: Config.widgetVisible("workspaces")
                onClicked: mouse => {
                    if (mouse.button !== Qt.LeftButton)
                        root.act("workspaces", mouse, this)
                }
                Row { spacing: Design.space4
                Repeater { model: 10
                    Item { required property int index
                        readonly property int wsId: index + 1
                        readonly property bool active: root.focusedWsId === wsId
                        readonly property bool occupied: root.occupiedWs[wsId] === true
                        readonly property bool urgent: root.urgentWs[wsId] === true
                        // Largura por estado, animada (L3): ativo
                        // 46 pill primary, ocupado 30, vazio 22 faint.
                        // A pill ativa "viaja" ao trocar de workspace.
                        width: active ? 46 : (occupied || urgent) ? 30 : 22
                        height: 22
                        Behavior on width { NumberAnimation { duration: Motion.content
                            easing.type: Motion.easeSettle } }
                        Rectangle { anchors.fill: parent; radius: height / 2
                            color: parent.active ? Theme.primary
                                : (parent.occupied || parent.urgent)
                                  ? Design.activeBgStrong : Design.surface2
                            opacity: parent.active || parent.occupied
                                || parent.urgent ? 1 : 0.55
                            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                            Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeOut } } }
                        Text { anchors.centerIn: parent; text: parent.wsId
                            color: parent.active ? Theme.onPrimaryColor
                                : parent.occupied || parent.urgent
                                  ? Design.ink : Design.faint
                            opacity: parent.active || parent.occupied
                                || parent.urgent ? 1 : 0.75
                            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                            font.family: Config.fontFamily
                    font.pixelSize: Design.textCaption
                            font.weight: parent.active || parent.occupied ? Design.weightStrong : Design.weightBody }
                        Rectangle { width: 4; height: 4; radius: 2
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom; anchors.bottomMargin: 1
                            visible: (parent.occupied || parent.urgent)
                                && !parent.active
                            color: parent.urgent ? Theme.error : Theme.primary }
                        MouseArea { id: wsMa; anchors.fill: parent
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
                                "workspace", String(parent.wsId)]) } } } } }
            Capsule { objectName: "appname"
                visible: Config.barStyle === "macos" || Config.barStyle === "gnome"
                Label { font.pixelSize: Design.textSmall; font.weight: Config.barStyle === "macos" ? Design.weightStrong : Design.weightBody
                    width: Math.min(implicitWidth, 180); elide: Text.ElideRight
                    text: { const tops = ToplevelManager.toplevels.values || []
                        for (const t of tops) if (t.activated) return t.title || ""
                        return "Sirius" } } }
            Capsule { objectName: "system"; tooltip: I18n.tr("Sistema"); visible: Config.widgetVisible("system")
                onClicked: mouse => root.act("system", mouse, this)
                Icon { glyph: "\uf2db"; font.pixelSize: Design.textSmall }
                Label { text: root.cpuInfo; font.pixelSize: Design.textCaption; tabular: true }
                SiriusMiniMeter { pct: root.cpuPct
                    anchors.verticalCenter: parent.verticalCenter }
                Icon { glyph: "\uf1c0"; font.pixelSize: Design.iconSm }
                Label { text: root.ramInfo; font.pixelSize: Design.textCaption; tabular: true }
                SiriusMiniMeter { pct: root.ramPct
                    anchors.verticalCenter: parent.verticalCenter }
                Icon { glyph: "\uf26c"; font.pixelSize: Design.iconSm; visible: root.gpuInfo !== "" }
                Label { text: root.gpuInfo; font.pixelSize: Design.textCaption; tabular: true; visible: root.gpuInfo !== "" } }
        }
        Capsule {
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
            width: Config.analyzerTotalWidth(false)
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            onClicked: mouse => root.act("analyzer", mouse, this)
            Text { visible: opacity > 0.01
                opacity: Config.analyzerEnabled ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
                text: I18n.tr("analisador"); color: Design.faint; font.family: Config.fontFamily
                    font.pixelSize: Design.textSmall }
        }
        // Barra direita em 3 ilhas: midia | status | relogio/energia.
        // Segmentos planos dentro da ilha; nos estilos de faixa as
        // ilhas somem e os segmentos ficam sobre a faixa.
        Row {
            id: rightRow
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: Config.barOpt("spacing")
            Rectangle {
                id: mediaIsland
                visible: root.mediaExpected
                height: Config.barCapsuleHeight()
                width: root.islandWidth(mediaRow)
                radius: height / 2
                color: Config.barStyle === "capsulas" ? Theme.capsuleColor : "transparent"
                Behavior on color { ColorAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
                Row { id: mediaRow; x: (parent.width - width) / 2; y: (parent.height - height) / 2
                    spacing: Config.barStyle === "capsulas" ? 2 : Config.barOpt("spacing")
                    Capsule { id: mediaCap; grouped: true; hPad: 10; objectName: "media"; tooltip: I18n.tr("Mídia"); visible: Config.widgetVisible("media") && root.player !== null
                        onClicked: mouse => root.act("media", mouse, this)
                        // Capa MPRIS 20x20 (L3); sem arte, badge com glifo.
                        Rectangle { width: 20; height: 20; radius: 6; clip: true
                            color: Design.surface2
                            anchors.verticalCenter: parent.verticalCenter
                            Image { anchors.fill: parent; fillMode: Image.PreserveAspectCrop
                                source: root.player ? (root.player.trackArtUrl || "") : ""
                                visible: source !== "" && status === Image.Ready }
                            Icon { anchors.centerIn: parent; glyph: "\uf001"
                                font.pixelSize: Design.iconSm; color: Design.muted
                                visible: !root.player || !root.player.trackArtUrl } }
                        Icon { glyph: root.player && root.player.isPlaying ? "\uf04c" : "\uf04b"
                            color: Theme.primary; font.pixelSize: Design.textSmall }
                        Label { text: root.player ? (root.player.trackTitle || "") : ""; font.pixelSize: Design.textSmall
                            width: Math.min(implicitWidth, 140); elide: Text.ElideRight } }
                }
            }
            Rectangle {
                id: statusIsland
                visible: root.connectivityExpected
                height: Config.barCapsuleHeight()
                width: root.islandWidth(statusRow)
                radius: height / 2
                color: Config.barStyle === "capsulas" ? Theme.capsuleColor : "transparent"
                Behavior on color { ColorAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
                Row { id: statusRow; x: (parent.width - width) / 2; y: (parent.height - height) / 2
                    spacing: Config.barStyle === "capsulas" ? 2 : Config.barOpt("spacing")
                    Capsule { id: trayCap; grouped: true; hPad: 10; objectName: "tray"; visible: Config.widgetVisible("tray") && root.trayHasVisible
                        Row { spacing: Design.space6
                            Repeater { model: SystemTray.items
                                // cache/asynchronous/sourceSize nao sao
                                // enfeite: com o padrao (cache ligado,
                                // carga assincrona) o slot do tray era
                                // reservado mas o icone nunca pintava
                                // nesta maquina (item registrado no
                                // watcher, imagem Ready, opacidade 1,
                                // slot vazio; retangulo no lugar
                                // pintava). Icone de 16px decodifica
                                // na hora, sem custo perceptivel.
                                // Sem fade a partir de opacidade 0:
                                // reload nao pode deixar icone preso
                                // invisivel.
                                Image { required property var modelData
                                    width: 16; height: 16
                                    source: modelData.icon; fillMode: Image.PreserveAspectFit
                                    cache: false; asynchronous: false; sourceSize.width: 32; sourceSize.height: 32
                                    MouseArea { anchors.fill: parent
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        onClicked: mouse => mouse.button === Qt.RightButton
                                            ? modelData.secondaryActivate() : modelData.activate() } } } } }
                    Capsule { id: recordCap; grouped: true; hPad: 10; objectName: "recording"; visible: capture.recording
                        onClicked: capture.recordToggle()
                        Rectangle { width: 9; height: 9; radius: 5
                            color: Theme.error
                            // Indicador funcional: o ponto + o cronometro
                            // ja dizem "gravando", entao em
                            // minimalista/desligada o pulso para (ponto
                            // fixo) e com a barra escondida (fullscreen/
                            // Base) nao roda invisivel. Meio-ciclo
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
                        Label { font.pixelSize: Design.textCaption; font.bold: true
                            tabular: true
                            text: Math.floor(capture.recordSeconds / 60) + ":"
                                + String(capture.recordSeconds % 60).padStart(2, "0") } }
                    // Separador de grupo semantico (tray | conectividade
                    // | bateria/notificacao): filete neutro interno, sem
                    // borda ao redor. objectName duplicado de proposito:
                    // applyWidgetOrder ordena por objectName e o filete
                    // precisa ficar colado no grupo anterior.
                    Rectangle { objectName: "tray"; width: 1; height: 18
                        y: ((parent ? parent.height : 0) - height) / 2; color: Design.hairline
                        visible: ((Config.widgetVisible("tray") && root.trayHasVisible)
                            || capture.recording)
                            && (Config.widgetVisible("privacy") || Config.widgetVisible("network")
                            || Config.widgetVisible("bluetooth") || Config.widgetVisible("audio")
                            || Config.widgetVisible("clipboard")) }
                    Capsule { id: privacyCap; grouped: true; hPad: 10; objectName: "privacy"; tooltip: I18n.tr("Privacidade"); visible: Config.widgetVisible("privacy")
                        onClicked: mouse => root.act("privacy", mouse, this)
                        Icon { glyph: "\uf06e"; color: Design.muted } }
                    Capsule { id: networkCap; grouped: true; hPad: 10; objectName: "network"; tooltip: I18n.tr("Rede"); visible: Config.widgetVisible("network")
                        onClicked: mouse => root.act("network", mouse, this)
                        Icon { glyph: root.networkName !== "" ? "\uf1eb" : "\uf00d" } }
                    Capsule { id: btCap; grouped: true; hPad: 10; objectName: "bluetooth"; tooltip: I18n.tr("Bluetooth"); visible: Config.widgetVisible("bluetooth")
                        onClicked: mouse => root.act("bluetooth", mouse, this)
                        Icon { glyph: "\uf294" } }
                    Capsule { id: audioCap; grouped: true; hPad: 10; objectName: "audio"; tooltip: I18n.tr("Áudio"); visible: Config.widgetVisible("audio")
                        onClicked: mouse => root.act("audio", mouse, this)
                        onWheel: wheel => { if (root.sink && root.sink.audio)
                            root.sink.audio.volume = Math.max(0, Math.min(1,
                                root.sink.audio.volume + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))) }
                        Icon { glyph: root.sink && root.sink.audio && root.sink.audio.muted ? "\uf026" : "\uf028" } }
                    Capsule { id: clipboardCap; grouped: true; hPad: 10; objectName: "clipboard"; tooltip: I18n.tr("Área de transferência"); visible: Config.widgetVisible("clipboard")
                        onClicked: mouse => root.act("clipboard", mouse, this)
                        Icon { glyph: "\uf0ea" } }
                }
            }
            Rectangle {
                id: alertIsland
                visible: root.alertExpected
                height: Config.barCapsuleHeight()
                width: root.islandWidth(alertRow)
                radius: height / 2
                color: Config.barStyle === "capsulas" ? Theme.capsuleColor : "transparent"
                Behavior on color { ColorAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
                Row { id: alertRow; x: (parent.width - width) / 2; y: (parent.height - height) / 2
                    spacing: Config.barStyle === "capsulas" ? 2 : Config.barOpt("spacing")
                    Capsule { id: batteryCap; grouped: true; hPad: 10; objectName: "battery"
                        tooltip: I18n.tr("Bateria") + (root.batteryDevice
                            ? " · " + (root.batteryDevice.main
                                ? I18n.tr("Bateria do notebook")
                                : root.batteryDevice.name)
                              + " · " + root.batteryInfo : "")
                        visible: root.batteryExpected
                        onClicked: mouse => root.act("battery", mouse, this)
                        Icon { glyph: root.batteryDevice
                                ? BarStats.batteryGlyph(root.batteryDevice.kind)
                                : "\uf240"
                            font.pixelSize: Design.textSmall }
                        Icon { glyph: "\uf0e7"; visible: !!(root.batteryDevice
                                && root.batteryDevice.charging)
                            font.pixelSize: Design.textCaption
                            color: Theme.primary }
                        Label { font.pixelSize: Design.textCaption; font.weight: Design.weightStrong
                            tabular: true; visible: Config.batteryShowPercent
                            text: root.batteryInfo } }
                    Capsule { id: notifCap; grouped: true; hPad: 10; objectName: "notifications"; tooltip: I18n.tr("Notificações"); visible: Config.widgetVisible("notifications")
                        onClicked: mouse => root.act("notifications", mouse, this)
                        Icon { glyph: Config.dnd ? "\uf1f6" : "\uf0f3"
                            color: notifications.history.length > 0 ? Theme.primary : Design.ink } }
                }
            }
            Rectangle {
                id: clockIsland
                visible: root.clockExpected
                height: Config.barCapsuleHeight()
                width: root.islandWidth(clockRow)
                radius: height / 2
                color: Config.barStyle === "capsulas" ? Theme.capsuleColor : "transparent"
                Behavior on color { ColorAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
                Row { id: clockRow; x: (parent.width - width) / 2; y: (parent.height - height) / 2
                    spacing: Config.barStyle === "capsulas" ? 2 : Config.barOpt("spacing")
                    Capsule { id: clockCap; grouped: true; hPad: 10; objectName: "clock"; tooltip: I18n.tr("Relógio"); visible: Config.widgetVisible("clock")
                        onClicked: mouse => root.act("clock", mouse, this)
                        Label { visible: Config.barStyle === "macos" || Config.clockShowDate
                            text: I18n.dateString(clock.date, "ddd d MMM")
                            font.pixelSize: Design.textBodyLg; color: Design.muted }
                        Label { font.pixelSize: Design.textBodyLg
                            font.weight: Design.weightStrong; tabular: true
                            text: Qt.formatTime(clock.date,
                                Config.clockFormat === "12"
                                    ? (Config.clockShowSeconds ? "h:mm:ss AP" : "h:mm AP")
                                    : (Config.clockShowSeconds ? "HH:mm:ss" : "HH:mm"))
                            SystemClock { id: clock
                                precision: Config.clockShowSeconds
                                    ? SystemClock.Seconds : SystemClock.Minutes } } }
                    Capsule { id: caffeineCap; grouped: true; hPad: 10; objectName: "caffeine"; tooltip: I18n.tr("Cafeína"); visible: Config.widgetVisible("caffeine")
                        onClicked: mouse => root.act("caffeine", mouse, this)
                        Icon { glyph: "\uf0f4"
                            color: Caffeine.active ? Theme.primary : Design.faint } }
                    Capsule { id: sessionCap; grouped: true; hPad: 10; objectName: "session"; tooltip: I18n.tr("Sessão"); visible: Config.widgetVisible("session")
                        onClicked: mouse => root.act("session", mouse, this)
                        Icon { glyph: "\uf011" } }
                }
            }
        }
    }
}
