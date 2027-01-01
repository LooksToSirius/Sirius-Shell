import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"
// Overview: miniaturas ao vivo (ScreencopyView) agrupadas, clique foca.
// Menu transparente, sem bordas coloridas, Geist.
PanelWindow {
    id: root
    property bool open: false
    property real triggerX: -1 // centro do gatilho na barra (D7); -1 = teclado
    property bool enteredOnce: false
    property string query: ""
    readonly property int winCount: ToplevelManager.toplevels.values.length
    // Grade pelo numero de janelas VISIVEIS (busca filtrando nao deixa
    // buraco nem card gigante): 1 janela e um card, nao uma tela.
    readonly property int matchCount:
        ToplevelManager.toplevels.values.filter(t => matches(t)).length
    // Secoes por workspace ocupado (L5): ordem numerica, janela sem
    // workspace identificado vai pra ultima secao (ws 0), nunca some.
    // Busca filtra antes: secao sem match nao existe.
    readonly property var sections: {
        const byWs = {}
        for (const t of ToplevelManager.toplevels.values) {
            if (!matches(t)) continue
            const ws = workspaceOf(t)
            if (!byWs[ws]) byWs[ws] = []
            byWs[ws].push(t)
        }
        const ids = Object.keys(byWs).map(Number)
            .sort((a, b) => (a === 0 ? 99 : a) - (b === 0 ? 99 : b))
        return ids.map(ws => ({ ws: ws, items: byWs[ws] }))
    }
    readonly property var emptyWorkspaces: {
        const occupied = {}
        for (const t of ToplevelManager.toplevels.values) {
            const ws = workspaceOf(t)
            if (ws >= 1 && ws <= 10) occupied[ws] = true
        }
        const out = []
        for (let i = 1; i <= 10; i++) if (!occupied[i]) out.push(i)
        return out
    }
    function cellWidthFor(count, avail) {
        const spec = count <= 1 ? 560 : count === 2 ? 440
            : count === 3 ? 360 : 320
        return Math.max(200, Math.min(spec, avail))
    }
    function matches(t) {
        if (query === "") return true
        const q = query.toLowerCase()
        return ((t.title || "") + " " + (t.appId || "")).toLowerCase().includes(q)
    }
    // Workspace da janela via Hyprland (o foreign toplevel nao sabe).
    // Sem correspondencia, 0 e o selo nem aparece.
    // Endereco Hyprland da janela (identidade estavel pro arrastar).
    // Sem endereco, cai pro titulo e o hypr.py so move se for unico.
    function addressOf(t) {
        const vals = (Hyprland.toplevels && Hyprland.toplevels.values) || []
        for (const h of vals) {
            const same = (h.wayland && h.wayland === t)
                || ((h.title || "") === (t.title || "")
                    && (h.class || h.appId || "") === (t.appId || ""))
            if (same && h.address) return h.address
        }
        return t.title || t.appId || ""
    }
    property string dragTitle: ""
    property int dropWs: -1
    function moveWindow(t, ws) {
        if (!t || ws < 1 || ws > 10 || workspaceOf(t) === ws) return
        Quickshell.execDetached(["python3",
            Quickshell.shellDir + "/scripts/hypr.py",
            "move-window", String(ws), addressOf(t)])
    }
    function workspaceOf(t) {
        const vals = (Hyprland.toplevels && Hyprland.toplevels.values) || []
        for (const h of vals) {
            const same = (h.wayland && h.wayland === t)
                || ((h.title || "") === (t.title || "")
                    && (h.class || h.appId || "") === (t.appId || ""))
            if (same && h.workspace) return h.workspace.id || 0
        }
        return 0
    }
    onOpenChanged: { if (open) { enteredOnce = true; query = ""; searchInput.text = ""
        searchInput.forceActiveFocus() } }
    visible: open || bg.opacity > 0.01
    anchors.top: true; anchors.left: true; anchors.right: true; anchors.bottom: true
    color: "transparent"; exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: Config.panelBlurActive ? "sirius:overview" : "siriusnoblur:overview"
    WlrLayershell.layer: WlrLayer.Overlay
    Shortcut { sequence: "Escape"; enabled: root.open; onActivated: root.open = false }
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    function toggle() { open = !open }
    Rectangle {
        id: bg
        anchors.fill: parent; color: Theme.scrim
        opacity: root.open ? 1 : 0
        Behavior on opacity { NumberAnimation {
            duration: root.open ? Motion.slow : Motion.exit
            easing.type: root.open ? Motion.easeOut : Motion.easeExit } }
        MouseArea { anchors.fill: parent; onClicked: root.open = false }
        ColumnLayout {
            // Abaixo da barra (nada de titulo/X sobre a barra desfocada)
            anchors.fill: parent; spacing: Design.space18
            anchors.leftMargin: Design.space48; anchors.rightMargin: Design.space48
            anchors.bottomMargin: Design.space48
            anchors.topMargin: Config.barPosition === "bottom" ? 48
                : Config.barOpt("thickness") + Config.barOpt("margin") + 28
            scale: root.open ? 1
                : (root.enteredOnce ? Motion.exitScale : Motion.revealScale)
            transform: Translate {
                x: root.open ? 0 : Motion.triggerShift(root.triggerX,
                    (root.screen ? root.screen.width : 1920) / 2)
                Behavior on x { NumberAnimation {
                    duration: root.open ? Motion.slow : Motion.exit
                    easing.type: root.open ? Motion.easeReveal : Motion.easeExit
                    easing.overshoot: root.open ? Motion.overshoot : 0 } }
                y: root.open ? 0
                    : (root.enteredOnce ? Motion.exitShift : Motion.revealShift)
                Behavior on y { NumberAnimation {
                    duration: root.open ? Motion.slow : Motion.exit
                    easing.type: root.open ? Motion.easeReveal : Motion.easeExit
                    easing.overshoot: root.open ? Motion.overshoot : 0 } } }
            Behavior on scale { NumberAnimation {
                duration: root.open ? Motion.slow : Motion.exit
                easing.type: root.open ? Motion.easeReveal : Motion.easeExit
                easing.overshoot: root.open ? Motion.overshoot : 0 } }
            RowLayout { Layout.fillWidth: true; spacing: Design.space16
            Label { text: I18n.tr("Visão geral"); font.pixelSize: Design.textHeading; font.weight: Design.weightStrong; color: Design.ink }
            Label { text: root.winCount + ""; font.pixelSize: Design.textBody
                color: Design.muted; tabular: true }
            Item { Layout.fillWidth: true }
            Rectangle { Layout.preferredWidth: 380; height: 44; radius: Design.radiusPill
                color: Design.inset
                RowLayout { anchors.fill: parent; anchors.leftMargin: Design.space14
                    anchors.rightMargin: Design.space14; spacing: Design.space8
                    Icon { glyph: "\uf002"; font.pixelSize: Design.textSmall; color: Design.muted }
                    TextInput { id: searchInput; Layout.fillWidth: true
                        verticalAlignment: TextInput.AlignVCenter
                        color: Design.ink; font.family: Config.fontFamily
                    font.pixelSize: Design.textBody
                        onTextChanged: root.query = text.trim()
                        onAccepted: { const tops = ToplevelManager.toplevels.values
                            for (const t of tops) if (root.matches(t)) {
                                t.activate(); root.open = false; break } }
                        Label { anchors.verticalCenter: parent.verticalCenter
                            visible: opacity > 0.01
                            opacity: searchInput.text === "" ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                            text: I18n.tr("Buscar janela")
                            color: Design.muted; font.pixelSize: Design.textBody } } } }
            Item { Layout.fillWidth: true }
            Rectangle { width: 36; height: 36; radius: Design.radiusPill
                Layout.alignment: Qt.AlignVCenter
                color: closeHover.hovered ? Design.surface3 : Design.inset
                Behavior on color { ColorAnimation { duration: Motion.fast
                    easing.type: Motion.easeOut } }
                scale: closeMa.pressed ? Motion.pressScale
                    : closeHover.hovered ? Motion.hoverScale : 1
                Behavior on scale { NumberAnimation {
                    duration: closeMa.pressed ? Motion.press : Motion.hover
                    easing.type: Motion.easeSettle } }
                Accessible.role: Accessible.Button
                Accessible.name: I18n.tr("Fechar")
                HoverHandler { id: closeHover }
                Text { anchors.centerIn: parent; text: "\uf00d"
                    color: Design.ink
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: Design.textBody }
                MouseArea { id: closeMa; anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.open = false } } }
            Item {
                Layout.fillWidth: true; Layout.fillHeight: true
                Flickable {
                    id: sectionsFlick
                    anchors.fill: parent; anchors.rightMargin: Design.space10
                    clip: true; boundsBehavior: Flickable.StopAtBounds
                    contentHeight: sectionsCol.implicitHeight
                    ColumnLayout {
                        id: sectionsCol
                        width: sectionsFlick.width; spacing: Design.space24
                        Repeater {
                            model: root.sections
                            ColumnLayout {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true; spacing: Design.space12
                                readonly property int secWs: modelData.ws
                                Rectangle {
                                    anchors.fill: parent; z: -1
                                    radius: Design.radiusLg
                                    color: Design.activeBg
                                    opacity: root.dropWs === parent.secWs
                                        && parent.secWs > 0 ? 1 : 0
                                    Behavior on opacity { NumberAnimation {
                                        duration: Motion.fast
                                        easing.type: Motion.easeOut } }
                                }
                                DropArea {
                                    anchors.fill: parent
                                    keys: ["sirius-window"]
                                    onEntered: drag => {
                                        if (parent.secWs > 0)
                                            root.dropWs = parent.secWs }
                                    onExited: if (root.dropWs === parent.secWs)
                                        root.dropWs = -1
                                    onDropped: drop => {
                                        if (parent.secWs > 0 && drop.source)
                                            root.moveWindow(
                                                drop.source.win, parent.secWs)
                                        root.dropWs = -1
                                    }
                                }
                                readonly property bool secFocused:
                                    Hyprland.focusedWorkspace
                                    && Hyprland.focusedWorkspace.id === secWs
                                RowLayout { spacing: Design.space10
                                    Rectangle {
                                        height: 28; radius: Design.radiusPill
                                        implicitWidth: chipLabel.implicitWidth + 24
                                        color: parent.parent.secFocused
                                            ? Theme.primary : Design.inset
                                        Label { id: chipLabel; anchors.centerIn: parent
                                            text: parent.parent.parent.secWs > 0
                                                ? I18n.tr("Workspace") + " " + parent.parent.parent.secWs
                                                : I18n.tr("Janela")
                                            font.pixelSize: Design.textSmall
                                            font.weight: Design.weightStrong
                                            color: parent.parent.parent.secFocused
                                                ? Theme.onPrimaryColor : Design.ink } }
                                    Label { text: parent.parent.modelData.items.length + ""
                                        font.pixelSize: Design.textSmall
                                        color: Design.muted; tabular: true }
                                }
                                Flow {
                                    Layout.fillWidth: true; spacing: 16
                                    Repeater {
                                        model: parent.parent.modelData.items
                                        Rectangle {
                                            required property var modelData
                                            required property int index
                                            readonly property real cellW:
                                                root.cellWidthFor(
                                                    parent.parent.modelData.items.length,
                                                    sectionsFlick.width)
                                            width: cellW
                                            height: cellW * 9 / 16 + 40
                                            // Card OPACO de proposito (decisao
                                            // registrada): miniatura e ilha
                                            // reconhecivel, sem blur sobre a
                                            // captura; fundo translucido fica.
                                            radius: Design.radiusLg; clip: true
                                            color: Qt.rgba(Theme.background.r, Theme.background.g,
                                                           Theme.background.b, 1)
                                            // Ativada: filete interno ink 35%
                                            // (foco neutro, nao borda colorida)
                                            border.width: activeFocus
                                                || modelData.activated ? 2 : 1
                                            border.color: activeFocus
                                                || modelData.activated
                                                ? Design.focusRing : Design.hairline
                                            opacity: root.open ? 1 : 0
                                            scale: cardMa.pressed ? Motion.cardPressScale
                                                : cardMa.containsMouse ? Motion.cardHoverScale : 1
                                            property real entryY: root.open ? 0 : Motion.itemShift
                                            Behavior on entryY { SequentialAnimation {
                                                PauseAnimation { duration: root.open ? Math.min(index, 7) * Motion.stagger : 0 }
                                                NumberAnimation { duration: Motion.content; easing.type: Motion.easeSettle } } }
                                            transform: Translate { x: dragProxy.x
                                                y: entryY + dragProxy.y }
                                            Behavior on opacity { SequentialAnimation {
                                                PauseAnimation { duration: root.open ? Math.min(index, 7) * Motion.stagger : 0 }
                                                NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } } }
                                            Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                                            Loader {
                                                anchors.top: parent.top; anchors.left: parent.left
                                                anchors.right: parent.right
                                                height: parent.cellW * 9 / 16
                                                active: root.open
                                                sourceComponent: Component {
                                                    ScreencopyView {
                                                        anchors.fill: parent
                                                        captureSource: parent.parent.modelData
                                                        live: true
                                                    }
                                                }
                                            }
                                            Rectangle {
                                                anchors.left: parent.left; anchors.right: parent.right
                                                anchors.bottom: parent.bottom; height: 40
                                                color: cardMa.containsMouse ? Design.surface2 : "transparent"
                                                Behavior on color { ColorAnimation {
                                                    duration: Motion.hover; easing.type: Motion.easeOut } }
                                                RowLayout {
                                                    anchors.fill: parent; spacing: Design.space10
                                                    anchors.leftMargin: Design.space14; anchors.rightMargin: Design.space12
                                                    Image {
                                                        Layout.preferredWidth: 22; Layout.preferredHeight: 22
                                                        sourceSize.width: 44; sourceSize.height: 44
                                                        fillMode: Image.PreserveAspectFit
                                                        source: Quickshell.iconPath(
                                                            parent.parent.parent.modelData.appId || "",
                                                            "application-x-executable")
                                                    }
                                                    Label {
                                                        Layout.fillWidth: true
                                                        text: parent.parent.parent.modelData.title
                                                            || parent.parent.parent.modelData.appId
                                                            || I18n.tr("Janela")
                                                        font.pixelSize: Design.textBody
                                                        font.weight: Design.weightStrong
                                                        elide: Text.ElideRight
                                                    }
                                                }
                                            }
                                            property var win: modelData
                                            activeFocusOnTab: true
                                            Accessible.role: Accessible.Button
                                            Accessible.name: modelData.title
                                                || modelData.appId || ""
                                            Keys.onReturnPressed: {
                                                modelData.activate()
                                                root.open = false }
                                            Keys.onSpacePressed: {
                                                modelData.activate()
                                                root.open = false }
                                            Keys.onPressed: event => {
                                                const ws = root.workspaceOf(modelData)
                                                if ((event.modifiers & Qt.ControlModifier)
                                                        && event.key === Qt.Key_Left) {
                                                    root.moveWindow(modelData,
                                                        Math.max(1, ws - 1))
                                                    event.accepted = true
                                                } else if ((event.modifiers & Qt.ControlModifier)
                                                        && event.key === Qt.Key_Right) {
                                                    root.moveWindow(modelData,
                                                        Math.min(10, ws + 1))
                                                    event.accepted = true
                                                }
                                            }
                                            Item { id: dragProxy }
                                            Drag.active: cardMa.drag.active
                                            Drag.keys: ["sirius-window"]
                                            Drag.source: parent
                                            Drag.hotSpot.x: width / 2
                                            Drag.hotSpot.y: height / 2
                                            MouseArea { id: cardMa; anchors.fill: parent; hoverEnabled: true
                                                cursorShape: drag.active
                                                    ? Qt.ClosedHandCursor
                                                    : Qt.PointingHandCursor
                                                drag.target: dragProxy
                                                drag.threshold: 10
                                                onPressed: parent.forceActiveFocus()
                                                onReleased: {
                                                    dragProxy.x = 0
                                                    dragProxy.y = 0
                                                    root.dropWs = -1
                                                }
                                                onClicked: if (!drag.active) {
                                                    parent.modelData.activate()
                                                    root.open = false } }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                SiriusScrollBar { anchors.right: parent.right; anchors.top: parent.top
                    anchors.bottom: parent.bottom; target: sectionsFlick }
                // Estado vazio desenhado (strings ja existentes).
                Column {
                    anchors.centerIn: parent; spacing: Design.space12
                    visible: opacity > 0.01
                    opacity: root.matchCount === 0 ? 1 : 0
                    Behavior on opacity { NumberAnimation {
                        duration: Motion.content; easing.type: Motion.easeOut } }
                    Icon { anchors.horizontalCenter: parent.horizontalCenter
                        glyph: "\uf24d"; font.pixelSize: Design.textDisplay; color: Design.muted }
                    Label { anchors.horizontalCenter: parent.horizontalCenter
                        text: root.winCount === 0 ? I18n.tr("Nenhuma janela aberta")
                            : I18n.tr("Nenhuma janela encontrada")
                        color: Design.muted; font.pixelSize: Design.textTitle }
                }
            }
            // Tira de workspaces vazios no rodape: clique pula e fecha.
            Row {
                Layout.alignment: Qt.AlignHCenter; spacing: Design.space8
                visible: root.emptyWorkspaces.length > 0
                Repeater { model: root.emptyWorkspaces
                    Rectangle { required property var modelData
                        width: 36; height: 28; radius: Design.radiusPill
                        color: root.dropWs === modelData
                            ? Design.activeBgStrong
                            : wsMa.containsMouse ? Design.surface3 : Design.inset
                        DropArea {
                            anchors.fill: parent
                            keys: ["sirius-window"]
                            onEntered: root.dropWs = parent.modelData
                            onExited: if (root.dropWs === parent.modelData)
                                root.dropWs = -1
                            onDropped: drop => {
                                if (drop.source)
                                    root.moveWindow(drop.source.win,
                                        parent.modelData)
                                root.dropWs = -1
                            }
                        }
                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                        scale: wsMa.pressed ? Motion.pressScale
                            : wsMa.containsMouse ? Motion.hoverScale : 1
                        Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                        Label { anchors.centerIn: parent; text: parent.modelData
                            font.pixelSize: Design.textSmall; color: Design.faint }
                        MouseArea { id: wsMa; anchors.fill: parent; hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { Quickshell.execDetached(["python3", Quickshell.shellDir + "/scripts/hypr.py", "workspace", String(parent.modelData)]); root.open = false } } } }
            }
        }
        Keys.onEscapePressed: root.open = false
        focus: root.open
    }
}
