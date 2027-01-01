import Quickshell
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"

// Escolher aplicativo pra fixar na area de trabalho: busca +
// grade alfabetica, clique fixa e fecha. Vive na janela overlay
// do menu de contexto (Desktop.qml), so existe aberto.
Item {
    id: pickerRoot
    property bool open: false
    signal picked(var entry)
    signal closed()
    anchors.fill: parent
Rectangle {
    id: picker
    property bool open: pickerRoot.open
    signal picked(var entry)
    signal closed()
    onPicked: entry => pickerRoot.picked(entry)
    onClosed: pickerRoot.closed()
    width: Math.min(560, parent ? parent.width - 32 : 560)
    height: Math.min(520, parent ? parent.height - 32 : 520)
    anchors.centerIn: parent
    radius: Design.radiusLg
    color: Theme.panelColor
    visible: open || opacity > 0.01
    opacity: open ? 1 : 0
    scale: open ? 1 : Motion.exitScale
    Behavior on opacity { NumberAnimation {
        duration: picker.open ? Motion.enter : Motion.exit
        easing.type: Motion.easeOut } }
    Behavior on scale { NumberAnimation {
        duration: picker.open ? Motion.enter : Motion.exit
        easing.type: picker.open ? Motion.easeReveal : Motion.easeExit
        easing.overshoot: picker.open ? Motion.overshoot : 0 } }
    MouseArea { anchors.fill: parent; enabled: picker.open }

    // Mesmo filtro de "app de verdade" do launcher, resumido:
    // fora NoDisplay, helper/daemon e ferramenta so de console.
    function isRealApp(a) {
        if (!a || a.noDisplay || !a.name) return false
        const hay = ((a.id || "") + " " + a.name).toLowerCase()
        if (/(handler|daemon|indicator|indicador|url-launcher)/.test(hay))
            return false
        const cats = a.categories || []
        if (cats.includes("ConsoleOnly")) return false
        return true
    }
    readonly property var apps: {
        if (!open) return []
        const q = search.text.trim().toLowerCase()
        const all = DesktopEntries.applications.values
            .filter(a => picker.isRealApp(a))
            .sort((a, b) => a.name.localeCompare(b.name))
        if (q === "") return all
        return all.filter(a => (a.name + " " + (a.genericName || "")
            + " " + (a.comment || "")).toLowerCase().includes(q))
    }
    onOpenChanged: if (open) {
        search.text = ""
        search.input.forceActiveFocus()
    }
    // Nasce sob demanda ja aberto (Loader): foco sem esperar toggle.
    Component.onCompleted: if (open) search.input.forceActiveFocus()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Design.space16
        spacing: Design.space12
        Label {
            text: I18n.tr("Adicionar aplicativo…")
            font.pixelSize: Design.textTitle
            font.weight: Design.weightStrong
        }
        Label {
            text: I18n.tr("Clique num aplicativo pra fixar na área de trabalho.")
            color: Design.muted
            font.pixelSize: Design.textSmall
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
        SiriusSearchField {
            id: search
            Layout.fillWidth: true
            placeholder: I18n.tr("Buscar aplicativo…")
        }
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            GridView {
                id: grid
                anchors.fill: parent
                anchors.rightMargin: contentHeight > height ? 10 : 0
                cellWidth: 104; cellHeight: 104
                clip: true
                model: picker.open ? picker.apps : []
                delegate: Rectangle {
                    required property var modelData
                    width: grid.cellWidth - 8; height: grid.cellHeight - 8
                    radius: Design.radiusLg
                    color: cellMa.containsMouse ? Design.surface2
                                                : "transparent"
                    Behavior on color { ColorAnimation {
                        duration: Motion.fast; easing.type: Motion.easeOut } }
                    scale: cellMa.pressed ? Motion.cardPressScale : 1
                    Behavior on scale { NumberAnimation {
                        duration: Motion.press
                        easing.type: Motion.easeSettle } }
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: Design.space8
                        spacing: Design.space6
                        Item {
                            Layout.alignment: Qt.AlignHCenter
                            width: 44; height: 44
                            Icon {
                                anchors.centerIn: parent
                                visible: appIcon.status !== Image.Ready
                                glyph: "\uf00a"; color: Design.muted
                                font.pixelSize: Design.textTitle
                            }
                            Image {
                                id: appIcon
                                anchors.fill: parent
                                source: Quickshell.iconPath(
                                    modelData.icon,
                                    "application-x-executable")
                                sourceSize.width: 88
                                sourceSize.height: 88
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                            }
                        }
                        Label {
                            Layout.fillWidth: true
                            text: modelData.name || ""
                            font.pixelSize: Design.textSmall
                            font.weight: Design.weightLabel
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                        Item { Layout.fillHeight: true }
                    }
                    MouseArea {
                        id: cellMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: picker.picked(modelData)
                    }
                }
            }
            SiriusScrollBar {
                anchors.right: parent.right; anchors.top: parent.top
                anchors.bottom: parent.bottom; target: grid
            }
            Label {
                anchors.centerIn: parent
                visible: picker.open && picker.apps.length === 0
                text: I18n.tr("Nenhum aplicativo encontrado")
                color: Design.muted
                font.pixelSize: Design.textSmall
            }
        }
    }
}
}
