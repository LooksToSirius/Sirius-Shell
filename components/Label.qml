import QtQuick
import "../theme"
import "../config"
Text {
    // Valor numerico que muda ao vivo (telemetria, %, relogio) nao
    // pode dancar de largura: tabular pede a feature tnum da fonte.
    // Se a Geist instalada nao tiver, a feature e ignorada e quem
    // segura a largura e a coluna fixa + alinhamento a direita
    // (padrao do MeterRow) nos lugares criticos.
    property bool tabular: false
    color: Design.ink
    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
    font.family: Config.fontFamily
    font.pixelSize: Design.textBody
    font.letterSpacing: Design.tracking
    font.features: tabular ? ({ "tnum": 1 }) : ({})
}
