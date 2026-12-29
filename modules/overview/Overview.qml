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
    readonly property int cols: matchCount <= 1 ? 1 : matchCount <= 4 ? 2
        : matchCount <= 9 ? 3 : 4
    function matches(t) {
        if (query === "") return true
        const q = query.toLowerCase()
        return ((t.title || "") + " " + (t.appId || "")).toLowerCase().includes(q)
    }
    // Workspace da janela via Hyprland (o foreign toplevel nao sabe).
    // Sem correspondencia, 0 e o selo nem aparece.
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
    WlrLayershell.namespace: Config.panelBlur ? "sirius:overview" : "siriusnoblur:overview"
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
            Rectangle { Layout.preferredWidth: 320; height: 40; radius: Design.radiusPill
                color: Design.inset
                RowLayout { anchors.fill: parent; anchors.leftMargin: Design.space14
                    anchors.rightMargin: Design.space14; spacing: Design.space8
                    Icon { glyph: "\uf002"; font.pixelSize: Design.textSmall; color: Design.muted }
                    TextInput { id: searchInput; Layout.fillWidth: true
                        verticalAlignment: TextInput.AlignVCenter
                        color: Design.ink; font.family: Config.fontFamily; font.pixelSize: Design.textBody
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
            Row { spacing: Design.space8
                Repeater { model: 10
                    Rectangle { required property int index
                        width: 40; height: 30; radius: Design.radiusPill
                        color: Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id === index + 1
                            ? Design.ink : wsMa.containsMouse ? Design.surface3 : Design.inset
                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                        scale: wsMa.pressed ? Motion.pressScale
                            : wsMa.containsMouse ? Motion.hoverScale : 1
                        Behavior on scale { NumberAnimation {
                            duration: wsMa.pressed ? Motion.press
                                : Motion.hover
                            easing.type: Motion.easeSettle } }
                        opacity: root.open ? 1 : 0
                        transform: Translate { y: root.open ? 0 : Motion.itemShift
                            Behavior on y { SequentialAnimation {
                                PauseAnimation { duration: root.open ? Math.min(index, 9) * Motion.stagger : 0 }
                                NumberAnimation { duration: root.open ? Motion.content : Motion.exit
                                    easing.type: root.open ? Motion.easeSettle : Motion.easeExit } } } }
                        Behavior on opacity { SequentialAnimation {
                            PauseAnimation { duration: root.open ? Math.min(index, 9) * Motion.stagger : 0 }
                            NumberAnimation { duration: root.open ? Motion.content : Motion.exit
                                easing.type: root.open ? Motion.easeOut : Motion.easeExit } } }
                        Label { anchors.centerIn: parent; text: index + 1; font.pixelSize: Design.textSmall
                            color: Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id === index + 1 ? Theme.background : Design.ink }
                        MouseArea { id: wsMa; anchors.fill: parent; hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { Hyprland.dispatch("hl.dsp.focus({ workspace = " + (index + 1) + " })"); root.open = false } } } } }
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
                Grid {
                    id: grid
                    anchors.centerIn: parent
                    columns: root.cols; columnSpacing: 16; rowSpacing: 16
                    readonly property int rows: Math.max(1, Math.ceil(root.matchCount / root.cols))
                    // Teto por quantidade: uma janela nao vira card gigante
                    // (antes 1152px de largura apagada); miniatura reconhecivel
                    // nao precisa ser enorme, precisa estar limpa.
                    readonly property real cellW: Math.max(160, Math.min(
                        root.matchCount <= 1 ? 640 : root.matchCount <= 2 ? 600
                            : root.matchCount <= 4 ? 540 : root.matchCount <= 9 ? 440 : 360,
                        (parent.width - (root.cols - 1) * 16) / root.cols,
                        ((parent.height - 44 - (rows - 1) * 16) / rows) * 16 / 9))
                    readonly property real thumbH: cellW * 9 / 16
                    readonly property real cellH: thumbH + 44
                    Repeater {
                        model: ToplevelManager.toplevels
                Rectangle {
                    required property var modelData
                    required property int index
                    visible: root.matches(modelData)
                    width: grid.cellW; height: grid.cellH
                    // Card OPACO de proposito: com panelColor translucido a
                    // regra de blur do Hyprland borrava atras da captura e
                    // o scrim escurecia a miniatura ate ela sumir. O fundo
                    // da tela continua translucido com blur (gosto do
                    // Rafael); a miniatura e ilha opaca e reconhecivel.
                    radius: Design.radiusLg; clip: true
                    color: Qt.rgba(Theme.background.r, Theme.background.g,
                                   Theme.background.b, 1)
                    border.width: 1; border.color: Design.hairline
                    opacity: root.open ? 1 : 0
                    scale: cardMa.pressed ? Motion.cardPressScale
                        : cardMa.containsMouse ? Motion.cardHoverScale : 1
                    transform: Translate { y: root.open ? 0 : Motion.itemShift
                        Behavior on y { SequentialAnimation {
                            PauseAnimation { duration: root.open ? Math.min(index, 11) * Motion.stagger : 0 }
                            NumberAnimation { duration: root.open ? Motion.content : Motion.exit
                                easing.type: root.open ? Motion.easeSettle : Motion.easeExit } } } }
                    Behavior on opacity { SequentialAnimation {
                        PauseAnimation { duration: root.open ? Math.min(index, 11) * Motion.stagger : 0 }
                        NumberAnimation { duration: root.open ? Motion.content : Motion.exit
                            easing.type: root.open ? Motion.easeOut : Motion.easeExit } } }
                    Behavior on scale { NumberAnimation {
                        duration: cardMa.pressed ? Motion.press : Motion.hover
                        easing.type: Motion.easeSettle } }
                    // Captura cheia, sem margem, sem veu e sem blur por
                    // cima: o conteudo da janela e a razao desta tela.
                    ScreencopyView {
                        anchors.top: parent.top; anchors.left: parent.left
                        anchors.right: parent.right; height: grid.thumbH
                        captureSource: parent.modelData
                        live: root.open
                    }
                    // Rodape legivel: icone do app, titulo e workspace.
                    Rectangle {
                        anchors.left: parent.left; anchors.right: parent.right
                        anchors.bottom: parent.bottom; height: 44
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
                                font.pixelSize: Design.textBody; font.weight: Design.weightStrong
                                elide: Text.ElideRight
                            }
                            Rectangle {
                                readonly property int ws:
                                    root.workspaceOf(parent.parent.parent.modelData)
                                visible: ws > 0
                                width: wsLabel.implicitWidth + 16; height: 24
                                radius: Design.radiusMd; color: Design.inset
                                Label { id: wsLabel; anchors.centerIn: parent
                                    text: parent.ws; font.pixelSize: Design.textSmall
                                    color: Design.muted }
                            }
                        }
                    }
                    MouseArea { id: cardMa; anchors.fill: parent; hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { parent.modelData.activate(); root.open = false } }
                }
                    }
                }
            // Estado vazio desenhado no centro da area da grade (strings
            // ja existentes; nenhuma nova para o I18n).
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
        }
        Keys.onEscapePressed: root.open = false
        focus: root.open
    }
}
