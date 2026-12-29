import QtQuick
import "../../theme"
import "../../config"
import "../../components"

// Botao de transporte do Sirius Player: tudo em branco. Primario e
// ativo preenchidos de branco (glifo escuro); inativo, glifo branco.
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
    color: (primary || active) ? "#ffffff"
        : ma.pressed ? Qt.rgba(1, 1, 1, 0.22)
        : ma.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
    scale: ma.pressed ? Motion.pressScale : ma.containsMouse ? Motion.hoverScale : 1
    Behavior on scale { NumberAnimation {
        duration: ma.pressed ? Motion.press : Motion.hover
        easing.type: Motion.easeSettle } }
    Icon { anchors.centerIn: parent; glyph: root.glyph
        font.pixelSize: root.primary ? Design.iconXl : Design.iconLg
        color: (root.primary || root.active) ? "#111111" : "#ffffff" }
    Rectangle { visible: root.active && !root.primary
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: 3
        width: 4; height: 4; radius: 2; color: "#111111" }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true
        enabled: root.enabledBtn; cursorShape: Qt.PointingHandCursor
        onClicked: root.tapped() }
}
