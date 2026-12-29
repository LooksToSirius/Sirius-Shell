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
    function likeSpotify() {
        if (!likeSupported) return
        // Chave capturada no disparo: resultado velho e descartado.
        root._likeReqKey = root.trackKey()
        likeProc.command = ["python3", Quickshell.shellDir + "/scripts/spotify-like.py",
            root.player && root.player.metadata
                ? String(root.player.metadata["mpris:trackid"] || "") : ""]
        likeProc.running = true
    }

    property string _lastKey: ""
    property string _lyricsReqKey: ""
    property string _lyricsKey: ""  // chave ja buscada (player aberto)
    function trackKey() { return root.title + "|" + root.artist }
    function fetchLyrics() {
        const key = root.trackKey()
        if (!PlayerState.open || key === "|"
                || root._lyricsKey === key) return
        root._lyricsKey = key
        root._lyricsReqKey = key
        lyricsProc.command = ["python3", Quickshell.shellDir + "/scripts/lyrics.py",
            root.artist, root.title, root.album, String(Math.round(root.length))]
        lyricsProc.running = true
    }
    Connections { target: PlayerState
        function onOpenChanged() { root.fetchLyrics() } }
    Timer { interval: 1000; repeat: true
        running: PlayerState.open || Config.playerTrackOsd
        onTriggered: {
            const key = root.title + "|" + root.artist
            if (key !== "|" && key !== root._lastKey) {
                root._lastKey = key
                root.history = [{title: root.title, artist: root.artist,
                    art: root.artUrl}].concat(root.history).slice(0, 30)
                root.trackChanged(root.title, root.artist)
                root.lyrics = []; root.lyricsFound = false; root.lyricsPlain = ""
                root._lyricsKey = ""
                // Letra so com o player aberto; OSD nao busca rede.
                root.fetchLyrics()
            }
        } }
    Process { id: lyricsProc
        stdout: StdioCollector { onStreamFinished: {
            if (root._lyricsReqKey !== root.trackKey()) return  // faixa trocou
            try { const d = JSON.parse(text)
                root.lyrics = d.synced || []
                root.lyricsPlain = d.plain || ""
                root.lyricsFound = !!d.found
            } catch (e) {}
        } } }
    Process { id: likeProc
        stdout: StdioCollector { onStreamFinished: {
            if (root._likeReqKey !== root.trackKey()) return  // faixa trocou
            try { root.likeResult(!!JSON.parse(text).ok) }
            catch (e) { root.likeResult(false) }
        } } }
}
