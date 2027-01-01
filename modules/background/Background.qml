import Quickshell
import Quickshell.Wayland
import QtQuick
import "../../services"
import "../../theme"
PanelWindow {
    id: root
    // Uma instancia por monitor (Variants no shell.qml); o servico
    // Wallpaper continua unico, so a superficie se repete.
    property var screenOverride: null
    screen: screenOverride
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "siriusnoblur:background"
    color: Theme.background
    property string shown: ""
    property string pending: ""
    // flip=true: imgB e a da frente. So a imagem que entra anima a
    // opacidade; a que sai fica opaca embaixo e some de uma vez no
    // fim, escondida atras da nova. O resultado visual e o mesmo do
    // crossfade simetrico (A*(1-t) + B*t), com metade dos blends de
    // tela cheia por frame -- e o blur dos paineis atras invalida
    // igual, mas a GPU Liverpool nao mistura duas imagens fullscreen.
    property bool flip: false
    property bool fading: false
    property real opacityA: 1
    property real opacityB: 0
    property bool snapA: false
    property bool snapB: false
    function snap(whichB, v) {
        if (whichB) { snapB = true; opacityB = v; snapB = false }
        else { snapA = true; opacityA = v; snapA = false }
    }
    function finishFade() {
        fadeTimer.stop()
        snap(flip, 1)        // frente opaca (interrompe sem salto)
        snap(!flip, 0)       // fundo some escondido atras dela
        fading = false
        // Wallpaper antigo nao fica decodificado atras do novo
        // (textura fullscreen + mipmaps): libera a imagem de tras.
        const back = flip ? imgA : imgB
        if (back.source !== "") back.source = ""
    }
    function startFade() {
        if (!pending) return
        shown = pending; pending = ""
        flip = !flip
        if (Motion.wallpaper <= 0) { finishFade(); return }
        fading = true
        if (flip) opacityB = 1; else opacityA = 1
        fadeTimer.restart()
    }
    function request(p) {
        if (!p || p === pending) return
        if (p === shown) { pending = ""; return } // voltou pro atual: cancela o pendente
        if (fading) finishFade()
        pending = p
        // Carrega na imagem de tras (opacidade 0) e so comeca o fade
        // com o decode pronto: sem fade pra imagem em branco e sem
        // pop quando o decode termina no meio da animacao.
        const img = flip ? imgA : imgB
        img.source = "file://" + p
        if (img.status === Image.Ready) startFade()
    }
    Timer { id: fadeTimer; interval: Math.max(1, Motion.wallpaper)
        onTriggered: root.finishFade() }
    // sourceSize na largura da tela: wallpaper 4K nao decodifica (nem
    // amostra por frame) em resolucao nativa numa TV 1080p. So a
    // largura, pra nao distorcer o PreserveAspectCrop.
    Image { id: imgA; anchors.fill: parent; fillMode: Image.PreserveAspectCrop
        visible: !animated.covering
        asynchronous: true; mipmap: true
        sourceSize.width: Math.max(1, root.width)
        z: root.flip ? 0 : 1; opacity: root.opacityA
        Behavior on opacity { enabled: !root.snapA
            NumberAnimation { duration: Motion.wallpaper; easing.type: Motion.easeInOut } }
        onStatusChanged: {
            if (!root.pending || !root.flip) return
            if (status === Image.Ready) root.startFade()
            else if (status === Image.Error) root.pending = ""
        } }
    Image { id: imgB; anchors.fill: parent; fillMode: Image.PreserveAspectCrop
        visible: !animated.covering
        asynchronous: true; mipmap: true
        sourceSize.width: Math.max(1, root.width)
        z: root.flip ? 1 : 0; opacity: root.opacityB
        Behavior on opacity { enabled: !root.snapB
            NumberAnimation { duration: Motion.wallpaper; easing.type: Motion.easeInOut } }
        onStatusChanged: {
            if (!root.pending || root.flip) return
            if (status === Image.Ready) root.startFade()
            else if (status === Image.Error) root.pending = ""
        } }
    // Camada animada por shader acima do estatico: o .jpg do
    // mesmo shader segue embaixo (matugen, fallback se o shader
    // nao carregar, quadro parado com a animacao desligada).
    AnimatedWallpaper {
        id: animated
        anchors.fill: parent
        z: 2
        screen: root.screen
    }
    Connections {
        target: Wallpaper
        function onCurrentChanged() { root.request(Wallpaper.current) }
    }
    Component.onCompleted: if (Wallpaper.current) request(Wallpaper.current)
}
