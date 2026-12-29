import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"
// Painel da Moon — somente UI nesta fase.
// TODO backend: plugar aqui o envio da mensagem (processo/socket/API
// da Moon) e a lista de respostas; o campo abaixo já captura o texto.
PanelWindow {
    id: root
    property bool open: false
    property bool enteredOnce: false
    onOpenChanged: if (open) enteredOnce = true
    property string lastMsg: ""
    visible: open || panel.opacity > 0.01
    anchors.top: true
    anchors.right: true
    margins.top: 64
    margins.right: 10
    implicitWidth: 380
    implicitHeight: 480
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: Config.panelBlur ? "sirius:moon" : "siriusnoblur:" + "sirius:moon".slice(7)
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    Shortcut { sequence: "Escape"; enabled: root.open; onActivated: root.open = false }
    OutsideCatcher { active: root.open; onClicked: root.open = false }
    function toggle() { open = !open; if (open) input.forceActiveFocus() }
    Rectangle {
        anchors.fill: parent; radius: Config.panelRadius; color: Theme.panelColor
        id: panel
        opacity: root.open ? 1 : 0
        scale: root.open ? 1 : (root.enteredOnce ? Motion.exitScale : Motion.revealScale)
        transformOrigin: Item.TopRight
        transform: Translate { y: root.open ? 0 : (root.enteredOnce ? Motion.exitShift : Motion.revealShift)
            Behavior on y { NumberAnimation { duration: root.open ? Motion.enter : Motion.exit; easing.type: root.open ? Motion.easeReveal : Motion.easeExit; easing.overshoot: root.open ? Motion.overshoot : 0 } } }
        Behavior on opacity { NumberAnimation { duration: root.open ? Motion.enter : Motion.exit; easing.type: root.open ? Motion.easeOut : Motion.easeExit } }
        Behavior on scale { NumberAnimation { duration: root.open ? Motion.enter : Motion.exit; easing.type: root.open ? Motion.easeReveal : Motion.easeExit; easing.overshoot: root.open ? Motion.overshoot : 0 } }
        CloseButton { onTapped: root.open = false }
        
        ColumnLayout {
            anchors.fill: parent; anchors.margins: Design.panelPad; spacing: 14
            RowLayout {
                spacing: 12
                opacity: root.open ? 1 : 0
                transform: Translate { y: root.open ? 0 : Motion.itemShift
                    Behavior on y { NumberAnimation { duration: Motion.content; easing.type: Motion.easeSettle } } }
                Behavior on opacity { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
                Rectangle {
                    width: 46; height: 46; radius: 23
                    color: avatarMa.containsMouse ? Design.surface3 : Design.activeBg
                    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                    scale: avatarMa.pressed ? Motion.pressScale
                        : avatarMa.containsMouse ? Motion.hoverScale : 1
                    Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                    MouseArea { id: avatarMa; anchors.fill: parent; hoverEnabled: true }
                    Text { anchors.centerIn: parent; text: "☾"; color: Theme.primary
                        font.family: Config.fontFamily; font.pixelSize: 24 }
                }
                Column {
                    Text { text: "Moon"; color: Design.ink; font.family: Config.fontFamily
                        font.pixelSize: 18; font.bold: true }
                    Text { text: I18n.tr("sua assistente na Sirius"); color: Design.muted
                        font.family: Config.fontFamily; font.pixelSize: 12 }
                }
            }
            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true; radius: Design.radiusMd; color: Design.inset
                opacity: root.open ? 1 : 0
                transform: Translate { y: root.open ? 0 : Motion.itemShift
                    Behavior on y { SequentialAnimation {
                        PauseAnimation { duration: root.open ? Motion.stagger : 0 }
                        NumberAnimation { duration: Motion.content; easing.type: Motion.easeSettle } } } }
                Behavior on opacity { SequentialAnimation {
                    PauseAnimation { duration: root.open ? Motion.stagger : 0 }
                    NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } } }
                Text {
                    id: messageText
                    anchors.centerIn: parent; width: parent.width - 40
                    onTextChanged: messageFade.restart()
                    SequentialAnimation {
                        id: messageFade
                        NumberAnimation { target: messageText; property: "opacity"; to: 0
                            duration: Motion.press; easing.type: Motion.easeExit }
                        NumberAnimation { target: messageText; property: "opacity"; to: 1
                            duration: Motion.content; easing.type: Motion.easeOut }
                    }
                    horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                    text: root.lastMsg !== "" ? I18n.tr("Você: ") + root.lastMsg + I18n.tr("\n\n(backend da Moon ainda não ligado)") : I18n.tr("Oi, Rafael. Em breve eu respondo daqui de dentro da shell.")
                    color: Design.muted; font.family: Config.fontFamily; font.pixelSize: 14
                }
            }
            Rectangle {
                Layout.fillWidth: true; height: Design.controlH; radius: Design.radiusMd; color: Design.inset
                opacity: root.open ? 1 : 0
                transform: Translate { y: root.open ? 0 : Motion.itemShift
                    Behavior on y { SequentialAnimation {
                        PauseAnimation { duration: root.open ? Motion.stagger * 2 : 0 }
                        NumberAnimation { duration: Motion.content; easing.type: Motion.easeSettle } } } }
                Behavior on opacity { SequentialAnimation {
                    PauseAnimation { duration: root.open ? Motion.stagger * 2 : 0 }
                    NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } } }
                TextInput {
                    id: input
                    anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
                    verticalAlignment: TextInput.AlignVCenter
                    color: Design.ink; font.family: Config.fontFamily; font.pixelSize: 15
                    // TODO: enviar `text` ao backend da Moon e limpar o campo.
                    onAccepted: { if (text.trim() !== "") root.lastMsg = text.trim(); text = "" }
                    Keys.onEscapePressed: root.open = false
                }
                Text { anchors.left: parent.left; anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    visible: opacity > 0.01
                    opacity: input.text === "" ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                    text: I18n.tr("Fala comigo…")
                    color: Design.muted; font.family: Config.fontFamily; font.pixelSize: 14 }
            }
        }
    }
}
