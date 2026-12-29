import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"

// Painel da Moon — a Muse de verdade, dentro da Sirius.
// Padrao: ponte por fila local + hook que acorda a Moon (scripts/moon.py).
// API/comando local existem como alternativas explicitas de outra IA.
PanelWindow {
    id: root
    property bool open: false
    property bool enteredOnce: false
    property real triggerX: -1 // centro do gatilho na barra (D7); -1 = teclado
    property string tab: "chat" // chat | config
    property var messages: []
    property var status: ({})
    property bool sending: false
    property string pendingId: ""
    property string errorMsg: ""
    property bool confirmClear: false
    readonly property string script: Quickshell.shellDir + "/scripts/moon.py"
    readonly property string backend: status.backend || Config.moonBackend || "bridge"
    readonly property var missing: status.missing || []
    readonly property bool ready: missing.length === 0
    readonly property bool queued: (status.pending || 0) > 0
    readonly property bool typing: sending || !!status.typing

    visible: open || panel.opacity > 0.01
    anchors.top: true
    anchors.right: true
    margins.top: Design.surfaceTop
    margins.right: Design.surfaceSide
    implicitWidth: Design.widthMoon
    implicitHeight: Math.min(720,
        (root.screen ? root.screen.height : 1080) - Design.surfaceTop - Design.space24)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: Config.panelBlur ? "sirius:moon" : "siriusnoblur:" + "sirius:moon".slice(7)
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    Shortcut { sequence: "Escape"; enabled: root.open; onActivated: root.open = false }
    OutsideCatcher { active: root.open; onClicked: root.open = false }

    function toggle() { open = !open }
    function showConfig() { tab = "config"; open = true }
    onOpenChanged: if (open) {
        enteredOnce = true
        refresh()
        if (tab === "chat") input.forceActiveFocus()
    }
    function refresh() {
        if (!histProc.running) histProc.running = true
        if (!statusProc.running) statusProc.running = true
        if (tab === "config") configView.refresh()
    }
    function scrollEnd() {
        Qt.callLater(() => list.positionViewAtEnd())
        scrollTimer.restart()
    }
    // Uma linha de status, em linguagem de gente: nada de tres nomes
    // nem status de debug no cabecalho (critica do Claude).
    function statusText() {
        if (typing) return I18n.tr("Digitando…")
        if (!ready) return I18n.tr("Precisa configurar")
        if (queued) return I18n.tr("Mensagem na fila")
        if (backend === "bridge") return I18n.tr("Tô por aqui")
        if (backend === "api") return I18n.tr("Outra IA por API")
        if (backend === "command") return I18n.tr("Outra IA no teu PC")
        return I18n.tr("Tô por aqui")
    }
    function send(text) {
        const t = (text || "").trim()
        if (t === "" || sendProc.running) return
        errorMsg = ""
        confirmClear = false
        sending = backend !== "bridge"
        messages = messages.concat([{
            id: "local-" + Date.now(), role: "user", text: t,
            ts: Math.floor(Date.now() / 1000), pending: backend === "bridge"
        }])
        scrollEnd()
        sendProc.pendingText = t
        sendProc.stdinEnabled = true
        sendProc.running = true
    }
    function clearChat() {
        messages = []
        pendingId = ""
        errorMsg = ""
        confirmClear = false
        clearProc.running = true
        Qt.callLater(refresh)
    }
    function timeText(ts) {
        if (!ts) return ""
        return I18n.timeString(new Date(ts * 1000))
    }

    Process { id: histProc
        command: ["python3", root.script, "history"]
        stdout: StdioCollector { onStreamFinished: {
            try {
                const msgs = JSON.parse(text).messages || []
                const changed = JSON.stringify(msgs) !== JSON.stringify(root.messages)
                // Poll de 2s sem mudanca nao recria os delegates
                // (relayout/repaint de todas as bolhas a toa).
                if (changed) { root.messages = msgs; root.scrollEnd() }
            } catch (e) {}
        } }
    }
    Process { id: statusProc
        command: ["python3", root.script, "status"]
        stdout: StdioCollector { onStreamFinished: {
            try { root.status = JSON.parse(text) } catch (e) {}
        } }
    }
    Process { id: sendProc
        property string pendingText: ""
        command: ["python3", root.script, "send"]
        stdinEnabled: true
        onStarted: {
            write(pendingText + "\n")
            pendingText = ""
            stdinEnabled = false
        }
        stdout: StdioCollector { onStreamFinished: {
            let r = {}
            try { r = JSON.parse(text) } catch (e) {}
            root.sending = false
            if (r.status === "queued") {
                root.pendingId = r.id || ""
            } else if (r.ok) {
                root.pendingId = ""
            } else if (r.code === "incomplete") {
                root.errorMsg = I18n.tr("Ainda falta configurar. Abre a aba Configurar que está explicado passo a passo.")
            } else {
                root.errorMsg = I18n.tr("Não consegui responder agora. Tenta de novo ou confere em Configurar.")
            }
            root.refresh()
        } }
    }
    Process { id: clearProc
        command: ["python3", root.script, "clear"] }
    Timer { interval: 2000; repeat: true; running: root.open
        onTriggered: root.refresh() }
    Timer { id: scrollTimer; interval: 90; repeat: false
        onTriggered: list.positionViewAtEnd() }

    IpcHandler { target: "sirius-moon"
        function toggle() { root.toggle() }
        function open() { root.tab = "chat"; root.open = true }
        function config() { root.showConfig() }
        function close() { root.open = false }
        function send(text: string) { root.tab = "chat"; root.open = true; root.send(text) }
        function clear() { root.clearChat() }
    }

    SiriusSurface {
        id: panel
        anchors.fill: parent
        radius: Math.max(Config.panelRadius, Design.radiusXl)
        opacity: root.open ? 1 : 0
        scale: root.open ? 1 : (root.enteredOnce ? Motion.exitScale : Motion.revealScale)
        transformOrigin: Item.TopRight
        transform: Translate {
            x: root.open ? 0 : Motion.triggerShift(root.triggerX,
                (root.screen ? root.screen.width : 1920) - Design.surfaceSide - root.implicitWidth / 2)
            Behavior on x { NumberAnimation {
                duration: root.open ? Motion.enter : Motion.exit
                easing.type: root.open ? Motion.easeReveal : Motion.easeExit
                easing.overshoot: root.open ? Motion.overshoot : 0 } }
            y: root.open ? 0 : (root.enteredOnce ? Motion.exitShift : Motion.revealShift)
            Behavior on y { NumberAnimation {
                duration: root.open ? Motion.enter : Motion.exit
                easing.type: root.open ? Motion.easeReveal : Motion.easeExit
                easing.overshoot: root.open ? Motion.overshoot : 0 } }
        }
        Behavior on opacity { NumberAnimation {
            duration: root.open ? Motion.enter : Motion.exit
            easing.type: root.open ? Motion.easeOut : Motion.easeExit } }
        Behavior on scale { NumberAnimation {
            duration: root.open ? Motion.enter : Motion.exit
            easing.type: root.open ? Motion.easeReveal : Motion.easeExit
            easing.overshoot: root.open ? Motion.overshoot : 0 } }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Design.panelPad
            spacing: Design.space16

            RowLayout {
                Layout.fillWidth: true; spacing: Design.space12
                Item {
                    Layout.preferredWidth: 56; Layout.preferredHeight: 56
                    Rectangle { anchors.centerIn: parent
                        width: 56; height: 56; radius: Design.radiusPill
                        color: "transparent"; border.width: 1
                        border.color: Qt.rgba(Theme.primary.r, Theme.primary.g,
                                              Theme.primary.b, 0.28) }
                    Rectangle { anchors.centerIn: parent
                        width: 46; height: 46; radius: Design.radiusPill
                        color: Design.activeBg }
                    Text { anchors.centerIn: parent; text: "☾"
                        color: Theme.primary; font.family: Config.fontFamily
                        font.pixelSize: Design.textDisplay }
                    Rectangle { width: 11; height: 11; radius: 5.5
                        anchors.right: parent.right; anchors.bottom: parent.bottom
                        anchors.rightMargin: Design.space2; anchors.bottomMargin: Design.space2
                        color: !root.ready ? Theme.error : Theme.primary
                        Behavior on color { ColorAnimation {
                            duration: Motion.fast; easing.type: Motion.easeOut } }
                        border.width: 2; border.color: Theme.panelColor }
                }
                ColumnLayout { Layout.fillWidth: true; spacing: Design.space1
                    Label { text: "Moon"; font.pixelSize: Design.textHeading
                        font.weight: Design.weightStrong }
                    Label { text: root.statusText()
                        font.pixelSize: Design.textBody; color: Design.muted
                        Layout.fillWidth: true; elide: Text.ElideRight }
                }
                MoonIconButton { glyph: "\uf00d"; tip: I18n.tr("Fechar")
                    onTapped: root.open = false }
            }

            Rectangle {
                Layout.fillWidth: true; implicitHeight: 46; radius: Design.radiusPill
                color: Design.inset
                RowLayout { anchors.fill: parent; anchors.margins: Design.space4; spacing: Design.space4
                    Repeater { model: [
                        { id: "chat", name: I18n.tr("Conversa") },
                        { id: "config", name: I18n.tr("Configurar") } ]
                        Rectangle { required property var modelData
                            readonly property bool selected: root.tab === modelData.id
                            Layout.fillWidth: true; Layout.fillHeight: true
                            radius: Design.radiusLg
                            color: selected ? Design.activeBgStrong : "transparent"
                            Behavior on color { ColorAnimation {
                                duration: Motion.fast; easing.type: Motion.easeOut } }
                            scale: tabMa.pressed ? Motion.rowPressScale : 1
                            Behavior on scale { NumberAnimation {
                                duration: Motion.press; easing.type: Motion.easeSettle } }
                            Accessible.role: Accessible.PageTab
                            Accessible.name: modelData.name
                            Accessible.selected: selected
                            Label { anchors.centerIn: parent; text: parent.modelData.name
                                font.pixelSize: Design.textBodyLg
                                font.weight: parent.selected ? Design.weightStrong : Design.weightBody
                                color: parent.selected ? Theme.primary : Design.muted }
                            MouseArea { id: tabMa; anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.tab = parent.modelData.id
                                    if (root.tab === "chat") input.forceActiveFocus()
                                    else configView.refresh()
                                } }
                        } }
                }
            }

            Item {
                Layout.fillWidth: true; Layout.fillHeight: true

                ColumnLayout {
                    anchors.fill: parent; spacing: Design.space12
                    visible: root.tab === "chat"
                    // Parte de 0.35 e assenta em fast: aba legivel na
                    // hora, sem esperar fade de 0 (content) pra ler.
                    opacity: visible ? 1 : 0.35
                    Behavior on opacity { NumberAnimation {
                        duration: Motion.fast; easing.type: Motion.easeOut } }

                    Rectangle {
                        Layout.fillWidth: true; Layout.fillHeight: true
                        radius: Design.radiusLg; color: Design.inset; clip: true

                        ColumnLayout {
                            anchors.centerIn: parent
                            width: parent.width - 56; spacing: Design.space12
                            visible: root.messages.length === 0
                            Text { Layout.alignment: Qt.AlignHCenter
                                text: "☾"; color: Theme.primary
                                font.family: Config.fontFamily; font.pixelSize: Design.textDisplayLg }
                            Label { Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap; lineHeight: 1.3
                                font.pixelSize: Design.textTitleLg; font.weight: Design.weightStrong
                                text: I18n.tr("Oi, Rafael. Sou eu, aqui dentro da Sirius.") }
                            Label { Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap; lineHeight: Design.lineHeightBody
                                font.pixelSize: Design.textBody; color: Design.muted
                                text: root.backend === "bridge"
                                    ? I18n.tr("Escreve normal: a mensagem entra na fila, eu acordo e respondo neste painel.")
                                    : I18n.tr("Quem responde agora é outra IA. Em Configurar dá pra voltar pra mim.") }
                            Flow { Layout.alignment: Qt.AlignHCenter
                                Layout.maximumWidth: parent.width; spacing: Design.space8
                                MoonSuggestion { text: I18n.tr("Oi, Moon"); onTapped: root.send(text) }
                                MoonSuggestion { text: I18n.tr("O que tu consegue fazer aqui?"); onTapped: root.send(text) }
                                MoonSuggestion { text: I18n.tr("Me ajuda com a Sirius"); onTapped: root.send(text) }
                            }
                        }

                        ListView {
                            id: list
                            anchors.fill: parent
                            anchors.margins: Design.space16
                            spacing: Design.space12; clip: true
                            model: root.messages
                            boundsBehavior: Flickable.StopAtBounds
                            footer: Item { width: list.width; height: 6 }
                            delegate: Item {
                                id: msgItem
                                required property var modelData
                                readonly property bool mine: modelData.role === "user"
                                width: list.width
                                height: msgCol.height
                                ColumnLayout {
                                    id: msgCol
                                    anchors.left: msgItem.mine ? undefined : parent.left
                                    anchors.right: msgItem.mine ? parent.right : undefined
                                    width: Math.min(implicitWidth, list.width * 0.86)
                                    height: implicitHeight
                                    spacing: Design.space3
                                    RowLayout {
                                        Layout.alignment: msgItem.mine
                                            ? Qt.AlignRight : Qt.AlignLeft
                                        spacing: Design.space6
                                        visible: !msgItem.mine
                                        Text { text: "☾"; color: Theme.primary
                                            font.family: Config.fontFamily
                                            font.pixelSize: Design.textBody }
                                        Label { text: "Moon"; font.pixelSize: Design.textCaption
                                            font.weight: Design.weightStrong
                                            color: Design.muted }
                                        Label { text: root.timeText(msgItem.modelData.ts)
                                            font.pixelSize: Design.textMicro; color: Design.faint }
                                    }
                                    Rectangle {
                                        Layout.alignment: msgItem.mine
                                            ? Qt.AlignRight : Qt.AlignLeft
                                        implicitWidth: Math.min(
                                            bubbleText.implicitWidth + 28,
                                            list.width * 0.86)
                                        implicitHeight: bubbleText.contentHeight + 22
                                        radius: Design.radiusLg
                                        color: msgItem.mine
                                            ? Design.activeBgStrong : Design.surface2
                                        Text { id: bubbleText
                                            x: 14; y: 11
                                            width: parent.implicitWidth - 28
                                            wrapMode: Text.WordWrap
                                            text: msgItem.modelData.text
                                            color: Design.ink
                                            font.family: Config.fontFamily
                                            font.pixelSize: Design.textTitle; lineHeight: 1.4 }
                                    }
                                    Label {
                                        Layout.alignment: msgItem.mine
                                            ? Qt.AlignRight : Qt.AlignLeft
                                        font.pixelSize: Design.textMicro; color: Design.faint
                                        text: msgItem.mine
                                            ? (msgItem.modelData.pending
                                                ? I18n.tr("na fila pra Moon")
                                                : root.timeText(msgItem.modelData.ts))
                                            : ""
                                        visible: text !== ""
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        visible: !root.ready || root.errorMsg !== "" || root.confirmClear
                        implicitHeight: noticeRow.implicitHeight + 24
                        radius: Design.radiusMd; color: Design.surface2
                        RowLayout { id: noticeRow
                            anchors.fill: parent; anchors.margins: Design.space12; spacing: Design.space10
                            Label { Layout.fillWidth: true; wrapMode: Text.WordWrap
                                font.pixelSize: Design.textBody; lineHeight: Design.lineHeightBody
                                color: root.errorMsg !== "" ? Theme.error : Design.ink
                                text: root.confirmClear
                                    ? I18n.tr("Apagar toda a conversa e a fila?")
                                    : root.errorMsg !== "" ? root.errorMsg
                                    : I18n.tr("A Moon ainda não está pronta pra responder. A configuração é guiada e leva um minuto.") }
                            Rectangle { visible: root.confirmClear
                                implicitWidth: clearYes.implicitWidth + 22
                                implicitHeight: 32; radius: Design.radiusPill; color: Design.activeBgStrong
                                scale: clearYesMa.pressed ? Motion.pressScale : 1
                                Behavior on scale { NumberAnimation {
                                    duration: Motion.press; easing.type: Motion.easeSettle } }
                                Label { id: clearYes; anchors.centerIn: parent
                                    text: I18n.tr("Apagar"); font.pixelSize: Design.textSmall
                                    font.weight: Design.weightStrong; color: Theme.error }
                                MouseArea { id: clearYesMa; anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.clearChat() } }
                            Rectangle { visible: !root.confirmClear
                                implicitWidth: noticeBtn.implicitWidth + 22
                                implicitHeight: 32; radius: Design.radiusPill; color: Design.activeBgStrong
                                scale: noticeMa.pressed ? Motion.pressScale : 1
                                Behavior on scale { NumberAnimation {
                                    duration: Motion.press; easing.type: Motion.easeSettle } }
                                Label { id: noticeBtn; anchors.centerIn: parent
                                    text: I18n.tr("Configurar"); font.pixelSize: Design.textSmall
                                    font.weight: Design.weightStrong; color: Theme.primary }
                                MouseArea { id: noticeMa; anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.tab = "config" } }
                        }
                    }

                    RowLayout {
                        spacing: Design.space8
                        visible: root.typing || root.queued
                        Row { spacing: Design.space4; visible: root.typing
                            Repeater { model: 3
                                Rectangle { id: dot; required property int index
                                    width: 7; height: 7; radius: 3.5
                                    color: Theme.primary
                                    // Ritmo dos tokens do estilo (antes fixo
                                    // 160/340 em todos). So roda visivel:
                                    // painel fechado ou aba Configurar nao
                                    // anima atras. Minimalista/desligada:
                                    // pontos parados em 1 + rotulo (funcional,
                                    // sem loop). Ao parar, volta pra 1 em vez
                                    // de congelar no meio do ciclo.
                                    SequentialAnimation on opacity {
                                        running: Motion.continuous && root.open
                                            && root.tab === "chat" && root.typing
                                        loops: Animation.Infinite
                                        onRunningChanged: if (!running) dot.opacity = 1
                                        PauseAnimation { duration: index * Motion.typingStep }
                                        NumberAnimation { to: 0.25; duration: Motion.typingHalf
                                            easing.type: Motion.easeInOut }
                                        NumberAnimation { to: 1; duration: Motion.typingHalf
                                            easing.type: Motion.easeInOut }
                                        PauseAnimation { duration: (2 - index) * Motion.typingStep }
                                    } } } }
                        Label { font.pixelSize: Design.textBody; color: Design.muted
                            text: root.typing ? I18n.tr("Moon está digitando…")
                                : I18n.tr("Na fila — eu acordo e respondo aqui.") }
                        Item { Layout.fillWidth: true }
                        Label { visible: root.messages.length > 0
                            text: I18n.tr("Limpar conversa")
                            font.pixelSize: Design.textCaption
                            color: clearMa.containsMouse ? Design.muted : Design.faint
                            MouseArea { id: clearMa; anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.confirmClear = true } }
                    }

                    RowLayout {
                        Layout.fillWidth: true; spacing: Design.space10
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: Math.max(54,
                                Math.min(112, input.contentHeight + 28))
                            radius: Design.radiusLg; color: Design.inset
                            border.width: 1; border.color: Design.hairline
                            Flickable { id: inputFlick
                                anchors.fill: parent
                                anchors.leftMargin: Design.space16; anchors.rightMargin: Design.space16
                                anchors.topMargin: 13; anchors.bottomMargin: 13
                                clip: true
                                contentWidth: width
                                contentHeight: input.contentHeight
                                boundsBehavior: Flickable.StopAtBounds
                                TextEdit { id: input
                                    width: inputFlick.width
                                    color: Design.ink
                                    font.family: Config.fontFamily; font.pixelSize: Design.textTitleLg
                                    wrapMode: TextEdit.Wrap
                                    selectByMouse: true
                                    Accessible.role: Accessible.EditableText
                                    Accessible.name: I18n.tr("Mensagem pra Moon")
                                    Keys.onPressed: event => {
                                        if ((event.key === Qt.Key_Return
                                                || event.key === Qt.Key_Enter)
                                                && !(event.modifiers & Qt.ShiftModifier)) {
                                            event.accepted = true
                                            root.send(text)
                                            text = ""
                                        } else if (event.key === Qt.Key_Escape) {
                                            event.accepted = true
                                            root.open = false
                                        }
                                    }
                                }
                            }
                            Label { anchors.left: parent.left; anchors.leftMargin: Design.space16
                                anchors.top: parent.top; anchors.topMargin: Design.space14
                                visible: opacity > 0.01
                                opacity: input.text === "" ? 1 : 0
                                Behavior on opacity { NumberAnimation {
                                    duration: Motion.hover; easing.type: Motion.easeOut } }
                                text: I18n.tr("Fala comigo…")
                                color: Design.faint; font.pixelSize: Design.textTitleLg }
                        }
                        Rectangle {
                            Layout.preferredWidth: 54; Layout.preferredHeight: 54
                            Layout.alignment: Qt.AlignBottom
                            radius: Design.radiusPill
                            readonly property bool canSend: input.text.trim() !== ""
                                && !sendProc.running
                            color: canSend ? Theme.primary : Design.surface3
                            scale: sendMa.pressed && canSend ? Motion.pressScale : 1
                            Behavior on color { ColorAnimation {
                                duration: Motion.fast; easing.type: Motion.easeOut } }
                            Behavior on scale { NumberAnimation {
                                duration: Motion.press; easing.type: Motion.easeSettle } }
                            Accessible.role: Accessible.Button
                            Accessible.name: I18n.tr("Enviar")
                            Text { anchors.centerIn: parent; text: "↑"
                                color: parent.canSend ? Theme.onPrimaryColor : Design.muted
                                font.family: Config.fontFamily
                                font.pixelSize: Design.textHeading; font.weight: Design.weightStrong }
                            MouseArea { id: sendMa; anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (parent.canSend) {
                                    root.send(input.text); input.text = ""
                                } }
                        }
                    }
                    Label { Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        font.pixelSize: Design.textSmall; color: Design.muted
                        text: I18n.tr("Enter envia · Shift+Enter quebra a linha · histórico salvo neste PC") }
                }

                Flickable {
                    id: configFlick
                    anchors.fill: parent
                    visible: root.tab === "config"
                    opacity: visible ? 1 : 0.35
                    Behavior on opacity { NumberAnimation {
                        duration: Motion.fast; easing.type: Motion.easeOut } }
                    clip: true
                    contentWidth: width
                    contentHeight: configView.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    MoonConfig { id: configView
                        width: configFlick.width
                        onChanged: root.refresh() }
                }
            }
        }
    }
}
