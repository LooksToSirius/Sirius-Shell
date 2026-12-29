import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
Item {
    property int itemW: 44
    property int itemH: 44

        property string glyph: ""
        property string tip: ""
        property color glyphColor: Theme.textColor
        signal tapped()
        Layout.preferredWidth: itemW; Layout.preferredHeight: 34
        Layout.alignment: Qt.AlignHCenter
        Rectangle { anchors.fill: parent; anchors.margins: 2; radius: Design.radiusSm
            color: Qt.rgba(1,1,1, fusedMa.containsMouse ? 0.13 : 0)
            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } } }
        Text { anchors.centerIn: parent; text: glyph; color: glyphColor
            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: Design.iconLg }
        MouseArea { id: fusedMa; anchors.fill: parent; hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tapped() }
    }
