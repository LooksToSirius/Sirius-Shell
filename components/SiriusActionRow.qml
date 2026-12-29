import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
// Acao (nao e estado): linha com chevron, sem switch fingindo ligado/desligado.
Item {
    id: arow
    property string title: ""; property string sub: ""
    signal tapped()
    Layout.fillWidth: true
    implicitHeight: Math.max(52, arowLayout.implicitHeight)
    scale: arowMa.pressed ? Motion.rowPressScale : 1
    Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
    RowLayout { id: arowLayout; anchors.fill: parent; spacing: 12
        ColumnLayout { Layout.fillWidth: true; spacing: 1
            Label { text: arow.title; font.pixelSize: 13; font.weight: Font.Medium; Layout.fillWidth: true }
            Label { text: arow.sub; visible: text !== ""; font.pixelSize: 11
                color: Theme.textVariant; Layout.fillWidth: true; wrapMode: Text.WordWrap } }
        Rectangle { width: 34; height: 34; radius: 11; color: Design.veil(0.07)
            Layout.alignment: Qt.AlignVCenter
            Label { anchors.centerIn: parent; text: "\uf054"
                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11
                color: Theme.textVariant } } }
    MouseArea { id: arowMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
        onClicked: arow.tapped() }
}
