import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../config"
import "../../components"
import "../../services"

// ============================================================
// Configuracoes -> Jogos (fusao design+implementacao+programacao)
// ------------------------------------------------------------
// Layout do design ligado de verdade: escolhas persistem em
// Config game*, estado instalado/governor/GPU vem do games.py
// (Games.statusData, so com a aba aberta), instalar abre o
// terminal do usuario, toggles aplicam via backend. Sem estado
// fingido: sem leitura, ferramenta aparece ausente.
// ============================================================
ColumnLayout {
    id: root
    Layout.fillWidth: true
    spacing: Design.space14

    readonly property string launchPreview: Games.launchCommand("%command%")

    // ---- Otimizacoes ----
    SiriusCard {
        SiriusSectionLabel { text: I18n.tr("OTIMIZAÇÕES DE JOGO") }
        SiriusSwitchRow {
            title: "GameMode"
            sub: I18n.tr("Prioriza CPU e GPU enquanto o jogo roda (Feral GameMode).")
            on: Config.gameUseGamemode
            onTapped: Games.setUseGamemode(!Config.gameUseGamemode)
        }
        SiriusSwitchRow {
            title: "Gamescope"
            sub: I18n.tr("Micro-compositor da Valve: fullscreen isolado, escala e limite de FPS por jogo.")
            on: Config.gameUseGamescope
            onTapped: Config.set("gameUseGamescope", !Config.gameUseGamescope)
        }
        SiriusSwitchRow {
            title: I18n.tr("Overlay do MangoHud")
            sub: I18n.tr("FPS, frametime e temperaturas sobre o jogo.")
            on: Config.gameUseMangohud
            onTapped: Games.setUseMangohud(!Config.gameUseMangohud)
        }
        SiriusChoiceRow {
            title: I18n.tr("Preset do MangoHud")
            current: Config.gameHudPreset === "fps" ? "minimo" : Config.gameHudPreset
            model: [{id:"minimo",name:I18n.tr("Mínimo")},
                    {id:"compacto",name:I18n.tr("Compacto")},
                    {id:"completo",name:I18n.tr("Completo")}]
            onSelected: id => Games.setHudPreset(id)
        }
        SiriusChoiceRow {
            title: I18n.tr("Limite de FPS"); current: String(Config.gameFpsLimit)
            model: [{id:"0",name:I18n.tr("Sem limite")},{id:"30",name:"30"},
                    {id:"60",name:"60"},{id:"120",name:"120"},{id:"144",name:"144"}]
            onSelected: id => Games.setFpsLimit(parseInt(id))
        }
    }

    // ---- Performance do hardware ----
    SiriusCard {
        SiriusSectionLabel { text: I18n.tr("PERFORMANCE") }
        SiriusChoiceRow {
            title: I18n.tr("Perfil da GPU"); current: Games.currentGpuProfile
            model: [{id:"auto",name:I18n.tr("Automático")},
                    {id:"performance",name:I18n.tr("Performance")},
                    {id:"economy",name:I18n.tr("Economia")}]
            onSelected: id => Games.setGpuProfile(id)
        }
        SiriusChoiceRow {
            title: I18n.tr("Governor da CPU"); current: Games.currentGovernor
            model: [{id:"performance",name:"Performance"},
                    {id:"schedutil",name:"Schedutil"},
                    {id:"powersave",name:"Powersave"}]
            onSelected: id => Games.setGovernor(id)
        }
        Label {
            text: I18n.tr("Trocar governor e perfil da GPU pode pedir sudo; a Sirius mostra o estado real e nunca finge que aplicou.")
            font.pixelSize: Design.textCaption; color: Design.muted
            wrapMode: Text.WordWrap; Layout.fillWidth: true
        }
    }

    // ---- Steam ----
    SiriusCard {
        SiriusSectionLabel { text: "PROTON / WINE / STEAM" }
        Label {
            text: I18n.tr("Opções de inicialização da Steam")
            font.pixelSize: Design.textBody; font.weight: Design.weightLabel
            Layout.fillWidth: true
        }
        Rectangle {
            Layout.fillWidth: true; height: 34; radius: Design.radiusSm; color: Design.inset
            TextInput {
                id: launchInput
                anchors.fill: parent
                anchors.leftMargin: Design.space10; anchors.rightMargin: Design.space10
                verticalAlignment: TextInput.AlignVCenter; clip: true
                color: Theme.textColor; font.pixelSize: Design.textSmall
                font.family: "JetBrainsMono Nerd Font"
                text: Config.gameLaunchOptions
                onActiveFocusChanged: if (activeFocus) selectAll()
                onAccepted: { Config.set("gameLaunchOptions", text.trim()); focus = false }
                onEditingFinished: Config.set("gameLaunchOptions", text.trim())
            }
        }
        Label {
            text: I18n.tr("Comando montado: ") + root.launchPreview
            font.pixelSize: Design.textCaption; color: Design.muted
            font.family: "JetBrainsMono Nerd Font"
            wrapMode: Text.WrapAnywhere; Layout.fillWidth: true
        }
        SiriusActionRow {
            title: I18n.tr("Copiar comando pra Steam")
            sub: I18n.tr("Cole em Propriedades do jogo → Opções de inicialização.")
            onTapped: Games.copyLaunch()
        }
    }

    // ---- Downloads ----
    SiriusCard {
        SiriusSectionLabel { text: I18n.tr("BAIXAR FERRAMENTAS") }
        Label {
            text: I18n.tr("Instalação pelo gerenciador de pacotes da distro; a Sirius detecta o que já existe e não baixa nada sozinha.")
            font.pixelSize: Design.textCaption; color: Design.muted
            wrapMode: Text.WordWrap; Layout.fillWidth: true
        }
        Repeater {
            model: [
                {id:"gamemode", name:"GameMode", sub:I18n.tr("Otimização automática ao jogar (Feral).")},
                {id:"gamescope", name:"Gamescope", sub:I18n.tr("Micro-compositor da Valve pra jogos.")},
                {id:"mangohud", name:"MangoHud", sub:I18n.tr("Overlay de FPS e frametime.")},
                {id:"goverlay", name:"GOverlay", sub:I18n.tr("Interface gráfica pra configurar o MangoHud.")},
                {id:"protonup-qt", name:"ProtonUp-Qt", sub:I18n.tr("Instala e atualiza GE-Proton e Wine-GE.")},
                {id:"wine", name:"Wine", sub:I18n.tr("Camada de compatibilidade pra jogos Windows.")},
                {id:"lutris", name:"Lutris", sub:I18n.tr("Biblioteca e instaladores pra Wine e emuladores.")},
                {id:"heroic", name:"Heroic Games Launcher", sub:I18n.tr("Epic, GOG e Amazon Games no Linux.")},
                {id:"bottles", name:"Bottles", sub:I18n.tr("Prefixos Wine isolados por jogo.")},
                {id:"steam", name:"Steam", sub:I18n.tr("Loja e Proton oficiais da Valve.")},
                {id:"vkbasalt", name:"vkBasalt", sub:I18n.tr("Pós-processamento Vulkan (CAS, FXAA, SMAA).")}
            ]
            RowLayout {
                required property var modelData
                Layout.fillWidth: true; spacing: Design.space10
                readonly property bool isInstalled: Games.installed[modelData.id] === true
                readonly property bool isBusy: Games.busy[modelData.id] === true
                ColumnLayout {
                    Layout.fillWidth: true; spacing: Design.space1
                    Label {
                        text: modelData.name
                        font.pixelSize: Design.textBody; font.weight: Design.weightLabel
                        Layout.fillWidth: true
                    }
                    Label {
                        text: modelData.sub
                        font.pixelSize: Design.textCaption; color: Design.muted
                        wrapMode: Text.WordWrap; Layout.fillWidth: true
                    }
                }
                SiriusChip {
                    text: parent.isBusy ? I18n.tr("Baixando…")
                        : parent.isInstalled ? I18n.tr("Instalado")
                        : I18n.tr("Não instalado")
                    selected: parent.isInstalled
                    enabledChip: false
                }
                SiriusChip {
                    text: I18n.tr("Instalar")
                    visible: !parent.isInstalled && !parent.isBusy
                    onTapped: Games.install(modelData.id)
                }
            }
        }
        SiriusActionRow {
            title: I18n.tr("Atualizar")
            onTapped: Games.refresh()
        }
    }
}
