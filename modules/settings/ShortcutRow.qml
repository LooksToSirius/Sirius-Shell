import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"

// Linha editavel de atalho: clique captura a proxima combinacao.
// Conflito com o Hyprland ganha "Substituir" (com confirmacao): a bind
// antiga e desativada via hl.unbind no arquivo gerenciado da Sirius
// (keybinds.lua intacto) e "Restaurar antiga" desfaz.
ColumnLayout {
    id: kbRow
    property string actionId: ""
    property string title: ""
    property string sub: ""
    property string combo: ""
    property string conflict: ""
    property string conflictAction: ""
    property bool overridden: false
    property string replacedAction: ""
    property bool applied: false
    property bool capturing: false
    property bool confirmingReplace: false
    signal captureRequested()
    signal captured(string combo)
    signal cancelled()
    signal cleared()
    signal replaceRequested()
    signal restoreRequested()
    Layout.fillWidth: true
    spacing: 8

    function comboFromEvent(event) {
        const mods = []
        if (event.modifiers & Qt.MetaModifier) mods.push("SUPER")
        if (event.modifiers & Qt.ControlModifier) mods.push("CTRL")
        if (event.modifiers & Qt.AltModifier) mods.push("ALT")
        if (event.modifiers & Qt.ShiftModifier) mods.push("SHIFT")
        const special = {}
        special[Qt.Key_Space] = "SPACE"; special[Qt.Key_Tab] = "TAB"
        special[Qt.Key_Return] = "RETURN"; special[Qt.Key_Enter] = "RETURN"
        special[Qt.Key_Left] = "LEFT"; special[Qt.Key_Right] = "RIGHT"
        special[Qt.Key_Up] = "UP"; special[Qt.Key_Down] = "DOWN"
        special[Qt.Key_Home] = "HOME"; special[Qt.Key_End] = "END"
        special[Qt.Key_PageUp] = "PRIOR"; special[Qt.Key_PageDown] = "NEXT"
        special[Qt.Key_Insert] = "INSERT"; special[Qt.Key_Print] = "PRINT"
        special[Qt.Key_Comma] = "COMMA"; special[Qt.Key_Period] = "PERIOD"
        special[Qt.Key_Slash] = "SLASH"; special[Qt.Key_Minus] = "MINUS"
        special[Qt.Key_Equal] = "EQUAL"
        special[Qt.Key_BracketLeft] = "BRACKETLEFT"
        special[Qt.Key_BracketRight] = "BRACKETRIGHT"
        special[Qt.Key_Semicolon] = "SEMICOLON"
        special[Qt.Key_Apostrophe] = "APOSTROPHE"
        special[Qt.Key_Backslash] = "BACKSLASH"
        special[Qt.Key_QuoteLeft] = "GRAVE"
        let key = special[event.key] || ""
        if (!key && event.key >= Qt.Key_F1 && event.key <= Qt.Key_F35)
            key = "F" + (event.key - Qt.Key_F1 + 1)
        if (!key && event.text && event.text.trim() !== "")
            key = event.text.trim().toUpperCase()
        if (!key) return ""
        return mods.concat([key]).join("+")
    }


    RowLayout {
        Layout.fillWidth: true; spacing: 12
        ColumnLayout {
            Layout.fillWidth: true; spacing: 1
            Label { text: kbRow.title; font.pixelSize: 13
                font.weight: Font.Medium; Layout.fillWidth: true }
            Label {
                text: kbRow.overridden
                    ? I18n.tr("Substituindo a antiga: ") + kbRow.replacedAction
                        + I18n.tr(" — desativada, dá pra restaurar")
                    : kbRow.conflict
                    ? "Conflito: " + kbRow.conflict + " — não aplicado"
                    : kbRow.combo === "" ? "Sem atalho"
                    : kbRow.applied ? "Ativo via GlobalShortcut" : kbRow.sub
                font.pixelSize: 11; wrapMode: Text.WordWrap; Layout.fillWidth: true
                color: kbRow.conflict && !kbRow.overridden
                    ? "#f7768e" : Theme.textVariant }
        }
        ShortcutButton {
            visible: kbRow.conflict !== "" && kbRow.conflictAction !== ""
                && !kbRow.confirmingReplace
            text: I18n.tr("Substituir")
            onTapped: kbRow.confirmingReplace = true
        }
        ShortcutButton {
            visible: kbRow.overridden
            text: I18n.tr("Restaurar antiga")
            onTapped: kbRow.restoreRequested()
        }
        Rectangle {
            id: comboBox
            width: 190; height: 36; radius: 12
            color: kbRow.capturing
                ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.32)
                : Qt.rgba(1, 1, 1, 0.07)
            Label { anchors.centerIn: parent; font.pixelSize: 12
                font.family: "JetBrainsMono Nerd Font"
                text: kbRow.capturing ? "Pressione as teclas…" : kbRow.combo || "—" }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                preventStealing: true
                onClicked: { kbRow.captureRequested(); comboBox.forceActiveFocus() } }
            Keys.onPressed: event => {
                if (!kbRow.capturing) return
                event.accepted = true
                if (event.key === Qt.Key_Escape) { kbRow.cancelled(); return }
                if (event.key === Qt.Key_Backspace || event.key === Qt.Key_Delete) {
                    kbRow.cleared(); return }
                if (event.key === Qt.Key_Shift || event.key === Qt.Key_Control
                        || event.key === Qt.Key_Alt || event.key === Qt.Key_Meta
                        || event.key === Qt.Key_Super_L || event.key === Qt.Key_Super_R)
                    return
                const combo = kbRow.comboFromEvent(event)
                if (combo !== "") kbRow.captured(combo)
            }
        }
        Rectangle {
            width: 34; height: 34; radius: 11; color: Qt.rgba(1, 1, 1, 0.06)
            Layout.alignment: Qt.AlignVCenter
            Icon { anchors.centerIn: parent; glyph: "\uf00d"; font.pixelSize: 12 }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                preventStealing: true; onClicked: kbRow.cleared() }
        }
    }

    // Confirmacao da substituicao: mostra exatamente o que sai.
    Rectangle {
        visible: kbRow.confirmingReplace
        Layout.fillWidth: true; radius: 14
        color: Qt.rgba(1, 1, 1, 0.05)
        implicitHeight: confirmCol.implicitHeight + 24
        ColumnLayout { id: confirmCol
            anchors.fill: parent; anchors.margins: 12; spacing: 10
            Label {
                text: I18n.tr("Desativar o atalho atual") + " " + kbRow.combo
                    + " (" + kbRow.conflictAction + ") "
                    + I18n.tr("e usar pra Sirius? A bind antiga fica guardada e dá pra restaurar aqui.")
                font.pixelSize: 12; wrapMode: Text.WordWrap; Layout.fillWidth: true }
            RowLayout { spacing: 8; Layout.alignment: Qt.AlignRight
                ShortcutButton { text: I18n.tr("Cancelar")
                    onTapped: kbRow.confirmingReplace = false }
                ShortcutButton { text: I18n.tr("Substituir"); primary: true
                    onTapped: { kbRow.confirmingReplace = false
                        kbRow.replaceRequested() } }
            }
        }
    }
}
