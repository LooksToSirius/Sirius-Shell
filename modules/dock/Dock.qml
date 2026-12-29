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
import "../../components"

// Dock da Sirius: so a Base, barra inferior fundida de largura
// total. A barra de cima some (Config.dockFused) e launcher/busca/
// apps/workspaces/status/tray/relogio/Moon vivem aqui, numa
// superficie so. Opcoes em Config.dockOpt/setDockOpt (bucket
// "base"). Clique direito abre menu do app; arrastar um fixado
// reordena. Desligada por padrao (Config.dockEnabled).
PanelWindow {
    id: root
    visible: Config.dockEnabled && !emptyNotch
    readonly property string style: Config.dockStyle || "capsula"
    // Posicao efetiva: cada estilo tem a geometria que o define.
    // Base/notch/grade/minima sao de base; capsula/ilha aceitam as
    // quatro. Sem isso, uma posicao salva de outro estilo quebrava
    // o estilo novo (grade vertical, notch flutuando).
    readonly property string pos:
        ["base","notch","grade","minima","pier","prisma","veu","sintonia"].includes(style) ? "bottom"
        : Config.dockOpt("position")
    readonly property bool vertical: pos === "left" || pos === "right"
    // Base: barra inferior fundida de largura total. A barra de
    // cima some (Config.dockFused) e launcher/busca/apps/status/
    // tray/relogio/Moon vivem aqui, numa superficie so.
    readonly property bool tarefasMode: style === "base"
    readonly property bool fullBar: tarefasMode
    // Cada estilo tem comportamento proprio:
    // orbita=vidro fixo, icone magnifica dentro do slot, lixeira;
    // tarefas=barra completa com inicio/busca/bandeja/relogio;
    // prateleira=colada na base, zoom empurra vizinhos;
    // nuvem=sem fundo, so icones e sombra; lista=botoes com rotulo.
    readonly property bool orbitaMode: style === "capsula" || style === "ilha"
    readonly property bool ilhaMode: style === "ilha"
    readonly property bool notchMode: style === "notch"
    readonly property bool gradeMode: style === "grade"
    readonly property bool minimaMode: style === "minima"
    readonly property bool dashMode: false
    readonly property bool prateleiraMode: style === "notch"
    readonly property bool nuvemMode: style === "minima"
    readonly property bool listaMode: style === "grade"
    // Docks do catalogo (inspiracao unixporn, nomes proprios):
    // pier=baixa e larga, icone grande que eleva; prisma=vidro
    // escuro com luz de borda do tema; veu=vidro quase some,
    // nome em pilula; sintonia=escala/agulha de nivel do audio.
    readonly property bool pierMode: style === "pier"
    readonly property bool prismaMode: style === "prisma"
    readonly property bool veuMode: style === "veu"
    readonly property bool sintoniaMode: style === "sintonia"
    readonly property bool catalogMode: pierMode || prismaMode
        || veuMode || sintoniaMode
    readonly property int iconSize: Math.max(24, Math.min(64, Config.dockOpt("iconSize") || 52))
    // Barra de tarefas: icone tem teto proprio. iconSize guardado de outro
    // estilo (ex.: 64 da Órbita) nao pode estourar a taskbar.
    readonly property int winIconSize: Math.min(iconSize, 36)
    readonly property int winBarH: winIconSize + 28
    readonly property int spacing: Config.dockOpt("spacing")
    readonly property bool showIndicators: Config.dockOpt("indicators")
    readonly property string autohideMode: Config.dockOpt("autohide")
    readonly property real magnification: Math.max(0, Math.min(1, Config.dockOpt("magnification") || 0))
    readonly property bool showLabels: !!Config.dockOpt("labels")
    readonly property int labelH: showLabels && !listaMode ? 15 : 0
    // Grade: colunas pelo conteudo real (2 fileiras sempre), nao 6
    // fixas — com poucos apps sobrava meia grade vazia e com muitos
    // estourava pra terceira fileira fora da janela.
    readonly property int gradeCount:
        (Config.dockOpt("pinned") ? Config.pinned.length : 0)
        + (Config.dockOpt("showOpen") ? openGroups().length : 0)
        + (Config.dockOpt("trash") ? 1 : 0)
    readonly property int gradeCols: Math.max(1, Math.ceil(gradeCount / 2))
    // Notch sem nenhum app aberto (e sem fixados) nao mostra pilula
    // vazia flutuando na base.
    readonly property bool emptyNotch: notchMode
        && openGroups().length === 0
        && !(Config.dockOpt("pinned") && Config.pinned.length > 0)
    readonly property int itemW: tarefasMode ? winIconSize + 20
        : listaMode ? iconSize + 34
        : dashMode ? iconSize + 18
        : pierMode ? iconSize + 14
        : catalogMode ? iconSize + 10
        : orbitaMode ? iconSize + 8 : iconSize + 12
    readonly property int itemH: tarefasMode ? winBarH - 8
        : listaMode ? iconSize + 30
        : dashMode ? iconSize + 18
        : pierMode ? iconSize + 14
        : sintoniaMode ? iconSize + 30
        : catalogMode ? iconSize + 16
        : orbitaMode ? iconSize + 24 : iconSize + 16 + labelH
    readonly property int thickness: tarefasMode ? winBarH
        : (vertical ? itemW : itemH) + (fullBar ? 10 : 16)
    // Magnificacao: na Órbita o fundo/vidro e FIXO e o icone cresce
    // dentro do slot (pedido do Rafael; vidro esticando tambem
    // fazia os apps tremerem por feedback de layout). Nos outros
    // estilos o item cresce empurrando os vizinhos. A janela guarda
    // respiro fixo pro crescimento maximo + tooltip.
    readonly property int magRoom: Math.ceil(iconSize * magnification)
    readonly property int bgPadW: dashMode ? 16 : orbitaMode ? 18
        : pierMode ? 24 : prismaMode ? 18 : veuMode ? 18
        : sintoniaMode ? 20 : nuvemMode ? 8 : 22
    readonly property int bgPadH: orbitaMode ? 10 : prateleiraMode ? 8
        : pierMode ? 10 : prismaMode ? 12 : veuMode ? 14
        : sintoniaMode ? 12 : nuvemMode ? 4 : 14
    readonly property bool flushEdge: tarefasMode
    readonly property int bgGap: flushEdge ? 0 : Math.max(0, Math.round(
        ((vertical ? thickness + 24 : thickness + 26)
        - ((vertical ? itemW : itemH)
        + (vertical ? bgPadW : bgPadH))) / 2))

    anchors.bottom: pos === "bottom" || fullBar && pos !== "top"
    anchors.top: pos === "top"
    anchors.left: pos === "left" || fullBar
    anchors.right: pos === "right" || fullBar
    margins.bottom: fullBar || prateleiraMode ? 0
        : pierMode ? 10 : veuMode ? 6
        : orbitaMode ? 8 : nuvemMode ? 16 : 10
    margins.top: fullBar ? 0
        : (Config.barPosition === "top" && pos === "top"
        ? Config.barThickness + Config.barMargin + 10 : 10)
    margins.left: fullBar ? 0 : 10
    margins.right: fullBar ? 0 : 10
    // Estilos que empurram vizinhos (fora mac/windows/rotulos, de
    // slot fixo): o conteudo cresce ~1,4x magRoom no pico da
    // gaussiana. Sem respiro reservado a JANELA redimensionava a
    // cada frame do hover (configure do compositor + regiao de
    // blur mudando). Reservar 2x magRoom no eixo do crescimento
    // mantem a superficie fixa; o fundo continua crescendo dentro
    // dela, mesma sensacao. Magnificacao 0 = magRoom 0, nada muda.
    readonly property int magGrowRoom: (orbitaMode || tarefasMode
        || listaMode || minimaMode || catalogMode) ? 0 : magRoom * 2
    implicitWidth: vertical ? thickness + 24 + magRoom
        : Math.max(content.implicitWidth + 40 + magGrowRoom, 120)
    implicitHeight: vertical
        ? Math.max(content.implicitHeight + 40 + magGrowRoom, 120)
        : tarefasMode ? winBarH + 36 : thickness + 26 + magRoom + 28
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
    // Sintonia: nivel relativo das bandas do MESMO cava unico
    // (Spectrum com refcount; nenhum processo novo). Nao e VU
    // calibrado: a escala nao promete dB, so movimento real.
    property real audioLevel: 0
    property bool audioActive: false
    property bool spectrumHeld: false
    readonly property bool vuWanted: sintoniaMode && Config.dockEnabled
        && !!Config.dockOpt("vu")
    function syncSpectrum() {
        if (vuWanted && !spectrumHeld) { Spectrum.acquire(); spectrumHeld = true }
        else if (!vuWanted && spectrumHeld) {
            Spectrum.release(); spectrumHeld = false
            audioLevel = 0; audioActive = false }
    }
    onVuWantedChanged: syncSpectrum()
    Component.onDestruction: if (spectrumHeld) Spectrum.release()
    Connections { target: Spectrum
        function onFrame(parts) {
            if (!root.vuWanted || parts.length === 0) return
            let sum = 0
            for (let i = 0; i < parts.length; i++) sum += parts[i]
            const mean = sum / parts.length / 100
            root.audioActive = mean > 0.02
            // ataque rapido, retorno macio (agulha, nao numero)
            root.audioLevel = mean > root.audioLevel ? mean
                : root.audioLevel + (mean - root.audioLevel) * 0.18
        } }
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
    Component.onCompleted: { maybeHide(); syncSpectrum() }
    onStyleChanged: { ctxAppId = ""; previewAppId = ""
        revealed = true; maybeHide() }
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
        x: root.tarefasMode ? 0
            : root.vertical && root.pos === "left" ? root.bgGap
            : root.vertical && root.pos === "right"
                ? parent.width - width - root.bgGap
            : (parent.width - width) / 2
        y: root.tarefasMode || root.prateleiraMode ? parent.height - height
            : root.vertical ? (parent.height - height) / 2
            : root.pos === "top" ? root.bgGap
            : parent.height - height - root.bgGap
        width: root.fullBar && !root.vertical ? parent.width
            : content.implicitWidth + root.bgPadW
        height: root.tarefasMode ? root.winBarH
            : content.implicitHeight + root.bgPadH
        radius: root.tarefasMode ? 0
            : root.prateleiraMode ? 18
            : Math.min(Config.dockOpt("radius"), height / 2)
        border.width: root.orbitaMode || root.catalogMode ? 1 : 0
        border.color: root.prismaMode && Config.dockOpt("rim")
            ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b,
                      root.hovered ? 0.55 : 0.28)
            : root.veuMode ? Qt.rgba(1, 1, 1, 0.16)
            : root.orbitaMode ? Design.hairline
            : Qt.rgba(1, 1, 1, 0.14)
        color: root.catalogMode
            ? Qt.rgba(Theme.capsuleColor.r, Theme.capsuleColor.g,
                      Theme.capsuleColor.b, bgOpacity)
            : root.orbitaMode
            ? Qt.rgba(Theme.capsuleColor.r, Theme.capsuleColor.g,
                      Theme.capsuleColor.b, Math.max(bgOpacity, 0.55))
            : root.prateleiraMode ? Qt.rgba(Theme.capsuleColor.r,
                      Theme.capsuleColor.g, Theme.capsuleColor.b,
                      Math.max(bgOpacity, 0.45))
            : Config.themeSource === "wallpaper" && !Theme.light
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

        // Prisma: luz de borda que segue o ponteiro (segmento
        // luminoso na borda superior, cor do tema).
        Rectangle { visible: root.prismaMode && !!Config.dockOpt("rim")
            width: 120; height: 2; radius: 1
            y: 0
            x: Math.max(12, Math.min(parent.width - width - 12,
                content.x + root.mousePos - width / 2))
            opacity: root.hovered ? 0.9 : 0.35
            Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
            gradient: Gradient { orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.5; color: Theme.primary }
                GradientStop { position: 1; color: "transparent" } } }
        // Vidro (Prisma/Veu): brilho superior suave.
        Rectangle { visible: root.prismaMode || root.veuMode
            anchors.top: parent.top; anchors.topMargin: 1
            anchors.left: parent.left; anchors.leftMargin: 1
            anchors.right: parent.right; anchors.rightMargin: 1
            height: parent.height / 2; radius: parent.radius
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(1,1,1,0.07) }
                GradientStop { position: 1; color: "transparent" } } }
        // Sintonia: escala + agulha de nivel (componente proprio).
        SiriusVuStrip { visible: root.sintoniaMode && !!Config.dockOpt("vu")
            anchors.left: parent.left; anchors.leftMargin: 16
            anchors.right: parent.right; anchors.rightMargin: 16
            anchors.bottom: parent.bottom; anchors.bottomMargin: 5
            height: 16
            level: root.audioLevel
            active: root.audioActive }

        GridLayout {
            id: content
            // Visibilidade pelo modo-alvo, nunca pela opacidade
            // animada: com visible preso a opacity>0.01 a troca de
            // estilo podia deixar o conteudo invisivel (pilula vazia
            // na Órbita/Prateleira) mesmo com os slots no lugar.
            visible: !root.tarefasMode
            enabled: !root.tarefasMode
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            columns: root.vertical ? 1 : root.gradeMode ? root.gradeCols : 999
            rows: root.vertical ? 999 : root.gradeMode ? 2 : 1
            columnSpacing: root.spacing
            rowSpacing: root.spacing

            ExtraBtn { visible: root.ilhaMode && Config.dockOpt("widgets"); kind: "moon" }
            ExtraBtn { visible: root.ilhaMode && Config.dockOpt("widgets"); kind: "clock" }
            Rectangle { visible: root.ilhaMode && Config.dockOpt("widgets")
                Layout.preferredWidth: 1; Layout.preferredHeight: root.iconSize
                Layout.alignment: Qt.AlignCenter; color: Design.hairline }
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
                model: Config.dockOpt("showOpen") ? root.openGroups() : []
                DockItem {
                    required property var modelData
                    appId: modelData.appId; pinned: false
                    running: true; activated: modelData.activated
                    windowCount: modelData.count
                    onActivatedApp: root.launchOrFocus(modelData.appId)
                }
            }
            // Orbita/Prateleira: separador + Lixeira na ponta
            Rectangle {
                visible: root.orbitaMode || root.pierMode || root.prismaMode
                Layout.preferredWidth: root.vertical ? root.iconSize : 1
                Layout.preferredHeight: root.vertical ? 1 : root.iconSize
                Layout.alignment: Qt.AlignCenter
                color: Qt.rgba(0, 0, 0, 0.22)
            }
            ExtraBtn { visible: Config.dockOpt("trash"); kind: "trash" }
        }

        // ===== Taskbar Barra de tarefas =====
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
        // Órbita: slot FIXO — o fundo/vidro nao estica no hover;
        // o icone cresce dentro do slot (sobre os vizinhos, z=mag).
        // Slot movel criava feedback (centro anda -> dist muda ->
        // mag oscila) e os apps tremiam parados no hover.
        Layout.preferredWidth: root.itemW
            + (root.tarefasMode || root.listaMode || root.orbitaMode
               || root.minimaMode || root.catalogMode ? 0 : root.iconSize * (mag - 1))
        Layout.preferredHeight: root.itemH
            + (root.tarefasMode || root.listaMode || root.orbitaMode
               || root.minimaMode || root.catalogMode ? 0 : root.iconSize * (mag - 1))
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
                || root.tarefasMode || root.listaMode
                || root.mousePos < -900 || !root.hovered
            ? 1 : (root.prismaMode || root.veuMode)
                // sino de cosseno, alcance ~3,1 icones, sem jitter
                ? 1 + root.magnification * (dist < root.iconSize * 3.1
                    ? (Math.cos(Math.PI * dist / (root.iconSize * 3.1)) + 1) / 2 : 0)
                : 1 + root.magnification * Math.exp(-(dist * dist)
                / (2 * Math.pow(Math.max(34, root.itemW * 0.60), 2)))
        // Suavizacao continua: segue o mouse sem salto e assenta
        // macio ao sair, sem overshoot estourando o vidro.
        property real mag: magTarget
        // Tracking direto estilo Órbita: SmoothedAnimation nao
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
            anchors.bottomMargin: root.tarefasMode
                ? (root.itemH - root.winIconSize) / 2 + 2
                : root.listaMode ? (root.itemH - root.iconSize) / 2
                : root.pierMode ? 8 + (Config.dockOpt("lift")
                    ? (item.mag - 1) * root.iconSize * 1.6 : 0)
                : root.sintoniaMode ? 26
                : root.catalogMode ? 9
                : root.orbitaMode ? 15
                : root.dashMode ? (root.itemH - root.iconSize) / 2
                : 7 + root.labelH
            // Barra de tarefas ignora mag: magnificacao herdada do estilo
            // anterior nao pode inflar o icone da taskbar.
            width: root.tarefasMode ? root.winIconSize
                : root.iconSize * item.mag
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
            readonly property real targetW: root.tarefasMode
                ? (item.activated ? 20 : 6)
                : root.orbitaMode || root.dashMode || root.catalogMode ? 4
                : item.activated ? 14 : 6
            readonly property real targetH:
                root.orbitaMode || root.dashMode || root.catalogMode ? 4 : 3
            visible: opacity > 0.01
            opacity: root.showIndicators && item.running ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
            x: (parent.width - width) / 2
            y: parent.height - height
                - (root.tarefasMode ? 2 : root.orbitaMode ? 2
                   : root.sintoniaMode ? 22 : root.catalogMode ? 2
                   : root.dashMode ? 3 : 1 + root.labelH)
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
            width: tipText.implicitWidth + (root.veuMode ? 22 : 16)
            height: root.veuMode ? 26 : 24
            radius: root.veuMode && Config.dockOpt("pill") ? 13 : 12
            color: root.orbitaMode || root.veuMode
                ? Qt.rgba(0.15, 0.15, 0.17, 0.88) : Theme.panelColor
            border.width: root.veuMode ? 1 : 0
            border.color: Qt.rgba(1, 1, 1, 0.12)
            opacity: shown ? 1 : 0
            scale: shown ? 1 : Motion.exitScale
            anchors.bottomMargin: root.veuMode
                ? 12 + (item.mag - 1) * root.iconSize : 4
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
        property string kind: "trash"
        Layout.preferredWidth: root.itemW
            + (root.orbitaMode || root.minimaMode || root.catalogMode ? 0
               : root.iconSize * (mag - 1))
        Layout.preferredHeight: root.itemH
            + (root.orbitaMode || root.minimaMode || root.catalogMode ? 0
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
                || root.mousePos < -900 || !root.hovered
            ? 1 : (root.prismaMode || root.veuMode)
                ? 1 + root.magnification * (dist < root.iconSize * 3.1
                    ? (Math.cos(Math.PI * dist / (root.iconSize * 3.1)) + 1) / 2 : 0)
                : 1 + root.magnification * Math.exp(-(dist * dist)
                / (2 * Math.pow(Math.max(34, root.itemW * 0.60), 2)))
        property real mag: magTarget
        // Tracking direto estilo Órbita: SmoothedAnimation nao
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
            ? I18n.tr("Lixeira") : kind === "moon" ? "Moon"
            : kind === "clock" ? I18n.tr("Calendário")
            : "" 
        SystemClock { id: extraClock; precision: SystemClock.Minutes }
        Text { visible: extra.kind === "moon" || extra.kind === "clock"
            anchors.centerIn: parent
            text: extra.kind === "moon" ? "☾"
                : Qt.formatDateTime(extraClock.date, "HH:mm")
            color: extra.kind === "moon" ? Theme.primary : Theme.textColor
            font.family: Config.fontFamily
            font.pixelSize: extra.kind === "moon" ? 26 : 15
            font.weight: Font.DemiBold }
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
