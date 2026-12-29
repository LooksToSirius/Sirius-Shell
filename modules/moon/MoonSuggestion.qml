import QtQuick
import "../../theme"
import "../../components"

Rectangle {
    id: chip
    property string text: ""
    signal tapped()
    implicitWidth: chipLabel.implicitWidth + 24; implicitHeight: 34; radius: Design.radiusPill
    color: chipHover.hovered ? Design.activeBg : Design.surface2
    scale: chipMa.pressed ? Motion.pressScale : 1
    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
    Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
    Accessible.role: Accessible.Button
    Accessible.name: text
    HoverHandler { id: chipHover }
    Label { id: chipLabel; anchors.centerIn: parent; text: chip.text
        font.pixelSize: Design.textSmall; color: Design.ink }
    MouseArea { id: chipMa; anchors.fill: parent
        cursorShape: Qt.PointingHandCursor; onClicked: chip.tapped() }
}
