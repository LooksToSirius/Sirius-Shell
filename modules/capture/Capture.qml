import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"
import "../../services"

// Captura de tela da Sirius: tela cheia, regiao com seletor proprio
// (sem slurp), janela ativa, anotacao no satty e gravacao com
// wf-recorder. O trabalho pesado e scripts/capture.py; aqui vive a
// interacao: overlay de selecao, flash, toast com miniatura e acoes.
Item {
    id: root
    property bool selecting: false
    property bool annotateAfter: false
    property bool recordAfterSelect: false
    property var tools: ({})
    property string resolvedDir: ""
    property var toast: null
    property bool recording: false
    onRecordingChanged: {
        SessionState.recording = recording
        Sounds.play(recording ? "x-sirius-record-start"
            : "x-sirius-record-stop")
    }
    property string recordPath: ""
    property int recordSeconds: 0
    readonly property string script: Quickshell.shellDir + "/scripts/capture.py"

    function refreshStatus() {
        statusProc.command = ["python3", script, "status",
            "--dir", Config.captureDir]
        statusProc.running = true
    }
    Component.onCompleted: refreshStatus()

    // toastOpen separa estado visual do dado: ao fechar, o dado fica
    // ate o exit terminar (senao o card esvazia no meio do fade).
    property bool toastOpen: false
    function showToast(data) {
        toast = data; toastOpen = true
        toastHideTimer.stop(); toastTimer.restart()
    }
    function hideToast() {
        toastOpen = false; toastTimer.stop(); toastHideTimer.restart()
    }
    Timer { id: toastTimer; interval: 9000; onTriggered: root.hideToast() }
    Timer { id: toastHideTimer; interval: Math.max(1, Motion.exit)
        onTriggered: if (!root.toastOpen) root.toast = null }

    function flashAndSound() {
        if (Config.captureFlash) {
            flash.opacity = 0.55
            flashFade.restart()
        }
        // Obturador proprio da Sirius, pelo motor de sons (sem
        // processo novo). captureSound continua sendo a chave
        // especifica da captura, alem do perfil geral.
        if (Config.captureSound)
            Sounds.play("screen-capture")
    }

    function runShot(mode, geometry, annotate) {
        if (shotProc.running) return
        shotProc.command = ["python3", script, "shot", "--mode", mode,
            "--geometry", geometry || "", "--dir", Config.captureDir,
            "--format", Config.captureFormat,
            Config.captureCopy ? "--copy" : "--no-copy"]
            .concat(annotate || Config.captureAnnotate ? ["--annotate"] : [])
        // Menu aberto fica aberto e entra no print. A espera e so
        // para o overlay de selecao de regiao sair da frente.
        shotDelay.restart()
    }
    // Espera a saida do overlay de selecao: no elastica o exit e
    // 260ms (o fixo 220 fotografava o overlay ainda sumindo); no
    // desligada nao precisa esperar quase nada. Painel/menu aberto
    // nao fecha: ele faz parte da tela fotografada.
    Timer { id: shotDelay; interval: Math.max(50, Motion.exit + 40)
        onTriggered: shotProc.running = true }
    Process { id: shotProc
        stdout: StdioCollector { onStreamFinished: {
            let r = {}; try { r = JSON.parse(text) } catch (e) {}
            root.refreshStatus()
            if (r.ok) {
                root.flashAndSound()
                root.showToast({ ok: true, path: r.path,
                    copied: r.copied === true,
                    annotateMissing: r.annotateMissing || "",
                    title: I18n.tr("Captura salva") })
            } else {
                root.showToast({ ok: false, path: "",
                    missing: (r.missing || [])[0] || "",
                    title: I18n.tr("Captura falhou"),
                    body: r.error ? I18n.trError(r.error) : I18n.tr("erro desconhecido") })
            }
        } } }
    Process { id: statusProc
        stdout: StdioCollector { onStreamFinished: {
            try {
                const r = JSON.parse(text)
                root.tools = r.tools || {}
                root.resolvedDir = r.dir || ""
            } catch (e) {}
        } } }
    Process { id: actionProc
        stdout: StdioCollector { onStreamFinished: {
            let r = {}; try { r = JSON.parse(text) } catch (e) {}
            root.refreshStatus()
            if (!r.ok)
                root.showToast({ ok: false, path: "",
                    missing: (r.missing || [])[0] || "",
                    title: I18n.tr("Captura falhou"),
                    body: r.error ? I18n.trError(r.error) : I18n.tr("erro desconhecido") })
        } } }
    function runAction(args) {
        actionProc.command = ["python3", script].concat(args)
        actionProc.running = true
    }

    function full() { runShot("full", "", false) }
    function window() { runShot("window", "", false) }
    function annotateFull() { runShot("full", "", true) }
    function region() {
        annotateAfter = false; recordAfterSelect = false
        selecting = true
    }
    function recordRegion() {
        annotateAfter = false; recordAfterSelect = true
        selecting = true
    }
    function cancelSelect() { selecting = false }

    function recordToggle() {
        if (recording) {
            recordProc.signal(2)
            return
        }
        startRecord("")
    }
    function startRecord(geometry) {
        if (recordProc.running) return
        recordSeconds = 0
        recordProc.command = ["python3", script, "record",
            "--dir", Config.captureDir, "--geometry", geometry || ""]
            .concat(Config.captureRecordAudio ? ["--audio"] : [])
        recordProc.running = true
    }
    Timer { interval: 1000; running: root.recording; repeat: true
        onTriggered: root.recordSeconds++ }
    Process { id: recordProc
        stdout: SplitParser { onRead: line => {
            let r = {}; try { r = JSON.parse(line) } catch (e) { return }
            if (r.recording) {
                root.recording = true
                root.recordPath = r.path || ""
            } else {
                root.recording = false
                root.refreshStatus()
                if (r.ok)
                    root.showToast({ ok: true, path: r.path, video: true,
                        copied: false, annotateMissing: "",
                        title: I18n.tr("Gravação salva") })
                else
                    root.showToast({ ok: false, path: "",
                        missing: (r.missing || [])[0] || "",
                        title: I18n.tr("Gravação falhou"),
                        body: r.error ? I18n.trError(r.error) : I18n.tr("erro desconhecido") })
            }
        } }
        onExited: root.recording = false
    }

    // ---- Seletor de regiao (overlay proprio, sem slurp) ----
    PanelWindow {
        id: overlay
        visible: root.selecting
        anchors.top: true; anchors.left: true
        anchors.right: true; anchors.bottom: true
        color: "transparent"; exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "siriusnoblur:capture"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.selecting
            ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        Shortcut { sequence: "Escape"; enabled: root.selecting
            onActivated: root.cancelSelect() }
        Item {
            id: sel
            anchors.fill: parent
            property real x0: 0; property real y0: 0
            property real x1: 0; property real y1: 0
            property bool dragging: false
            readonly property real sx: Math.min(x0, x1)
            readonly property real sy: Math.min(y0, y1)
            readonly property real sw: Math.abs(x1 - x0)
            readonly property real sh: Math.abs(y1 - y0)
            readonly property bool hasSel: dragging && sw >= 2 && sh >= 2
            // Escurece tudo menos a selecao (quatro retangulos).
            Rectangle { anchors.left: parent.left; anchors.right: parent.right
                anchors.top: parent.top
                height: sel.hasSel ? sel.sy : parent.height
                color: Qt.rgba(0, 0, 0, 0.45) }
            Rectangle { anchors.left: parent.left; anchors.right: parent.right
                y: sel.sy + sel.sh
                height: sel.hasSel ? parent.height - y : 0
                color: Qt.rgba(0, 0, 0, 0.45) }
            Rectangle { anchors.left: parent.left; y: sel.sy
                width: sel.hasSel ? sel.sx : 0; height: sel.sh
                color: Qt.rgba(0, 0, 0, 0.45) }
            Rectangle { x: sel.sx + sel.sw; y: sel.sy
                width: sel.hasSel ? parent.width - x : 0; height: sel.sh
                color: Qt.rgba(0, 0, 0, 0.45) }
            Rectangle { visible: sel.hasSel
                x: sel.sx; y: sel.sy; width: sel.sw; height: sel.sh
                color: "transparent"
                border.width: 1; border.color: Theme.primary }
            Rectangle {
                visible: sel.hasSel
                x: Math.max(8, Math.min(sel.sx, parent.width - width - 8))
                y: sel.sy > 44 ? sel.sy - 40 : sel.sy + sel.sh + 8
                width: dimLabel.implicitWidth + 24; height: 32; radius: Design.radiusPill
                color: Theme.panelColor
                Label { id: dimLabel; anchors.centerIn: parent
                    text: Math.round(sel.sw) + " × " + Math.round(sel.sh)
                    font.pixelSize: Design.textSmall; font.weight: Design.weightLabel }
            }
            Rectangle {
                visible: !sel.dragging
                anchors.horizontalCenter: parent.horizontalCenter
                y: 72; width: hintLabel.implicitWidth + 32; height: 40
                radius: Design.radiusLg; color: Theme.panelColor
                Label { id: hintLabel; anchors.centerIn: parent
                    text: I18n.tr("Arraste para selecionar · Esc cancela")
                    font.pixelSize: Design.textBody }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.CrossCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: mouse => {
                    if (mouse.button === Qt.RightButton) {
                        root.cancelSelect(); return
                    }
                    sel.x0 = mouse.x; sel.y0 = mouse.y
                    sel.x1 = mouse.x; sel.y1 = mouse.y
                    sel.dragging = true
                }
                onPositionChanged: mouse => {
                    if (!sel.dragging) return
                    sel.x1 = mouse.x; sel.y1 = mouse.y
                }
                onReleased: mouse => {
                    if (!sel.dragging) return
                    sel.dragging = false
                    if (sel.sw < 4 || sel.sh < 4) return
                    const ox = overlay.screen ? overlay.screen.x : 0
                    const oy = overlay.screen ? overlay.screen.y : 0
                    const geom = Math.round(ox + sel.sx) + ","
                        + Math.round(oy + sel.sy) + " "
                        + Math.round(sel.sw) + "x" + Math.round(sel.sh)
                    root.selecting = false
                    if (root.recordAfterSelect) root.startRecord(geom)
                    else root.runShot("region", geom, root.annotateAfter)
                }
            }
        }
    }

    // ---- Flash de captura ----
    PanelWindow {
        visible: flash.opacity > 0.01
        anchors.top: true; anchors.left: true
        anchors.right: true; anchors.bottom: true
        color: "transparent"; exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "siriusnoblur:capture-flash"
        WlrLayershell.layer: WlrLayer.Overlay
        Rectangle { id: flash; anchors.fill: parent; color: "#ffffff"
            opacity: 0 }
        // Flash e feedback, nao superficie: normal, nao slow (no
        // elastica o slow segurava um veu branco de 620ms na tela).
        NumberAnimation { id: flashFade; target: flash; property: "opacity"
            to: 0; duration: Motion.flash; easing.type: Motion.easeOut }
    }

    // ---- Toast com miniatura e acoes ----
    PanelWindow {
        visible: root.toast !== null || toastCard.opacity > 0.01
        anchors.top: true; anchors.right: true
        margins.top: Config.barPosition === "bottom" ? 16
            : Config.barOpt("thickness") + Config.barOpt("margin") + 12
        margins.right: Design.surfaceSide
        implicitWidth: 380
        implicitHeight: toastCard.implicitHeight
        color: "transparent"; exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: Config.panelBlurActive
            ? "sirius:capture-toast" : "siriusnoblur:capture-toast"
        WlrLayershell.layer: WlrLayer.Overlay
        SiriusSurface {
            id: toastCard
            anchors.fill: parent
            radius: Design.radiusLg
            implicitHeight: toastCol.implicitHeight + 28
            // Entra/sai deslizando da borda (Motion.toastShift ja
            // existia e nao era usado aqui); minimalista so fade,
            // desligada instantaneo.
            opacity: root.toastOpen ? 1 : 0
            transform: Translate {
                x: root.toastOpen ? 0 : Motion.toastShift
                Behavior on x { NumberAnimation {
                    duration: root.toastOpen ? Motion.enter : Motion.exit
                    easing.type: root.toastOpen ? Motion.easeReveal : Motion.easeExit
                    easing.overshoot: root.toastOpen ? Motion.overshoot : 0 } } }
            Behavior on opacity { NumberAnimation {
                duration: root.toastOpen ? Motion.enter : Motion.exit
                easing.type: root.toastOpen ? Motion.easeOut : Motion.easeExit } }
            ColumnLayout {
                id: toastCol
                anchors.fill: parent; anchors.margins: Design.space14; spacing: Design.space10
                RowLayout { Layout.fillWidth: true; spacing: Design.space12
                    Rectangle {
                        Layout.preferredWidth: 96; Layout.preferredHeight: 60
                        radius: Design.radiusSm; color: Design.inset
                        clip: true
                        visible: root.toast && root.toast.ok
                            && !root.toast.video
                        Image {
                            anchors.fill: parent
                            source: root.toast && root.toast.path
                                ? "file://" + root.toast.path : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true; cache: false
                        }
                    }
                    ColumnLayout { Layout.fillWidth: true; spacing: Design.space2
                        Label { text: root.toast ? root.toast.title : ""
                            font.pixelSize: Design.textBodyLg; font.weight: Design.weightLabel
                            elide: Text.ElideRight; Layout.fillWidth: true }
                        Label {
                            text: root.toast && root.toast.ok
                                ? (root.toast.path || "")
                                : (root.toast ? (root.toast.body || "") : "")
                            color: Design.muted; font.pixelSize: Design.textCaption
                            elide: Text.ElideMiddle; Layout.fillWidth: true }
                        Label {
                            visible: root.toast && root.toast.copied
                            text: I18n.tr("Copiada para a área de transferência")
                            color: Design.muted; font.pixelSize: Design.textCaption }
                    }
                    Rectangle { width: 28; height: 28; radius: Design.radiusPill
                        color: closeMa.containsMouse ? Design.surface3
                            : Design.inset
                        Behavior on color { ColorAnimation {
                            duration: Motion.fast; easing.type: Motion.easeOut } }
                        scale: closeMa.pressed ? Motion.pressScale
                            : closeMa.containsMouse ? Motion.hoverScale : 1
                        Behavior on scale { NumberAnimation {
                            duration: closeMa.pressed ? Motion.press : Motion.hover
                            easing.type: Motion.easeSettle } }
                        Label { anchors.centerIn: parent; text: "×"
                            font.pixelSize: Design.textBodyLg }
                        MouseArea { id: closeMa; anchors.fill: parent
                            enabled: root.toastOpen
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.hideToast() }
                    }
                }
                RowLayout { Layout.fillWidth: true; spacing: Design.space8
                    visible: root.toast && (root.toast.ok
                        || root.toast.missing)
                    Rectangle {
                        visible: root.toast && root.toast.ok
                        Layout.fillWidth: true; height: 36
                        radius: Design.radiusMd
                        color: openMa.containsMouse ? Design.surface3 : Design.surface2
                        Behavior on color { ColorAnimation {
                            duration: Motion.fast; easing.type: Motion.easeOut } }
                        scale: openMa.pressed ? Motion.rowPressScale : 1
                        Behavior on scale { NumberAnimation {
                            duration: Motion.press; easing.type: Motion.easeSettle } }
                        Label { anchors.centerIn: parent
                            text: I18n.tr("Abrir"); font.pixelSize: Design.textSmall }
                        MouseArea { id: openMa; anchors.fill: parent
                            enabled: root.toastOpen; hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.runAction(["open", "--file",
                                    root.toast.path])
                                root.hideToast()
                            } }
                    }
                    Rectangle {
                        visible: root.toast && root.toast.ok
                            && !root.toast.video
                            && root.tools["satty"] === true
                        Layout.fillWidth: true; height: 36
                        radius: Design.radiusMd
                        color: annotateMa.containsMouse ? Design.activeBgStrong : Design.activeBg
                        Behavior on color { ColorAnimation {
                            duration: Motion.fast; easing.type: Motion.easeOut } }
                        scale: annotateMa.pressed ? Motion.rowPressScale : 1
                        Behavior on scale { NumberAnimation {
                            duration: Motion.press; easing.type: Motion.easeSettle } }
                        Label { anchors.centerIn: parent
                            text: I18n.tr("Anotar"); font.pixelSize: Design.textSmall }
                        MouseArea { id: annotateMa; anchors.fill: parent
                            enabled: root.toastOpen; hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.runAction(["annotate", "--file",
                                    root.toast.path])
                                root.hideToast()
                            } }
                    }
                    Rectangle {
                        visible: root.toast && root.toast.ok
                            && !root.toast.video
                            && root.tools["satty"] !== true
                        Layout.fillWidth: true; height: 36
                        radius: Design.radiusMd
                        color: sattyMa.containsMouse ? Design.surface3 : Design.surface2
                        Behavior on color { ColorAnimation {
                            duration: Motion.fast; easing.type: Motion.easeOut } }
                        scale: sattyMa.pressed ? Motion.rowPressScale : 1
                        Behavior on scale { NumberAnimation {
                            duration: Motion.press; easing.type: Motion.easeSettle } }
                        Label { anchors.centerIn: parent
                            text: I18n.tr("Instalar satty")
                            font.pixelSize: Design.textSmall }
                        MouseArea { id: sattyMa; anchors.fill: parent
                            enabled: root.toastOpen; hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.runAction(["install", "--tool", "satty"])
                                root.hideToast()
                            } }
                    }
                    Rectangle {
                        visible: root.toast && !root.toast.ok
                            && root.toast.missing
                        Layout.fillWidth: true; height: 36
                        radius: Design.radiusMd
                        color: installMa.containsMouse ? Design.activeBgStrong : Design.activeBg
                        Behavior on color { ColorAnimation {
                            duration: Motion.fast; easing.type: Motion.easeOut } }
                        scale: installMa.pressed ? Motion.rowPressScale : 1
                        Behavior on scale { NumberAnimation {
                            duration: Motion.press; easing.type: Motion.easeSettle } }
                        Label { anchors.centerIn: parent
                            text: I18n.tr("Instalar") + " "
                                + (root.toast ? root.toast.missing : "")
                            font.pixelSize: Design.textSmall }
                        MouseArea { id: installMa; anchors.fill: parent
                            enabled: root.toastOpen
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.runAction(["install", "--tool",
                                    root.toast.missing])
                                root.hideToast()
                            } }
                    }
                }
            }
        }
    }
}
