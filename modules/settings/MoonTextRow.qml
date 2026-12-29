import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"

// Campo de texto rotulado das configuracoes (secao Moon).
ColumnLayout {
    id: trow
    property string title: ""; property string value: ""
    property string placeholder: ""
    signal edited(string v)
    Layout.fillWidth: true; spacing: Design.space6
    Label { text: trow.title; font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
    Rectangle { Layout.fillWidth: true; height: 40; radius: Design.radiusMd
        color: Design.inset; border.width: 1; border.color: Design.hairline
        TextInput { id: textIn; anchors.fill: parent
            anchors.leftMargin: Design.space12; anchors.rightMargin: Design.space12
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.textColor; font.family: Config.fontFamily
            font.pixelSize: Design.textBody; text: trow.value
            onEditingFinished: trow.edited(text.trim())
            onAccepted: focus = false
            Label { anchors.verticalCenter: parent.verticalCenter
                visible: textIn.text === ""; text: trow.placeholder
                color: Design.muted; font.pixelSize: Design.textBody } } }
}
