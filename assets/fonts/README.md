# Fontes embutidas — Sirius Shell

Sem estas fontes os ícones viram caixinha (tofu) em distro sem os
pacotes (ex.: Fedora/Debian). Por isso elas viajam com a shell em
`assets/fonts/` e são carregadas via `FontLoader` no `shell.qml` —
não precisa instalar nada no sistema pra interface nascer certa.
Instalar as mesmas fontes pelo gerenciador de pacotes continua
valendo (terminal e outros apps enxergam), mas não é requisito.

| Arquivo | Família | Uso | Licença |
|---|---|---|---|
| `Lexend.ttf` (variável, 100–900) | Lexend | interface (`fontFamily` padrão) | SIL OFL 1.1 — `Lexend-OFL.txt` |
| `JetBrainsMonoNerdFont-Regular.ttf` / `-Bold.ttf` | JetBrainsMono Nerd Font | ícones (glifos) e mono | SIL OFL 1.1 — `JetBrainsMono-OFL.txt` |
| `MaterialSymbolsOutlined-Regular.ttf` | Material Symbols Outlined | ícones Material | Apache-2.0 — `MaterialSymbols-Apache-2.0.txt` |

## Licenças permitem redistribuir?

Sim, as três, desde que o texto da licença e o copyright viajem
junto — é o que os arquivos `*-OFL.txt`/`*-Apache-2.0.txt` nesta
pasta fazem. Nenhuma pode ser vendida sozinha (OFL); embutida com
software, pode.

- Lexend: OFL 1.1, © 2018 The Lexend Project Authors, Reserved
  Font Name "RevReading Lexend" (só afeta versão modificada; aqui
  o arquivo é o original, sem modificação).
- JetBrains Mono (patched Nerd Fonts): OFL 1.1, © 2020 The
  JetBrains Mono Project Authors.
- Material Symbols: Apache-2.0, © Google LLC. **Arquivo
  modificado**: instância estática (wght=400, opsz=24, FILL=0,
  GRAD=0) gerada com `fontTools.varLib.instancer` a partir da
  variável oficial de 10,7 MB, pra não inflar o pacote; o aviso
  de modificação exigido pela Apache-2.0 é este parágrafo.

## Origem (baixado em 2026-12-29)

- Lexend: `github.com/google/fonts` (`ofl/lexend/Lexend[wght].ttf`)
- JetBrainsMono Nerd Font: `github.com/ryanoasis/nerd-fonts`
  (`patched-fonts/JetBrainsMono/Ligatures/`)
- Material Symbols Outlined: `github.com/google/material-design-icons`
  (`variablefont/MaterialSymbolsOutlined[FILL,GRAD,opsz,wght].ttf`)

Tamanho total embutido: ~6,7 MB. Noto Sans CJK **não** é embutida
(é grande demais); japonês/mandarim seguem dependendo da fonte do
sistema — o `doctor.py` avisa.
