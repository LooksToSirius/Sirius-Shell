import QtQuick
import "../theme"
import "../config"

// Uma tira do carrossel de wallpapers: imagem com crop central,
// vizinhas comprimidas e esmaecidas, selecionada larga e viva.
// So decodifica quando `near` (janela ao redor da selecao) —
// fora dela nem source a imagem tem.
Item {
    id: root
    property string path: ""
    property string thumb: ""
    property bool thumbReady: false
    property bool selected: false
    property bool current: false
    property bool near: false
    property real distance: 0
    property real reveal: 1
    property bool applying: false
    signal tapped()
    // Stagger a partir do centro: distancia maior entra depois
    // (e sai antes). Minimalista: revealScale/shift sao 1/0,
    // sobra so o fade; desligada: reveal instantaneo.
    readonly property real revealT: Math.max(0, Math.min(1,
        reveal * (1 + distance * 0.07) - distance * 0.07))

    readonly property string imgSource: {
        if (!near) return ""
        const p = thumbReady && thumb !== "" ? thumb : path
        if (p === "") return ""
        if (p.startsWith("https://")) return p
        return "file://" + encodeURI(p)
    }
    // Sem Behavior de geometria: x/largura/altura ja vem da
    // posicao continua do seletor, animada uma vez so.
    opacity: revealT * (distance < 0.5 ? 1
        : Math.max(0.35, 0.85 - distance * 0.09))
    scale: (Motion.revealScale + (1 - Motion.revealScale) * revealT)
        * (applying ? 1 + (Motion.hoverScale - 1) * 0.8 : 1)
    Behavior on scale { NumberAnimation {
        duration: Motion.fast; easing.type: Motion.easeSettle
        easing.overshoot: Motion.overshoot * 0.4 } }
    transform: Translate {
        y: (1 - root.revealT) * Motion.itemShift * 2 }
    Rectangle {
        anchors.fill: parent
        radius: Design.radiusMd
        color: Design.inset
        clip: true
        Image {
            anchors.fill: parent
            source: root.imgSource
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            // Decode limitado: thumbnail ja e 640x360; original so
            // entra reduzido a isso enquanto o cache nao existe.
            sourceSize.width: 640
            sourceSize.height: 360
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation {
                duration: Motion.normal; easing.type: Motion.easeOut } }
        }
        // Veu nas vizinhas: a selecionada e a unica em cor cheia.
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.38 * Math.min(1, root.distance))
            Behavior on color { ColorAnimation {
                duration: Motion.content; easing.type: Motion.easeOut } }
        }
        // Hairline neutra; selecionada ganha tinta cheia, sem cor.
        Rectangle {
            anchors.fill: parent
            radius: Design.radiusMd
            color: "transparent"
            border.width: 1
            border.color: root.applying ? Theme.primary
                : root.selected
                ? Qt.rgba(Design.ink.r, Design.ink.g, Design.ink.b, 0.55)
                : Design.hairline
            Behavior on border.color { ColorAnimation {
                duration: Motion.fast; easing.type: Motion.easeOut } }
        }
        // Ponto do wallpaper em uso, discreto no rodape da tira.
        Rectangle {
            visible: root.current
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Design.space10
            width: 7; height: 7; radius: Design.radiusPill
            color: Theme.primary
        }
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.tapped()
    }
    Accessible.role: Accessible.Button
    Accessible.name: root.path.split("/").pop()
}
