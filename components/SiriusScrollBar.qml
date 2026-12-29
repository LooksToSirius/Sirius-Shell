import QtQuick
import "../theme"
import "../config"
// Scrollbar fina desenhada a mao (sem QtQuick.Controls): trilho 4
// veilFaint, thumb veilStrong, largura fixa pra nao deslocar
// conteudo. Uso: anchors.right do Flickable + target: flickable.
Item {
    id: root
    property Flickable target: null
    property bool shown: true
    width: 4
    visible: shown && target !== null && target.contentHeight > target.height + 1
    opacity: visible ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
    Rectangle {
        anchors.fill: parent
        radius: Design.radiusPill
        color: Design.veilFaint
    }
    Rectangle {
        width: parent.width
        radius: Design.radiusPill
        color: Design.veilStrong
        height: root.target && root.target.contentHeight > 0
            ? Math.max(24, root.height * root.target.height / root.target.contentHeight)
            : root.height
        y: root.target && root.target.contentHeight > root.target.height
            ? (root.height - height) * Math.max(0, Math.min(1,
                root.target.contentY / (root.target.contentHeight - root.target.height)))
            : 0
    }
}
