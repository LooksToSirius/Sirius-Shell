# Embedded fonts: Sirius Shell

Without these fonts, icons turn into boxes (tofu) on a distro that
does not package them (for example Fedora or Debian). That is why
they ship with the shell in `assets/fonts/` and are loaded through
`FontLoader` in `shell.qml`. Nothing needs to be installed on the
system for the interface to start correctly. Installing the same
fonts through the package manager still helps, because the
terminal and other apps can see them, but it is not a requirement.

| File | Family | Use | License |
|---|---|---|---|
| `Lexend.ttf` (variable, 100 to 900) | Lexend | interface (default `fontFamily`) | SIL OFL 1.1, `Lexend-OFL.txt` |
| `JetBrainsMonoNerdFont-Regular.ttf` and `-Bold.ttf` | JetBrainsMono Nerd Font | icons (glyphs) and mono | SIL OFL 1.1, `JetBrainsMono-OFL.txt` |
| `MaterialSymbolsOutlined-Regular.ttf` | Material Symbols Outlined | Material icons | Apache 2.0, `MaterialSymbols-Apache-2.0.txt` |

## Do the licenses allow redistribution?

Yes, all three, as long as the license text and the copyright
ship alongside. That is what the `*-OFL.txt` and
`*-Apache-2.0.txt` files in this folder do. None of them may be
sold on its own (OFL). Embedded with software, they may.

- Lexend: OFL 1.1, © 2018 The Lexend Project Authors, Reserved
  Font Name "RevReading Lexend" (this only affects a modified
  version; here the file is the original, unmodified).
- JetBrains Mono (patched by Nerd Fonts): OFL 1.1, © 2020 The
  JetBrains Mono Project Authors.
- Material Symbols: Apache 2.0, © Google LLC. **Modified file**:
  a static instance (wght=400, opsz=24, FILL=0, GRAD=0) generated
  with `fontTools.varLib.instancer` from the official 10.7 MB
  variable font, so the package does not bloat. The modification
  notice Apache 2.0 requires is this paragraph.

## Origin (downloaded on 2026-12-29)

- Lexend: `github.com/google/fonts` (`ofl/lexend/Lexend[wght].ttf`)
- JetBrainsMono Nerd Font: `github.com/ryanoasis/nerd-fonts`
  (`patched-fonts/JetBrainsMono/Ligatures/`)
- Material Symbols Outlined: `github.com/google/material-design-icons`
  (`variablefont/MaterialSymbolsOutlined[FILL,GRAD,opsz,wght].ttf`)

Total embedded size: about 6.7 MB. Noto Sans CJK is **not**
embedded (it is too large). Japanese and Mandarin still depend on
the system font, and `doctor.py` warns about that.
