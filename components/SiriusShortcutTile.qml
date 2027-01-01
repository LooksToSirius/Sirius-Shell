import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
// Atalho horizontal do bento do Inicio: badge 38 + titulo/subtitulo.
Rectangle {
    id: root
    property string glyph: ""
    property string title: ""
    property string subtitle: ""
    signal tapped()
    Layout.fillWidth: true; height: 64; radius: Design.radiusLg
    color: hover.hovered ? Design.surface2 : Design.surface1
    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
    scale: ma.pressed ? Motion.cardPressScale : hover.hovered ? Motion.cardHoverScale : 1
    Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
    activeFocusOnTab: true
    border.width: activeFocus ? 2 : 0
    border.color: Design.focusRing
    Accessible.role: Accessible.Button
    Accessible.name: title
    Accessible.description: subtitle
    Keys.onReturnPressed: tapped()
    Keys.onSpacePressed: tapped()
    HoverHandler { id: hover }
    RowLayout {
        anchors.fill: parent; anchors.leftMargin: Design.space14
        anchors.rightMargin: Design.space14; spacing: Design.space12
        SiriusIconBadge { glyph: root.glyph; size: 38 }
        ColumnLayout { Layout.fillWidth: true; spacing: Design.space1
            Label { text: root.title; font.pixelSize: Design.textBodyLg
                font.weight: Design.weightStrong; color: Design.ink
                elide: Text.ElideRight; Layout.fillWidth: true }
            Label { text: root.subtitle; font.pixelSize: Design.textSmall
                color: Design.muted; elide: Text.ElideRight; Layout.fillWidth: true }
        }
        Icon { glyph: "\uf054"; font.pixelSize: Design.textCaption; color: Design.faint }
    }
    MouseArea { id: ma; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
        onClicked: root.tapped() }
}
