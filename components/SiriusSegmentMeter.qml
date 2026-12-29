import QtQuick
import "../theme"
import "../config"
// Medidor segmentado do OSD: 24 segmentos, acesos = valor real.
// E a lingua do analisador (leitura de medidor), nao decoracao:
// o numero exato continua ao lado, no OSD.
Row {
    id: root
    property real value: 0        // 0..1 real
    property bool muted: false
    spacing: 3
    Repeater {
        model: 24
        Rectangle {
            required property int index
            width: 8; height: 18; radius: 2
            readonly property bool lit: !root.muted
                && index < Math.round(Math.max(0, Math.min(1, root.value)) * 24)
            color: lit ? Theme.primary : Design.trackBg
            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        }
    }
}
