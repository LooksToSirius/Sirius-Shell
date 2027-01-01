import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import "../theme"
import "../config"
// Logo oficial da Sirius: S6d — S vazado em squircle com fundo.
// Fundo = Theme.primary, S = Theme.onPrimaryColor: a marca segue
// o tema/wallpaper, sem roxo fixo e sem virar letra de wordmark.
// Sem estrela; o launcher continua sendo a logo da distro.
RowLayout {
    id: root
    property real markSize: 28
    property string text: ""
    property real fontSize: Design.textHeadingSm
    property color ink: Design.ink
    // Cores da marca; padrao segue o tema. O avatar passa as
    // cores fixas da variante S6d escolhida.
    property color markColor: Theme.primary
    property color markOnColor: Theme.onPrimaryColor
    spacing: Design.space10
    Item {
        Layout.preferredWidth: root.markSize
        Layout.preferredHeight: root.markSize
        Layout.alignment: Qt.AlignVCenter
        // Fundo: squircle S6d colorizado com a primaria do tema.
        Image { id: bg; anchors.fill: parent
            source: "file://" + Quickshell.shellDir + "/assets/logo.svg"
            sourceSize.width: 256; sourceSize.height: 256
            fillMode: Image.PreserveAspectFit; visible: false }
        MultiEffect { anchors.fill: parent; source: bg
            colorization: 1.0; colorizationColor: root.markColor
            Behavior on colorizationColor { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } } }
        // S vazado preenchido com onPrimary, alinhado no mesmo
        // sistema de coordenadas 240x240 do S6d.
        Image { id: sMark; anchors.fill: parent
            source: "file://" + Quickshell.shellDir + "/assets/logo-s.svg"
            sourceSize.width: 256; sourceSize.height: 256
            fillMode: Image.PreserveAspectFit; visible: false }
        MultiEffect { anchors.fill: parent; source: sMark
            colorization: 1.0; colorizationColor: root.markOnColor
            Behavior on colorizationColor { ColorAnimation { duration: Motion.theme; easing.type: Motion.easeOut } } }
    }
    Label { visible: root.text !== ""; text: root.text
        font.pixelSize: root.fontSize; font.weight: Design.weightStrong
        color: root.ink; Layout.alignment: Qt.AlignVCenter }
}
