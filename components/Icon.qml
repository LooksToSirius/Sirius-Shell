import QtQuick
import "../theme"
import "../config"
// Icone glifo monocromatico consistente (Nerd Font), sem emoji.
Text {
    property string glyph: ""
    text: glyph
    verticalAlignment: Text.AlignVCenter
    color: Design.ink
    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
    font.family: "JetBrainsMono Nerd Font"
    font.pixelSize: Design.iconSize
}
