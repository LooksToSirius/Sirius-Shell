import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.SystemTray
import QtQuick.Effects
import QtQuick
import "../../theme"
import "../../config"
import "../../services"
import "../../components"

// Dock da Sirius: so a Base, barra inferior fundida de largura
// total. A barra de cima some (Config.dockFused) e launcher/busca/
// apps/workspaces/status/tray/relogio/Moon vivem aqui, numa
// superficie so. Opcoes em Config.dockOpt/setDockOpt (bucket
// "base"). Clique direito abre menu do app; arrastar um fixado
// reordena. Desligada por padrao (Config.dockEnabled).
PanelWindow {
    id: root
    visible: Config.dockEnabled
    readonly property int iconSize: Math.max(24, Math.min(36, Config.dockOpt("iconSize") || 36))
    readonly property int winIconSize: iconSize
    readonly property int winBarH: winIconSize + 28
    readonly property int spacing: Config.dockOpt("spacing")
    readonly property bool showIndicators: Config.dockOpt("indicators")
    readonly property string autohideMode: Config.dockOpt("autohide")
    readonly property int itemW: winIconSize + 20
    readonly property int itemH: winBarH - 8

    anchors.bottom: true
    anchors.left: true
    anchors.right: true
    margins.bottom: 0
    margins.left: 0
    margins.right: 0
    implicitWidth: 120
    // Altura guarda respiro acima da barra pros tooltips.
    implicitHeight: winBarH + 36
    color: "transparent"
    // Espaco exclusivo: a altura da barra, salvo autohide/
    // intellihide ativo ou winReserve desligado (sobrepoe ao
    // revelar, sem empurrar a janela a cada hover).
    exclusiveZone: autohideMode !== "off" ? 0
        : !Config.dockOpt("winReserve") ? 0
        : winBarH
    WlrLayershell.namespace: Config.dockOpt("blur")
        && Config.panelBlur ? "sirius:dock" : "siriusnoblur:dock"

    IpcHandler { target: "sirius-dock"
        function toggle(): void { Config.set("dockEnabled", !Config.dockEnabled) }
        function opt(key: string, value: string): void {
            let v = value
            if (value === "true") v = true
            else if (value === "false") v = false
            else if (!isNaN(Number(value))) v = Number(value)
            Config.setDockOpt(key, v) } }
    property bool hovered: false
    property bool revealed: true
    readonly property bool hasActiveWindow: {
        const vals = ToplevelManager.toplevels.values || []
        return vals.some(t => t.activated)
    }
    function maybeHide() {
        if (autohideMode === "off" || hovered) { revealed = true; return }
        if (autohideMode === "intellihide" && !hasActiveWindow) {
            revealed = true; return
        }
        hideTimer.restart()
    }
    Component.onCompleted: maybeHide()
    onHoveredChanged: hovered ? (revealed = true, hideTimer.stop()) : maybeHide()
    onAutohideModeChanged: maybeHide()
    onHasActiveWindowChanged: maybeHide()
    Timer { id: hideTimer; interval: Math.max(0, Config.dockOpt("autohideDelay"))
        onTriggered: if (!root.hovered && root.autohideMode !== "off")
            root.revealed = false }

    function prettyName(id) {
        if (!id) return ""
        let s = String(id).split(".").pop().replace(/[-_]/g, " ")
        return s.charAt(0).toUpperCase() + s.slice(1)
    }
    // Resolucao de icone robusta: id com/sem ".desktop", caixa
    // diferente, icone como caminho absoluto ou nome de tema.
    function iconSource(appId) {
        const id = String(appId || "")
        const entry = DesktopEntries.byId(id)
            || DesktopEntries.byId(id + ".desktop")
            || DesktopEntries.byId(id.toLowerCase())
            || DesktopEntries.byId(id.toLowerCase() + ".desktop")
        const icon = entry && entry.icon ? String(entry.icon) : id
        if (icon.startsWith("/") ) return "file://" + icon
        if (icon.startsWith("file:") || icon.startsWith("image:"))
            return icon
        // iconPath(nome, true) devolve "" sem warning quando o tema
        // nao tem o icone; a forma com fallback gera
        // "Could not load icon ...?fallback=..." no log quando nem o
        // fallback existe no tema (caso da lixeira no tema do Rafael).
        return Quickshell.iconPath(icon, true)
            || Quickshell.iconPath("application-x-executable", true)
            || ""
    }
    // Lixeira: cadeia de nomes que temas diferentes usam, cada um
    // checado sem warning; vazio = ExtraBtn mostra glifo.
    readonly property string trashSource:
        Quickshell.iconPath("user-trash", true)
        || Quickshell.iconPath("user-trash-full", true)
        || Quickshell.iconPath("trash-empty", true)
        || Quickshell.iconPath("trash", true)
        || Quickshell.iconPath("edit-delete", true)
        || ""
    function isPinned(appId) {
        return Config.pinned.some(p => String(p).toLowerCase()
            === String(appId).toLowerCase())
    }
    function isRunning(appId) {
        const vals = ToplevelManager.toplevels.values || []
        return vals.some(t => String(t.appId).toLowerCase()
            === String(appId).toLowerCase())
    }
    function launchOrFocus(appId) {
        const vals = ToplevelManager.toplevels.values || []
        const open = vals.find(t => String(t.appId).toLowerCase()
            === String(appId).toLowerCase())
        if (open) { open.activate(); return }
        const entry = DesktopEntries.byId(appId)
        if (entry) Config.launchApp(entry)
        else Config.launchCommand([appId])
    }
    function togglePin(appId) {
        let next = Config.pinned.slice()
        if (isPinned(appId))
            next = next.filter(p => String(p).toLowerCase()
                !== String(appId).toLowerCase())
        else next.push(appId)
        Config.set("pinned", next)
    }
    function ipc(args) {
        Quickshell.execDetached(["qs", "-c", "sirius-shell", "ipc",
            "call", "sirius"].concat(args))
    }
    function toplevelFor(appId) {
        const vals = ToplevelManager.toplevels.values || []
        return vals.find(t => String(t.appId).toLowerCase()
            === String(appId).toLowerCase()) || null
    }
    // Menu de contexto (botao direito) e previa ao vivo (hover)
    property string ctxAppId: ""
    property real ctxX: 0
    property string previewAppId: ""
    property var previewTop: null
    property real previewX: 0
    property var previewCandidate: null
    // Coordenada de tela do item (menu e previa abrem sobre ele).
    // Base ancorada esquerda+direita+base: janela comeca em x=0
    // e encosta no rodape da tela.
    function screenXOf(item) {
        return item.mapToItem(null, 0, 0).x + item.width / 2
    }
    function screenYOf(item) {
        const sh = screen ? screen.height : 1080
        return sh - height + item.mapToItem(null, 0, 0).y
    }
    property real ctxY: 0
    property real previewY: 0
    function openCtx(item) {
        ctxAppId = ctxAppId === item.appId ? "" : item.appId
        ctxX = screenXOf(item); ctxY = screenYOf(item)
        previewAppId = ""
    }
    function schedulePreview(item) {
        previewCandidate = item
        previewShowTimer.restart()
    }
    function cancelPreview(item) {
        if (previewCandidate === item) previewCandidate = null
        previewShowTimer.stop()
        previewHideTimer.restart()
    }
    Timer { id: previewShowTimer; interval: 450
        onTriggered: {
            const it = root.previewCandidate
            if (!it || !it.itemHovered) return
            root.previewTop = root.toplevelFor(it.appId)
            if (!root.previewTop) return
            root.previewAppId = it.appId
            root.previewX = root.screenXOf(it)
            root.previewY = root.screenYOf(it)
        } }
    Timer { id: previewHideTimer; interval: 280
        onTriggered: if (!previewWin.hovered) root.previewAppId = "" }
    function openGroups() {
        const groups = {}; const order = []
        for (const t of (ToplevelManager.toplevels.values || [])) {
            if (Config.dockOpt("pinned") && isPinned(t.appId)) continue
            const key = String(t.appId).toLowerCase()
            if (!groups[key]) { groups[key] = { appId: t.appId, count: 0, activated: false }; order.push(groups[key]) }
            groups[key].count++
            if (t.activated) groups[key].activated = true
        }
        return order
    }
    // Workspaces da fusao (Base): mesmo ws-events.py da
    // barra, mas so roda com a dock fundida — a barra desliga o
    // dela ao esconder, nunca dois coletores.
    property int focusedWsId: -1
    property var occupiedWs: ({})
    Process { id: wsProc
        running: Config.dockFused
        command: ["python3", Quickshell.shellDir + "/scripts/ws-events.py"]
        stdout: SplitParser { onRead: line => {
            try { const d = JSON.parse(line)
                root.focusedWsId = d.active
                const occ = {}
                for (const id of d.occupied) occ[id] = true
                root.occupiedWs = occ
            } catch (e) {} } }
        onExited: wsRestart.restart() }
    Timer { id: wsRestart; interval: 2000
        onTriggered: if (Config.dockFused) wsProc.running = true }
    function movePinned(from, to) {
        let next = Config.pinned.slice()
        if (from < 0 || from >= next.length) return
        to = Math.max(0, Math.min(next.length - 1, to))
        const it = next.splice(from, 1)[0]
        next.splice(to, 0, it)
        Config.set("pinned", next)
    }


    // Faixa da borda: revela a dock escondida ao encostar o mouse.
    // Faixa fina na base (6px) quando escondida: antes a janela
    // inteira revelava e bloqueava hover/clique da janela de tras
    // numa faixa de ~90px na base.
    MouseArea {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: parent.width
        height: root.revealed ? parent.height : 6
        hoverEnabled: true; z: 10
        acceptedButtons: Qt.NoButton
        onEntered: { root.revealed = true; hideTimer.stop() }
        onExited: root.maybeHide()
    }

    Rectangle {
        id: bg
        readonly property real bgOpacity: Config.dockOpt("opacity")
        x: 0
        y: parent.height - height
        width: parent.width
        height: root.winBarH
        radius: 0
        color: Config.themeSource === "wallpaper" && !Theme.light
            ? Qt.rgba(3/255, 3/255, 8/255, bgOpacity)
            : Qt.rgba(Theme.background.r, Theme.background.g,
                      Theme.background.b, bgOpacity)
        opacity: root.revealed ? 1 : 0
        transform: Translate {
            y: root.revealed ? 0 : root.winBarH
            Behavior on y { NumberAnimation {
                duration: root.revealed ? Motion.enter : Motion.exit
                easing.type: root.revealed ? Motion.easeReveal : Motion.easeExit
                easing.overshoot: root.revealed ? Motion.overshoot : 0 } }
        }
        Behavior on opacity { NumberAnimation {
            duration: root.revealed ? Motion.enter : Motion.exit
            easing.type: root.revealed ? Motion.easeOut : Motion.easeExit } }
        Behavior on color { ColorAnimation { duration: Motion.content
            easing.type: Motion.easeOut } }

        // Acrilico da Base: brilho superior + hairline no topo
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(1,1,1,0.07) }
                GradientStop { position: 0.5; color: Qt.rgba(1,1,1,0.02) }
                GradientStop { position: 1; color: Qt.rgba(0,0,0,0.05) } } }
        Rectangle {
            anchors.top: parent.top; anchors.left: parent.left
            anchors.right: parent.right; height: 1
            color: Qt.rgba(1, 1, 1, 0.10) }

        // ===== Conteudo da Base =====
        Item {
            id: winContent
            anchors.fill: parent
            SystemClock { id: winClockObj; precision: SystemClock.Minutes }

            Row {
                id: winRow
                spacing: root.spacing
                anchors.verticalCenter: parent.verticalCenter
                x: Config.dockOpt("winAlign") === "left"
                    ? 12 + (!!Config.dockOpt("widgets") ? 330 : 0)
                        + (Config.analyzerEnabled
                            ? Config.analyzerTotalWidth(true) + 12 : 0)
                    : (parent.width - width) / 2
                Behavior on x { NumberAnimation { duration: Motion.content
                    easing.type: Motion.easeSettle } }

                // Botao Iniciar (logo da distro)
                Item {
                    visible: Config.dockOpt("winStart")
                    width: root.itemW; height: root.itemH
                    Rectangle { anchors.fill: parent; anchors.margins: 2
                        radius: 8
                        color: Qt.rgba(1,1,1, startMa.containsMouse ? 0.13 : 0)
                        Behavior on color { ColorAnimation {
                            duration: Motion.fast; easing.type: Motion.easeOut } } }
                    Item {
                        width: root.winIconSize; height: root.winIconSize
                        anchors.centerIn: parent
                        readonly property bool tinted:
                            Config.logoColorMode !== "original"
                        readonly property color tint:
                            Config.logoColorMode === "tema" ? Theme.primary
                            : Config.logoColorMode === "aleatoria"
                                ? Config.logoRandomColor : Config.logoColor
                        Image { id: startLogo; anchors.fill: parent
                            source: Config.logoSource(Config.logoDistro)
                            sourceSize.width: 64; sourceSize.height: 64
                            fillMode: Image.PreserveAspectFit
                            visible: opacity > 0.01; opacity: parent.tinted ? 0 : 1
                            Behavior on opacity { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } } }
                        MultiEffect { anchors.fill: parent; source: startLogo
                            visible: opacity > 0.01; opacity: parent.tinted ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
                            colorization: 1.0
                            colorizationColor: parent.tint
                            Behavior on colorizationColor { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } } }
                        scale: startMa.pressed ? Motion.pressScale
                            : startMa.containsMouse ? Motion.hoverScale : 1
                        Behavior on scale { NumberAnimation {
                            duration: startMa.pressed ? Motion.press
                                : Motion.hover
                            easing.type: Motion.easeSettle } }
                    }
                    Rectangle { visible: opacity > 0.01
                        opacity: startMa.containsMouse ? 1 : 0
                        scale: startMa.containsMouse ? 1 : Motion.exitScale
                        transform: Translate { y: startMa.containsMouse ? 0 : Motion.itemShift
                            Behavior on y { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } } }
                        Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                        Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.top
                        width: startTip.implicitWidth + 16; height: 24
                        radius: 8; color: Qt.rgba(0,0,0,0.85)
                        Text { id: startTip; anchors.centerIn: parent
                            text: I18n.tr("Iniciar"); color: Theme.textColor
                            font.family: Config.fontFamily
                            font.pixelSize: 11 } }
                    MouseArea { id: startMa; anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.ipc(["launcher"]) }
                }
                // Busca
                Item {
                    visible: Config.dockOpt("winSearch")
                    width: 168; height: root.itemH
                    Rectangle { anchors.fill: parent
                        anchors.topMargin: 6; anchors.bottomMargin: 6
                        radius: height / 2
                        color: Qt.rgba(1,1,1,
                            searchMa.containsMouse ? 0.16 : 0.09)
                        Behavior on color { ColorAnimation {
                            duration: Motion.fast; easing.type: Motion.easeOut } }
                        Row { anchors.left: parent.left
                            anchors.leftMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8
                            Text { text: "\uf002"; color: Theme.textColor
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                                anchors.verticalCenter: parent.verticalCenter }
                            Text { text: I18n.tr("Pesquisar")
                                color: Qt.rgba(Theme.textColor.r,
                                    Theme.textColor.g, Theme.textColor.b, 0.75)
                                font.family: Config.fontFamily
                                font.pixelSize: 13
                                anchors.verticalCenter: parent.verticalCenter } } }
                    MouseArea { id: searchMa; anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.ipc(["launcher"]) }
                }
                SiriusWinBtn { itemW: root.itemW; itemH: root.itemH; glyph: "\uf24d"; tip: I18n.tr("Visão de tarefas")
                    onTapped: root.ipc(["overview"]) }
                Repeater {
                    model: Config.dockOpt("pinned") ? Config.pinned : []
                    DockItem {
                        required property var modelData
                        required property int index
                        appId: modelData; pinned: true; pinIndex: index
                        running: root.isRunning(modelData)
                        activated: { const t = root.toplevelFor(modelData)
                            return t ? t.activated : false }
                        onActivatedApp: root.launchOrFocus(modelData)
                    }
                }
                Rectangle {
                    visible: Config.dockOpt("pinned")
                        && Config.dockOpt("showOpen")
                        && Config.pinned.length > 0
                    width: 1; height: root.winIconSize
                    anchors.verticalCenter: parent.verticalCenter
                    color: Qt.rgba(1, 1, 1, 0.16)
                }
                Repeater {
                    model: Config.dockOpt("showOpen") ? root.openGroups() : []
                    DockItem {
                        required property var modelData
                        appId: modelData.appId; pinned: false
                        running: true; activated: modelData.activated
                        windowCount: modelData.count
                        onActivatedApp: root.launchOrFocus(modelData.appId)
                    }
                }
                Rectangle {
                    visible: Config.dockOpt("trash")
                    width: 1; height: root.winIconSize
                    anchors.verticalCenter: parent.verticalCenter
                    color: Qt.rgba(1, 1, 1, 0.16)
                }
                ExtraBtn { visible: Config.dockOpt("trash") }
            }

            // Esquerda da Base: workspaces (a barra sumiu, eles
            // vivem aqui; clique foca, nunca abre overview).
            Row { visible: !!Config.dockOpt("widgets")
                anchors.left: parent.left; anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter; spacing: 4
                Repeater { model: 10
                    Item { required property int index
                        readonly property int wsId: index + 1
                        readonly property bool active: root.focusedWsId === wsId
                        readonly property bool occupied: root.occupiedWs[wsId] === true
                        width: active ? 40 : occupied ? 28 : 22; height: 24
                        anchors.verticalCenter: parent.verticalCenter
                        Behavior on width { NumberAnimation { duration: Motion.content; easing.type: Motion.easeSettle } }
                        Rectangle { anchors.fill: parent; radius: 12
                            color: parent.active ? Theme.primary
                                : parent.occupied ? Design.activeBgStrong
                                : Design.surface2
                            opacity: parent.active || parent.occupied ? 1 : 0.55
                            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } } }
                        Text { anchors.centerIn: parent; text: parent.wsId
                            color: parent.active ? Theme.onPrimaryColor
                                : parent.occupied ? Design.ink : Design.faint
                            font.family: Config.fontFamily
                            font.pixelSize: Design.textCaption
                            font.weight: parent.active || parent.occupied
                                ? Design.weightStrong : Design.weightBody }
                        MouseArea { anchors.fill: parent; hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Quickshell.execDetached(["hyprctl",
                                "dispatch", "hl.dsp.focus({ workspace = "
                                + parent.wsId + " })"]) } } } }
            // Direita: status + bandeja + relogio/data + desktop
            Row {
                anchors.right: parent.right; anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                SiriusWinBtn { itemW: root.itemW; itemH: root.itemH; glyph: "\uf1eb"; tip: I18n.tr("Rede")
                    onTapped: root.ipc(["panel", "network"]) }
                SiriusWinBtn { itemW: root.itemW; itemH: root.itemH; glyph: "\uf294"; tip: "Bluetooth"
                    onTapped: root.ipc(["panel", "bluetooth"]) }
                SiriusWinBtn { itemW: root.itemW; itemH: root.itemH; glyph: "\uf028"; tip: I18n.tr("Áudio")
                    onTapped: root.ipc(["panel", "audio"]) }
                SiriusWinBtn { itemW: root.itemW; itemH: root.itemH; glyph: "\uf0ea"; tip: "Clipboard"
                    onTapped: root.ipc(["panel", "clipboard"]) }
                SiriusWinBtn { itemW: root.itemW; itemH: root.itemH; glyph: "\uf11b"; tip: I18n.tr("Bateria")
                    onTapped: root.ipc(["panel", "battery"]) }
                SiriusWinBtn { itemW: root.itemW; itemH: root.itemH; glyph: Config.dnd ? "\uf1f6" : "\uf0f3"
                    tip: I18n.tr("Notificações")
                    onTapped: root.ipc(["notifications"]) }
                SiriusWinBtn { itemW: root.itemW; itemH: root.itemH; glyph: "\uf0f4"; tip: I18n.tr("Cafeína")
                    glyphColor: Caffeine.active ? Theme.primary
                        : Theme.textColor
                    onTapped: Caffeine.toggle() }
                SiriusWinBtn { itemW: root.itemW; itemH: root.itemH; glyph: "\uf186"; tip: "Moon"
                    glyphColor: Theme.primary
                    onTapped: root.ipc(["moon"]) }
                Row {
                    visible: Config.dockOpt("winTray")
                    spacing: 2
                    anchors.verticalCenter: parent.verticalCenter
                    Repeater { model: SystemTray.items
                        Item { required property var modelData
                            width: 30; height: root.itemH
                            Rectangle { anchors.fill: parent
                                anchors.margins: 3; radius: 7
                                color: Qt.rgba(1,1,1,
                                    trayMa.containsMouse ? 0.13 : 0)
                                Behavior on color { ColorAnimation {
                                    duration: Motion.fast; easing.type: Motion.easeOut } } }
                            Image { width: 17; height: 17
                                anchors.centerIn: parent
                                source: modelData.icon
                                fillMode: Image.PreserveAspectFit }
                            MouseArea { id: trayMa; anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton
                                    | Qt.RightButton
                                onClicked: mouse =>
                                    mouse.button === Qt.RightButton
                                    ? modelData.secondaryActivate()
                                    : modelData.activate() } } }
                }
                Item {
                    visible: Config.dockOpt("winClock")
                    width: 76; height: root.itemH
                    Rectangle { anchors.fill: parent; anchors.margins: 2
                        radius: 8
                        color: Qt.rgba(1,1,1,
                            clockMa.containsMouse ? 0.13 : 0)
                        Behavior on color { ColorAnimation {
                            duration: Motion.fast; easing.type: Motion.easeOut } } }
                    Column { anchors.centerIn: parent; spacing: 0
                        Text { anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatDateTime(winClockObj.date, "HH:mm")
                            color: Theme.textColor
                            font.family: Config.fontFamily
                            font.pixelSize: 13 }
                        Text { anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatDateTime(winClockObj.date,
                                "dd/MM/yyyy")
                            color: Qt.rgba(Theme.textColor.r,
                                Theme.textColor.g, Theme.textColor.b, 0.8)
                            font.family: Config.fontFamily
                            font.pixelSize: 11 } }
                    MouseArea { id: clockMa; anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.ipc(["panel", "calendar"]) }
                }
                Item { width: 8; height: root.winBarH
                    Rectangle { anchors.fill: parent
                        color: Qt.rgba(1,1,1,
                            deskMa.containsMouse ? 0.16 : 0)
                        Behavior on color { ColorAnimation {
                            duration: Motion.fast; easing.type: Motion.easeOut } } }
                    MouseArea { id: deskMa; anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.ipc(["overview"]) } }
            }
        }

        // HoverHandler (nao MouseArea): recebe o hover mesmo sobre
        // os itens, sem roubar clique deles.
        HoverHandler {
            onHoveredChanged: root.hovered = hovered
        }
    }

    component DockItem: Item {
        id: item
        property string appId: ""
        property bool pinned: false
        property int pinIndex: -1
        property bool running: false
        property bool activated: false
        property int windowCount: 1
        signal activatedApp()
        width: root.itemW; height: root.itemH
        property bool itemHovered: false
        property bool suppressClick: false

        Rectangle {
            anchors.fill: parent; anchors.margins: 2
            radius: 12
            color: Qt.rgba(1, 1, 1, item.itemHovered ? 0.16
                : item.activated ? 0.12 : 0)
            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        }
        Image {
            id: appIcon
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: (root.itemH - root.winIconSize) / 2 + 2
            width: root.winIconSize
            height: width
            sourceSize.width: root.iconSize * 3
            sourceSize.height: root.iconSize * 3
            scale: itemMa.pressed ? Motion.pressScale : 1
            transformOrigin: Item.Bottom
            property bool triedFallback: false
            source: root.iconSource(item.appId)
            onStatusChanged: {
                if (status === Image.Error && !triedFallback) {
                    triedFallback = true
                    source = Quickshell.iconPath(
                        "application-x-executable", true)
                }
            }
            fillMode: Image.PreserveAspectFit
            Behavior on scale { NumberAnimation {
                duration: itemMa.pressed ? Motion.press : Motion.hover
                easing.type: Motion.easeSettle } }
        }
        // Indicador de janela aberta: tamanho fixo + escala
        // (transform), sem animar width/height nem empurrar os
        // vizinhos.
        Rectangle {
            readonly property real targetW: item.activated ? 20 : 6
            visible: opacity > 0.01
            opacity: root.showIndicators && item.running ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
            x: (parent.width - width) / 2
            y: parent.height - height - 2
            width: 22
            height: 5
            transformOrigin: Item.Bottom
            transform: Scale {
                xScale: parent.targetW / parent.width
                yScale: 3 / parent.height
                Behavior on xScale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                Behavior on yScale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
            }
            radius: 2.5
            color: item.activated ? Theme.primary
                : Qt.rgba(1, 1, 1, 0.55)
            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        }
        Rectangle {
            visible: item.windowCount > 1
            anchors.right: parent.right; anchors.top: parent.top
            anchors.rightMargin: 1; anchors.topMargin: 1
            width: Math.max(16, badgeText.implicitWidth + 7); height: 16
            radius: 8; color: Theme.primary; z: 5
            Text { id: badgeText; anchors.centerIn: parent
                text: item.windowCount; color: Theme.onPrimaryColor
                font.family: Config.fontFamily; font.pixelSize: 10
                font.weight: Font.Bold }
        }
        // Tooltip no hover (a previa ao vivo substitui em app aberto)
        Rectangle { id: itemTip
            readonly property bool shown: item.itemHovered && root.revealed
                && !(item.running && Config.dockOpt("preview"))
            visible: opacity > 0.01
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.top
            width: tipText.implicitWidth + 16; height: 24; radius: 12
            color: Theme.panelColor
            opacity: shown ? 1 : 0
            scale: shown ? 1 : Motion.exitScale
            anchors.bottomMargin: 4
            transform: Translate { y: itemTip.shown ? 0 : Motion.itemShift
                Behavior on y { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } } }
            Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
            Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
            Text { id: tipText; anchors.centerIn: parent
                text: root.prettyName(item.appId)
                color: Theme.textColor
                font.family: Config.fontFamily
                font.pixelSize: 11 }
        }
        MouseArea {
            id: itemMa
            anchors.fill: parent; hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onEntered: { item.itemHovered = true
                if (item.running && Config.dockOpt("preview"))
                    root.schedulePreview(item) }
            onExited: { item.itemHovered = false
                root.cancelPreview(item) }
            onClicked: mouse => {
                if (item.suppressClick) { item.suppressClick = false; return }
                if (mouse.button === Qt.RightButton) {
                    root.openCtx(item)
                }
                else item.activatedApp()
            }
        }
        // Arrastar fixado reordena
        DragHandler {
            enabled: item.pinned
            target: null
            yAxis.enabled: false
            onActiveChanged: {
                if (active) return
                if (Math.abs(translation.x) > 10)
                    item.suppressClick = true
                const step = item.width + root.spacing
                const shift = Math.round(translation.x / Math.max(1, step))
                if (shift !== 0)
                    root.movePinned(item.pinIndex, item.pinIndex + shift)
            }
        }
    }

    // Lixeira da Base (opcao trash): icone do tema, glifo se o
    // tema nao tiver nenhum.
    component ExtraBtn: Item {
        id: extra
        width: root.itemW; height: root.itemH
        Rectangle {
            anchors.fill: parent; anchors.margins: 2
            radius: 12
            color: Qt.rgba(1, 1, 1, extraMa.containsMouse ? 0.16 : 0)
            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        }
        Image {
            visible: root.trashSource !== ""
            anchors.centerIn: parent
            width: root.winIconSize; height: width
            sourceSize.width: root.iconSize * 3
            sourceSize.height: root.iconSize * 3
            source: root.trashSource
            fillMode: Image.PreserveAspectFit
            scale: extraMa.pressed ? Motion.pressScale
                : extraMa.containsMouse ? Motion.hoverScale : 1
            Behavior on scale { NumberAnimation {
                duration: extraMa.pressed ? Motion.press : Motion.hover
                easing.type: Motion.easeSettle } }
        }
        Text {
            visible: root.trashSource === ""
            anchors.centerIn: parent
            text: "\uf1f8"
            color: Theme.textColor
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: root.winIconSize * 0.8
            scale: extraMa.pressed ? Motion.pressScale
                : extraMa.containsMouse ? Motion.hoverScale : 1
            Behavior on scale { NumberAnimation {
                duration: extraMa.pressed ? Motion.press : Motion.hover
                easing.type: Motion.easeSettle } }
        }
        Rectangle { id: extraTipBox
            readonly property bool shown: extraMa.containsMouse && root.revealed
            visible: opacity > 0.01
            opacity: shown ? 1 : 0
            scale: shown ? 1 : Motion.exitScale
            anchors.bottomMargin: 4
            transform: Translate { y: extraTipBox.shown ? 0 : Motion.itemShift
                Behavior on y { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } } }
            Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
            Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.top
            width: extraTip.implicitWidth + 16; height: 24; radius: 12
            color: Theme.panelColor
            Text { id: extraTip; anchors.centerIn: parent
                text: I18n.tr("Lixeira")
                color: Theme.textColor
                font.family: Config.fontFamily
                font.pixelSize: 11 }
        }
        MouseArea { id: extraMa; anchors.fill: parent
            hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            onClicked: Quickshell.execDetached(["gio", "open", "trash://"]) }
    }

    component CtxItem: Item {
        property string glyph: ""
        property string label: ""
        signal tapped()
        width: parent.width; height: 38
        scale: ctxMa.pressed ? Motion.rowPressScale : 1
        Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
        Rectangle { anchors.fill: parent; radius: 8
            color: Qt.rgba(1,1,1,
                ctxMa.containsMouse ? 0.12 : 0)
            Behavior on color { ColorAnimation {
                duration: Motion.fast; easing.type: Motion.easeOut } } }
        Row { anchors.left: parent.left; anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Text { text: glyph; color: Theme.textColor
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 14
                anchors.verticalCenter: parent.verticalCenter }
            Text { text: label; color: Theme.textColor
                font.family: Config.fontFamily
                font.pixelSize: 13
                anchors.verticalCenter: parent.verticalCenter } }
        MouseArea { id: ctxMa; anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tapped() }
    }

    // Previa ao vivo da janela (hover num app aberto)
    PanelWindow {
        id: previewWin
        property bool hovered: false
        readonly property bool shown: root.previewAppId !== ""
            && root.previewTop !== null
        visible: shown || previewCard.opacity > 0.01
        anchors.bottom: true; anchors.left: true
        margins.bottom: Math.max(8, (screen ? screen.height : 1080) - root.previewY + 10)
        margins.left: Math.max(8, Math.min(root.previewX - 132,
            (screen ? screen.width : 1920) - 272))
        implicitWidth: 264; implicitHeight: 196
        color: "transparent"; exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: Config.dockOpt("blur") && Config.panelBlur
            ? "sirius:dockpreview" : "siriusnoblur:dockpreview"
        Rectangle {
            id: previewCard
            anchors.fill: parent; radius: 12
            color: Qt.rgba(3/255, 3/255, 8/255, 0.82)
            opacity: previewWin.shown ? 1 : 0
            scale: previewWin.shown ? 1 : Motion.exitScale
            transformOrigin: Item.Bottom
            transform: Translate { y: previewWin.shown ? 0 : Motion.itemShift
                Behavior on y { NumberAnimation {
                    duration: previewWin.shown ? Motion.content : Motion.exit
                    easing.type: previewWin.shown ? Motion.easeSettle : Motion.easeExit } } }
            Behavior on opacity { NumberAnimation {
                duration: previewWin.shown ? Motion.content : Motion.exit
                easing.type: previewWin.shown ? Motion.easeOut : Motion.easeExit } }
            Behavior on scale { NumberAnimation {
                duration: previewWin.shown ? Motion.content : Motion.exit
                easing.type: previewWin.shown ? Motion.easeReveal : Motion.easeExit
                easing.overshoot: previewWin.shown ? Motion.overshoot : 0 } }
            Column { anchors.fill: parent; anchors.margins: 10; spacing: 8
                Row { spacing: 8
                    Image { width: 18; height: 18
                        anchors.verticalCenter: parent.verticalCenter
                        source: root.iconSource(root.previewAppId)
                        fillMode: Image.PreserveAspectFit }
                    Text { width: 210; elide: Text.ElideRight
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.previewTop
                            ? (root.previewTop.title
                               || root.prettyName(root.previewAppId)) : ""
                        color: Theme.textColor
                        font.family: Config.fontFamily
                    font.pixelSize: 12 } }
                Rectangle { width: parent.width; height: 142; radius: 8
                    color: Qt.rgba(1,1,1,0.05); clip: true
                    ScreencopyView { anchors.fill: parent
                        captureSource: root.previewTop
                        live: previewWin.shown } } }
            MouseArea { anchors.fill: parent; hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: { previewWin.hovered = true
                    previewHideTimer.stop() }
                onExited: { previewWin.hovered = false
                    previewHideTimer.restart() }
                onClicked: { if (root.previewTop) root.previewTop.activate()
                    root.previewAppId = "" } }
        }
    }

    // Menu de contexto do botao direito
    PanelWindow {
        id: ctxWin
        readonly property bool shown: root.ctxAppId !== ""
        visible: shown || ctxCard.opacity > 0.01
        anchors.bottom: true; anchors.left: true
        margins.bottom: Math.max(8, (screen ? screen.height : 1080) - root.ctxY + 10)
        margins.left: Math.max(8, Math.min(root.ctxX - 115,
            (screen ? screen.width : 1920) - 238))
        implicitWidth: 230
        implicitHeight: ctxCol.implicitHeight + 16
        color: "transparent"; exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: Config.dockOpt("blur") && Config.panelBlur
            ? "sirius:dockmenu" : "siriusnoblur:dockmenu"
        WlrLayershell.keyboardFocus: shown
            ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        Shortcut { sequence: "Escape"; enabled: ctxWin.shown
            onActivated: root.ctxAppId = "" }
        Rectangle {
            id: ctxCard
            anchors.fill: parent; radius: 12
            color: Qt.rgba(3/255, 3/255, 8/255, 0.86)
            opacity: ctxWin.shown ? 1 : 0
            scale: ctxWin.shown ? 1 : Motion.exitScale
            transformOrigin: Item.Bottom
            transform: Translate { y: ctxWin.shown ? 0 : Motion.itemShift
                Behavior on y { NumberAnimation {
                    duration: ctxWin.shown ? Motion.content : Motion.exit
                    easing.type: ctxWin.shown ? Motion.easeSettle : Motion.easeExit } } }
            Behavior on opacity { NumberAnimation {
                duration: ctxWin.shown ? Motion.content : Motion.exit
                easing.type: ctxWin.shown ? Motion.easeOut : Motion.easeExit } }
            Behavior on scale { NumberAnimation {
                duration: ctxWin.shown ? Motion.content : Motion.exit
                easing.type: ctxWin.shown ? Motion.easeReveal : Motion.easeExit
                easing.overshoot: ctxWin.shown ? Motion.overshoot : 0 } }
            Column { id: ctxCol
                anchors.left: parent.left; anchors.right: parent.right
                anchors.top: parent.top; anchors.margins: 8; spacing: 2
                CtxItem { glyph: "\uf04b"
                    label: root.isRunning(root.ctxAppId)
                        ? I18n.tr("Focar janela") : I18n.tr("Abrir")
                    onTapped: { root.launchOrFocus(root.ctxAppId)
                        root.ctxAppId = "" } }
                CtxItem { glyph: "\uf08d"
                    label: root.isPinned(root.ctxAppId)
                        ? I18n.tr("Desafixar da dock") : I18n.tr("Fixar na dock")
                    onTapped: { root.togglePin(root.ctxAppId)
                        root.ctxAppId = "" } }
                Rectangle { visible: root.isRunning(root.ctxAppId)
                    width: parent.width; height: 1
                    color: Qt.rgba(1,1,1,0.12) }
                CtxItem { visible: root.isRunning(root.ctxAppId)
                    glyph: "\uf00d"; label: I18n.tr("Fechar janela")
                    onTapped: { const t = root.toplevelFor(root.ctxAppId)
                        if (t) t.close()
                        root.ctxAppId = "" } }
            }
        }
    }
}
