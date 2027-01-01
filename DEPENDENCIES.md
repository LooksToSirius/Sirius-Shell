# Dependencies: Sirius Shell

Status: public release. The "tested" versions are the ones on the
machine where Sirius runs today and in the clean environment built
on 2026-12-29. Where no minimum is known, this file says "no
guaranteed minimum". Do not assume compatibility nobody has tested.

## Required (the shell does not start, or breaks, without these)

| Dependency | Tested | Minimum | Purpose |
|---|---|---|---|
| Hyprland | 0.57.2 | no guaranteed minimum | compositor; Sirius uses IPC, layer shell, per namespace blur and the Lua config (`hl.*`) |
| Quickshell (`qs`) | 0.3.2 | 0.3.2 | QML runtime for the whole shell |
| Qt | 6.12.x | the same version Quickshell was built against | see the warning below |
| matugen | 4.2.0 | no guaranteed minimum | dynamic palette from the wallpaper |
| python3 | current Arch 3.x | 3.10+ | scripts in `scripts/` (system, terminal, doctor) |
| PipeWire + `pw-record` | current Arch | no guaranteed minimum | audio capture for the analyzer and LUFS |
| cava | current Arch | no guaranteed minimum | analyzer spectrum |
| ffmpeg | current Arch | with the `ebur128` filter | real LUFS and true peak |
| grim | current Arch | no guaranteed minimum | screenshots (fullscreen, region, window); without it, capture says what is missing |

### Qt and Quickshell warning (audit 2026-12-29, item 4)

On the development machine, Quickshell had been built against
**Qt 6.12.0** while the system was on **Qt 6.12.1**. The log warned
that this is "likely to cause crashes", and a segfault was observed
while reloading the shell. Rule: **Quickshell must have
been built against the same Qt version that is installed**. If the
log shows that warning, rebuild or reinstall Quickshell before
blaming Sirius.

### Prevention (do not wait for reload to break)

`scripts/qt_guard.py check` detects the mismatch from the warning
`qs` itself prints (the output of `qs --version` and the shell log)
and names the action (`yay -S --rebuild quickshell`,
`paru -S --rebuild quickshell` or `sudo dnf reinstall quickshell`,
depending on the package manager present). It never rebuilds on its
own: a rebuild asks for a password, and the password belongs to the
user. Three layers, from most automatic to optional:

1. **Watchdog**: `scripts/sirius-shell-watchdog.sh` runs
   `qt_guard.py check --notify` before and after every shell start.
   On a mismatch it sends one critical notification per version
   pair (no spam on every restart) with the rebuild command, in the
   configured language.
2. **Doctor**: `scripts/doctor.py` includes the check and exits
   with an error while a mismatch remains, naming both versions
   and the action.
3. **Pacman hook (optional, Arch)**: copy
   `docs/examples/sirius-qt-guard.hook` to `/etc/pacman.d/hooks/`
   (`sudo cp ...`) and every transaction that touches `qt6-base`
   or `quickshell` ends by reminding you to check or rebuild. The
   hook runs as root with no graphical session, so its warning is
   text in the pacman output. The notification comes from the
   watchdog.

## Fonts (embedded, nothing to install)

Lexend (interface), JetBrainsMono Nerd Font (icons and mono) and
Material Symbols Outlined ship in `assets/fonts/` with their
licenses alongside (OFL 1.1 and Apache 2.0, redistribution allowed)
and are loaded through `FontLoader` in `shell.qml`. On a distro
without the packages (Fedora, Debian) the interface still starts
correctly. Installing them through the package manager only helps
the terminal and other apps. Origin, licenses and the Material
Symbols modification notice: `assets/fonts/README.md`.
`doctor.py` checks the embedded files.

| Font | Use | Without it |
|---|---|---|
| Lexend (embedded) | interface (default `fontFamily`) | falls back to the system font |
| JetBrainsMono Nerd Font (embedded) | shell icons (glyphs) and mono | icons turn into boxes |
| Material Symbols Outlined (embedded) | Material icons | icons turn into boxes |
| Noto Sans CJK JP/SC (system) | Japanese and Mandarin in the interface | CJK turns into tofu |

## Optional (each feature degrades on its own without its dependency)

The installer offers the missing ones once, with consent
(`--with-optional` accepts, `--no-optional` skips). User-space
tools (spicetify, pywalfox) install into your home directory from
their official release, no password, and an existing install or
your own theme is never touched. System packages go through your
package manager (pacman, dnf or apt) with the password typed by
you in your own terminal; Sirius never sees it. The catalog lives
in `scripts/optional-deps.py`.

| Dependency | Feature |
|---|---|
| NetworkManager (`nmcli`) | network and Wi-Fi tab; without it, a repeated warning in the log |
| `brightnessctl` | brightness on displays with controllable DDC or backlight |
| `hyprsunset` | night mode (color temperature) |
| `zenity` | wallpaper folder picker and backup import |
| `curl` | weather and downloadable catalogs (fonts, icons, themes) |
| `pywalfox` (plus the browser extension) | dynamic Firefox and Zen theme |
| `spicetify` | Sirius Editorial theme for Spotify |
| `bluetoothctl` (BlueZ) | Bluetooth tab |
| `wl-copy` and `wl-paste` | clipboard history and copying a screenshot when capturing |
| `satty` | screenshot annotation; without it the button becomes Install |
| `wf-recorder` | screen recording; without it only recording does not work |
| `gsettings`, `xdg-mime`, `xdg-settings` | GTK themes and default apps |
| `systemd-inhibit` | caffeine mode |
| `pactl` | audio sink information |
| kitty | default terminal and installs that ask for a password (Sirius never sees the password) |
| `fcitx5` + `fcitx5-mozc`, `fcitx5-rime`, `fcitx5-configtool` | input method (IME) for Japanese and Chinese in Settings, Keyboard; without them, jp and cn do not compose kana or hanzi and are not offered as layouts |
| `fastfetch`, `starship`, `fzf` | terminal summary, prompt and fuzzy finder from Settings, Terminal |
| `kdeconnect-cli` | phone battery in the bar and sending shelf files to the phone |
| `upower` | battery information |
| `notify-send` | desktop notifications from scripts |

## Installing on Arch (reference, check current package names)

```sh
sudo pacman -S hyprland quickshell matugen cava ffmpeg pipewire grim wl-clipboard \
  networkmanager brightnessctl hyprsunset zenity curl \
  ttf-jetbrains-mono-nerd noto-fonts-cjk python
```

The interface and icon fonts already ship embedded (see the Fonts
section above). `ttf-jetbrains-mono-nerd` in the command is only
for the terminal and other apps. Geist, Inter and Space Grotesk
are optional alternatives in the catalog under Settings, Font.
The Sirius `install.sh` installs nothing without consent. With
consent it adds missing user-space tools password-free and runs
your package manager for missing system packages, with the
password typed by you. Run `python3 scripts/doctor.py` after
installing to check versions, fonts and services.
