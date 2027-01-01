import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import "../../theme"
import "../../config"
import "../../components"
import "../../services" as Services

// Sirius Player — o player que surge do analisador.
//
// Gesto central (briefing do Rafael): clicar no espectro da barra
// expande a MESMA capsula; ela cresce pra baixo, o espectro
// viaja pra direita da capa e letra/controles/medidores nascem ao redor sem
// corte. Fechar encolhe de volta pra barra. O objeto nunca troca,
// so muda de tamanho.
//
// Tecnica da morfose: janela layer fixa (sem resize de Wayland a
// cada quadro, que custava caro no Liverpool) e UMA superficie
// interna cuja geometria interpola entre o retangulo exato da
// capsula do analisador (centro-topo, largura total com modulos,
// espessura da barra) e o retangulo expandido. Um unico progresso
// p (0..1) dirige geometria, raio e os limiares de nascimento do
// conteudo, entao interromper no meio inverte do ponto atual.
// Tempos/easing saem de Motion (5 estilos): suave/elastica com
// overshoot, rapida seca, minimalista so fade (geometria salta,
// conteudo desvanece), desligada instantanea.
//
// Contrato com implementacao/programacao (propriedades injetaveis,
// este modulo nao abre processo): player (MPRIS, padrao o
// primeiro), levels/lufsM/lufsI/tp/corr/awake do Analyzer,
// lyrics [{time,text}] + currentLyric,
// liked/likeSupported. Sinais: lyricClicked,
// likeToggled. Controles basicos chamam o MPRIS direto.
PanelWindow {
    id: root
    readonly property bool open: Services.PlayerState.open
    readonly property var player: Services.PlayerService.player
    property var analyzerSource: null
    property real lufsM: -70
    property real lufsI: -70
    property real tp: -60
    property real corr: 0
    // Sem audio medido ainda = dormindo: correlacao mostra "—",
    // nunca 0.00 fingindo medicao (Analyzer acorda com audio real).
    property bool awake: false
    property int lyricTick: 0
    readonly property var lyrics: Services.PlayerService.lyrics.map(
        function (l) { return { time: l.t, text: l.text } })
    // Letra so-texto (sem sincronia) tambem e letra: exibe rolavel
    // em vez de "sem letra" com found:true.
    readonly property string lyricsPlain: Services.PlayerService.lyricsPlain
    readonly property bool lyricsLoading: Services.PlayerService.lyricsLoading
    readonly property int currentLyric: lyricTick >= 0
        ? Services.PlayerService.currentLyricIndex() : -1
    property bool liked: false
    readonly property bool likeSupported: Services.PlayerService.likeSupported
    Connections { target: Services.PlayerService
        function onLikeResult(ok) { root.liked = ok }
        function onTrackChanged(title, artist) { root.liked = false } }
    signal lyricClicked(int index)
    signal likeToggled()
    function toggle() { Services.PlayerState.toggle() }
    function close() { Services.PlayerState.close() }
    function fmtTime(sec) {
        if (!sec || sec < 0) return "0:00"
        const m = Math.floor(sec / 60), s = Math.floor(sec % 60)
        return m + ":" + (s < 10 ? "0" : "") + s
    }
    // Nascimento por limiar com smoothstep: sem pop nem salto de
    // derivada nas bordas da faixa. Minimalista/desligada: o fade
    // da superficie governa tudo (reveal = 1, sem atraso em cascata).
    function born(p, at, width) {
        const t = Math.max(0, Math.min(1, (p - at) / (width || 0.22)))
        return t * t * (3 - 2 * t)
    }
    function reveal(at, width) {
        return Motion.continuous ? born(p, at, width) : 1
    }

    readonly property int screenW: root.screen ? root.screen.width : 1920
    readonly property int screenH: root.screen ? root.screen.height : 1080
    // Retangulo da capsula do analisador (origem da morfose).
    readonly property int capW: Config.analyzerTotalWidth(false)
    readonly property int capH: Config.barOpt("thickness")
    readonly property int capY: Config.barOpt("margin")
    // Retangulo expandido (destino da morfose).
    readonly property int expW: Math.min(1140,
                                         screenW - Design.space24 * 2)
    readonly property int expH: Math.min(740,
                                         screenH - Design.surfaceTop
                                         - Design.space24)
    readonly property int expY: Design.surfaceTop
    // Espectro IDENTICO ao da barra, so maior: mesma proporcao
    // (analyzerWidth x barCapsuleHeight, ~11:1). Esticar pra
    // painel alto deformava a montanha em pilares coloridos.
    // Capa grande: coluna esquerda larga, sem vao entre album e
    // progresso (o filler some porque a capa ocupa o espaco).
    readonly property int coverW: Math.max(320, Math.min(420, expH - 320))
    readonly property real stageX: Design.panelPad + coverW + Design.space24
    readonly property real stageW: expW - stageX - Design.panelPad
    readonly property real stageCanvasH: (stageW - Design.space10 * 2)
        * Config.barCapsuleHeight() / Math.max(1, Config.analyzerWidth)
    readonly property real stageH: stageCanvasH + Design.space10 + 44

    property real p: 0
    // Entrada assenta com overshoot (Motion.slow); saida e o reverso
    // exato do caminho, mais curta e SEM overshoot (nada de p
    // negativo encolhendo abaixo da capsula): proporcao exit/enter
    // da tabela Motion. Duracao proporcional a distancia restante:
    // interromper no meio inverte do ponto atual sem rastejar.
    property real animMs: 0
    Behavior on p { NumberAnimation {
        duration: root.animMs
        easing.type: root.open ? Motion.easeReveal : Motion.easeInOut
        easing.overshoot: root.open ? Motion.overshoot : 0 } }
    onOpenChanged: {
        const target = open ? 1 : 0
        const base = Motion.style === "minimalista"
            ? (open ? Motion.enter : Motion.exit)
            : Motion.slow * (open ? 1
                : Motion.exit / Math.max(1, Motion.enter))
        animMs = base * Math.min(1, Math.abs(target - p))
        p = target
    }
    onPChanged: Services.PlayerState.morph = p
    // gp limitado a 0..1 pro conteudo/espectro/raio assentarem;
    // so a superficie usa o overshoot da entrada (p > 1) e respira.
    // Minimalista: sem morfose de geometria, so fade do conjunto.
    readonly property real gp: Motion.continuous
        ? Math.max(0, Math.min(1, p))
        : (open || p > 0.001 ? 1 : 0)  // minimalista: geometria fixa, so fade
    readonly property real gSurface: Motion.continuous
        ? Math.max(0, p) : gp
    readonly property real morphW: capW + (expW - capW) * gSurface
    readonly property real morphH: capH + (expH - capH) * gSurface
    // Menu movivel: destino da morfose e a posicao do mover
    // (ancorada de fabrica, livre depois do arrasto). A capsula
    // continua sendo a origem, o player nasce dela e assenta
    // onde o usuario deixou.
    readonly property real anchoredX: (screenW - expW) / 2
    readonly property real anchoredY: expY
    readonly property real morphY: capY + (mover.posY - capY) * gSurface
    readonly property real morphX: (screenW - capW) / 2
        + (mover.posX - (screenW - capW) / 2) * gSurface
    // Raio da capsula (metade da espessura) pro raio do painel,
    // em smoothstep: nada de pill ate o ultimo instante.
    readonly property real morphRadius: {
        const capR = Math.min(Config.barOpt("radius"), capH / 2)
        return capR + (Design.radiusXl - capR) * born(gp, 0, 1)
    }

    visible: open || p > 0.001
    anchors.top: true; anchors.left: true; anchors.right: true
    // Altura cheia: o player arrastado pra baixo nao pode ser
    // cortado pela janela. Mascara so na superficie, clique fora
    // cai no OutsideCatcher e fecha, como nos outros menus.
    implicitHeight: screenH
    // No arrasto a mascara cobre a tela: cursor fora do player
    // nao perde o gesto (ver MenuMover).
    Item { id: dragMask; anchors.fill: parent }
    mask: Region { item: mover.dragging ? dragMask : surface }
    color: "transparent"; exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: Config.panelBlurActive ? "sirius:player"
        : "siriusnoblur:" + "sirius:player".slice(7)
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand
                                      : WlrKeyboardFocus.None
    OutsideCatcher { active: root.open; onClicked: root.close() }
    Shortcut { sequence: "Escape"; enabled: root.open
        onActivated: root.close() }
    Shortcut { sequence: "Space"; enabled: root.open
        onActivated: Services.PlayerService.toggle() }
    IpcHandler { target: "sirius-player"
        function toggle() { root.toggle() }
        function open() { Services.PlayerState.show() }
        function close() { root.close() } }
    Timer { interval: 1000; repeat: true; running: root.open
        onTriggered: { if (root.player) root.player.positionChanged(); root.lyricTick++ } }

    SiriusSurface {
        id: surface
        width: root.morphW; height: root.morphH
        x: root.morphX; y: root.morphY
        shadowBoost: mover.lift
        rotation: mover.tilt
        transformOrigin: Item.Top
        Behavior on rotation { NumberAnimation {
            duration: 90; easing.type: Motion.easeOut } }
        MenuMover {
            id: mover; z: 20
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.p > 0.9
            menuKey: "player"
            anchoredX: root.anchoredX; anchoredY: root.anchoredY
            menuW: root.expW; menuH: root.expH
            screenW: root.screenW; screenH: root.screenH
            monitor: root.screen ? root.screen.name : ""
            screenX: root.screen ? root.screen.x : 0
            screenY: root.screen ? root.screen.y : 0
            active: root.open && root.p > 0.9
        }
        radius: root.morphRadius
        // Cor nasce a da capsula e vira a do painel: sem troca seca.
        color: Qt.rgba(
            Theme.capsuleColor.r + (Theme.panelColor.r
                - Theme.capsuleColor.r) * root.gp,
            Theme.capsuleColor.g + (Theme.panelColor.g
                - Theme.capsuleColor.g) * root.gp,
            Theme.capsuleColor.b + (Theme.panelColor.b
                - Theme.capsuleColor.b) * root.gp,
            Theme.capsuleColor.a + (Theme.panelColor.a
                - Theme.capsuleColor.a) * root.gp)
        clip: true
        opacity: Motion.continuous ? 1 : root.p
        // Fundo: capa desfocada dela mesma, veu do painel por cima
        // (transparencia alta e gosto do Rafael; legibilidade vem
        // da hierarquia, nao de opacificar).
        Image {
            id: bgArt
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            source: root.player ? (root.player.trackArtUrl || "") : ""
            visible: source !== "" && opacity > 0.01
            opacity: 0.55 * root.reveal(0.18, 0.34)
            layer.enabled: opacity > 0.01
            layer.effect: MultiEffect { blurEnabled: true
                blur: 1.0; blurMax: 64; saturation: 0.35 }
        }
        Rectangle { anchors.fill: parent; color: Theme.panelColor
            opacity: 0.72 * root.reveal(0.18, 0.34) }

        // Espectro: nasce ocupando a capsula inteira (e o
        // analisador) e assenta no topo da coluna direita.
        PlayerStage {
            id: spectrum
            source: root.analyzerSource; lufsM: root.lufsM; lufsI: root.lufsI
            tp: root.tp; corr: root.corr; awake: root.awake
            onTapped: if (root.p > 0.9) root.close()
            // Destino: coluna direita, em cima da letra, na MESMA
            // proporcao da capsula da barra, so maior.
            // Tamanho final fixo + escala: o canvas nao realoca nem
            // redesenha por resize a cada quadro (Liverpool); e o
            // mesmo objeto encolhido na capsula, crescendo ate o
            // destino. Origem no canto: x/y sao o canto visual.
            x: root.stageX * root.gp
            y: Design.panelPad * root.gp
            width: root.stageW; height: root.stageH
            transformOrigin: Item.TopLeft
            transform: Scale {
                xScale: root.capW / Math.max(1, root.stageW)
                    + (1 - root.capW / Math.max(1, root.stageW)) * root.gp
                // yScale pela altura do canvas (sem medidores):
                // no inicio o espectro enche a capsula, medidores
                // ficam clipados abaixo ate nascerem.
                yScale: root.capH / Math.max(1, root.stageCanvasH)
                    + (1 - root.capH / Math.max(1, root.stageCanvasH))
                    * root.gp
            }
            reveal: root.reveal(0.35, 0.25)
            // Crossfade com o analisador da barra: comeca ja no p=0
            // (retangulos alinhados, le como um so) e o central some
            // em p > 0.02, quando este ja esta legivel. Na saida, o
            // reverso: central volta so no fim, alinhado de novo.
            opacity: Motion.continuous ? root.born(root.p, 0, 0.06)
                : root.born(root.p, 0.02, 0.10)
        }

        RowLayout {
            // Tamanho final fixo: o layout nao reflui durante a
            // morfose, a superficie clipa a revelacao.
            x: Design.panelPad; y: Design.panelPad
            width: root.expW - Design.panelPad * 2
            height: root.expH - Design.panelPad * 2
            spacing: Design.space24
            z: 10
            // Coluna esquerda: capa, meta, progresso, transporte.
            ColumnLayout {
                opacity: root.reveal(0.16, 0.30)
                enabled: root.open && root.p > 0.85
                transform: Translate {
                    y: (1 - root.reveal(0.16, 0.30)) * Motion.itemShift }
                Layout.minimumWidth: root.coverW
                Layout.preferredWidth: root.coverW
                Layout.maximumWidth: root.coverW
                Layout.fillWidth: false
                Layout.fillHeight: true
                spacing: Design.space10
                Rectangle {
                    Layout.minimumWidth: root.coverW
                    Layout.preferredWidth: root.coverW
                    Layout.maximumWidth: root.coverW
                    Layout.minimumHeight: root.coverW
                    Layout.preferredHeight: root.coverW
                    Layout.maximumHeight: root.coverW
                    radius: Design.radiusLg; clip: true
                    color: Design.inset
                    Image { anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        source: root.player
                            ? (root.player.trackArtUrl || "") : ""
                        visible: source !== "" }
                    Icon { anchors.centerIn: parent; glyph: "\uf001"
                        font.pixelSize: Design.iconDisplay
                        color: Design.faint
                        visible: !root.player || !root.player.trackArtUrl }
                }
                Label { Layout.fillWidth: true; elide: Text.ElideRight
                    text: root.player
                        ? (root.player.trackTitle || I18n.tr("Nada tocando"))
                        : I18n.tr("Nada tocando")
                    font.pixelSize: Design.textHeading
                    font.weight: Design.weightStrong; color: Design.ink }
                Label { Layout.fillWidth: true; elide: Text.ElideRight
                    text: root.player ? (root.player.trackArtist || "")
                        : I18n.tr("Iniciar reprodução em um app MPRIS")
                    font.pixelSize: Design.textBodyLg; color: Design.muted }
                Label { Layout.fillWidth: true; elide: Text.ElideRight
                    visible: text !== ""
                    text: root.player ? (root.player.trackAlbum || "") : ""
                    font.pixelSize: Design.textSmall; color: Design.faint }
                Item { Layout.fillHeight: true }
                // Progresso com seek.
                ColumnLayout { Layout.fillWidth: true
                    spacing: Design.space4
                    Rectangle { Layout.fillWidth: true; height: 22
                        color: "transparent"
                        Rectangle { anchors.verticalCenter: parent.verticalCenter
                            width: parent.width; height: 7; radius: 3.5
                            color: Qt.rgba(1, 1, 1, 0.25)
                            Rectangle { height: parent.height; radius: 3.5
                                color: "#ffffff"; width: parent.width
                                transformOrigin: Item.Left
                                scale: root.player && root.player.length > 0
                                    ? Math.min(1, root.player.position
                                               / root.player.length) : 0 } }
                        MouseArea { anchors.fill: parent; hoverEnabled: true
                            preventStealing: true
                            cursorShape: Qt.PointingHandCursor
                            function seek(mx) {
                                if (root.player && root.player.canSeek)
                                    root.player.position =
                                        Math.max(0, Math.min(1, mx / width))
                                        * root.player.length }
                            onPressed: mouse => seek(mouse.x)
                            onPositionChanged: mouse => {
                                if (pressed) seek(mouse.x) } } }
                    RowLayout { Layout.fillWidth: true
                        Label { tabular: true
                            text: root.fmtTime(root.player
                                ? root.player.position : 0)
                            font.pixelSize: Design.textCaption
                            color: "#ffffff" }
                        Item { Layout.fillWidth: true }
                        Label { tabular: true
                            text: root.fmtTime(root.player
                                ? root.player.length : 0)
                            font.pixelSize: Design.textCaption
                            color: "#ffffff" } }
                }
                Item { Layout.fillWidth: true; Layout.preferredHeight: 52
                    Row { anchors.right: playBtn.left; anchors.rightMargin: Design.space6
                        anchors.verticalCenter: parent.verticalCenter; spacing: Design.space6
                        PlayerButton { glyph: "\uf074"; size: 40
                            active: !!(root.player && root.player.shuffle)
                            onTapped: if (root.player && root.player.shuffleSupported)
                                root.player.shuffle = !root.player.shuffle }
                        PlayerButton { glyph: "\uf048"; size: 40
                            onTapped: if (root.player) root.player.previous() }
                    }
                    PlayerButton { id: playBtn; primary: true; size: 52
                        anchors.centerIn: parent
                        glyph: root.player && root.player.isPlaying ? "\uf04c" : "\uf04b"
                        onTapped: if (root.player) root.player.togglePlaying() }
                    Row { anchors.left: playBtn.right; anchors.leftMargin: Design.space6
                        anchors.verticalCenter: parent.verticalCenter; spacing: Design.space6
                        PlayerButton { glyph: "\uf051"; size: 40
                            onTapped: if (root.player) root.player.next() }
                        PlayerButton { glyph: "\uf01e"; size: 40
                            active: !!(root.player && root.player.loopState !== 0)
                            onTapped: Services.PlayerService.cycleLoop() }
                        PlayerButton { glyph: "\uf004"; size: 40
                            active: root.liked; enabledBtn: root.likeSupported
                            onTapped: { root.likeToggled(); Services.PlayerService.likeSpotify() } }
                    }
                }
                // Volume do player (MPRIS), sempre visivel.
                RowLayout { Layout.fillWidth: true
                    spacing: Design.space8
                    Icon { glyph: root.player && root.player.volume > 0.01
                            ? "\uf028" : "\uf026"
                        font.pixelSize: Design.icon
                        color: "#ffffff" }
                    Rectangle { Layout.fillWidth: true; height: 22
                        color: "transparent"
                        Rectangle { anchors.verticalCenter: parent.verticalCenter
                            width: parent.width; height: 7; radius: 3.5
                            color: Qt.rgba(1, 1, 1, 0.25)
                            Rectangle { height: parent.height; radius: 3.5
                                color: "#ffffff"; width: parent.width
                                transformOrigin: Item.Left
                                scale: root.player
                                    ? Math.max(0, Math.min(1, root.player.volume || 0)) : 0 } }
                        MouseArea { anchors.fill: parent; hoverEnabled: true
                            preventStealing: true
                            cursorShape: Qt.PointingHandCursor
                            function setVol(mx) {
                                Services.PlayerService.setVolume(mx / width) }
                            onPressed: mouse => setVol(mouse.x)
                            onPositionChanged: mouse => {
                                if (pressed) setVol(mouse.x) } } }
                    Label { tabular: true
                        text: Math.round((root.player
                            ? (root.player.volume || 0) : 0) * 100) + "%"
                        font.pixelSize: Design.textCaption
                        color: "#ffffff" }
                }
            }
            // Coluna direita: respiro do espectro + letra.
            ColumnLayout {
                opacity: root.reveal(0.30, 0.30)
                enabled: root.open && root.p > 0.85
                transform: Translate {
                    y: (1 - root.reveal(0.30, 0.30)) * Motion.itemShift }
                Layout.fillWidth: true; Layout.fillHeight: true
                Layout.minimumWidth: 0
                spacing: Design.space14
                Item { Layout.preferredHeight: root.stageH }
                // Letra sincronizada clicavel; sem sincronia, a
                // plain rolavel; buscando, estado honesto.
                Item {
                    Layout.fillWidth: true; Layout.fillHeight: true
                ListView {
                    id: lyricsView
                    anchors.fill: parent
                    visible: root.lyrics.length > 0
                    clip: true; spacing: Design.space8
                    model: root.lyrics
                    currentIndex: root.currentLyric
                    onCurrentIndexChanged: if (currentIndex >= 0)
                        positionViewAtIndex(currentIndex, ListView.Center)
                    onModelChanged: if (currentIndex >= 0)
                        positionViewAtIndex(currentIndex, ListView.Center)
                    delegate: Label {
                        required property var modelData
                        required property int index
                        width: ListView.view.width
                        wrapMode: Text.WordWrap
                        text: modelData.text || ""
                        font.pixelSize: index === root.currentLyric
                            ? Design.textHeadingSm : Design.textBodyLg
                        font.weight: index === root.currentLyric
                            ? Design.weightStrong : Design.weightBody
                        color: index === root.currentLyric
                            ? Design.ink : Design.faint
                        Behavior on color { ColorAnimation {
                            duration: Motion.fast
                            easing.type: Motion.easeOut } }
                        MouseArea { anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { root.lyricClicked(index); Services.PlayerService.seekTo(modelData.time) } }
                    }
                }
                Flickable {
                    anchors.fill: parent; clip: true
                    visible: root.lyrics.length === 0
                        && root.lyricsPlain !== ""
                    contentWidth: width
                    contentHeight: plainLabel.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    Label { id: plainLabel
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: root.lyricsPlain
                        font.pixelSize: Design.textBodyLg
                        color: Design.muted
                        lineHeight: Design.lineHeightBody }
                }
                SiriusEmptyState { anchors.centerIn: parent
                    glyph: "\uf001"
                    text: root.lyricsLoading
                        ? I18n.tr("Carregando…")
                        : I18n.tr("Sem letra disponível")
                    visible: root.lyrics.length === 0
                        && root.lyricsPlain === "" }
                }
            }
        }
    }
}
