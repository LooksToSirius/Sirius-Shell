import QtQuick
import "../theme"
import "../config"
Text {
    color: Design.ink
    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
    font.family: Config.fontFamily
    font.pixelSize: Design.textBody
}
