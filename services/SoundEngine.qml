import Quickshell
import QtQuick
import QtMultimedia

// Motor de sons: vozes SoundEffect pre-carregadas e reutilizadas
// dentro do processo da shell. Nenhum processo novo por clique.
// Este arquivo so e importado pelo Loader de Sounds.qml quando o
// perfil nao e silencioso: perfil silencioso tem custo zero, nem
// o QtMultimedia entra no processo.
//
// Polifonia limitada a 4 vozes: som de prioridade baixa e
// descartado se ja houver 4 tocando; alarme e erro (prioridade
// alta) param a voz mais antiga.
Item {
    id: root
    property var voices: ({})   // arquivo -> SoundEffect
    property var playing: []    // [{file, at, priority}]

    Component {
        id: voiceFactory
        SoundEffect { loops: 1 }
    }

    function voiceFor(file) {
        if (voices[file]) return voices[file]
        const v = voiceFactory.createObject(root, {
            source: Qt.resolvedUrl("../assets/sounds/" + file + ".wav")
        })
        const next = {}
        for (const k in voices) next[k] = voices[k]
        next[file] = v
        voices = next
        return v
    }

    // Pre-carrega o nucleo essencial depois da barra visivel, pra
    // primeira notificacao nao pagar leitura de disco no clique.
    function preload(files) {
        for (const f of files) voiceFor(f)
    }

    function play(file, gain, priority) {
        const now = Date.now()
        playing = playing.filter(p => {
            const v = voices[p.file]
            return v && v.playing
        })
        if (playing.length >= 4) {
            if ((priority || 0) < 2) return false
            const oldest = playing[0]
            if (voices[oldest.file]) voices[oldest.file].stop()
            playing = playing.slice(1)
        }
        const v = voiceFor(file)
        if (!v) return false
        v.volume = Math.max(0, Math.min(1, gain))
        v.play()
        playing = playing.concat([{ file: file, at: now,
            priority: priority || 0 }])
        return true
    }
}
