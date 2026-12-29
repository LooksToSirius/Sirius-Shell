pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "../config"

// Caps/Num Lock: scripts/locks.py le os LEDs do kernel e emite
// uma linha por mudanca. A linha inicial so semeia o estado —
// aviso so em mudanca de verdade, nunca no boot.
Singleton {
    id: root
    property bool caps: false
    property bool num: false
    property bool available: true
    signal capsChangedTo(bool on)
    signal numChangedTo(bool on)

    Process {
        command: ["python3", Quickshell.shellDir + "/scripts/locks.py"]
        running: Config.lockOsdEnabled
        stdout: SplitParser {
            onRead: line => {
                let d
                try { d = JSON.parse(line) } catch (e) { return }
                if (d.available === false) { root.available = false; return }
                root.available = true
                if (d.caps !== null && d.caps !== undefined) root.caps = d.caps
                if (d.num !== null && d.num !== undefined) root.num = d.num
                if (d.initial) return
                if (d.changed === "caps") root.capsChangedTo(root.caps)
                else if (d.changed === "num") root.numChangedTo(root.num)
            }
        }
    }
}
