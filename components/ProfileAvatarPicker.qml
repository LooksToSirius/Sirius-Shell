import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
import "../services"

// Avatar do perfil: foto propria ou do sistema, inicial do nome,
// ou uma variante da logo da Sirius. Logo de distro nao
// entra aqui, ela e so do botao de inicio. Nao e fundo: a escolha
// muda o proprio avatar, e o fundo do perfil segue limpo.
// Persiste em Config.profileAvatarMode / profileAvatarLogo /
// profileAvatarPath.
ColumnLayout {
    id: root
    Layout.fillWidth: true
    spacing: Design.space8
    property bool compact: false
    Label { text: I18n.tr("Avatar")
        font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
    Flow {
        Layout.fillWidth: true; spacing: Design.space6
        Repeater {
            model: [{ id: "photo", name: I18n.tr("Foto própria") },
                    { id: "initial", name: I18n.tr("Inicial") }]
            Rectangle {
                required property var modelData
                width: lbl.implicitWidth + 24; height: root.compact ? 30 : 36
                radius: Design.radiusMd
                readonly property bool selected:
                    Profile.avatarMode === modelData.id
                color: selected ? Design.activeBgStrong
                    : hov.hovered ? Design.surface2 : Design.surface1
                border.width: selected ? 2 : 0
                border.color: Theme.primary
                HoverHandler { id: hov }
                Label { id: lbl; anchors.centerIn: parent
                    text: modelData.name
                    font.pixelSize: Design.textSmall
                    font.weight: Design.weightLabel; color: Design.ink }
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: modelData.name
                Accessible.selected: selected
                Keys.onReturnPressed:
                    Config.set("profileAvatarMode", modelData.id)
                Keys.onSpacePressed:
                    Config.set("profileAvatarMode", modelData.id)
                MouseArea { anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked:
                        Config.set("profileAvatarMode", modelData.id) }
            }
        }
        Repeater {
            model: Config.avatarLogos
            Rectangle {
                required property var modelData
                width: root.compact ? 36 : 40; height: root.compact ? 30 : 36; radius: Design.radiusMd
                readonly property bool selected:
                    Profile.avatarMode === "logo"
                    && Profile.avatarLogo === modelData.id
                color: selected ? Design.activeBgStrong
                    : hov.hovered ? Design.surface2 : Design.surface1
                border.width: selected ? 2 : 0
                border.color: Theme.primary
                HoverHandler { id: hov }
                SiriusTooltip { text: modelData.name
                    active: hov.hovered
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height + 6 }
                SiriusLogo { anchors.centerIn: parent; markSize: 22
                    markColor: modelData.color !== ""
                        ? modelData.color : Theme.primary
                    markOnColor: modelData.onColor !== ""
                        ? modelData.onColor : Theme.onPrimaryColor }
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: modelData.name
                Accessible.selected: selected
                function choose() {
                    Config.set("profileAvatarLogo", modelData.id)
                    Config.set("profileAvatarMode", "logo") }
                Keys.onReturnPressed: choose()
                Keys.onSpacePressed: choose()
                MouseArea { anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: parent.choose() }
            }
        }
    }
    // Foto propria: caminho configurado com previa redonda, igual
    // ao avatar. Salva no Enter ou ao sair do campo; o script
    // resolve ~ e candidatos do sistema. Sem foto valida, a
    // inicial aparece no lugar.
    ColumnLayout {
        visible: Profile.avatarMode === "photo"
        Layout.fillWidth: true
        spacing: Design.space6
        Label { text: I18n.tr("Foto de perfil")
            font.pixelSize: Design.textSmall; color: Design.muted }
        RowLayout {
            Layout.fillWidth: true; spacing: Design.space8
            ProfileAvatar { size: 48 }
            SiriusSearchField { id: avatarPhotoField
                Layout.fillWidth: true
                placeholder: I18n.tr("Caminho da imagem, vazio usa a foto do sistema")
                Component.onCompleted:
                    text = Config.profileAvatarPath
                onAccepted: {
                    Config.set("profileAvatarPath", text.trim())
                    Profile.refresh() }
                Connections { target: avatarPhotoField.input
                    function onEditingFinished() {
                        Config.set("profileAvatarPath",
                            avatarPhotoField.text.trim())
                        Profile.refresh() } } }
        }
        Label { Layout.fillWidth: true
            text: I18n.tr("Enter salva o caminho. Sem foto válida, a inicial aparece.")
            font.pixelSize: Design.textCaption; color: Design.faint
            wrapMode: Text.WordWrap }
    }
}
