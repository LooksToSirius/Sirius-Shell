import QtQuick
import "../theme"
import "../config"
import "../services"

// Avatar do perfil, escolhivel: foto propria ou do sistema, uma
// variante da logo da Sirius, ou a inicial do nome. Logo
// de distro nao entra no avatar. Sem foto valida no modo foto,
// cai para a inicial digna. Nunca mostra dado de outra pessoa,
// so o perfil lido do sistema de quem usa.
Rectangle {
    id: root
    property int size: 72
    width: size; height: size; radius: size / 2
    clip: true
    readonly property bool logoMode: Profile.avatarMode === "logo"
    readonly property var logoVariant:
        Config.avatarLogoVariant(Profile.avatarLogo)
    // Logo pede disco neutro para a cor da variante respirar;
    // foto e inicial usam o disco na cor primaria com leve queda
    // de luz, que le como avatar e nao como anel vazado.
    color: logoMode ? Design.surface2 : "transparent"
    gradient: logoMode ? null : discGradient
    Gradient {
        id: discGradient
        GradientStop {
            position: 0
            color: Qt.lighter(Theme.primary, 1.12)
        }
        GradientStop {
            position: 1
            color: Qt.darker(Theme.primary, 1.18)
        }
    }
    Image {
        id: photo
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        source: Profile.avatarMode === "photo" && Profile.avatarPath !== ""
            ? "file://" + Profile.avatarPath : ""
        visible: status === Image.Ready
    }
    SiriusLogo {
        anchors.centerIn: parent
        markSize: root.size * 0.68
        visible: root.logoMode
        markColor: root.logoVariant.color !== ""
            ? root.logoVariant.color : Theme.primary
        markOnColor: root.logoVariant.onColor !== ""
            ? root.logoVariant.onColor : Theme.onPrimaryColor
    }
    Label {
        // Centralizacao optica: anchors.centerIn centra a caixa da
        // fonte, que tem respiro acima da altura da maiuscula e
        // empurra a letra para baixo. O deslocamento compensa isso.
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -root.size * 0.02
        visible: !root.logoMode && photo.status !== Image.Ready
        text: Profile.initial
        font.pixelSize: Math.round(root.size * 0.38)
        font.weight: Design.weightLabel
        color: Theme.onPrimaryColor
    }
    // Filete interno discreto separando o disco do fundo limpo.
    border.width: Math.max(1, Math.round(size * 0.02))
    border.color: logoMode ? Design.hairline
        : Qt.rgba(Theme.onPrimaryColor.r,
            Theme.onPrimaryColor.g, Theme.onPrimaryColor.b, 0.18)
}
