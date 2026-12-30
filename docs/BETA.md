# Sirius Shell: guest guide (closed beta)

Thanks for testing. This is a closed beta: the repository is
private, the shell is still being finished, and your feedback is
what decides what changes before any public release. Sirius
presents itself by name. The launcher button is your distro logo.

## What it is

A shell for Hyprland built with Quickshell and QML: a bar in
capsules, one central menu with complete settings, dock styles, a
launcher, notifications, a lock screen, desktop widgets, an audio
analyzer with real LUFS and true peak, and an assistant panel in
the bar. Eight interface languages. A new install starts in
English.

## Before installing

- Arch Linux and CachyOS with a working Hyprland are the main
  target of this beta. Fedora also runs, through the COPRs named
  in the README. Debian, Ubuntu and Zorin OS do not run Sirius
  today, because Hyprland, Quickshell and matugen are not in their
  repositories.
- Check the dependencies in [`DEPENDENCIES.md`](../DEPENDENCIES.md),
  especially the Qt and Quickshell warning: Quickshell must have
  been built against the same Qt version that is installed, or the
  log warns of a likely crash.
- If you already run another shell, stop it first. Two
  notification servers or two bars will fight.

## Install

```sh
git clone <private repository> sirius-shell
cd sirius-shell
./install.sh --dry-run   # shows what it would do, touches nothing
./install.sh             # installs to ~/.config/quickshell/sirius-shell
python3 ~/.config/quickshell/sirius-shell/scripts/doctor.py
qs -n -c sirius-shell
```

The installer does not ask for a password, does not install system
packages and does not delete your settings. If an install already
exists, it is kept as a backup next to the new one and your
`config/settings.json` is preserved. It lists any missing
dependencies. Install those yourself (package reference in
`DEPENDENCIES.md`).

To start Sirius together with Hyprland, add this to your autostart:

```sh
qs -n -c sirius-shell
```

## First use

On first run the welcome flow opens: language, appearance, bar,
dock, terminal and browsers, keyboard and shortcuts, the assistant
panel, and a summary. Every choice applies immediately and can be
changed later in Settings. You can skip everything and run it
again from Settings, System. Without a `settings.json`, the
interface starts in English and the keyboard layout is the one
from your Hyprland. Sirius does not touch it unless you choose.

About the assistant panel: by default it answers through an
asynchronous bridge, which can take a few seconds, and the
interface says so. If you configure your own endpoint, model and
key, or a local command, that configured backend is what answers,
and the panel makes that explicit. Keys stay outside the
repository and outside `settings.json`.

## Known limits (honest ones)

- **Multi monitor**: outside the first beta. The shell is designed
  for one monitor. With two, expect incomplete behavior.
- **Zen and Chromium**: the dynamic theme is generated and there
  is an install button, but neither has been seen running for real
  yet. They are **not tested**. On Chromium the theme must be
  loaded once in `chrome://extensions` (developer mode). Firefox
  has been tested.
- **Display**: resolution, scale and rotation detect the real
  output and persist through the managed file, but switching
  monitors in the middle of a session has not been exercised.
- **Full accessibility, persistent notifications and plugins**:
  outside the first beta, declared as limits, not promises.
- **Audio measurement**: LUFS and true peak come from ffmpeg
  (`ebur128`) and were checked against reference signals, but the
  formal EBU Tech 3341 and 3342 test vectors have not been
  published yet.
- **Performance**: the analyzer costs real CPU on weak hardware.
  If the machine stutters, turn it off or lower the FPS in
  Settings, Analyzer, and tell us.

## Uninstall

```sh
cd sirius-shell
./install.sh --uninstall
```

This moves the current install to a folder next to it
(`sirius-shell.sirius-uninstalled-<date>`, with your
`settings.json` inside) and restores the previous backup, if one
exists. Nothing in your Hyprland is deleted. Remove the autostart
line if you added one. These also stay, on purpose:
`~/.cache/sirius-shell`, `~/.cache/wal`,
`~/.local/state/sirius-shell` and `~/.local/share/sirius-shell`.
Delete them by hand if you want zero residue.

## How to send feedback

Open an issue in the GitHub repository (you received access with
the invitation), with as much of this as you can:

1. What you did, what you expected, and what happened.
2. A screenshot or a short video of the screen, if it is visual.
3. The output of `python3 scripts/doctor.py`.
4. The relevant part of the log (`/tmp/sirius-shell.log`, if you
   redirected the output there).
5. Versions: `Hyprland --version`, `qs --version`, distro and
   monitor.

A bug that breaks, hangs or lies to you is worth more than polish.
If something only works on the development machine, that is
exactly what this beta exists to find out.
