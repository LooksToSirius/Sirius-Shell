import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pam
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import "../../theme"
import "../../config"
import "../../services"
import "../../components"

// Lockscreen da Sirius: WlSessionLock + PAM (config "login").
// IPC "lock" trava; destravar so com senha via PAM. Sem modo de
// teste/preview: qualquer IPC que destrave sem senha e furo de
// seguranca (qualquer processo do usuario chamaria).
Scope {
    id: root
    property string password: ""
    property string status: ""
    property int failedAttempts: 0

    // Reload da shell destroi o WlSessionLock; sem registro, a
    // instancia nova nasce destravada e o compositor segura a
    // sessao na tela de lock crashado. O flag (com boot id, pra
    // nao travar login novo) faz a instancia nova retravar.
    function markLocked() { Quickshell.execDetached(["python3",
        Quickshell.shellDir + "/scripts/lock-state.py", "set"]) }
    function markUnlocked() { Quickshell.execDetached(["python3",
        Quickshell.shellDir + "/scripts/lock-state.py", "clear"]) }
    function lock() { Sounds.play("desktop-screen-lock"); markLocked()
        sessionLock.locked = true; SessionState.locked = true }
    function unlock() { pam.abort(); password = ""; status = ""
        markUnlocked()
        sessionLock.locked = false; SessionState.locked = false
        Sounds.play("x-sirius-unlock") }
    function submit() { if (password.length) pam.start() }

    Process {
        id: restoreCheck
        command: ["python3", Quickshell.shellDir
            + "/scripts/lock-state.py", "check"]
        onExited: code => {
            if (code !== 0) return
            SessionState.locked = true
            sessionLock.locked = true
            restoreRetry.tries = 0
            restoreRetry.start()
        }
    }
    // O manager antigo pode ainda estar morrendo quando a
    // instancia nova pede o lock; repete ate o compositor
    // confirmar (secure) ou desistir sem travar a shell.
    Timer {
        id: restoreRetry
        property int tries: 0
        interval: 500; repeat: true
        onTriggered: {
            if (sessionLock.secure || ++tries > 20) { stop(); return }
            sessionLock.locked = false
            Qt.callLater(() => { sessionLock.locked = true })
        }
    }
    Component.onCompleted: restoreCheck.running = true


    PamContext {
        id: pam
        config: "login"
        onPamMessage: if (responseRequired) respond(root.password)
        onCompleted: result => {
            if (result === PamResult.Success) root.unlock()
            else { root.status = I18n.tr("Senha incorreta"); root.password = ""; root.failedAttempts++
                Sounds.play("dialog-error") }
        }
        onError: error => { root.status = I18n.tr("Erro de autenticação"); root.password = ""; root.failedAttempts++ }
    }

    IpcHandler {
        target: "sirius-lock"
        function lock(): void { root.lock() }
    }

    component LockContent: Item {
        id: content
        property bool entered: false
        // Entrada coreografada: relogio, data e cartao em sequencia
        // com os tokens de entrada; seguranca e PAM intocados.
        property real enterProgress: 0
        Component.onCompleted: { entered = true; enterAnim.start() }
        NumberAnimation {
            id: enterAnim
            target: content; property: "enterProgress"
            from: 0; to: 1
            duration: Motion.slow + Motion.stagger * 4
            easing.type: Motion.easeOut
        }
        function blockOpacity(step) {
            const span = Motion.slow / Math.max(1, Motion.slow + Motion.stagger * 4)
            const start = step * Motion.stagger * 2
                / Math.max(1, Motion.slow + Motion.stagger * 4)
            return Math.max(0, Math.min(1, (enterProgress - start) / span))
        }
        Image {
            anchors.fill: parent
            source: Wallpaper.current ? "file://" + Wallpaper.current : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            // Blur 0.7 apaga o detalhe: decodificar em resolucao
            // nativa e blurMax 64 sobre tela cheia e desperdicio
            // de CPU/memoria no Jaguar. 1/4 da largura, mesmo crop.
            sourceSize.width: Math.max(1, parent.width / 4)
            opacity: content.entered ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.slow; easing.type: Motion.easeOut } }
            layer.enabled: true
            layer.effect: MultiEffect { blurEnabled: true; blur: 0.7; blurMax: 64 }
        }
        Rectangle { anchors.fill: parent; color: Theme.scrim
            opacity: content.entered ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.slow; easing.type: Motion.easeOut } } }
        SystemClock { id: clock; precision: SystemClock.Minutes }
        Column {
            anchors.centerIn: parent; width: 420; spacing: Design.space16
            transform: Translate { id: shakeShift }
            Connections {
                target: root
                function onFailedAttemptsChanged() {
                    if (Motion.style === "desligada" || Motion.style === "minimalista") return
                    shakeAnim.restart()
                }
            }
            SequentialAnimation {
                id: shakeAnim
                NumberAnimation { target: shakeShift; property: "x"; to: -10
                    duration: Motion.press; easing.type: Motion.easeExit }
                NumberAnimation { target: shakeShift; property: "x"; to: 8
                    duration: Motion.hover; easing.type: Motion.easeSettle }
                NumberAnimation { target: shakeShift; property: "x"; to: -5
                    duration: Motion.hover; easing.type: Motion.easeSettle }
                NumberAnimation { target: shakeShift; property: "x"; to: 0
                    duration: Motion.hover; easing.type: Motion.easeSettle }
            }
            Label {
                width: 420; height: 110; horizontalAlignment: Text.AlignHCenter
                opacity: content.blockOpacity(0)
                scale: Motion.revealScale + (1 - Motion.revealScale) * content.blockOpacity(0)
                transform: Translate { y: Motion.revealShift * (1 - content.blockOpacity(0)) }
                text: Qt.formatTime(clock.date, "HH:mm")
                font.pixelSize: Design.textLockClock; font.weight: Font.Light; color: Design.ink
                tabular: true
            }
            Label {
                width: 420; height: 24; horizontalAlignment: Text.AlignHCenter
                opacity: content.blockOpacity(1)
                transform: Translate { y: Motion.revealShift * (1 - content.blockOpacity(1)) }
                text: I18n.dateString(clock.date)
                font.pixelSize: Design.textSmall; color: Design.muted
            }
            Item { width: 1; height: 18 }
            Rectangle {
                x: 40; width: 340; height: 300; radius: Design.radiusXl; color: Theme.panelColor
                opacity: content.blockOpacity(2)
                scale: Motion.revealScale + (1 - Motion.revealScale) * content.blockOpacity(2)
                transform: Translate { y: -Motion.revealShift * (1 - content.blockOpacity(2)) }
                border.width: 1; border.color: Design.hairline
                ColumnLayout {
                    anchors.centerIn: parent; width: 260; spacing: Design.space12
                    Item {
                        Layout.alignment: Qt.AlignHCenter
                        width: 88; height: 88
                        Image {
                            anchors.fill: parent
                            source: "file://" + Quickshell.env("HOME") + "/.face.jpg"
                            sourceSize: Qt.size(176, 176)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            layer.enabled: true
                            layer.smooth: true
                            layer.effect: MultiEffect { maskEnabled: true; maskSource: mask }
                        }
                        Item { id: mask; width: 88; height: 88; layer.enabled: true; visible: false
                            Rectangle { anchors.fill: parent; radius: Design.radiusPill; color: "white" } }
                    }
                    Label { Layout.alignment: Qt.AlignHCenter; text: "LooksToSirius"; font.pixelSize: Design.textTitleLg; color: Design.ink }
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        width: 250; height: 44; radius: Design.radiusPill; color: Design.surface2
                        TextInput {
                            id: input
                            anchors.fill: parent; anchors.margins: Design.space14
                            echoMode: TextInput.Password
                            color: Design.ink; font.family: Config.fontFamily
                    font.pixelSize: Design.textBodyLg
                            horizontalAlignment: TextInput.AlignHCenter
                            text: root.password
                            onTextChanged: root.password = text
                            onAccepted: root.submit()
                            Component.onCompleted: forceActiveFocus()
                        }
                        Label {
                            anchors.centerIn: parent; visible: opacity > 0.01
                            opacity: !input.text ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
                            text: I18n.tr("Senha"); color: Design.muted; font.pixelSize: Design.textBody
                        }
                    }
                    Label { Layout.alignment: Qt.AlignHCenter; text: root.status; color: Theme.error; font.pixelSize: Design.textSmall
                        opacity: root.status.length > 0 ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Motion.content; easing.type: Motion.easeOut } } }
                }
            }
        }
        Row {
            anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.margins: Design.space24; spacing: Design.space10
            opacity: content.entered ? 1 : 0
            transform: Translate { y: content.entered ? 0 : -Motion.revealShift
                Behavior on y { SequentialAnimation {
                    PauseAnimation { duration: Motion.stagger * 2 }
                    NumberAnimation { duration: Motion.slow; easing.type: Motion.easeReveal
                        easing.overshoot: Motion.overshoot } } } }
            Behavior on opacity { SequentialAnimation {
                PauseAnimation { duration: Motion.stagger * 2 }
                NumberAnimation { duration: Motion.slow; easing.type: Motion.easeOut } } }
            Repeater {
                model: [["\uf186", ["python3", Quickshell.shellDir + "/scripts/power.py", "suspend"]], ["\uf021", ["python3", Quickshell.shellDir + "/scripts/power.py", "reboot"]], ["\uf011", ["python3", Quickshell.shellDir + "/scripts/power.py", "poweroff"]]]
                Rectangle {
                    width: 42; height: 42; radius: Design.radiusPill
                    border.width: 1; border.color: Design.hairline
                    color: powerMa.containsMouse ? Design.surface3 : Theme.panelColor
                    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                    scale: powerMa.pressed ? Motion.pressScale
                        : powerMa.containsMouse ? Motion.hoverScale : 1
                    Behavior on scale { NumberAnimation { duration: powerMa.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeSettle } }
                    Icon { anchors.centerIn: parent; glyph: modelData[0] }
                    MouseArea { id: powerMa; anchors.fill: parent; hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Quickshell.execDetached(modelData[1]) }
                }
            }
        }
    }

    WlSessionLock {
        id: sessionLock
        locked: false
        WlSessionLockSurface {
            color: Theme.background
            LockContent { anchors.fill: parent }
        }
    }

}
