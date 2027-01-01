import QtQuick
import "../theme"
import "../config"
// Chip unico: 36 de altura, pill, pad horizontal 14.
// Selecionado = primary cheio; repouso surface, hover/press veu.
Rectangle {
    id: root
    property string text: ""
    property bool selected: false
    property bool enabledChip: true
    signal tapped()
    signal hovered(bool on)
    width: chipLabel.implicitWidth + Design.space14 * 2
    height: Design.chipH
    radius: Design.radiusPill
    opacity: enabledChip ? 1 : Design.disabledOpacity
    color: selected ? Theme.primary
        : ma.pressed && enabledChip ? Design.pressBg
        : hover.hovered && enabledChip ? Design.surface3 : Design.veilFaint
    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
    scale: ma.pressed && enabledChip ? Motion.pressScale
        : hover.hovered && enabledChip ? Motion.hoverScale : 1
    Behavior on scale { NumberAnimation { duration: ma.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeSettle } }
    activeFocusOnTab: true
    border.width: activeFocus ? 2 : 1
    border.color: activeFocus ? Design.focusRing : Design.hairline
    Accessible.role: Accessible.RadioButton
    Accessible.name: text
    Accessible.checkable: true
    Accessible.checked: selected
    HoverHandler { id: hover
        onHoveredChanged: root.hovered(hovered) }
    Label {
        id: chipLabel
        anchors.centerIn: parent
        text: root.text
        font.pixelSize: Design.textSmall
        font.weight: root.selected ? Design.weightStrong : Design.weightBody
        color: root.selected ? Theme.onPrimaryColor : Design.ink
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        onClicked: if (root.enabledChip) root.tapped()
    }
    Keys.onReturnPressed: if (enabledChip) tapped()
    Keys.onSpacePressed: if (enabledChip) tapped()
}
