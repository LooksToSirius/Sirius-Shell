# Sirius Shell

By LooksToSirius.

A desktop shell for Hyprland, built from scratch with Quickshell and
QML. Capsule bar, one central menu, a real audio analyzer,
notifications, a lock screen, and a palette that follows your
wallpaper.

Measured, not decorated: the analyzer shows real LUFS and true peak
values, and every control in the interface does what it says. If an
option exists in Settings, it works.

Sirius is free and complete. No paid tier, no locked features.
Donations are welcome and entirely voluntary:
[Ko-fi](https://ko-fi.com/E4W22DED6G).

- Website: https://lookstosirius.github.io/sirius-shell-site/
- Discord: https://discord.gg/nSwua24WVe

![Sirius desktop](docs/screenshots/desktop.jpg)

| Start menu | Player and analyzer |
| --- | --- |
| ![Start menu](docs/screenshots/start-menu.jpg) | ![Player](docs/screenshots/player.jpg) |
| Wallpaper picker | Theme settings |
| ![Wallpaper picker](docs/screenshots/wallpaper-picker.jpg) | ![Theme settings](docs/screenshots/theme-settings.jpg) |
| Desktop icons | Desktop widgets |
| ![Desktop icons](docs/screenshots/desktop-icons.jpg) | ![Desktop widgets](docs/screenshots/desktop-widgets.jpg) |

## First run

The first time Sirius starts, a welcome assistant walks you through
the basics: language, theme and wallpaper with live preview, bar
style, analyzer, desktop, sounds, terminal, keyboard and shortcuts.
Every choice applies immediately, nothing is final, and everything
can be changed later in Settings. Skip it and you get conservative
defaults that run well on modest hardware.

## Features

- **Bar**: capsules, eight ready styles (Capsules, Full, Floating,
  Slim, Glass, Center, Islands, Bare), top or bottom. Widgets can be
  reordered, duplicated and moved between zones, with a spacer,
  autohide and per-monitor layouts. Each widget has its own settings:
  format, color, click and scroll actions. There is also a
  declarative text/command widget for your own scripts.
- **Start menu**: opens from your distro logo, shows your own
  profile read from the system, with a configurable avatar (your
  photo, your initial, or a Sirius logo in the color you pick).
- **Central menu**: one menu, one scroll. Media, audio, display,
  network, Bluetooth, weather, calendar, notifications, clipboard,
  battery, telemetry and the full settings, divided by labeled
  sections. Clicking a bar module opens just that section, anchored
  to the capsule; expand it to the full menu when you want more.
- **Analyzer**: 96-band spectrum from 20 Hz to 20 kHz at 60 FPS,
  solid continuous shape, flat color per column, hover for frequency
  and note. Precision meters only: true peak and LUFS (EBU R128).
  Clicking it expands into the Sirius Player: cover art, transport
  controls and synchronized lyrics, with the same single analyzer
  moved into place.
- **Launcher**: real applications, a calculator and commands.
  Nothing else.
- **Wallpaper and theme**: the palette follows your wallpaper
  through matugen, or use a preset or your own colors, light or
  dark. Bundled static and animated shader wallpapers (the animated
  ones react to your music, 30 or 60 FPS), your own images, and
  online CC0/public-domain wallpapers. Window borders, terminal,
  fastfetch, browser themes and the Spotify theme follow the same
  palette, switched in one low-priority sync so changing theme never
  stutters.
- **Panels and materials**: tinted gray surfaces by default, deep
  black optional. Fifteen menu materials, from opaque and Mica to
  frosted glass, acrylic and every blur variant Hyprland offers,
  with blur scope and fine controls. Glass and the exotic materials
  are opt-in: strong machines can turn everything up, modest
  machines stay smooth with the defaults.
- **Theme previews**: every appearance setting shows a live
  miniature of how it will look before you apply it.
- **Desktop**: optional icons for pinned apps, folders and files,
  with drag, grid and context menu, off by default. Optional
  widgets on a grid and ready-made dashboards.
- **Notifications**: toasts plus one history center with search and
  grouping. Resident notifications update in place instead of
  spamming the screen.
- **Clipboard**: history on Super+Shift+V, text and images, that
  refuses to store secrets.
- **Battery**: notebook battery in the bar, plus your other devices
  (Bluetooth, USB, phone through KDE Connect) in one menu. You pick
  which battery shows in the bar. On a desktop with no battery,
  nothing shows: no ghost 0%.
- **Sounds**: an original sound theme, three profiles (Silent,
  Essential, Expressive). Panels open and close with spatial sound,
  workspaces change pitch with direction, USB connect and
  disconnect have their own notes. Silent loads no audio engine at
  all.
- **Lock screen**: WlSessionLock with PAM authentication.
- **Capture**: screenshot and recording suite built in.
- **Games**: a settings section for game mode, MangoHud, Gamescope
  and related tools, with honest installed state and launch options
  you can copy.
- **Keyboard**: primary and secondary layouts, repeat rate, Caps
  Lock behavior and Compose key. Japanese (fcitx5 and Mozc) and
  Chinese (fcitx5 and Rime) input methods are configured in the same
  place. Everything is reversible back to your system setup.
- **File shelf**: a tab on the screen edge. Drop files on it to keep
  them for later, send them to your phone through KDE Connect, copy
  their path, or drag them back out into another app. Keeping is by
  reference, nothing is copied.
- **Terminal and fastfetch**: Kitty themes, prompts, shells and
  plugins from Settings, plus a fastfetch art gallery with 537
  ready-made distro logos and ASCII artworks from the official
  fastfetch repository (MIT, credits in `assets/fastfetch-art/`),
  your own uploads, repository sync, random art per terminal and
  colors that follow the shell palette.
- **Spotify**: the Sirius Editorial theme, following your palette in
  real time, or keep your own Spicetify theme and Sirius stays out
  of the way.
- **Caffeine mode**, editable keybinds with one searchable list
  (Super+H), Caps and Num Lock on-screen display, and a task
  manager grouped by app.
- **Languages**: eight interface languages. English is the default
  for new installs. Also available: Portuguese (Brazil), Spanish,
  French, German, Italian, Japanese and Chinese. Switching is
  immediate and needs no restart.

Fonts are embedded (Lexend, JetBrainsMono Nerd Font and Material
Symbols Outlined, with their licenses in `assets/fonts/`), so icons
render correctly even on distros without those packages. Noto Sans
CJK is expected from the system for Japanese and Chinese text.

## Compatibility

Tested and working:

- Arch Linux
- CachyOS
- Fedora, through the `nett00n/hyprland` and
  `errornointernet/quickshell` COPRs

Expected to work, not yet tested: EndeavourOS, Manjaro, openSUSE
Tumbleweed and Void Linux. These are rolling releases with current
Hyprland, Quickshell and matugen packages.

No ready packages today: Debian, Ubuntu and Zorin OS. Their
repositories do not ship Hyprland, Quickshell or matugen, and their
Qt versions are far behind the tested one. That does not mean
Sirius cannot run there; compiling those pieces yourself is the way
to run it. The installer still runs and reports honestly what is
missing.

One rule matters everywhere: Quickshell must have been built
against the Qt version installed on your system. If the log warns
about a Qt version mismatch, rebuild or reinstall Quickshell before
blaming the shell. `scripts/qt_guard.py check` detects the mismatch
and prints the right command for your package manager, and
`scripts/doctor.py` reports it as an error while it lasts.

Full dependency list and tested versions:
[`DEPENDENCIES.md`](DEPENDENCIES.md).

## Install

```sh
git clone https://github.com/LooksToSirius/Sirius-Shell.git
cd Sirius-Shell
./install.sh --dry-run   # show what would happen
./install.sh             # install to ~/.config/quickshell/sirius-shell
python3 scripts/doctor.py
qs -n -c sirius-shell
```

The installer is idempotent and reversible. It backs up any
previous install, preserves your existing `config/settings.json`,
never asks for a password and never installs system packages. It
only reports what is missing. To uninstall and restore the backup:

```sh
./install.sh --uninstall
```

`config/settings.json` is live state: your preferences, keybinds
and wallpaper. It is created with defaults on first run and is not
part of the repository.

## Performance, honestly

Sirius is developed and daily-driven on modest hardware, and the
defaults are chosen to run well there: opaque panels, essential
sounds, no desktop icons, no widgets. The expensive things (glass
materials, animated shader wallpaper at 60 FPS, analyzer at
60 FPS) are opt-in settings with lower-cost options next to them,
so a strong machine can have all of it and a weak one does not pay
for it.

## Known limits

- Multi-monitor layouts are implemented but not yet proven on real
  multi-monitor hardware. Reports from multi-monitor setups are
  especially welcome.
- The lock screen is tested on the development machine; treat any
  lock screen, including this one, with the usual care and keep a
  TTY fallback in mind.
- Spotify theming depends on Spicetify and on Spotify's internal
  class names, which change without notice. If a Spotify update
  breaks the theme, an issue with a screenshot helps a lot.

## IPC

Everything the bar and menus do is also scriptable:
`qs ipc -c sirius-shell call <target> <function>`. Targets include
`sirius` (menus, launcher, overview, wallpaper, capture),
`sirius-player`, `sirius-notifications`, `sirius-binds`,
`sirius-games` (on, off, toggle, status) and
`sirius-analyzer`: toggle, show, hide.

## Contributing

Issues and pull requests are welcome. Read
[`CONTRIBUTING.md`](CONTRIBUTING.md) first: it explains how to report
a bug so it can actually be fixed, and the house rules for code
(every setting needs a real consumer, every new string needs all
eight languages).

## License

GPL-3.0. See [`LICENSE`](LICENSE).

Sirius Shell by LooksToSirius.
