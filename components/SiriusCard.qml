import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
// Card unico da shell (geometria do Panel, a referencia aprovada):
// radiusLg, surface1, pad 16, spacing 12, SEM borda — card se separa
// por superficie, nao por contorno. Settings/Welcome tinham hairline
// e pads 16/18; foram aposentados em favor deste.
Rectangle {
    id: root
    default property alias items: cardCol.data
    property int pad: Design.cardPad
    property int spacing: Design.space12
    Layout.fillWidth: true
    radius: Design.radiusLg
    color: Design.surface1
    border.width: 1
    border.color: Design.hairline
    implicitHeight: cardCol.implicitHeight + pad * 2
    Rectangle { anchors.top: parent.top; anchors.left: parent.left
        anchors.right: parent.right; anchors.margins: Design.radiusLg
        height: 1; color: Design.veilFaint }
    ColumnLayout {
        id: cardCol
        anchors.fill: parent
        anchors.margins: root.pad
        spacing: root.spacing
    }
}
