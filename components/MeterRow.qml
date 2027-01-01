import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
// Linha de telemetria: rotulo, barra proporcional e valor.
// Valor tabular em coluna fixa a direita: nao danca ao vivo.
// A coleta segue a 1 Hz; a barra interpola LINEAR entre amostras
// (980 ms, sem overshoot, nunca passa do valor medido) animando so
// o scale, transform composto na GPU: 60 fps sem relayout, sem
// repaint e sem processo novo. O numero continua sendo a amostra
// real, snap a 1 Hz. Estilo desligada volta ao snap.
RowLayout {
    property string label: ""; property real pct: -1; property string value: ""
    Layout.fillWidth: true; spacing: Design.space10
    Label { text: parent.label; font.pixelSize: Design.textCaption; color: Design.muted
        Layout.preferredWidth: 52 }
    Rectangle { Layout.fillWidth: true; height: 6; radius: 3
        color: Design.surface3
        Rectangle { height: parent.height; radius: 3; color: Theme.primary
            width: parent.width; transformOrigin: Item.Left
            scale: Math.max(0, Math.min(1, parent.parent.pct / 100))
            Behavior on scale { NumberAnimation {
                duration: Motion.style === "desligada" ? 0 : 980
                easing.type: Easing.Linear } } } }
    Label { text: parent.value; font.pixelSize: Design.textCaption; color: Design.ink
        tabular: true
        Layout.preferredWidth: 76; horizontalAlignment: Text.AlignRight }
}
