import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
// Linha de telemetria: rotulo, barra proporcional e valor.
RowLayout {
    property string label: ""; property real pct: -1; property string value: ""
    Layout.fillWidth: true; spacing: 10
    Label { text: parent.label; font.pixelSize: 11; color: Design.muted
        Layout.preferredWidth: 52 }
    Rectangle { Layout.fillWidth: true; height: 6; radius: 3
        color: Design.veil(0.09)
        Rectangle { height: parent.height; radius: 3; color: Theme.primary
            width: parent.width; transformOrigin: Item.Left
            scale: Math.max(0, Math.min(1, parent.parent.pct / 100))
            Behavior on scale { NumberAnimation { duration: Motion.content; easing.type: Motion.easeSettle } } } }
    Label { text: parent.value; font.pixelSize: 11; color: Design.ink
        Layout.preferredWidth: 76; horizontalAlignment: Text.AlignRight }
}
