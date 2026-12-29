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
    property bool enteredOnce: false
    property string query: ""
    readonly property int winCount: ToplevelManager.toplevels.values.length
    readonly property int cols: winCount <= 1 ? 1 : winCount <= 4 ? 2 : winCount <= 9 ? 3 : 4
    function matches(t) {
        if (query === "") return true
        const q = query.toLowerCase()
        return ((t.title || "") + " " + (t.appId || "")).toLowerCase().includes(q)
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
            anchors.fill: parent; spacing: 18
            anchors.leftMargin: 48; anchors.rightMargin: 48
            anchors.bottomMargin: 48
            anchors.topMargin: Config.barPosition === "bottom" ? 48
                : Config.barOpt("thickness") + Config.barOpt("margin") + 28
            scale: root.open ? 1
                : (root.enteredOnce ? Motion.exitScale : Motion.revealScale)
            transform: Translate {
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
            RowLayout { Layout.fillWidth: true; spacing: 16
            Label { text: I18n.tr("Visão geral"); font.pixelSize: 20; font.bold: true; color: Design.ink }
            Rectangle { Layout.preferredWidth: 320; height: 40; radius: 20
                color: Design.inset
                RowLayout { anchors.fill: parent; anchors.leftMargin: 14
                    anchors.rightMargin: 14; spacing: 8
                    Icon { glyph: "\uf002"; font.pixelSize: 12; color: Design.muted }
                    TextInput { id: searchInput; Layout.fillWidth: true
                        verticalAlignment: TextInput.AlignVCenter
                        color: Design.ink; font.family: Config.fontFamily; font.pixelSize: 13
                        onTextChanged: root.query = text.trim()
                        onAccepted: { const tops = ToplevelManager.toplevels.values
                            for (const t of tops) if (root.matches(t)) {
                                t.activate(); root.open = false; break } }
                        Label { anchors.verticalCenter: parent.verticalCenter
                            visible: opacity > 0.01
                            opacity: searchInput.text === "" ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                            text: I18n.tr("Buscar janela")
                            color: Design.muted; font.pixelSize: 13 } } } }
            Item { Layout.fillWidth: true }
            Row { spacing: 8
                Repeater { model: 10
                    Rectangle { required property int index
                        width: 40; height: 30; radius: 15
                        color: Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id === index + 1
                            ? Design.ink : wsMa.containsMouse ? Design.surface3 : Design.inset
                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                        scale: wsMa.pressed ? Motion.pressScale
                            : wsMa.containsMouse ? Motion.hoverScale : 1
                        Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                        opacity: root.open ? 1 : 0
                        transform: Translate { y: root.open ? 0 : Motion.itemShift
                            Behavior on y { SequentialAnimation {
                                PauseAnimation { duration: root.open ? Math.min(index, 9) * Motion.stagger : 0 }
                                NumberAnimation { duration: Motion.content; easing.type: Motion.easeSettle } } } }
                        Behavior on opacity { SequentialAnimation {
                            PauseAnimation { duration: root.open ? Math.min(index, 9) * Motion.stagger : 0 }
                            NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } } }
                        Label { anchors.centerIn: parent; text: index + 1; font.pixelSize: 12
                            color: Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id === index + 1 ? Theme.background : Design.ink }
                        MouseArea { id: wsMa; anchors.fill: parent; hoverEnabled: true
                            onClicked: { Hyprland.dispatch("hl.dsp.focus({ workspace = " + (index + 1) + " })"); root.open = false } } } } }
            Rectangle { width: 36; height: 36; radius: 18
                Layout.alignment: Qt.AlignVCenter
                color: closeHover.hovered ? Design.surface3 : Design.inset
                Behavior on color { ColorAnimation { duration: Motion.fast
                    easing.type: Motion.easeOut } }
                scale: closeMa.pressed ? Motion.pressScale
                    : closeHover.hovered ? Motion.hoverScale : 1
                Behavior on scale { NumberAnimation { duration: Motion.hover
                    easing.type: Motion.easeSettle } }
                Accessible.role: Accessible.Button
                Accessible.name: I18n.tr("Fechar")
                HoverHandler { id: closeHover }
                Text { anchors.centerIn: parent; text: "\uf00d"
                    color: Design.ink
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 13 }
                MouseArea { id: closeMa; anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.open = false } } }
            Item {
                Layout.fillWidth: true; Layout.fillHeight: true
                Grid {
                    id: grid
                    anchors.centerIn: parent
                    columns: root.cols; columnSpacing: 16; rowSpacing: 16
                    readonly property int rows: Math.max(1, Math.ceil(root.winCount / root.cols))
                    readonly property real cellW: Math.max(160, Math.min(
                        root.winCount <= 1 ? 1152 : root.winCount <= 2 ? 860 : 720,
                        (parent.width - (root.cols - 1) * 16) / root.cols,
                        ((parent.height - (rows - 1) * 16) / rows) * 16 / 9))
                    readonly property real cellH: cellW * 9 / 16 + 16
                    Repeater {
                        model: ToplevelManager.toplevels
                Rectangle {
                    required property var modelData
                    required property int index
                    visible: root.matches(modelData)
                    width: grid.cellW; height: grid.cellH
                    radius: Design.radiusLg; color: Theme.panelColor; clip: true
                    opacity: root.open ? 1 : 0
                    scale: cardMa.pressed ? Motion.cardPressScale
                        : cardMa.containsMouse ? Motion.cardHoverScale : 1
                    transform: Translate { y: root.open ? 0 : Motion.itemShift
                        Behavior on y { SequentialAnimation {
                            PauseAnimation { duration: root.open ? Math.min(index, 11) * Motion.stagger : 0 }
                            NumberAnimation { duration: Motion.content; easing.type: Motion.easeSettle } } } }
                    Behavior on opacity { SequentialAnimation {
                        PauseAnimation { duration: root.open ? Math.min(index, 11) * Motion.stagger : 0 }
                        NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } } }
                    Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                    ScreencopyView {
                        anchors.fill: parent; anchors.margins: 8
                        captureSource: parent.modelData
                        live: root.open
                    }
                    Rectangle {
                        anchors.left: parent.left; anchors.bottom: parent.bottom
                        anchors.margins: 12; radius: 12; color: Qt.rgba(Theme.background.r, Theme.background.g, Theme.background.b, 0.8)
                        width: title.implicitWidth + 20; height: 26
                        Label { id: title; anchors.centerIn: parent
                            text: parent.parent.modelData.title || parent.parent.modelData.appId || I18n.tr("Janela")
                            font.pixelSize: 11; elide: Text.ElideRight }
                    }
                    MouseArea { id: cardMa; anchors.fill: parent; hoverEnabled: true
                        onClicked: { parent.modelData.activate(); root.open = false } }
                }
                    }
                }
            }
            Label { Layout.alignment: Qt.AlignHCenter
                visible: opacity > 0.01
                opacity: root.winCount === 0 || (root.query !== ""
                    && !ToplevelManager.toplevels.values.some(t => root.matches(t))) ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
                text: root.winCount === 0 ? I18n.tr("Nenhuma janela aberta")
                    : I18n.tr("Nenhuma janela encontrada")
                color: Design.muted; font.pixelSize: 13 }
        }
        Keys.onEscapePressed: root.open = false
        focus: root.open
    }
}
