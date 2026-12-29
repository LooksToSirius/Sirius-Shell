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
    function likeSpotify() {
        // So com token configurado pelo usuario; sem inventar login.
        likeProc.running = true
    }

    property string _lastKey: ""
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
                lyricsProc.command = ["python3", Quickshell.shellDir + "/scripts/lyrics.py",
                    root.artist, root.title, root.album, String(Math.round(root.length))]
                lyricsProc.running = true
            }
        } }
    Process { id: lyricsProc
        stdout: StdioCollector { onStreamFinished: {
            try { const d = JSON.parse(text)
                root.lyrics = d.synced || []
                root.lyricsPlain = d.plain || ""
                root.lyricsFound = !!d.found
            } catch (e) {}
        } } }
    Process { id: likeProc
        command: ["python3", Quickshell.shellDir + "/scripts/spotify-like.py",
            root.player && root.player.metadata
                ? String(root.player.metadata["mpris:trackid"] || "") : ""]
        stdout: StdioCollector { onStreamFinished: {
            try { root.likeResult(!!JSON.parse(text).ok) }
            catch (e) { root.likeResult(false) }
        } } }
}
