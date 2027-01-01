import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
import "../services"

// Escolha da logo de distro do botao de inicio: as 24 logos
// embutidas, nas cores originais de cada distro, mais Automatica
// que segue a distro detectada no sistema. Escolha persiste via
// Config.setLogo; automatica limpa a escolha salva.
ColumnLayout {
    id: root
    Layout.fillWidth: true
    spacing: Design.space8
    // Compacto: grade fixa 6 por 4 para o trilho do Retrato.
    property bool compact: false
    Label { text: I18n.tr("Logo do botão de início")
        font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
    Flow {
        Layout.fillWidth: true; spacing: compact ? Design.space6 : Design.space8
        Rectangle {
            width: autoLabel.implicitWidth + 28; height: root.compact ? 38 : 44
            radius: Design.radiusMd
            color: Config.logoDistro === "" ? Design.activeBgStrong
                : autoHover.hovered ? Design.surface2 : Design.surface1
            border.width: Config.logoDistro === "" ? 2 : 0
            border.color: Theme.primary
            HoverHandler { id: autoHover }
            SiriusTooltip { text: I18n.tr("Automática"); active: autoHover.hovered
                anchors.horizontalCenter: parent.horizontalCenter; y: parent.height + 6 }
            Label { id: autoLabel; anchors.centerIn: parent
                text: I18n.tr("Automática")
                font.pixelSize: Design.textSmall
                font.weight: Design.weightLabel; color: Design.ink }
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: I18n.tr("Automática")
            Keys.onReturnPressed: Config.setLogo("")
            Keys.onSpacePressed: Config.setLogo("")
            MouseArea { anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: Config.setLogo("") }
        }
        Repeater {
            model: Config.logoDistros
            Rectangle {
                required property var modelData
                width: root.compact ? 40 : 52; height: root.compact ? 38 : 44; radius: Design.radiusMd
                readonly property bool selected:
                    Profile.effectiveLogo === modelData.id
                color: selected ? Design.activeBgStrong
                    : logoHover.hovered ? Design.surface2 : Design.surface1
                border.width: selected ? 2 : 0
                border.color: Theme.primary
                HoverHandler { id: logoHover }
                SiriusTooltip { text: modelData.name
                    active: logoHover.hovered
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height + 6 }
                Image { anchors.centerIn: parent; width: root.compact ? 22 : 28; height: root.compact ? 22 : 28
                    source: Config.logoSource(modelData.id)
                    sourceSize.width: 56; sourceSize.height: 56
                    fillMode: Image.PreserveAspectFit }
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: modelData.name
                Accessible.selected: selected
                Keys.onReturnPressed: Config.setLogo(modelData.id)
                Keys.onSpacePressed: Config.setLogo(modelData.id)
                MouseArea { anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Config.setLogo(modelData.id) }
            }
        }
    }
}
