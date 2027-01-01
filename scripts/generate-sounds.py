#!/usr/bin/env python3
"""Gera o tema sonoro da Sirius por sintese propria, produzido.

Nenhum sample de terceiros e nenhuma sintese crua: cada categoria
de evento tem um timbre fisico proprio (sino, madeira, vidro, fole,
corda pinçada, percussao suave, papel, metal, sopro), com envelope
e duracao distintos, para cada evento ser reconhecivel de ouvido
fechado. Depois da sintese, cada som passa pelo tratamento de
producao: equalizacao por categoria, saturacao leve, reverb curto
e escuro de qualidade (combs amortecidos + allpass, decorrelacionado
em estereo), cauda natural, normalizacao por loudness percebido
com teto rigido de pico, remocao de DC e dither TPDF na quantizacao.

Formato: WAV PCM 48 kHz / 24 bits. Sintese bandlimited (nenhum
parcial acima de 17 kHz, saturacao com pre e pos filtro), ataque
com rampa, fim em zero: sem clipping, sem clique, sem ruido de
sintese, sem artefato de aliasing audivel.

Identidade: Re dorico, motivo de tres notas (sobe uma quinta e
resolve um tom acima). Abrir sobe, fechar desce, confirmar
resolve, negar nao resolve. Pico maximo de cada arquivo abaixo
de -6 dBFS, sempre, mesmo com a saturacao e o reverb somando.

Uso: python3 scripts/generate-sounds.py [pasta-de-saida]
Padrao: assets/sounds/ ao lado da shell.
"""
import math
import os
import random
import sys
import wave

SR = 48000
BITS = 24
D4 = 293.66
PEAK = 10 ** (-6.2 / 20)  # teto rigido: nunca acima de -6 dBFS
MAX_PARTIAL = 17000.0     # bandlimited: nada perto do Nyquist


def freq(semitones):
    return D4 * 2 ** (semitones / 12)


# ------------------------------------------------------------------
# Timbres. Cada um: parciais (razao, amplitude, multiplicador de
# decaimento), ataque em segundos, excitador de ruido
# (tipo, nivel, decaimento), vibrato e queda de altura opcional.
# ------------------------------------------------------------------
TIMBRES = {
    # Sino: parciais inarmonicos, cauda longa e brilhante.
    # Notificacao, alarme, bateria cheia, topo do login.
    "bell": dict(
        partials=[(1.0, 1.0, 1.0), (2.02, 0.55, 1.7), (2.74, 0.38, 2.4),
                  (3.76, 0.22, 3.2), (5.40, 0.10, 4.6)],
        attack=0.003, exciter=("hp", 0.05, 14.0)),
    # Vidro: fundamental fraca, parciais altos e cristalinos,
    # ataque macio. Informacao, pergunta, wallpaper, painel.
    "glass": dict(
        partials=[(1.0, 0.62, 0.75), (2.76, 0.50, 1.15),
                  (5.40, 0.27, 1.9), (8.93, 0.11, 3.0)],
        attack=0.009, exciter=("hp", 0.03, 10.0), shimmer=0.22),
    # Madeira (marimba/bloco): parcial de quarta oitava curta e
    # baqueta. Toggle, volume, workspace, USB, clipboard negado.
    "wood": dict(
        partials=[(1.0, 1.0, 1.0), (3.92, 0.34, 2.6), (9.24, 0.07, 5.0)],
        attack=0.002, exciter=("lp", 0.30, 16.0)),
    # Madeira escura: mesma familia, sem brilho. Fechar, desligar.
    "wood_dark": dict(
        partials=[(1.0, 1.0, 1.0), (3.92, 0.16, 2.6)],
        attack=0.002, exciter=("lp", 0.22, 14.0)),
    # Fole (palheta): harmonicos cheios, ataque inchando, vibrato
    # tardio e sopro. Rede, energia, contexto, pergunta suspensa.
    "reed": dict(
        partials=[(1.0, 1.0, 0.55), (2.0, 0.46, 0.7), (3.0, 0.30, 0.9),
                  (4.0, 0.17, 1.2), (5.0, 0.09, 1.6), (6.0, 0.05, 2.0)],
        attack=0.048, exciter=("bp", 0.055, 1.2), vibrato=0.0028),
    # Corda pincada: harmonicos que apagam de cima para baixo,
    # palheta curta. Download, copia, busca achou, captura resolve.
    "pluck": dict(
        partials=[(1.0, 1.0, 1.0), (2.0, 0.55, 1.5), (3.0, 0.36, 2.1),
                  (4.0, 0.24, 2.8), (5.0, 0.15, 3.6), (6.0, 0.09, 4.5),
                  (7.0, 0.05, 5.5), (8.0, 0.03, 6.5)],
        attack=0.002, exciter=("hp", 0.13, 18.0)),
    # Colchao (pad): senoides desafinadas em pares, ataque lento.
    # Base do login/logout e do carregador.
    "pad": dict(
        partials=[(1.0, 0.9, 0.5), (2.0, 0.34, 0.65), (3.0, 0.14, 0.9)],
        attack=0.095, exciter=None, shimmer=0.45),
    # Metal (trinco/tecla): inarmonico curto e seco.
    # Travar/destravar, Caps Lock, falha de dispositivo.
    "metal": dict(
        partials=[(1.0, 0.8, 1.0), (1.48, 0.55, 1.5), (2.09, 0.42, 2.0),
                  (2.94, 0.28, 2.8), (4.20, 0.13, 4.0)],
        attack=0.0015, exciter=("hp", 0.20, 20.0)),
    # Percussao suave: corpo grave com queda de altura e pele.
    # Erro, bateria critica, gravacao, obturador.
    "thump": dict(
        partials=[(1.0, 1.0, 1.0), (2.0, 0.22, 2.2)],
        attack=0.003, exciter=("lp", 0.35, 12.0), pitch_drop=0.55),
    # Gota: senoide que escorrega de altura. Rede que conecta.
    "drop": dict(
        partials=[(1.0, 1.0, 1.0), (2.0, 0.18, 2.0)],
        attack=0.004, exciter=None, glide=7.0),
    # Papel: ruido de banda com corpo minimo. Lixeira, clipboard.
    "paper": dict(
        partials=[(1.0, 0.16, 2.0)],
        attack=0.006, exciter=("bp", 1.15, 1.0), noise_sweep=-0.45),
    # Sopro: ruido de banda varrendo de altura. Painel, workspace.
    "whoosh": dict(
        partials=[],
        attack=0.035, exciter=("bp", 0.85, 0.4), noise_sweep=0.9),
}


def _noise_step(kind, white, state, coeff=0.22):
    """Um passo de ruido filtrado (um polo). state = [lp, bp]."""
    lp, bp = state
    lp += 0.16 * (white - lp)
    bp += coeff * (white - bp)
    state[0], state[1] = lp, bp
    if kind == "lp":
        return lp * 2.4
    if kind == "hp":
        return (white - bp) * 0.9
    return (bp - lp) * 3.2  # bp


def note(left, right, start, dur, semitones, gain=1.0, pan=0.0,
         timbre="bell", decay=3.2, seed=7, glide_to=None):
    """Uma nota de um timbre fisico, bandlimited, sem clique."""
    spec = TIMBRES[timbre]
    f0 = freq(semitones)
    n0 = int(start * SR)
    n = int(dur * SR)
    rng = random.Random(seed * 131 + int(f0) + len(timbre) * 17)
    attack = spec["attack"]
    release = min(0.09, 0.22 * dur)
    exciter = spec.get("exciter")
    vibrato = spec.get("vibrato", 0.0)
    shimmer = spec.get("shimmer", 0.0)
    pitch_drop = spec.get("pitch_drop", 0.0)
    glide = glide_to if glide_to is not None else spec.get("glide", 0.0)
    sweep = spec.get("noise_sweep", 0.0)
    # Parciais bandlimited, com fase inicial pseudo-aleatoria fixa
    # para nao empilhar todos os picos no mesmo instante.
    partials = []
    for idx, (ratio, amp, dmult) in enumerate(spec["partials"]):
        if f0 * ratio > MAX_PARTIAL:
            continue
        partials.append((ratio, amp, dmult, rng.uniform(0, 6.283)))
    norm = sum(p[1] for p in partials) or 1.0
    lgain = gain * math.sqrt((1 - pan) / 2) * math.sqrt(2)
    rgain = gain * math.sqrt((1 + pan) / 2) * math.sqrt(2)
    state = [0.0, 0.0]
    phase = 0.0
    for i in range(n):
        t = i / SR
        # Envelope: ataque em cosseno levantado, decaimento
        # exponencial, release em cosseno ate zero exato.
        if t < attack:
            env = 0.5 - 0.5 * math.cos(math.pi * t / attack)
        else:
            env = 1.0
        env *= math.exp(-decay * t / dur)
        remain = dur - t
        if remain < release:
            env *= 0.5 - 0.5 * math.cos(math.pi * remain / release)
        # Altura: queda de percussao, glissando de gota, vibrato
        # tardio do fole.
        semis = semitones
        if pitch_drop:
            semis += pitch_drop * 7 * math.exp(-t / 0.045)
        if glide:
            semis += glide * (1 - math.exp(-t / (0.35 * dur)))
        f = freq(semis)
        if vibrato and t > 0.08:
            f *= 1 + vibrato * math.sin(2 * math.pi * 5.2 * (t - 0.08)) \
                * min(1.0, (t - 0.08) / 0.12)
        phase += 2 * math.pi * f / SR
        v = 0.0
        for ratio, amp, dmult, ph0 in partials:
            v += amp * math.sin(ratio * phase + ph0) \
                * math.exp(-decay * (dmult - 1.0) * t / dur)
        v /= norm
        if shimmer and partials:
            # Par desafinado de leve: brilho de vidro/colchao sem
            # chorus de plugin, so batimento natural.
            v += shimmer * 0.5 * math.sin(phase * 1.0016 + 1.7) \
                * math.exp(-decay * 0.4 * t / dur)
        if exciter:
            kind, level, edecay = exciter
            white = rng.uniform(-1, 1)
            coeff = 0.22
            if sweep:
                prog = min(1.0, t / dur)
                coeff = 0.08 + 0.30 * prog if sweep > 0 else 0.38 - 0.30 * prog
            nv = _noise_step(kind, white, state, coeff)
            if sweep:
                # Varredura do sopro/papel: o filtro abre ou fecha
                # com o tempo, o ruido ganha direcao.
                nv *= 0.55 + 0.45 * math.sin(
                    math.pi * min(1.0, t / dur) * (1 + sweep * 0.3))
            v += level * nv * math.exp(-edecay * t / dur) \
                * min(1.0, t / 0.003)
        v *= env
        j = n0 + i
        if j < len(left):
            left[j] += v * lgain
            right[j] += v * rgain


# ------------------------------------------------------------------
# Tratamento de producao: EQ (biquads RBJ), saturacao leve com
# pre/pos filtro, reverb curto escuro, loudness com teto.
# ------------------------------------------------------------------
def _biquad(kind, freq_hz, q, gain_db):
    a = 10 ** (gain_db / 40)
    w = 2 * math.pi * freq_hz / SR
    alpha = math.sin(w) / (2 * q)
    cw = math.cos(w)
    if kind == "hp":
        b0, b1, b2 = (1 + cw) / 2, -(1 + cw), (1 + cw) / 2
        a0, a1, a2 = 1 + alpha, -2 * cw, 1 - alpha
    elif kind == "lp":
        b0, b1, b2 = (1 - cw) / 2, 1 - cw, (1 - cw) / 2
        a0, a1, a2 = 1 + alpha, -2 * cw, 1 - alpha
    elif kind == "peak":
        b0, b1, b2 = 1 + alpha * a, -2 * cw, 1 - alpha * a
        a0, a1, a2 = 1 + alpha / a, -2 * cw, 1 - alpha / a
    elif kind == "lowshelf":
        s = 2 * math.sqrt(a) * alpha
        b0 = a * ((a + 1) - (a - 1) * cw + s)
        b1 = 2 * a * ((a - 1) - (a + 1) * cw)
        b2 = a * ((a + 1) - (a - 1) * cw - s)
        a0 = (a + 1) + (a - 1) * cw + s
        a1 = -2 * ((a - 1) + (a + 1) * cw)
        a2 = (a + 1) + (a - 1) * cw - s
    else:  # highshelf
        s = 2 * math.sqrt(a) * alpha
        b0 = a * ((a + 1) + (a - 1) * cw + s)
        b1 = -2 * a * ((a - 1) + (a + 1) * cw)
        b2 = a * ((a + 1) + (a - 1) * cw - s)
        a0 = (a + 1) - (a - 1) * cw + s
        a1 = 2 * ((a - 1) - (a + 1) * cw)
        a2 = (a + 1) - (a - 1) * cw - s
    return (b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0)


def _run_biquad(buf, coef):
    b0, b1, b2, a1, a2 = coef
    x1 = x2 = y1 = y2 = 0.0
    out = [0.0] * len(buf)
    for i, x in enumerate(buf):
        y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        out[i] = y
        x2, x1 = x1, x
        y2, y1 = y1, y
    return out


# Presets de EQ por categoria: limpar o grave que nao existe,
# corpo onde a categoria pede, presenca sem aspereza, teto suave
# em 16,5 kHz contra qualquer resto de sintese.
EQ_PRESETS = {
    "warm": [("hp", 55, 0.7, 0), ("lowshelf", 240, 0.7, 1.6),
             ("peak", 3200, 0.9, -1.0), ("lp", 16500, 0.7, 0)],
    "bright": [("hp", 70, 0.7, 0), ("peak", 4200, 0.9, 1.8),
               ("highshelf", 9000, 0.7, 1.2), ("lp", 16500, 0.7, 0)],
    "dark": [("hp", 50, 0.7, 0), ("lowshelf", 200, 0.7, 1.2),
             ("peak", 4500, 1.0, -2.2), ("lp", 12000, 0.7, 0)],
    "flat": [("hp", 60, 0.7, 0), ("peak", 3500, 0.9, 0.8),
             ("lp", 16500, 0.7, 0)],
}


def _reverb(send_l, send_r, wet):
    """Reverb curto e escuro: 4 combs amortecidos em paralelo e
    2 allpass em serie por canal, decorrelacionado entre L e R.
    RT aproximado de 0,55 s, pre-delay de 9 ms. So tira o som de
    dentro da cabeca; nada de catedral."""
    if wet <= 0:
        return send_l, send_r
    n = len(send_l)
    pre = int(0.009 * SR)
    # Afinacoes tipo Freeverb escaladas para 48 kHz, R deslocado.
    comb_base = [1217, 1355, 1491, 1617]
    outs = []
    for ch, send in enumerate((send_l, send_r)):
        combs = []
        for k, size in enumerate(comb_base):
            size = int(size * SR / 44100) + (23 if ch else 0)
            combs.append([0.0] * size)
        idx = [0, 0, 0, 0]
        damp_state = [0.0, 0.0, 0.0, 0.0]
        feedback = 0.74
        damp = 0.42  # escuro: o agudo morre primeiro na cauda
        ap_sizes = [int(605 * SR / 44100) + (11 if ch else 0),
                    int(441 * SR / 44100) + (7 if ch else 0)]
        aps = [[0.0] * s for s in ap_sizes]
        ap_idx = [0, 0]
        out = [0.0] * n
        for i in range(n):
            x = send[i - pre] if i >= pre else 0.0
            acc = 0.0
            for k in range(4):
                buf = combs[k]
                j = idx[k]
                y = buf[j]
                damp_state[k] += (1 - damp) * (y - damp_state[k])
                buf[j] = x + damp_state[k] * feedback
                idx[k] = j + 1 if j + 1 < len(buf) else 0
                acc += y
            acc *= 0.25
            for k in range(2):
                buf = aps[k]
                j = ap_idx[k]
                y = buf[j]
                buf[j] = acc + y * 0.5
                acc = y - acc * 0.5
                ap_idx[k] = j + 1 if j + 1 < len(buf) else 0
            out[i] = acc
        outs.append(out)
    left = [d + wet * w for d, w in zip(send_l, outs[0])]
    right = [d + wet * w for d, w in zip(send_r, outs[1])]
    return left, right


def render(dur, notes, stereo=False, space=0.16, eq="flat",
           drive=0.14, level_db=-20.0):
    """Sintese -> EQ -> saturacao leve -> reverb -> loudness com
    teto -> dither TPDF -> PCM 24 bits."""
    n = int(dur * SR)
    left = [0.0] * n
    right = [0.0] * n
    for kw in notes:
        note(left, right, **kw)
    # EQ por categoria, igual nos dois canais.
    for kind, f, q, g in EQ_PRESETS[eq]:
        coef = _biquad(kind, f, q, g)
        left = _run_biquad(left, coef)
        right = _run_biquad(right, coef)
    # Saturacao leve: pre-filtro segura o agudo que geraria
    # harmonico aliasado, tanh macio mistura 30% do molhado,
    # pos-filtro devolve o teto. Cola os parciais sem distorcer.
    if drive > 0:
        pre = _biquad("lp", 11000, 0.7, 0)
        post = _biquad("lp", 16500, 0.7, 0)
        k = 1.0 + drive * 2.2
        norm = math.tanh(k)
        sat = []
        for buf in (left, right):
            wet_buf = _run_biquad(buf, pre)
            wet_buf = [math.tanh(k * x) / norm for x in wet_buf]
            wet_buf = _run_biquad(wet_buf, post)
            sat.append([0.7 * d + 0.3 * w for d, w in zip(buf, wet_buf)])
        left, right = sat
    # Reverb curto; a cauda ja esta prevista na duracao do som.
    left, right = _reverb(left, right, space)
    if not stereo:
        mono = [(a + b) / 2 for a, b in zip(left, right)]
        left = right = mono
    # DC fora, micro-fades nas pontas: comeca e termina em zero.
    for buf in (left, right) if stereo else (left,):
        mean = sum(buf) / len(buf)
        fade_in = int(0.0015 * SR)
        fade_out = int(0.008 * SR)
        for i in range(len(buf)):
            buf[i] -= mean
        for i in range(fade_in):
            buf[i] *= i / fade_in
        for i in range(fade_out):
            buf[-1 - i] *= i / fade_out
    # Loudness percebido por categoria com teto rigido de pico:
    # alerta presente, interface discreta, nada acima de -6 dBFS.
    peak = max(max(abs(x) for x in left), max(abs(x) for x in right)) or 1.0
    energy = sum(x * x for x in left) + sum(x * x for x in right)
    rms = math.sqrt(energy / (2 * n)) or 1.0
    target = 10 ** (level_db / 20)
    scale = min(PEAK / peak, target / rms)
    if peak * scale < 0.13:  # nunca inaudivel por excesso de zelo
        scale = min(PEAK / peak, 0.15 / peak)
    # Quantizacao 24 bits com dither TPDF deterministico.
    rng = random.Random(20270101 + n)
    lsb = 1.0 / 8388607
    frames = bytearray()
    channels = 2 if stereo else 1
    for i in range(n):
        samples = (left[i], right[i]) if stereo else (left[i],)
        for x in samples:
            dither = (rng.random() - rng.random()) * lsb
            v = int(round(max(-1.0, min(1.0, x * scale + dither))
                          * 8388607))
            frames += v.to_bytes(3, "little", signed=True)
    return bytes(frames), channels


# Motivo: Re(0) sobe quinta La(7), resolve tom acima Mi(14 na
# oitava) e pousa no Re(12). Fechar e o motivo ao contrario.
# Cada evento tem timbre, ritmo e duracao proprios: sino para
# notificacao, vidro para informacao, fole para rede e energia,
# madeira para toggle e USB, papel para lixeira e clipboard,
# metal para trinco, percussao para erro e gravacao.
CATALOG = {
    # --- Essencial ---
    "desktop-login": (1.75, [
        dict(start=0.00, dur=1.30, semitones=-12, gain=0.55, timbre="pad", decay=1.7),
        dict(start=0.02, dur=1.05, semitones=0, gain=0.62, timbre="pad", decay=1.9),
        dict(start=0.24, dur=0.95, semitones=7, gain=0.72, timbre="reed", decay=2.0),
        dict(start=0.50, dur=0.95, semitones=14, gain=0.78, timbre="bell", decay=2.2),
        dict(start=0.82, dur=0.88, semitones=12, gain=0.85, timbre="bell", decay=2.0)],
        dict(stereo=True, space=0.30, eq="warm", level_db=-18.5)),
    "desktop-logout": (1.40, [
        dict(start=0.00, dur=0.80, semitones=14, gain=0.72, timbre="bell", decay=2.4),
        dict(start=0.24, dur=0.80, semitones=7, gain=0.70, timbre="reed", decay=2.2),
        dict(start=0.50, dur=0.85, semitones=0, gain=0.72, timbre="pad", decay=2.0),
        dict(start=0.52, dur=0.85, semitones=-12, gain=0.48, timbre="pad", decay=1.8)],
        dict(stereo=True, space=0.28, eq="dark", level_db=-19.5)),
    # Sino: duas notas do motivo, brilho cristalino por cima.
    "message-new-instant": (0.62, [
        dict(start=0.00, dur=0.42, semitones=7, gain=0.82, timbre="bell", decay=3.0),
        dict(start=0.12, dur=0.48, semitones=14, gain=0.88, timbre="bell", decay=2.8),
        dict(start=0.12, dur=0.40, semitones=26, gain=0.22, timbre="glass", decay=3.4)],
        dict(stereo=True, space=0.22, eq="bright", level_db=-19.0)),
    # Aviso: madeira e sino em quinta aberta, firme e curto.
    "dialog-warning": (0.55, [
        dict(start=0.00, dur=0.34, semitones=12, gain=0.88, timbre="wood", decay=3.6),
        dict(start=0.14, dur=0.40, semitones=19, gain=0.82, timbre="bell", decay=3.2)],
        dict(space=0.14, eq="flat", level_db=-18.0)),
    # Erro: fole grave caindo com corpo de percussao, sem gritar.
    "dialog-error": (0.60, [
        dict(start=0.00, dur=0.42, semitones=3, gain=0.85, timbre="reed", decay=3.0),
        dict(start=0.11, dur=0.46, semitones=0, gain=0.90, timbre="reed", decay=3.2),
        dict(start=0.11, dur=0.40, semitones=-12, gain=0.62, timbre="thump", decay=3.4)],
        dict(space=0.12, eq="dark", drive=0.20, level_db=-17.5)),
    # Pergunta: vidro e fole sobem e ficam suspensos, sem resolver.
    "dialog-question": (0.68, [
        dict(start=0.00, dur=0.44, semitones=7, gain=0.72, timbre="glass", decay=2.2),
        dict(start=0.16, dur=0.50, semitones=14, gain=0.74, timbre="reed", decay=1.5)],
        dict(space=0.24, eq="bright", level_db=-19.5)),
    # Informacao: so vidro, passo pequeno e macio, cauda longa.
    "dialog-information": (0.66, [
        dict(start=0.00, dur=0.48, semitones=12, gain=0.70, timbre="glass", decay=2.4),
        dict(start=0.14, dur=0.50, semitones=14, gain=0.66, timbre="glass", decay=2.2)],
        dict(space=0.26, eq="bright", level_db=-21.0)),
    # Captura: obturador de dois cliques e corda resolvendo.
    "screen-capture": (0.48, [
        dict(start=0.00, dur=0.09, semitones=24, gain=0.55, timbre="metal", decay=8.0),
        dict(start=0.07, dur=0.09, semitones=19, gain=0.50, timbre="metal", decay=8.0),
        dict(start=0.15, dur=0.30, semitones=14, gain=0.72, timbre="pluck", decay=3.4),
        dict(start=0.24, dur=0.24, semitones=12, gain=0.82, timbre="pluck", decay=3.2)],
        dict(space=0.16, eq="bright", level_db=-19.0)),
    # Gravacao: pulso unico de percussao e fole para comecar,
    # madeira resolvendo para terminar.
    "x-sirius-record-start": (0.45, [
        dict(start=0.00, dur=0.38, semitones=12, gain=0.80, timbre="thump", decay=2.6),
        dict(start=0.02, dur=0.40, semitones=12, gain=0.55, timbre="reed", decay=2.4)],
        dict(space=0.14, eq="warm", level_db=-19.5)),
    "x-sirius-record-stop": (0.50, [
        dict(start=0.00, dur=0.30, semitones=14, gain=0.80, timbre="wood", decay=3.8),
        dict(start=0.13, dur=0.34, semitones=12, gain=0.88, timbre="wood", decay=3.6)],
        dict(space=0.14, eq="warm", level_db=-19.5)),
    # USB/dispositivo: madeira subindo uma quinta com sino no topo;
    # sair e a mesma madeira descendo, escura e sem sino.
    "device-added": (0.34, [
        dict(start=0.00, dur=0.22, semitones=0, gain=0.82, timbre="wood", decay=3.8),
        dict(start=0.10, dur=0.24, semitones=7, gain=0.88, timbre="wood", decay=3.6),
        dict(start=0.10, dur=0.22, semitones=19, gain=0.30, timbre="bell", decay=4.2)],
        dict(space=0.13, eq="flat", level_db=-19.0)),
    "device-removed": (0.34, [
        dict(start=0.00, dur=0.22, semitones=7, gain=0.82, timbre="wood_dark", decay=3.8),
        dict(start=0.10, dur=0.24, semitones=0, gain=0.88, timbre="wood_dark", decay=3.6)],
        dict(space=0.11, eq="dark", level_db=-19.5)),
    # Falha: sobe na madeira e tropeca no metal com fole.
    "x-sirius-device-failed": (0.62, [
        dict(start=0.00, dur=0.26, semitones=0, gain=0.80, timbre="wood", decay=4.0),
        dict(start=0.11, dur=0.22, semitones=7, gain=0.80, timbre="wood", decay=4.0),
        dict(start=0.23, dur=0.36, semitones=3, gain=0.85, timbre="metal", decay=4.4),
        dict(start=0.23, dur=0.36, semitones=3, gain=0.55, timbre="reed", decay=3.4)],
        dict(space=0.12, eq="dark", drive=0.18, level_db=-18.0)),
    # Rede: gota subindo e vidro resolvendo; cair e fole suspenso.
    "network-connectivity-established": (0.58, [
        dict(start=0.00, dur=0.36, semitones=5, gain=0.78, timbre="drop", decay=2.8),
        dict(start=0.16, dur=0.40, semitones=12, gain=0.80, timbre="glass", decay=2.8)],
        dict(space=0.22, eq="bright", level_db=-20.0)),
    "network-connectivity-lost": (0.62, [
        dict(start=0.00, dur=0.40, semitones=12, gain=0.74, timbre="reed", decay=2.6),
        dict(start=0.16, dur=0.44, semitones=7, gain=0.74, timbre="reed", decay=1.9)],
        dict(space=0.20, eq="dark", level_db=-20.0)),
    # Energia: colchao grave acolhedor; sair desfaz no escuro.
    "power-plug": (0.62, [
        dict(start=0.00, dur=0.50, semitones=-12, gain=0.66, timbre="pad", decay=2.2),
        dict(start=0.05, dur=0.48, semitones=0, gain=0.78, timbre="reed", decay=2.4),
        dict(start=0.20, dur=0.40, semitones=7, gain=0.74, timbre="bell", decay=3.0)],
        dict(space=0.22, eq="warm", level_db=-19.5)),
    "power-unplug": (0.58, [
        dict(start=0.00, dur=0.42, semitones=7, gain=0.74, timbre="reed", decay=2.8),
        dict(start=0.15, dur=0.44, semitones=0, gain=0.78, timbre="reed", decay=2.6),
        dict(start=0.17, dur=0.42, semitones=-12, gain=0.52, timbre="pad", decay=2.2)],
        dict(space=0.18, eq="dark", level_db=-20.0)),
    # Bateria: vidro oco descendo devagar; critica repete o erro
    # grave com percussao; cheia resolve no sino curto.
    "battery-low": (0.72, [
        dict(start=0.00, dur=0.48, semitones=12, gain=0.78, timbre="glass", decay=2.6),
        dict(start=0.24, dur=0.46, semitones=10, gain=0.78, timbre="glass", decay=2.4)],
        dict(space=0.20, eq="flat", level_db=-18.5)),
    "x-sirius-battery-critical": (0.95, [
        dict(start=0.00, dur=0.42, semitones=3, gain=0.90, timbre="reed", decay=3.2),
        dict(start=0.13, dur=0.42, semitones=0, gain=0.92, timbre="reed", decay=3.2),
        dict(start=0.13, dur=0.40, semitones=-12, gain=0.66, timbre="thump", decay=3.4),
        dict(start=0.46, dur=0.42, semitones=3, gain=0.90, timbre="reed", decay=3.2),
        dict(start=0.59, dur=0.34, semitones=0, gain=0.92, timbre="thump", decay=3.4)],
        dict(space=0.12, eq="dark", drive=0.22, level_db=-17.0)),
    "battery-full": (0.55, [
        dict(start=0.00, dur=0.36, semitones=14, gain=0.78, timbre="bell", decay=3.2),
        dict(start=0.14, dur=0.40, semitones=12, gain=0.86, timbre="bell", decay=3.0)],
        dict(space=0.20, eq="bright", level_db=-20.0)),
    # Travar: trinco de metal e fole fechando; destravar abre no
    # trinco e sobe no vidro.
    "desktop-screen-lock": (0.66, [
        dict(start=0.00, dur=0.16, semitones=19, gain=0.62, timbre="metal", decay=6.0),
        dict(start=0.10, dur=0.40, semitones=14, gain=0.70, timbre="reed", decay=3.0),
        dict(start=0.26, dur=0.38, semitones=7, gain=0.76, timbre="reed", decay=3.0),
        dict(start=0.42, dur=0.22, semitones=0, gain=0.80, timbre="wood_dark", decay=4.2)],
        dict(space=0.16, eq="dark", level_db=-19.5)),
    "x-sirius-unlock": (0.58, [
        dict(start=0.00, dur=0.14, semitones=12, gain=0.58, timbre="metal", decay=6.0),
        dict(start=0.09, dur=0.38, semitones=7, gain=0.76, timbre="glass", decay=2.8),
        dict(start=0.22, dur=0.34, semitones=12, gain=0.82, timbre="glass", decay=2.8)],
        dict(space=0.22, eq="bright", level_db=-20.0)),
    # Concluir: corda em arpejo; copia soma papel antes da corda.
    "complete-download": (0.62, [
        dict(start=0.00, dur=0.38, semitones=7, gain=0.80, timbre="pluck", decay=3.2),
        dict(start=0.14, dur=0.38, semitones=14, gain=0.80, timbre="pluck", decay=3.2),
        dict(start=0.28, dur=0.32, semitones=12, gain=0.88, timbre="pluck", decay=3.0)],
        dict(space=0.20, eq="bright", level_db=-19.5)),
    "complete-copy": (0.58, [
        dict(start=0.00, dur=0.26, semitones=14, gain=0.55, timbre="paper", decay=4.0),
        dict(start=0.08, dur=0.38, semitones=14, gain=0.78, timbre="pluck", decay=3.4),
        dict(start=0.22, dur=0.34, semitones=12, gain=0.86, timbre="pluck", decay=3.2)],
        dict(space=0.18, eq="flat", level_db=-20.0)),
    # Atualizacao: vidro subindo; urgente repete no sino firme.
    "software-update-available": (0.64, [
        dict(start=0.00, dur=0.44, semitones=12, gain=0.72, timbre="glass", decay=2.6),
        dict(start=0.18, dur=0.44, semitones=17, gain=0.70, timbre="glass", decay=2.6)],
        dict(space=0.24, eq="bright", level_db=-20.5)),
    "software-update-urgent": (0.80, [
        dict(start=0.00, dur=0.42, semitones=12, gain=0.84, timbre="bell", decay=3.0),
        dict(start=0.18, dur=0.42, semitones=17, gain=0.84, timbre="bell", decay=3.0),
        dict(start=0.38, dur=0.40, semitones=12, gain=0.88, timbre="bell", decay=3.0)],
        dict(space=0.18, eq="flat", level_db=-18.0)),
    # Alarme: sino em frase repetivel, ritmo proprio, sem estridencia.
    "alarm-clock-elapsed": (1.15, [
        dict(start=0.00, dur=0.48, semitones=12, gain=0.88, timbre="bell", decay=2.8),
        dict(start=0.26, dur=0.48, semitones=19, gain=0.88, timbre="bell", decay=2.8),
        dict(start=0.52, dur=0.48, semitones=12, gain=0.88, timbre="bell", decay=2.8),
        dict(start=0.78, dur=0.35, semitones=19, gain=0.88, timbre="bell", decay=2.8)],
        dict(stereo=True, space=0.24, eq="bright", level_db=-17.5)),
    # Lixeira: papel amassado e madeira grave; arquivo e so o
    # papel varrendo para baixo com batida seca.
    "trash-empty": (0.66, [
        dict(start=0.00, dur=0.38, semitones=5, gain=0.85, timbre="paper", decay=2.6),
        dict(start=0.16, dur=0.42, semitones=0, gain=0.82, timbre="wood_dark", decay=3.6),
        dict(start=0.18, dur=0.42, semitones=-12, gain=0.55, timbre="thump", decay=3.4)],
        dict(space=0.14, eq="dark", level_db=-19.5)),
    "file-trash": (0.36, [
        dict(start=0.00, dur=0.30, semitones=7, gain=0.80, timbre="paper", decay=4.2),
        dict(start=0.05, dur=0.24, semitones=0, gain=0.55, timbre="wood_dark", decay=5.0)],
        dict(space=0.10, eq="dark", level_db=-21.0)),
    "audio-volume-change": (0.22, [
        dict(start=0.00, dur=0.20, semitones=12, gain=0.85, timbre="wood", decay=4.4)],
        dict(space=0.08, eq="flat", level_db=-21.5)),
    # --- Expressivo ---
    # Interruptor: madeira clara subindo, escura descendo.
    "x-sirius-toggle-on": (0.36, [
        dict(start=0.00, dur=0.24, semitones=7, gain=0.82, timbre="wood", decay=4.2),
        dict(start=0.09, dur=0.26, semitones=14, gain=0.86, timbre="wood", decay=4.0)],
        dict(space=0.10, eq="flat", level_db=-22.0)),
    "x-sirius-toggle-off": (0.36, [
        dict(start=0.00, dur=0.24, semitones=14, gain=0.82, timbre="wood_dark", decay=4.2),
        dict(start=0.09, dur=0.26, semitones=7, gain=0.86, timbre="wood_dark", decay=4.0)],
        dict(space=0.09, eq="dark", level_db=-22.0)),
    # Clipboard: papel curto com vidro minusculo; negar e batida
    # seca repetida na mesma altura, sem resolucao e sem alarme.
    "x-sirius-clipboard-copy": (0.34, [
        dict(start=0.00, dur=0.26, semitones=17, gain=0.72, timbre="paper", decay=4.6),
        dict(start=0.04, dur=0.26, semitones=17, gain=0.52, timbre="glass", decay=4.2)],
        dict(space=0.12, eq="bright", level_db=-22.0)),
    "x-sirius-clipboard-denied": (0.42, [
        dict(start=0.00, dur=0.18, semitones=10, gain=0.85, timbre="wood_dark", decay=6.5),
        dict(start=0.18, dur=0.22, semitones=10, gain=0.85, timbre="wood_dark", decay=6.5)],
        dict(space=0.06, eq="dark", drive=0.10, level_db=-20.5)),
    # Busca: corda resolvendo; vazio e fole oco descendo.
    "search-results": (0.52, [
        dict(start=0.00, dur=0.36, semitones=14, gain=0.80, timbre="pluck", decay=3.4),
        dict(start=0.14, dur=0.36, semitones=12, gain=0.88, timbre="pluck", decay=3.2)],
        dict(space=0.18, eq="bright", level_db=-21.0)),
    "search-results-empty": (0.56, [
        dict(start=0.00, dur=0.40, semitones=12, gain=0.70, timbre="reed", decay=2.8),
        dict(start=0.16, dur=0.38, semitones=10, gain=0.70, timbre="reed", decay=2.2)],
        dict(space=0.18, eq="dark", level_db=-21.5)),
    # Caps/Num Lock: clique de metal agudo ligado, grave desligado.
    "x-sirius-lock-on": (0.26, [
        dict(start=0.00, dur=0.22, semitones=19, gain=0.82, timbre="metal", decay=5.0)],
        dict(space=0.08, eq="bright", level_db=-22.0)),
    "x-sirius-lock-off": (0.26, [
        dict(start=0.00, dur=0.22, semitones=7, gain=0.82, timbre="metal", decay=5.0)],
        dict(space=0.08, eq="dark", level_db=-22.0)),
    # Contexto: frase de fole; jogo entra firme na corda com
    # percussao e sai no fole descendente.
    "x-sirius-context-change": (0.72, [
        dict(start=0.00, dur=0.44, semitones=0, gain=0.76, timbre="reed", decay=2.6),
        dict(start=0.18, dur=0.44, semitones=10, gain=0.76, timbre="reed", decay=2.6),
        dict(start=0.36, dur=0.34, semitones=12, gain=0.82, timbre="bell", decay=3.0)],
        dict(stereo=True, space=0.24, eq="warm", level_db=-20.5)),
    "x-sirius-game-on": (0.60, [
        dict(start=0.00, dur=0.34, semitones=0, gain=0.88, timbre="pluck", decay=3.6),
        dict(start=0.00, dur=0.30, semitones=-12, gain=0.55, timbre="thump", decay=3.8),
        dict(start=0.13, dur=0.34, semitones=7, gain=0.88, timbre="pluck", decay=3.6),
        dict(start=0.26, dur=0.32, semitones=12, gain=0.92, timbre="pluck", decay=3.4)],
        dict(space=0.16, eq="flat", drive=0.20, level_db=-19.5)),
    "x-sirius-game-off": (0.62, [
        dict(start=0.00, dur=0.42, semitones=12, gain=0.78, timbre="reed", decay=2.8),
        dict(start=0.15, dur=0.42, semitones=7, gain=0.78, timbre="reed", decay=2.8),
        dict(start=0.30, dur=0.30, semitones=0, gain=0.82, timbre="wood_dark", decay=3.8)],
        dict(space=0.16, eq="dark", level_db=-20.5)),
}

# Variantes espaciais e de altura, pre-renderizadas porque o
# SoundEffect do Qt nao tem panorama nem pitch: um arquivo por
# posicao/altura, todos curtos e com o mesmo tratamento.
for pos, pan in (("left", -0.35), ("center", 0.0), ("right", 0.35)):
    # Painel: sopro que abre com vidro na posicao do modulo;
    # fechar varre para baixo e pousa na madeira escura.
    CATALOG[f"x-sirius-panel-open-{pos}"] = (0.44, [
        dict(start=0.00, dur=0.34, semitones=7, gain=0.55, pan=pan,
             timbre="whoosh", decay=2.6),
        dict(start=0.08, dur=0.34, semitones=14, gain=0.74, pan=pan,
             timbre="glass", decay=3.2)],
        dict(stereo=True, space=0.18, eq="bright", level_db=-22.5))
    CATALOG[f"x-sirius-panel-close-{pos}"] = (0.44, [
        dict(start=0.00, dur=0.34, semitones=14, gain=0.50, pan=pan,
             timbre="whoosh", decay=2.6, glide_to=-5.0),
        dict(start=0.08, dur=0.32, semitones=7, gain=0.76, pan=pan,
             timbre="wood_dark", decay=4.0)],
        dict(stereo=True, space=0.15, eq="dark", level_db=-22.5))
for ws in range(1, 11):
    # Altura sobe com o numero do workspace (escala dorica),
    # sopro e madeira varrem o panorama na direcao da troca.
    semis = 12 + [0, 2, 3, 5, 7, 9, 10, 12, 14, 15][ws - 1]
    for direction, pan in (("left", -0.35), ("right", 0.35)):
        CATALOG[f"x-sirius-workspace-{direction}-{ws}"] = (0.34, [
            dict(start=0.00, dur=0.26, semitones=semis - 5, gain=0.42,
                 pan=-pan, timbre="whoosh", decay=3.0,
                 glide_to=5.0 if pan > 0 else -5.0),
            dict(start=0.07, dur=0.26, semitones=semis, gain=0.82,
                 pan=pan, timbre="wood", decay=4.4)],
            dict(stereo=True, space=0.12, eq="flat", level_db=-22.5))
for step in range(9):
    # Volume: bloco de madeira cuja altura acompanha o nivel;
    # passo 0 e o mudo, batida seca e grave.
    if step == 0:
        CATALOG["x-sirius-volume-0"] = (0.26, [
            dict(start=0.00, dur=0.22, semitones=0, gain=0.85,
                 timbre="wood_dark", decay=6.0)],
            dict(space=0.07, eq="dark", level_db=-21.5))
    else:
        semis = 5 + [0, 2, 3, 5, 7, 9, 10, 12][step - 1]
        CATALOG[f"x-sirius-volume-{step}"] = (0.24, [
            dict(start=0.00, dur=0.22, semitones=semis, gain=0.86,
                 timbre="wood", decay=4.6)],
            dict(space=0.09, eq="flat", level_db=-21.5))
for hue in range(6):
    # Wallpaper: acorde de vidro da paleta nova, nota pela matiz
    # dominante (6 setores de 60 graus na escala dorica), com
    # colchao por baixo e cauda longa de assinatura.
    semis = [0, 3, 5, 7, 10, 12][hue]
    CATALOG[f"x-sirius-wallpaper-{hue}"] = (0.78, [
        dict(start=0.00, dur=0.62, semitones=semis - 12, gain=0.48,
             timbre="pad", decay=2.2),
        dict(start=0.00, dur=0.58, semitones=semis, gain=0.72,
             timbre="glass", decay=2.6),
        dict(start=0.12, dur=0.56, semitones=semis + 7, gain=0.64,
             timbre="glass", decay=2.6),
        dict(start=0.26, dur=0.48, semitones=semis + 12, gain=0.68,
             timbre="bell", decay=3.0)],
        dict(stereo=True, space=0.30, eq="bright", level_db=-20.5))


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "..",
        "assets", "sounds")
    os.makedirs(out, exist_ok=True)
    total = 0
    for name, spec in sorted(CATALOG.items()):
        dur, notes = spec[0], spec[1]
        opts = spec[2] if len(spec) > 2 else {}
        if isinstance(opts, bool):  # formato antigo: so estereo
            opts = dict(stereo=opts)
        data, channels = render(dur, notes, **opts)
        path = os.path.join(out, name + ".wav")
        with wave.open(path, "wb") as w:
            w.setnchannels(channels)
            w.setsampwidth(BITS // 8)
            w.setframerate(SR)
            w.writeframes(data)
        total += os.path.getsize(path)
    print(f"{len(CATALOG)} sons, {total / 1024:.0f} KiB em {out} "
          f"({SR} Hz/{BITS} bits)")


if __name__ == "__main__":
    main()
