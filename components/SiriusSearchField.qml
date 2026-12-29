import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
// Campo de busca unico: inset, radiusMd, hairline, foco visivel.
// Altura padrao 40 (nav/settings); launcher usa controlH.
Rectangle {
    id: root
    property string placeholder: ""
    property alias text: searchInput.text
    property alias input: searchInput
    property int fieldH: 40
    signal edited(string t)
    signal accepted()
    Layout.fillWidth: true
    height: fieldH
    radius: Design.radiusMd
    color: Design.inset
    border.width: searchInput.activeFocus ? 2 : 1
    border.color: searchInput.activeFocus ? Design.focusRing : Design.hairline
    Behavior on border.color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
    MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor
        onClicked: searchInput.forceActiveFocus() }
    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Design.space12
        anchors.rightMargin: Design.space12
        spacing: Design.space8
        Icon {
            glyph: "\uf002"
            font.pixelSize: Design.textBody
            color: Design.muted
        }
        TextInput {
            id: searchInput
            Layout.fillWidth: true
            verticalAlignment: TextInput.AlignVCenter
            color: Design.ink
            font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking
            font.pixelSize: Design.textBody
            clip: true
            Accessible.role: Accessible.EditableText
            Accessible.name: root.placeholder
            onTextChanged: root.edited(text.trim())
            onAccepted: root.accepted()
            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: opacity > 0.01
                opacity: searchInput.text === "" ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                text: root.placeholder
                color: Design.muted
                font.pixelSize: Design.textBody
            }
        }
    }
}
