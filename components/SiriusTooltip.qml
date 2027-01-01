import QtQuick
import "../theme"
import "../config"
// Tooltip unico da shell (barra e dock): mesmo veu, raio e coreografia
// das superficies. Quem usa posiciona e diz quando mostrar; o atraso
// de hover mora aqui pra nao piscar ao atravessar a barra.
Rectangle {
    id: root
    property string text: ""
    property bool active: false
    // Abaixo do alvo (barra no topo) ou acima (dock embaixo).
    property bool below: true
    property bool _shown: false
    Timer {
        id: delay
        interval: Motion.slow
        onTriggered: root._shown = root.active && root.text !== ""
    }
    onActiveChanged: {
        if (active && text !== "") delay.restart()
        else { delay.stop(); _shown = false }
    }
    visible: opacity > 0.01
    z: 50
    width: tipLabel.implicitWidth + Design.space16
    height: Design.space24
    radius: Design.radiusSm
    color: Theme.panelColor
    border.width: 1
    border.color: Design.hairline
    opacity: _shown ? 1 : 0
    scale: _shown ? 1 : Motion.exitScale
    transform: Translate {
        y: root._shown ? 0 : (root.below ? -Motion.itemShift : Motion.itemShift)
        Behavior on y { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
    }
    Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
    Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
    Label {
        id: tipLabel
        anchors.centerIn: parent
        text: root.text
        font.pixelSize: Design.textCaption
        color: Design.ink
    }
}
