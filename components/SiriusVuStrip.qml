import QtQuick
import "../theme"
import "../config"

// Escala de sintonizador + agulha de nivel da dock Sintonia.
// O nivel vem do Spectrum unico (cava com refcount), calculado
// no Dock.qml: media relativa das bandas, sem promessa de dB —
// por isso a escala tem tracos, nao numeros inventados.
Item {
    id: strip
    property real level: 0
    property bool active: false
    readonly property real clamped: Math.max(0, Math.min(1, level))

    // Linha da escala
    Rectangle {
        anchors.left: parent.left; anchors.right: parent.right
        anchors.bottom: parent.bottom; anchors.bottomMargin: 3
        height: 1
        color: Qt.rgba(Theme.textColor.r, Theme.textColor.g,
                       Theme.textColor.b, 0.28)
    }
    // Tracos: curtos, medios a cada 5, longos nas pontas/centro
    Repeater {
        model: 21
        Rectangle {
            required property int index
            readonly property bool major: index % 10 === 0
            readonly property bool mid: index % 5 === 0
            x: index * (strip.width - 1) / 20
            anchors.bottom: parent.bottom; anchors.bottomMargin: 3
            width: 1
            height: major ? 9 : mid ? 6 : 3
            color: index >= 17
                ? Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.8)
                : Qt.rgba(Theme.textColor.r, Theme.textColor.g,
                          Theme.textColor.b, major ? 0.75 : 0.4)
        }
    }
    // Agulha: haste fina + ponta, cor do tema, repouso a esquerda
    Item {
        id: needle
        width: 2; height: parent.height
        x: strip.clamped * (strip.width - 2)
        Behavior on x {
            SmoothedAnimation { velocity: 900 }
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 1
            width: 2; height: parent.height - 2; radius: 1
            color: strip.active ? Theme.primary
                : Qt.rgba(Theme.primary.r, Theme.primary.g,
                          Theme.primary.b, 0.45)
            Behavior on color {
                ColorAnimation { duration: Motion.fast
                    easing.type: Motion.easeOut } }
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            width: 6; height: 6; radius: 3
            color: strip.active ? Theme.primary
                : Qt.rgba(Theme.primary.r, Theme.primary.g,
                          Theme.primary.b, 0.45)
        }
    }
}
