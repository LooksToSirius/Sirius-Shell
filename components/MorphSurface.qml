import QtQuick
import "../theme"
import "../config"
import "../services" as Services

// SiriusSurface que sabe morfoseiar: quando SurfaceMorph aponta
// para esta superficie, x/y/largura/altura/raio interpolam do
// retangulo global da superficie anterior ate o destino, com o
// mesmo progresso unico do Sirius Player. Fora da morfose, o
// comportamento e o de sempre: entrada com overshoot em direcao
// ao gatilho, saida curta sem pulo.
//
// Contrato: quem usa informa surfaceName, open, enteredOnce,
// triggerX e a origem global da janela (originX/originY) mais o
// tamanho final (targetWidth/targetHeight). Conteudo le `reveal`
// para nascer por limiar em vez de aparecer inteiro no quadro 1.
SiriusSurface {
    id: root
    property string surfaceName: ""
    property bool open: false
    property bool enteredOnce: false
    property real triggerX: -1
    property real originX: 0
    property real originY: 0
    property real targetWidth: parent ? parent.width : 0
    property real targetHeight: parent ? parent.height : 0
    property real centerX: originX + targetWidth / 2
    property int transformOriginX: Item.Top
    // Arrasto de menu (MenuMover): elevacao, escala minima e
    // inclinacao leve pela velocidade. Sem deformacao.
    property real dragLift: 0
    property real dragTilt: 0
    // Arrasto em superficie fixa: conteudo deslocado dentro da
    // janela tela-cheia, janela parada (ver MenuMover).
    property bool dragActive: false
    property real dragOffsetX: 0
    property real dragOffsetY: 0
    shadowBoost: dragLift

    readonly property var morphRect:
        Services.SurfaceMorph.rectFor(surfaceName)
    readonly property bool morphing: morphRect !== null && open
    // Conteudo nasce por limiar durante a morfose; abertura comum
    // mantem reveal 1 e quem anima e a superficie inteira.
    readonly property real reveal: morphing
        ? Services.SurfaceMorph.reveal(0.16, 0.42) : 1
    readonly property real revealLate: morphing
        ? Services.SurfaceMorph.reveal(0.38, 0.34) : 1

    clip: true
    // Sombra fora durante a morfose: redimensionar com blur de
    // sombra recalculava a camada a cada frame e a morfose caia
    // pra ~30fps no estilo elastica (medido 2027-01-01). Ela
    // volta com fade ao assentar (SiriusSurface.shadowFade).
    shadow: !morphing
    x: morphing ? morphRect.x - originX : dragOffsetX
    y: morphing ? morphRect.y - originY : dragOffsetY
    width: morphing ? morphRect.width : targetWidth
    height: morphing ? morphRect.height : targetHeight
    radius: morphing ? morphRect.radius : Config.panelRadius
    opacity: open ? 1 : 0
    // Na morfose a geometria ja e o movimento; escala extra
    // deformaria o retangulo capturado da superficie anterior.
    // Sem escala de arrasto: ela explodia com o Behavior
    // reiniciando a cada evento em gesto rapido. Elevacao e so
    // sombra (shadowBoost), inclinacao e contida no MenuMover.
    scale: morphing || open ? 1
        : (enteredOnce ? Motion.exitScale : Motion.revealScale)
    rotation: dragTilt
    transformOrigin: transformOriginX
    transform: Translate {
        x: root.morphing || root.open ? 0
            : Motion.triggerShift(root.triggerX, root.centerX)
        y: root.morphing || root.open ? 0
            : (root.enteredOnce ? Motion.exitShift : Motion.revealShift)
        Behavior on x { NumberAnimation {
            duration: root.open ? Motion.enter : Motion.exit
            easing.type: root.open ? Motion.easeReveal : Motion.easeExit
            easing.overshoot: root.open ? Motion.overshoot : 0 } }
        Behavior on y { NumberAnimation {
            duration: root.open ? Motion.enter : Motion.exit
            easing.type: root.open ? Motion.easeReveal : Motion.easeExit
            easing.overshoot: root.open ? Motion.overshoot : 0 } }
    }
    Behavior on opacity { NumberAnimation {
        duration: root.open ? Motion.enter : Motion.exit
        easing.type: root.open ? Motion.easeOut : Motion.easeExit } }
    // Inclinacao sempre suavizada: sem Behavior ela virava de
    // lado a lado em gesto rapido e parecia escala explodindo.
    Behavior on rotation { NumberAnimation {
        duration: 90; easing.type: Motion.easeOut } }
    Behavior on scale { NumberAnimation {
        duration: root.open ? Motion.enter : Motion.exit
        easing.type: root.open ? Motion.easeReveal : Motion.easeExit
        easing.overshoot: root.open ? Motion.overshoot : 0 } }
}
