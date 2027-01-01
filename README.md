# Sirius Shell

By LooksToSirius.

A desktop shell for Hyprland, built with Quickshell and QML. Capsule
bar at the top, one central menu, launcher, dock, a real audio
analyzer, notifications and a lock screen.

Measured, not decorated: the analyzer shows real LUFS and true peak
values, and every control in the interface does what it says.

## Features

- **Bar**: individual capsules with transparent blur. Eight styles,
  configurable order, visibility and click actions. The launcher
  button shows your distro logo.
- **Central menu**: one menu for everything. Quick tabs for media,
  audio, display, network, Bluetooth, weather, calendar,
  notifications, clipboard, battery and privacy, plus the full
  settings, organized in categories.
- **Analyzer**: spectrum from 20 Hz to 20 kHz, color by band volume,
  hover for frequency and note. Optional modules for LUFS
  (EBU R128, through ffmpeg), true peak, correlation, peak and RMS.
  Clicking it expands into the player: cover art, transport controls
  and synchronized lyrics, with the same single analyzer moved into
  place.
- **Launcher**: real applications, a calculator and commands.
  Nothing else.
- **Dock**: six styles (Base, Pier, Prisma, Veu, Sintonia, Vidro),
  magnification, pinned and running apps, no colored borders.
  Disabled by default for new users.
- **Wallpaper and theme**: the palette follows your wallpaper
  through matugen, or use a preset or your own colors. Window
  borders, browser themes (Firefox, Chromium, Zen) and the Spotify
  theme follow the same palette.
- **Desktop**: optional widgets on a grid and ready made dashboards.
  New users start with a clean desktop, no widgets.
- **Notifications**: toasts plus one history center (the menu
  Notifications tab, with search and grouping), with
  resident notification handling so a repeating alert does not spam
  the screen.
- **Lock screen**: WlSessionLock with PAM authentication.
- **Games**: a settings section for game mode, MangoHud, Gamescope
  and related tools, with honest installed state and launch options
  you can copy.
- **Keyboard**: primary and secondary layouts, repeat rate, Caps
  Lock behavior and Compose key. Japanese (fcitx5 and Mozc) and
  Chinese (fcitx5 and Rime) input methods are configured in the same
  place. Everything is reversible back to your system setup.
- **File shelf**: a tab on the right screen edge. Drop files on it
  to keep them for later, send them to your phone through KDE
  Connect, copy their path, or drag them back out into another
  app. Keeping is by reference, nothing is copied.
- **Caffeine mode**, editable keybinds with one searchable list
  in Settings (Super+H), Caps and Num Lock on screen display, and a task
  manager with grouped processes.
- **Terminal and fastfetch**: Kitty themes, prompts, shells and
  plugins from settings, plus a fastfetch art gallery with 537
  ready-made distro logos and ASCII artworks from the official
  fastfetch repository (MIT, credits in `assets/fastfetch-art/`),
  your own uploads, repository sync, random art per terminal and
  colors that follow the shell palette.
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
repositories do not ship Hyprland, Quickshell or matugen, and
their Qt versions are far behind the tested one. Compiling those
pieces yourself is the way to run Sirius there. The installer
still runs and reports honestly what is missing.

One rule matters everywhere: Quickshell must have been built
against the Qt version installed on your system. If the log warns
about a Qt version mismatch, rebuild or reinstall Quickshell before
blaming the shell. `scripts/qt_guard.py check` detects the mismatch
and prints the right command for your package manager, and
`scripts/doctor.py` reports it as an error while it lasts.

Full dependency list and tested versions:
[`DEPENDENCIES.md`](DEPENDENCIES.md).

## Install (closed beta)

Sirius Shell is in closed beta. Access is by invitation while the
repository is private.

```sh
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

`config/settings.json` is live state: preferences, keybinds and
wallpaper choice. It is created with defaults on first run and is
not versioned. Secrets never go in it.

Beta guide, known limits and how to give feedback:
[`docs/BETA.md`](docs/BETA.md).

## Architecture

One process (`qs -c sirius-shell`), one source of truth per topic.
If a new surface is added, it goes on this map or it does not go in.

```
shell.qml                 root: Background, Desktop, Bar, Analyzer,
                          Dock, Osd, Lock
config/Config.qml         the single configuration source
                          (singleton). The interface writes through
                          Config.set and Config.sysSet. State
                          persists to config/settings.json with
                          merge and atomic writes.
config/I18n.qml           translations. Config.language is the key,
                          switching is immediate.
theme/Theme.qml           effective palette: wallpaper through
                          matugen, preset, or custom colors.
theme/Design.qml          visual tokens: spacing, radius, type,
                          surfaces and states, derived from Theme.
theme/Motion.qml          durations and curves per animation
                          style. Every animation uses Motion.
services/                 Wallpaper, Caffeine, Games, Locks,
                          PlayerService and other singletons.
components/               shared pieces: Capsule, Icon, Label,
                          AnalyzerCanvas, SiriusLogo, sliders.
modules/bar/              orchestrates the surfaces: Launcher,
                          Notifications, PowerMenu,
                          Overview and Panel. openOnly() keeps one
                          panel open at a time. Global shortcuts and
                          the `sirius` IPC target live here.
modules/panel/            the single central menu: quick tabs plus
                          settings sections, embedded as cfg:<name>.
                          There is no second settings menu.
modules/settings/         settings content, organized in categories:
                          Appearance, Audio and media, Apps and
                          development, System.
modules/dock/             six dock styles. The Base style is a fused
                          bottom bar and hides the top bar.
modules/analyzer/         spectrum and side modules. cava and
                          meter.py run only while the analyzer is on.
modules/desktop/          grid widgets and dashboards.
modules/launcher/         real apps, calculator and `>` commands.
modules/notifications/    toasts and history; the one center
                          is the menu Notifications tab.
modules/lock/             WlSessionLock and PAM.
modules/welcome/          first run setup in eight steps, skippable
                          and reopenable from settings.
                          Shortcuts (Super+H by default) live in
                          Settings > Shortcuts: editable Sirius
                          binds, fixed Hyprland and internal binds,
                          one searchable list.
modules/overview/         workspace overview.
modules/osd/              volume, brightness, track, Caps and Num
                          Lock indicators.
modules/background/       wallpaper rendering with crossfade.
scripts/system.py         applies system settings (Hyprland, Kitty,
                          GTK, default apps, PipeWire, monitor) from
                          the sys keys in settings.json. Managed
                          files are separate and reversible.
scripts/keybinds.py       generates the Hyprland keybind file from
                          Config.keybinds. Conflicts are reported,
                          never silently applied.
scripts/ime.py            Japanese and Chinese input method setup.
scripts/lyrics.py         synchronized lyrics lookup with cache.
scripts/qt_guard.py       Qt and Quickshell version mismatch check.
scripts/doctor.py         environment check with honest reporting.
scripts/catalog.py        downloadable fonts, icons and themes.
scripts/terminal.py       terminal themes, prompts, plugins, shells.
scripts/fastfetch.py      fastfetch art gallery, upload and sync.
assets/fastfetch-art/     ready-made fastfetch logos (MIT) and credits.
scripts/wallpaper.sh      matugen palette and wallpaper state.
assets/fonts/             embedded fonts and their licenses.
assets/logos/             distro logos for the launcher button.
assets/spicetify/         Sirius Editorial theme for Spotify.
```

## IPC

Call with `qs -c sirius-shell ipc call <target> <function>`.

- `sirius`: launcher, notifications, powermenu, overview,
  settings, binds, panel, section, menu, caffeine, dock, analyzer,
  lock, keybind, barStyle
- `sirius-binds`: toggle, open, close
- `sirius-dock`: opt, toggle
- `sirius-desktop`: toggle, edit, menu, add, organize, style,
  reset, remove, closemenu, dashboard
- `sirius-lock`: lock (unlock only with your password, through PAM)
- `sirius-notifications`: toggle, test
- `sirius-osd`: volume, brightness, showValue
- `sirius-caffeine`: toggle, on, off, status
- `sirius-analyzer`: toggle, show, hide (returns `on` or `off`),
  status, resetStats, resetLufs
- `sirius-player`: toggle, open, close
- `sirius-shelf`: toggle, open, close, clear
- `sirius-games`: toggle, on, off, status, refresh, launch
- `sirius-context`: list, activate, deactivate, status

## Development rules

1. A new setting means a property in Config, a key in the load list
   and a real consumer. A setting without a consumer is a bug.
2. A new color means a token in Design or Theme. Loose hex values
   belong only in palettes, presets and the analyzer volume ramp.
3. A new animation means a Motion token, so it respects the chosen
   animation style.
4. A new interface string ships in all eight languages at once:
   English, Portuguese (Brazil), Spanish, French, German, Italian,
   Japanese and Chinese. Dates and times go through the locale
   helpers, never a fixed format.
5. A new surface is instantiated once, joins openOnly if it is a
   panel, and uses the `sirius:<name>` layer namespace for blur.
6. A new script is called from one place and documented here.
7. No star is used as the Sirius logo or identity anywhere. The
   launcher button is the distro logo. The shell logo is the S mark
   on a theme colored squircle.

Run the checks before committing:

```sh
python3 scripts/check.py
```

## Spotify theme

Sirius Editorial is a minimalist, editorial Spotify theme in
`assets/spicetify/Sirius/`, CSS only, light on hardware.
`scripts/spicetify.py` generates its palette from the active Sirius
palette, so changing the wallpaper recolors Spotify too. Options
live in Settings, Apps. Applying restarts Spotify.

## License

GNU General Public License v3.0. See [`LICENSE`](LICENSE).

Sirius Shell is free software. If it is useful to you, supporting
the project is welcome and entirely optional. Support never buys
features, support priority or beta access.
