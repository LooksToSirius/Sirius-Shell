import Quickshell
import QtQuick
import "modules/background"
import "modules/bar"
import "modules/analyzer"
import "modules/dock"
import "modules/osd"
import "modules/player"
import "services"
import "modules/lock"
import "modules/desktop"
import "config"
ShellRoot {
    Background {}
    Desktop {}
    Bar { id: bar }
    Analyzer { id: analyzer
        onTapped: Config.playerEnabled ? bar.openOnly("player")
            : bar.openOnly("media")
        onMenuTapped: bar.openOnly("media") }
    Player { id: player; onMenuRequested: bar.openOnly("media")
        levels: analyzer.levels; lufsM: analyzer.lufsM
        lufsI: analyzer.lufsI; tp: analyzer.tp; corr: analyzer.corr
        awake: analyzer.awake }
    Dock {}
    // Notifications ja instanciado em modules/bar/Bar.qml (toggle/historico na barra)
    Osd {}
    Lock {}
}
