pragma Singleton
import Quickshell
import QtQuick
import "../config"

// Catalogo leve das Configuracoes (categorias e secoes): a sidebar
// e a busca do painel leem daqui sem instanciar o SettingsContent
// inteiro (3586 linhas, 20 secoes, previews). O conteudo pesado so
// nasce quando uma secao de configuracao abre de verdade e morre
// quando o painel fecha; o catalogo e so metadado traduzido.
Singleton {
    id: root
    readonly property var categories: [
        { id: "aparencia", title: I18n.tr("Aparência") },
        { id: "audio", title: I18n.tr("Áudio e mídia") },
        { id: "apps", title: I18n.tr("Apps e desenvolvimento") },
        { id: "sistema", title: I18n.tr("Dispositivo") }
    ]
    function sectionsIn(cat) { return sections.filter(s => s.cat === cat) }
    function categoryTitle(secId) {
        const sec = sections.find(s => s.id === secId)
        const cat = sec ? categories.find(c => c.id === sec.cat) : null
        return cat ? cat.title : I18n.tr("Configurações") }
    readonly property var sections: [
        { id: "tema", cat: "aparencia", glyph: "\uf042", title: I18n.tr("Tema"), keys: "tema wallpaper matugen cores preset cor primaria fundo superficie texto acento claro escuro esquema borda janela border gradiente" },
        { id: "barra", cat: "aparencia", glyph: "\uf0c9", title: I18n.tr("Barra"), keys: "barra posicao espessura margem espacamento capsula raio opacidade logo distro cor tema aleatoria widgets ordem visivel relogio clock hora data segundos formato autohide ocultar intellihide largura alinhamento monitor duplicar espacador separador texto comando zona lego acoes clique scroll formato cor escala" },
        { id: "desktop", cat: "aparencia", glyph: "\uf00a", title: I18n.tr("Desktop"), keys: "desktop icones area de trabalho atalhos aplicativos pastas arquivos prateleira arquivos kde connect celular widgets grade encaixe estilo vidro solido minimalista contorno colorido organizar pentad cmatrix matrix chuva pipes canos labirinto tela inicial home fetch relogio gigante player espectro sistema dashboard classico terminal htop tmux musica minimalista clima print respiro" },
        { id: "paineis", cat: "aparencia", glyph: "\uf24d", title: I18n.tr("Painéis"), keys: "painel menu opacidade blur raio transparencia cinza preto profundo vidro glass tom superficies animacao estilo movimento suave rapida elastica janela apps sombra" },
        { id: "tokens", cat: "aparencia", glyph: "\uf1de", title: I18n.tr("Tokens visuais"), keys: "tokens visuais densidade compacta normal confortavel espacamento raio painel card capsula largura menu principal compacto animacao velocidade abrir fechar icone tamanho cores papel erro sucesso aviso borda hover selecao texto secundario fundo card paleta sombra deslocamento espessura restaurar padrao" },
        { id: "perfil", cat: "aparencia", glyph: "\uf007", title: I18n.tr("Perfil"), keys: "perfil menu inicio foto avatar nome maquina hostname usuario" },
        { id: "fonte", cat: "aparencia", glyph: "\uf031", title: I18n.tr("Fonte"), keys: "fonte familia tamanho escala tipografia baixar catalogo google nerd instalar previa" },
        { id: "analisador", cat: "audio", glyph: "\uf012", title: I18n.tr("Analisador"), keys: "analisador espectro cores largura medidores lufs true peak fps bandas suavizacao ganho escala fundo modulos agc" },
        { id: "sons", cat: "audio", glyph: "\uf028", title: I18n.tr("Sons"), keys: "sons som audio notificacao login volume silencio essencial expressivo tema sonoro alerta clique painel workspace" },
        { id: "musica", cat: "audio", glyph: "\uf001", title: I18n.tr("Produção Musical"), keys: "musica daw waveform ardour pipewire sample rate buffer quantum plugin audio" },
        { id: "aplicativos", cat: "apps", glyph: "\uf009", title: I18n.tr("Aplicativos"), keys: "aplicativos temas gtk icones cursor baixar catalogo tela colloid fluent firefox spicetify spotify padrao navegador arquivos editor player imagem programacao" },
        { id: "terminal", cat: "apps", glyph: "\uf120", title: I18n.tr("Terminal"), keys: "terminal kitty shell zsh bash fish nushell fonte nerd cursor padding plugins starship prompt tema catppuccin tokyo gruvbox nord dracula baixar ligaduras abas scrollback fzf autosuggestions fastfetch ascii arte logo distro upload enviar sincronizar repositorio fetch programacao editor neovim nvim git fonte mono codigo" },
        { id: "jogos", cat: "apps", glyph: "\uf11b", title: I18n.tr("Jogos"), keys: "jogos game gaming gamemode gamescope mangohud fps hud proton wine steam heroic lutris bottles goverlay gpu governor overlay baixar performance modo jogo" },
        { id: "perfis", cat: "sistema", glyph: "\uf0e8", title: I18n.tr("Perfis de contexto"), keys: "perfis contexto trabalho pessoal jogos dormir modo foco nao perturbe cafeina timer" },
        { id: "tela", cat: "sistema", glyph: "\uf108", title: I18n.tr("Tela"), keys: "tela monitor resolucao escala taxa hz rotacao luz noturna hyprsunset brilho modo noturno temperatura kelvin" },
        { id: "teclado", cat: "sistema", glyph: "\uf11c", title: I18n.tr("Teclado"), keys: "teclado keyboard layout abnt2 qwerty azerty repeticao repeat delay numlock caps lock compose hyprland ime fcitx5 mozc rime japones chines kana hanzi metodo entrada" },
        { id: "captura", cat: "sistema", glyph: "\uf030", title: I18n.tr("Captura"), keys: "captura print screenshot tela cheia regiao janela anotar satty gravar gravacao wf-recorder grim pasta formato copiar flash som" },
        { id: "atalhos", cat: "sistema", glyph: "\uf11c", title: I18n.tr("Atalhos"), keys: "atalhos keybinds binds painel super+h teclado launcher overview menu notificacoes configuracoes lock cafeina analisador captura print wallpaper player midia faixa tocar pausar proxima anterior hyprland conflito" },
        { id: "otimizacoes", cat: "sistema", glyph: "\uf0e7", title: I18n.tr("Otimizações"), keys: "otimizacao performance blur animacoes tearing vfr energia zram memoria cpu" },
        { id: "sistema", cat: "sistema", glyph: "\uf013", title: I18n.tr("Geral"), keys: "notificacoes nao perturbe cafeina servidor restaurar padroes backup importar exportar posicao tempo toast boas-vindas welcome onboarding configuracao inicial idioma linguagem language portugues ingles espanhol frances alemao japones mandarim" },
    ]
}
