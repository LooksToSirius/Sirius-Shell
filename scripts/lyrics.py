#!/usr/bin/env python3
"""Letra sincronizada via lrclib.net (fonte publica, sem chave).
Uso: lyrics.py "artista" "titulo" [album] [duracao_seg]
Saida JSON: {found, synced:[{t,text}], plain, source}
Cache em ~/.cache/sirius-shell/lyrics/. Sem rede/sem letra: found=false.
Limite honesto: lrclib e colaborativo; cobertura varia, sincronia pode
estar deslocada. Nunca inventa letra.
"""
import hashlib, json, os, sys, time, urllib.parse, urllib.request

CACHE = os.path.expanduser("~/.cache/sirius-shell/lyrics")
NEGATIVE_TTL = 7 * 24 * 3600  # sem letra hoje pode ter letra depois

def cache_fresh(path, data, now=None):
    if data.get("found"):
        return True
    stamp = data.get("fetched_at")
    if not stamp:
        try: stamp = os.path.getmtime(path)
        except OSError: return False
    return (now or time.time()) - stamp < NEGATIVE_TTL

def parse_lrc(lrc):
    out = []
    for line in (lrc or "").splitlines():
        if not line.startswith("["):
            continue
        try:
            stamp, text = line[1:].split("]", 1)
            m, s = stamp.split(":")
            out.append({"t": int(m) * 60 + float(s), "text": text.strip()})
        except Exception:
            continue
    return [x for x in out if x["text"]]

def fetch(artist, title, album="", duration=0):
    key = hashlib.sha1(f"{artist}|{title}|{album}".lower().encode()).hexdigest()
    os.makedirs(CACHE, exist_ok=True)
    path = os.path.join(CACHE, key + ".json")
    if os.path.exists(path):
        cached = json.load(open(path))
        if cache_fresh(path, cached):
            return cached
    q = {"artist_name": artist, "track_name": title}
    if album: q["album_name"] = album
    if duration: q["duration"] = int(duration)
    url = "https://lrclib.net/api/get?" + urllib.parse.urlencode(q)
    result = {"found": False, "synced": [], "plain": "", "source": "lrclib"}
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "SiriusShell/1.0"})
        data = json.load(urllib.request.urlopen(req, timeout=8))
        synced = parse_lrc(data.get("syncedLyrics"))
        plain = data.get("plainLyrics") or ""
        if synced or plain:
            result = {"found": True, "synced": synced, "plain": plain, "source": "lrclib"}
    except Exception:
        pass
    result["fetched_at"] = time.time()
    json.dump(result, open(path, "w"))
    return result

if __name__ == "__main__":
    a = sys.argv[1] if len(sys.argv) > 1 else ""
    t = sys.argv[2] if len(sys.argv) > 2 else ""
    al = sys.argv[3] if len(sys.argv) > 3 else ""
    d = float(sys.argv[4]) if len(sys.argv) > 4 else 0
    print(json.dumps(fetch(a, t, al, d)))
