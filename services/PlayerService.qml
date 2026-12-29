pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import QtQuick
import "../config"

// Sirius Player: servico unico sobre o MPRIS existente.
// Design/programacao consomem daqui; nada de Mpris solto pela shell.
Singleton {
    id: root
    readonly property var players: Mpris.players.values
    // Automatico: quem esta tocando; pausado so se nada tocando.
    // Sem seletor, sem nome de fonte na UI.
    readonly property var player: {
        const ps = players
        for (let i = 0; i < ps.length; i++)
            if (ps[i] && ps[i].isPlaying) return ps[i]
        return ps.length > 0 ? ps[0] : null
    }
    readonly property bool playing: !!(player && player.isPlaying)
    readonly property string title: player ? (player.trackTitle || "") : ""
    readonly property string artist: player ? (player.trackArtist || "") : ""
    readonly property string album: player ? (player.trackAlbum || "") : ""
    readonly property string artUrl: player ? (player.trackArtUrl || "") : ""
    readonly property real position: player ? player.position : 0
    readonly property real length: player ? player.length : 0
    readonly property bool canSeek: !!(player && player.canSeek)
    readonly property bool shuffle: !!(player && player.shuffle)
    readonly property int loopState: player ? player.loopState : 0
    property var history: []
    property var lyrics: []
    property string lyricsPlain: ""
    property bool lyricsFound: false
    property bool lyricsLoading: false
    // Chave da letra que esta NA TELA: abrir o player depois de
    // trocar de faixa com ele fechado nao pode mostrar a letra
    // velha ate a resposta chegar.
    property string _lyricsShownKey: ""
    signal trackChanged(string title, string artist)
    signal likeResult(bool ok)
    // Curtir so de verdade: token do usuario + faixa do Spotify.
    property bool _tokenPresent: false
    readonly property bool _isSpotify: {
        if (!player) return false
        const id = String(player.identity || "").toLowerCase()
        const tid = player.metadata
            ? String(player.metadata["mpris:trackid"] || "") : ""
        return id.indexOf("spotify") >= 0 || tid.indexOf("spotify") >= 0
    }
    readonly property bool likeSupported: _tokenPresent && _isSpotify
    FileView {
        path: Quickshell.env("HOME") + "/.config/sirius-shell/spotify-token"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root._tokenPresent = text().trim().length > 0
        onLoadFailed: root._tokenPresent = false
    }

    function toggle() { if (player) player.togglePlaying() }
    function next() { if (player) player.next() }
    function previous() { if (player) player.previous() }
    function seekTo(sec) { if (player && player.canSeek)
        player.position = Math.max(0, Math.min(length, sec)) }
    function toggleShuffle() { if (player && player.shuffleSupported)
        player.shuffle = !player.shuffle }
    function cycleLoop() { if (player && player.loopSupported)
        player.loopState = loopState === 0 ? 2 : loopState === 2 ? 1 : 0 }
    function setVolume(v) { if (player && player.volume !== undefined)
        player.volume = Math.max(0, Math.min(1, v)) }
    function currentLyricIndex() {
        let idx = -1
        for (let i = 0; i < lyrics.length; i++)
            if (position >= lyrics[i].t) idx = i; else break
        return idx
    }
    property string _likeReqKey: ""
    property var _likePending: null  // {key, command} aguardando o processo
    function likeSpotify() {
        if (!likeSupported) return
        // Comando e chave capturados no disparo: trocar de faixa
        // com o processo rodando nao perde o like (fila de 1) nem
        // aplica o resultado na faixa errada.
        const cmd = ["python3", Quickshell.shellDir + "/scripts/spotify-like.py",
            root.player && root.player.metadata
                ? String(root.player.metadata["mpris:trackid"] || "") : ""]
        if (likeProc.running) {
            root._likePending = { key: root.trackKey(), command: cmd }
            return
        }
        root._likeReqKey = root.trackKey()
        likeProc.command = cmd
        likeProc.running = true
    }

    property string _lastKey: ""
    property string _lyricsReqKey: ""
    property string _lyricsKey: ""  // chave ja buscada (player aberto)
    property bool _lyricsPending: false  // faixa trocou com fetch em voo
    function trackKey() {
        // Album + trackid entram: live/remaster com mesmo titulo e
        // artista nao herda letra/like da versao de estudio.
        const tid = root.player && root.player.metadata
            ? String(root.player.metadata["mpris:trackid"] || "") : ""
        return root.title + "|" + root.artist + "|" + root.album + "|" + tid
    }
    function fetchLyrics() {
        const key = root.trackKey()
        if (!PlayerState.open || key === "|||"
                || (root._lyricsKey === key
                    && root._lyricsShownKey === key)) return
        if (root._lyricsShownKey !== key) {
            // Letra de outra faixa nunca fica na tela esperando.
            root.lyrics = []; root.lyricsPlain = ""
            root.lyricsFound = false; root._lyricsShownKey = key
        }
        if (lyricsProc.running) {
            // Trocar o command de processo rodando nao reinicia:
            // marca pendente e busca a faixa nova ao sair.
            root._lyricsPending = true
            root.lyricsLoading = true
            return
        }
        root._lyricsPending = false
        root._lyricsReqKey = key
        root.lyricsLoading = true
        lyricsProc.command = ["python3", Quickshell.shellDir + "/scripts/lyrics.py",
            root.artist, root.title, root.album, String(Math.round(root.length))]
        lyricsProc.running = true
    }
    Connections { target: PlayerState
        function onOpenChanged() { root.fetchLyrics() } }
    Timer { interval: 1000; repeat: true
        running: PlayerState.open || Config.playerTrackOsd
        onTriggered: {
            const key = root.trackKey()
            if (key !== "|||" && key !== root._lastKey) {
                root._lastKey = key
                root.history = [{title: root.title, artist: root.artist,
                    art: root.artUrl}].concat(root.history).slice(0, 30)
                root.trackChanged(root.title, root.artist)
                root.lyrics = []; root.lyricsFound = false; root.lyricsPlain = ""
                root._lyricsShownKey = ""
                root._lyricsKey = ""
                // Letra so com o player aberto; OSD nao busca rede.
                root.fetchLyrics()
            }
        } }
    Process { id: lyricsProc
        stdout: StdioCollector { onStreamFinished: {
            if (root._lyricsReqKey !== root.trackKey()) {
                // Faixa trocou em voo: descarta e busca a nova
                // (onExited dispara; callLater cobre a ordem inversa).
                root._lyricsPending = true
                Qt.callLater(() => {
                    if (root._lyricsPending && !lyricsProc.running) {
                        root._lyricsPending = false
                        root.fetchLyrics()
                    }
                })
                return
            }
            root.lyricsLoading = false
            try { const d = JSON.parse(text)
                root.lyrics = d.synced || []
                root.lyricsPlain = d.plain || ""
                root.lyricsFound = !!d.found
                root._lyricsShownKey = root._lyricsReqKey
                // Erro transitorio nao marca como buscado: fechar
                // e abrir o player tenta de novo.
                if (!d.error) root._lyricsKey = root._lyricsReqKey
            } catch (e) {}
        } }
        onExited: if (root._lyricsPending) {
            root._lyricsPending = false
            root.fetchLyrics()
        } }
    Process { id: likeProc
        stdout: StdioCollector { onStreamFinished: {
            if (root._likeReqKey !== root.trackKey()) return  // faixa trocou
            try { root.likeResult(!!JSON.parse(text).ok) }
            catch (e) { root.likeResult(false) }
        } }
        onExited: if (root._likePending) {
            const pending = root._likePending
            root._likePending = null
            root._likeReqKey = pending.key
            likeProc.command = pending.command
            likeProc.running = true
        } }
}
