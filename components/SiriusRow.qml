import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
// Linha de lista densa unica: icone, titulo, subtitulo, trailing.
// 48 sem subtitulo / 56 com, radiusMd, margens 10/14, gap 12.
// Estados: hover surface2, press surface3 + rowPressScale,
// selecionado activeBg com icone primary; foco de teclado com
// filete neutro interno. Nunca borda colorida, nunca glow.
Rectangle {
    id: root
    property string glyph: ""
    property string text: ""
    property string subtitle: ""
    property string trailing: ""
    property string trailingGlyph: ""
    property bool active: false
    property bool chevron: false
    property bool check: false
    property int signal: -1
    property bool badgeActive: false
    property bool enabledRow: true
    signal tapped()
    Layout.fillWidth: true
    height: subtitle !== "" ? Design.rowHSub : Design.rowH
    radius: Design.radiusMd
    opacity: enabledRow ? 1 : Design.disabledOpacity
    color: active ? Design.activeBg
        : ma.pressed && enabledRow ? Design.pressBg
        : hover.hovered && enabledRow ? Design.hoverBg : "transparent"
    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
    scale: ma.pressed && enabledRow ? Motion.rowPressScale : 1
    Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
    activeFocusOnTab: true
    border.width: activeFocus ? 2 : 0
    border.color: Design.focusRing
    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.description: subtitle
    HoverHandler { id: hover }
    Rectangle {
        anchors.left: parent.left; anchors.leftMargin: Design.space4
        anchors.verticalCenter: parent.verticalCenter
        width: 3; height: parent.height * 0.44; radius: 1.5
        color: Theme.primary
        opacity: root.active ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
    }
    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Design.space10
        anchors.rightMargin: Design.space14
        spacing: Design.rowGap
        SiriusIconBadge {
            glyph: root.glyph
            visible: root.glyph !== ""
            active: root.badgeActive || root.active
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Design.space1
            Label {
                text: root.text
                font.pixelSize: Design.textBody
                font.weight: Design.weightLabel
                color: Design.ink
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            Label {
                text: root.subtitle
                visible: text !== ""
                font.pixelSize: Design.textCaption
                color: Design.muted
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
        Label {
            text: root.trailing
            visible: text !== ""
            font.pixelSize: Design.textSmall
            color: Design.muted
            tabular: true
        }
        Row {
            visible: root.signal >= 0
            spacing: 2.5
            Layout.alignment: Qt.AlignVCenter
            Repeater {
                model: 4
                Rectangle {
                    required property int index
                    width: 3.5; radius: 1.75
                    height: 4 + index * 3
                    y: 13 - height
                    color: root.signal > index * 25 ? Theme.primary : Design.veilStrong
                    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                }
            }
        }
        Icon {
            glyph: "\uf00c"; visible: root.check
            color: Theme.primary; font.pixelSize: Design.textBody
        }
        Icon {
            glyph: root.trailingGlyph; visible: root.trailingGlyph !== ""
            color: Design.faint; font.pixelSize: Design.iconSm
        }
        Icon {
            glyph: "\uf054"; visible: root.chevron
            color: Design.faint; font.pixelSize: Design.textCaption
        }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: if (root.enabledRow) root.tapped()
    }
    Keys.onReturnPressed: if (enabledRow) tapped()
    Keys.onSpacePressed: if (enabledRow) tapped()
}
