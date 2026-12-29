# Sirius Shell

Shell do Rafael em Quickshell/QML. Barra em cápsulas no topo, menu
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
modules/dock/Dock.qml     8 estilos; no estilo windows a barra some e a
                          taskbar integra tudo (Bar.winMode/Analyzer.winMode).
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
  settings, atalhos/keybinds, panel/section/menu <nome>, caffeine,
  dock, analyzer, lock, keybind <ação> <combo>, barStyle <id>
- `sirius-dock`: style <nome>, opt <chave> <valor>, toggle
- `sirius-desktop`: toggle, edit, menu, add <tipo>, organize,
  style <id>, reset, remove <uid>, closemenu
- `sirius-lock`: lock, test, preview, unlock
- `sirius-notifications`: toggle, test <texto>
- `sirius-osd`: volume, brightness, show <tipo> <pct>
- `sirius-caffeine`: toggle, on, off, status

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
4. Texto novo = I18n.tr + tradução nos 7 idiomas (abaixo).
5. Superfície nova = instanciada uma vez (shell.qml ou Bar), entra no
   openOnly se for painel, namespace `sirius:<nome>` (blur) ou
   `siriusnoblur:<nome>` quando Config.panelBlur está desligado.
6. Script novo = chamado de um lugar só, documentado aqui.

## i18n — regra obrigatória

Idiomas: **pt-BR** (padrão/fonte), **en**, **es**, **fr**, **de**, **ja**, **zh**.
Seletor em Configurações → Idioma, persistido em `config/settings.json`
(`language`), troca imediata sem reiniciar.

**Toda string nova de UI entra nos 7 idiomas:**

1. Escreva o texto em pt-BR como `I18n.tr("Texto")` (`config/I18n.qml`).
2. Adicione a tradução nos 6 dicionários (`en/es/fr/de/ja/zh`) em `config/I18n.qml`.
3. Fallback é o próprio pt-BR — nunca quebra, mas string sem tradução
   é bug a corrigir, não estado final.
4. Datas/horas via `I18n.locale` / `I18n.dateString()`, nunca formato pt fixo.
5. IDs/chaves internas nunca passam por `I18n.tr` (só texto visível).
6. Layout de teclado ABNT2 não muda com o idioma da UI.
7. Fontes CJK: Noto Sans CJK JP/SC instaladas; fallback do fontconfig cobre ja/zh.

## Sirius no lugar do Noctalia (2026-12-29)

A Sirius é a shell principal: autostart em `~/.dotfiles/hypr/hyprland.lua`
(`qs -n -c sirius-shell`, instância única), notificações e analisador
integrado ligados no `config/settings.json`, lock em Super+L e no
hypridle (fallback hyprlock), launcher Super+Space, overview Super+Tab.
O Noctalia continua instalado (`/usr/bin/noctalia`), só saiu do autostart.

### Como reverter pro Noctalia

1. Em `~/.dotfiles/hypr/hyprland.lua`, trocar a linha da Sirius por:
   `hl.exec_cmd("noctalia -d")` e `hl.exec_cmd("qs -c waveform")`.
2. No `config/settings.json`: `notificationsEnabled: false` e
   `analyzerEnabled: false` (senão duplicam servidor/cava com o Noctalia).
3. Configurações → Atalhos → "Restaurar antiga" nos substituídos
   (launcher, overview, notificações, configurações, lock), ou apagar
   `keybindOverrides` do settings.json e rodar
   `python3 scripts/keybinds.py apply`.
4. `~/.dotfiles/hypr/hypridle.conf`: `lock_cmd = pidof hyprlock || hyprlock`.
5. Matar a Sirius (`pkill -f "qs -n -c sirius-shell"`), subir
   `noctalia -d` e `qs -c waveform`, `hyprctl reload`.
