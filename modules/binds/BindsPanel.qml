import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"

// Painel de atalhos (Super+H, editavel em Configuracoes > Atalhos):
// TODAS as binds num lugar so, em tres secoes —
//   Sirius editaveis: combo de Config.keybinds, estado de conflito/
//     substituicao de scripts/keybinds.py status (shell);
//   Hyprland fixas: status hypr (keybinds.lua, somente leitura);
//   internas fixas: teclas dentro dos paineis (Esc, Espaco do
//     player, setas do launcher/wallpaper...), listadas abaixo a
//     partir do codigo real de cada modulo.
// Busca filtra as tres secoes; Esc ou clique fora fecha. Superficie
// transparente com blur do compositor (namespace sirius:binds, ou
// siriusnoblur:binds sem Config.panelBlur), sem borda colorida:
// so o hairline neutro do SiriusSurface.
PanelWindow {
    id: root
    property bool open: false
    property real triggerX: -1 // centro do gatilho na barra (D7); -1 = teclado
    property bool enteredOnce: false
    property string query: ""
    property var status: null // {shell: [...], hypr: [...]} do keybinds.py
    property bool loading: false

    function toggle() { open = !open }
    onOpenChanged: if (open) {
        enteredOnce = true; query = ""; searchField.text = ""
        loading = true; statusProc.running = true
        searchField.input.forceActiveFocus()
    }
    Process { id: statusProc
        command: ["python3", Quickshell.shellDir + "/scripts/keybinds.py", "status"]
        stdout: StdioCollector { onStreamFinished: {
            root.loading = false
            try { root.status = JSON.parse(text) } catch (e) {}
        } }
        onExited: root.loading = false }

    // Titulo visivel por acao (o title do keybinds.py e pt fixo;
    // aqui traduz). A ordem da lista vem do status (ACTIONS); sem
    // status ainda, a ordem de declaracao deste mapa.
    readonly property var actionTitles: ({
        launcher: "Launcher", overview: "Overview",
        panel: I18n.tr("Menu central"),
        notifications: I18n.tr("Notificações"),
        settings: I18n.tr("Configurações"),
        binds: I18n.tr("Painel de atalhos"),
        lock: I18n.tr("Bloquear"), caffeine: I18n.tr("Cafeína"),
        dock: "Dock", analyzer: I18n.tr("Analisador"),
        tasks: I18n.tr("Gerenciador de tarefas"),
        captureFull: I18n.tr("Captura: tela cheia"),
        captureRegion: I18n.tr("Captura: região"),
        captureWindow: I18n.tr("Captura: janela ativa"),
        captureAnnotate: I18n.tr("Captura: anotar"),
        captureRecord: I18n.tr("Gravação de tela"),
        wallpaper: I18n.tr("Seletor de wallpaper"),
        player: "Sirius Player", clipboard: "Clipboard",
        playPause: I18n.tr("Tocar/pausar"),
        nextTrack: I18n.tr("Próxima faixa"),
        prevTrack: I18n.tr("Faixa anterior") })
    // Editaveis: combo do Config.keybinds (fonte da UI); conflito,
    // substituicao e aplicado vem do status. Sem status (carregando
    // ou script falhou), a lista sai do Config, sem selo de estado.
    readonly property var shellRows: {
        const st = {}
        for (const b of (root.status && root.status.shell) || []) st[b.id] = b
        const cfg = Config.keybinds || {}
        const ids = (root.status && root.status.shell)
            ? root.status.shell.map(b => b.id)
            : Object.keys(root.actionTitles)
        return ids.map(id => {
            const s = st[id] || {}
            return { id: id,
                title: root.actionTitles[id] || s.title || id,
                combo: cfg[id] !== undefined ? cfg[id] : (s.combo || ""),
                conflict: s.conflict || "",
                overridden: s.overridden === true,
                replacedAction: s.replacedAction || "",
                applied: s.applied === true, known: st[id] !== undefined }
        })
    }
    readonly property var hyprRows: (status && status.hypr) || []
    // Internas fixas: espelho do codigo (Shortcut/Keys de cada
    // modulo). Mudou a tecla num painel, muda aqui tambem.
    readonly property var internalRows: [
        { combo: "ESC", action: I18n.tr("Fecha o painel aberto") },
        { combo: "SPACE", action: I18n.tr("Tocar/pausar (player aberto)") },
        { combo: "↑ / ↓", action: I18n.tr("Navegar nos resultados (launcher)") },
        { combo: "RETURN", action: I18n.tr("Abrir o item selecionado (launcher)") },
        { combo: "← / → · RETURN",
          action: I18n.tr("Navegar e confirmar (menu de energia)") },
        { combo: "← / → · H / L",
          action: I18n.tr("Trocar de wallpaper (seletor)") },
        { combo: "HOME / END",
          action: I18n.tr("Primeiro/último wallpaper (seletor)") },
        { combo: "RETURN", action: I18n.tr("Aplicar o wallpaper (seletor)") },
        { combo: "RETURN", action: I18n.tr("Avançar o passo (boas-vindas)") },
        { combo: "ESC",
          action: I18n.tr("Cancelar a captura de atalho (Configurações)") },
        { combo: "BACKSPACE",
          action: I18n.tr("Limpar o atalho capturado (Configurações)") },
        { combo: "ESC", action: I18n.tr("Cancelar a seleção de captura") } ]

    function norm(s) {
        return (s || "").toLowerCase()
            .replace(/[áàâãä]/g, "a").replace(/[éèêë]/g, "e")
            .replace(/[íìîï]/g, "i").replace(/[óòôõö]/g, "o")
            .replace(/[úùûü]/g, "u").replace(/ç/g, "c")
    }
    function matches(combo, text) {
        if (query === "") return true
        const q = norm(query)
        return norm(combo).includes(q) || norm(text).includes(q)
    }
    readonly property var shellShown: shellRows.filter(r =>
        matches(r.combo, r.title + " " + r.conflict + " " + r.replacedAction))
    readonly property var hyprShown: hyprRows.filter(r =>
        matches(r.combo, r.action))
    readonly property var internalShown: internalRows.filter(r =>
        matches(r.combo, r.action))
    readonly property int totalShown:
        shellShown.length + hyprShown.length + internalShown.length

    visible: open || bg.opacity > 0.01
    anchors.top: true; anchors.left: true
    anchors.right: true; anchors.bottom: true
    color: "transparent"; exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: Config.panelBlurActive
        ? "sirius:binds" : "siriusnoblur:binds"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open
        ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    Shortcut { sequence: "Escape"; enabled: root.open
        onActivated: root.open = false }
    KeyboardScope { id: keyboardScope; active: root.open
        targetItem: bg }
    Shortcut { sequence: "Tab"; enabled: root.open
        onActivated: keyboardScope.move(1) }
    Shortcut { sequence: "Shift+Tab"; enabled: root.open
        onActivated: keyboardScope.move(-1) }

    // Linha unica das tres secoes: chip do combo + titulo/detalhe
    // + selo de estado opcional (conflito, desativado pela Sirius).
    component BindRow: RowLayout {
        id: brow
        property string combo: ""
        property string title: ""
        property string detail: ""
        property string badge: ""
        property bool danger: false
        property bool dimmed: false
        Layout.fillWidth: true; spacing: Design.space12
        opacity: dimmed ? 0.55 : 1
        Rectangle {
            Layout.preferredWidth: 210
            Layout.alignment: Qt.AlignVCenter
            height: 30; radius: Design.radiusSm; color: Design.inset
            Label {
                anchors.centerIn: parent
                width: parent.width - Design.space12
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideMiddle
                text: brow.combo !== "" ? brow.combo : I18n.tr("Sem atalho")
                color: brow.combo !== "" ? Design.ink : Design.faint
                font.family: brow.combo !== ""
                    ? "JetBrainsMono Nerd Font" : Config.fontFamily
                font.pixelSize: Design.textSmall
            }
        }
        ColumnLayout {
            Layout.fillWidth: true; spacing: Design.space1
            Label { text: brow.title; font.pixelSize: Design.textBody
                font.weight: Design.weightLabel
                elide: Text.ElideRight; Layout.fillWidth: true }
            Label { text: brow.detail; visible: text !== ""
                font.pixelSize: Design.textCaption
                color: brow.danger ? Theme.error : Design.muted
                wrapMode: Text.WordWrap; Layout.fillWidth: true }
        }
        Rectangle {
            visible: brow.badge !== ""
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: badgeText.implicitWidth + Design.space16
            height: 22; radius: Design.radiusPill
            color: brow.danger
                ? Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.16)
                : Design.surface2
            Label { id: badgeText; anchors.centerIn: parent
                text: brow.badge; font.pixelSize: Design.textCaption
                color: brow.danger ? Theme.error : Design.muted }
        }
    }
    component Section: ColumnLayout {
        id: sec
        property string title: ""
        Layout.fillWidth: true; spacing: Design.space8
        SiriusSectionLabel { text: sec.title }
    }

    Rectangle {
        id: bg
        anchors.fill: parent; color: Theme.scrim
        opacity: root.open ? 1 : 0
        Behavior on opacity { NumberAnimation {
            duration: root.open ? Motion.slow : Motion.exit
            easing.type: root.open ? Motion.easeOut : Motion.easeExit } }
        // Clique fora da superficie fecha (o clique nao vaza pro app).
        MouseArea { anchors.fill: parent; onClicked: root.open = false }
        ColumnLayout {
            anchors.fill: parent; spacing: Design.space18
            anchors.leftMargin: Design.space48
            anchors.rightMargin: Design.space48
            anchors.bottomMargin: Design.space48
            anchors.topMargin: Config.barPosition === "bottom" ? 48
                : Config.barOpt("thickness") + Config.barOpt("margin") + 28
            scale: root.open ? 1
                : (root.enteredOnce ? Motion.exitScale : Motion.revealScale)
            transform: Translate {
                x: root.open ? 0 : Motion.triggerShift(root.triggerX,
                    (root.screen ? root.screen.width : 1920) / 2)
                Behavior on x { NumberAnimation {
                    duration: root.open ? Motion.slow : Motion.exit
                    easing.type: root.open ? Motion.easeReveal : Motion.easeExit
                    easing.overshoot: root.open ? Motion.overshoot : 0 } }
                y: root.open ? 0
                    : (root.enteredOnce ? Motion.exitShift : Motion.revealShift)
                Behavior on y { NumberAnimation {
                    duration: root.open ? Motion.slow : Motion.exit
                    easing.type: root.open ? Motion.easeReveal : Motion.easeExit
                    easing.overshoot: root.open ? Motion.overshoot : 0 } } }
            Behavior on scale { NumberAnimation {
                duration: root.open ? Motion.slow : Motion.exit
                easing.type: root.open ? Motion.easeReveal : Motion.easeExit
                easing.overshoot: root.open ? Motion.overshoot : 0 } }

            RowLayout {
                Layout.fillWidth: true; spacing: Design.space16
                ColumnLayout { spacing: Design.space1
                    RowLayout { spacing: Design.space12
                        Label { text: I18n.tr("Atalhos")
                            font.pixelSize: Design.textHeading
                            font.weight: Design.weightStrong
                            color: Design.ink }
                        Label { text: root.totalShown + ""
                            font.pixelSize: Design.textBody
                            color: Design.muted; tabular: true }
                        Label { visible: root.loading
                            text: I18n.tr("Carregando…")
                            font.pixelSize: Design.textCaption
                            color: Design.faint }
                    }
                    Label { text: I18n.tr("Atalhos da Sirius e do Hyprland.")
                        font.pixelSize: Design.textSmall
                        color: Design.muted }
                }
                Item { Layout.fillWidth: true }
                Item {
                    Layout.preferredWidth: 380; height: 44
                    Layout.alignment: Qt.AlignVCenter
                    SiriusSearchField {
                        id: searchField
                        anchors.fill: parent; fieldH: 44
                        placeholder: I18n.tr("Buscar atalho ou ação…")
                        onEdited: t => root.query = t
                    }
                }
                Item { Layout.fillWidth: true }
                Rectangle { width: 36; height: 36; radius: Design.radiusPill
                    Layout.alignment: Qt.AlignVCenter
                    color: closeHover.hovered ? Design.surface3 : Design.inset
                    Behavior on color { ColorAnimation { duration: Motion.fast
                        easing.type: Motion.easeOut } }
                    scale: closeMa.pressed ? Motion.pressScale
                        : closeHover.hovered ? Motion.hoverScale : 1
                    Behavior on scale { NumberAnimation {
                        duration: closeMa.pressed ? Motion.press : Motion.hover
                        easing.type: Motion.easeSettle } }
                    Accessible.role: Accessible.Button
                    Accessible.name: I18n.tr("Fechar")
                    HoverHandler { id: closeHover }
                    Text { anchors.centerIn: parent; text: "\uf00d"
                        color: Design.ink
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: Design.textBody }
                    MouseArea { id: closeMa; anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.open = false } }
            }

            SiriusSurface {
                Layout.fillWidth: true; Layout.fillHeight: true
                clip: true
                // Clique dentro da superficie nao fecha (so fora).
                MouseArea { anchors.fill: parent; onClicked: {} }
                Flickable {
                    id: flick
                    anchors.fill: parent
                    anchors.margins: Design.panelPad
                    anchors.rightMargin: Design.panelPad + Design.space10
                    clip: true; boundsBehavior: Flickable.StopAtBounds
                    contentHeight: sectionsCol.implicitHeight
                    ColumnLayout {
                        id: sectionsCol
                        width: flick.width; spacing: Design.space24

                        Section {
                            title: I18n.tr("SIRIUS — EDITÁVEIS")
                            visible: root.shellShown.length > 0
                            Repeater { model: root.shellShown
                                BindRow { required property var modelData
                                    combo: modelData.combo
                                    title: modelData.title
                                    danger: modelData.conflict !== ""
                                    badge: modelData.conflict !== ""
                                        ? I18n.tr("Conflito — não aplicado") : ""
                                    detail: modelData.conflict !== ""
                                        ? modelData.conflict
                                        : modelData.overridden
                                        ? I18n.tr("Substituindo a antiga: ")
                                            + modelData.replacedAction
                                            + I18n.tr(" — desativada, dá pra restaurar")
                                        : modelData.known && modelData.applied
                                        ? I18n.tr("Ativo via GlobalShortcut")
                                        : "" } }
                        }
                        Section {
                            title: I18n.tr("HYPRLAND — FIXOS")
                            visible: root.hyprShown.length > 0
                                || (root.query === "" && root.status !== null)
                            Label {
                                visible: root.hyprShown.length === 0
                                text: I18n.tr("Nenhum atalho do Hyprland encontrado.")
                                font.pixelSize: Design.textCaption
                                color: Design.muted }
                            Repeater { model: root.hyprShown
                                BindRow { required property var modelData
                                    combo: modelData.combo
                                    title: modelData.action
                                    dimmed: modelData.disabled === true
                                    badge: modelData.disabled === true
                                        ? I18n.tr("desativado pela Sirius") : "" } }
                        }
                        Section {
                            title: I18n.tr("INTERNOS DA SIRIUS — FIXOS")
                            visible: root.internalShown.length > 0
                            Repeater { model: root.internalShown
                                BindRow { required property var modelData
                                    combo: modelData.combo
                                    title: modelData.action } }
                        }
                        SiriusEmptyState {
                            visible: root.totalShown === 0 && !root.loading
                            glyph: "\uf11c"
                            text: I18n.tr("Nenhum atalho encontrado.")
                        }
                    }
                }
                SiriusScrollBar {
                    target: flick
                    anchors.top: parent.top; anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    anchors.topMargin: Design.panelPad
                    anchors.bottomMargin: Design.panelPad
                    anchors.rightMargin: Design.space10
                }
            }

            RowLayout {
                Layout.fillWidth: true; spacing: Design.space12
                Label { text: I18n.tr("Editáveis em Configurações → Atalhos.")
                    font.pixelSize: Design.textCaption; color: Design.faint }
                Item { Layout.fillWidth: true }
                Label { text: I18n.tr("Esc fecha")
                    font.pixelSize: Design.textCaption; color: Design.faint }
            }
        }
    }
}
