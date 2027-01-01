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
    function trConflict(c) {
        if (c === "duplicado na Sirius") return I18n.tr("duplicado na Sirius")
        if (c.startsWith("já usado no Hyprland: "))
            return I18n.tr("já usado no Hyprland: ") + c.slice(22)
        if (c === "ação do Hyprland") return I18n.tr("ação do Hyprland")
        return c
    }
    Layout.fillWidth: true
    spacing: Design.space8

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
        Layout.fillWidth: true; spacing: Design.space12
        ColumnLayout {
            Layout.fillWidth: true; spacing: Design.space1
            Label { text: kbRow.title; font.pixelSize: Design.textBody
                font.weight: Design.weightLabel; Layout.fillWidth: true }
            Label {
                text: kbRow.overridden
                    ? I18n.tr("Substituindo a antiga: ") + kbRow.replacedAction
                        + I18n.tr(" — desativada, dá pra restaurar")
                    : kbRow.conflict
                    ? I18n.tr("Conflito: ") + kbRow.trConflict(kbRow.conflict) + I18n.tr(" — não aplicado")
                    : kbRow.combo === "" ? I18n.tr("Sem atalho")
                    : kbRow.applied ? I18n.tr("Ativo via GlobalShortcut") : kbRow.sub
                font.pixelSize: Design.textCaption; wrapMode: Text.WordWrap; Layout.fillWidth: true
                color: kbRow.conflict && !kbRow.overridden
                    ? "#f7768e" : Design.muted }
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
            width: 190; height: 36; radius: Design.radiusMd
            color: kbRow.capturing
                ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.32)
                : comboMa.containsMouse ? Design.surface3 : Design.surface2
            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
            scale: comboMa.pressed ? Motion.rowPressScale : 1
            Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
            Label { anchors.centerIn: parent; font.pixelSize: Design.textSmall
                font.family: "JetBrainsMono Nerd Font"
                text: kbRow.capturing ? I18n.tr("Pressione as teclas…") : kbRow.combo || "—" }
            MouseArea { id: comboMa; anchors.fill: parent; hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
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
            width: 34; height: 34; radius: Design.radiusMd
            color: clearMa.containsMouse ? Design.surface3 : Design.veilFaint
            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
            scale: clearMa.pressed ? Motion.pressScale
                : clearMa.containsMouse ? Motion.hoverScale : 1
            Behavior on scale { NumberAnimation {
                duration: clearMa.pressed ? Motion.press : Motion.hover
                easing.type: Motion.easeSettle } }
            Layout.alignment: Qt.AlignVCenter
            Icon { anchors.centerIn: parent; glyph: "\uf00d"; font.pixelSize: Design.textSmall }
            MouseArea { id: clearMa; anchors.fill: parent; hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                preventStealing: true; onClicked: kbRow.cleared() }
        }
    }

    // Confirmacao da substituicao: mostra exatamente o que sai.
    Rectangle {
        visible: kbRow.confirmingReplace
        Layout.fillWidth: true; radius: Design.radiusMd
        color: Design.veilFaint
        implicitHeight: confirmCol.implicitHeight + 24
        ColumnLayout { id: confirmCol
            anchors.fill: parent; anchors.margins: Design.space12; spacing: Design.space10
            Label {
                text: I18n.tr("Desativar o atalho atual") + " " + kbRow.combo
                    + " (" + kbRow.conflictAction + ") "
                    + I18n.tr("e usar pra Sirius? A bind antiga fica guardada e dá pra restaurar aqui.")
                font.pixelSize: Design.textSmall; wrapMode: Text.WordWrap; Layout.fillWidth: true }
            RowLayout { spacing: Design.space8; Layout.alignment: Qt.AlignRight
                ShortcutButton { text: I18n.tr("Cancelar")
                    onTapped: kbRow.confirmingReplace = false }
                ShortcutButton { text: I18n.tr("Substituir"); primary: true
                    onTapped: { kbRow.confirmingReplace = false
                        kbRow.replaceRequested() } }
            }
        }
    }
}
