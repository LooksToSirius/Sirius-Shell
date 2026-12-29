pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "../config"
Singleton {
    id: root
    property string current: ""
    function set(path) {
        proc.command = [Quickshell.shellDir + "/scripts/wallpaper.sh", path, Config.scheme, Config.mode]
        proc.running = true
    }
    Process { id: proc; onExited: root.refresh() }
    function refresh() { view.reload() }
    FileView {
        id: view
        path: Quickshell.env("HOME") + "/.local/state/sirius-shell/current-wallpaper"
        watchChanges: true
        onLoaded: root.current = text().trim()
    }
    Component.onCompleted: if (Config.wallpaper) set(Config.wallpaper)
}
