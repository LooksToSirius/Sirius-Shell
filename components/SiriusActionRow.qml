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
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: title
    Accessible.description: sub
    FocusRing { active: arow.activeFocus }
    Keys.onReturnPressed: tapped()
    Keys.onSpacePressed: tapped()
    RowLayout { id: arowLayout; anchors.fill: parent; spacing: Design.rowGap
        ColumnLayout { Layout.fillWidth: true; spacing: Design.space1
            Label { text: arow.title; font.pixelSize: Design.textBody
                font.weight: Design.weightLabel; Layout.fillWidth: true }
            Label { text: arow.sub; visible: text !== ""
                font.pixelSize: Design.textCaption
                color: Design.muted; Layout.fillWidth: true; wrapMode: Text.WordWrap } }
        Rectangle { width: 34; height: 34; radius: Design.radiusMd; color: Design.surface2
            Layout.alignment: Qt.AlignVCenter
            Label { anchors.centerIn: parent; text: "\uf054"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: Design.textCaption
                color: Design.muted } } }
    MouseArea { id: arowMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
        onClicked: arow.tapped() }
}
