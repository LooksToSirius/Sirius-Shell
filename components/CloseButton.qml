import QtQuick
import "../theme"
// Botao X visivel pra fechar painel/menu (Esc tambem fecha; hover nao fecha mais).
Rectangle {
    id: btn
    signal tapped()
    width: 32; height: 32; radius: Design.radiusSm; z: 100
    anchors.top: parent.top; anchors.right: parent.right; anchors.margins: Design.space16
    color: hover.hovered ? Design.surface3 : Design.surface1
    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
    scale: ma.pressed ? Motion.pressScale : hover.hovered ? Motion.hoverScale : 1
    Behavior on scale { NumberAnimation { duration: ma.pressed ? Motion.press : Motion.hover
        easing.type: Motion.easeSettle } }
    Accessible.role: Accessible.Button
    Accessible.name: "Fechar"
    HoverHandler { id: hover }
    Text {
        anchors.centerIn: parent; text: "\uf00d"; color: Design.ink
        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: Design.iconSizeSm
    }
    MouseArea { id: ma; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: btn.tapped() }
}
