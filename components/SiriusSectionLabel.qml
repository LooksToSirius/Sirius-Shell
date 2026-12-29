import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
// Eyebrow de secao: sempre igual (11 DemiBold, tracking 1.2, muted).
// Maiusculas vem do texto traduzido, nao de transform (i18n).
Label {
    font.pixelSize: Design.textEyebrow
    font.weight: Design.weightStrong
    font.letterSpacing: Design.letterSpacingEyebrow
    color: Design.muted
    Layout.fillWidth: true
    Layout.topMargin: Design.space2
}
