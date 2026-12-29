#!/usr/bin/env python3
"""Rede de seguranca da Sirius Shell: tudo que da pra checar sem GUI.

Roda na maquina do autor, na VM e no CI, sem rede:
  - testes Python (unittest discover em tests/)
  - sintaxe de todo .py do repo (compile em memoria, sem __pycache__)
  - i18n: os 6 dicionarios com o mesmo conjunto de chaves
  - estrela nunca e logo da Sirius (glifos f005/f006/f089, ✦, ★)
  - nenhum caminho pessoal nem nome real do autor no codigo
  - padroes de primeira execucao (ingles, sem widgets, sem cidade,
    welcomeDone false, tema preset)
  - settings.json fora da arvore versionada
  - Config: knownKeys so com propriedade real (setting orfao e bug)
  - IPC: todo alvo IpcHandler documentado no README

Saida clara por item, exit 1 se qualquer item falhar.
Uso: python3 scripts/check.py [--skip-tests]
"""
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CODE_SUFFIXES = {".qml", ".py", ".sh", ".js", ".md", ".json", ".yml", ".yaml"}
# Este arquivo e os testes citam os padroes proibidos de proposito.
SCAN_EXCLUDE = {"scripts/check.py"}
SCAN_EXCLUDE_PREFIX = ("tests/",)

failures = []


def report(ok, label, detail=""):
    print(("ok   " if ok else "FALHA") + "  " + label + ((" — " + detail) if detail else ""))
    if not ok:
        failures.append(label)


def code_files():
    for p in sorted(ROOT.rglob("*")):
        if not p.is_file() or p.suffix not in CODE_SUFFIXES:
            continue
        rel = p.relative_to(ROOT).as_posix()
        if rel in SCAN_EXCLUDE or rel.startswith(SCAN_EXCLUDE_PREFIX):
            continue
        if "__pycache__" in rel or rel == "config/settings.json":
            continue
        yield rel, p


def check_python_syntax():
    bad = []
    for rel, p in code_files():
        if p.suffix != ".py":
            continue
        try:
            compile(p.read_text(encoding="utf-8"), rel, "exec")
        except SyntaxError as e:
            bad.append(f"{rel}:{e.lineno} {e.msg}")
    report(not bad, "sintaxe Python", "; ".join(bad))


def i18n_dicts():
    text = (ROOT / "config" / "I18n.qml").read_text(encoding="utf-8")
    dicts = {}
    decoder = json.JSONDecoder()
    for lang in ("en", "es", "fr", "de", "ja", "zh"):
        marker = f'"{lang}": {{'
        i = text.index(marker) + len(marker) - 1
        obj, _ = decoder.raw_decode(text[i:])
        dicts[lang] = obj
    return dicts


def check_i18n():
    try:
        dicts = i18n_dicts()
    except Exception as e:
        report(False, "i18n parse", str(e))
        return
    counts = {lang: len(d) for lang, d in dicts.items()}
    base = set(dicts["en"])
    diffs = []
    for lang, d in dicts.items():
        if set(d) != base:
            diffs.append(f"{lang}: faltam {sorted(base - set(d))[:3]} sobram {sorted(set(d) - base)[:3]}")
    report(not diffs, "i18n chaves iguais nos 6 dicionarios",
           ", ".join(f"{k}={v}" for k, v in counts.items()) + ("; " + "; ".join(diffs) if diffs else ""))


STAR = re.compile(r"\\uf005|\\uf006|\\uf089|✦|★|sparkle", re.IGNORECASE)
PERSONAL = re.compile(r"/home/arch|Rafael Garibaldi|rafaelgaribaldi")


def check_forbidden():
    star, personal = [], []
    for rel, p in code_files():
        text = p.read_text(encoding="utf-8", errors="replace")
        if STAR.search(text):
            star.append(rel)
        if PERSONAL.search(text):
            personal.append(rel)
    report(not star, "estrela nunca e logo", ", ".join(star))
    report(not personal, "sem caminho pessoal/nome real", ", ".join(personal))


DEFAULTS = [
    (r'property string language: "en"', "idioma padrao ingles"),
    (r"property bool welcomeDone: false", "welcomeDone false"),
    (r"property var desktopWidgets: \[\]", "sem widgets por padrao"),
    (r'property string weatherCity: ""', "clima sem cidade fixa"),
    (r'property string themeSource: "preset"', "tema preset sem wallpaper"),
    (r'"/Pictures/Wallpapers"', "wallpaperDir generico"),
]


def check_defaults():
    text = (ROOT / "config" / "Config.qml").read_text(encoding="utf-8")
    for pattern, label in DEFAULTS:
        report(bool(re.search(pattern, text)), "primeira execucao: " + label)


def check_settings_out():
    # Na maquina do autor o settings.json vive na arvore (gitignored);
    # o que nao pode e estar versionado. Sem git (snapshot/CI), nao pode existir.
    if (ROOT / ".git").exists():
        r = subprocess.run(["git", "ls-files"], cwd=ROOT, capture_output=True, text=True)
        found = [l for l in r.stdout.splitlines() if l.endswith("settings.json")]
    else:
        found = [str(p.relative_to(ROOT)) for p in ROOT.rglob("settings.json")]
    report(not found, "settings.json fora do versionamento", ", ".join(found))


def check_config_keys():
    text = (ROOT / "config" / "Config.qml").read_text(encoding="utf-8")
    m = re.search(r"knownKeys: \[(.*?)\]", text, re.S)
    known = set(re.findall(r'"(\w+)"', m.group(1))) if m else set()
    props = set(re.findall(r"property (?:string|bool|int|real|var|color) (\w+)", text))
    orphans = sorted(known - props)
    report(not orphans, "Config knownKeys com propriedade real", ", ".join(orphans))


def check_ipc_documented():
    readme = (ROOT / "README.md").read_text(encoding="utf-8")
    targets = set()
    for rel, p in code_files():
        if p.suffix == ".qml":
            targets |= set(re.findall(r'target:\s*"(sirius[\w-]*)"',
                                       p.read_text(encoding="utf-8", errors="replace")))
    missing = sorted(t for t in targets if t not in readme)
    report(not missing, "IPC documentado no README", ", ".join(missing))


def check_tests():
    r = subprocess.run(
        [sys.executable, "-m", "unittest", "discover", "-s", "tests"],
        cwd=ROOT, capture_output=True, text=True)
    tail = (r.stderr or r.stdout).strip().splitlines()
    report(r.returncode == 0, "testes Python", tail[-1] if tail else "")
    if r.returncode != 0:
        print(r.stdout)
        print(r.stderr)


def main():
    skip_tests = "--skip-tests" in sys.argv
    check_python_syntax()
    check_i18n()
    check_forbidden()
    check_defaults()
    check_settings_out()
    check_config_keys()
    check_ipc_documented()
    if not skip_tests:
        check_tests()
    if failures:
        print(f"\n{len(failures)} falha(s): " + "; ".join(failures))
        return 1
    print("\ntudo verde")
    return 0


if __name__ == "__main__":
    sys.exit(main())
