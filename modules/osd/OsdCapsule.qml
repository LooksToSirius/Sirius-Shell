import QtQuick
import "../../theme"
import "../../config"
import "../../components"

// Capsula visual do OSD, compartilhada pela janela de baixo
// (volume/brilho) e pela de cima (Caps/Num Lock).
Rectangle {
    id: capsule
    property string kind: "volume"
    property real value: 0
    property bool muted: false
    property bool shown: false
    property bool enteredOnce: false
    property string trackText: ""

    radius: Design.radiusPill
    color: Theme.panelColor
    border.width: 1; border.color: Design.hairline
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation {
        duration: capsule.shown ? Motion.content : Motion.exit
        easing.type: capsule.shown ? Motion.easeOut : Motion.easeExit } }
    scale: shown ? 1 : (enteredOnce ? Motion.exitScale : Motion.revealScale)
    transform: Translate {
        y: capsule.shown ? 0
            : (capsule.enteredOnce ? -Motion.exitShift : -Motion.revealShift)
        Behavior on y { NumberAnimation {
            duration: capsule.shown ? Motion.content : Motion.exit
            easing.type: capsule.shown ? Motion.easeReveal : Motion.easeExit
            easing.overshoot: capsule.shown ? Motion.overshoot : 0 } } }
    Behavior on scale { NumberAnimation {
        duration: capsule.shown ? Motion.content : Motion.exit
        easing.type: capsule.shown ? Motion.easeReveal : Motion.easeExit
        easing.overshoot: capsule.shown ? Motion.overshoot : 0 } }
    Row {
        anchors.centerIn: parent; spacing: Design.space16
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 44; height: 44; radius: Design.radiusPill
            color: capsule.muted
                ? Qt.rgba(Design.danger.r, Design.danger.g, Design.danger.b, 0.16)
                : Design.surface2
            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
            Label {
                anchors.centerIn: parent
                text: capsule.kind === "track" ? "\uf001"
                    : capsule.kind === "caps" ? "A"
                    : capsule.kind === "num" ? "123"
                    : capsule.kind === "brightness" ? "\uf0eb"
                    : capsule.muted ? "\uf026" : capsule.value < 0.34 ? "\uf027" : "\uf028"
                font.family: (capsule.kind === "caps" || capsule.kind === "num") ? Config.fontFamily : "JetBrainsMono Nerd Font"
                font.pixelSize: capsule.kind === "num" ? Design.textBody : Design.iconXl
                font.weight: Design.weightStrong
                color: capsule.muted ? Design.danger : Design.ink
            }
        }
        SiriusSegmentMeter {
            anchors.verticalCenter: parent.verticalCenter
            visible: capsule.kind !== "caps" && capsule.kind !== "num" && capsule.kind !== "track"
            value: capsule.value; muted: capsule.muted
        }
        Label {
            anchors.verticalCenter: parent.verticalCenter
            // Largura fixa por tipo: implicitWidth aqui era referencia
            // circular (width dependia do implicitWidth do proprio
            // Label) e gerava binding loop no log.
            width: capsule.kind === "track" ? 300
                : (capsule.kind === "caps" || capsule.kind === "num") ? 260 : 58
            elide: Text.ElideRight
            text: capsule.kind === "track" ? capsule.trackText
                : capsule.kind === "caps"
                    ? I18n.tr(capsule.value > 0 ? "Caps Lock ativado" : "Caps Lock desativado")
                : capsule.kind === "num"
                    ? I18n.tr(capsule.value > 0 ? "Num Lock ativado" : "Num Lock desativado")
                : capsule.muted ? I18n.tr("mudo") : Math.round(capsule.value * 100) + "%"
            font.family: Config.fontFamily
            font.pixelSize: Design.textHeading
            font.weight: Design.weightStrong; color: Design.ink
            tabular: true; horizontalAlignment: capsule.kind !== "volume" && capsule.kind !== "brightness" ? Text.AlignLeft : Text.AlignRight
        }
    }
}
