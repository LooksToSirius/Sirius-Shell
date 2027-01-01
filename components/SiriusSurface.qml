import QtQuick
import QtQuick.Effects
import "../theme"
import "../config"
// Superficie grande unica (Panel, Launcher, historico, power,
// Welcome, gerenciador): panelColor do usuario + blur do compositor,
// hairline neutro interno de 1px pra borda nao sumir no fundo escuro.
// Menu mais opaco e o gosto atual do Rafael (panelOpacity 1 nao e
// defeito); com superficie opaca quem descola o painel do fundo e a
// sombra neutra dos tokens Design.shadow*, estatica, sem glow e sem
// borda colorida. Layer cacheado: o blur da sombra nao redesenha por
// frame, so quando a superficie muda de tamanho ou conteudo.
Rectangle {
    id: root
    property bool shadow: true
    // Elevacao do arrasto de menu (0..1): sombra cresce e desce
    // um pouco, como se o menu descolasse da tela. Contido.
    property real shadowBoost: 0
    property real shadowFade: shadow && Design.shadowEnabled ? 1 : 0
    Behavior on shadowFade { NumberAnimation {
        duration: Motion.fast; easing.type: Motion.easeOut } }
    radius: Config.panelRadius
    color: Theme.panelColor
    border.width: Design.panelBorderWidth
    border.color: Design.panelBorderColor
    layer.enabled: (shadow && Design.shadowEnabled) || shadowFade > 0.01
    layer.effect: MultiEffect {
        shadowEnabled: true
        shadowOpacity: root.shadowFade * (0.72 + 0.28 * root.shadowBoost)
        shadowColor: Design.shadowColor
        shadowBlur: 1.0
        blurMax: Design.shadowBlur * (1 + 0.55 * root.shadowBoost)
        shadowVerticalOffset: Design.shadowOffsetY * (1 + 0.9 * root.shadowBoost)
        shadowHorizontalOffset: 0
    }
}
