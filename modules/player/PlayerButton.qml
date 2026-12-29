import QtQuick
import "../../theme"
import "../../config"
import "../../components"

// Botao de transporte do Sirius Player: circulo neutro, primario
// preenchido com a cor do tema. Sem borda colorida.
Rectangle {
    id: root
    property string glyph: ""
    property bool primary: false
    property bool active: false
    property bool enabledBtn: true
    property int size: 44
    signal tapped()
    width: size; height: size; radius: size / 2
    opacity: enabledBtn ? 1 : Design.disabledOpacity
    color: primary ? Theme.primary
        : active ? Design.activeBgStrong
        : ma.pressed ? Design.pressBg
        : ma.containsMouse ? Design.hoverBg : "transparent"
    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
    scale: ma.pressed ? Motion.pressScale : ma.containsMouse ? Motion.hoverScale : 1
    Behavior on scale { NumberAnimation {
        duration: ma.pressed ? Motion.press : Motion.hover
        easing.type: Motion.easeSettle } }
    Icon { anchors.centerIn: parent; glyph: root.glyph
        font.pixelSize: root.primary ? Design.iconXl : Design.iconLg
        color: root.primary ? Theme.onPrimaryColor
            : root.active ? Theme.primary : Design.ink }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true
        enabled: root.enabledBtn; cursorShape: Qt.PointingHandCursor
        onClicked: root.tapped() }
}
