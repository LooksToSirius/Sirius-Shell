pragma Singleton
import QtQuick
import "../config"

// Sistema visual da Sirius — fonte unica de tokens de design.
// Referencia: design das configuracoes completas (o mais bonito, segundo
// o Rafael). Superficies translucidas com blur, sem bordas coloridas,
// hierarquia Lexend, densidade consistente em toda a shell.
//
// Regra da casa: nenhum numero visual solto fora daqui. Fonte, raio,
// espacamento e veu saem destes tokens; assim Config.fontScale alcanca
// a interface inteira e um ajuste fino e uma linha, nao uma cacada.
QtObject {
    // ---- espacamento: nome = valor (grade real da shell) ----
    // A grade declarada antiga (4/8/12/16/20/24) nao era a usada:
    // 14, 10 e 6 somavam dezenas de ocorrencias. Estes sao os valores
    // que a UI ja tinha, agora nomeados; migrar nao muda pixel.
    readonly property int space1: 1
    readonly property int space2: 2
    readonly property int space3: 3
    readonly property int space4: 4
    readonly property int space5: 5
    readonly property int space6: 6
    readonly property int space7: 7
    readonly property int space8: 8
    readonly property int space9: 9
    readonly property int space10: 10
    readonly property int space12: 12
    readonly property int space14: 14
    readonly property int space16: 16
    readonly property int space18: 18
    readonly property int space20: 20
    readonly property int space24: 24
    readonly property int space32: 32
    readonly property int space48: 48
    // Aliases semanticos (preferir estes em codigo novo)
    readonly property int panelPad: 22      // respiro interno de painel
    readonly property int cardPad: 16       // respiro interno de card
    readonly property int listPad: 6        // respiro de card de lista
    readonly property int rowGap: 12        // gap icone -> texto em linha
    readonly property int sectionGap: 18    // gap entre blocos de secao
    readonly property int surfaceGap: 10    // respiro abaixo da barra
    readonly property int surfaceSide: 12   // margem lateral de superficie
    readonly property int rowH: 48          // linha densa padrao
    readonly property int rowHSub: 56       // linha densa com subtitulo
    readonly property int rowHSm: 40
    readonly property int controlH: 46      // campo/botao grande
    readonly property int chipH: 36         // chip de escolha
    readonly property int badgeSize: 38     // IconBadge padrao
    // Topo de superficie ancorada na barra: margem + espessura + respiro.
    // Com os padroes (8 + 46 + 10) da 64, o valor que Panel/Launcher/
    // historico ja usavam; toast (72) foram alinhados.
    readonly property int surfaceTop: Config.barMargin + Config.barThickness + surfaceGap
    // Larguras de superficie numa escala so
    readonly property int widthPower: 660
    readonly property int widthToast: 400
    readonly property int widthHistory: 480
    readonly property int widthLauncher: 680
    readonly property int widthPanel: 1060
    readonly property int widthPanelHome: 1320
    readonly property int widthWelcome: 940

    // ---- raios (escala unica) ----
    // Aninhamento: painel 24 -> card 18 -> linha 14 -> badge/botao 10
    // -> chip pill. Raio <= 6 e geometria de medidor/trilho e fica
    // literal no componente (proporcional a altura dele).
    readonly property int radiusXs: 8
    readonly property int radiusSm: 10
    readonly property int radiusMd: 14
    readonly property int radiusLg: 18
    readonly property int radiusXl: 24
    readonly property int radiusPill: 999

    // ---- tipografia Lexend por papel (escala x fontScale) ----
    readonly property int textMicro: Math.round(10 * Config.fontScale)
    readonly property int textCaption: Math.round(11 * Config.fontScale)
    readonly property int textSmall: Math.round(12 * Config.fontScale)
    readonly property int textBody: Math.round(13 * Config.fontScale)
    readonly property int textBodyLg: Math.round(14 * Config.fontScale)
    readonly property int textTitle: Math.round(15 * Config.fontScale)
    readonly property int textTitleLg: Math.round(16 * Config.fontScale)
    readonly property int textHeadingSm: Math.round(18 * Config.fontScale)
    readonly property int textHeading: Math.round(20 * Config.fontScale)
    readonly property int textHeadingLg: Math.round(26 * Config.fontScale)
    readonly property int textStat: Math.round(24 * Config.fontScale)
    readonly property int textDisplay: Math.round(28 * Config.fontScale)
    readonly property int textDisplayMd: Math.round(38 * Config.fontScale)
    readonly property int textDisplayLg: Math.round(42 * Config.fontScale)
    // Excecoes nomeadas e unicas (display, nao papel de UI)
    readonly property int textLockClock: Math.round(96 * Config.fontScale)
    readonly property int textEyebrow: textCaption
    readonly property real letterSpacingEyebrow: 1.1
    readonly property real lineHeightBody: 1.35
    readonly property real lineHeightTitle: 1.2
    // Pesos por papel; Bold so em badge de urgencia/gravacao.
    readonly property int weightBody: Font.Normal
    readonly property int weightLabel: Font.Medium
    readonly property int weightStrong: Font.DemiBold
    // Icones glifo: escala propria, nao a de texto
    readonly property int iconSm: Math.round(12 * Config.fontScale)
    readonly property int icon: Math.round(14 * Config.fontScale)
    readonly property int iconLg: Math.round(16 * Config.fontScale)
    readonly property int iconXl: Math.round(20 * Config.fontScale)
    readonly property int iconDisplay: Math.round(34 * Config.fontScale)
    readonly property int iconSize: icon
    readonly property int iconSizeSm: iconSm

    // ---- cores de texto: tres niveis de tinta, sempre ----
    // ink = titulo/valor, muted = subtitulo/rotulo, faint = metadado.
    readonly property color ink: Theme.textColor
    readonly property color muted: Theme.textVariant
    readonly property color faint: Qt.rgba(Theme.textVariant.r, Theme.textVariant.g, Theme.textVariant.b, 0.86)
    readonly property color accent: Theme.primary
    readonly property color onAccent: Theme.onPrimaryColor
    readonly property color danger: Theme.error

    // ---- superficies em niveis (veu neutro: branco no escuro, preto no claro) ----
    // No preto profundo o veu ganha forca: sem isso card, hover
    // e divisoria somem no #030308 (era o "mal acabado").
    function veil(a) { return Theme.light ? Qt.rgba(0, 0, 0, Math.min(1, a * 1.5)) : Qt.rgba(1, 1, 1, Math.min(1, a * (Theme.deepBlack ? 1.4 : 1))) }
    readonly property color surface1: veil(0.055)  // card
    readonly property color veilFaint: veil(0.06)  // trilho de scrollbar
    readonly property color surface2: veil(0.09)   // hover / inset claro
    readonly property color hairline: veil(0.11)   // divisoria neutra (nao e borda colorida)
    readonly property color surface3: veil(0.14)   // press / selecionado neutro
    readonly property color trackBg: veil(0.18)    // trilho de slider/switch desligado
    readonly property color veilStrong: veil(0.26) // thumb de scrollbar / destaque neutro
    readonly property color inset: Theme.light ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(0, 0, 0, 0.20)

    // ---- estados ----
    readonly property color hoverBg: surface2
    readonly property color pressBg: surface3
    readonly property color activeBg: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.19)
    readonly property color activeBgStrong: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.26)
    readonly property color activeIconBg: Theme.primary
    readonly property color thumb: Theme.textColor
    readonly property real disabledOpacity: 0.45
    // Foco de teclado: filete neutro interno (nao e borda colorida)
    readonly property color focusRing: Qt.rgba(Theme.textColor.r, Theme.textColor.g, Theme.textColor.b, 0.35)
    // Sombra de superficie grande: neutra, estatica, sem glow.
    // (layer cacheado em SiriusSurface; medir fps antes de manter)
    readonly property color shadowColor: Qt.rgba(0, 0, 0, 0.48)
    readonly property int shadowBlur: 30
    readonly property int shadowOffsetY: 12
}
