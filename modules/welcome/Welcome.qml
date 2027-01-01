import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"
import "../../services"

// Boas-vindas como personalizacao inicial da Sirius (primeira
// execucao e Configuracoes -> Sistema -> Boas-vindas): idioma, tema
// e wallpaper, barra e analisador, area de trabalho e sons,
// terminal e aplicativos, teclado e atalhos, resumo. Nao e um
// instalador nem interrogatorio: cada escolha aplica na hora pelos
// mesmos setters das configuracoes, com os valores atuais
// pre-selecionados, e tudo pode ser mudado depois nas
// Configuracoes. Concluir ou pular grava welcomeDone=true e ele
// nunca mais abre sozinho; fechar no X so dispensa nesta sessao e
// ele volta na proxima subida. Esc nao conclui nem fecha sozinho.
PanelWindow {
    id: root
    property bool open: false
    property bool enteredOnce: false
    property bool dismissed: false
    property int step: 0
    readonly property int stepCount: 7
    signal openSettingsRequested()

    visible: open || panel.opacity > 0.01
    anchors.top: true; anchors.left: true
    margins.top: Design.surfaceTop
    margins.left: Math.max(Design.surfaceSide, ((root.screen ? root.screen.width : 1920) - implicitWidth) / 2)
    implicitWidth: Math.min(Design.widthWelcome,
        (root.screen ? root.screen.width : 1920) - Design.space24)
    // Altura por passo: o painel acompanha o conteudo em vez de
    // deixar metade vazia nos passos curtos (auditoria, item 16).
    // Sem Behavior na altura: animar implicitHeight redimensiona a
    // layer surface (e o blur) a cada frame e relayouta a coluna
    // inteira, com o rodape fugindo do cursor entre um passo e outro.
    // Altura e conteudo trocam juntos, na hora, legiveis.
    implicitHeight: [620, 780, 800, 720, 800, 650, 740][step]
    color: "transparent"; exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: Config.panelBlurActive ? "sirius:welcome" : "siriusnoblur:welcome"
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
        loadWallpapers(false)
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
    // Wallpaper do passo 1: pasta do usuario (embutidos ja vem
    // junto na lista); pasta vazia/inexistente cai pros embutidos,
    // pra quem acabou de instalar nao ver grade vazia. Teto de 32
    // miniaturas: maquina fraca nao decodifica a pasta inteira.
    property var wallpapers: []
    property bool wallpapersLoading: false
    property bool wallpapersBundledTried: false
    // Previa sob o mouse (ThemePreview), igual as configuracoes.
    property var previewPreset: null
    property string previewBarStyle: ""
    property string previewAnalyzerStyle: ""
    function loadWallpapers(bundled) {
        wallpapersLoading = true
        if (!bundled) wallpapersBundledTried = false
        wallpaperProc.command = ["python3",
            Quickshell.shellDir + "/scripts/wallpapers.py", "list",
            bundled ? "--bundled" : Config.wallpaperDir]
        wallpaperProc.running = true
    }
    function applyWallpaper(item) {
        Config.set("wallpaper", item.path)
        Config.set("wallpaperShader", item.shader || "")
        // Escolher wallpaper aqui e querer a paleta dele.
        Config.set("themeSource", "wallpaper")
        Wallpaper.set(item.path)
    }
    Process { id: wallpaperProc
        stdout: StdioCollector { onStreamFinished: {
            let d = {}
            try { d = JSON.parse(text) } catch(e) {}
            const items = d.items || []
            if (items.length === 0 && !root.wallpapersBundledTried) {
                root.wallpapersBundledTried = true
                root.loadWallpapers(true)
                return
            }
            root.wallpapersLoading = false
            root.wallpapers = items.slice(0, 32) } } }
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
        {id:"it:",name:I18n.tr("Italiano")},
        {id:"pt:",name:I18n.tr("Português (Portugal)")} ]
    // jp/cn NAO sao layouts: sem IME (fcitx5), jp so muda pontuacao e
    // cn digita igual ao us. Vivem na secao Metodo de entrada (IME)
    // de Configuracoes -> Teclado (scripts/ime.py), nao nesta lista.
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
        I18n.tr("Boas-vindas"), I18n.tr("Tema e wallpaper"),
        I18n.tr("Barra e analisador"),
        I18n.tr("Área de trabalho e sons"),
        I18n.tr("Terminal e aplicativos"),
        I18n.tr("Teclado e atalhos"), I18n.tr("Resumo")]
    function materialName(id) {
        const names = { opaco: I18n.tr("Opaco"), mica: I18n.tr("Mica"),
            translucido: I18n.tr("Translúcido"),
            vidro: I18n.tr("Vidro fosco") }
        return names[id] || id }
    function soundProfileName(id) {
        const names = { silencioso: I18n.tr("Silencioso"),
            essencial: I18n.tr("Essencial"),
            expressivo: I18n.tr("Expressivo") }
        return names[id] || id }
    function analyzerStyleName(id) {
        const names = { espectro: I18n.tr("Espectro"), fft: "FFT",
            barras: I18n.tr("Barras"), espelhado: I18n.tr("Espelhado"),
            pontos: I18n.tr("Pontos"), ondas: I18n.tr("Ondas"),
            espectrograma: I18n.tr("Espectrograma"),
            waveform: "Waveform", linha: I18n.tr("Linha"),
            circular: "Circular",
            minimalista: I18n.tr("Minimalista") }
        return names[id] || id }
    function wallpaperName() {
        const cur = Wallpaper.current || Config.wallpaper
        if (!cur) return I18n.tr("Nenhum")
        return cur.split("/").pop() }

    // ================= componentes da casa =================
    component Explain: Label {
        font.pixelSize: Design.textBody; color: Design.muted; lineHeight: Design.lineHeightBody
        wrapMode: Text.WordWrap; Layout.fillWidth: true
    }
    component NavButton: Rectangle {
        id: navBtn
        property string text: ""; property bool primary: false
        property bool enabledBtn: true
        signal tapped()
        width: navLabel.implicitWidth + 34; height: 42; radius: Design.radiusPill
        opacity: enabledBtn ? 1 : 0.4
        Behavior on opacity { NumberAnimation { duration: Motion.hover; easing.type: Motion.easeOut } }
        color: primary ? Theme.primary
            : navMa.containsMouse && enabledBtn ? Design.surface3 : Design.surface2
        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
        scale: navMa.pressed && enabledBtn ? Motion.pressScale
            : navMa.containsMouse && enabledBtn ? Motion.hoverScale : 1
        Behavior on scale { NumberAnimation { duration: navMa.pressed ? Motion.press : Motion.hover; easing.type: Motion.easeSettle } }
        Label { id: navLabel; anchors.centerIn: parent; text: navBtn.text
            font.pixelSize: Design.textBody; font.weight: Design.weightLabel
            color: navBtn.primary ? Theme.onPrimaryColor : Design.ink }
        MouseArea { id: navMa; anchors.fill: parent; hoverEnabled: true
            cursorShape: Qt.PointingHandCursor; preventStealing: true
            onClicked: if (navBtn.enabledBtn) navBtn.tapped() }
    }
    component SummaryRow: RowLayout {
        property string label: ""; property string value: ""
        Layout.fillWidth: true; spacing: Design.space12
        Label { text: parent.label; font.pixelSize: Design.textBody
            color: Design.muted; Layout.preferredWidth: 220 }
        Label { text: parent.value; font.pixelSize: Design.textBody
            font.weight: Design.weightLabel; Layout.fillWidth: true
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
            color: Design.surface3 }
        RowLayout { anchors.fill: parent; anchors.margins: Design.space10; spacing: Design.space8
            // esquerda: logo + workspaces
            Rectangle { radius: bp.styleId === "ilhas" ? 17
                    : bp.strip || bp.bare ? 8 : 14
                color: bp.bare ? "transparent" : Design.surface3
                implicitWidth: leftRow.implicitWidth + 20
                implicitHeight: bp.styleId === "macos" ? 22 : 34
                Layout.alignment: Qt.AlignVCenter
                Row { id: leftRow; anchors.centerIn: parent; spacing: Design.space6
                    Image { source: Config.logoSource(Config.logoDistro)
                        width: 14; height: 14; sourceSize.width: 28
                        fillMode: Image.PreserveAspectFit
                        anchors.verticalCenter: parent.verticalCenter }
                    Repeater { model: 5
                        Rectangle { required property int index
                            width: index === 0 ? 18 : 8; height: 8; radius: 4
                            anchors.verticalCenter: parent.verticalCenter
                            color: index === 0 ? Theme.primary : Design.veilStrong } } } }
            Item { Layout.fillWidth: true }
            // centro: analisador (ou relogio central)
            Rectangle { radius: bp.styleId === "ilhas" ? 17
                    : bp.strip || bp.bare ? 8 : 14
                color: bp.bare ? "transparent"
                    : bp.styleId === "capsulas" ? "#030308" : Design.surface3
                implicitWidth: 150
                implicitHeight: bp.styleId === "macos" ? 22 : 34
                Layout.alignment: Qt.AlignVCenter
                Row { anchors.centerIn: parent; spacing: Design.space3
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
                    text: "12:00"; font.pixelSize: Design.textSmall; color: Design.ink } }
            Item { Layout.fillWidth: true }
            // direita: bandeja + relogio
            Rectangle { radius: bp.styleId === "ilhas" ? 17
                    : bp.strip || bp.bare ? 8 : 14
                color: bp.bare ? "transparent" : Design.surface3
                implicitWidth: rightRow.implicitWidth + 20
                implicitHeight: bp.styleId === "macos" ? 22 : 34
                Layout.alignment: Qt.AlignVCenter
                Row { id: rightRow; anchors.centerIn: parent; spacing: Design.space8
                    Icon { glyph: "\uf1eb"; font.pixelSize: Design.textSmall
                        color: Design.muted
                        anchors.verticalCenter: parent.verticalCenter }
                    Icon { glyph: "\uf028"; font.pixelSize: Design.textSmall
                        color: Design.muted
                        anchors.verticalCenter: parent.verticalCenter }
                    Label { text: "12:00"; font.pixelSize: Design.textSmall
                        anchors.verticalCenter: parent.verticalCenter } } } }
    }
    SiriusSurface {
        id: panel
        anchors.fill: parent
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
            anchors.margins: Design.panelPad; spacing: Design.space16
            // cabecalho
            RowLayout { Layout.fillWidth: true; spacing: Design.space12
                // Icone neutro do assunto de cada passo; estrela nao
                // e identidade da Sirius (ordem de Rafael).
                Icon { glyph: ["\uf1ab", "\uf042", "\uf0c9", "\uf108",
                        "\uf120", "\uf11c", "\uf00c"][root.step]
                    font.pixelSize: Design.textTitleLg; color: Theme.primary
                    Layout.alignment: Qt.AlignVCenter }
                ColumnLayout { spacing: Design.space1
                    Label { text: root.stepTitles[root.step]
                        font.pixelSize: Design.textHeading
                        font.weight: Design.weightStrong }
                    Label { text: I18n.tr("Configuração inicial da Sirius")
                        font.pixelSize: Design.textSmall
                        color: Design.muted } }
                Item { Layout.fillWidth: true }
                Label { text: (root.step + 1) + " / " + root.stepCount
                    font.pixelSize: Design.textSmall; color: Design.muted }
                Rectangle { width: 34; height: 34; radius: Design.radiusMd
                    color: xHover.hovered ? Design.surface3 : Design.surface1
                    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                    scale: xMa.pressed ? Motion.pressScale
                        : xHover.hovered ? Motion.hoverScale : 1
                    Behavior on scale { NumberAnimation {
                        duration: xMa.pressed ? Motion.press : Motion.hover
                        easing.type: Motion.easeSettle } }
                    HoverHandler { id: xHover }
                    Icon { anchors.centerIn: parent; glyph: "\uf00d"
                        font.pixelSize: Design.textBody }
                    MouseArea { id: xMa; anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.dismiss() } } }
            // progresso
            Row { Layout.fillWidth: true; spacing: Design.space6
                Repeater { model: root.stepCount
                    Rectangle { required property int index
                        width: (parent.width - (root.stepCount - 1) * 6) / root.stepCount
                        height: 5; radius: 2.5
                        color: index <= root.step ? Theme.primary : Design.trackBg
                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeOut } }
                        MouseArea { anchors.fill: parent
                            anchors.topMargin: -8; anchors.bottomMargin: -8
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.step = parent.index } } } }

            Item { Layout.fillWidth: true; Layout.fillHeight: true
            Flickable { id: flick
                anchors.fill: parent; anchors.rightMargin: Design.space10
                clip: true; contentWidth: width
                contentHeight: content.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                ColumnLayout { id: content; width: flick.width; spacing: Design.space16

                    // ===== 0 boas-vindas + idioma =====
                    ColumnLayout { visible: root.step === 0
                        Layout.fillWidth: true; spacing: Design.space14
                        SiriusLogo { markSize: 48; text: "Sirius Shell"; fontSize: Design.textHeadingLg }
                        Label { text: I18n.tr("Boas-vindas à Sirius")
                            font.pixelSize: Design.textHeadingLg; font.weight: Design.weightStrong
                            Layout.fillWidth: true }
                        Explain { text: I18n.tr("A Sirius é a shell do seu Hyprland: barra, menu central, notificações, lock, tudo num processo só e com a paleta vindo do seu wallpaper. Este passo a passo configura o básico. Cada escolha aplica na hora e pode ser mudada depois nas Configurações. Nada aqui é definitivo.") }
                        SiriusCard {
                            SiriusChoiceRow { title: I18n.tr("Idioma da interface")
                                current: Config.language
                                model: I18n.languages
                                onSelected: id => Config.set("language", id) }
                            Explain { text: I18n.tr("Troca na hora, em toda a shell. O layout do teclado não muda com o idioma — ele tem um passo próprio mais pra frente.") } }
                        SiriusCard {
                            Label { text: I18n.tr("O que você vai configurar")
                                font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                            Explain { text: I18n.tr("Tema, wallpaper, barra e analisador, área de trabalho e sons, terminal e navegadores, teclado e atalhos.") } } }

                    // ===== 1 tema e wallpaper =====
                    ColumnLayout { visible: root.step === 1
                        Layout.fillWidth: true; spacing: Design.space14
                        Explain { text: I18n.tr("A paleta da Sirius pode vir do wallpaper (matugen extrai as cores da imagem), de um preset ou das suas próprias cores. Trocar o wallpaper depois recolore a shell inteira, e os navegadores e o Spotify acompanham se você deixar.") }
                        SiriusCard {
                            Label { text: I18n.tr("Prévia")
                                font.pixelSize: Design.textBody
                                font.weight: Design.weightLabel }
                            ThemePreview { mode: "shell"
                                paletteOverride: root.previewPreset
                                    ? (Config.mode === "light" && root.previewPreset.light
                                        ? root.previewPreset.light : root.previewPreset)
                                    : null
                                caption: root.previewPreset
                                    ? root.previewPreset.name : "" }
                            SiriusChoiceRow { title: I18n.tr("Aparência")
                                current: Config.mode
                                model: [{id:"dark",name:I18n.tr("Escuro")},
                                        {id:"light",name:I18n.tr("Claro")}]
                                onSelected: id => { Config.set("mode", id)
                                    if (Config.themeSource === "wallpaper" && Wallpaper.current)
                                        Wallpaper.set(Wallpaper.current) } }
                            SiriusChoiceRow { title: I18n.tr("Fonte do tema")
                                current: Config.themeSource
                                model: [{id:"wallpaper",name:I18n.tr("Wallpaper")},
                                        {id:"preset",name:I18n.tr("Pré-programado")},
                                        {id:"custom",name:I18n.tr("Meu tema")}]
                                onSelected: id => Config.set("themeSource", id) }
                            SiriusChoiceRow { title: I18n.tr("Temas pré-programados")
                                visible: Config.themeSource === "preset"
                                current: Config.themePreset
                                model: Theme.presets.map(p => ({id: p.id, name: p.name}))
                                onHovered: id => root.previewPreset =
                                    Theme.presets.find(p => p.id === id) || null
                                onSelected: id => Config.set("themePreset", id) } }
                        SiriusCard {
                            RowLayout { Layout.fillWidth: true; spacing: Design.space12
                                Label { text: I18n.tr("Wallpaper")
                                    font.pixelSize: Design.textBody
                                    font.weight: Design.weightLabel
                                    Layout.fillWidth: true }
                                NavButton { text: I18n.tr("Aleatório")
                                    enabledBtn: root.wallpapers.length > 0
                                    onTapped: root.applyWallpaper(root.wallpapers[
                                        Math.floor(Math.random()
                                            * root.wallpapers.length)]) } }
                            Explain { text: I18n.tr("Clique num wallpaper pra aplicar na hora: a paleta da shell passa a vir dele. Se a sua pasta estiver vazia, aparecem os que vêm com a Sirius.") }
                            SiriusLoading { visible: root.wallpapersLoading
                                && root.wallpapers.length === 0
                                skeleton: true
                                text: I18n.tr("Carregando…") }
                            Label { visible: !root.wallpapersLoading
                                    && root.wallpapers.length === 0
                                text: I18n.tr("Nenhum wallpaper nesta pasta")
                                font.pixelSize: Design.textSmall
                                color: Design.muted }
                            GridLayout { columns: 4; columnSpacing: 8
                                rowSpacing: 8; Layout.fillWidth: true
                                Repeater { model: root.wallpapers
                                    Rectangle { required property var modelData
                                        readonly property bool selected:
                                            (Wallpaper.current || Config.wallpaper)
                                                === modelData.path
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 62
                                        radius: Design.radiusSm; clip: true
                                        color: Design.inset
                                        scale: wpMa.pressed ? Motion.pressScale
                                            : wpMa.containsMouse ? Motion.hoverScale : 1
                                        Behavior on scale { NumberAnimation {
                                            duration: wpMa.pressed ? Motion.press : Motion.hover
                                            easing.type: Motion.easeSettle } }
                                        Image { anchors.fill: parent
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            sourceSize.width: 360
                                            sourceSize.height: 203
                                            source: "file://" + encodeURI(
                                                modelData.thumbReady
                                                    ? modelData.thumb
                                                    : modelData.path) }
                                        Rectangle { anchors.fill: parent
                                            color: "transparent"
                                            radius: Design.radiusSm
                                            border.width: parent.selected ? 2 : 1
                                            border.color: parent.selected
                                                ? Theme.primary
                                                : Design.hairline }
                                        Rectangle { visible: parent.selected
                                            anchors.top: parent.top
                                            anchors.right: parent.right
                                            anchors.margins: Design.space5
                                            width: 20; height: 20
                                            radius: Design.radiusPill
                                            color: Theme.primary
                                            Label { anchors.centerIn: parent
                                                text: "\u2713"
                                                font.pixelSize: Design.textCaption
                                                font.bold: true
                                                color: Theme.onPrimaryColor } }
                                        MouseArea { id: wpMa; anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            preventStealing: true
                                            onClicked: root.applyWallpaper(
                                                parent.modelData) } } } } }
                        SiriusCard {
                            SiriusChoiceRow { title: I18n.tr("Material dos menus")
                                current: Config.panelMaterialEffective
                                model: [{id:"opaco",name:I18n.tr("Opaco")},
                                        {id:"mica",name:I18n.tr("Mica")},
                                        {id:"translucido",name:I18n.tr("Translúcido")},
                                        {id:"vidro",name:I18n.tr("Vidro fosco")}]
                                onSelected: id => Config.setPanelMaterial(id) }
                            Explain { text: I18n.tr("Opaco e mica são os mais leves, sem blur. Translúcido e vidro fosco borram o fundo e custam mais GPU. O resto dos materiais fica em Configurações → Painéis.") }
                            SiriusSliderRow { title: I18n.tr("Opacidade dos painéis")
                                min: 0.3; max: 1; step: 0.01; decimals: 2
                                value: Config.panelOpacity
                                onChanged: v => Config.set("panelOpacity", v) }
                            Explain { text: I18n.tr("Os menus são translúcidos com blur do compositor. Menor é mais transparente — o fundo aparece mais; maior é mais sólido e legível. Vale pra todos os painéis, inclusive este.") }
                            SiriusSwitchRow { title: I18n.tr("Blur do compositor")
                                sub: I18n.tr("Desligar troca o namespace das superfícies pra fora da regra de blur do Hyprland.")
                                on: Config.panelBlur
                                onTapped: Config.set("panelBlur", !Config.panelBlur) }
                            SiriusChoiceRow { title: I18n.tr("Animações")
                                current: Config.animationStyle
                                model: Motion.styles.map(st => ({id: st.id, name: st.name}))
                                onSelected: id => Config.set("animationStyle", id) }
                            Explain { text: I18n.tr("Suave é o padrão. Minimalista e desligada são as mais leves pra máquina fraca.") } } }

                    // ===== 2 barra e analisador =====
                    ColumnLayout { visible: root.step === 2
                        Layout.fillWidth: true; spacing: Design.space14
                        Explain { text: I18n.tr("A barra fica no topo: logo da distro abre o menu de início, workspaces à esquerda, analisador no centro e bandeja e relógio à direita. Cada cápsula abre a aba certa do menu central. Os estilos abaixo mudam a forma da barra, e cada um guarda as próprias opções em Configurações → Barra.") }
                        SiriusCard {
                            BarPreview { styleId: root.previewBarStyle !== ""
                                ? root.previewBarStyle : Config.barStyle }
                            SiriusChoiceRow { title: I18n.tr("Estilo da barra")
                                current: Config.barStyle
                                model: Config.barStyles
                                onHovered: id => root.previewBarStyle = id
                                onSelected: id => Config.setBarStyle(id) }
                            SiriusChoiceRow { title: I18n.tr("Ocultar a barra")
                                current: Config.barAutohide
                                model: [{id:"off",name:I18n.tr("Nunca")},
                                        {id:"autohide",name:I18n.tr("Automaticamente")},
                                        {id:"intellihide",name:I18n.tr("Quando uma janela encostar")}]
                                onSelected: id => Config.set("barAutohide", id) } }
                        SiriusCard {
                            SiriusSwitchRow { title: I18n.tr("Analisador de espectro")
                                sub: I18n.tr("Espectro no centro da barra, com LUFS e true peak reais (EBU R128). Clique nele abre a aba de mídia.")
                                on: Config.analyzerEnabled
                                onTapped: Config.set("analyzerEnabled", !Config.analyzerEnabled) }
                            ThemePreview { mode: "analyzer"
                                visible: Config.analyzerEnabled
                                analyzerStyleOverride: root.previewAnalyzerStyle }
                            SiriusChoiceRow { title: I18n.tr("Estilo")
                                visible: Config.analyzerEnabled
                                current: Config.analyzerStyle
                                model: [{id:"espectro",name:I18n.tr("Espectro")},{id:"fft",name:"FFT"},
                                        {id:"barras",name:I18n.tr("Barras")},{id:"espelhado",name:I18n.tr("Espelhado")},
                                        {id:"pontos",name:I18n.tr("Pontos")},{id:"ondas",name:I18n.tr("Ondas")},
                                        {id:"espectrograma",name:I18n.tr("Espectrograma")},
                                        {id:"waveform",name:"Waveform"},{id:"linha",name:I18n.tr("Linha")},
                                        {id:"circular",name:"Circular"},{id:"minimalista",name:I18n.tr("Minimalista")}]
                                onHovered: id => root.previewAnalyzerStyle = id
                                onSelected: id => Config.set("analyzerStyle", id) }
                            SiriusChoiceRow { title: "FPS"
                                visible: Config.analyzerEnabled
                                current: String(Config.analyzerFps)
                                model: [15, 30, 45, 60].map(v =>
                                    ({id: String(v), name: String(v)}))
                                onSelected: id => Config.set("analyzerFps",
                                    parseInt(id)) }
                            SiriusSwitchRow { title: I18n.tr("Medidores LUFS / True Peak")
                                visible: Config.analyzerEnabled
                                on: Config.analyzerMeters
                                onTapped: Config.set("analyzerMeters",
                                    !Config.analyzerMeters) }
                            Explain { text: I18n.tr("FPS menor gasta menos CPU; 30 já fica liso na maioria das telas.") }
                            Explain { text: I18n.tr("Estilos, FPS, bandas, módulos laterais e o modo honesto (sem maquiagem no espectro) ficam em Configurações → Analisador.") } } }

                    // ===== 3 area de trabalho e sons =====
                    ColumnLayout { visible: root.step === 3
                        Layout.fillWidth: true; spacing: Design.space14
                        Explain { text: I18n.tr("O que aparece sobre o wallpaper e o que a shell toca. Ícones e widgets são independentes: dá pra ter um, outro, os dois ou nenhum.") }
                        SiriusCard {
                            SiriusSwitchRow { title: I18n.tr("Ícones da área de trabalho")
                                sub: I18n.tr("Apps fixados, pastas e arquivos sobre o wallpaper, como no Windows. Desligado por padrão; botão direito no desktop adiciona e organiza.")
                                on: Config.desktopIconsEnabled
                                onTapped: Config.set("desktopIconsEnabled",
                                    !Config.desktopIconsEnabled) }
                            SiriusSwitchRow { title: I18n.tr("Widgets no desktop")
                                sub: I18n.tr("Botão direito no desktop abre o menu de widgets.")
                                on: Config.desktopEnabled
                                onTapped: Config.set("desktopEnabled",
                                    !Config.desktopEnabled) }
                            SiriusChoiceRow { title: I18n.tr("Estilo dos widgets")
                                visible: Config.desktopEnabled
                                current: Config.desktopStyle
                                model: [{id:"vidro",name:I18n.tr("Vidro")},{id:"solido",name:I18n.tr("Sólido")},
                                        {id:"minimalista",name:I18n.tr("Minimalista")},{id:"contorno",name:I18n.tr("Contorno")},
                                        {id:"colorido",name:I18n.tr("Colorido")}]
                                onSelected: id => Config.set("desktopStyle", id) } }
                        SiriusCard {
                            SiriusChoiceRow { title: I18n.tr("Perfil de sons")
                                current: Config.soundProfile
                                model: [{id:"silencioso",name:I18n.tr("Silencioso")},
                                        {id:"essencial",name:I18n.tr("Essencial")},
                                        {id:"expressivo",name:I18n.tr("Expressivo")}]
                                onSelected: id => Config.set("soundProfile", id) }
                            Explain { text: I18n.tr("Essencial: login, notificação, erro, captura, bateria e volume. Expressivo soma painel, workspace e toggle. Silencioso não carrega o motor de sons.") }
                            SiriusSliderRow { title: I18n.tr("Volume dos sons")
                                visible: Config.soundProfile !== "silencioso"
                                min: 0; max: 100; step: 1; unit: "%"
                                value: Config.soundVolume
                                onChanged: v => Config.set("soundVolume",
                                    Math.round(v)) }
                            RowLayout { Layout.fillWidth: true
                                visible: Config.soundProfile !== "silencioso"
                                Item { Layout.fillWidth: true }
                                NavButton { text: I18n.tr("Ouvir")
                                    onTapped: Sounds.preview(
                                        "message-new-instant") } } } }

                    // ===== 4 terminal e aplicativos =====
                    ColumnLayout { visible: root.step === 4
                        Layout.fillWidth: true; spacing: Design.space14
                        Explain { text: I18n.tr("O terminal padrão vale pro atalho de terminal, pro menu do desktop e pros apps que pedem um terminal. Instalar um que falta abre o Kitty com o pacman pra você digitar a senha — a Sirius nunca vê a senha. WezTerm baixa o AppImage oficial sem sudo.") }
                        SiriusCard {
                            Label { text: I18n.tr("Emulador de terminal")
                                font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                            SiriusLoading { visible: (root.termData.emulators || []).length === 0; skeleton: true
                                text: I18n.tr("Carregando catálogo…") }
                            Repeater { model: root.termData.emulators || []
                                RowLayout { required property var modelData
                                    readonly property bool isDefault:
                                        Config.sysTermEmulator === modelData.id
                                        || Config.sysDefaultTerminal === modelData.desktop
                                    Layout.fillWidth: true; spacing: Design.space10
                                    ColumnLayout { Layout.fillWidth: true; spacing: Design.space1
                                        Label { text: modelData.name
                                            font.pixelSize: Design.textBody
                                            font.weight: Design.weightLabel }
                                        Label { text: I18n.tr(modelData.desc)
                                            font.pixelSize: Design.textCaption
                                            color: Design.muted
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
                                text: root.termMsg; font.pixelSize: Design.textCaption
                                color: Theme.primary; wrapMode: Text.WordWrap
                                Layout.fillWidth: true } }
                        SiriusCard {
                            Label { text: I18n.tr("Navegadores seguindo o tema")
                                font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                            Explain { text: I18n.tr("Firefox, Chromium e Zen podem seguir a paleta da shell: trocou o wallpaper ou o preset, o navegador acompanha. Quem não está instalado ganha o botão de instalar, no mesmo esquema do terminal.") }
                            SiriusSwitchRow { title: I18n.tr("Firefox dinâmico (pywalfox)")
                                on: Config.sysFirefoxDynamic
                                onTapped: { const v = !Config.sysFirefoxDynamic
                                    Config.sysSet("sysFirefoxDynamic", v,
                                        ["browser-theme", "firefox", v ? "on" : "off"]) } }
                            RowLayout { Layout.fillWidth: true; spacing: Design.space12
                                visible: !(root.sysInfo.browsers || {}).firefox
                                Label { text: I18n.tr("Não instalado")
                                    font.pixelSize: Design.textCaption; color: Design.muted
                                    Layout.fillWidth: true }
                                NavButton { primary: true
                                    text: root.browserBusy === "firefox"
                                        ? I18n.tr("Baixando…") : I18n.tr("Instalar")
                                    enabledBtn: root.browserBusy === ""
                                    onTapped: root.browserInstall("firefox") } }
                            SiriusSwitchRow { title: I18n.tr("Zen dinâmico (pywalfox)")
                                on: Config.sysZenDynamic
                                onTapped: { const v = !Config.sysZenDynamic
                                    Config.sysSet("sysZenDynamic", v,
                                        ["browser-theme", "zen", v ? "on" : "off"]) } }
                            RowLayout { Layout.fillWidth: true; spacing: Design.space12
                                visible: !(root.sysInfo.browsers || {}).zen
                                Label { text: I18n.tr("Não instalado")
                                    font.pixelSize: Design.textCaption; color: Design.muted
                                    Layout.fillWidth: true }
                                NavButton { primary: true
                                    text: root.browserBusy === "zen"
                                        ? I18n.tr("Baixando…") : I18n.tr("Instalar")
                                    enabledBtn: root.browserBusy === ""
                                    onTapped: root.browserInstall("zen") } }
                            SiriusSwitchRow { title: I18n.tr("Chromium dinâmico (tema gerado)")
                                sub: I18n.tr("Carregue o tema uma vez em chrome://extensions (modo desenvolvedor); depois ele atualiza ao reabrir o navegador.")
                                on: Config.sysChromiumDynamic
                                onTapped: { const v = !Config.sysChromiumDynamic
                                    Config.sysSet("sysChromiumDynamic", v,
                                        ["browser-theme", "chromium", v ? "on" : "off"]) } }
                            RowLayout { Layout.fillWidth: true; spacing: Design.space12
                                visible: !(root.sysInfo.browsers || {}).chromium
                                Label { text: I18n.tr("Não instalado")
                                    font.pixelSize: Design.textCaption; color: Design.muted
                                    Layout.fillWidth: true }
                                NavButton { primary: true
                                    text: root.browserBusy === "chromium"
                                        ? I18n.tr("Baixando…") : I18n.tr("Instalar")
                                    enabledBtn: root.browserBusy === ""
                                    onTapped: root.browserInstall("chromium") } }
                            Label { visible: root.browserMsg !== ""
                                text: root.browserMsg; font.pixelSize: Design.textCaption
                                color: Design.muted; wrapMode: Text.WordWrap
                                Layout.fillWidth: true } } }

                    // ===== 5 teclado e atalhos =====
                    ColumnLayout { visible: root.step === 5
                        Layout.fillWidth: true; spacing: Design.space14
                        Explain { text: I18n.tr("“Sistema” não mexe em nada: vale o layout do seu hyprland.lua. Só vira configuração da Sirius se você escolher um layout aqui — e dá pra restaurar o do sistema depois, em Configurações → Teclado.") }
                        SiriusCard {
                            SiriusChoiceRow { title: I18n.tr("Layout principal")
                                current: root.keyboardLayoutId()
                                model: root.keyboardLayouts
                                onSelected: id => Config.setKeyboardLayout(id) } }
                        Explain { text: I18n.tr("Japonês e chinês não são layouts: precisam do fcitx5 pra compor kana e hanzi. Sem ele, jp/cn digitam igual ao inglês — por isso saíram da lista de layouts.") }
                        SiriusCard {
                            Label { text: I18n.tr("Atalhos principais")
                                font.pixelSize: Design.textBody; font.weight: Design.weightLabel }
                            SummaryRow { label: I18n.tr("Launcher")
                                value: (Config.keybinds || {}).launcher || "" }
                            SummaryRow { label: I18n.tr("Overview")
                                value: (Config.keybinds || {}).overview || "" }
                            SummaryRow { label: I18n.tr("Menu central")
                                value: (Config.keybinds || {}).panel || "" }
                            SummaryRow { label: I18n.tr("Configurações")
                                value: (Config.keybinds || {}).settings || "" }
                            SummaryRow { label: I18n.tr("Bloquear")
                                value: (Config.keybinds || {}).lock || "" }
                            Explain { text: I18n.tr("Todos editáveis em Configurações → Atalhos, com detecção de conflito: se o combo já for de outro bind do Hyprland, a Sirius pergunta antes de substituir e guarda como restaurar o antigo.") } } }

                    // ===== 6 resumo =====
                    ColumnLayout { visible: root.step === 6
                        Layout.fillWidth: true; spacing: Design.space14
                        Label { text: I18n.tr("Tudo pronto")
                            font.pixelSize: Design.textHeadingLg; font.weight: Design.weightStrong
                            Layout.fillWidth: true }
                        Explain { text: I18n.tr("Este é o estado atual da sua Sirius — incluindo o que você já tinha antes deste passo a passo. Tudo continua editável nas Configurações, e a tela de boas-vindas pode ser refeita em Configurações → Sistema.") }
                        SiriusCard {
                            SummaryRow { label: I18n.tr("Idioma da interface")
                                value: root.nameOf(I18n.languages, Config.language) }
                            SummaryRow { label: I18n.tr("Aparência")
                                value: (Config.mode === "light"
                                    ? I18n.tr("Claro") : I18n.tr("Escuro"))
                                    + " · " + (Config.themeSource === "wallpaper"
                                        ? I18n.tr("Wallpaper")
                                        : Config.themeSource === "preset"
                                            ? root.nameOf(Theme.presets, Config.themePreset)
                                            : I18n.tr("Meu tema")) }
                            SummaryRow { label: I18n.tr("Wallpaper")
                                value: root.wallpaperName() }
                            SummaryRow { label: I18n.tr("Material dos menus")
                                value: root.materialName(
                                    Config.panelMaterialEffective) }
                            SummaryRow { label: I18n.tr("Opacidade dos painéis")
                                value: Config.panelOpacity.toFixed(2) }
                            SummaryRow { label: I18n.tr("Animações")
                                value: root.nameOf(Motion.styles,
                                    Config.animationStyle) }
                            SummaryRow { label: I18n.tr("Estilo da barra")
                                value: root.nameOf(Config.barStyles, Config.barStyle) }
                            SummaryRow { label: I18n.tr("Analisador de espectro")
                                value: Config.analyzerEnabled
                                    ? root.onOff(true) + " · "
                                        + root.analyzerStyleName(Config.analyzerStyle) + " · "
                                        + Config.analyzerFps + " FPS"
                                    : root.onOff(false) }
                            SummaryRow { label: I18n.tr("Ícones da área de trabalho")
                                value: root.onOff(Config.desktopIconsEnabled) }
                            SummaryRow { label: I18n.tr("Widgets no desktop")
                                value: root.onOff(Config.desktopEnabled) }
                            SummaryRow { label: I18n.tr("Perfil de sons")
                                value: root.soundProfileName(
                                    Config.soundProfile) }
                            SummaryRow { label: I18n.tr("Emulador de terminal")
                                value: root.terminalSummary() }
                            SummaryRow { label: I18n.tr("Navegadores seguindo o tema")
                                value: root.browsersSummary() }
                            SummaryRow { label: I18n.tr("Layout principal")
                                value: root.nameOf(root.keyboardLayouts,
                                    root.keyboardLayoutId()) } }
                    }
                }
            }
            SiriusScrollBar { anchors.right: parent.right; anchors.top: parent.top
                anchors.bottom: parent.bottom; target: flick }
            }

            // rodape: pular sempre disponivel, voltar/avancar
            RowLayout { Layout.fillWidth: true; spacing: Design.space10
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
