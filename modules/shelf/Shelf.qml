import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"

// Prateleira: aba na borda direita que expande quando um arquivo e
// arrastado pra cima dela (ou no clique). Soltar guarda por
// referencia (scripts/shelf.py), e cada item pode ir pro celular
// pelo KDE Connect, ter o caminho copiado, sair da prateleira ou
// ser arrastado de volta pra outro app. Sem borda colorida, sem
// estrela, conteudo nunca invisivel por falha de animacao: fechada
// e so a aba com icone e contador.
Item {
    id: root
    property bool open: false
    property bool dragOver: false
    property bool openedByDrag: false
    property var items: []
    property var devices: []
    property bool kdeAvailable: true
    property string selectedDevice: ""
    property string status: ""
    property bool statusError: false
    readonly property string script: Quickshell.shellDir + "/scripts/shelf.py"

    function setStatus(text, isError) {
        status = text; statusError = !!isError
        if (text !== "") statusTimer.restart()
    }
    Timer { id: statusTimer; interval: 5000; onTriggered: root.status = "" }

    // Fila de comandos: um processo por vez, callback com o JSON.
    property var queue: []
    function run(args, cb) {
        queue.push({ args: args, cb: cb })
        pump()
    }
    function pump() {
        if (proc.running || queue.length === 0) return
        const job = queue.shift()
        proc.pendingCb = job.cb || null
        proc.command = ["python3", root.script].concat(job.args)
        proc.running = true
    }
    Process {
        id: proc
        property var pendingCb: null
        stdout: StdioCollector {
            onStreamFinished: {
                let d = null
                try { d = JSON.parse(text) } catch (e) {}
                const cb = proc.pendingCb; proc.pendingCb = null
                if (cb) cb(d)
                root.pump()
            }
        }
        onExited: root.pump()
    }

    function applyItems(d) { if (d && d.items) root.items = d.items }
    function refresh() {
        run(["status"], d => {
            if (!d) return
            root.applyItems(d)
            const kde = d.kdeconnect || {}
            root.kdeAvailable = kde.available !== false
            root.devices = (kde.devices || []).filter(
                x => x.paired && x.reachable)
            if (root.devices.length > 0
                    && !root.devices.some(x => x.id === root.selectedDevice))
                root.selectedDevice = root.devices[0].id
        })
    }
    function errorText(code) {
        switch (code) {
        case "kdeconnect-missing":
            return I18n.tr("KDE Connect não está instalado.")
        case "no-device": case "device-unreachable":
            return I18n.tr("Nenhum celular alcançável no KDE Connect.")
        case "choose-device": return I18n.tr("Escolha o celular")
        case "wl-copy-missing": case "wl-copy-failed":
            return I18n.tr("Não consegui copiar. Confere se o wl-clipboard está instalado.")
        default: return I18n.tr("Não consegui enviar.")
        }
    }
    function addPaths(paths) {
        if (!paths || paths.length === 0) return
        run(["add"].concat(paths), d => {
            root.applyItems(d)
            if (d && d.added && d.added.length > 0)
                root.setStatus(I18n.tr("Guardado na prateleira."), false)
            else if (d && d.rejected && d.rejected.length > 0)
                root.setStatus(I18n.tr("Arquivo não existe mais."), true)
            root.refresh()
        })
    }
    function sendItem(item) {
        if (item.isDir) {
            root.setStatus(I18n.tr("Pasta não vai pelo KDE Connect. Compacte antes."), true)
            return
        }
        if (!item.exists) {
            root.setStatus(I18n.tr("Arquivo não existe mais."), true)
            return
        }
        const args = ["send"]
        if (root.selectedDevice !== "")
            args.push("--device", root.selectedDevice)
        args.push(item.path)
        run(args, d => {
            if (d && d.ok)
                root.setStatus(I18n.tr("Enviado pro celular."), false)
            else
                root.setStatus(root.errorText(d ? d.error : ""), true)
            root.refresh()
        })
    }
    function copyItem(item) {
        run(["copy-path", item.path], d => {
            if (d && d.ok)
                root.setStatus(I18n.tr("Caminho copiado."), false)
            else
                root.setStatus(root.errorText(d ? d.error : ""), true)
        })
    }
    function removeItem(item) {
        run(["remove", item.path], d => root.applyItems(d))
    }
    function clearAll() {
        run(["clear"], d => root.applyItems(d))
    }
    function fmtSize(n) {
        if (n < 1024) return n + " B"
        if (n < 1048576) return (n / 1024).toFixed(1) + " KB"
        if (n < 1073741824) return (n / 1048576).toFixed(1) + " MB"
        return (n / 1073741824).toFixed(2) + " GB"
    }
    function fileUri(path) {
        return "file://" + path.split("/").map(encodeURIComponent).join("/")
    }
    function pathsFromDrop(drop) {
        const out = []
        const urls = drop.urls || []
        for (let i = 0; i < urls.length; i++) {
            const u = String(urls[i])
            if (u.startsWith("file://"))
                out.push(decodeURIComponent(u.slice(7)))
        }
        if (out.length === 0 && drop.text) {
            for (const line of String(drop.text).split(/\r?\n/)) {
                const t = line.trim()
                if (t.startsWith("file://"))
                    out.push(decodeURIComponent(t.slice(7)))
                else if (t.startsWith("/"))
                    out.push(t)
            }
        }
        return out
    }
    Component.onCompleted: if (Config.shelfEnabled) refresh()
    Connections {
        target: Config
        function onShelfEnabledChanged() {
            if (Config.shelfEnabled) root.refresh()
            else { root.open = false; root.dragOver = false }
        }
    }
    Timer { id: dragCloseTimer; interval: 900
        onTriggered: if (root.openedByDrag && !root.dragOver) {
            root.open = false; root.openedByDrag = false } }

    IpcHandler {
        target: "sirius-shelf"
        function toggle() { root.open = !root.open; if (root.open) root.refresh() }
        function open() { root.open = true; root.refresh() }
        function close() { root.open = false }
        function clear() { root.clearAll() }
    }

    // Fullscreen de verdade esconde a aba, igual a barra: jogo e
    // video nao ganham uma lingueta na borda nem clique roubado.
    readonly property bool fullscreenActive: {
        const tops = ToplevelManager.toplevels.values || []
        for (const t of tops) if (t && t.fullscreen) return true
        return false
    }

    PanelWindow {
        id: win
        visible: Config.shelfEnabled && !root.fullscreenActive
        // Menu movivel: ancora de fabrica e a borda direita
        // centrada; arrastar pela alca (aberta) destaca e lembra.
        anchors.left: true
        anchors.top: true
        // Arrasto em superficie fixa tela-cheia (ver MenuMover).
        margins.left: mover.dragging ? 0 : mover.posX
        margins.top: mover.dragging ? 0 : mover.posY
        implicitWidth: mover.dragging
            ? (win.screen ? win.screen.width : 1920) : 376
        implicitHeight: mover.dragging
            ? (win.screen ? win.screen.height : 1080) : 560
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: Config.panelBlurActive ? "sirius:shelf"
            : "siriusnoblur:" + "sirius:shelf".slice(7)
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.open
            ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        // So a superficie visivel captura ponteiro e arraste; o resto
        // da janela e clique atravessando pro app de baixo.
        Item { id: dragMask; anchors.fill: parent }
        mask: Region { item: mover.dragging ? dragMask : surface }

        SiriusSurface {
            id: surface
            // Posicao explicita (antes ancoras): no arrasto soma a
            // posicao livre dentro da janela tela-cheia.
            x: (mover.dragging ? mover.posX : 0)
                + 376 - width + Design.radiusLg
            y: (mover.dragging ? mover.posY : 0)
                + (560 - height) / 2
            width: (root.open || root.dragOver) ? 358 : 48
            height: (root.open || root.dragOver) ? 520 : 124
            radius: Design.radiusLg
            border.width: 0
            color: root.dragOver ? Design.activeBgStrong : Theme.panelColor
            readonly property bool expanded: root.open || root.dragOver
            Behavior on width { NumberAnimation {
                duration: surface.expanded ? Motion.enter : Motion.exit
                easing.type: surface.expanded ? Motion.easeReveal : Motion.easeExit
                easing.overshoot: Motion.overshoot } }
            Behavior on height { NumberAnimation {
                duration: surface.expanded ? Motion.enter : Motion.exit
                easing.type: surface.expanded ? Motion.easeReveal : Motion.easeExit
                easing.overshoot: Motion.overshoot } }
            Behavior on color { ColorAnimation {
                duration: Motion.fast; easing.type: Motion.easeOut } }
            focus: root.open
            Keys.onEscapePressed: root.open = false
            shadowBoost: mover.lift
            rotation: mover.tilt
            transformOrigin: Item.Top
            Behavior on rotation { NumberAnimation {
                duration: 90; easing.type: Motion.easeOut } }
            MenuMover {
                id: mover; z: 20
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                visible: root.open
                menuKey: "shelf"
                anchoredX: (win.screen ? win.screen.width : 1920) - 376
                anchoredY: Math.max(72,
                    ((win.screen ? win.screen.height : 1080) - 560) / 2)
                menuW: 376; menuH: 560
                screenW: win.screen ? win.screen.width : 1920
                screenH: win.screen ? win.screen.height : 1080
                monitor: win.screen ? win.screen.name : ""
            screenX: win.screen ? win.screen.x : 0
            screenY: win.screen ? win.screen.y : 0
                active: root.open
            }

            DropArea {
                anchors.fill: parent
                onEntered: drag => {
                    const paths = root.pathsFromDrop(drag)
                    if (paths.length === 0) return
                    drag.acceptProposedAction()
                    if (!root.open) root.openedByDrag = true
                    root.dragOver = true
                    root.open = true
                    dragCloseTimer.stop()
                    root.refresh()
                }
                onExited: {
                    root.dragOver = false
                    if (root.openedByDrag) dragCloseTimer.restart()
                }
                onDropped: drop => {
                    const paths = root.pathsFromDrop(drop)
                    root.dragOver = false
                    root.openedByDrag = false
                    if (paths.length > 0) {
                        drop.acceptProposedAction()
                        root.addPaths(paths)
                    }
                }
            }

            // Aba fechada: icone e contador, clique abre.
            Item {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 30
                visible: !root.open && !root.dragOver
                Icon { glyph: "\uf01c"; anchors.centerIn: parent
                    anchors.verticalCenterOffset: root.items.length > 0 ? -12 : 0
                    color: Theme.primary }
                Rectangle {
                    visible: root.items.length > 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: 16
                    width: Math.max(18, countLabel.implicitWidth + 8)
                    height: 18; radius: 9; color: Theme.primary
                    Label { id: countLabel; anchors.centerIn: parent
                        text: root.items.length
                        font.pixelSize: Design.textCaption
                        font.weight: Design.weightStrong
                        color: Theme.onPrimaryColor }
                }
                MouseArea { anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { root.open = true; root.refresh() } }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: Design.panelPad
                anchors.rightMargin: Design.panelPad + Design.radiusLg
                anchors.topMargin: Design.panelPad
                anchors.bottomMargin: Design.panelPad
                spacing: Design.space10
                visible: opacity > 0.01
                opacity: root.open || root.dragOver ? 1 : 0
                scale: root.open || root.dragOver ? 1 : Motion.exitScale
                transform: Translate {
                    x: root.open || root.dragOver ? 0 : Motion.itemShift
                    Behavior on x { SequentialAnimation {
                        PauseAnimation { duration: root.open || root.dragOver
                            ? Motion.stagger * 2 : 0 }
                        NumberAnimation { duration: Motion.content
                            easing.type: Motion.easeSettle } } } }
                Behavior on opacity { SequentialAnimation {
                    PauseAnimation { duration: root.open || root.dragOver
                        ? Motion.stagger * 2 : 0 }
                    NumberAnimation { duration: Motion.content
                        easing.type: Motion.easeOut } } }
                Behavior on scale { NumberAnimation {
                    duration: Motion.content; easing.type: Motion.easeSettle } }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Design.space8
                    Icon { glyph: "\uf01c"; color: Theme.primary }
                    Label { text: I18n.tr("Prateleira")
                        font.pixelSize: Design.textTitle
                        font.weight: Design.weightStrong
                        Layout.fillWidth: true }
                    Icon { glyph: "\uf1f8"; color: Design.muted
                        visible: root.items.length > 0
                        Accessible.role: Accessible.Button
                        Accessible.name: I18n.tr("Limpar tudo")
                        MouseArea { anchors.fill: parent
                            anchors.margins: -6
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.clearAll() } }
                    Icon { glyph: "\uf00d"; color: Design.muted
                        Accessible.role: Accessible.Button
                        Accessible.name: I18n.tr("Fechar")
                        MouseArea { anchors.fill: parent
                            anchors.margins: -6
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.open = false } }
                }
                Label {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: root.dragOver
                        ? I18n.tr("Solte arquivos aqui")
                        : I18n.tr("Guardar pra depois, enviar pro celular ou copiar o caminho.")
                    color: root.dragOver ? Theme.primary : Design.muted
                    font.pixelSize: Design.textSmall
                }
                // Celular de destino quando ha mais de um alcancavel.
                Flow {
                    Layout.fillWidth: true
                    spacing: Design.space6
                    visible: root.devices.length > 1
                    Repeater {
                        model: root.devices
                        SiriusChip {
                            required property var modelData
                            text: modelData.name
                            selected: root.selectedDevice === modelData.id
                            onTapped: root.selectedDevice = modelData.id
                        }
                    }
                }
                Label {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    visible: !root.kdeAvailable || root.devices.length === 0
                    text: !root.kdeAvailable
                        ? I18n.tr("KDE Connect não está instalado.")
                        : I18n.tr("Nenhum celular alcançável no KDE Connect.")
                    color: Design.faint
                    font.pixelSize: Design.textCaption
                }

                ListView {
                    id: list
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: Design.space6
                    model: root.items
                    delegate: Rectangle {
                        id: row
                        required property var modelData
                        width: list.width
                        height: 56
                        radius: Design.radiusMd
                        color: Design.inset
                        opacity: modelData.exists ? 1 : 0.55
                        // Arrastar de volta pra outro app.
                        Drag.active: dragMa.drag.active
                        Drag.dragType: Drag.Automatic
                        Drag.supportedActions: Qt.CopyAction
                        Drag.mimeData: {
                            "text/uri-list": root.fileUri(modelData.path) }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Design.space12
                            anchors.rightMargin: Design.space8
                            spacing: Design.space8
                            Icon {
                                glyph: modelData.isDir ? "\uf07b" : "\uf15b"
                                color: modelData.exists
                                    ? Theme.primary : Design.faint
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                Label { text: modelData.name
                                    elide: Text.ElideMiddle
                                    Layout.fillWidth: true
                                    font.pixelSize: Design.textBody
                                    font.weight: Design.weightLabel }
                                Label {
                                    text: modelData.exists
                                        ? root.fmtSize(modelData.size)
                                        : I18n.tr("Arquivo não existe mais.")
                                    color: Design.muted
                                    font.pixelSize: Design.textCaption
                                    elide: Text.ElideMiddle
                                    Layout.fillWidth: true }
                            }
                            Icon { glyph: "\uf1d8"; color: Design.muted
                                Accessible.role: Accessible.Button
                                Accessible.name: I18n.tr("Enviar pro celular")
                                MouseArea { anchors.fill: parent
                                    anchors.margins: -6
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.sendItem(row.modelData) } }
                            Icon { glyph: "\uf0c5"; color: Design.muted
                                Accessible.role: Accessible.Button
                                Accessible.name: I18n.tr("Copiar caminho")
                                MouseArea { anchors.fill: parent
                                    anchors.margins: -6
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.copyItem(row.modelData) } }
                            Icon { glyph: "\uf00d"; color: Design.muted
                                Accessible.role: Accessible.Button
                                Accessible.name: I18n.tr("Remover")
                                MouseArea { anchors.fill: parent
                                    anchors.margins: -6
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.removeItem(row.modelData) } }
                        }
                        MouseArea {
                            id: dragMa
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: parent.width - 120
                            drag.target: dragProxy
                            drag.threshold: 12
                        }
                        Item { id: dragProxy; width: 1; height: 1 }
                    }
                    Label {
                        anchors.centerIn: parent
                        width: parent.width - Design.space24
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        visible: root.items.length === 0
                        text: I18n.tr("Nada guardado ainda")
                            + "\n" + I18n.tr("Arraste um arquivo pra aba na borda da tela.")
                        color: Design.faint
                        font.pixelSize: Design.textSmall
                    }
                }
                Label {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    visible: root.status !== ""
                    text: root.status
                    color: root.statusError ? Theme.error : Design.muted
                    font.pixelSize: Design.textCaption
                }
            }
        }
    }
}
