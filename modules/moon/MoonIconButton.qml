import QtQuick
import "../../theme"
import "../../components"

Rectangle {
    id: btn
    property string glyph: ""
    property string tip: ""
    property int size: 36
    signal tapped()
    implicitWidth: size; implicitHeight: size; radius: Design.radiusPill
    color: btnHover.hovered ? Design.surface3 : Design.surface1
    scale: btnMa.pressed ? Motion.pressScale : 1
    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
    Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
    Accessible.role: Accessible.Button
    Accessible.name: tip
    HoverHandler { id: btnHover }
    Text { anchors.centerIn: parent; text: btn.glyph; color: Design.ink
        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: Design.textBodyLg }
    MouseArea { id: btnMa; anchors.fill: parent
        cursorShape: Qt.PointingHandCursor; onClicked: btn.tapped() }
}
