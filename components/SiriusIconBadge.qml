import QtQuick
import "../theme"
import "../config"
// Badge de icone: 38, raio proporcional (size * 0.34), ativo = primary.
Rectangle {
    id: root
    property string glyph: ""
    property bool active: false
    property int size: Design.badgeSize
    implicitWidth: size; implicitHeight: size
    radius: size * 0.34
    color: active ? Theme.primary : Design.surface2
    border.width: active ? 0 : 1
    border.color: Design.hairline
    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
    Icon {
        anchors.centerIn: parent
        glyph: root.glyph
        font.pixelSize: Design.textTitle
        color: root.active ? Theme.onPrimaryColor : Design.ink
    }
}
