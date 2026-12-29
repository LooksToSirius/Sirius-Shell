import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
// Linha de telemetria: rotulo, barra proporcional e valor.
// Valor tabular em coluna fixa a direita: nao danca ao vivo.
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
            // Sem Behavior: dado de 1Hz nao se interpola (overshoot
            // na elastica passava do valor real). Snap honesto.
            } }
    Label { text: parent.value; font.pixelSize: Design.textCaption; color: Design.ink
        tabular: true
        Layout.preferredWidth: 76; horizontalAlignment: Text.AlignRight }
}
