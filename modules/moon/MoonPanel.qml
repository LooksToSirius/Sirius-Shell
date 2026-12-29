import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"
// Painel da Moon — conversa de verdade via scripts/moon.py:
// API compativel com OpenAI, comando local ou ponte por arquivo
// (fila em ~/.local/state/sirius-shell/moon/, a Moon responde com
// `moon.py reply`). Historico persistido em history.jsonl.
PanelWindow {
    id: root
    property bool open: false
    property bool enteredOnce: false
    property var messages: []
    property bool typing: false
    property bool queued: false
    property string pendingId: ""
    property string statusMsg: ""
    property string backendLabel: ""
    readonly property string script: Quickshell.shellDir + "/scripts/moon.py"

    visible: open || panel.opacity > 0.01
    anchors.top: true
    anchors.right: true
    margins.top: 64
    margins.right: 10
    implicitWidth: 400
    implicitHeight: 560
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: Config.panelBlur ? "sirius:moon" : "siriusnoblur:" + "sirius:moon".slice(7)
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    Shortcut { sequence: "Escape"; enabled: root.open; onActivated: root.open = false }
    OutsideCatcher { active: root.open; onClicked: root.open = false }

    function toggle() { open = !open }
    onOpenChanged: if (open) {
        enteredOnce = true
        refresh()
        input.forceActiveFocus()
    }
    function refresh() {
        if (!histProc.running) histProc.running = true
        if (!statusProc.running) statusProc.running = true
    }
    function scrollEnd() { Qt.callLater(() => list.positionViewAtEnd()) }
    function send(text) {
        const t = (text || "").trim()
        if (t === "" || sendProc.running) return
        statusMsg = ""
        typing = true
        messages = messages.concat([{ id: "local", role: "user", text: t }])
        scrollEnd()
        sendProc.command = ["python3", script, "send", "--urlenc",
                            encodeURIComponent(t)]
        sendProc.running = true
    }
    function clearChat() {
        messages = []; typing = false; queued = false; pendingId = ""; statusMsg = ""
        clearProc.running = true
    }

    Process { id: histProc
        command: ["python3", root.script, "history"]
        stdout: StdioCollector { onStreamFinished: {
            try {
                const msgs = JSON.parse(text).messages || []
                const changed = JSON.stringify(msgs) !== JSON.stringify(root.messages)
                root.messages = msgs
                if (changed) root.scrollEnd()
                const last = msgs[msgs.length - 1]
                if (last && last.role === "assistant"
                        && (root.pendingId === "" || last.reply_to === root.pendingId)) {
                    root.typing = false; root.queued = false; root.pendingId = ""; root.statusMsg = ""
                }
            } catch (e) {} } } }
    Process { id: statusProc
        command: ["python3", root.script, "status"]
        stdout: StdioCollector { onStreamFinished: {
            try {
                const s = JSON.parse(text)
                root.backendLabel = s.backend === "api" ? "API · " + s.model
                    : s.backend === "command" ? I18n.tr("Comando local")
                    : s.backend === "bridge" ? I18n.tr("Ponte com a Moon")
                    : I18n.tr("Backend não configurado")
                if (s.pending > 0) { root.queued = true; root.typing = false; root.statusMsg = I18n.tr("Mensagem na fila. Eu respondo quando estiver por perto.") }
                else if (!sendProc.running && root.pendingId !== ""
                        && s.backend === "bridge") {
                    root.typing = false; root.pendingId = ""
                }
            } catch (e) {} } } }
    Process { id: sendProc
        stdout: StdioCollector { onStreamFinished: {
            let r = {}
            try { r = JSON.parse(text) } catch (e) {}
            if (r.status === "queued") {
                root.pendingId = r.id || ""
                root.typing = false; root.queued = true
                root.statusMsg = I18n.tr("Mensagem na fila. Eu respondo quando estiver por perto.")
            } else if (r.ok) {
                root.typing = false; root.queued = false; root.pendingId = ""
            } else {
                root.typing = false; root.queued = false; root.pendingId = ""
                root.statusMsg = I18n.tr("Não consegui responder: ") + (r.error || "?")
            }
            root.refresh()
        } } }
    Process { id: clearProc
        command: ["python3", root.script, "clear"] }
    // Ponte: enquanto espera resposta, relê o histórico (a resposta
    // chega por fora, via `moon.py reply`).
    Timer { interval: 2000; repeat: true
        running: root.open && (root.typing || root.queued) && !sendProc.running
        onTriggered: root.refresh() }

    IpcHandler { target: "sirius-moon"
        function toggle() { root.toggle() }
        function open() { root.open = true }
        function close() { root.open = false }
        function send(text: string) { root.open = true; root.send(text) }
        function clear() { root.clearChat() }
    }

    Rectangle {
        anchors.fill: parent; radius: Config.panelRadius; color: Theme.panelColor
        id: panel
        opacity: root.open ? 1 : 0
        scale: root.open ? 1 : (root.enteredOnce ? Motion.exitScale : Motion.revealScale)
        transformOrigin: Item.TopRight
        transform: Translate { y: root.open ? 0 : (root.enteredOnce ? Motion.exitShift : Motion.revealShift)
            Behavior on y { NumberAnimation { duration: root.open ? Motion.enter : Motion.exit; easing.type: root.open ? Motion.easeReveal : Motion.easeExit; easing.overshoot: root.open ? Motion.overshoot : 0 } } }
        Behavior on opacity { NumberAnimation { duration: root.open ? Motion.enter : Motion.exit; easing.type: root.open ? Motion.easeOut : Motion.easeExit } }
        Behavior on scale { NumberAnimation { duration: root.open ? Motion.enter : Motion.exit; easing.type: root.open ? Motion.easeReveal : Motion.easeExit; easing.overshoot: root.open ? Motion.overshoot : 0 } }
        CloseButton { onTapped: root.open = false }

        ColumnLayout {
            anchors.fill: parent; anchors.margins: Design.panelPad; spacing: 12
            RowLayout {
                spacing: 12
                Layout.fillWidth: true
                Layout.rightMargin: 48
                Rectangle {
                    width: 46; height: 46; radius: 23
                    color: Design.activeBg
                    Text { anchors.centerIn: parent; text: "☾"; color: Theme.primary
                        font.family: Config.fontFamily; font.pixelSize: 24 }
                }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 1
                    Text { text: "Moon"; color: Design.ink; font.family: Config.fontFamily
                        font.pixelSize: 18; font.bold: true }
                    Text { color: Design.muted; font.family: Config.fontFamily
                        font.pixelSize: 12
                        text: I18n.tr("sua assistente na Sirius")
                            + (root.backendLabel !== "" ? " · " + root.backendLabel : "") }
                }
                Rectangle {
                    width: clearLabel.implicitWidth + 20; height: 30; radius: 15
                    color: clearMa.containsMouse ? Design.surface3 : Design.surface1
                    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                    Text { id: clearLabel; anchors.centerIn: parent
                        text: I18n.tr("Limpar"); color: Design.muted
                        font.family: Config.fontFamily; font.pixelSize: 12 }
                    MouseArea { id: clearMa; anchors.fill: parent; hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.clearChat() }
                }
            }

            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true
                radius: Design.radiusMd; color: Design.inset; clip: true
                Text {
                    anchors.centerIn: parent; width: parent.width - 48
                    visible: root.messages.length === 0
                    horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                    text: I18n.tr("Oi, Rafael. Fala comigo daqui de dentro da shell.")
                    color: Design.muted; font.family: Config.fontFamily; font.pixelSize: 14
                }
                ListView {
                    id: list
                    anchors.fill: parent; anchors.margins: 12
                    spacing: 8; clip: true
                    model: root.messages
                    boundsBehavior: Flickable.StopAtBounds
                    delegate: Item {
                        required property var modelData
                        readonly property bool mine: modelData.role === "user"
                        width: root.implicitWidth - 64
                        height: bubble.height
                        Rectangle {
                            id: bubble
                            width: Math.min(bubbleText.implicitWidth + 24,
                                            (root.implicitWidth - 64) * 0.84)
                            height: bubbleText.contentHeight + 18
                            radius: Design.radiusMd
                            x: parent.mine ? parent.width - width : 0
                            color: parent.mine ? Design.activeBgStrong : Design.surface2
                            Text {
                                id: bubbleText
                                x: 12; y: 9
                                width: parent.width - 24
                                wrapMode: Text.WordWrap
                                text: parent.parent.modelData.text
                                color: Design.ink
                                font.family: Config.fontFamily; font.pixelSize: 14
                            }
                        }
                    }
                }
            }

            RowLayout {
                spacing: 8
                visible: root.typing
                Row {
                    spacing: 4
                    Repeater { model: 3
                        Rectangle { required property int index
                            width: 7; height: 7; radius: 3.5; color: Theme.primary
                            SequentialAnimation on opacity {
                                loops: Animation.Infinite
                                PauseAnimation { duration: index * 180 }
                                NumberAnimation { to: 0.25; duration: 360
                                    easing.type: Easing.InOutSine }
                                NumberAnimation { to: 1; duration: 360
                                    easing.type: Easing.InOutSine }
                                PauseAnimation { duration: (2 - index) * 180 }
                            } } }
                }
                Text { text: I18n.tr("Digitando…"); color: Design.muted
                    font.family: Config.fontFamily; font.pixelSize: 12 }
            }
            Text {
                Layout.fillWidth: true; wrapMode: Text.WordWrap
                visible: root.statusMsg !== ""
                text: root.statusMsg; color: Design.muted
                font.family: Config.fontFamily; font.pixelSize: 12
            }

            RowLayout {
                spacing: 10
                Layout.fillWidth: true
                Layout.maximumWidth: root.implicitWidth - 40
                Rectangle {
                    Layout.fillWidth: true; height: Design.controlH
                    radius: Design.radiusMd; color: Design.inset
                    TextInput {
                        id: input
                        anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
                        verticalAlignment: TextInput.AlignVCenter
                        color: Design.ink; font.family: Config.fontFamily; font.pixelSize: 15
                        onAccepted: { root.send(text); text = "" }
                        Keys.onEscapePressed: root.open = false
                    }
                    Text { anchors.left: parent.left; anchors.leftMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        visible: opacity > 0.01
                        opacity: input.text === "" ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                        text: I18n.tr("Fala comigo…")
                        color: Design.muted; font.family: Config.fontFamily; font.pixelSize: 14 }
                }
                Rectangle {
                    width: Design.controlH; height: Design.controlH; radius: Design.controlH / 2
                    color: sendMa.containsMouse ? Design.activeBgStrong : Design.activeBg
                    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                    scale: sendMa.pressed ? Motion.pressScale : 1
                    Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
                    Text { anchors.centerIn: parent; text: "↑"; color: Theme.primary
                        font.family: Config.fontFamily; font.pixelSize: 20; font.bold: true }
                    MouseArea { id: sendMa; anchors.fill: parent; hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { root.send(input.text); input.text = "" } }
                }
            }
        }
    }
}
