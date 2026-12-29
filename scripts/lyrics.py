#!/usr/bin/env python3
"""Letra sincronizada via lrclib.net (fonte publica, sem chave).
Uso: lyrics.py "artista" "titulo" [album] [duracao_seg]
Saida JSON: {found, synced:[{t,text}], plain, source[, error]}
Cache em ~/.cache/sirius-shell/lyrics/. Sem letra (404/resposta
vazia): cache negativo de 7 dias. Falha transitoria (rede, 5xx,
JSON quebrado) NAO vira "sem letra": volta com error e nao grava
cache, pra proxima abertura tentar de novo. Cache corrompido e
descartado e buscado de novo, nunca traceback.
Limite honesto: lrclib e colaborativo; cobertura varia, sincronia
pode estar deslocada. Nunca inventa letra.
"""
import hashlib, json, os, re, sys, time, urllib.error, urllib.parse, urllib.request

CACHE = os.path.expanduser("~/.cache/sirius-shell/lyrics")
NEGATIVE_TTL = 7 * 24 * 3600  # sem letra hoje pode ter letra depois
# Negativos gravados pela versao antiga nao distinguiam falha de
# rede de "sem letra" (sem campo "v"): confiar neles so por 1h e
# regravar no formato novo na proxima busca.
LEGACY_NEGATIVE_TTL = 3600
CACHE_VERSION = 2

_STAMP = re.compile(r"\[(\d+):(\d{1,2})(?:[.:](\d{1,3}))?\]")
_OFFSET = re.compile(r"\[offset:\s*([+-]?\d+)\s*\]", re.IGNORECASE)
_INLINE_STAMP = re.compile(r"<\d+:\d{1,2}(?:[.:]\d{1,3})?>")

def cache_fresh(path, data, now=None):
    if not isinstance(data, dict):
        return False
    if data.get("found"):
        return True
    if data.get("error"):
        return False  # transitorio nunca e resposta definitiva
    stamp = data.get("fetched_at")
    if not stamp:
        try: stamp = os.path.getmtime(path)
        except OSError: return False
    ttl = NEGATIVE_TTL if data.get("v") == CACHE_VERSION else LEGACY_NEGATIVE_TTL
    return (now or time.time()) - stamp < ttl

def parse_lrc(lrc):
    """LRC -> [{t, text}] ordenado.

    Trata o que o lrclib realmente entrega: varias marcas na
    mesma linha ([00:10][00:20]refrao), [offset:+500] (positivo
    antecipa a letra), marcas fora de ordem, tags de metadado
    ([ti:], [ar:]...), marcas inline de LRC estendido e linhas
    instrumentais vazias (mantidas no meio: apagam o destaque
    durante o trecho sem voz; pontas vazias sao cortadas).
    """
    if not lrc:
        return []
    offset = 0.0
    m = _OFFSET.search(lrc)
    if m:
        offset = int(m.group(1)) / 1000.0
    out = []
    for line in lrc.splitlines():
        # So marcas coladas no inicio contam como tempo; uma
        # marca no meio do texto nao pode comer a letra.
        stamps = []
        pos = 0
        while True:
            s = _STAMP.match(line, pos)
            if not s:
                break
            stamps.append(s)
            pos = s.end()
        if not stamps:
            continue
        text = _INLINE_STAMP.sub("", line[pos:]).strip()
        for s in stamps:
            frac = (s.group(3) or "0").ljust(3, "0")
            t = int(s.group(1)) * 60 + int(s.group(2)) + int(frac) / 1000.0
            out.append({"t": max(0.0, round(t - offset, 3)), "text": text})
    out.sort(key=lambda x: x["t"])
    dedup = []
    for x in out:
        if dedup and dedup[-1] == x:
            continue
        dedup.append(x)
    while dedup and not dedup[0]["text"]:
        dedup.pop(0)
    while dedup and not dedup[-1]["text"]:
        dedup.pop()
    return dedup

def _cache_path(artist, title, album, duration):
    # Duracao entra na chave: live/remaster com mesmo titulo,
    # artista e album nao herda a letra da versao de estudio.
    dur = str(int(duration)) if duration else ""
    key = hashlib.sha1(
        f"{artist}|{title}|{album}|{dur}".lower().encode()).hexdigest()
    return os.path.join(CACHE, key + ".json")

def _read_cache(path):
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError):
        return None  # corrompido/ilegivel: busca de novo
    return data if isinstance(data, dict) else None

def _write_cache(path, result):
    try:
        os.makedirs(CACHE, exist_ok=True)
        tmp = path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(result, f)
        os.replace(tmp, path)
    except OSError:
        pass  # cache e otimizacao; falhar nele nao perde a letra

def fetch(artist, title, album="", duration=0):
    path = _cache_path(artist, title, album, duration)
    cached = _read_cache(path)
    if cached is not None and cache_fresh(path, cached):
        return cached
    q = {"artist_name": artist, "track_name": title}
    if album: q["album_name"] = album
    if duration: q["duration"] = int(duration)
    url = "https://lrclib.net/api/get?" + urllib.parse.urlencode(q)
    result = {"found": False, "synced": [], "plain": "",
              "source": "lrclib", "v": CACHE_VERSION}
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "SiriusShell/1.0"})
        with urllib.request.urlopen(req, timeout=8) as resp:
            data = json.load(resp)
        if not isinstance(data, dict):
            raise ValueError("resposta inesperada")
        synced = parse_lrc(data.get("syncedLyrics"))
        plain = data.get("plainLyrics") or ""
        if synced or plain:
            result = {"found": True, "synced": synced, "plain": plain,
                      "source": "lrclib", "v": CACHE_VERSION}
    except urllib.error.HTTPError as e:
        if e.code != 404:
            # 5xx/429/etc: transitorio, nao "sem letra".
            result["error"] = f"http-{e.code}"
            result["fetched_at"] = time.time()
            return result
        # 404 = lrclib nao tem: negativo legitimo, cacheavel.
    except Exception:
        result["error"] = "network"
        result["fetched_at"] = time.time()
        return result
    result["fetched_at"] = time.time()
    _write_cache(path, result)
    return result

if __name__ == "__main__":
    a = sys.argv[1] if len(sys.argv) > 1 else ""
    t = sys.argv[2] if len(sys.argv) > 2 else ""
    al = sys.argv[3] if len(sys.argv) > 3 else ""
    d = float(sys.argv[4]) if len(sys.argv) > 4 else 0
    print(json.dumps(fetch(a, t, al, d)))
