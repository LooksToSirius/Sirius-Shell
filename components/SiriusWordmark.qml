import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import "../theme"
import "../config"
// Wordmark oficial: o S da logo e o S de Sirius. Sem estrela;
// o launcher continua sendo a logo da distro.
RowLayout {
    id: root
    property real markHeight: 22
    property color ink: Design.ink
    property string suffix: ""
    property real fontSize: Design.textHeadingSm
    spacing: 1
    Item {
        Layout.preferredWidth: root.markHeight * 130 / 190
        Layout.preferredHeight: root.markHeight
        Layout.alignment: Qt.AlignVCenter
        Image { id: mark; anchors.fill: parent
            source: "file://" + Quickshell.shellDir + "/assets/logo.svg"
            sourceSize.width: 128; sourceSize.height: 188
            fillMode: Image.PreserveAspectFit; visible: false }
        MultiEffect { anchors.fill: parent; source: mark
            colorization: 1.0; colorizationColor: Theme.primary
            Behavior on colorizationColor { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } } }
    }
    Label { text: "irius" + (root.suffix ? " " + root.suffix : "")
        font.pixelSize: root.fontSize; font.weight: Design.weightStrong
        color: root.ink; Layout.alignment: Qt.AlignVCenter }
}
