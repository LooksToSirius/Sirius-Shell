import QtQuick
import QtQuick.Layouts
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
    Layout.fillWidth: true
    spacing: Design.space12
    RowLayout {
        spacing: Design.space8
        Icon {
            glyph: "\uf110"
            color: Theme.primary
            font.pixelSize: Design.iconLg
            Layout.alignment: Qt.AlignVCenter
            RotationAnimation on rotation {
                from: 0; to: 360
                duration: 900
                loops: Animation.Infinite
                running: root.visible && Motion.continuous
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
        visible: root.skeleton
        Layout.fillWidth: true
        spacing: Design.space8
        Repeater {
            model: 3
            Rectangle {
                required property int index
                Layout.fillWidth: true
                Layout.rightMargin: index === 2 ? 120 : index === 1 ? 48 : 0
                height: 44
                radius: Design.radiusMd
                color: Design.surface1
                opacity: 0.5
                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    running: root.visible && root.skeleton && Motion.continuous
                    NumberAnimation { to: 1; duration: Motion.slow; easing.type: Motion.easeInOut }
                    NumberAnimation { to: 0.5; duration: Motion.slow; easing.type: Motion.easeInOut }
                }
            }
        }
    }
}
