import QtQuick
import "../theme"

// Anel de foco unico da shell: filete neutro interno de 2px com o
// token Design.focusRing. Nunca borda colorida, nunca glow.
// Uso: FocusRing { active: parent.activeFocus } dentro do item
// focavel, ou border.width/border.color com os mesmos tokens nos
// componentes que ja sao Rectangle.
Rectangle {
    property bool active: false
    anchors.fill: parent
    anchors.margins: 1
    radius: parent && parent.radius !== undefined
        ? Math.max(0, parent.radius - 1) : Design.radiusMd
    color: "transparent"
    border.width: active ? 2 : 0
    border.color: Design.focusRing
    opacity: active ? 1 : 0
    Behavior on opacity { NumberAnimation {
        duration: Motion.fast; easing.type: Motion.easeOut } }
}
