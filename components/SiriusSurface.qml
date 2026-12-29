import QtQuick
import "../theme"
import "../config"
// Superficie grande unica (Panel, Launcher, Moon, historico, power,
// Welcome, gerenciador): panelColor translucido do usuario + blur do
// compositor, hairline neutro interno de 1px pra borda nao sumir no
// fundo escuro. NAO opacifica: transparencia alta e gosto do Rafael,
// legibilidade vem de hierarquia. Sombra neutra fica pra depois da
// medicao de fps na maquina dele (tokens em Design.shadow*); sem
// glow, sem borda colorida.
Rectangle {
    radius: Config.panelRadius
    color: Theme.panelColor
    border.width: 1
    border.color: Design.hairline
}
