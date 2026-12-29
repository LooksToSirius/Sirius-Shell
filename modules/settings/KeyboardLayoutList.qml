import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"

// Lista pesquisavel de layouts de teclado: substitui o muro de chips
// (critica do Claude nos prints). Busca filtra por nome e codigo.
ColumnLayout {
    id: layoutList
    property string title: ""; property var model: []
    property string current: ""; property string query: ""
    signal selected(string id)
    Layout.fillWidth: true; spacing: Design.space8
    function fold(t) { return t.toLowerCase() }
    function visibleItems() {
        const q = fold(query.trim())
        if (q === "") return model
        return model.filter(m => fold(m.name + " " + m.id).includes(q)) }
    Label { text: layoutList.title; font.pixelSize: Design.textBody
        font.weight: Design.weightLabel }
    Rectangle { Layout.fillWidth: true; height: 40
        radius: Design.radiusMd; color: Design.inset
        border.width: 1; border.color: Design.hairline
        RowLayout { anchors.fill: parent; anchors.leftMargin: Design.space12
            anchors.rightMargin: Design.space12; spacing: Design.space8
            Label { text: "\uf002"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: Design.textBody; color: Design.muted }
            TextInput { id: layoutSearch; Layout.fillWidth: true
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.textColor; font.family: Config.fontFamily
                    font.letterSpacing: Design.tracking
                font.pixelSize: Design.textBody; clip: true
                onTextChanged: layoutList.query = text.trim()
                Label { anchors.verticalCenter: parent.verticalCenter
                    visible: opacity > 0.01
                    opacity: layoutSearch.text === "" ? 1 : 0
                    Behavior on opacity { NumberAnimation {
                        duration: Motion.hover
                        easing.type: Motion.easeOut } }
                    text: I18n.tr("Buscar layout…")
                    color: Design.muted
                    font.pixelSize: Design.textBody } } } }
    ColumnLayout { Layout.fillWidth: true; spacing: Design.space2
        Repeater { model: layoutList.visibleItems()
            Rectangle { required property var modelData
                readonly property bool selected:
                    layoutList.current === modelData.id
                Layout.fillWidth: true; height: 38
                radius: Design.radiusMd
                color: selected ? Design.activeBg
                    : rowHover.hovered ? Design.hairline : "transparent"
                Behavior on color { ColorAnimation {
                    duration: Motion.fast; easing.type: Motion.easeOut } }
                scale: rowMa.pressed ? Motion.rowPressScale : 1
                Behavior on scale { NumberAnimation {
                    duration: Motion.press; easing.type: Motion.easeSettle } }
                Accessible.role: Accessible.RadioButton
                Accessible.name: modelData.name
                Accessible.checked: selected
                HoverHandler { id: rowHover }
                RowLayout { anchors.fill: parent
                    anchors.leftMargin: Design.space12; anchors.rightMargin: Design.space12
                    Label { text: parent.parent.modelData.name
                        Layout.fillWidth: true; font.pixelSize: Design.textBody
                        font.weight: parent.parent.selected
                            ? Design.weightStrong : Design.weightBody
                        color: parent.parent.selected
                            ? Theme.primary : Design.ink }
                    Label { visible: parent.parent.selected
                        text: "\uf00c"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: Design.textSmall; color: Theme.primary } }
                MouseArea { id: rowMa; anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    preventStealing: true
                    onClicked: layoutList.selected(
                        parent.modelData.id) } } }
        Label { visible: layoutList.visibleItems().length === 0
            text: I18n.tr("Nenhum layout encontrado.")
            font.pixelSize: Design.textSmall; color: Design.muted } }
}
