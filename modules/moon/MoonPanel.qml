import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"
import "markdown.js" as Markdown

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
    property var sendQueue: []  // textos aguardando o envio atual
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
    implicitHeight: Math.min(760,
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
        if (backend === "opencode") return I18n.tr("OpenCode (gratuito)")
        if (backend === "api") return I18n.tr("Outra IA por API")
        if (backend === "command") return I18n.tr("Outra IA no teu PC")
        return I18n.tr("Tô por aqui")
    }
    // Retorna true se aceitou (disparou ou enfileirou): quem
    // chama so limpa o input nesse caso. Antes, Enter durante um
    // envio limpava o input e a mensagem sumia sem fila nem erro.
    function send(text) {
        const t = (text || "").trim()
        if (t === "") return false
        errorMsg = ""
        confirmClear = false
        const msg = {
            id: "local-" + Date.now() + "-" + Math.floor(Math.random() * 1e6),
            role: "user", text: t,
            ts: Math.floor(Date.now() / 1000),
            pending: backend === "bridge" || sendProc.running,
            localPending: true
        }
        messages = messages.concat([msg])
        scrollEnd()
        if (sendProc.running) {
            sendQueue = sendQueue.concat([{ text: t, id: msg.id }])
            return true
        }
        dispatchSend(t, msg.id)
        return true
    }
    function dispatchSend(t, localId) {
        sending = backend !== "bridge"
        messages = messages.map(m => m.id === localId
            ? Object.assign({}, m, { pending: backend === "bridge" }) : m)
        sendProc.pendingText = t
        sendProc.stdinEnabled = true
        sendProc.running = true
    }
    function dispatchNextQueued() {
        if (sendProc.running || sendQueue.length === 0) return
        const next = sendQueue[0]
        sendQueue = sendQueue.slice(1)
        dispatchSend(next.text, next.id)
    }
    function clearChat() {
        sendQueue = []
        messages = []
        pendingId = ""
        errorMsg = ""
        confirmClear = false
        clearProc.running = true
        Qt.callLater(refresh)
    }
    // Copiar: texto puro (markdown sai, codigo fica) via wl-copy por
    // stdin — sem passar a mensagem como argumento de processo.
    function copyMessage(text) {
        copyProc.pendingText = Markdown.toPlainText(text)
        copyProc.stdinEnabled = true
        copyProc.running = true
    }
    // Colar: wl-paste explicito (botao e Ctrl+Shift+V). Ctrl+V nativo
    // do TextEdit continua valendo.
    function pasteIntoInput() {
        if (!pasteProc.running) pasteProc.running = true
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
                // Mensagem local ainda nao confirmada pelo
                // historico (enviando/enfileirada) nao some no
                // poll: fica ate o servidor ter a mesma
                // role+texto, ai a versao dele assume.
                const used = {}
                const locals = root.messages.filter(m => m.localPending
                    && !msgs.some((srv, i) => {
                        if (used[i] || srv.role !== m.role
                                || srv.text !== m.text
                                || (srv.ts && srv.ts < m.ts - 10))
                            return false
                        used[i] = true
                        return true
                    }))
                const merged = msgs.concat(locals)
                const changed = JSON.stringify(merged)
                    !== JSON.stringify(root.messages)
                // Poll de 2s sem mudanca nao recria os delegates
                // (relayout/repaint de todas as bolhas a toa).
                if (changed) { root.messages = merged; root.scrollEnd() }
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
            } else if (r.code === "opencode-limit") {
                root.errorMsg = I18n.tr("Limite diário do OpenCode atingido. Tenta amanhã ou volta pra ponte comigo em Configurar.")
            } else if (r.code === "opencode-auth") {
                root.errorMsg = I18n.tr("Chave do OpenCode inválida. Confere a chave em Configurar.")
            } else if (r.code === "opencode-refused") {
                root.errorMsg = I18n.tr("O OpenCode recusou o modelo gratuito fora do app dele, como a documentação avisa. Volta pra ponte comigo ou usa um modelo pago em Configurar.")
            } else if (r.code === "opencode-network") {
                root.errorMsg = I18n.tr("Sem conexão com o OpenCode. Confere a internet e tenta de novo.")
            } else {
                root.errorMsg = I18n.tr("Não consegui responder agora. Tenta de novo ou confere em Configurar.")
            }
            root.refresh()
            root.dispatchNextQueued()
        } }
        // Stream pode fechar antes do processo sair: a fila
        // tambem anda no onExited, senao fica presa.
        onExited: root.dispatchNextQueued()
    }
    Process { id: clearProc
        command: ["python3", root.script, "clear"] }
    Process { id: copyProc
        property string pendingText: ""
        command: ["wl-copy"]
        stdinEnabled: true
        onStarted: {
            write(pendingText)
            pendingText = ""
            stdinEnabled = false
        }
        onExited: exitCode => {
            if (exitCode !== 0)
                root.errorMsg = I18n.tr("Não consegui copiar. Confere se o wl-clipboard está instalado.")
        }
    }
    Process { id: pasteProc
        command: ["wl-paste", "--no-newline"]
        stdout: StdioCollector { onStreamFinished: {
            if (text !== "") {
                input.insert(input.cursorPosition, text)
                input.forceActiveFocus()
            }
        } }
    }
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
                    Layout.preferredWidth: 44; Layout.preferredHeight: 44
                    Rectangle { anchors.centerIn: parent
                        width: 44; height: 44; radius: Design.radiusPill
                        color: "transparent"; border.width: 1
                        border.color: Qt.rgba(Theme.primary.r, Theme.primary.g,
                                              Theme.primary.b, 0.28) }
                    Rectangle { anchors.centerIn: parent
                        width: 36; height: 36; radius: Design.radiusPill
                        color: Design.activeBg }
                    // Avatar da Moon: lua crescente da Nerd Font
                    // embutida. O ☾ na fonte da interface sumia
                    // (Lexend nao tem o glifo) e o circulo ficava vazio.
                    Text { anchors.centerIn: parent; text: "\uf186"
                        width: 36; height: 36
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        color: Theme.primary
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: Design.iconDisplay }
                    Rectangle { width: 11; height: 11; radius: 5.5
                        anchors.right: parent.right; anchors.bottom: parent.bottom
                        color: !root.ready ? Theme.error : Theme.primary
                        Behavior on color { ColorAnimation {
                            duration: Motion.fast; easing.type: Motion.easeOut } }
                        border.width: 2; border.color: Theme.panelColor }
                }
                ColumnLayout { Layout.fillWidth: true; spacing: Design.space1
                    Label { text: "Moon"; font.pixelSize: Design.textHeadingSm
                        font.weight: Design.weightStrong }
                    Label { text: root.statusText()
                        font.pixelSize: Design.textSmall; color: Design.muted
                        Layout.fillWidth: true; elide: Text.ElideRight }
                }
                // Segmentado compacto a direita do cabecalho (L8):
                // devolve ~60px de altura pra conversa.
                SiriusSegmented {
                    compact: true; segmentH: 34
                    model: [{ id: "chat", name: I18n.tr("Conversa") },
                            { id: "config", name: I18n.tr("Configurar") }]
                    selectedId: root.tab
                    onSelected: id => {
                        root.tab = id
                        if (root.tab === "chat") input.forceActiveFocus()
                        else configView.refresh()
                    }
                }
                MoonIconButton { glyph: "\uf00d"; tip: I18n.tr("Fechar")
                    onTapped: root.open = false }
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
                        radius: Design.radiusLg; clip: true
                        // Mais opaco que Design.inset: com a
                        // transparencia do painel, o que esta atras
                        // (avatar/janela) vazava borrado gigante
                        // dentro da conversa.
                        color: Theme.light ? Qt.rgba(1, 1, 1, 0.55)
                                           : Qt.rgba(0, 0, 0, 0.55)

                        ColumnLayout {
                            anchors.centerIn: parent
                            width: parent.width - 56; spacing: Design.space12
                            visible: root.messages.length === 0
                            Text { Layout.alignment: Qt.AlignHCenter
                                text: "\uf186"; color: Theme.primary
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: Design.textDisplayLg }
                            Label { Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap; lineHeight: 1.3
                                font.pixelSize: Design.textTitleLg; font.weight: Design.weightStrong
                                text: I18n.tr("Oi. Sou eu, aqui dentro da Sirius.") }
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
                            anchors.margins: Design.space20
                            spacing: Design.space20; clip: true
                            model: root.messages
                            boundsBehavior: Flickable.StopAtBounds
                            footer: Item { width: list.width; height: 6 }
                            delegate: Item {
                                id: msgItem
                                required property var modelData
                                readonly property bool mine: modelData.role === "user"
                                property bool copied: false
                                Timer { id: copiedTimer; interval: 1600
                                    onTriggered: msgItem.copied = false }
                                function copyThis() {
                                    root.copyMessage(msgItem.modelData.text)
                                    msgItem.copied = true
                                    copiedTimer.restart()
                                }
                                width: list.width
                                height: msgCol.height
                                // Largura da bolha medida ANTES da
                                // quebra, num Text oculto sem wrap.
                                // Medir pelo contentWidth do TextEdit
                                // ja quebrado e circular: nasce
                                // estreito, quebra 1 letra por linha e
                                // nunca alarga (coluna vertical).
                                readonly property real bubbleWidth: Math.min(
                                    list.width * 0.78,
                                    Math.max(56, measure.implicitWidth + 36))
                                Text { id: measure; visible: false
                                    text: Markdown.toPlainText(msgItem.modelData.text)
                                    font.family: Config.fontFamily
                                    font.pixelSize: Design.textTitle
                                    wrapMode: Text.NoWrap }
                                HoverHandler { id: msgHover }
                                ColumnLayout {
                                    id: msgCol
                                    anchors.left: msgItem.mine ? undefined : parent.left
                                    anchors.right: msgItem.mine ? parent.right : undefined
                                    // Moon: largura total, sem bolha
                                    // (texto dela e o documento). Usuario:
                                    // bolha a direita, max 78%.
                                    width: msgItem.mine
                                        ? Math.max(msgItem.bubbleWidth, 88)
                                        : list.width
                                    height: implicitHeight
                                    spacing: Design.space3
                                    RowLayout {
                                        Layout.alignment: Qt.AlignLeft
                                        spacing: Design.space6
                                        visible: !msgItem.mine
                                        Text { text: "\uf186"; color: Theme.primary
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: Design.textBody }
                                        Label { text: "Moon"; font.pixelSize: Design.textCaption
                                            font.weight: Design.weightStrong
                                            color: Design.muted }
                                        Label { text: root.timeText(msgItem.modelData.ts)
                                            font.pixelSize: Design.textMicro; color: Design.faint }
                                        Item { Layout.fillWidth: true }
                                        MoonIconButton { size: 28
                                            glyph: msgItem.copied ? "\uf00c" : "\uf0c5"
                                            tip: msgItem.copied ? I18n.tr("Copiado")
                                                : I18n.tr("Copiar mensagem")
                                            opacity: msgHover.hovered || msgItem.copied ? 1 : 0.45
                                            Behavior on opacity { NumberAnimation {
                                                duration: Motion.hover; easing.type: Motion.easeOut } }
                                            onTapped: msgItem.copyThis() }
                                    }
                                    MoonMessageText {
                                        visible: !msgItem.mine
                                        Layout.fillWidth: true
                                        markdown: msgItem.modelData.text
                                    }
                                    Rectangle {
                                        visible: msgItem.mine
                                        Layout.alignment: Qt.AlignRight
                                        Layout.preferredWidth: msgItem.bubbleWidth
                                        Layout.maximumWidth: list.width * 0.78
                                        implicitWidth: msgItem.bubbleWidth
                                        implicitHeight: bubbleText.contentHeight + 22
                                        radius: Design.radiusLg
                                        color: Design.activeBgStrong
                                        MoonMessageText { id: bubbleText
                                            x: 14; y: 11
                                            width: msgItem.bubbleWidth - 28
                                            markdown: msgItem.modelData.text }
                                    }
                                    RowLayout {
                                        Layout.alignment: Qt.AlignRight
                                        spacing: Design.space6
                                        visible: msgItem.mine
                                        MoonIconButton { size: 28
                                            glyph: msgItem.copied ? "\uf00c" : "\uf0c5"
                                            tip: msgItem.copied ? I18n.tr("Copiado")
                                                : I18n.tr("Copiar mensagem")
                                            opacity: msgHover.hovered || msgItem.copied ? 1 : 0.45
                                            Behavior on opacity { NumberAnimation {
                                                duration: Motion.hover; easing.type: Motion.easeOut } }
                                            onTapped: msgItem.copyThis() }
                                        Label {
                                            font.pixelSize: Design.textMicro; color: Design.faint
                                            text: msgItem.modelData.pending
                                                ? I18n.tr("na fila pra Moon")
                                                : root.timeText(msgItem.modelData.ts)
                                            visible: text !== ""
                                        }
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

                    // Composer pill 54 com enviar circular 40 dentro (L8)
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: Math.max(54,
                            Math.min(112, input.contentHeight + 28))
                        radius: Math.min(27, height / 2)
                        color: Theme.light ? Qt.rgba(1, 1, 1, 0.55)
                                           : Qt.rgba(0, 0, 0, 0.55)
                        border.width: 1; border.color: Design.hairline
                        Flickable { id: inputFlick
                            anchors.fill: parent
                            anchors.leftMargin: 52; anchors.rightMargin: 60
                            anchors.topMargin: 15; anchors.bottomMargin: 15
                            clip: true
                            contentWidth: width
                            contentHeight: input.contentHeight
                            boundsBehavior: Flickable.StopAtBounds
                            TextEdit { id: input
                                width: inputFlick.width
                                color: Design.ink
                                font.family: Config.fontFamily
                    font.pixelSize: Design.textTitle
                                wrapMode: TextEdit.Wrap
                                selectByMouse: true
                                Accessible.role: Accessible.EditableText
                                Accessible.name: I18n.tr("Mensagem pra Moon")
                                Keys.onPressed: event => {
                                    if (event.key === Qt.Key_V
                                            && (event.modifiers & Qt.ControlModifier)
                                            && (event.modifiers & Qt.ShiftModifier)) {
                                        event.accepted = true
                                        root.pasteIntoInput()
                                    } else if ((event.key === Qt.Key_Return
                                            || event.key === Qt.Key_Enter)
                                            && !(event.modifiers & Qt.ShiftModifier)) {
                                        event.accepted = true
                                        if (root.send(text)) text = ""
                                    } else if (event.key === Qt.Key_Escape) {
                                        event.accepted = true
                                        root.open = false
                                    }
                                }
                            }
                        }
                        MoonIconButton { size: 36; glyph: "\uf0ea"
                            tip: I18n.tr("Colar")
                            anchors.left: parent.left; anchors.leftMargin: 8
                            anchors.bottom: parent.bottom; anchors.bottomMargin: 9
                            onTapped: root.pasteIntoInput() }
                        Label { anchors.left: parent.left; anchors.leftMargin: 52
                            anchors.verticalCenter: parent.verticalCenter
                            visible: opacity > 0.01
                            opacity: input.text === "" ? 1 : 0
                            Behavior on opacity { NumberAnimation {
                                duration: Motion.hover; easing.type: Motion.easeOut } }
                            text: I18n.tr("Fala comigo…")
                            color: Design.faint; font.pixelSize: Design.textTitle }
                        Rectangle {
                            width: 40; height: 40
                            anchors.right: parent.right; anchors.rightMargin: 7
                            anchors.bottom: parent.bottom; anchors.bottomMargin: 7
                            radius: Design.radiusPill
                            // Durante um envio, enviar enfileira
                            // (nao descarta): botao segue ativo.
                            readonly property bool canSend: input.text.trim() !== ""
                            color: canSend ? Theme.primary : Design.surface2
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
                                font.pixelSize: Design.textTitleLg; font.weight: Design.weightStrong }
                            MouseArea { id: sendMa; anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (parent.canSend
                                        && root.send(input.text))
                                    input.text = "" }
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
