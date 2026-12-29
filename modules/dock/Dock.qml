import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.SystemTray
import QtQuick.Effects
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../services"

// Dock da Sirius: estilos selecionaveis nas configuracoes, cada um com
// opcoes proprias persistidas (Config.dockStyleSettings[estilo]).
// Estilos: mac, minimalista, windows, esquerda, direita, pilula,
// transparente, rotulos. Clique direito num app aberto fixa; num fixado,
// desafixa. Arrastar um fixado reordena.
PanelWindow {
    id: root
    visible: Config.dockEnabled
    readonly property string style: Config.dockStyle || "mac"
    readonly property string pos: Config.dockOpt("position")
    readonly property bool vertical: pos === "left" || pos === "right"
    readonly property bool fullBar: style === "windows"
    // Estilo Windows: taskbar largura total estilo Windows 11 (Iniciar,
    // busca, apps centralizados, bandeja + relogio a direita, previa
    // ao vivo no hover, menu de contexto no botao direito).
    readonly property bool winMode: style === "windows"
    // Cada estilo e fiel a sua referencia, nao so parametros:
    // mac=macOS (vidro claro, icones grandes, separador+lixeira, ponto),
    // minimalista=GNOME dash (tiles escuros, mostrar apps),
    // esquerda=Ubuntu (vertical colada, altura total, indicador laranja),
    // direita=KDE Plasma (painel flutuante, kickoff, sublinhado),
    // pilula=Plank (base colada, brilho superior, zoom),
    // transparente=icones flutuantes sem fundo, rotulos=classica
    // (botoes largos icone+texto).
    readonly property bool macMode: style === "mac"
    readonly property bool gnomeMode: style === "minimalista"
    readonly property bool ubuntuMode: style === "esquerda"
    readonly property bool kdeMode: style === "direita"
    readonly property bool plankMode: style === "pilula"
    readonly property bool floatMode: style === "transparente"
    readonly property bool classicMode: style === "rotulos"
    readonly property int iconSize: Math.max(24, Math.min(64, Config.dockOpt("iconSize") || 52))
    // Windows: icone tem teto proprio. iconSize guardado de outro
    // estilo (ex.: 64 do mac) nao pode estourar a taskbar.
    readonly property int winIconSize: Math.min(iconSize, 36)
    readonly property int winBarH: winIconSize + 28
    readonly property real magnification: Math.max(0, Math.min(1, Config.dockOpt("magnification") || 0))
    readonly property int spacing: Config.dockOpt("spacing")
    readonly property bool showLabels: Config.dockOpt("labels")
    readonly property bool showIndicators: Config.dockOpt("indicators")
    readonly property string autohideMode: Config.dockOpt("autohide")
    readonly property int labelH: showLabels && !classicMode ? 15 : 0
    readonly property int itemW: winMode ? winIconSize + 20
        : classicMode ? iconSize + 104
        : gnomeMode || ubuntuMode || kdeMode ? iconSize + 18
        : macMode ? iconSize + 8 : iconSize + 12
    readonly property int itemH: winMode ? winBarH - 8
        : classicMode ? 48
        : gnomeMode || ubuntuMode || kdeMode ? iconSize + 18
        : macMode ? iconSize + 24 : iconSize + 16 + labelH
    readonly property int thickness: winMode ? winBarH
        : (vertical ? itemW : itemH) + (fullBar ? 10 : 16)
    // Magnificacao: no mac o fundo/vidro e FIXO e o icone cresce
    // dentro do slot (pedido do Rafael; vidro esticando tambem
    // fazia os apps tremerem por feedback de layout). Nos outros
    // estilos o item cresce empurrando os vizinhos. A janela guarda
    // respiro fixo pro crescimento maximo + tooltip.
    readonly property int magRoom: Math.ceil(iconSize * magnification)
    readonly property int bgPadW: gnomeMode ? 16 : macMode ? 18
        : floatMode ? 8 : 22
    readonly property int bgPadH: macMode ? 10 : plankMode ? 8
        : floatMode ? 4 : 14
    readonly property int bgGap: flushEdge ? 0 : Math.max(0, Math.round(
        ((vertical ? thickness + 24 : thickness + 26)
        - ((vertical ? itemW : itemH)
        + (vertical ? bgPadW : bgPadH))) / 2))

    anchors.bottom: pos === "bottom" || fullBar && pos !== "top"
        || (ubuntuMode && vertical)
    anchors.top: pos === "top" || (ubuntuMode && vertical)
    anchors.left: pos === "left" || fullBar
    anchors.right: pos === "right" || fullBar
    margins.bottom: fullBar || plankMode || ubuntuMode ? 0
        : macMode ? 8 : floatMode ? 16 : 10
    margins.top: fullBar || ubuntuMode ? 0
        : (Config.barPosition === "top" && pos === "top"
        ? Config.barThickness + Config.barMargin + 10 : 10)
    margins.left: fullBar || ubuntuMode ? 0 : 10
    margins.right: fullBar || ubuntuMode ? 0 : 10
    // Estilos que empurram vizinhos (fora mac/windows/rotulos, de
    // slot fixo): o conteudo cresce ~1,4x magRoom no pico da
    // gaussiana. Sem respiro reservado a JANELA redimensionava a
    // cada frame do hover (configure do compositor + regiao de
    // blur mudando). Reservar 2x magRoom no eixo do crescimento
    // mantem a superficie fixa; o fundo continua crescendo dentro
    // dela, mesma sensacao. Magnificacao 0 = magRoom 0, nada muda.
    readonly property int magGrowRoom: (macMode || winMode
        || classicMode) ? 0 : magRoom * 2
    implicitWidth: vertical ? thickness + 24 + magRoom
        : Math.max(content.implicitWidth + 40 + magGrowRoom, 120)
    implicitHeight: vertical
        ? Math.max(content.implicitHeight + 40 + magGrowRoom, 120)
        : winMode ? winBarH + 36 : thickness + 26 + magRoom + 28
    color: "transparent"
    // Espaco exclusivo em todos os estilos: reserva da borda da tela
    // ate a borda externa do fundo visual (bg), contando margem e o
    // respiro da janela (magnificacao/tooltip). Autohide/intellihide
    // ativo nao reserva: a dock sobrepoe ao revelar, sem empurrar a
    // janela a cada hover. Windows respeita a opcao winReserve.
    readonly property bool flushEdge: winMode || plankMode
        || (ubuntuMode && vertical)
    // O compositor soma a margem da borda ao exclusiveZone.
    readonly property int reserveZone: {
        const winT = vertical ? thickness + 24
            : winMode ? winBarH + 36 : thickness + 26
        const bgT = vertical ? itemW + bgPadW
            : winMode ? winBarH : itemH + bgPadH
        const pad = flushEdge ? 0 : Math.max(0, (winT - bgT) / 2)
        return Math.round(pad + bgT)
    }
    exclusiveZone: autohideMode !== "off" ? 0
        : winMode && !Config.dockOpt("winReserve") ? 0
        : reserveZone
    WlrLayershell.namespace: Config.dockOpt("blur") && Config.panelBlur
        ? "sirius:dock" : "siriusnoblur:dock"

    IpcHandler { target: "sirius-dock"
        function style(name: string): void { Config.setDockStyle(name) }
        function toggle(): void { Config.set("dockEnabled", !Config.dockEnabled) }
        // Debug de geometria: simula hover sem mover o mouse dele
        function hover(pos: string): void {
            root.hovered = true; root.mousePos = Number(pos) }
        function hoveroff(): void {
            root.hovered = false; root.mousePos = -999 }
        function opt(key: string, value: string): void {
            let v = value
            if (value === "true") v = true
            else if (value === "false") v = false
            else if (!isNaN(Number(value))) v = Number(value)
            Config.setDockOpt(key, v) } }
    property real mousePos: -999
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
    function openCtx(item) {
        ctxAppId = ctxAppId === item.appId ? "" : item.appId
        ctxX = item.mapToItem(bg, 0, 0).x + item.width / 2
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
            root.previewX = it.mapToItem(bg, 0, 0).x + it.width / 2
        } }
    Timer { id: previewHideTimer; interval: 280
        onTriggered: if (!previewWin.hovered) root.previewAppId = "" }
    function movePinned(from, to) {
        let next = Config.pinned.slice()
        if (from < 0 || from >= next.length) return
        to = Math.max(0, Math.min(next.length - 1, to))
        const it = next.splice(from, 1)[0]
        next.splice(to, 0, it)
        Config.set("pinned", next)
    }

    // Faixa da borda: revela a dock escondida ao encostar o mouse.
    MouseArea {
        anchors.fill: parent; hoverEnabled: true
        acceptedButtons: Qt.NoButton
        onEntered: { root.revealed = true; hideTimer.stop() }
    }

    Rectangle {
        id: bg
        readonly property real bgOpacity: Config.dockOpt("opacity")
        x: root.winMode || (root.ubuntuMode && root.vertical) ? 0
            : root.vertical && root.pos === "left" ? root.bgGap
            : root.vertical && root.pos === "right"
                ? parent.width - width - root.bgGap
            : (parent.width - width) / 2
        y: root.winMode || root.plankMode ? parent.height - height
            : (root.ubuntuMode && root.vertical) ? 0
            : root.vertical ? (parent.height - height) / 2
            : root.pos === "top" ? root.bgGap
            : parent.height - height - root.bgGap
        width: root.fullBar && !root.vertical ? parent.width
            : content.implicitWidth + root.bgPadW
        height: root.winMode ? root.winBarH
            : (root.ubuntuMode && root.vertical) ? parent.height
            : root.fullBar && root.vertical ? parent.height
            : content.implicitHeight + root.bgPadH
        radius: root.ubuntuMode && root.vertical ? 0
            : root.plankMode ? 14
            : Math.min(Config.dockOpt("radius"), height / 2)
        border.width: root.macMode || root.kdeMode ? 1 : 0
        border.color: root.macMode ? Qt.rgba(1, 1, 1, 0.55)
            : Qt.rgba(1, 1, 1, 0.14)
        color: root.macMode
            ? Qt.rgba(0.90, 0.93, 0.97, Math.min(0.85, bgOpacity + 0.28))
            : root.gnomeMode ? Qt.rgba(0.12, 0.12, 0.14, Math.max(bgOpacity, 0.85))
            : root.ubuntuMode ? Qt.rgba(0.15, 0.10, 0.13, Math.max(bgOpacity, 0.9))
            : root.plankMode ? Qt.rgba(0.07, 0.07, 0.09, Math.max(bgOpacity, 0.45))
            : Config.themeSource === "wallpaper" && !Theme.light
            ? Qt.rgba(3/255, 3/255, 8/255, bgOpacity)
            : Qt.rgba(Theme.background.r, Theme.background.g,
                      Theme.background.b, bgOpacity)
        opacity: root.revealed ? 1 : 0
        transform: Translate {
            x: root.revealed ? 0 : (root.pos === "left" ? -root.thickness
                : root.pos === "right" ? root.thickness : 0)
            y: root.revealed ? 0 : (root.pos === "top" ? -root.thickness
                : root.pos === "bottom" ? root.thickness : 0)
            Behavior on x { NumberAnimation {
                duration: root.revealed ? Motion.enter : Motion.exit
                easing.type: root.revealed ? Motion.easeReveal : Motion.easeExit
                easing.overshoot: root.revealed ? Motion.overshoot : 0 } }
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
        Behavior on border.color { ColorAnimation { duration: Motion.content
            easing.type: Motion.easeOut } }
        Behavior on radius { NumberAnimation { duration: Motion.content
            easing.type: Motion.easeSettle } }

        // Acrilico Windows: brilho superior + hairline no topo
        Rectangle { visible: opacity > 0.01
            opacity: root.winMode ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
            anchors.fill: parent
            radius: parent.radius
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(1,1,1,0.07) }
                GradientStop { position: 0.5; color: Qt.rgba(1,1,1,0.02) }
                GradientStop { position: 1; color: Qt.rgba(0,0,0,0.05) } } }
        Rectangle { visible: opacity > 0.01
            opacity: root.winMode ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
            anchors.top: parent.top; anchors.left: parent.left
            anchors.right: parent.right; height: 1
            color: Qt.rgba(1, 1, 1, 0.10) }
        // Brilho superior do vidro (macOS) e do Plank
        Rectangle { visible: opacity > 0.01
            opacity: root.macMode || root.plankMode ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
            anchors.top: parent.top; anchors.topMargin: 1
            anchors.left: parent.left; anchors.leftMargin: 14
            anchors.right: parent.right; anchors.rightMargin: 14
            height: 1
            color: Qt.rgba(1, 1, 1, root.macMode ? 0.65 : 0.28) }

        GridLayout {
            id: content
            // Visibilidade pelo modo-alvo, nunca pela opacidade
            // animada: com visible preso a opacity>0.01 a troca de
            // estilo podia deixar o conteudo invisivel (pilula vazia
            // no mac/GNOME/Plank) mesmo com os slots no lugar.
            visible: !root.winMode
            enabled: !root.winMode
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: root.ubuntuMode && root.vertical
                ? undefined : parent.verticalCenter
            anchors.top: root.ubuntuMode && root.vertical
                ? parent.top : undefined
            anchors.topMargin: root.ubuntuMode && root.vertical ? 14 : 0
            columns: root.vertical ? 1 : 999
            rows: root.vertical ? 999 : 1
            columnSpacing: root.spacing
            rowSpacing: root.spacing

            // KDE: botao Kickoff (logo) no inicio do painel
            ExtraBtn { visible: root.kdeMode; kind: "logo" }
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
                visible: Config.dockOpt("pinned") && Config.dockOpt("showOpen")
                    && Config.pinned.length > 0
                Layout.preferredWidth: root.vertical ? root.iconSize : 1
                Layout.preferredHeight: root.vertical ? 1 : root.iconSize
                Layout.alignment: Qt.AlignCenter
                color: Design.hairline
            }
            Repeater {
                model: Config.dockOpt("showOpen")
                    ? ToplevelManager.toplevels.values.filter(t =>
                        !(Config.dockOpt("pinned") && root.isPinned(t.appId))) : []
                DockItem {
                    required property var modelData
                    appId: modelData.appId; pinned: false
                    running: true; activated: modelData.activated
                    onActivatedApp: modelData.activate()
                }
            }
            // macOS: separador + Lixeira na ponta, como no Mac
            Rectangle {
                visible: root.macMode
                Layout.preferredWidth: root.vertical ? root.iconSize : 1
                Layout.preferredHeight: root.vertical ? 1 : root.iconSize
                Layout.alignment: Qt.AlignCenter
                color: Qt.rgba(0, 0, 0, 0.22)
            }
            ExtraBtn { visible: root.macMode; kind: "trash" }
            // GNOME: grade "mostrar aplicativos" no fim da dash
            ExtraBtn { visible: root.gnomeMode; kind: "apps" }
        }

        // Ubuntu: mostrar aplicativos fixo no rodape da barra
        ExtraBtn { visible: root.ubuntuMode && root.vertical
            kind: "apps"
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 16 }


        // ===== Taskbar Windows 11 =====
        Item {
            id: winContent
            visible: root.winMode
            enabled: root.winMode
            anchors.fill: parent
            SystemClock { id: winClockObj; precision: SystemClock.Minutes }

            Row {
                id: winRow
                spacing: root.spacing
                anchors.verticalCenter: parent.verticalCenter
                x: Config.dockOpt("winAlign") === "left" ? 12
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
                            text: "Iniciar"; color: Theme.textColor
                            font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking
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
                            Text { text: "Pesquisar"
                                color: Qt.rgba(Theme.textColor.r,
                                    Theme.textColor.g, Theme.textColor.b, 0.75)
                                font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking
                                font.pixelSize: 13
                                anchors.verticalCenter: parent.verticalCenter } } }
                    MouseArea { id: searchMa; anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.ipc(["launcher"]) }
                }
                WinBtn { glyph: "\uf24d"; tip: "Visão de tarefas"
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
                    model: Config.dockOpt("showOpen")
                        ? ToplevelManager.toplevels.values.filter(t =>
                            !(Config.dockOpt("pinned")
                              && root.isPinned(t.appId))) : []
                    DockItem {
                        required property var modelData
                        appId: modelData.appId; pinned: false
                        running: true; activated: modelData.activated
                        onActivatedApp: modelData.activate()
                    }
                }
            }

            // Direita: bandeja + relogio/data + mostrar area de trabalho
            Row {
                anchors.right: parent.right; anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                WinBtn { glyph: Config.dnd ? "\uf1f6" : "\uf0f3"
                    tip: "Notificações"
                    onTapped: root.ipc(["notifications"]) }
                WinBtn { glyph: "\uf0f4"; tip: "Cafeína"
                    glyphColor: Caffeine.active ? Theme.primary
                        : Theme.textColor
                    onTapped: Caffeine.toggle() }
                WinBtn { glyph: "\uf186"; tip: "Moon"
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
                    font.letterSpacing: Design.tracking
                            font.pixelSize: 13 }
                        Text { anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatDateTime(winClockObj.date,
                                "dd/MM/yyyy")
                            color: Qt.rgba(Theme.textColor.r,
                                Theme.textColor.g, Theme.textColor.b, 0.8)
                            font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking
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

        // HoverHandler (nao MouseArea): recebe a posicao mesmo sobre
        // os itens, sem roubar clique deles. Com MouseArea atras do
        // conteudo a magnificacao nunca disparava no hover real.
        HoverHandler {
            onHoveredChanged: {
                root.hovered = hovered
                if (!hovered) root.mousePos = -999
            }
            // Round: deadband de 1px, sem tremor subpixel parado
            onPointChanged: root.mousePos = Math.round(
                (root.vertical ? point.position.y : point.position.x)
                - (root.vertical ? content.y : content.x))
        }
    }

    component DockItem: Item {
        id: item
        property string appId: ""
        property bool pinned: false
        property int pinIndex: -1
        property bool running: false
        property bool activated: false
        signal activatedApp()
        // mac: slot FIXO — o fundo/vidro nao estica no hover;
        // o icone cresce dentro do slot (sobre os vizinhos, z=mag).
        // Slot movel criava feedback (centro anda -> dist muda ->
        // mag oscila) e os apps tremiam parados no hover.
        Layout.preferredWidth: root.itemW
            + (root.winMode || root.classicMode || root.macMode ? 0
               : root.iconSize * (mag - 1))
        Layout.preferredHeight: root.itemH
            + (root.winMode || root.classicMode || root.macMode ? 0
               : root.iconSize * (mag - 1))
        z: mag
        implicitWidth: Layout.preferredWidth
        implicitHeight: Layout.preferredHeight
        Layout.minimumWidth: Layout.preferredWidth
        Layout.maximumWidth: Layout.preferredWidth
        Layout.minimumHeight: Layout.preferredHeight
        Layout.maximumHeight: Layout.preferredHeight
        Layout.alignment: root.vertical
            ? (root.pos === "left" ? Qt.AlignLeft : Qt.AlignRight)
            : (root.pos === "top" ? Qt.AlignTop : Qt.AlignBottom)
        width: Layout.preferredWidth; height: Layout.preferredHeight
        readonly property real center: (root.vertical ? y : x)
            + (root.vertical ? height : width) / 2
        readonly property real dist: Math.abs(root.mousePos - center)
        readonly property real magTarget: !Motion.continuous
                || root.winMode || root.classicMode
                || root.mousePos < -900 || !root.hovered
            ? 1 : 1 + root.magnification * Math.exp(-(dist * dist)
                / (2 * Math.pow(Math.max(34, root.itemW * 0.60), 2)))
        // Suavizacao continua: segue o mouse sem salto e assenta
        // macio ao sair, sem overshoot estourando o vidro.
        property real mag: magTarget
        // Tracking direto estilo macOS: SmoothedAnimation nao
        // reinicia a cada frame (o NumberAnimation de 110ms
        // criava atraso/borracha); segue o mouse 1:1 com
        // assentamento curto ao sair.
        // Velocidade derivada do hover: 770/110 = 7 no suave (a
        // sensacao aprovada nao muda), mais seca no rapida, mais
        // macia no elastica. Minimalista/desligada: magTarget ja e
        // 1, e o retorno tambem e instantaneo (sem vazamento de
        // escala ao trocar de estilo com o mouse em cima).
        // Token magVelocity pedido ao coordenador.
        Behavior on mag { SmoothedAnimation {
            velocity: Motion.magVelocity } }
        property bool itemHovered: false
        property bool suppressClick: false

        Rectangle {
            visible: root.winMode || root.gnomeMode || root.ubuntuMode
                || root.kdeMode || root.classicMode
            anchors.fill: parent; anchors.margins: 2
            radius: root.gnomeMode ? 15 : root.classicMode ? 10 : 12
            color: Qt.rgba(1, 1, 1, item.itemHovered ? 0.16
                : item.activated ? (root.classicMode ? 0.18 : 0.12)
                : root.classicMode ? 0.06 : 0)
            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        }
        // Flutuante: sombra eliptica sob o icone, sem fundo
        Rectangle {
            visible: root.floatMode
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 2
            width: root.iconSize * item.mag * 0.8; height: 8; radius: 4
            color: Qt.rgba(0, 0, 0, 0.45)
        }
        Image {
            id: appIcon
            anchors.horizontalCenter: root.classicMode
                ? undefined : parent.horizontalCenter
            anchors.left: root.classicMode ? parent.left : undefined
            anchors.leftMargin: root.classicMode ? 10 : 0
            anchors.bottom: parent.bottom
            anchors.bottomMargin: root.winMode
                ? (root.itemH - root.winIconSize) / 2 + 2
                : root.classicMode ? (root.itemH - root.iconSize) / 2
                : root.macMode ? 15
                : root.gnomeMode || root.ubuntuMode || root.kdeMode
                    ? (root.itemH - root.iconSize) / 2
                : 7 + root.labelH
            // Windows ignora mag: magnificacao herdada do estilo
            // anterior nao pode inflar o icone da taskbar.
            width: root.winMode ? root.winIconSize
                : root.iconSize * item.mag
            height: width
            sourceSize.width: root.iconSize * 3
            sourceSize.height: root.iconSize * 3
            scale: itemMa.pressed ? Motion.pressScale : 1
            transformOrigin: root.pos === "top" ? Item.Top
                : root.pos === "left" ? Item.Left
                : root.pos === "right" ? Item.Right : Item.Bottom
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
        // Reflexo sutil do icone no vidro (macOS)
        Image {
            visible: root.macMode
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 6
            width: root.iconSize * item.mag; height: 9
            source: appIcon.source
            fillMode: Image.PreserveAspectCrop
            verticalAlignment: Image.AlignBottom
            opacity: 0.14
            transform: Scale { xScale: 1; yScale: -1; origin.y: 4.5 }
        }
        // Indicador de janela aberta: tamanho fixo + escala (transform),
        // sem animar width/height nem empurrar os vizinhos.
        Rectangle {
            readonly property real targetW: root.ubuntuMode && root.vertical ? 4
                : root.winMode ? (item.activated ? 20 : 6)
                : root.kdeMode ? (item.activated ? 22 : 12)
                : root.macMode || root.gnomeMode ? 5
                : item.activated ? 14 : 6
            readonly property real targetH: root.ubuntuMode && root.vertical
                ? (item.activated ? 30 : 18)
                : root.macMode || root.gnomeMode ? 5 : 3
            visible: opacity > 0.01
            opacity: root.showIndicators && item.running && !root.classicMode ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
            x: root.ubuntuMode && root.vertical ? 0 : (parent.width - width) / 2
            y: root.ubuntuMode && root.vertical
                ? (parent.height - height) / 2
                : parent.height - height
                    - (root.winMode ? 2 : root.macMode ? 2
                       : root.gnomeMode || root.kdeMode ? 3
                       : 1 + root.labelH)
            width: root.ubuntuMode && root.vertical ? 4 : 22
            height: root.ubuntuMode && root.vertical ? 30 : 5
            transformOrigin: root.ubuntuMode && root.vertical ? Item.Left : Item.Bottom
            scale: 1
            transform: Scale {
                xScale: parent.targetW / parent.width
                yScale: parent.targetH / parent.height
                Behavior on xScale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                Behavior on yScale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
            }
            radius: 2.5
            color: root.ubuntuMode ? "#e95420"
                : root.macMode ? Qt.rgba(0, 0, 0, 0.6)
                : root.gnomeMode ? Qt.rgba(1, 1, 1, 0.9)
                : root.winMode && !item.activated
                ? Qt.rgba(1, 1, 1, 0.55) : Theme.primary
            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        }
        // Rotulo fixo (estilo rotulos / toggle labels)
        Text {
            visible: opacity > 0.01
            opacity: root.showLabels ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
            anchors.horizontalCenter: root.classicMode
                ? undefined : parent.horizontalCenter
            anchors.left: root.classicMode
                ? appIcon.right : undefined
            anchors.leftMargin: root.classicMode ? 10 : 0
            anchors.bottom: root.classicMode ? undefined : parent.bottom
            y: root.classicMode ? (parent.height - height) / 2 : 0
            width: root.classicMode ? parent.width - root.iconSize - 28
                : parent.width + 14
            horizontalAlignment: root.classicMode
                ? Text.AlignLeft : Text.AlignHCenter
            elide: Text.ElideRight
            text: root.prettyName(item.appId)
            color: root.macMode ? Qt.rgba(0, 0, 0, 0.8)
                : (root.gnomeMode || root.ubuntuMode || root.plankMode) ? "#f2f2f5"
                : Theme.textColor
            font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking
            font.pixelSize: root.classicMode ? 13 : 10
        }
        // Tooltip quando labels estao desligados
        Rectangle { id: itemTip
            readonly property bool shown: item.itemHovered && !root.showLabels && root.revealed
                && !(root.winMode && item.running
                     && Config.dockOpt("winPreview"))
            visible: opacity > 0.01
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.top
            width: tipText.implicitWidth + 16; height: 24; radius: 12
            color: root.macMode ? Qt.rgba(0.15, 0.15, 0.17, 0.88)
                : Theme.panelColor
            opacity: shown ? 1 : 0
            scale: shown ? 1 : Motion.exitScale
            anchors.bottomMargin: 4
            transform: Translate { y: itemTip.shown ? 0 : Motion.itemShift
                Behavior on y { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } } }
            Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
            Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
            Text { id: tipText; anchors.centerIn: parent
                text: root.prettyName(item.appId)
                    + (root.winMode || item.pinned ? ""
                       : "  ·  botão direito fixa")
                color: root.macMode ? "white" : Theme.textColor
                font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking
                font.pixelSize: 11 }
        }
        MouseArea {
            id: itemMa
            anchors.fill: parent; hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onEntered: { item.itemHovered = true
                if (root.winMode && item.running
                        && Config.dockOpt("winPreview"))
                    root.schedulePreview(item) }
            onExited: { item.itemHovered = false
                if (root.winMode) root.cancelPreview(item) }
            onClicked: mouse => {
                if (item.suppressClick) { item.suppressClick = false; return }
                if (mouse.button === Qt.RightButton) {
                    if (root.winMode) root.openCtx(item)
                    else root.togglePin(item.appId)
                }
                else item.activatedApp()
            }
        }
        // Arrastar fixado reordena
        DragHandler {
            enabled: item.pinned
            target: null
            xAxis.enabled: !root.vertical
            yAxis.enabled: root.vertical
            onActiveChanged: {
                if (active) return
                const delta = root.vertical ? translation.y : translation.x
                if (Math.abs(delta) > 10) item.suppressClick = true
                const step = (root.vertical ? item.height : item.width)
                    + root.spacing
                const shift = Math.round(delta / Math.max(1, step))
                if (shift !== 0)
                    root.movePinned(item.pinIndex, item.pinIndex + shift)
            }
        }
    }


    // Botoes extras por estilo: lixeira (mac), mostrar apps
    // (GNOME/Ubuntu), kickoff com logo (KDE).
    component ExtraBtn: Item {
        id: extra
        property string kind: "apps"
        Layout.preferredWidth: root.itemW
            + (root.macMode ? 0 : root.iconSize * (mag - 1))
        Layout.preferredHeight: root.itemH
            + (root.macMode ? 0 : root.iconSize * (mag - 1))
        z: mag
        implicitWidth: Layout.preferredWidth
        implicitHeight: Layout.preferredHeight
        Layout.minimumWidth: Layout.preferredWidth
        Layout.maximumWidth: Layout.preferredWidth
        Layout.minimumHeight: Layout.preferredHeight
        Layout.maximumHeight: Layout.preferredHeight
        Layout.alignment: root.vertical
            ? (root.pos === "left" ? Qt.AlignLeft : Qt.AlignRight)
            : (root.pos === "top" ? Qt.AlignTop : Qt.AlignBottom)
        width: Layout.preferredWidth; height: Layout.preferredHeight
        readonly property real center: (root.vertical ? y : x)
            + (root.vertical ? height : width) / 2
        readonly property real dist: Math.abs(root.mousePos - center)
        readonly property real magTarget: !Motion.continuous
                || root.mousePos < -900 || !root.hovered
            ? 1 : 1 + root.magnification * Math.exp(-(dist * dist)
                / (2 * Math.pow(Math.max(34, root.itemW * 0.60), 2)))
        property real mag: magTarget
        // Tracking direto estilo macOS: SmoothedAnimation nao
        // reinicia a cada frame (o NumberAnimation de 110ms
        // criava atraso/borracha); segue o mouse 1:1 com
        // assentamento curto ao sair.
        // Velocidade derivada do hover: 770/110 = 7 no suave (a
        // sensacao aprovada nao muda), mais seca no rapida, mais
        // macia no elastica. Minimalista/desligada: magTarget ja e
        // 1, e o retorno tambem e instantaneo (sem vazamento de
        // escala ao trocar de estilo com o mouse em cima).
        // Token magVelocity pedido ao coordenador.
        Behavior on mag { SmoothedAnimation {
            velocity: Motion.magVelocity } }
        readonly property string tip: kind === "trash"
            ? I18n.tr("Lixeira") : I18n.tr("Mostrar aplicativos")
        Rectangle {
            visible: root.gnomeMode || root.ubuntuMode || root.kdeMode
            anchors.fill: parent; anchors.margins: 2; radius: 14
            color: Qt.rgba(1, 1, 1, extraMa.containsMouse ? 0.16 : 0)
            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        }
        Image {
            visible: extra.kind !== "apps"
                && !(extra.kind === "trash" && root.trashSource === "")
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: root.macMode
                ? undefined : parent.verticalCenter
            anchors.bottom: root.macMode ? parent.bottom : undefined
            anchors.bottomMargin: root.macMode ? 15 : 0
            width: root.iconSize * extra.mag; height: width
            sourceSize.width: root.iconSize * 3
            sourceSize.height: root.iconSize * 3
            source: extra.kind === "trash"
                ? root.trashSource
                : Config.logoSource(Config.logoDistro)
            fillMode: Image.PreserveAspectFit
            scale: extraMa.pressed ? Motion.pressScale
                : extraMa.containsMouse ? Motion.hoverScale : 1
            Behavior on scale { NumberAnimation {
                duration: extraMa.pressed ? Motion.press : Motion.hover
                easing.type: Motion.easeSettle } }
        }
        // Tema sem nenhum icone de lixeira: glifo, sem warning no log
        // Glifo da lixeira: fonte FIXA e magnificacao por scale do
        // wrapper. Antes font.pixelSize seguia a mag: relayout +
        // re-rasterizacao do texto a cada frame do hover.
        Item {
            visible: extra.kind === "trash" && root.trashSource === ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: root.macMode
                ? undefined : parent.verticalCenter
            anchors.bottom: root.macMode ? parent.bottom : undefined
            anchors.bottomMargin: root.macMode ? 15 : 0
            width: root.iconSize; height: root.iconSize
            scale: extra.mag
            transformOrigin: Item.Bottom
            Text {
                anchors.centerIn: parent
                text: "\uf1f8"
                color: root.macMode ? Qt.rgba(0.15, 0.15, 0.17, 0.9)
                    : Theme.textColor
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: root.iconSize * 0.8
                scale: extraMa.pressed ? Motion.pressScale
                    : extraMa.containsMouse ? Motion.hoverScale : 1
                Behavior on scale { NumberAnimation {
                    duration: extraMa.pressed ? Motion.press : Motion.hover
                    easing.type: Motion.easeSettle } }
            }
        }
        // Grade 3x3 de pontos (mostrar aplicativos)
        // Grade: mag no wrapper (sem Behavior, tracking 1:1) e
        // press na grade. Antes scale = mag*press com Behavior:
        // a mag mudando a cada frame reiniciava a animacao de
        // hover sem parar e a grade atrasava/borrachava vs icones.
        Item {
            visible: extra.kind === "apps"
            anchors.centerIn: parent
            width: appsGrid.implicitWidth; height: appsGrid.implicitHeight
            scale: extra.mag
            Grid {
                id: appsGrid
                anchors.centerIn: parent
                columns: 3; spacing: 5
                scale: extraMa.pressed ? Motion.pressScale : 1
                Behavior on scale { NumberAnimation {
                    duration: extraMa.pressed ? Motion.press : Motion.hover
                    easing.type: Motion.easeSettle } }
                Repeater { model: 9
                    Rectangle { width: 6; height: 6; radius: 3
                        color: Qt.rgba(1, 1, 1,
                            extraMa.containsMouse ? 0.95 : 0.75)
                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } } } }
            }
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
            color: root.macMode ? Qt.rgba(0.15, 0.15, 0.17, 0.88)
                : Theme.panelColor
            Text { id: extraTip; anchors.centerIn: parent
                text: extra.tip
                color: root.macMode ? "white" : Theme.textColor
                font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking; font.pixelSize: 11 }
        }
        MouseArea { id: extraMa; anchors.fill: parent
            hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            onClicked: extra.kind === "trash"
                ? Quickshell.execDetached(["gio", "open", "trash://"])
                : root.ipc(["launcher"]) }
    }

    component WinBtn: Item {
        property string glyph: ""
        property string tip: ""
        property color glyphColor: Theme.textColor
        signal tapped()
        width: 38; height: root.itemH
        Rectangle { anchors.fill: parent; anchors.margins: 2; radius: 8
            color: Qt.rgba(1,1,1, btnMa.containsMouse ? 0.13 : 0)
            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } } }
        Text { anchors.centerIn: parent; text: glyph; color: glyphColor
            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16
            scale: btnMa.pressed ? Motion.pressScale
                : btnMa.containsMouse ? Motion.hoverScale : 1
            Behavior on scale { NumberAnimation {
                duration: btnMa.pressed ? Motion.press : Motion.hover
                easing.type: Motion.easeSettle } } }
        Rectangle { id: btnTipBox; readonly property bool shown: btnMa.containsMouse && tip !== ""
            visible: opacity > 0.01; opacity: shown ? 1 : 0
            scale: shown ? 1 : Motion.exitScale
            anchors.bottomMargin: 10
            transform: Translate { y: btnTipBox.shown ? 0 : Motion.itemShift
                Behavior on y { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } } }
            Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
            Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.top
            width: btnTip.implicitWidth + 16; height: 24; radius: 8
            color: Qt.rgba(0,0,0,0.85)
            Text { id: btnTip; anchors.centerIn: parent; text: tip
                color: Theme.textColor; font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking
                font.pixelSize: 11 } }
        MouseArea { id: btnMa; anchors.fill: parent; hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tapped() }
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
                    font.letterSpacing: Design.tracking
                font.pixelSize: 13
                anchors.verticalCenter: parent.verticalCenter } }
        MouseArea { id: ctxMa; anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tapped() }
    }

    // Previa ao vivo da janela (hover num app aberto, estilo Windows)
    PanelWindow {
        id: previewWin
        property bool hovered: false
        readonly property bool shown: root.winMode && root.previewAppId !== ""
            && root.previewTop !== null
        visible: shown || previewCard.opacity > 0.01
        anchors.bottom: true; anchors.left: true
        margins.bottom: root.winBarH + 10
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
                    font.letterSpacing: Design.tracking; font.pixelSize: 12 } }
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

    // Menu de contexto do botao direito (estilo Windows)
    PanelWindow {
        id: ctxWin
        readonly property bool shown: root.winMode && root.ctxAppId !== ""
        visible: shown || ctxCard.opacity > 0.01
        anchors.bottom: true; anchors.left: true
        margins.bottom: root.winBarH + 10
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
                        ? "Focar janela" : "Abrir"
                    onTapped: { root.launchOrFocus(root.ctxAppId)
                        root.ctxAppId = "" } }
                CtxItem { glyph: "\uf08d"
                    label: root.isPinned(root.ctxAppId)
                        ? "Desafixar da barra" : "Fixar na barra"
                    onTapped: { root.togglePin(root.ctxAppId)
                        root.ctxAppId = "" } }
                Rectangle { visible: root.isRunning(root.ctxAppId)
                    width: parent.width; height: 1
                    color: Qt.rgba(1,1,1,0.12) }
                CtxItem { visible: root.isRunning(root.ctxAppId)
                    glyph: "\uf00d"; label: "Fechar janela"
                    onTapped: { const t = root.toplevelFor(root.ctxAppId)
                        if (t) t.close()
                        root.ctxAppId = "" } }
            }
        }
    }
}
