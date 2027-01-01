import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
import "../services"
// Linha de cor com swatches e hex (extraida de
// SettingsContent: componente inline novo nao registra
// nesta versao do Quickshell e quebra o reload).
RowLayout {
    id: crow
    property string title: ""; property string value: "#ffffff"
    property bool ready: false
    signal changed(string v)
    Layout.fillWidth: true; spacing: Design.space10
    Component.onCompleted: { hexInput.text = value; ready = true }
    // Hex acompanha swatch/valor externo (digitar quebrava o binding)
    onValueChanged: if (ready && !hexInput.activeFocus) hexInput.text = value
    Rectangle { width: 34; height: 34; radius: Design.radiusSm; color: crow.value
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } } }
    Label { text: crow.title; font.pixelSize: Design.textBody; Layout.fillWidth: true }
    Row { spacing: Design.space5
        Repeater { model: ["#ffb4a3","#7ee7e0","#fabd2f","#cba6f7","#7aa2f7","#88c0d0","#ebbcba","#a3be8c","#f7768e","#e6e0e9","#211a1e","#100d10"]
            Rectangle { required property string modelData
                width: 18; height: 18; radius: Design.radiusPill; color: modelData
                scale: swatchMa.pressed ? Motion.pressScale
                    : swatchMa.containsMouse ? Motion.hoverScale : 1
                Behavior on scale { NumberAnimation { duration: swatchMa.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeSettle } }
                MouseArea { id: swatchMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                    preventStealing: true
                    onClicked: crow.changed(modelData) } } } }
    Rectangle { width: 92; height: 32; radius: Design.radiusSm; color: Design.inset
        TextInput { id: hexInput; anchors.fill: parent; anchors.leftMargin: Design.space10
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.textColor
            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: Design.textSmall
            onActiveFocusChanged: if (activeFocus) selectAll()
            onEditingFinished: {
                if (/^#[0-9a-fA-F]{6}$/.test(text)) crow.changed(text.toLowerCase())
                else text = crow.value }
            onAccepted: focus = false } }
}


