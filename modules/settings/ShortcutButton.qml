import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../components"

// Botao pequeno das linhas de atalho (Substituir/Restaurar/Cancelar).
Rectangle {
    id: btn
    property string text: ""
    property bool primary: false
    signal tapped()
    width: btnLabel.implicitWidth + 24; height: 34; radius: Design.radiusMd
    Layout.alignment: Qt.AlignVCenter
    color: primary
        ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.38)
        : btnMa.containsMouse ? Design.surface3 : Design.surface2
    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
    scale: btnMa.pressed ? Motion.pressScale
        : btnMa.containsMouse ? Motion.cardHoverScale : 1
    Behavior on scale { NumberAnimation {
        duration: btnMa.pressed ? Motion.press : Motion.hover
        easing.type: Motion.easeSettle } }
    Label { id: btnLabel; anchors.centerIn: parent
        text: btn.text; font.pixelSize: Design.textSmall; font.weight: Design.weightLabel }
    MouseArea { id: btnMa; anchors.fill: parent; hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        preventStealing: true; onClicked: btn.tapped() }
}
