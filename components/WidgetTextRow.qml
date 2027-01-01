import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
import "../services"
// Campo de texto de uma linha dos ajustes por widget.
ColumnLayout {
    id: trow
    property string title: ""
    property string value: ""
    property string hint: ""
    signal accepted(string v)
    Layout.fillWidth: true; spacing: Design.space5
    Label { text: trow.title; font.pixelSize: Design.textBody
        font.weight: Design.weightLabel }
    Rectangle { Layout.fillWidth: true; height: 36
        radius: Design.radiusSm; color: Design.inset
        TextInput { anchors.fill: parent
            anchors.leftMargin: Design.space10
            anchors.rightMargin: Design.space10
            verticalAlignment: TextInput.AlignVCenter
            clip: true; color: Theme.textColor
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: Design.textSmall
            text: trow.value
            onAccepted: trow.accepted(text)
            onActiveFocusChanged: if (!activeFocus)
                trow.accepted(text) } }
    Label { text: trow.hint; visible: text !== ""
        font.pixelSize: Design.textCaption; color: Design.muted
        Layout.fillWidth: true; wrapMode: Text.WordWrap } }
