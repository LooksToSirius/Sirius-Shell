pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "../config"

// Perfil de quem usa a shell, lido do sistema da pessoa por
// scripts/profile.py. Nome exibido e foto sao configuraveis em
// Configuracoes > Perfil; sem foto, a UI cai para a inicial.
Singleton {
    id: root
    property string username: ""
    property string systemName: ""
    property string hostname: ""
    property string distro: ""
    property string distroId: ""
    property int uptime: 0
    property string avatarPath: ""

    readonly property string displayName:
        Config.profileDisplayName.trim() !== ""
            ? Config.profileDisplayName.trim() : systemName
    readonly property string initial:
        displayName !== "" ? displayName.charAt(0).toUpperCase() : "?"
    // Logo do botao de inicio: escolha salva vence; sem escolha,
    // a distro detectada; sem deteccao, Arch como ultimo recurso.
    readonly property string effectiveLogo:
        Config.logoDistro !== "" ? Config.logoDistro
            : distroId !== "" ? distroId : "archlinux"
    // Avatar: foto propria ou do sistema, inicial, ou variante
    // da logo da Sirius escolhida. Modo desconhecido cai para
    // foto; valor antigo de logo de distro ou desconhecido cai
    // para a logo do tema. Nunca mostra dado de outra pessoa.
    readonly property string avatarMode:
        ["photo", "initial", "logo"].includes(Config.profileAvatarMode)
            ? Config.profileAvatarMode : "photo"
    readonly property string avatarLogo:
        Config.avatarLogos.some(v => v.id === Config.profileAvatarLogo)
            ? Config.profileAvatarLogo : "sirius-tema"
    readonly property string machineLine: {
        const parts = []
        if (hostname !== "") parts.push(hostname)
        if (distro !== "") parts.push(distro)
        return parts.join(" · ")
    }

    function refresh() { proc.running = true }

    Process { id: proc
        command: ["python3", Quickshell.shellDir + "/scripts/profile.py",
            "--avatar", Config.profileAvatarPath]
        stdout: StdioCollector { onStreamFinished: {
            try {
                const d = JSON.parse(text)
                root.username = d.username || ""
                root.systemName = d.name || d.username || ""
                root.hostname = d.hostname || ""
                root.distro = d.distro || ""
                root.distroId = d.distroId || ""
                root.uptime = d.uptime || 0
                root.avatarPath = d.avatar || ""
            } catch (e) {}
        } } }

    Connections { target: Config
        function onProfileAvatarPathChanged() { root.refresh() } }

    Component.onCompleted: refresh()
}
