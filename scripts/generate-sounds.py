#!/usr/bin/env python3
"""Gera o tema sonoro da Sirius por sintese propria.

Nenhum sample de terceiros: senoide com harmonico curto, sopro de
ruido filtrado e reverberacao curtissima e escura, tudo calculado
aqui. Licenca limpa desde o nascimento, igual aos wallpapers.

Identidade: Re dorico, motivo de tres notas (sobe uma quinta e
resolve um tom acima). Abrir sobe, fechar desce, confirmar
resolve, negar nao resolve. Pico maximo de cada arquivo abaixo
de -6 dBFS, ataque com rampa curta, sem DC offset.

Uso: python3 scripts/generate-sounds.py [pasta-de-saida]
Padrao: assets/sounds/ ao lado da shell.
"""
import math
import os
import random
import struct
import sys
import wave

SR = 44100
D4 = 293.66
PEAK = 10 ** (-6.2 / 20)  # teto rigido: nunca acima de -6 dBFS


def freq(semitones):
    return D4 * 2 ** (semitones / 12)


def note(buf, start, dur, semitones, gain=1.0, pan=0.0, noise=0.0,
         decay=3.2, seed=7):
    """Uma nota: senoide + harmonicos curtos, decaimento natural."""
    f = freq(semitones)
    n0 = int(start * SR)
    n = int(dur * SR)
    rng = random.Random(seed + int(f))
    lp = 0.0
    left = math.sqrt((1 - pan) / 2) * math.sqrt(2)
    right = math.sqrt((1 + pan) / 2) * math.sqrt(2)
    for i in range(n):
        t = i / SR
        env = min(1.0, t / 0.004) * math.exp(-decay * t / dur)
        # cauda suave: ultimo 15% desce a zero sem clique
        tail = min(1.0, (dur - t) / (0.15 * dur))
        env *= tail
        ph = 2 * math.pi * f * t
        v = (math.sin(ph) + 0.32 * math.sin(2 * ph) * math.exp(-6 * t / dur)
             + 0.10 * math.sin(3 * ph) * math.exp(-10 * t / dur))
        if noise:
            lp += 0.18 * (rng.uniform(-1, 1) - lp)
            v += noise * lp * math.exp(-5 * t / dur)
        v *= gain * env
        j = n0 + i
        if j < len(buf):
            buf[j][0] += v * left
            buf[j][1] += v * right


def render(dur, notes, stereo=False):
    buf = [[0.0, 0.0] for _ in range(int(dur * SR))]
    for kw in notes:
        note(buf, **kw)
    # Reverberacao curtissima e escura: duas reflexoes amortecidas,
    # so pra tirar o som de dentro da cabeca. Nada de catedral.
    for delay_ms, g in ((37, 0.11), (59, 0.06)):
        d = int(delay_ms * SR / 1000)
        lp = [0.0, 0.0]
        src = [row[:] for row in buf]
        for i in range(d, len(buf)):
            for ch in (0, 1):
                lp[ch] += 0.25 * (src[i - d][ch] - lp[ch])
                buf[i][ch] += g * lp[ch]
    peak = max(max(abs(a), abs(b)) for a, b in buf) or 1.0
    scale = PEAK / peak
    frames = []
    for a, b in buf:
        if stereo:
            frames.append(struct.pack(
                "<hh", int(max(-1, min(1, a * scale)) * 32767),
                int(max(-1, min(1, b * scale)) * 32767)))
        else:
            m = (a + b) / 2
            frames.append(struct.pack(
                "<h", int(max(-1, min(1, m * scale)) * 32767)))
    return b"".join(frames), 2 if stereo else 1


# Motivo: Re(0) sobe quinta La(7), resolve tom acima Mi(14 na
# oitava) e pousa no Re(12). Fechar e o motivo ao contrario.
CATALOG = {
    # --- Essencial ---
    "desktop-login": (1.35, [
        dict(start=0.00, dur=0.85, semitones=-12, gain=0.55),
        dict(start=0.02, dur=0.70, semitones=0, gain=0.8),
        dict(start=0.24, dur=0.70, semitones=7, gain=0.85),
        dict(start=0.48, dur=0.80, semitones=14, gain=0.8),
        dict(start=0.78, dur=0.70, semitones=12, gain=0.9)]),
    "desktop-logout": (1.1, [
        dict(start=0.00, dur=0.55, semitones=14, gain=0.75),
        dict(start=0.22, dur=0.55, semitones=7, gain=0.75),
        dict(start=0.46, dur=0.60, semitones=0, gain=0.8),
        dict(start=0.48, dur=0.60, semitones=-12, gain=0.45)]),
    "message-new-instant": (0.38, [
        dict(start=0.00, dur=0.24, semitones=7, gain=0.8),
        dict(start=0.11, dur=0.27, semitones=14, gain=0.85)]),
    "dialog-warning": (0.42, [
        dict(start=0.00, dur=0.30, semitones=12, gain=0.85),
        dict(start=0.13, dur=0.29, semitones=19, gain=0.8)]),
    "dialog-error": (0.45, [
        dict(start=0.00, dur=0.32, semitones=3, gain=0.9),
        dict(start=0.10, dur=0.35, semitones=0, gain=0.95),
        dict(start=0.10, dur=0.35, semitones=-12, gain=0.5)]),
    "dialog-question": (0.45, [
        dict(start=0.00, dur=0.30, semitones=7, gain=0.8),
        dict(start=0.14, dur=0.31, semitones=14, gain=0.8, decay=1.6)]),
    "dialog-information": (0.38, [
        dict(start=0.00, dur=0.26, semitones=12, gain=0.8),
        dict(start=0.12, dur=0.26, semitones=14, gain=0.75)]),
    "screen-capture": (0.34, [
        dict(start=0.00, dur=0.10, semitones=24, gain=0.35, noise=1.4,
             decay=7),
        dict(start=0.07, dur=0.20, semitones=14, gain=0.75),
        dict(start=0.16, dur=0.18, semitones=12, gain=0.85)]),
    "x-sirius-record-start": (0.30, [
        dict(start=0.00, dur=0.30, semitones=12, gain=0.85, decay=2.2)]),
    "x-sirius-record-stop": (0.36, [
        dict(start=0.00, dur=0.22, semitones=14, gain=0.8),
        dict(start=0.12, dur=0.24, semitones=12, gain=0.9)]),
    "device-added": (0.34, [
        dict(start=0.00, dur=0.22, semitones=0, gain=0.8),
        dict(start=0.10, dur=0.24, semitones=7, gain=0.85)]),
    "device-removed": (0.34, [
        dict(start=0.00, dur=0.22, semitones=7, gain=0.8),
        dict(start=0.10, dur=0.24, semitones=0, gain=0.85)]),
    "x-sirius-device-failed": (0.48, [
        dict(start=0.00, dur=0.20, semitones=0, gain=0.8),
        dict(start=0.10, dur=0.18, semitones=7, gain=0.8),
        dict(start=0.20, dur=0.28, semitones=3, gain=0.9)]),
    "network-connectivity-established": (0.40, [
        dict(start=0.00, dur=0.24, semitones=7, gain=0.8),
        dict(start=0.12, dur=0.28, semitones=12, gain=0.9)]),
    "network-connectivity-lost": (0.40, [
        dict(start=0.00, dur=0.24, semitones=12, gain=0.8),
        dict(start=0.12, dur=0.28, semitones=7, gain=0.8, decay=1.8)]),
    "power-plug": (0.40, [
        dict(start=0.00, dur=0.32, semitones=-12, gain=0.7),
        dict(start=0.04, dur=0.30, semitones=0, gain=0.85),
        dict(start=0.16, dur=0.24, semitones=7, gain=0.8)]),
    "power-unplug": (0.40, [
        dict(start=0.00, dur=0.28, semitones=7, gain=0.8),
        dict(start=0.12, dur=0.28, semitones=0, gain=0.85),
        dict(start=0.14, dur=0.26, semitones=-12, gain=0.55)]),
    "battery-low": (0.55, [
        dict(start=0.00, dur=0.34, semitones=12, gain=0.85),
        dict(start=0.20, dur=0.35, semitones=10, gain=0.85)]),
    "x-sirius-battery-critical": (0.75, [
        dict(start=0.00, dur=0.34, semitones=3, gain=0.95),
        dict(start=0.12, dur=0.34, semitones=0, gain=0.95),
        dict(start=0.12, dur=0.34, semitones=-12, gain=0.55),
        dict(start=0.38, dur=0.34, semitones=3, gain=0.95),
        dict(start=0.50, dur=0.25, semitones=0, gain=0.95)]),
    "battery-full": (0.40, [
        dict(start=0.00, dur=0.24, semitones=14, gain=0.8),
        dict(start=0.12, dur=0.28, semitones=12, gain=0.9)]),
    "desktop-screen-lock": (0.52, [
        dict(start=0.00, dur=0.30, semitones=14, gain=0.75, noise=0.25),
        dict(start=0.16, dur=0.30, semitones=7, gain=0.8, noise=0.2),
        dict(start=0.32, dur=0.20, semitones=0, gain=0.85, noise=0.3)]),
    "x-sirius-unlock": (0.44, [
        dict(start=0.00, dur=0.26, semitones=0, gain=0.8, noise=0.2),
        dict(start=0.13, dur=0.26, semitones=7, gain=0.85),
        dict(start=0.26, dur=0.18, semitones=12, gain=0.85)]),
    "complete-download": (0.44, [
        dict(start=0.00, dur=0.26, semitones=7, gain=0.8),
        dict(start=0.13, dur=0.26, semitones=14, gain=0.8),
        dict(start=0.26, dur=0.18, semitones=12, gain=0.9)]),
    "complete-copy": (0.40, [
        dict(start=0.00, dur=0.24, semitones=14, gain=0.8, noise=0.3),
        dict(start=0.13, dur=0.27, semitones=12, gain=0.9, noise=0.2)]),
    "software-update-available": (0.42, [
        dict(start=0.00, dur=0.28, semitones=12, gain=0.8),
        dict(start=0.15, dur=0.27, semitones=17, gain=0.75)]),
    "software-update-urgent": (0.60, [
        dict(start=0.00, dur=0.28, semitones=12, gain=0.85),
        dict(start=0.15, dur=0.28, semitones=17, gain=0.85),
        dict(start=0.32, dur=0.28, semitones=12, gain=0.9)]),
    "alarm-clock-elapsed": (0.90, [
        dict(start=0.00, dur=0.34, semitones=12, gain=0.9),
        dict(start=0.22, dur=0.34, semitones=19, gain=0.9),
        dict(start=0.44, dur=0.34, semitones=12, gain=0.9),
        dict(start=0.66, dur=0.24, semitones=19, gain=0.9)]),
    "trash-empty": (0.48, [
        dict(start=0.00, dur=0.28, semitones=5, gain=0.5, noise=1.2),
        dict(start=0.14, dur=0.30, semitones=0, gain=0.85, noise=0.4),
        dict(start=0.16, dur=0.30, semitones=-12, gain=0.5)]),
    "file-trash": (0.24, [
        dict(start=0.00, dur=0.24, semitones=7, gain=0.6, noise=0.9,
             decay=5)]),
    "audio-volume-change": (0.14, [
        dict(start=0.00, dur=0.14, semitones=12, gain=0.85, decay=3.8)]),
    # --- Expressivo ---
    "x-sirius-toggle-on": (0.28, [
        dict(start=0.00, dur=0.18, semitones=7, gain=0.8),
        dict(start=0.08, dur=0.20, semitones=14, gain=0.85)]),
    "x-sirius-toggle-off": (0.28, [
        dict(start=0.00, dur=0.18, semitones=14, gain=0.8),
        dict(start=0.08, dur=0.20, semitones=7, gain=0.85)]),
    "x-sirius-clipboard-copy": (0.22, [
        dict(start=0.00, dur=0.22, semitones=17, gain=0.65, noise=0.8,
             decay=4.5)]),
    # Negar: duas notas iguais e secas, sem resolucao. Protecao,
    # nao erro do usuario: sem alarme, sem corpo grave.
    "x-sirius-clipboard-denied": (0.34, [
        dict(start=0.00, dur=0.14, semitones=10, gain=0.8, decay=6),
        dict(start=0.16, dur=0.18, semitones=10, gain=0.8, decay=6)]),
    "search-results": (0.36, [
        dict(start=0.00, dur=0.22, semitones=14, gain=0.8),
        dict(start=0.12, dur=0.24, semitones=12, gain=0.9)]),
    "search-results-empty": (0.36, [
        dict(start=0.00, dur=0.24, semitones=12, gain=0.75),
        dict(start=0.13, dur=0.23, semitones=10, gain=0.75, decay=1.8)]),
    "x-sirius-lock-on": (0.20, [
        dict(start=0.00, dur=0.20, semitones=19, gain=0.8, decay=4)]),
    "x-sirius-lock-off": (0.20, [
        dict(start=0.00, dur=0.20, semitones=7, gain=0.8, decay=4)]),
    "x-sirius-context-change": (0.52, [
        dict(start=0.00, dur=0.30, semitones=0, gain=0.8),
        dict(start=0.16, dur=0.30, semitones=10, gain=0.8),
        dict(start=0.32, dur=0.20, semitones=12, gain=0.85)]),
    "x-sirius-game-on": (0.44, [
        dict(start=0.00, dur=0.26, semitones=0, gain=0.9, noise=0.2),
        dict(start=0.12, dur=0.26, semitones=7, gain=0.9),
        dict(start=0.24, dur=0.20, semitones=12, gain=0.95)]),
    "x-sirius-game-off": (0.44, [
        dict(start=0.00, dur=0.26, semitones=12, gain=0.85),
        dict(start=0.12, dur=0.26, semitones=7, gain=0.85),
        dict(start=0.24, dur=0.20, semitones=0, gain=0.9)]),
}

# Variantes espaciais e de altura, pre-renderizadas porque o
# SoundEffect do Qt nao tem panorama nem pitch: um arquivo por
# posicao/altura, todos curtos.
for pos, pan in (("left", -0.35), ("center", 0.0), ("right", 0.35)):
    CATALOG[f"x-sirius-panel-open-{pos}"] = (0.30, [
        dict(start=0.00, dur=0.22, semitones=7, gain=0.75, pan=pan,
             noise=0.35),
        dict(start=0.10, dur=0.24, semitones=14, gain=0.8, pan=pan)], True)
    CATALOG[f"x-sirius-panel-close-{pos}"] = (0.30, [
        dict(start=0.00, dur=0.22, semitones=14, gain=0.75, pan=pan,
             noise=0.3),
        dict(start=0.10, dur=0.24, semitones=7, gain=0.8, pan=pan)], True)
for ws in range(1, 11):
    # Altura sobe com o numero do workspace (escala dorica),
    # varredura de panorama na direcao da troca.
    semis = 12 + [0, 2, 3, 5, 7, 9, 10, 12, 14, 15][ws - 1]
    for direction, pan in (("left", -0.35), ("right", 0.35)):
        CATALOG[f"x-sirius-workspace-{direction}-{ws}"] = (0.22, [
            dict(start=0.00, dur=0.16, semitones=semis - 5, gain=0.7,
                 pan=-pan, noise=0.3),
            dict(start=0.08, dur=0.18, semitones=semis, gain=0.85,
                 pan=pan)], True)
for step in range(9):
    # Volume: altura da nota acompanha o nivel; passo 0 e o mudo,
    # nota seca e grave.
    if step == 0:
        CATALOG["x-sirius-volume-0"] = (0.16, [
            dict(start=0.00, dur=0.16, semitones=0, gain=0.8, decay=6)])
    else:
        semis = 5 + [0, 2, 3, 5, 7, 9, 10, 12][step - 1]
        CATALOG[f"x-sirius-volume-{step}"] = (0.14, [
            dict(start=0.00, dur=0.14, semitones=semis, gain=0.85,
                 decay=3.8)])
for hue in range(6):
    # Wallpaper: acorde da paleta nova, nota pela matiz dominante
    # (6 setores de 60 graus mapeados na escala dorica).
    semis = [0, 3, 5, 7, 10, 12][hue]
    CATALOG[f"x-sirius-wallpaper-{hue}"] = (0.40, [
        dict(start=0.00, dur=0.34, semitones=semis, gain=0.8),
        dict(start=0.10, dur=0.34, semitones=semis + 7, gain=0.7),
        dict(start=0.22, dur=0.24, semitones=semis + 12, gain=0.75)])


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "..",
        "assets", "sounds")
    os.makedirs(out, exist_ok=True)
    total = 0
    for name, spec in sorted(CATALOG.items()):
        dur, notes = spec[0], spec[1]
        stereo = len(spec) > 2 and spec[2]
        data, channels = render(dur, notes, stereo)
        path = os.path.join(out, name + ".wav")
        with wave.open(path, "wb") as w:
            w.setnchannels(channels)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(data)
        total += os.path.getsize(path)
    print(f"{len(CATALOG)} sons, {total / 1024:.0f} KiB em {out}")


if __name__ == "__main__":
    main()
