import Quickshell
import QtQuick
import "modules/background"
import "modules/bar"
import "modules/analyzer"
import "modules/dock"
import "modules/osd"
import "modules/lock"
import "modules/desktop"
import "config"
ShellRoot {
    Background {}
    Desktop {}
    Bar { id: bar }
    Analyzer { onTapped: bar.openOnly("media") }
    Dock {}
    // Notifications ja instanciado em modules/bar/Bar.qml (toggle/historico na barra)
    Osd {}
    Lock {}
}
