# Dependências — Sirius Shell

Estado: beta fechada. As versões "testadas" são as da máquina onde a
Sirius roda hoje e as do ambiente limpo montado em 2026-12-29. Onde não
há mínimo conhecido, está escrito "sem mínimo garantido" — não invente
compatibilidade que ninguém testou.

## Obrigatórias (a shell não sobe ou quebra sem)

| Dependência | Testada | Mínima | Para quê |
|---|---|---|---|
| Hyprland | 0.57.2 | sem mínimo garantido | compositor; a Sirius usa IPC, layer-shell, blur por namespace e a config Lua (`hl.*`) |
| Quickshell (`qs`) | 0.3.2 | 0.3.2 | runtime QML da shell inteira |
| Qt | 6.12.x | a mesma contra a qual o Quickshell foi compilado | ver aviso abaixo |
| matugen | 4.2.0 | sem mínimo garantido | paleta dinâmica a partir do wallpaper |
| python3 | 3.x do Arch atual | 3.10+ | scripts em `scripts/` (sistema, terminal, Moon, doctor) |
| PipeWire + `pw-record` | Arch atual | sem mínimo garantido | captura de áudio do analisador/LUFS |
| cava | Arch atual | sem mínimo garantido | espectro do analisador |
| ffmpeg | Arch atual | com filtro `ebur128` | LUFS e true peak reais |
| grim | Arch atual | sem mínimo garantido | captura de tela (tela cheia, região, janela); sem ele a captura avisa o que falta |

### Aviso Qt/Quickshell (auditoria 2026-12-29, item 4)

Na máquina de desenvolvimento o Quickshell foi compilado contra
**Qt 6.12.0** e o sistema estava em **Qt 6.12.1**: o log avisa que isso
"provavelmente causa crashes" e houve um segfault observado ao
recarregar a shell. Regra para a beta: **o Quickshell precisa ter sido
compilado contra a mesma versão de Qt instalada**. Se o log mostrar
esse aviso, recompile/reinstale o Quickshell antes de culpar a Sirius.

### Prevenção (não esperar o reload quebrar)

`scripts/qt_guard.py check` detecta o desencontro pelo aviso do
próprio `qs` (saída de `qs --version` e log da shell) e diz a ação
(`yay -S --rebuild quickshell`, `paru -S --rebuild quickshell` ou
`sudo dnf reinstall quickshell`, conforme o gerenciador presente).
Ele nunca recompila sozinho: rebuild pede senha, e a senha é do
usuário. Três camadas, da mais automática à opcional:

1. **Watchdog**: `scripts/sirius-shell-watchdog.sh` roda
   `qt_guard.py check --notify` antes e depois de cada subida da
   shell; com desencontro, manda notificação crítica uma vez por
   par de versões (sem spam a cada restart) com o comando de
   rebuild, no idioma configurado.
2. **Doctor**: `scripts/doctor.py` inclui a checagem e sai com erro
   enquanto houver desencontro, nomeando as duas versões e a ação.
3. **Hook do pacman (opcional, Arch)**: copie
   `docs/examples/sirius-qt-guard.hook` para `/etc/pacman.d/hooks/`
   (`sudo cp ...`) e toda transação que mexer em `qt6-base` ou
   `quickshell` termina lembrando de conferir/recompilar. Hook roda
   como root, sem sessão gráfica, então o aviso dele é texto na
   saída do pacman; a notificação vem do watchdog.

## Fontes (embutidas — não precisa instalar)

Lexend (interface), JetBrainsMono Nerd Font (ícones/mono) e
Material Symbols Outlined viajam em `assets/fonts/` com as
licenças junto (OFL 1.1 / Apache-2.0, redistribuição permitida)
e são carregadas via `FontLoader` no `shell.qml`. Em distro sem
os pacotes (Fedora/Debian) a interface nasce certa mesmo assim;
instalar pelo gerenciador de pacotes só ajuda terminal/outros
apps. Origem, licenças e o aviso de modificação da Material
Symbols: `assets/fonts/README.md`. O `doctor.py` confere os
arquivos embutidos.

| Fonte | Uso | Sem ela |
|---|---|---|
| Lexend (embutida) | interface (padrão `fontFamily`) | cai para a fonte do sistema |
| JetBrainsMono Nerd Font (embutida) | ícones da shell (glifos) e mono | ícones viram caixinha |
| Material Symbols Outlined (embutida) | ícones Material | ícones viram caixinha |
| Noto Sans CJK JP/SC (sistema) | japonês e mandarim da interface | CJK vira tofu |

## Opcionais (cada recurso degrada sozinho sem a sua)

| Dependência | Recurso |
|---|---|
| NetworkManager (`nmcli`) | aba de rede/Wi-Fi; sem ele, warning repetido no log |
| `brightnessctl` | brilho em telas com DDC/backlight controlável |
| `hyprsunset` | modo noturno (temperatura de cor) |
| `zenity` | seletor de pasta do wallpaper e importar backup |
| `curl` | clima e catálogos baixáveis (fontes/ícones/temas) |
| `pywalfox` (+ extensão no navegador) | tema dinâmico do Firefox/Zen |
| `spicetify` | tema Sirius Editorial do Spotify |
| `bluetoothctl` (BlueZ) | aba Bluetooth |
| `wl-copy`/`wl-paste` | histórico de clipboard e copiar a captura ao capturar |
| `satty` | anotação da captura; sem ele o botão vira Instalar |
| `wf-recorder` | gravação de tela; sem ele só a gravação não funciona |
| `gsettings`, `xdg-mime`, `xdg-settings` | temas GTK e apps padrão |
| `systemd-inhibit` | modo cafeína |
| `pactl` | informações de sink de áudio |
| kitty | terminal padrão e instalações que pedem senha (a Sirius nunca vê a senha) |
| `fcitx5` + `fcitx5-mozc`/`fcitx5-rime`/`fcitx5-configtool` | método de entrada (IME) pra japonês/chinês em Configurações → Teclado; sem eles, jp/cn não compõem kana/hanzi e nem são oferecidos como layout |

## Instalação no Arch (referência, confira os nomes atuais)

```sh
sudo pacman -S hyprland quickshell matugen cava ffmpeg pipewire grim wl-clipboard \
  networkmanager brightnessctl hyprsunset zenity curl \
  ttf-jetbrains-mono-nerd noto-fonts-cjk python
```

As fontes da interface e dos ícones já vêm embutidas (seção
Fontes acima); `ttf-jetbrains-mono-nerd` no comando é só pro
terminal/outros apps. Geist/Inter/Space Grotesk são alternativas
opcionais do catálogo em Configurações → Fonte. O `install.sh` da Sirius **não**
instala pacote de sistema nem pede senha: ele só verifica e lista o
que falta. Rode `python3 scripts/doctor.py` depois de instalar para
conferir versões, fontes e serviços.
