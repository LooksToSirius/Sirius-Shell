import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"
import "../../services"

// Boas-vindas / configuracao inicial da Sirius (primeira execucao e
// Configuracoes -> Sistema -> Boas-vindas). Nao e um instalador: cada
// escolha aplica na hora pelos mesmos setters das configuracoes, com
// os valores atuais pre-selecionados. Concluir ou pular grava
// welcomeDone=true; fechar no X so dispensa nesta sessao e ele volta
// na proxima subida. Esc nao conclui nem fecha sozinho.
PanelWindow {
    id: root
    property bool open: false
    property bool enteredOnce: false
    property bool dismissed: false
    property int step: 0
    readonly property int stepCount: 8
    signal openSettingsRequested()

    visible: open || panel.opacity > 0.01
    anchors.top: true; anchors.left: true
    margins.top: 64
    margins.left: Math.max(12, ((root.screen ? root.screen.width : 1920) - implicitWidth) / 2)
    implicitWidth: 940
    // Altura por passo: o painel acompanha o conteudo em vez de
    // deixar metade vazia nos passos curtos (auditoria, item 16).
    implicitHeight: [620, 660, 680, 700, 800, 650, 630, 690][step]
    Behavior on implicitHeight { NumberAnimation {
        duration: Motion.content; easing.type: Motion.easeSettle } }
    color: "transparent"; exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: Config.panelBlur ? "sirius:welcome" : "siriusnoblur:welcome"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    // Sem clique-fora pra fechar: so concluir, pular ou X.
    Shortcut { sequence: "Return"; enabled: root.open
        onActivated: root.next() }
    Shortcut { sequence: "Enter"; enabled: root.open
        onActivated: root.next() }

    function show(stepIndex) {
        step = Math.max(0, Math.min(stepCount - 1, stepIndex || 0))
        open = true
        termProc.running = true; infoProc.running = true
    }
    function toggle() { if (open) dismiss(); else show(0) }
    function dismiss() { dismissed = true; open = false }
    function finish(openSettings) {
        Config.set("welcomeDone", true)
        open = false
        if (openSettings) openSettingsRequested()
    }
    function next() {
        if (step < stepCount - 1) step++
        else finish(false)
    }
    function back() { if (step > 0) step-- }
    onOpenChanged: if (open) enteredOnce = true
    onStepChanged: {
        flick.contentY = 0
        // Resumo honesto: reler instalados ao entrar, pra pegar
        // instalacao feita fora (pacman no Kitty) durante o passo 4.
        if (step === stepCount - 1) {
            termProc.running = true; infoProc.running = true
        }
    }

    // Primeira execucao: sem settings.json ou sem welcomeDone, abre
    // sozinho uma vez por sessao, depois que o Config carregou (pra
    // pre-selecionar os valores reais, nao os padroes).
    Timer { id: autoTimer; interval: 700
        onTriggered: if (!Config.welcomeDone && !root.dismissed && !root.open)
            root.show(0) }
    Connections { target: Config
        function onLoadedChanged() { if (Config.loaded) autoTimer.restart() } }
    Component.onCompleted: if (Config.loaded) autoTimer.restart()

    // ---- dados vivos (mesmos caminhos das configuracoes) ----
    property var termData: ({ emulators: [] })
    property var sysInfo: ({})
    property string termBusy: ""
    property string termPending: ""
    property string termMsg: ""
    property string browserBusy: ""
    property string browserMsg: ""
    Process { id: termProc
        command: ["python3", Quickshell.shellDir + "/scripts/terminal.py", "catalog"]
        stdout: StdioCollector { onStreamFinished: {
            try { root.termData = JSON.parse(text) } catch(e) {} } } }
    Process { id: infoProc
        command: ["python3", Quickshell.shellDir + "/scripts/system.py", "info"]
        stdout: StdioCollector { onStreamFinished: {
            try { root.sysInfo = JSON.parse(text) } catch(e) {} } } }
    Process { id: termInstallProc
        stdout: StdioCollector { onStreamFinished: {
            let r = {}
            try { r = JSON.parse(text) } catch(e) {}
            root.termBusy = ""
            if (r.ok) {
                root.termMsg = r.pacman
                    ? I18n.tr("Abri o Kitty com o pacman — digite sua senha lá e depois volte aqui.")
                    : I18n.tr("Pronto.")
                const p = root.termPending
                if (p.startsWith("emudefault:")) {
                    const parts = p.split(":")
                    Config.set("sysTermEmulator", parts[1])
                    Config.set("sysDefaultTerminal", parts[2])
                }
            } else root.termMsg = I18n.tr("Falhou: ") + (r.error || "?")
            root.termPending = ""
            termProc.running = true } } }
    function termRun(args, busyId, pending) {
        if (termBusy !== "") return
        termBusy = busyId; termMsg = ""; termPending = pending || ""
        termInstallProc.command = ["python3",
            Quickshell.shellDir + "/scripts/terminal.py"].concat(args)
        termInstallProc.running = true }
    Process { id: browserInstallProc
        stdout: StdioCollector { onStreamFinished: {
            let r = {}
            try { r = JSON.parse(text) } catch(e) {}
            root.browserBusy = ""
            root.browserMsg = r.ok
                ? (r.pacman
                    ? I18n.tr("Abri o Kitty com o pacman — digite sua senha lá e depois volte aqui.")
                    : I18n.tr("Pronto."))
                : (r.error || "")
            infoProc.running = true } } }
    function browserInstall(bid) {
        if (browserBusy !== "") return
        browserBusy = bid; browserMsg = ""
        browserInstallProc.command = ["python3",
            Quickshell.shellDir + "/scripts/system.py", "browser-install", bid]
        browserInstallProc.running = true }

    readonly property var keyboardLayouts: [
        {id:"sistema",name:I18n.tr("Sistema (Hyprland)")},
        {id:"br:abnt2",name:I18n.tr("Português (Brasil) ABNT2")},
        {id:"br:",name:I18n.tr("Português (Brasil)")},
        {id:"us:",name:I18n.tr("Inglês (EUA)")},
        {id:"us:intl",name:I18n.tr("Inglês (EUA, internacional)")},
        {id:"gb:",name:I18n.tr("Inglês (Reino Unido)")},
        {id:"es:",name:I18n.tr("Espanhol")},
        {id:"latam:",name:I18n.tr("Espanhol (América Latina)")},
        {id:"fr:",name:I18n.tr("Francês")},
        {id:"de:",name:I18n.tr("Alemão")},
        {id:"jp:",name:I18n.tr("Japonês")},
        {id:"cn:",name:I18n.tr("Chinês")},
        {id:"pt:",name:I18n.tr("Português (Portugal)")} ]
    function keyboardLayoutId() {
        return Config.sysKeyboardLayout === "sistema" ? "sistema"
            : Config.sysKeyboardLayout + ":" + Config.sysKeyboardVariant }
    function nameOf(list, id) {
        for (const item of list) if (item.id === id) return item.name
        return id }
    function terminalName() {
        for (const e of (termData.emulators || []))
            if (Config.sysTermEmulator === e.id
                    || Config.sysDefaultTerminal === e.desktop) return e.name
        return Config.sysDefaultTerminal.replace(".desktop", "") }
    // Resumo honesto: so nomeia o que a deteccao do passo 4 achou
    // instalado. Padrao configurado mas ausente nao vira promessa.
    function terminalSummary() {
        const emus = termData.emulators || []
        if (emus.length === 0) return I18n.tr("Carregando…")
        const installed = emus.filter(e => e.installed)
        if (installed.length === 0)
            return I18n.tr("Nenhum encontrado — dá pra instalar no passo do terminal ou em Configurações")
        for (const e of installed)
            if (Config.sysTermEmulator === e.id
                    || Config.sysDefaultTerminal === e.desktop) return e.name
        return terminalName() + " · " + I18n.tr("Não instalado")
            + " · " + I18n.tr("instalado: ")
            + installed.map(e => e.name).join(", ")
    }
    // Navegador ausente some do resumo (o passo 4 ja mostrou o
    // botao de instalar); nenhum instalado, o resumo diz isso.
    function browsersSummary() {
        const browsers = sysInfo.browsers
        if (!browsers) return I18n.tr("Carregando…")
        const parts = []
        if (browsers.firefox)
            parts.push("Firefox " + onOff(Config.sysFirefoxDynamic))
        if (browsers.zen)
            parts.push("Zen " + onOff(Config.sysZenDynamic))
        if (browsers.chromium)
            parts.push("Chromium " + onOff(Config.sysChromiumDynamic))
        if (parts.length === 0)
            return I18n.tr("Nenhum navegador instalado")
        return parts.join(" · ")
    }
    function onOff(v) { return v ? I18n.tr("Ligado") : I18n.tr("Desligado") }

    readonly property var stepTitles: [
        I18n.tr("Boas-vindas"), I18n.tr("Aparência"), I18n.tr("Barra"),
        "Dock", I18n.tr("Terminal e aplicativos"),
        I18n.tr("Teclado e atalhos"), "Moon", I18n.tr("Resumo")]

    // ================= componentes da casa =================
    component Card: Rectangle {
        default property alias items: cardCol.data
        Layout.fillWidth: true; radius: Design.radiusLg; color: Design.surface1
        border.width: 1; border.color: Design.hairline
        implicitHeight: cardCol.implicitHeight + 36
        ColumnLayout { id: cardCol; anchors.fill: parent
            anchors.margins: 18; spacing: 14 }
    }
    component Explain: Label {
        font.pixelSize: 13; color: Theme.textVariant; lineHeight: 1.35
        wrapMode: Text.WordWrap; Layout.fillWidth: true
    }
    component ChoiceRow: ColumnLayout {
        id: choice
        property string title: ""; property var model: []
        property string current: ""
        signal selected(string id)
        Layout.fillWidth: true; spacing: 8
        Label { text: choice.title; visible: text !== ""
            font.pixelSize: 13; font.weight: Font.Medium }
        Flow { Layout.fillWidth: true; spacing: 8
            Repeater { model: choice.model
                Rectangle { required property var modelData
                    readonly property bool selected: choice.current === modelData.id
                    width: chipLabel.implicitWidth + 28; height: 36; radius: 18
                    color: selected ? Theme.primary
                        : chipHover.hovered ? Design.veil(0.12) : Design.veil(0.06)
                    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                    scale: chipMa.pressed ? Motion.pressScale
                        : chipHover.hovered ? Motion.hoverScale : 1
                    Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                    HoverHandler { id: chipHover }
                    Label { id: chipLabel; anchors.centerIn: parent
                        text: modelData.name; font.pixelSize: 12
                        font.weight: parent.selected ? Font.Bold : Font.Normal
                        color: parent.selected ? Theme.onPrimaryColor : Design.ink }
                    MouseArea { id: chipMa; anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor; preventStealing: true
                        onClicked: choice.selected(modelData.id) } } } }
    }
    component ToggleRow: Item {
        id: trow
        property string title: ""; property string sub: ""
        property bool on: false
        signal tapped()
        Layout.fillWidth: true
        implicitHeight: trowLayout.implicitHeight
        scale: trowMa.pressed ? Motion.rowPressScale : 1
        Behavior on scale { NumberAnimation { duration: Motion.press; easing.type: Motion.easeSettle } }
        RowLayout { id: trowLayout; anchors.fill: parent; spacing: 12
            ColumnLayout { Layout.fillWidth: true; spacing: 1
                Label { text: trow.title; font.pixelSize: 13
                    font.weight: Font.Medium; Layout.fillWidth: true }
                Label { text: trow.sub; visible: text !== ""
                    font.pixelSize: 11; color: Theme.textVariant
                    Layout.fillWidth: true; wrapMode: Text.WordWrap } }
            Rectangle { width: 46; height: 26; radius: 13
                Layout.alignment: Qt.AlignVCenter
                color: trow.on ? Theme.primary : Design.veil(0.14)
                Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                Rectangle { width: 20; height: 20; radius: 10
                    color: trow.on ? Theme.onPrimaryColor : Theme.textColor
                    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                    anchors.verticalCenter: parent.verticalCenter; x: 3
                    transform: Translate { x: trow.on ? 20 : 0
                        Behavior on x { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } } } } } }
        MouseArea { id: trowMa; anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: trow.tapped() }
    }
    component SliderRow: ColumnLayout {
        id: sliderRow
        property string title: ""; property real value: 0
        property real min: 0; property real max: 1; property real step: 0.01
        property int decimals: 2
        signal changed(real v)
        Layout.fillWidth: true; spacing: 6
        RowLayout { Layout.fillWidth: true
            Label { text: sliderRow.title; font.pixelSize: 13; Layout.fillWidth: true }
            Label { text: sliderRow.value.toFixed(sliderRow.decimals)
                font.pixelSize: 12; color: Theme.textVariant } }
        Item { id: track; Layout.fillWidth: true; height: 24
            readonly property real frac: Math.max(0, Math.min(1,
                (sliderRow.value - sliderRow.min)
                / Math.max(0.0001, sliderRow.max - sliderRow.min)))
            Rectangle { anchors.verticalCenter: parent.verticalCenter
                x: 9; width: parent.width - 18; height: 6; radius: 3
                color: Design.veil(sliderMa.containsMouse || sliderMa.pressed ? 0.16 : 0.10)
                Rectangle { height: parent.height; radius: 3; color: Theme.primary
                    width: Math.max(height, parent.width * track.frac) } }
            Rectangle { width: 18; height: 18; radius: 9
                anchors.verticalCenter: parent.verticalCenter
                x: track.frac * (parent.width - 18)
                color: Design.ink; border.width: 1; border.color: Design.hairline
                scale: sliderMa.pressed ? 1.25 : sliderMa.containsMouse ? 1.12 : 1
                Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
                Rectangle { anchors.centerIn: parent; width: 6; height: 6
                    radius: 3; color: Theme.primary } }
            MouseArea { id: sliderMa; anchors.fill: parent; hoverEnabled: true
                cursorShape: Qt.PointingHandCursor; preventStealing: true
                function apply(mx) {
                    const p = sliderRow
                    const usable = Math.max(1, width - 18)
                    let v = p.min + Math.max(0, Math.min(1, (mx - 9) / usable))
                        * (p.max - p.min)
                    v = Math.round(v / p.step) * p.step
                    p.changed(Math.max(p.min, Math.min(p.max, v)))
                }
                onPressed: mouse => apply(mouse.x)
                onPositionChanged: mouse => { if (pressed) apply(mouse.x) } } }
    }
    component NavButton: Rectangle {
        id: navBtn
        property string text: ""; property bool primary: false
        property bool enabledBtn: true
        signal tapped()
        width: navLabel.implicitWidth + 34; height: 42; radius: 21
        opacity: enabledBtn ? 1 : 0.4
        color: primary ? Theme.primary
            : navMa.containsMouse && enabledBtn ? Design.veil(0.12) : Design.veil(0.07)
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        scale: navMa.pressed && enabledBtn ? Motion.pressScale
            : navMa.containsMouse && enabledBtn ? Motion.hoverScale : 1
        Behavior on scale { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeSettle } }
        Label { id: navLabel; anchors.centerIn: parent; text: navBtn.text
            font.pixelSize: 13; font.weight: Font.Medium
            color: navBtn.primary ? Theme.onPrimaryColor : Design.ink }
        MouseArea { id: navMa; anchors.fill: parent; hoverEnabled: true
            cursorShape: Qt.PointingHandCursor; preventStealing: true
            onClicked: if (navBtn.enabledBtn) navBtn.tapped() }
    }
    component SummaryRow: RowLayout {
        property string label: ""; property string value: ""
        Layout.fillWidth: true; spacing: 12
        Label { text: parent.label; font.pixelSize: 13
            color: Theme.textVariant; Layout.preferredWidth: 220 }
        Label { text: parent.value; font.pixelSize: 13
            font.weight: Font.Medium; Layout.fillWidth: true
            elide: Text.ElideRight }
    }

    // ---- previa esquematica da barra (desenho QML, nao screenshot) ----
    component BarPreview: Rectangle {
        id: bp
        property string styleId: Config.barStyle
        readonly property bool strip: ["solida", "macos", "gnome"].includes(styleId)
        readonly property bool bare: ["minimalista", "transparente"].includes(styleId)
        Layout.fillWidth: true; height: 88; radius: Design.radiusMd
        color: Design.inset; clip: true
        // fundo em faixa continua nos estilos de faixa
        Rectangle { visible: bp.strip
            anchors.top: parent.top; anchors.left: parent.left
            anchors.right: parent.right
            height: bp.styleId === "macos" ? 26 : 34
            color: Design.veil(0.10) }
        RowLayout { anchors.fill: parent; anchors.margins: 10; spacing: 8
            // esquerda: logo + workspaces
            Rectangle { radius: bp.styleId === "ilhas" ? 17
                    : bp.strip || bp.bare ? 8 : 14
                color: bp.bare ? "transparent" : Design.veil(0.10)
                implicitWidth: leftRow.implicitWidth + 20
                implicitHeight: bp.styleId === "macos" ? 22 : 34
                Layout.alignment: Qt.AlignVCenter
                Row { id: leftRow; anchors.centerIn: parent; spacing: 6
                    Image { source: Config.logoSource(Config.logoDistro)
                        width: 14; height: 14; sourceSize.width: 28
                        fillMode: Image.PreserveAspectFit
                        anchors.verticalCenter: parent.verticalCenter }
                    Repeater { model: 5
                        Rectangle { required property int index
                            width: index === 0 ? 18 : 8; height: 8; radius: 4
                            anchors.verticalCenter: parent.verticalCenter
                            color: index === 0 ? Theme.primary : Design.veil(0.25) } } } }
            Item { Layout.fillWidth: true }
            // centro: analisador (ou relogio no GNOME)
            Rectangle { radius: bp.styleId === "ilhas" ? 17
                    : bp.strip || bp.bare ? 8 : 14
                color: bp.bare ? "transparent"
                    : bp.styleId === "capsulas" ? "#030308" : Design.veil(0.10)
                implicitWidth: 150
                implicitHeight: bp.styleId === "macos" ? 22 : 34
                Layout.alignment: Qt.AlignVCenter
                Row { anchors.centerIn: parent; spacing: 3
                    visible: Config.analyzerEnabled && bp.styleId !== "gnome"
                    Repeater { model: [8, 14, 20, 12, 24, 16, 10, 18, 22, 13, 9, 15]
                        Rectangle { required property int modelData
                            required property int index
                            width: 5; height: modelData; radius: 2
                            anchors.verticalCenter: parent.verticalCenter
                            color: index < 4 ? "#00d5ff"
                                : index < 8 ? "#6a00ff" : "#ff5a00" } } }
                Label { anchors.centerIn: parent
                    visible: !Config.analyzerEnabled || bp.styleId === "gnome"
                    text: "12:00"; font.pixelSize: 12; color: Design.ink } }
            Item { Layout.fillWidth: true }
            // direita: bandeja + relogio
            Rectangle { radius: bp.styleId === "ilhas" ? 17
                    : bp.strip || bp.bare ? 8 : 14
                color: bp.bare ? "transparent" : Design.veil(0.10)
                implicitWidth: rightRow.implicitWidth + 20
                implicitHeight: bp.styleId === "macos" ? 22 : 34
                Layout.alignment: Qt.AlignVCenter
                Row { id: rightRow; anchors.centerIn: parent; spacing: 8
                    Icon { glyph: "\uf1eb"; font.pixelSize: 12
                        color: Design.muted
                        anchors.verticalCenter: parent.verticalCenter }
                    Icon { glyph: "\uf028"; font.pixelSize: 12
                        color: Design.muted
                        anchors.verticalCenter: parent.verticalCenter }
                    Label { text: "12:00"; font.pixelSize: 12
                        anchors.verticalCenter: parent.verticalCenter } } } }
    }
    // ---- previa esquematica da dock ----
    component DockPreview: Rectangle {
        id: dp
        property string styleId: Config.dockStyle
        readonly property bool vertical: styleId === "esquerda" || styleId === "direita"
        Layout.fillWidth: true; height: 116; radius: Design.radiusMd
        color: Design.inset; clip: true
        Rectangle { id: dockBody
            radius: dp.styleId === "windows" || dp.vertical ? 0
                : dp.styleId === "mac" ? 22 : 16
            color: dp.styleId === "transparente" ? "transparent" : Design.veil(0.10)
            width: dp.styleId === "windows" ? parent.width
                : dp.vertical ? 52 : iconRow.implicitWidth + 28
            height: dp.vertical ? parent.height
                : dp.styleId === "windows" ? 44 : 62
            anchors.bottom: parent.bottom
            anchors.left: dp.styleId === "esquerda" ? parent.left : undefined
            anchors.right: dp.styleId === "direita" ? parent.right : undefined
            anchors.horizontalCenter: dp.vertical ? undefined : parent.horizontalCenter
            anchors.bottomMargin: dp.styleId === "windows" || dp.vertical ? 0 : 10
            Row { id: iconRow; anchors.centerIn: parent; spacing: 8
                visible: !dp.vertical
                Repeater { model: ["\uf07b", "\uf0ac", "\uf120", "\uf001", "\uf121", "\uf013"]
                    Column { required property string modelData
                        required property int index
                        spacing: 2
                        Rectangle { width: dp.styleId === "mac"
                                ? [34, 40, 46, 40, 34, 30][index] : 34
                            height: width; radius: 10
                            anchors.horizontalCenter: parent.horizontalCenter
                            color: index === 2 ? Theme.primary : Design.veil(0.16)
                            Icon { anchors.centerIn: parent
                                glyph: parent.parent.modelData
                                font.pixelSize: 15
                                color: parent.parent.index === 2
                                    ? Theme.onPrimaryColor : Design.ink } }
                        Rectangle { width: 4; height: 4; radius: 2
                            anchors.horizontalCenter: parent.horizontalCenter
                            color: Theme.primary
                            visible: index === 2 || index === 0 } } } }
            Column { anchors.centerIn: parent; spacing: 8
                visible: dp.vertical
                Repeater { model: ["\uf07b", "\uf0ac", "\uf120", "\uf001"]
                    Rectangle { required property string modelData
                        required property int index
                        width: 34; height: 34; radius: 10
                        color: index === 2 ? Theme.primary : Design.veil(0.16)
                        Icon { anchors.centerIn: parent
                            glyph: parent.modelData; font.pixelSize: 15
                            color: parent.index === 2
                                ? Theme.onPrimaryColor : Design.ink } } } } }
        Label { anchors.centerIn: parent
            visible: !Config.dockEnabled
            text: I18n.tr("Dock desligada"); font.pixelSize: 13
            color: Theme.textVariant }
        Rectangle { anchors.fill: parent; color: Design.inset
            opacity: Config.dockEnabled ? 0 : 0.55
            Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeOut } } }
    }

    Rectangle {
        id: panel
        anchors.fill: parent; radius: Config.panelRadius; color: Theme.panelColor
        opacity: root.open ? 1 : 0
        scale: root.open ? 1 : (root.enteredOnce ? Motion.exitScale : Motion.revealScale)
        transformOrigin: Item.Top
        transform: Translate { y: root.open ? 0
            : (root.enteredOnce ? Motion.exitShift : Motion.revealShift)
            Behavior on y { NumberAnimation {
                duration: root.open ? Motion.enter : Motion.exit
                easing.type: root.open ? Motion.easeReveal : Motion.easeExit
                easing.overshoot: root.open ? Motion.overshoot : 0 } } }
        Behavior on opacity { NumberAnimation {
            duration: root.open ? Motion.enter : Motion.exit
            easing.type: root.open ? Motion.easeOut : Motion.easeExit } }
        Behavior on scale { NumberAnimation {
            duration: root.open ? Motion.enter : Motion.exit
            easing.type: root.open ? Motion.easeReveal : Motion.easeExit
            easing.overshoot: root.open ? Motion.overshoot : 0 } }

        ColumnLayout { anchors.fill: parent
            anchors.margins: Design.panelPad; spacing: 16
            // cabecalho
            RowLayout { Layout.fillWidth: true; spacing: 12
                // Icone neutro do assunto de cada passo; estrela nao
                // e identidade da Sirius (ordem de Rafael).
                Icon { glyph: ["\uf1ab", "\uf042", "\uf0c9", "\uf2d0",
                        "\uf120", "\uf11c", "\uf186", "\uf00c"][root.step]
                    font.pixelSize: 17; color: Theme.primary
                    Layout.alignment: Qt.AlignVCenter }
                ColumnLayout { spacing: 1
                    Label { text: root.stepTitles[root.step]
                        font.pixelSize: Design.textHeading
                        font.weight: Font.DemiBold }
                    Label { text: I18n.tr("Configuração inicial da Sirius")
                        font.pixelSize: Design.textSmall
                        color: Theme.textVariant } }
                Item { Layout.fillWidth: true }
                Label { text: (root.step + 1) + " / " + root.stepCount
                    font.pixelSize: 12; color: Theme.textVariant }
                Rectangle { width: 34; height: 34; radius: 11
                    color: xHover.hovered ? Design.surface3 : Design.surface1
                    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                    HoverHandler { id: xHover }
                    Icon { anchors.centerIn: parent; glyph: "\uf00d"
                        font.pixelSize: 13 }
                    MouseArea { anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.dismiss() } } }
            // progresso
            Row { Layout.fillWidth: true; spacing: 6
                Repeater { model: root.stepCount
                    Rectangle { required property int index
                        width: (parent.width - (root.stepCount - 1) * 6) / root.stepCount
                        height: 5; radius: 2.5
                        color: index <= root.step ? Theme.primary : Design.veil(0.14)
                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                        MouseArea { anchors.fill: parent
                            anchors.topMargin: -8; anchors.bottomMargin: -8
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.step = parent.index } } } }

            Flickable { id: flick
                Layout.fillWidth: true; Layout.fillHeight: true
                clip: true; contentWidth: width
                contentHeight: content.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                ColumnLayout { id: content; width: flick.width; spacing: 16

                    // ===== 0 boas-vindas + idioma =====
                    ColumnLayout { visible: root.step === 0
                        Layout.fillWidth: true; spacing: 14
                        Label { text: I18n.tr("Bem-vindo à Sirius")
                            font.pixelSize: 26; font.weight: Font.DemiBold
                            Layout.fillWidth: true }
                        Explain { text: I18n.tr("A Sirius é a shell do seu Hyprland: barra, dock, menu central, notificações, lock e a Moon, tudo num processo só e com a paleta vindo do seu wallpaper. Este passo a passo configura o básico — cada escolha aplica na hora e pode ser mudada depois nas Configurações. Nada aqui é definitivo.") }
                        Card {
                            ChoiceRow { title: I18n.tr("Idioma da interface")
                                current: Config.language
                                model: I18n.languages
                                onSelected: id => Config.set("language", id) }
                            Explain { text: I18n.tr("Troca na hora, em toda a shell. O layout do teclado não muda com o idioma — ele tem um passo próprio mais pra frente.") } }
                        Card {
                            Label { text: I18n.tr("O que você vai configurar")
                                font.pixelSize: 13; font.weight: Font.Medium }
                            Explain { text: I18n.tr("Aparência e transparência, estilo da barra e do analisador, dock, terminal e navegadores, teclado e atalhos — e uma explicação curta de quem é a Moon. Se preferir, pule tudo: a Sirius já funciona com os padrões e este boas-vindas fica em Configurações → Sistema.") } } }

                    // ===== 1 aparencia =====
                    ColumnLayout { visible: root.step === 1
                        Layout.fillWidth: true; spacing: 14
                        Explain { text: I18n.tr("A paleta da Sirius pode vir do wallpaper (matugen extrai as cores da imagem), de um preset ou das suas próprias cores. Trocar o wallpaper depois recolore a shell inteira, e os navegadores e o Spotify acompanham se você deixar.") }
                        Card {
                            ChoiceRow { title: I18n.tr("Aparência")
                                current: Config.mode
                                model: [{id:"dark",name:I18n.tr("Escuro")},
                                        {id:"light",name:I18n.tr("Claro")}]
                                onSelected: id => { Config.set("mode", id)
                                    if (Config.themeSource === "wallpaper" && Wallpaper.current)
                                        Wallpaper.set(Wallpaper.current) } }
                            ChoiceRow { title: I18n.tr("Fonte do tema")
                                current: Config.themeSource
                                model: [{id:"wallpaper",name:"Wallpaper"},
                                        {id:"preset",name:I18n.tr("Pré-programado")},
                                        {id:"custom",name:I18n.tr("Meu tema")}]
                                onSelected: id => Config.set("themeSource", id) }
                            ChoiceRow { title: I18n.tr("Temas pré-programados")
                                visible: Config.themeSource === "preset"
                                current: Config.themePreset
                                model: Theme.presets.map(p => ({id: p.id, name: p.name}))
                                onSelected: id => Config.set("themePreset", id) } }
                        Card {
                            SliderRow { title: I18n.tr("Opacidade dos painéis")
                                min: 0.3; max: 1; step: 0.01
                                value: Config.panelOpacity
                                onChanged: v => Config.set("panelOpacity", v) }
                            Explain { text: I18n.tr("Os menus são translúcidos com blur do compositor. Menor é mais transparente — o fundo aparece mais; maior é mais sólido e legível. Vale pra todos os painéis, inclusive este.") }
                            ToggleRow { title: I18n.tr("Blur do compositor")
                                sub: I18n.tr("Desligar troca o namespace das superfícies pra fora da regra de blur do Hyprland.")
                                on: Config.panelBlur
                                onTapped: Config.set("panelBlur", !Config.panelBlur) } } }

                    // ===== 2 barra =====
                    ColumnLayout { visible: root.step === 2
                        Layout.fillWidth: true; spacing: 14
                        Explain { text: I18n.tr("A barra fica no topo: logo da distro abre o launcher, workspaces à esquerda, analisador no centro e bandeja, Moon e relógio à direita. Cada cápsula abre a aba certa do menu central. Os estilos abaixo são fiéis às referências — cada um guarda as próprias opções em Configurações → Barra.") }
                        Card {
                            BarPreview {}
                            ChoiceRow { title: I18n.tr("Estilo da barra")
                                current: Config.barStyle
                                model: Config.barStyles
                                onSelected: id => Config.setBarStyle(id) }
                            Explain { visible: Config.dockEnabled && Config.dockStyle === "windows"
                                text: I18n.tr("Com a dock no estilo Windows, a barra de cima sai e tudo integra na taskbar de baixo.") } }
                        Card {
                            ToggleRow { title: I18n.tr("Analisador de espectro")
                                sub: I18n.tr("Espectro no centro da barra, com LUFS e true peak reais (EBU R128). Clique nele abre a aba de mídia.")
                                on: Config.analyzerEnabled
                                onTapped: Config.set("analyzerEnabled", !Config.analyzerEnabled) }
                            Explain { text: I18n.tr("Estilos, FPS, bandas, módulos laterais e o modo honesto (sem maquiagem no espectro) ficam em Configurações → Analisador.") } } }

                    // ===== 3 dock =====
                    ColumnLayout { visible: root.step === 3
                        Layout.fillWidth: true; spacing: 14
                        Explain { text: I18n.tr("A dock guarda apps fixados e abertos. Botão direito fixa ou desafixa, arrastar reordena. No estilo Windows ela vira a taskbar completa e a barra de cima desaparece; nos outros, convive com a barra.") }
                        Card {
                            DockPreview {}
                            ToggleRow { title: I18n.tr("Mostrar a dock")
                                on: Config.dockEnabled
                                onTapped: Config.set("dockEnabled", !Config.dockEnabled) }
                            ChoiceRow { title: I18n.tr("Estilo da dock")
                                current: Config.dockStyle
                                model: Config.dockStyles
                                onSelected: id => Config.setDockStyle(id) }
                            ChoiceRow { title: I18n.tr("Ocultar automaticamente")
                                current: Config.dockOpt("autohide")
                                model: [{id:"off",name:I18n.tr("Nunca")},
                                        {id:"autohide",name:"Autohide"},
                                        {id:"intellihide",name:"Intellihide"}]
                                onSelected: id => Config.setDockOpt("autohide", id) }
                            Explain { text: I18n.tr("Autohide esconde até o mouse encostar na borda; intellihide só esconde quando uma janela encosta nela. Tamanho, magnificação e indicadores ficam em Configurações → Dock.") } } }

                    // ===== 4 terminal e aplicativos =====
                    ColumnLayout { visible: root.step === 4
                        Layout.fillWidth: true; spacing: 14
                        Explain { text: I18n.tr("O terminal padrão vale pro atalho de terminal, pro menu do desktop e pros apps que pedem um terminal. Instalar um que falta abre o Kitty com o pacman pra você digitar a senha — a Sirius nunca vê a senha. WezTerm baixa o AppImage oficial sem sudo.") }
                        Card {
                            Label { text: I18n.tr("Emulador de terminal")
                                font.pixelSize: 13; font.weight: Font.Medium }
                            Label { visible: (root.termData.emulators || []).length === 0
                                text: I18n.tr("Carregando catálogo…")
                                font.pixelSize: 12; color: Theme.textVariant }
                            Repeater { model: root.termData.emulators || []
                                RowLayout { required property var modelData
                                    readonly property bool isDefault:
                                        Config.sysTermEmulator === modelData.id
                                        || Config.sysDefaultTerminal === modelData.desktop
                                    Layout.fillWidth: true; spacing: 10
                                    ColumnLayout { Layout.fillWidth: true; spacing: 1
                                        Label { text: modelData.name
                                            font.pixelSize: 13
                                            font.weight: Font.Medium }
                                        Label { text: I18n.tr(modelData.desc)
                                            font.pixelSize: 11
                                            color: Theme.textVariant
                                            wrapMode: Text.WordWrap
                                            Layout.fillWidth: true } }
                                    NavButton {
                                        text: parent.isDefault ? I18n.tr("Padrão")
                                            : modelData.installed ? I18n.tr("Usar como padrão")
                                            : root.termBusy === "emu-" + modelData.id
                                                ? I18n.tr("Baixando…")
                                                : modelData.method === "appimage"
                                                    ? I18n.tr("Baixar") : I18n.tr("Instalar")
                                        primary: !modelData.installed
                                        enabledBtn: root.termBusy === "" && !parent.isDefault
                                        onTapped: modelData.installed
                                            ? root.termRun(["emulator-default", modelData.id],
                                                "emu-" + modelData.id,
                                                "emudefault:" + modelData.id + ":" + modelData.desktop)
                                            : modelData.method === "appimage"
                                                ? root.termRun(["emulator-install", modelData.id],
                                                    "emu-" + modelData.id, "")
                                                : root.termRun(["emulator-pacman", modelData.id],
                                                    "emu-" + modelData.id, "") } } }
                            Label { visible: root.termMsg !== ""
                                text: root.termMsg; font.pixelSize: 11
                                color: Theme.primary; wrapMode: Text.WordWrap
                                Layout.fillWidth: true } }
                        Card {
                            Label { text: I18n.tr("Navegadores seguindo o tema")
                                font.pixelSize: 13; font.weight: Font.Medium }
                            Explain { text: I18n.tr("Firefox, Chromium e Zen podem seguir a paleta da shell: trocou o wallpaper ou o preset, o navegador acompanha. Quem não está instalado ganha o botão de instalar, no mesmo esquema do terminal.") }
                            ToggleRow { title: I18n.tr("Firefox dinâmico (pywalfox)")
                                on: Config.sysFirefoxDynamic
                                onTapped: { const v = !Config.sysFirefoxDynamic
                                    Config.sysSet("sysFirefoxDynamic", v,
                                        ["browser-theme", "firefox", v ? "on" : "off"]) } }
                            RowLayout { Layout.fillWidth: true; spacing: 12
                                visible: !(root.sysInfo.browsers || {}).firefox
                                Label { text: I18n.tr("Não instalado")
                                    font.pixelSize: 11; color: Theme.textVariant
                                    Layout.fillWidth: true }
                                NavButton { primary: true
                                    text: root.browserBusy === "firefox"
                                        ? I18n.tr("Baixando…") : I18n.tr("Instalar")
                                    enabledBtn: root.browserBusy === ""
                                    onTapped: root.browserInstall("firefox") } }
                            ToggleRow { title: I18n.tr("Zen dinâmico (pywalfox)")
                                on: Config.sysZenDynamic
                                onTapped: { const v = !Config.sysZenDynamic
                                    Config.sysSet("sysZenDynamic", v,
                                        ["browser-theme", "zen", v ? "on" : "off"]) } }
                            RowLayout { Layout.fillWidth: true; spacing: 12
                                visible: !(root.sysInfo.browsers || {}).zen
                                Label { text: I18n.tr("Não instalado")
                                    font.pixelSize: 11; color: Theme.textVariant
                                    Layout.fillWidth: true }
                                NavButton { primary: true
                                    text: root.browserBusy === "zen"
                                        ? I18n.tr("Baixando…") : I18n.tr("Instalar")
                                    enabledBtn: root.browserBusy === ""
                                    onTapped: root.browserInstall("zen") } }
                            ToggleRow { title: I18n.tr("Chromium dinâmico (tema gerado)")
                                sub: I18n.tr("Carregue o tema uma vez em chrome://extensions (modo desenvolvedor); depois ele atualiza ao reabrir o navegador.")
                                on: Config.sysChromiumDynamic
                                onTapped: { const v = !Config.sysChromiumDynamic
                                    Config.sysSet("sysChromiumDynamic", v,
                                        ["browser-theme", "chromium", v ? "on" : "off"]) } }
                            RowLayout { Layout.fillWidth: true; spacing: 12
                                visible: !(root.sysInfo.browsers || {}).chromium
                                Label { text: I18n.tr("Não instalado")
                                    font.pixelSize: 11; color: Theme.textVariant
                                    Layout.fillWidth: true }
                                NavButton { primary: true
                                    text: root.browserBusy === "chromium"
                                        ? I18n.tr("Baixando…") : I18n.tr("Instalar")
                                    enabledBtn: root.browserBusy === ""
                                    onTapped: root.browserInstall("chromium") } }
                            Label { visible: root.browserMsg !== ""
                                text: root.browserMsg; font.pixelSize: 11
                                color: Theme.textVariant; wrapMode: Text.WordWrap
                                Layout.fillWidth: true } } }

                    // ===== 5 teclado e atalhos =====
                    ColumnLayout { visible: root.step === 5
                        Layout.fillWidth: true; spacing: 14
                        Explain { text: I18n.tr("“Sistema” não mexe em nada: vale o layout do seu hyprland.lua. Só vira configuração da Sirius se você escolher um layout aqui — e dá pra restaurar o do sistema depois, em Configurações → Teclado.") }
                        Card {
                            ChoiceRow { title: I18n.tr("Layout principal")
                                current: root.keyboardLayoutId()
                                model: root.keyboardLayouts
                                onSelected: id => Config.setKeyboardLayout(id) } }
                        Card {
                            Label { text: I18n.tr("Atalhos principais")
                                font.pixelSize: 13; font.weight: Font.Medium }
                            SummaryRow { label: "Launcher"
                                value: (Config.keybinds || {}).launcher || "" }
                            SummaryRow { label: "Overview"
                                value: (Config.keybinds || {}).overview || "" }
                            SummaryRow { label: I18n.tr("Menu central")
                                value: (Config.keybinds || {}).panel || "" }
                            SummaryRow { label: I18n.tr("Configurações")
                                value: (Config.keybinds || {}).settings || "" }
                            SummaryRow { label: I18n.tr("Bloquear")
                                value: (Config.keybinds || {}).lock || "" }
                            Explain { text: I18n.tr("Todos editáveis em Configurações → Atalhos, com detecção de conflito: se o combo já for de outro bind do Hyprland, a Sirius pergunta antes de substituir e guarda como restaurar o antigo.") } } }

                    // ===== 6 Moon =====
                    ColumnLayout { visible: root.step === 6
                        Layout.fillWidth: true; spacing: 14
                        RowLayout { spacing: 12
                            Rectangle { width: 52; height: 52; radius: 26
                                color: Design.surface2
                                Icon { anchors.centerIn: parent
                                    glyph: "\uf186"; font.pixelSize: 22
                                    color: Theme.primary } }
                            ColumnLayout { spacing: 1
                                Label { text: "Moon"; font.pixelSize: 20
                                    font.weight: Font.DemiBold }
                                Label { text: I18n.tr("A assistente dentro da shell")
                                    font.pixelSize: 12
                                    color: Theme.textVariant } } }
                        Explain { text: I18n.tr("A Moon mora num painel da barra e conversa com você de dentro da Sirius. Quem responde é a Moon de verdade (Muse), por uma ponte assíncrona: a mensagem entra numa fila local e a resposta volta em alguns segundos — não é instantâneo como um chat comum, e a interface diz isso em vez de fingir que está digitando.") }
                        Card {
                            Label { text: I18n.tr("Quem responde")
                                font.pixelSize: 13; font.weight: Font.Medium }
                            Explain { text: I18n.tr("O padrão é a Moon (Muse) pela ponte. Se você configurar uma API ou um comando local (Ollama, por exemplo), quem responde passa a ser outra IA — a Sirius deixa isso explícito no painel, sem vestir outra IA de Moon. A chave de API nunca fica no settings.json.") }
                            Explain { text: I18n.tr("Nada pra configurar agora: o painel já abre pela cápsula da Moon na barra. Backend, chave e comando ficam em Configurações → Moon, com um botão de testar que não gasta crédito.") } } }

                    // ===== 7 resumo =====
                    ColumnLayout { visible: root.step === 7
                        Layout.fillWidth: true; spacing: 14
                        Label { text: I18n.tr("Tudo pronto")
                            font.pixelSize: 26; font.weight: Font.DemiBold
                            Layout.fillWidth: true }
                        Explain { text: I18n.tr("Este é o estado atual da sua Sirius — incluindo o que você já tinha antes deste passo a passo. Tudo continua editável nas Configurações, e o boas-vindas pode ser refeito em Configurações → Sistema.") }
                        Card {
                            SummaryRow { label: I18n.tr("Idioma da interface")
                                value: root.nameOf(I18n.languages, Config.language) }
                            SummaryRow { label: I18n.tr("Aparência")
                                value: (Config.mode === "light"
                                    ? I18n.tr("Claro") : I18n.tr("Escuro"))
                                    + " · " + (Config.themeSource === "wallpaper"
                                        ? "Wallpaper"
                                        : Config.themeSource === "preset"
                                            ? root.nameOf(Theme.presets, Config.themePreset)
                                            : I18n.tr("Meu tema")) }
                            SummaryRow { label: I18n.tr("Opacidade dos painéis")
                                value: Config.panelOpacity.toFixed(2) }
                            SummaryRow { label: I18n.tr("Estilo da barra")
                                value: root.nameOf(Config.barStyles, Config.barStyle)
                                    + (Config.dockEnabled
                                        && Config.dockStyle === "windows"
                                        ? " · " + I18n.tr("oculta pela dock Windows")
                                        : "") }
                            SummaryRow { label: I18n.tr("Analisador de espectro")
                                value: root.onOff(Config.analyzerEnabled) }
                            SummaryRow { label: "Dock"
                                value: Config.dockEnabled
                                    ? root.nameOf(Config.dockStyles, Config.dockStyle)
                                        + " · " + I18n.tr("Ocultar automaticamente")
                                        + ": " + (Config.dockOpt("autohide") === "off"
                                            ? I18n.tr("Nunca") : Config.dockOpt("autohide"))
                                    : I18n.tr("Desligado") }
                            SummaryRow { label: I18n.tr("Emulador de terminal")
                                value: root.terminalSummary() }
                            SummaryRow { label: I18n.tr("Navegadores seguindo o tema")
                                value: root.browsersSummary() }
                            SummaryRow { label: I18n.tr("Layout principal")
                                value: root.nameOf(root.keyboardLayouts,
                                    root.keyboardLayoutId()) }
                            SummaryRow { label: "Moon"
                                value: Config.moonBackend === "api"
                                    ? I18n.tr("Outra IA por API")
                                    : Config.moonBackend === "command"
                                        ? I18n.tr("Outra IA no teu PC")
                                        : I18n.tr("Moon (Muse) pela ponte") } } }
                }
            }

            // rodape: pular sempre disponivel, voltar/avancar
            RowLayout { Layout.fillWidth: true; spacing: 10
                NavButton { text: I18n.tr("Pular configuração")
                    visible: root.step < root.stepCount - 1
                    onTapped: root.finish(false) }
                Item { Layout.fillWidth: true }
                NavButton { text: I18n.tr("Voltar")
                    enabledBtn: root.step > 0
                    onTapped: root.back() }
                NavButton { visible: root.step === root.stepCount - 1
                    text: I18n.tr("Abrir configurações")
                    onTapped: root.finish(true) }
                NavButton { primary: true
                    text: root.step === root.stepCount - 1
                        ? I18n.tr("Começar a usar") : I18n.tr("Continuar")
                    onTapped: root.next() } }
        }
    }
}
