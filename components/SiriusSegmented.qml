import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
// Segmentado unico (Menu|Configuracoes, Conversa|Configurar):
// trilho inset, selecionado activeBgStrong + primary DemiBold.
// compact: segmentos pela largura do texto + pad; senao dividem o trilho.
Rectangle {
    id: root
    property var model: []
    property string selectedId: ""
    property bool compact: false
    property int segmentH: 40
    signal selected(string id)
    height: segmentH
    implicitWidth: compact ? segRow.implicitWidth + Design.space8 : 0
    radius: Design.radiusPill
    color: Design.inset
    RowLayout {
        id: segRow
        anchors.fill: parent; anchors.margins: Design.space4; spacing: Design.space4
        Repeater {
            model: root.model
            Rectangle {
                required property var modelData
                readonly property bool isSel: root.selectedId === modelData.id
                Layout.fillWidth: !root.compact
                Layout.fillHeight: true
                Layout.preferredWidth: root.compact ? segLabel.implicitWidth + Design.space14 * 2 : -1
                radius: Design.radiusPill
                color: isSel ? Design.activeBgStrong : segHover.hovered ? Design.surface2 : "transparent"
                Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                scale: segMa.pressed ? Motion.pressScale : 1
                Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
                Accessible.role: Accessible.PageTab
                Accessible.name: modelData.name
                Accessible.selected: isSel
                HoverHandler { id: segHover }
                Label {
                    id: segLabel
                    anchors.centerIn: parent
                    text: parent.modelData.name
                    // Idioma longo (de "Einstellungen") nao elide no
                    // segmentado: fonte cai um degrau antes de cortar.
                    // Heuristica por comprimento (implicitWidth aqui
                    // gerava binding loop com o tamanho da fonte)
                    font.pixelSize: parent.modelData.name.length > 13 && !root.compact
                        ? Design.textSmall : Design.textBody
                    font.weight: parent.isSel ? Design.weightStrong : Design.weightBody
                    color: parent.isSel ? Theme.primary : Design.muted
                }
                MouseArea { id: segMa; anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selected(parent.modelData.id) }
            }
        }
    }
}
