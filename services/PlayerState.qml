pragma Singleton
import Quickshell
import QtQuick
import "../config"
// Estado do Sirius Player: so estado, sem processo/timer/polling.
// Fechado, nada roda alem do analisador que ja rodava.
Singleton {
    id: root
    property bool open: false
    property bool stage: false
    // Progresso da morfose (0 barra, 1 player): o analisador central
    // le isto pra migrar — um espectro so na tela.
    property real morph: 0
    signal opened()
    signal closed()
    function toggle() { open ? close() : show() }
    function show() {
        if (!Config.playerEnabled) return
        if (!open) { stage = Config.playerStageOnOpen; open = true; opened() }
    }
    function close() {
        if (open) { open = false; stage = false; closed() }
    }
    function toggleStage() { if (open) stage = !stage }
}
