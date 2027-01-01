import QtQuick
import "../theme"
import "../config"
// Switch unico: 46x26, thumb 20. So visual; quem clica e a linha.
Rectangle {
    id: root
    property bool on: false
    implicitWidth: 46; implicitHeight: 26
    radius: Design.radiusPill
    color: on ? Theme.primary : Design.trackBg
    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
    Rectangle {
        width: 20; height: 20
        radius: Design.radiusPill
        anchors.verticalCenter: parent.verticalCenter
        x: 3
        transform: Translate {
            x: root.on ? 20 : 0
            Behavior on x { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
        }
        color: root.on ? Theme.onPrimaryColor : Design.ink
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
    }
}
