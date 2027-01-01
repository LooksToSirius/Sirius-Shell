# Fastfetch ASCII art credits

The 537 text logos in `distro/` are ready-made artwork taken as-is
from the official Fastfetch repository
(<https://github.com/fastfetch-cli/fastfetch>, `src/logo/ascii/`,
commit `ac11a4a939f839db61ce6200347deb232853d45e`, 2027-01-01).
Sirius Shell does not draw or modify them; the `$1`–`$9` placeholders
inside each file are Fastfetch color slots that Sirius fills with the
shell palette at apply time.

Fastfetch is MIT licensed (Copyright (c) 2021-2023 Linus Dierheimer,
Copyright (c) 2022-2026 Carter Li, and contributors). The full
license text ships next to this file as `LICENSE-fastfetch.txt`, as
the MIT license requires.

Artwork a user uploads in Settings stays on that user's machine
(`~/.local/share/sirius-shell/fastfetch-art/user/`) and is never
redistributed by Sirius. The sync button downloads newer official
logos from the same repository into
`~/.local/share/sirius-shell/fastfetch-art/synced/`.
