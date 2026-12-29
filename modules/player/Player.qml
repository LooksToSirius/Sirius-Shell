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
// lyrics [{time,text}] + currentLyric, queue [{title,artist}],
// liked/likeSupported. Sinais: lyricClicked, queueClicked,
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
    property bool awake: true
    property int lyricTick: 0
    readonly property var lyrics: Services.PlayerService.lyrics.map(
        function (l) { return { time: l.t, text: l.text } })
    readonly property int currentLyric: lyricTick >= 0
        ? Services.PlayerService.currentLyricIndex() : -1
    readonly property var queue: Services.PlayerService.history
    property bool liked: false
    readonly property bool likeSupported: true
    Connections { target: Services.PlayerService
        function onLikeResult(ok) { root.liked = ok } }
    property string sideTab: "letra"   // letra | fila
    signal lyricClicked(int index)
    signal queueClicked(int index)
    signal likeToggled()
    function toggle() { Services.PlayerState.toggle() }
    function close() { Services.PlayerState.close() }
    function fmtTime(sec) {
        if (!sec || sec < 0) return "0:00"
        const m = Math.floor(sec / 60), s = Math.floor(sec % 60)
        return m + ":" + (s < 10 ? "0" : "") + s
    }
    // Nascimento por limiar: conteudo surge em faixas do progresso.
    function born(p, at) {
        return Math.max(0, Math.min(1, (p - at) / 0.22))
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
    readonly property real stageX: Design.panelPad + 320 + Design.space24
    readonly property real stageW: expW - stageX - Design.panelPad
    readonly property real stageCanvasH: (stageW - Design.space10 * 2)
        * Config.barCapsuleHeight() / Math.max(1, Config.analyzerWidth)
    readonly property real stageH: stageCanvasH + Design.space10 + 44

    property real p: 0
    Behavior on p { NumberAnimation {
        duration: Motion.style === "minimalista" ? Motion.enter
            : Motion.slow
        easing.type: Motion.easeReveal
        easing.overshoot: Motion.overshoot } }
    onOpenChanged: p = open ? 1 : 0
    onPChanged: Services.PlayerState.morph = p
    // Minimalista: sem morfose de geometria, so fade do conjunto.
    readonly property real gp: Motion.continuous ? p : (open ? 1 : 0)
    readonly property real morphW: capW + (expW - capW) * gp
    readonly property real morphH: capH + (expH - capH) * gp
    readonly property real morphY: capY + (expY - capY) * gp

    visible: open || p > 0.01
    anchors.top: true; anchors.left: true; anchors.right: true
    implicitHeight: expY + expH + Design.space24
    color: "transparent"; exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: Config.panelBlur ? "sirius:player"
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
        x: (parent.width - width) / 2; y: root.morphY
        radius: Design.radiusPill
            + (Design.radiusXl - Design.radiusPill) * root.gp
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
            opacity: 0.55 * root.born(root.p, 0.30)
            layer.enabled: true
            layer.effect: MultiEffect { blurEnabled: true
                blur: 1.0; blurMax: 64; saturation: 0.35 }
        }
        Rectangle { anchors.fill: parent; color: Theme.panelColor
            opacity: 0.72 }

        // Espectro: nasce ocupando a capsula inteira (e o
        // analisador) e assenta no topo da coluna direita.
        PlayerStage {
            id: spectrum
            source: root.analyzerSource; lufsM: root.lufsM; lufsI: root.lufsI
            tp: root.tp; corr: root.corr; awake: root.awake
            onTapped: if (root.p > 0.9) root.close()
            // Destino: coluna direita, em cima da letra, na MESMA
            // proporcao da capsula da barra, so maior.
            x: root.stageX * root.gp
            y: Design.panelPad * root.gp
            width: root.morphW * (1 - root.gp) + root.stageW * root.gp
            height: root.morphH * (1 - root.gp) + root.stageH * root.gp
            // Crossfade curto com o analisador da barra: este espectro
            // so legivel quando o central ja migrou (p > 0.02).
            opacity: Math.min(1, Math.max(0, (root.p - 0.02) / 0.08))
        }

        RowLayout {
            // Tamanho final fixo: o layout nao reflui durante a
            // morfose, a superficie clipa a revelacao.
            x: Design.panelPad; y: Design.panelPad
            width: root.expW - Design.panelPad * 2
            height: root.expH - Design.panelPad * 2
            spacing: Design.space24
            opacity: root.born(root.p, 0.22)
            z: 10
            visible: opacity > 0.01
            // Coluna esquerda: capa, meta, progresso, transporte.
            ColumnLayout {
                Layout.minimumWidth: 320
                Layout.preferredWidth: 320
                Layout.maximumWidth: 320
                Layout.fillWidth: false
                Layout.fillHeight: true
                spacing: Design.space10
                Rectangle {
                    Layout.minimumWidth: 320
                    Layout.preferredWidth: 320
                    Layout.maximumWidth: 320
                    Layout.minimumHeight: 320
                    Layout.preferredHeight: 320
                    Layout.maximumHeight: 320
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
                            color: Design.surface3
                            Rectangle { height: parent.height; radius: 3.5
                                color: Theme.primary; width: parent.width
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
                            color: Design.muted }
                        Item { Layout.fillWidth: true }
                        Label { tabular: true
                            text: root.player && root.player.isPlaying
                                ? I18n.tr("Tocando agora")
                                : I18n.tr("Pausado")
                            font.pixelSize: Design.textCaption
                            color: Design.faint }
                        Item { Layout.fillWidth: true }
                        Label { tabular: true
                            text: root.fmtTime(root.player
                                ? root.player.length : 0)
                            font.pixelSize: Design.textCaption
                            color: Design.muted } }
                }
                RowLayout { Layout.alignment: Qt.AlignHCenter
                    spacing: Design.space6
                    PlayerButton { glyph: "\uf074"; size: 40
                        active: !!(root.player && root.player.shuffle)
                        onTapped: if (root.player
                            && root.player.shuffleSupported)
                            root.player.shuffle = !root.player.shuffle }
                    PlayerButton { glyph: "\uf048"; size: 40
                        onTapped: if (root.player) root.player.previous() }
                    PlayerButton { primary: true; size: 52
                        glyph: root.player && root.player.isPlaying
                            ? "\uf04c" : "\uf04b"
                        onTapped: if (root.player)
                            root.player.togglePlaying() }
                    PlayerButton { glyph: "\uf051"; size: 40
                        onTapped: if (root.player) root.player.next() }
                    PlayerButton { glyph: "\uf01e"; size: 40
                        active: !!(root.player
                            && root.player.loopState !== 0)
                        onTapped: Services.PlayerService.cycleLoop() }
                    PlayerButton { glyph: "\uf004"; size: 40
                        active: root.liked
                        enabledBtn: root.likeSupported
                        onTapped: { root.likeToggled(); Services.PlayerService.likeSpotify() } }
                }
                // Volume do player (MPRIS), sempre visivel.
                RowLayout { Layout.fillWidth: true
                    spacing: Design.space8
                    Icon { glyph: root.player && root.player.volume > 0.01
                            ? "\uf028" : "\uf026"
                        font.pixelSize: Design.iconMd
                        color: Design.muted }
                    Rectangle { Layout.fillWidth: true; height: 22
                        color: "transparent"
                        Rectangle { anchors.verticalCenter: parent.verticalCenter
                            width: parent.width; height: 7; radius: 3.5
                            color: Design.surface3
                            Rectangle { height: parent.height; radius: 3.5
                                color: Theme.primary; width: parent.width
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
                        color: Design.muted }
                }
            }
            // Coluna direita: respiro do espectro + letra/fila.
            ColumnLayout {
                Layout.fillWidth: true; Layout.fillHeight: true
                Layout.minimumWidth: 0
                spacing: Design.space14
                Item { Layout.preferredHeight: root.stageH }
                RowLayout { spacing: Design.space8
                    visible: Services.PlayerService.players.length > 1
                    Repeater { model: Services.PlayerService.players
                        SiriusChip { required property var modelData
                            required property int index
                            text: modelData.identity || ("Player " + (index + 1))
                            selected: Services.PlayerService.playerIdx === index
                            onTapped: Services.PlayerService.selectPlayer(index) } } }
                RowLayout { spacing: Design.space8
                    SiriusChip { text: I18n.tr("Letra")
                        selected: root.sideTab === "letra"
                        onTapped: root.sideTab = "letra" }
                    SiriusChip { text: I18n.tr("Fila")
                        selected: root.sideTab === "fila"
                        onTapped: root.sideTab = "fila" }
                    Item { Layout.fillWidth: true }
                    PlayerButton { glyph: "\uf00d"; size: 36
                        onTapped: root.close() }
                }
                // Letra sincronizada clicavel.
                ListView {
                    Layout.fillWidth: true; Layout.fillHeight: true
                    visible: root.sideTab === "letra"
                    clip: true; spacing: Design.space8
                    model: root.lyrics
                    currentIndex: root.currentLyric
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
                    SiriusEmptyState { anchors.centerIn: parent
                        glyph: "\uf001"
                        text: I18n.tr("Sem letra disponível")
                        visible: root.lyrics.length === 0 }
                }
                // Fila viva (quem alimenta e a implementacao).
                ListView {
                    Layout.fillWidth: true; Layout.fillHeight: true
                    visible: root.sideTab === "fila"
                    clip: true; spacing: Design.space4
                    model: root.queue
                    delegate: SiriusRow {
                        required property var modelData
                        required property int index
                        width: ListView.view.width
                        glyph: "\uf001"
                        text: modelData.title || ""
                        subtitle: modelData.artist || ""
                        onTapped: root.queueClicked(index)
                    }
                    SiriusEmptyState { anchors.centerIn: parent
                        glyph: "\uf001"
                        text: I18n.tr("Fila indisponível neste player")
                        visible: root.queue.length === 0 }
                }
            }
        }
    }
}
