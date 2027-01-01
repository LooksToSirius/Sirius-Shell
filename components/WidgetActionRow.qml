import QtQuick
import QtQuick.Layouts
import "../theme"
import "../config"
import "../services"
// Acao de um gesto: passo a passo pela lista, sem despejar
// dezenas de chips por gesto na tela.
RowLayout {
    id: arow
    property string title: ""
    property string widgetId: ""
    property string gesture: "left"
    readonly property var actionIds: Config.actionIdsFor(gesture)
    readonly property string currentAction:
        Config.storedAction(widgetId, gesture)
    readonly property string shown: currentAction === ""
        ? Config.actionName("") + " · "
            + Config.actionName(
                Config.defaultAction(widgetId, gesture) || "none")
        : Config.actionName(currentAction)
    Layout.fillWidth: true; spacing: Design.space8
    Label { text: arow.title; font.pixelSize: Design.textBody
        font.weight: Design.weightLabel; Layout.fillWidth: true }
    BarRowBtn { glyph: "\uf053"; label: I18n.tr("Ação anterior")
        onTapped: arow.step(-1) }
    Label { text: arow.shown; font.pixelSize: Design.textSmall
        color: Design.muted; horizontalAlignment: Text.AlignHCenter
        Layout.preferredWidth: 170; elide: Text.ElideRight }
    BarRowBtn { glyph: "\uf054"; label: I18n.tr("Próxima ação")
        onTapped: arow.step(1) }
    function step(dir) {
        const i = actionIds.indexOf(currentAction)
        const next = actionIds[(i + dir + actionIds.length) % actionIds.length]
        Config.setWidgetAction(widgetId, gesture, next) } }
