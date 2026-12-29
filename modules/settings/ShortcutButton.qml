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
    width: btnLabel.implicitWidth + 24; height: 34; radius: 11
    Layout.alignment: Qt.AlignVCenter
    color: primary
        ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.38)
        : Qt.rgba(1, 1, 1, 0.07)
    Label { id: btnLabel; anchors.centerIn: parent
        text: btn.text; font.pixelSize: 12; font.weight: Font.Medium }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
        preventStealing: true; onClicked: btn.tapped() }
}
