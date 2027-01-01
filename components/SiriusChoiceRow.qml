import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
// Escolha por chips unica (Settings + Welcome eram copias).
ColumnLayout {
    id: root
    property string title: ""
    property var model: []
    property string current: ""
    signal selected(string id)
    signal hovered(string id)
    Layout.fillWidth: true
    spacing: Design.space10
    Label {
        text: root.title
        visible: text !== ""
        font.pixelSize: Design.textBody
        font.weight: Design.weightLabel
        color: Design.ink
    }
    Flow {
        Layout.fillWidth: true
        spacing: Design.space8
        Repeater {
            model: root.model
            SiriusChip {
                required property var modelData
                text: modelData.name
                selected: root.current === modelData.id
                onTapped: root.selected(modelData.id)
                onHovered: on => root.hovered(on ? modelData.id : "")
            }
        }
    }
}
