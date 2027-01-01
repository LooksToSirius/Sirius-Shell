pragma Singleton
import Quickshell
import QtQuick
import "../config"
// Motion da Sirius com estilos selecionaveis nas configuracoes
// (settings.json: animationStyle). So opacity/transform/scale: 60fps.
Singleton {
    id: root
    readonly property string style: Config.animationStyle || "suave"
    readonly property var styles: [
        { id: "suave", name: I18n.tr("Suave"), desc: I18n.tr("Overshoot sutil, padrão") },
        { id: "rapida", name: I18n.tr("Rápida"), desc: I18n.tr("Curta e seca, resposta imediata") },
        { id: "elastica", name: I18n.tr("Elástica"), desc: I18n.tr("Overshoot forte, efeito spring") },
        { id: "minimalista", name: I18n.tr("Minimalista"), desc: I18n.tr("Só fade, sem escala nem deslocamento") },
        { id: "desligada", name: I18n.tr("Desligada"), desc: I18n.tr("Sem animação, tudo instantâneo") }
    ]
    // Entrada e saida sao assimetricas de proposito: entrar assenta com
    // uma curva longa; sair e mais curto e sem overshoot (sem "pulo").
    // Hover/press sao microinteracoes separadas das superficies.
    readonly property var table: ({
        "suave":      { pulse:600, magVelocity:7, typingStep:160, typingHalf:340, flash:280, tabFadeFrom:0.6, instant:100, fast:150, normal:280, slow:420, enter:280, exit:190, hover:110, press:80, content:220, theme:650, wallpaper:900, stagger:18, overshoot:0.72, revealScale:0.965, revealShift:-12, exitScale:0.985, exitShift:-6, hoverScale:1.025, pressScale:0.96, tabShift:14, toastShift:28, itemShift:8 },
        "rapida":     { pulse:320, magVelocity:11, typingStep:90, typingHalf:190, flash:140, tabFadeFrom:0.75, instant:55, fast:85, normal:140, slow:220, enter:140, exit:100, hover:70, press:50, content:120, theme:300, wallpaper:450, stagger:0, overshoot:0, revealScale:0.985, revealShift:-5, exitScale:0.995, exitShift:-2, hoverScale:1.015, pressScale:0.975, tabShift:6, toastShift:14, itemShift:4 },
        "elastica":   { pulse:880, magVelocity:5.1, typingStep:200, typingHalf:420, flash:460, tabFadeFrom:0.5, instant:120, fast:210, normal:460, slow:620, enter:460, exit:260, hover:150, press:100, content:340, theme:800, wallpaper:1100, stagger:28, overshoot:1.65, revealScale:0.90, revealShift:-22, exitScale:0.96, exitShift:-10, hoverScale:1.055, pressScale:0.92, tabShift:24, toastShift:40, itemShift:12 },
        "minimalista":{ pulse:0, magVelocity:10000, typingStep:0, typingHalf:0, flash:175, tabFadeFrom:0.35, instant:85, fast:115, normal:175, slow:235, enter:175, exit:130, hover:90, press:70, content:150, theme:400, wallpaper:600, stagger:0, overshoot:0, revealScale:1, revealShift:0, exitScale:1, exitShift:0, hoverScale:1, pressScale:1, tabShift:0, toastShift:0, itemShift:0 },
        "desligada":  { pulse:0, magVelocity:10000, typingStep:0, typingHalf:0, flash:180, tabFadeFrom:1, instant:0, fast:0, normal:0, slow:0, enter:0, exit:0, hover:0, press:0, content:0, theme:0, wallpaper:0, stagger:0, overshoot:0, revealScale:1, revealShift:0, exitScale:1, exitShift:0, hoverScale:1, pressScale:1, tabShift:0, toastShift:0, itemShift:0 }
    })
    readonly property var t: table[style] || table["suave"]
    // Velocidade em % (Configuracoes > Tokens visuais): 100 =
    // duracao da tabela, 200 = metade do tempo. Abrir/fechar tem
    // multiplicador proprio por cima do global. Duracao 0
    // (desligada) continua 0 em qualquer velocidade.
    readonly property real speedFactor:
        Math.max(0.25, Math.min(4, (Config.animSpeed || 100) / 100))
    readonly property real enterFactor: speedFactor
        * Math.max(0.25, Math.min(4, (Config.animEnterSpeed || 100) / 100))
    readonly property real exitFactor: speedFactor
        * Math.max(0.25, Math.min(4, (Config.animExitSpeed || 100) / 100))
    function dur(v, f) { return v <= 0 ? 0 : Math.max(1, Math.round(v / (f || speedFactor))) }
    readonly property int instant: dur(t.instant)
    readonly property int fast: dur(t.fast)
    readonly property int normal: dur(t.normal)
    readonly property int slow: dur(t.slow)
    readonly property int enter: dur(t.enter, enterFactor)
    readonly property int exit: dur(t.exit, exitFactor)
    readonly property int hover: dur(t.hover)
    readonly property int press: dur(t.press)
    readonly property int content: dur(t.content)
    readonly property int theme: dur(t.theme)
    readonly property int wallpaper: dur(t.wallpaper)
    readonly property int stagger: dur(t.stagger)
    readonly property int easeOut: Easing.OutQuint
    readonly property int easeReveal: (style === "elastica" || style === "suave") ? Easing.OutBack : Easing.OutQuint
    readonly property int easeSettle: style === "elastica" ? Easing.OutBack : Easing.OutQuint
    readonly property int easeInOut: Easing.InOutCubic
    readonly property int easeExit: Easing.InCubic
    readonly property real overshoot: t.overshoot
    readonly property real revealScale: t.revealScale
    readonly property int revealShift: t.revealShift
    readonly property real exitScale: t.exitScale
    readonly property int exitShift: t.exitShift
    readonly property real hoverScale: t.hoverScale
    readonly property real pressScale: t.pressScale
    readonly property int tabShift: t.tabShift
    readonly property int toastShift: t.toastShift
    readonly property int itemShift: t.itemShift
    // Tokens dedicados (frente de animacoes): pulso de gravacao,
    // velocidade da magnificacao, flash de captura
    // (desligada mantem hold: flash e feedback ligado pelo usuario,
    // nao animacao decorativa) e origem do fade de troca de aba.
    readonly property int pulse: dur(t.pulse)
    readonly property real magVelocity: t.magVelocity * speedFactor
    readonly property int typingStep: dur(t.typingStep)
    readonly property int typingHalf: dur(t.typingHalf)
    readonly property int flash: dur(t.flash)
    readonly property real tabFadeFrom: t.tabFadeFrom
    // Escalas derivadas pra linhas/cards: respeitam minimalista/desligada
    // sem exagerar numa superficie grande.
    readonly property real rowPressScale: 1 + (pressScale - 1) * 0.35
    readonly property real cardHoverScale: 1 + (hoverScale - 1) * 0.55
    readonly property real cardPressScale: 1 + (pressScale - 1) * 0.65
    readonly property bool continuous: style !== "minimalista" && style !== "desligada"
    // Continuidade espacial: superficie nasce deslocada em direcao ao
    // centro do widget que abriu (12% da distancia, teto 48px) e
    // assenta no lugar. Minimalista/desligada: deslocamento 0.
    // triggerX < 0 (teclado/IPC) mantem o centro-topo de sempre.
    function triggerShift(triggerX, centerX) {
        if (!continuous || triggerX < 0) return 0
        return Math.max(-48, Math.min(48, (triggerX - centerX) * 0.12))
    }
}
