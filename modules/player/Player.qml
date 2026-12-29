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
// expande a MESMA capsula; ela cresce pra baixo em coluna unica:
// capa em cima, controles, analisador e letra nascem ao redor sem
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
    property bool awake: true
    property int lyricTick: 0
    readonly property var lyrics: Services.PlayerService.lyrics.map(
        function (l) { return { time: l.t, text: l.text } })
    readonly property int currentLyric: lyricTick >= 0
        ? Services.PlayerService.currentLyricIndex() : -1
    property bool liked: false
    readonly property bool likeSupported: true
    Connections { target: Services.PlayerService
        function onLikeResult(ok) { root.liked = ok } }
    signal lyricClicked(int index)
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
    readonly property int expW: Math.min(620,
                                         screenW - Design.space24 * 2)
    readonly property int expH: Math.min(920,
                                         screenH - Design.surfaceTop
                                         - Design.space24)
    readonly property int expY: Design.surfaceTop
    // Espectro IDENTICO ao da barra, so maior: mesma proporcao
    // (analyzerWidth x barCapsuleHeight, ~11:1). Esticar pra
    // painel alto deformava a montanha em pilares coloridos.
    // Layout vertical (Rafael): capa em cima, controles,
    // analisador, letra. Coluna unica centrada, sem buraco:
    // a letra absorve o resto da altura.
    readonly property int coverW: Math.max(280,
        Math.min(400, expW - Design.panelPad * 2 - 80, expH - 520))
    readonly property real stageX: Design.panelPad
    readonly property real stageW: expW - Design.panelPad * 2
    // Y do analisador = soma exata dos blocos acima dele na coluna
    // (capa + meta 28/22/18 + progresso 40 + transporte 52 +
    // volume 22, respiros space14/space8 entre eles).
    readonly property real stageY: Design.panelPad + coverW
        + Design.space14 + 28 + Design.space8 + 22 + Design.space8 + 18
        + Design.space14 + 40 + Design.space8 + 52 + Design.space8 + 22
        + Design.space14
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
            // Destino: abaixo dos controles, em cima da letra, na
            // MESMA proporcao da capsula da barra, so maior.
            x: root.stageX * root.gp
            y: root.stageY * root.gp
            width: root.morphW * (1 - root.gp) + root.stageW * root.gp
            height: root.morphH * (1 - root.gp) + root.stageH * root.gp
            // Crossfade curto com o analisador da barra: este espectro
            // so legivel quando o central ja migrou (p > 0.02).
            opacity: Math.min(1, Math.max(0, (root.p - 0.02) / 0.08))
        }

        ColumnLayout {
            // Tamanho final fixo: o layout nao reflui durante a
            // morfose, a superficie clipa a revelacao. Coluna
            // unica: capa, meta, controles, analisador, letra.
            x: Design.panelPad; y: Design.panelPad
            width: root.expW - Design.panelPad * 2
            height: root.expH - Design.panelPad * 2
            spacing: 0
            opacity: root.born(root.p, 0.22)
            z: 10
            visible: opacity > 0.01
            Rectangle {
                    Layout.alignment: Qt.AlignHCenter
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
            Item { Layout.preferredHeight: Design.space14 }
            Label { Layout.fillWidth: true; elide: Text.ElideRight
                    Layout.preferredHeight: 28
                    horizontalAlignment: Text.AlignHCenter
                    text: root.player
                        ? (root.player.trackTitle || I18n.tr("Nada tocando"))
                        : I18n.tr("Nada tocando")
                    font.pixelSize: Design.textHeading
                    font.weight: Design.weightStrong; color: Design.ink }
            Item { Layout.preferredHeight: Design.space8 }
            Label { Layout.fillWidth: true; elide: Text.ElideRight
                    Layout.preferredHeight: 22
                    horizontalAlignment: Text.AlignHCenter
                    text: root.player ? (root.player.trackArtist || "")
                        : I18n.tr("Iniciar reprodução em um app MPRIS")
                    font.pixelSize: Design.textBodyLg; color: Design.muted }
            Item { Layout.preferredHeight: Design.space8 }
            Label { Layout.fillWidth: true; elide: Text.ElideRight
                    Layout.preferredHeight: 18
                    horizontalAlignment: Text.AlignHCenter
                    text: root.player ? (root.player.trackAlbum || "") : ""
                    font.pixelSize: Design.textSmall; color: Design.faint }
            Item { Layout.preferredHeight: Design.space14 }
            // Progresso com seek.
            ColumnLayout { Layout.fillWidth: true
                    Layout.preferredHeight: 40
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
                            text: root.fmtTime(root.player
                                ? root.player.length : 0)
                            font.pixelSize: Design.textCaption
                            color: Design.muted } }
                }
            Item { Layout.preferredHeight: Design.space8 }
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
            Item { Layout.preferredHeight: Design.space8 }
            // Volume do player (MPRIS), sempre visivel.
            RowLayout { Layout.fillWidth: true
                    Layout.preferredHeight: 22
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
            Item { Layout.preferredHeight: Design.space14 }
            // Respiro do analisador (PlayerStage flutua aqui).
            Item { Layout.preferredHeight: root.stageH }
            Item { Layout.preferredHeight: Design.space14 }
            // Letra sincronizada clicavel.
            ListView {
                    Layout.fillWidth: true; Layout.fillHeight: true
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
        }
    }
}
