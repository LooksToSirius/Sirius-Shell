import importlib.util, os
spec = importlib.util.spec_from_file_location("lyrics", os.path.join(os.path.dirname(__file__), "..", "scripts", "lyrics.py"))
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
def test_parse():
    out = m.parse_lrc("[00:12.50]linha um\n[01:03.00]linha dois\nlixo")
    assert out == [{"t": 12.5, "text": "linha um"}, {"t": 63.0, "text": "linha dois"}]

def test_negative_cache_ttl(tmp_path=None):
    import time
    now = time.time()
    assert m.cache_fresh("x", {"found": True}, now)
    assert m.cache_fresh("x", {"found": False, "fetched_at": now - 3600}, now)
    assert not m.cache_fresh("x", {"found": False, "fetched_at": now - m.NEGATIVE_TTL - 1}, now)
