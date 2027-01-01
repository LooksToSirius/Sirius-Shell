pragma Singleton
import Quickshell
import QtQuick
import "screens.js" as Routing

// Monitores sem duplicar servico: barra e fundo por tela, painel
// e servico uma vez so. A barra de cada monitor registra atividade
// (hover/clique) e pede abertura; quem hospeda os paineis e a
// barra do monitor primario, que abre a superficie na tela ativa
// quando o painel aceita screenOverride.
Singleton {
    id: root
    readonly property var screens: Quickshell.screens || []
    readonly property var names: screens.map(s => s.name)
    readonly property string primaryName: Routing.primaryName(names)
    property string requestedName: ""
    readonly property string activeName:
        Routing.activeName(names, requestedName)
    readonly property var primaryScreen: screenByName(primaryName)
    readonly property var activeScreen: screenByName(activeName)
    readonly property bool multi: screens.length > 1

    signal openRequested(string name, string screenName)

    function screenByName(name) {
        for (const s of screens) if (s.name === name) return s
        return screens.length > 0 ? screens[0] : null
    }
    function isHost(name) { return Routing.isHost(names, name) }
    function noteActivity(name) {
        if (name && names.indexOf(name) >= 0) requestedName = name
    }
    function requestOpen(name, screenName) {
        noteActivity(screenName)
        openRequested(name, activeName)
    }
}
