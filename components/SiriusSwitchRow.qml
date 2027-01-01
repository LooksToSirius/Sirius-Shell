import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
// Linha com switch unica (Panel SwitchRow + Settings/Welcome
// ToggleRow): clique em qualquer lugar alterna. Com glyph vira a
// linha do Panel (52/60, badge, hover); sem glyph, a de Settings
// (altura pelo conteudo, minimo 52). title/sub sao aliases de
// text/subtitle pra migrar os dois usos sem reescrever chamada.
Rectangle {
    id: root
    property string glyph: ""
    property string text: ""
    property string subtitle: ""
    property alias title: root.text
    property alias sub: root.subtitle
    property bool on: false
    property bool enabledRow: true
    signal tapped()
    Layout.fillWidth: true
    implicitWidth: rowLayout.implicitWidth
    implicitHeight: glyph !== "" ? (subtitle !== "" ? 60 : 52)
        : Math.max(52, rowLayout.implicitHeight)
    radius: Design.radiusMd
    opacity: enabledRow ? 1 : Design.disabledOpacity
    color: ma.pressed && enabledRow ? Design.pressBg
        : hover.hovered && enabledRow ? Design.hoverBg : "transparent"
    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
    scale: ma.pressed && enabledRow ? Motion.rowPressScale : 1
    Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
    activeFocusOnTab: true
    border.width: activeFocus ? 2 : 0
    border.color: Design.focusRing
    Accessible.role: Accessible.CheckBox
    Accessible.name: text
    Accessible.description: subtitle
    Accessible.checkable: true
    Accessible.checked: on
    HoverHandler { id: hover }
    RowLayout {
        id: rowLayout
        anchors.fill: parent
        anchors.leftMargin: root.glyph !== "" ? Design.space10 : 0
        anchors.rightMargin: root.glyph !== "" ? Design.space14 : 0
        spacing: Design.rowGap
        SiriusIconBadge {
            glyph: root.glyph
            visible: root.glyph !== ""
            active: root.on
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Design.space1
            Label {
                text: root.text
                font.pixelSize: Design.textBody
                font.weight: Design.weightLabel
                color: Design.ink
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            Label {
                text: root.subtitle
                visible: text !== ""
                font.pixelSize: Design.textCaption
                color: Design.muted
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }
        SiriusSwitchPill {
            on: root.on
            Layout.alignment: Qt.AlignVCenter
        }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: if (root.enabledRow) root.tapped()
    }
    Keys.onReturnPressed: if (enabledRow) tapped()
    Keys.onSpacePressed: if (enabledRow) tapped()
}
