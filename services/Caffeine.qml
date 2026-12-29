pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
// Modo cafeina: impede idle/suspensao enquanto ativo.
// systemd-inhibit --what=idle segura um lock do logind;
// o hypridle dele respeita (ignore_systemd_inhibit=false), entao
// lock de tela (600s), dpms (660s) e suspend (900s) nao disparam.
// Desligar mata o processo e libera o lock na hora; o idle normal
// volta exatamente como estava. Nao persiste entre reinicios da shell.
Singleton {
    id: root
    property bool active: false
    function toggle() { active = !active }
    Process {
        id: inhibit
        command: ["systemd-inhibit", "--what=idle",
            "--who=Sirius Shell", "--why=Modo cafeina",
            "--mode=block", "sleep", "infinity"]
        running: root.active
        onExited: if (root.active) root.active = false
    }
    IpcHandler {
        target: "sirius-caffeine"
        function toggle() { root.toggle() }
        function on() { root.active = true }
        function off() { root.active = false }
        function status(): string { return root.active ? "on" : "off" }
    }
}
