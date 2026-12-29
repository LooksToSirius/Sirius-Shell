pragma Singleton
import QtQuick
import "../config"

// Sistema visual da Sirius — fonte unica de tokens de design.
// Referencia: design das configuracoes completas (o mais bonito, segundo
// o Rafael). Superficies translucidas com blur, sem bordas coloridas,
// hierarquia Geist, densidade consistente em toda a shell.
QtObject {
    // ---- espacamento (grade de 4) ----
    readonly property int space1: 4
    readonly property int space2: 8
    readonly property int space3: 12
    readonly property int space4: 16
    readonly property int space5: 20
    readonly property int space6: 24
    readonly property int panelPad: 20      // respiro interno de painel
    readonly property int cardPad: 14       // respiro interno de card
    readonly property int rowH: 48          // linha densa padrao
    readonly property int rowHSm: 40
    readonly property int controlH: 46      // campo/botao grande

    // ---- raios (escala unica) ----
    readonly property int radiusSm: 10
    readonly property int radiusMd: 14
    readonly property int radiusLg: 18
    readonly property int radiusXl: 24
    readonly property int radiusPill: 999

    // ---- tipografia Geist (escala x fontScale do usuario) ----
    readonly property int textCaption: Math.round(11 * Config.fontScale)
    readonly property int textSmall: Math.round(12 * Config.fontScale)
    readonly property int textBody: Math.round(13 * Config.fontScale)
    readonly property int textTitle: Math.round(15 * Config.fontScale)
    readonly property int textHeading: Math.round(20 * Config.fontScale)
    readonly property int iconSize: Math.round(14 * Config.fontScale)
    readonly property int iconSizeSm: Math.round(12 * Config.fontScale)

    // ---- cores de texto (derivadas do tema, nunca hardcoded) ----
    readonly property color ink: Theme.textColor
    readonly property color muted: Theme.textVariant
    readonly property color faint: Qt.rgba(Theme.textVariant.r, Theme.textVariant.g, Theme.textVariant.b, 0.80)
    readonly property color accent: Theme.primary
    readonly property color onAccent: Theme.onPrimaryColor
    readonly property color danger: Theme.error

    // ---- superficies em niveis (veu neutro: branco no escuro, preto no claro) ----
    function veil(a) { return Theme.light ? Qt.rgba(0, 0, 0, Math.min(1, a * 1.5)) : Qt.rgba(1, 1, 1, a) }
    readonly property color surface1: veil(0.04)   // card
    readonly property color surface2: veil(0.07)   // hover / inset claro
    readonly property color surface3: veil(0.11)   // press / selecionado neutro
    readonly property color inset: Theme.light ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(0, 0, 0, 0.28)
    readonly property color hairline: veil(0.08)   // divisoria neutra (nao e borda colorida)

    // ---- estados ----
    readonly property color hoverBg: surface2
    readonly property color pressBg: surface3
    readonly property color activeBg: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.16)
    readonly property color activeBgStrong: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.26)
    readonly property color activeIconBg: Theme.primary
    readonly property color trackBg: veil(0.14)
    readonly property color thumb: Theme.textColor
}
