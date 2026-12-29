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
        width: 38; height: itemH
        Rectangle { anchors.fill: parent; anchors.margins: 2; radius: Design.radiusXs
            color: Qt.rgba(1,1,1, btnMa.containsMouse ? 0.13 : 0)
            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } } }
        Text { anchors.centerIn: parent; text: glyph; color: glyphColor
            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: Design.iconLg
            scale: btnMa.pressed ? Motion.pressScale
                : btnMa.containsMouse ? Motion.hoverScale : 1
            Behavior on scale { NumberAnimation {
                duration: btnMa.pressed ? Motion.press : Motion.hover
                easing.type: Motion.easeSettle } } }
        Rectangle { id: btnTipBox; readonly property bool shown: btnMa.containsMouse && tip !== ""
            visible: opacity > 0.01; opacity: shown ? 1 : 0
            scale: shown ? 1 : Motion.exitScale
            anchors.bottomMargin: 10
            transform: Translate { y: btnTipBox.shown ? 0 : Motion.itemShift
                Behavior on y { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } } }
            Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
            Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.top
            width: btnTip.implicitWidth + 16; height: 24; radius: Design.radiusXs
            color: Qt.rgba(0,0,0,0.85)
            Text { id: btnTip; anchors.centerIn: parent; text: tip
                color: Theme.textColor; font.family: Config.fontFamily
                font.pixelSize: Design.textCaption } }
        MouseArea { id: btnMa; anchors.fill: parent; hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tapped() }
    }
