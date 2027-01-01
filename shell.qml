import Quickshell
import QtQuick
import "modules/background"
import "modules/bar"
import "modules/analyzer"
import "modules/osd"
import "modules/player"
import "services"
import "modules/lock"
import "modules/desktop"
import "modules/shelf"
import "config"
ShellRoot {
    // Fontes embutidas (assets/fonts, licencas junto): sem elas os
    // icones viram caixinha em distro sem os pacotes (Fedora/Debian).
    // FontLoader registra a familia no processo; fonte do sistema
    // com o mesmo nome continua valendo fora da shell.
    FontLoader { source: Qt.resolvedUrl("assets/fonts/Lexend.ttf") }
    FontLoader { source: Qt.resolvedUrl("assets/fonts/JetBrainsMonoNerdFont-Regular.ttf") }
    FontLoader { source: Qt.resolvedUrl("assets/fonts/JetBrainsMonoNerdFont-Bold.ttf") }
    FontLoader { source: Qt.resolvedUrl("assets/fonts/MaterialSymbolsOutlined-Regular.ttf") }
    // Fundo e barra por monitor. Paineis, IPC, atalhos globais e
    // processos vivem so na barra do monitor primario (hostPanels);
    // clique na barra secundaria roteia via Screens.requestOpen.
    Variants {
        model: Quickshell.screens
        delegate: Component {
            Background { required property var modelData
                screenOverride: modelData }
        }
    }
    Desktop {}
    Variants {
        model: Quickshell.screens
        delegate: Component {
            Bar { required property var modelData
                screenOverride: modelData
                hostPanels: Screens.isHost(modelData.name) }
        }
    }
    // Referencia estavel pra Analyzer/Player: a barra primaria e
    // quem abre superficie; sem Variants ela era o id bar.
    QtObject {
        id: bar
        function openOnly(name) {
            Screens.requestOpen(name, Screens.primaryName)
        }
    }
    Analyzer { id: analyzer
        onTapped: Config.playerEnabled ? bar.openOnly("player")
            : bar.openOnly("media")
        onMenuTapped: bar.openOnly("media") }
    Player { id: player
        analyzerSource: analyzer; lufsM: analyzer.lufsM
        lufsI: analyzer.lufsI; tp: analyzer.tp; corr: analyzer.corr
        awake: analyzer.awake }
    Shelf {}
    // Sons da shell: singleton criado aqui pro login soar uma
    // vez por sessao; perfil silencioso nao carrega o motor.
    QtObject { Component.onCompleted: Sounds.profile }
    // Aviso de versao nova: verifica uma vez ao abrir (throttle de
    // 24h no script), notifica uma vez por versao. Atualizar e so
    // pelo botao em Configuracoes > Geral, nunca sozinho.
    Timer { interval: 30000; running: true; repeat: false
        onTriggered: Quickshell.execDetached(["python3",
            Quickshell.shellDir + "/scripts/update.py",
            "check", "--notify"]) }
    // Notifications ja instanciado em modules/bar/Bar.qml (toggle/historico na barra)
    Osd {}
    Lock {}
}
