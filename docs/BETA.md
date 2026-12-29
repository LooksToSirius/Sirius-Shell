# Sirius Shell — guia do convidado (beta fechada)

Obrigado por testar. Esta é uma beta fechada: o repositório é privado,
a shell ainda está em acabamento e o seu retorno é o que decide o que
muda antes de qualquer abertura pública. A Sirius se apresenta pelo
nome; o botão do launcher é a logo da sua distro.

## O que é

Uma shell para Hyprland em Quickshell/QML: barra em cápsulas, menu
central único com configurações completas, dock Base fundida com a barra,
launcher, notificações, lock, widgets de desktop, analisador de
áudio com LUFS/true peak reais e a Moon, assistente integrada num
painel da barra. Sete idiomas; instalação nova nasce em inglês.

## Antes de instalar

- Arch Linux com Hyprland funcionando é o alvo desta beta. Outras
  distros/compositores não foram testados.
- Confira as dependências em [`DEPENDENCIES.md`](../DEPENDENCIES.md),
  principalmente o aviso Qt/Quickshell: o Quickshell precisa ter sido
  compilado contra a mesma versão de Qt instalada, senão o log avisa
  de crash provável.
- Se você já usa outra shell, pare-a antes: dois servidores de
  notificação ou duas barras brigam.

## Instalar

```sh
git clone <repositório privado> sirius-shell
cd sirius-shell
./install.sh --dry-run   # mostra o que faria, sem tocar em nada
./install.sh             # instala em ~/.config/quickshell/sirius-shell
python3 ~/.config/quickshell/sirius-shell/scripts/doctor.py
qs -n -c sirius-shell
```

O instalador não pede senha, não instala pacote do sistema e não
apaga suas configurações: se já existir uma instalação, ela é
guardada como backup ao lado e o seu `config/settings.json` é
preservado. Ele lista as dependências que faltarem; instale-as você
mesmo (referência de pacotes no `DEPENDENCIES.md`).

Para subir junto com o Hyprland, adicione ao seu autostart:

```sh
qs -n -c sirius-shell
```

## Primeiro uso

Na primeira execução abre o boas-vindas: idioma, aparência, barra,
dock, terminal e navegadores, teclado e atalhos, a Moon e um resumo.
Cada escolha aplica na hora e pode ser mudada depois nas
Configurações; dá para pular tudo e refazer em Configurações →
Sistema. Sem `settings.json`, a interface nasce em inglês e o layout
de teclado é o do seu Hyprland — a Sirius não mexe nele sem você
escolher.

Sobre a Moon: por padrão ela responde por uma ponte assíncrona com a
Muse (pode levar alguns segundos, e a interface diz isso). Se você
configurar uma API ou comando local, quem responde é outra IA — o
painel deixa isso explícito.

## Limites conhecidos (honestos)

- **Multi-monitor**: fora da primeira beta. A shell é pensada para um
  monitor; em dois, espere comportamento incompleto.
- **Zen e Chromium**: o tema dinâmico é gerado e há botão de
  instalar, mas nenhum dos dois foi visto rodando de verdade ainda —
  **não testados**. No Chromium é preciso carregar o tema uma vez em
  `chrome://extensions` (modo desenvolvedor). Firefox foi testado.
- **Monitor**: resolução/escala/rotação detectam a saída real e
  persistem pelo arquivo gerenciado, mas trocar de monitor no meio da
  sessão não foi exercitado.
- **Acessibilidade completa, captura integrada, notificações
  persistentes e plugins**: fora da primeira beta, declarados como
  limitação, não promessa.
- **Medição de áudio**: LUFS/true peak vêm do ffmpeg (`ebur128`) e
  foram conferidos com sinais de referência, mas os vetores formais
  EBU Tech 3341/3342 ainda não foram publicados.
- **Performance**: o analisador ligado custa CPU de verdade em
  hardware fraco; se a máquina engasgar, desligue-o ou baixe o FPS em
  Configurações → Analisador e conte para a gente.

## Desinstalar

```sh
cd sirius-shell
./install.sh --uninstall
```

Isso tira a instalação atual para uma pasta ao lado
(`sirius-shell.sirius-uninstalled-<data>`, com o seu `settings.json`
dentro) e restaura o backup anterior, se existir. Nada do seu
Hyprland é apagado; remova a linha de autostart se você a adicionou.
Também ficam, de propósito, `~/.cache/sirius-shell`, `~/.cache/wal`,
`~/.local/state/sirius-shell` e `~/.local/share/sirius-shell` —
apague à mão se quiser zero resíduo.

## Como mandar feedback

Abra uma issue no repositório do GitHub (você recebeu acesso junto com o convite), com o máximo disto:

1. O que você fez, o que esperava e o que aconteceu.
2. Print ou vídeo curto da tela, se for visual.
3. Saída de `python3 scripts/doctor.py`.
4. Trecho relevante do log (`/tmp/sirius-shell.log`, se você redirecionou a saída para lá).
5. Versões: `Hyprland --version`, `qs --version`, distro e monitor.

Bug que quebra, trava ou mente para você vale mais que polimento.
Se algo só funciona na máquina de quem desenvolve, é exatamente o que
esta beta existe para descobrir.
