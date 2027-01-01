pragma Singleton
import Quickshell
import QtQuick
import "../theme"
import "morph.js" as Morph

// Coordenador unico da morfose entre superficies irmas.
//
// Tecnica herdada do Sirius Player: um so progresso p (0..1) dirige
// geometria, raio e limiares de nascimento do conteudo. A janela
// layer de destino nasce no tamanho final (sem resize de Wayland
// por quadro) e a superficie interna interpola do retangulo global
// exato da superficie de origem ate o destino. Interromper no meio
// com outra troca inverte a partir do retangulo atual, porque
// begin() captura currentRect() antes de trocar from/to.
//
// Minimalista: geometria salta e so o fade governa (reveal = 1).
// Desligada: duracao 0, troca instantanea. Nenhum processo, timer
// de polling ou servico novo: so estado e Behavior.
Singleton {
    id: root
    property string from: ""
    property string to: ""
    property string screenName: ""
    property var fromRect: null
    property var toRect: null
    property real p: 1
    property real animMs: 0
    readonly property bool active: from !== "" && to !== ""
        && Morph.validRect(fromRect) && Morph.validRect(toRect)
    readonly property real gp: Motion.continuous
        ? Morph.clamp01(p) : 1
    readonly property real gSurface: Motion.continuous
        ? Math.max(0, p) : 1

    Behavior on p { NumberAnimation {
        duration: root.animMs
        easing.type: Motion.easeReveal
        easing.overshoot: Motion.continuous ? Motion.overshoot : 0 } }

    function born(at, width) { return Morph.born(gp, at, width) }
    function reveal(at, width) {
        return Motion.continuous ? born(at, width) : 1
    }
    function currentRect() {
        if (!active) return toRect
        return Morph.rect(fromRect, toRect, gSurface)
    }
    // Retangulo global que a superficie `name` deve desenhar agora,
    // ou null quando ela nao e o destino da morfose.
    function rectFor(name) {
        if (!active || to !== name) return null
        return currentRect()
    }
    function begin(fromName, toName, fromR, toR, screen) {
        if (!Morph.canMorph(fromName, toName)
                || !Morph.validRect(fromR) || !Morph.validRect(toR)) {
            cancel()
            return false
        }
        // Troca no meio da anterior: parte do retangulo visivel.
        const start = active && to === fromName
            ? currentRect() : fromR
        from = fromName; to = toName
        screenName = screen || ""
        fromRect = start; toRect = toR
        animMs = 0; p = 0
        animMs = Motion.style === "minimalista"
            ? Motion.enter : Motion.slow
        p = 1
        return true
    }
    function cancel() {
        from = ""; to = ""; screenName = ""
        fromRect = null; toRect = null; p = 1
    }
    // Fim natural: limpa o par para a proxima abertura comum nao
    // herdar geometria velha. Chamado pelo Timer abaixo, sem polling.
    Timer {
        interval: Math.max(1, root.animMs + 40)
        running: root.active && root.p >= 1
        onTriggered: root.cancel()
    }
}
