#!/usr/bin/env python3
"""Busca federada da Sirius: provedor de arquivos (JSON no stdout).

Uso: search.py files <termo> [--root DIR] [--limit N]
Varre a home do usuario (profundidade limitada, sem ocultos nem
caches), casa o termo no nome (sem acento/caixa) e devolve ate N
resultados ordenados por relevancia simples: prefixo, depois nome
curto, depois mais recente. Nunca segue symlink de diretorio.
"""
import json
import os
import sys
import unicodedata
from pathlib import Path

SKIP = {"node_modules", "__pycache__", ".cache", ".git", "snap"}
MAX_DEPTH = 5
MAX_VISITED = 60000


def norm(s):
    return "".join(c for c in unicodedata.normalize("NFKD", s.lower())
                   if not unicodedata.combining(c))


def search_files(term, root, limit=8):
    q = norm(term.strip())
    if len(q) < 2:
        return []
    root = Path(root).expanduser()
    hits, visited = [], 0
    for dirpath, dirnames, filenames in os.walk(root, followlinks=False):
        rel = Path(dirpath).relative_to(root)
        depth = 0 if str(rel) == "." else len(rel.parts)
        dirnames[:] = [d for d in dirnames
                       if not d.startswith(".") and d not in SKIP]
        if depth >= MAX_DEPTH:
            dirnames[:] = []
        for name in filenames + list(dirnames):
            visited += 1
            if visited > MAX_VISITED:
                break
            n = norm(name)
            if q not in n:
                continue
            p = Path(dirpath) / name
            try:
                mtime = p.stat().st_mtime
            except OSError:
                continue
            hits.append({
                "name": name,
                "path": str(p),
                "dir": str(Path(dirpath)),
                "isDir": p.is_dir(),
                "_score": (0 if n.startswith(q) else 1, len(name), -mtime),
            })
        if visited > MAX_VISITED:
            break
    hits.sort(key=lambda h: h["_score"])
    for h in hits:
        del h["_score"]
    return hits[:limit]


def main(argv):
    if len(argv) < 3 or argv[1] != "files":
        print(json.dumps([]))
        return 0
    root, limit, term = Path.home(), 8, argv[2]
    rest = argv[3:]
    while rest:
        if rest[0] == "--root" and len(rest) > 1:
            root, rest = Path(rest[1]), rest[2:]
        elif rest[0] == "--limit" and len(rest) > 1:
            limit, rest = int(rest[1]), rest[2:]
        else:
            rest = rest[1:]
    print(json.dumps(search_files(term, root, limit), ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
