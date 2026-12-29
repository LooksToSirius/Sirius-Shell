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
        : Design.surface2
    Label { id: btnLabel; anchors.centerIn: parent
        text: btn.text; font.pixelSize: Design.textSmall; font.weight: Design.weightLabel }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
        preventStealing: true; onClicked: btn.tapped() }
}
