import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"
PanelWindow {
    id: root
    property bool open: false
    property real triggerX: -1 // centro do gatilho na barra (D7); -1 = teclado
    property bool enteredOnce: false
    onOpenChanged: if (open) enteredOnce = true
    visible: open || panel.opacity > 0.01
    anchors.top: true; anchors.right: true
    margins.top: Design.surfaceTop; margins.right: Design.surfaceSide
    implicitWidth: Design.widthPower; implicitHeight: 448
    color: "transparent"; exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: Config.panelBlur ? "sirius:powermenu" : "siriusnoblur:" + "sirius:powermenu".slice(7)
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    Shortcut { sequence: "Escape"; enabled: root.open; onActivated: root.open = false }
    OutsideCatcher { active: root.open; onClicked: root.open = false }
    function toggle() { open = !open }
    component Entry: Rectangle {
        property string glyph: ""; property string title: ""; property var cmd: []
        property int entryIndex: 0
        property bool danger: false
        Layout.fillWidth: true; height: 58; radius: Design.radiusMd
        color: hover.containsMouse
            ? (danger ? Qt.rgba(Design.danger.r, Design.danger.g, Design.danger.b, 0.14)
                      : Design.hoverBg)
            : "transparent"
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        opacity: root.open ? 1 : 0
        scale: hover.pressed ? Motion.rowPressScale : 1
        transform: Translate { x: root.open ? 0 : Motion.itemShift
            Behavior on x { SequentialAnimation {
                PauseAnimation { duration: root.open ? entryIndex * Motion.stagger : 0 }
                NumberAnimation { duration: root.open ? Motion.content : Motion.exit; easing.type: Motion.easeSettle } } } }
        Behavior on opacity { SequentialAnimation {
            PauseAnimation { duration: root.open ? entryIndex * Motion.stagger : 0 }
            NumberAnimation { duration: root.open ? Motion.content : Motion.exit; easing.type: Motion.easeOut } } }
        Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
        Row { anchors.left: parent.left; anchors.leftMargin: Design.space14; anchors.verticalCenter: parent.verticalCenter; spacing: Design.space14
            Rectangle { width: 40; height: 40; radius: Design.radiusPill
                anchors.verticalCenter: parent.verticalCenter
                color: parent.parent.danger
                    ? Qt.rgba(Design.danger.r, Design.danger.g, Design.danger.b, 0.16)
                    : Design.surface2
                Icon { anchors.centerIn: parent; glyph: parent.parent.parent.glyph
                    font.pixelSize: Design.textTitleLg
                    color: parent.parent.parent.danger ? Design.danger : Design.ink } }
            Label { anchors.verticalCenter: parent.verticalCenter
                text: parent.parent.title; font.pixelSize: Design.textBodyLg
                font.weight: parent.parent.danger ? Design.weightLabel : Design.weightBody
                color: parent.parent.danger ? Design.danger : Design.ink } }
        MouseArea { id: hover; anchors.fill: parent; hoverEnabled: true; enabled: root.open
            cursorShape: Qt.PointingHandCursor
            onClicked: { root.open = false; Quickshell.execDetached(parent.cmd) } }
    }
    SiriusSurface {
        anchors.fill: parent
        id: panel
        opacity: root.open ? 1 : 0
        scale: root.open ? 1 : (root.enteredOnce ? Motion.exitScale : Motion.revealScale)
        transformOrigin: Item.TopRight
        transform: Translate {
            x: root.open ? 0 : Motion.triggerShift(root.triggerX,
                (root.screen ? root.screen.width : 1920) - Design.surfaceSide - Design.widthPower / 2)
            y: root.open ? 0 : (root.enteredOnce ? Motion.exitShift : Motion.revealShift)
            Behavior on x { NumberAnimation { duration: root.open ? Motion.enter : Motion.exit; easing.type: root.open ? Motion.easeReveal : Motion.easeExit; easing.overshoot: root.open ? Motion.overshoot : 0 } }
            Behavior on y { NumberAnimation { duration: root.open ? Motion.enter : Motion.exit; easing.type: root.open ? Motion.easeReveal : Motion.easeExit; easing.overshoot: root.open ? Motion.overshoot : 0 } } }
        Behavior on opacity { NumberAnimation { duration: root.open ? Motion.enter : Motion.exit; easing.type: root.open ? Motion.easeOut : Motion.easeExit } }
        Behavior on scale { NumberAnimation { duration: root.open ? Motion.enter : Motion.exit; easing.type: root.open ? Motion.easeReveal : Motion.easeExit; easing.overshoot: root.open ? Motion.overshoot : 0 } }
        CloseButton { onTapped: root.open = false }
        
        ColumnLayout {
            anchors.fill: parent; anchors.margins: Design.space18; spacing: Design.space6
            Label { text: I18n.tr("Sessão"); font.pixelSize: Design.textTitleLg; font.weight: Design.weightStrong
                color: Design.ink; Layout.bottomMargin: Design.space2; Layout.rightMargin: 42 }
            Rectangle { Layout.fillWidth: true; height: 1; color: Design.hairline
                Layout.bottomMargin: Design.space8 }
            Entry { glyph: "\uf023"; entryIndex: 0; title: I18n.tr("Bloquear"); cmd: ["qs", "-c", "sirius-shell", "ipc", "call", "sirius-lock", "lock"] }
            Entry { glyph: "\uf186"; entryIndex: 1; title: I18n.tr("Suspender"); cmd: ["systemctl", "suspend"] }
            Rectangle { Layout.fillWidth: true; height: 1; color: Design.hairline
                Layout.topMargin: Design.space6; Layout.bottomMargin: Design.space6
                Layout.leftMargin: Design.space12; Layout.rightMargin: Design.space12 }
            Entry { glyph: "\uf08b"; entryIndex: 2; danger: true; title: I18n.tr("Sair"); cmd: ["hyprctl", "dispatch", "hl.dsp.exit()"] }
            Entry { glyph: "\uf021"; entryIndex: 3; danger: true; title: I18n.tr("Reiniciar"); cmd: ["systemctl", "reboot"] }
            Entry { glyph: "\uf011"; entryIndex: 4; danger: true; title: I18n.tr("Desligar"); cmd: ["systemctl", "poweroff"] }
        }
    }
}
