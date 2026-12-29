import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
// Vazio desenhado unico: icone faint, titulo bodyLg DemiBold,
// subtitulo small muted, altura minima 180.
ColumnLayout {
    id: root
    property string glyph: ""
    property string text: ""
    property string subtitle: ""
    property int minH: 180
    Layout.fillWidth: true
    Layout.minimumHeight: minH
    spacing: Design.space9
    Item { Layout.fillHeight: true }
    SiriusIconBadge {
        glyph: root.glyph
        size: 56
        Layout.alignment: Qt.AlignHCenter
    }
    Label {
        text: root.text
        font.pixelSize: Design.textBodyLg
        font.weight: Design.weightStrong
        color: Design.ink
        Layout.alignment: Qt.AlignHCenter
    }
    Label {
        text: root.subtitle
        visible: text !== ""
        font.pixelSize: Design.textSmall
        color: Design.muted
        Layout.alignment: Qt.AlignHCenter
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        lineHeight: Design.lineHeightBody
        Layout.fillWidth: true
        Layout.leftMargin: Design.space32
        Layout.rightMargin: Design.space32
    }
    Item { Layout.fillHeight: true }
}
