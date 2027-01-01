import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
// Eyebrow de secao: filete de acento de 3px + rotulo (11 DemiBold,
// tracking largo, muted). Maiusculas vem do texto traduzido (i18n).
RowLayout {
    id: root
    property alias text: label.text
    Layout.fillWidth: true
    Layout.topMargin: Design.space6
    spacing: Design.space8
    Rectangle {
        width: 3; height: Design.space12; radius: 1.5
        color: Theme.primary
        Layout.alignment: Qt.AlignVCenter
    }
    Label {
        id: label
        font.pixelSize: Design.textEyebrow
        font.weight: Design.weightStrong
        font.letterSpacing: Design.letterSpacingEyebrow
        color: Design.muted
        Layout.fillWidth: true
    }
}
