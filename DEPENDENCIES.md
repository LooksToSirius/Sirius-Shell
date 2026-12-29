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
O `scripts/doctor.py` imprime as versões encontradas para conferir.

## Fontes (sem elas a interface degrada, não quebra)

| Fonte | Uso | Sem ela |
|---|---|---|
| Geist | interface (padrão `fontFamily`) | cai para a fonte do sistema |
| JetBrainsMono Nerd Font | ícones da shell (glifos) e terminal | ícones viram caixinha |
| Material Symbols | ícones em algumas superfícies | ícones viram caixinha |
| Noto Sans CJK JP/SC | japonês e mandarim da interface | CJK vira tofu |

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

Geist e Material Symbols podem não estar nos repositórios oficiais.
Sem Geist a interface cai para a fonte do sistema; sem JetBrainsMono
Nerd Font/Material Symbols os ícones viram caixinha — é a degradação
mais visível da primeira execução, então instale as fontes antes de
julgar a cara da shell. A Geist também pode ser baixada depois, pelo
catálogo em Configurações → Fonte, mas isso não resolve os ícones. O `install.sh` da Sirius **não**
instala pacote de sistema nem pede senha: ele só verifica e lista o
que falta. Rode `python3 scripts/doctor.py` depois de instalar para
conferir versões, fontes e serviços.
