import QtQuick
import QtQuick.Window
import "../theme"
import "../config"
// Capsula unica da Sirius: responsabilidade da barra (licao Noctalia),
// altura uniforme derivada da thickness 46 -> 34px, sem borda, #030308.
Rectangle {
    id: root
    default property alias content: inner.data
    property int thickness: Config.barThickness
    property int hPad: Design.space12
    property string tooltip: ""
    property bool hoverScaleEnabled: true
    signal clicked(var mouse)
    signal wheel(var wheel)
    // Estilo da barra: capsulas tem fundo proprio; nos outros estilos o
    // item e um segmento plano sobre a faixa/ilhas (so hover/press veu).
    property bool island: false // ilha central (analisador) tem fundo proprio
    property bool grouped: false // segmento dentro de uma ilha da barra direita
    // Fundo forcado (ex.: transparente atras do analisador, cuja
    // janela propria ja desenha o fundo configurado). null = padrao.
    property var bgOverride: null
    readonly property bool flat: grouped || (Config.barStyle !== "capsulas" && !island)
    radius: Math.min(Config.barOpt("radius"), height / 2)
    Behavior on radius { NumberAnimation { duration: Motion.content; easing.type: Motion.easeSettle } }
    color: bgOverride !== null ? bgOverride : flat ? "transparent" : island ? Qt.rgba(Theme.capsuleColor.r, Theme.capsuleColor.g, Theme.capsuleColor.b, Config.barOpt("opacity")) : Theme.capsuleColor
    Behavior on color { ColorAnimation { duration: Motion.content; easing.type: Motion.easeOut } }
    Rectangle {
        anchors.fill: parent; radius: parent.radius
        color: Theme.light ? "#000000" : "#ffffff"
        opacity: ma.pressed ? 0.11 : ma.containsMouse ? 0.07 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
    }
    scale: ma.pressed ? Motion.pressScale : hover.hovered && hoverScaleEnabled ? Motion.hoverScale : 1
    Behavior on scale { NumberAnimation { duration: ma.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeReveal; easing.overshoot: Motion.overshoot } }
    height: Config.barCapsuleHeight()
    // Guarda anti-NaN: um implicitWidth invalido de qualquer conteudo
    // (icone de tray, label) envenenaria a largura da ilha e da fileira
    // inteira da direita (x = largura - NaN), sumindo com tudo sem erro.
    width: (isFinite(inner.implicitWidth) ? inner.implicitWidth : 0) + hPad * 2
    Row { id: inner; spacing: Design.space8
        x: (parent.width - width) / 2; y: (parent.height - height) / 2 }
    HoverHandler { id: hover }
    SiriusTooltip {
        // Nunca cortado pela borda: centro desejado, preso dentro
        // da janela da barra (logo na esquerda, sessao na direita).
        x: {
            const gx = root.mapToItem(null, 0, 0).x
            const winW = root.Window.window ? root.Window.window.width : gx + root.width
            const centered = (root.width - width) / 2
            return Math.max(-gx + Design.space8,
                Math.min(centered, winW - gx - width - Design.space8))
        }
        anchors.top: Config.barPosition !== "bottom" ? parent.bottom : undefined
        anchors.bottom: Config.barPosition === "bottom" ? parent.top : undefined
        anchors.topMargin: Design.space8
        anchors.bottomMargin: Design.space8
        text: root.tooltip
        active: hover.hovered && !ma.pressed
        below: Config.barPosition !== "bottom"
    }
    MouseArea {
        id: ma; z: -1 // abaixo do conteudo: pills/tray recebem o clique
        anchors.fill: parent; hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: mouse => root.clicked(mouse)
        onWheel: wheel => root.wheel(wheel)
    }
}
