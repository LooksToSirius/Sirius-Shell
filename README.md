# Sirius Shell

Autor: LooksToSirius.

Shell em Quickshell/QML. Barra em cápsulas no topo, menu
central único, launcher, dock, analisador, notificações, lock e painel Moon.

## Arquitetura (ecossistema)

Um processo só (`qs -c sirius-shell`), uma fonte de verdade por assunto.
Nada de módulo duplicado: se uma superfície nova nasce, ela entra no
mapa abaixo ou não entra.

```
shell.qml                 raiz: instancia Background, Desktop, Bar,
                          Analyzer, Dock, Osd, Lock
config/Config.qml         ÚNICA fonte de configuração (singleton).
                          UI escreve via Config.set/sysSet; persiste em
                          config/settings.json (merge, escrita atômica,
                          watchChanges sem atropelar edição local).
                          Helpers de estilo: barOpt/setBarOpt,
                          dockOpt/setDockOpt, analyzerModules/
                          analyzerTotalWidth, actionFor (gestos da barra),
                          setLogo, setKeybind(+override), sysRun (coalesce
                          chamadas ao scripts/system.py).
config/I18n.qml           traduções (ver regra abaixo); Config.language
                          é a chave, troca imediata.
theme/Theme.qml           paleta efetiva: wallpaper (matugen ->
                          ~/.local/state/sirius-shell/colors.json),
                          preset ou cores próprias (Config.themeSource).
theme/Design.qml          tokens visuais únicos (espaço/raio/tipo/
                          superfícies/estados), derivados do Theme.
theme/Motion.qml          durações/curvas por Config.animationStyle;
                          toda animação usa Motion, nunca número solto.
services/Wallpaper.qml    aplica wallpaper (scripts/wallpaper.sh ->
                          matugen) e expõe o atual; Background e Lock
                          leem daqui, Config.wallpaper persiste a escolha.
services/Caffeine.qml     idle inhibit (systemd-inhibit) + IPC.
components/               Capsule, Icon, Label, CloseButton,
                          OutsideCatcher — peças compartilhadas.
modules/bar/Bar.qml       ORQUESTRADOR das superfícies: instancia
                          Launcher, MoonPanel, Notifications, PowerMenu,
                          Overview e Panel; openOnly() garante um painel
                          por vez; GlobalShortcuts sirius:* e IPC `sirius`
                          moram aqui. Cápsulas leem Config (visibilidade,
                          ordem, ações por gesto) e chamam openOnly/runAction.
modules/panel/Panel.qml   menu central ÚNICO: abas rápidas + seções de
                          configuração (modules/settings/SettingsContent
                          embutido como cfg:<seção>). Não existe segundo
                          menu de configurações.
modules/settings/         SettingsContent (conteúdo) + ShortcutRow/Button.
                          Escreve só via Config; sistema via scripts/.
modules/dock/Dock.qml     so a Base: barra inferior fundida, a barra de
                          cima some e ela integra tudo
                          (Bar.winMode/Analyzer.winMode).
modules/analyzer/         espectro + módulos laterais; cava/meter.py só
                          com Config.analyzerEnabled. Largura vem de
                          Config.analyzerTotalWidth (cápsula da barra e
                          janela usam a mesma conta).
modules/desktop/          widgets em grade (Pentad) + menu de botão
                          direito; posições em Config.desktopWidgets.
modules/launcher/         só apps de verdade + calculadora + comandos `>`.
modules/notifications/    toasts + central; servidor só com
                          Config.notificationsEnabled (um servidor por vez).
modules/lock/             WlSessionLock + PAM; IPC sirius-lock
                          (lock/test/preview/unlock).
modules/welcome/          boas-vindas/configuracao inicial (8 passos,
                          Config.welcomeDone; IPC welcome/welcomeStep/
                          welcomeClose; reabrir em Configuracoes ->
                          Sistema). Sem estrela como logo da Sirius:
                          icone neutro por passo, logo da distro no
                          launcher, crescente so onde e a Moon.
modules/binds/            painel de atalhos (Super+H editável em
                          Configurações → Atalhos): Sirius editáveis
                          (Config.keybinds + conflito do keybinds.py
                          status) + Hyprland fixas + internas fixas,
                          busca; IPC sirius-binds (toggle/open/close).
modules/overview/ modules/osd/ modules/moon/ modules/background/
scripts/system.py         aplica configurações de sistema (Hyprland,
                          Kitty, GTK, apps padrão, PipeWire, monitor...)
                          lendo as chaves sys* do settings.json; arquivos
                          managed próprios, reversível.
scripts/keybinds.py       gera ~/.dotfiles/hypr/sirius-keybinds.lua a
                          partir de Config.keybinds/keybindOverrides;
                          conflito não aplica, substituir é reversível.
scripts/catalog.py        catálogos baixáveis (fontes/ícones/temas).
scripts/terminal.py       catálogo do terminal (temas/prompts/plugins/shells).
scripts/wallpaper.sh      matugen + estado do wallpaper atual.
assets/logos/             24 logos de distro (Config.logoDistros).
```

### IPC (qs -c sirius-shell ipc call <alvo> <função>)

- `sirius`: launcher, moon, notifications, powermenu, overview,
  settings, atalhos/keybinds, binds, panel/section/menu <nome>,
  caffeine, dock, analyzer, lock, keybind <ação> <combo>,
  barStyle <id>
- `sirius-binds`: toggle, open, close (painel de atalhos, Super+H)
- `sirius-dock`: opt <chave> <valor>, toggle
- `sirius-desktop`: toggle, edit, menu, add <tipo>, organize,
  style <id>, reset, remove <uid>, closemenu,
  dashboard <classico|terminal|musica|minimal|nenhum> (preset de
  layout; home/classico/terminal/musica/dashminimal alternam o seu)
- `sirius-lock`: lock (destravar só com senha via PAM)
- `sirius-notifications`: toggle, test <texto>
- `sirius-osd`: volume, brightness, showValue <tipo> <pct>
- `sirius-caffeine`: toggle, on, off, status
- `sirius-analyzer`: toggle, show, hide (retornam `on`/`off`),
  status, resetStats, resetLufs
- `sirius-player`: toggle, open, close
- `sirius-games`: toggle, on, off, status, refresh, launch <cmd...>

### Moon

O painel Moon tem conversa e configuração guiada no mesmo lugar
(também em Configurações → Moon). Quem responde é escolha explícita:

- **Moon (Muse), pela ponte** — padrão e recomendado. A mensagem entra
  em `~/.local/state/sirius-shell/moon/inbox.jsonl`; um hook do Muse
  (`sirius-moon-bridge`, polling de 15s) acorda a Moon, que marca
  digitando de verdade e responde no painel via SSH
  (`scripts/moon.py reply`). Sem chave, sem outro modelo; é assíncrono,
  pode levar alguns segundos. Mensagens não respondidas são
  reenfileiradas ao escolher a ponte (`moon.py requeue`).
- **Outra IA por API** — serviço compatível com OpenAI, resposta na
  hora. Não é a Muse. A chave é salva fora do repositório, em arquivo
  protegido (0600), nunca no `settings.json`.
- **OpenCode (gratuito)** — modelos gratuitos do OpenCode com a persona
  da Moon; não é a Muse. São por tempo limitado, têm limite diário,
  alguns coletam dados pra treino e a documentação oficial diz que os
  gratuitos exigem o app OpenCode, então este cliente externo pode ser
  recusado — sem promessa de que funcione. A chave própria fica em
  arquivo protegido (0600) fora do repositório.
- **Outra IA no PC** — comando local (ex.: Ollama). Também não é a Muse.

`scripts/moon.py status|doctor` mostra o estado honesto (pronto, o que
falta, fila, digitando real). O botão "Testar agora" da configuração
roda o `doctor` sem enviar mensagem nem gastar crédito.

### Regras do ecossistema

1. Configuração nova = propriedade no Config + chave na lista de
   carregamento + consumidor real. Setting sem consumidor é bug.
2. Cor nova = token em Design/Theme. Hex solto só em paleta/preset e
   na rampa do analisador (cor por volume, aprovada).
3. Animação nova = token do Motion (respeita o estilo escolhido).
4. Texto novo = I18n.tr + tradução nos 8 idiomas (abaixo).
5. Superfície nova = instanciada uma vez (shell.qml ou Bar), entra no
   openOnly se for painel, namespace `sirius:<nome>` (blur) ou
   `siriusnoblur:<nome>` quando Config.panelBlur está desligado.
6. Script novo = chamado de um lugar só, documentado aqui.

## Spicetify — Sirius Editorial

Tema próprio do Spotify em `assets/spicetify/Sirius/` (só CSS, sem
`theme.js`: leve no hardware), minimalista e editorial estilo Qobuz/Tidal.
`scripts/spicetify.py` gera a paleta a partir da fonte ativa da Sirius
(wallpaper/matugen, preset ou cores próprias, claro ou escuro) e instala em
`~/.config/spicetify/Themes/Sirius`. Trocar o wallpaper regenera a paleta
(`scripts/wallpaper.sh` chama `spicetify.py sync`, sem reiniciar o Spotify;
vale no próximo reload/abertura). Opções em Configurações → Aplicativos:
Sirius Editorial (único tema), seguir paleta, densidade, cantos,
fonte moderna (Geist/Inter/Space Grotesk) e ocultar extras.
Aplicar reinicia o Spotify.

## Teclado

Configurações → Teclado: layout principal (ABNT2 e outros), layout
secundário com atalho de troca, repetição/atraso, Num Lock ao entrar,
atalhos pelo símbolo da tecla, função do Caps Lock e tecla Compose.
`scripts/system.py` gera o bloco `input` em `sirius-managed.lua` e dá
`hyprctl reload`. O padrão é **Sistema (Hyprland)**: nada é gerenciado
e vale o `hyprland.lua` do usuário; “Restaurar teclado do sistema”
remove o bloco gerenciado e volta exatamente a ele (reversível).

Japonês e chinês **não** são layouts: sem IME, `jp` só muda pontuação
(sem kana) e `cn` digita idêntico ao `us` (sem hanzi), então saíram da
lista de layouts. Eles vivem em Configurações → Teclado → **Método de
entrada (IME)**: Japonês (fcitx5 + Mozc) e Chinês (fcitx5 + Rime), via
`scripts/ime.py` (`status|install|enable|disable`, JSON). Instalar abre
o terminal do usuário com `sudo pacman -S --needed fcitx5 fcitx5-mozc
fcitx5-rime fcitx5-configtool` (a Sirius nunca vê a senha). Ativar grava
`sirius-ime.lua` (`hl.env` de `GTK_IM_MODULE` etc. + autostart do
fcitx5 no `hyprland.start`) e o `require` dele; vale pra próxima sessão
e desativar remove os dois. Quem já tinha `jp`/`cn` como layout não
perde a escolha num update (legado na allowlist do `system.py`), só não
é mais oferecido como layout puro.

## i18n — regra obrigatória

Idiomas: **en** (padrão pra instalação nova), **pt-BR** (fonte/fallback),
**es**, **fr**, **de**, **it**, **ja**, **zh**. `settings.json` existente sempre vence
(ex.: quem já usa pt-BR continua em pt-BR).
Seletor em Configurações → Idioma, persistido em `config/settings.json`
(`language`), troca imediata sem reiniciar.

**Toda string nova de UI entra nos 8 idiomas:**

1. Escreva o texto em pt-BR como `I18n.tr("Texto")` (`config/I18n.qml`).
2. Adicione a tradução nos 7 dicionários (`en/es/fr/de/it/ja/zh`) em `config/I18n.qml`.
3. Fallback é o próprio pt-BR — nunca quebra, mas string sem tradução
   é bug a corrigir, não estado final.
4. Datas/horas via `I18n.locale` / `I18n.dateString()`, nunca formato pt fixo.
5. IDs/chaves internas nunca passam por `I18n.tr` (só texto visível).
6. Idioma da UI não muda o layout de teclado; layout só muda em
   Configurações → Teclado.
7. Fontes CJK: Noto Sans CJK JP/SC instaladas; fallback do fontconfig cobre ja/zh.

## Sirius no lugar do Noctalia (2026-12-29)

A Sirius é a shell principal e única: autostart em
`~/.dotfiles/hypr/hyprland.lua` (`qs -n -c sirius-shell`, instância
única), notificações e analisador integrado ligados, lock em Super+L,
launcher Super+Space, overview Super+Tab. O Noctalia foi removido por
completo (processo, configs e pacote) a pedido do Rafael, sem backup.

## Instalação (beta fechada)

Dependências e versões testadas: [`DEPENDENCIES.md`](DEPENDENCIES.md).
Guia do convidado, limites conhecidos e feedback:
[`docs/BETA.md`](docs/BETA.md).

```sh
./install.sh --dry-run   # mostra o que faria
./install.sh             # instala em ~/.config/quickshell/sirius-shell
python3 scripts/doctor.py
qs -n -c sirius-shell
```

O instalador é idempotente e reversível: guarda backup da instalação
anterior, preserva o `config/settings.json` de quem já usa, não pede
senha e não instala pacote do sistema (só lista o que falta).
Desinstalar e restaurar o backup: `./install.sh --uninstall`.

`config/settings.json` é estado vivo (preferências, atalhos, wallpaper)
e **não é versionado** — a shell cria com os padrões na primeira
execução. Segredos nunca entram aqui: a chave da Moon, se configurada,
vem de variável de ambiente ou arquivo fora do repositório.

## Licença

GNU General Public License v3.0 — ver [`LICENSE`](LICENSE).
