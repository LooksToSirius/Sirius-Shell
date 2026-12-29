import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import "../theme"
import "../config"
// Carregamento desenhado unico: spinner 16 primary + texto small
// muted (o que o scan Wi-Fi ja fazia, promovido a componente).
// skeleton: 3 linhas surface1 pulsando, so onde a forma e
// previsivel (catalogo/lista). Sem shimmer/gradiente, sem dado
// inventado enquanto carrega — so o estado, nada de numero.
ColumnLayout {
    id: root
    property string text: ""
    property bool skeleton: false
    // Visivel de verdade: visible proprio continua true com o painel
    // fechado (janela escondida apos o fade de saida) -- sem isto o
    // spinner/skeleton rodava pra sempre atras de painel fechado,
    // ex. catalogo vazio com Settings fechado.
    readonly property bool shown: visible
        && (!Window.window || Window.window.visible)
    Layout.fillWidth: true
    spacing: Design.space12
    RowLayout {
        spacing: Design.space8
        Icon {
            glyph: "\uf110"
            color: Theme.primary
            font.pixelSize: Design.iconLg
            Layout.alignment: Qt.AlignVCenter
            // paused, nao running: fechar/abrir o painel ou trocar
            // pra minimalista congela o angulo, sem salto pra 0.
            RotationAnimation on rotation {
                from: 0; to: 360
                duration: 900
                loops: Animation.Infinite
                running: true
                paused: !(root.shown && Motion.continuous)
            }
        }
        Label {
            text: root.text
            visible: text !== ""
            font.pixelSize: Design.textSmall
            color: Design.muted
            Layout.alignment: Qt.AlignVCenter
        }
    }
    ColumnLayout {
        id: skeletonCol
        visible: root.skeleton
        Layout.fillWidth: true
        spacing: Design.space8
        opacity: 0.75
        // Um pulso no pai em vez de 3 animacoes identicas nas linhas.
        SequentialAnimation on opacity {
            loops: Animation.Infinite
            running: root.shown && root.skeleton && Motion.continuous
            onRunningChanged: if (!running) skeletonCol.opacity = 0.75
            NumberAnimation { to: 1; duration: Motion.slow; easing.type: Motion.easeInOut }
            NumberAnimation { to: 0.5; duration: Motion.slow; easing.type: Motion.easeInOut }
        }
        Repeater {
            model: 3
            Rectangle {
                required property int index
                Layout.fillWidth: true
                Layout.rightMargin: index === 2 ? 120 : index === 1 ? 48 : 0
                height: 44
                radius: Design.radiusMd
                color: Design.surface1
            }
        }
    }
}
