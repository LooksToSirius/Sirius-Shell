#!/usr/bin/env python3
"""i18n dos scripts da Sirius: le os dicionarios do config/I18n.qml.

Fonte unica: as traducoes vivem no I18n.qml (pt-BR e a fonte, as
strings no codigo). Script que mostra texto pro usuario (doctor,
janela de terminal de instalacao) usa tr() e segue o idioma das
configuracoes, igual a shell. Sem settings.json, ingles (padrao de
instalacao nova).
"""
import json
import os
import re

SHELL_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SETTINGS = os.path.join(SHELL_DIR, "config", "settings.json")
I18N_QML = os.path.join(SHELL_DIR, "config", "I18n.qml")
LANGS = ("en", "pt-BR", "es", "fr", "de", "it", "ja", "zh")

_cache = {}


def language():
    try:
        with open(SETTINGS, encoding="utf-8") as f:
            lang = json.load(f).get("language", "en")
    except Exception:
        lang = "en"
    return lang if lang in LANGS else "en"


def _dict(lang):
    if lang not in _cache:
        table = {}
        if lang != "pt-BR":
            try:
                text = open(I18N_QML, encoding="utf-8").read()
                marker = '"%s": {' % lang
                i = text.index(marker) + len(marker) - 1
                table, _ = json.JSONDecoder().raw_decode(text[i:])
            except Exception:
                table = {}
        _cache[lang] = table
    return _cache[lang]


def tr(source, lang=None):
    """Traduz a string-fonte pt-BR; sem traducao, devolve a fonte."""
    lang = lang or language()
    if lang == "pt-BR":
        return source
    return _dict(lang).get(source, source)
