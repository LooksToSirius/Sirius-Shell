pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "../config"
Singleton {
    id: root
    property string current: ""
    property string pending: ""
    function set(path) {
        if (proc.running) { pending = path; return }
        proc.command = [Quickshell.shellDir + "/scripts/wallpaper.sh", path, Config.scheme, Config.mode]
        proc.running = true
    }
    Process { id: proc; onExited: {
        root.refresh()
        if (root.pending) { const p = root.pending; root.pending = ""; root.set(p) }
    } }
    function refresh() { view.reload() }
    FileView {
        id: view
        path: Quickshell.env("HOME") + "/.local/state/sirius-shell/current-wallpaper"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.current = text().trim()
    }
    Component.onCompleted: if (Config.wallpaper) set(Config.wallpaper)
}
