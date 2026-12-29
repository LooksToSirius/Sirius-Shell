import QtQuick
import "../theme"
import "../config"
// Mini-medidor vertical da barra (CPU/RAM): 3x14, preenchimento
// proporcional ao valor real ja lido. Sem valor valido, some.
Rectangle {
    id: root
    property real pct: -1         // 0..100 real; <0 = sem dado
    visible: pct >= 0
    width: 3; height: 14; radius: 1.5
    color: Design.trackBg
    Rectangle {
        anchors.left: parent.left; anchors.right: parent.right
        anchors.bottom: parent.bottom
        radius: 1.5; color: Theme.primary
        height: parent.height * Math.max(0, Math.min(1, root.pct / 100))
        Behavior on height { NumberAnimation { duration: Motion.content; easing.type: Motion.easeSettle } }
    }
}
