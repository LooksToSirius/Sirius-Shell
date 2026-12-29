#!/usr/bin/env python3
"""Curtir no Spotify via Web API, so com credencial configurada.
Token OAuth do usuario em ~/.config/sirius-shell/spotify-token
(arquivo local, fora do settings.json). Sem token: unavailable,
nada de login inventado. Uso: spotify-like.py <track_id_ou_uri>
"""
import json, os, sys, urllib.request

TOKEN = os.path.expanduser("~/.config/sirius-shell/spotify-token")

def main(arg):
    if not os.path.exists(TOKEN):
        print(json.dumps({"ok": False, "reason": "unavailable"})); return
    track = arg.replace("spotify:track:", "").split("/")[-1].split("?")[0]
    token = open(TOKEN).read().strip()
    req = urllib.request.Request(
        f"https://api.spotify.com/v1/me/tracks?ids={track}", method="PUT",
        headers={"Authorization": f"Bearer {token}"})
    try:
        urllib.request.urlopen(req, timeout=8)
        print(json.dumps({"ok": True}))
    except Exception as e:
        print(json.dumps({"ok": False, "reason": str(e)}))

if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "")
