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
    Layout.fillWidth: true; spacing: 6
    Label { text: trow.title; font.pixelSize: 13; font.weight: Font.Medium }
    Rectangle { Layout.fillWidth: true; height: 40; radius: Design.radiusMd
        color: Design.inset; border.width: 1; border.color: Design.hairline
        TextInput { id: textIn; anchors.fill: parent
            anchors.leftMargin: 12; anchors.rightMargin: 12
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.textColor; font.family: Config.fontFamily
            font.pixelSize: 13; text: trow.value
            onEditingFinished: trow.edited(text.trim())
            onAccepted: focus = false
            Label { anchors.verticalCenter: parent.verticalCenter
                visible: textIn.text === ""; text: trow.placeholder
                color: Theme.textVariant; font.pixelSize: 13 } } }
}
