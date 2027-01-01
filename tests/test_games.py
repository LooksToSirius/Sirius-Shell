import importlib.util, os, sys, tempfile, unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location("games", ROOT / "scripts/games.py")
games = importlib.util.module_from_spec(spec)
sys.modules["games"] = games
spec.loader.exec_module(games)


class GamesTest(unittest.TestCase):
    def test_catalogo_completo(self):
        ids = [t[0] for t in games.TOOLS]
        self.assertEqual(ids, ["mangohud", "gamemode", "gamescope",
                               "goverlay", "protonup-qt", "wine",
                               "lutris", "heroic", "steam",
                               "bottles", "vkbasalt"])

    def test_install_pacman(self):
        self.assertEqual(games.install_command("mangohud"),
                         "sudo pacman -S --needed mangohud lib32-mangohud")

    def test_install_aur_sem_helper_e_honesto(self):
        with mock.patch.object(games, "aur_helper", return_value=None):
            self.assertIsNone(games.install_command("heroic"))
            r = games.cmd_install("heroic")
            self.assertFalse(r["ok"])
        with mock.patch.object(games, "aur_helper", return_value="yay"):
            self.assertEqual(games.install_command("heroic"),
                             "yay -S --needed heroic-games-launcher-bin")

    def test_ausente_e_ausente(self):
        with mock.patch.object(games.shutil, "which", return_value=None), \
             mock.patch.object(games, "pacman_version", return_value=None):
            st = games.tool_status(games.TOOL["steam"])
            self.assertFalse(st["installed"])
            self.assertIsNone(st["version"])

    def test_mangohud_toggle_preserva_resto(self):
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "MangoHud.conf")
            Path(p).write_text("# meu\nfps\nposition=top-right\n")
            games.set_mangohud("cpu_stats", "1", p)
            games.set_mangohud("position", "bottom-left", p)
            cfg = games.parse_mangohud(p)
            self.assertIn("fps", cfg)
            self.assertIn("cpu_stats", cfg)
            self.assertEqual(cfg["position"], "bottom-left")
            self.assertIn("# meu", Path(p).read_text())
            games.set_mangohud("fps", "0", p)
            self.assertNotIn("fps", games.parse_mangohud(p))
            self.assertTrue(os.path.exists(p + ".sirius-bak"))

    def test_mangohud_rejeita_injecao(self):
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "MangoHud.conf")
            self.assertFalse(games.set_mangohud("fps; rm -rf /", "1", p)["ok"])
            self.assertFalse(games.set_mangohud("fps", "1;evil", p)["ok"])

    def test_preset(self):
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "MangoHud.conf")
            r = games.apply_mangohud_preset("compacto", p)
            self.assertTrue(r["ok"])
            self.assertIn("compact", r["config"])

    def test_gamemode_ini(self):
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "gamemode.ini")
            Path(p).write_text("[general]\nrenice=10\n")
            games.set_gamemode("general", "softrealtime", "auto", p)
            games.set_gamemode("gpu", "amd_performance_level", "high", p)
            cfg = games.parse_ini(p)
            self.assertEqual(cfg["general"]["renice"], "10")
            self.assertEqual(cfg["general"]["softrealtime"], "auto")
            self.assertEqual(cfg["gpu"]["amd_performance_level"], "high")
            self.assertFalse(games.set_gamemode("x", "y", "z", p)["ok"])

    def test_governor_valida(self):
        with mock.patch.object(games, "cpu_governors",
                               return_value={"available": ["performance"],
                                             "current": ["powersave"]}):
            self.assertIn("performance", games.governor_command("performance"))
            self.assertIsNone(games.governor_command("turbo;evil"))

    def test_gpu_perf(self):
        fake = [{"card": "card0", "performanceLevel": "auto",
                 "performancePath": "/sys/class/drm/card0/device/power_dpm_force_performance_level"}]
        with mock.patch.object(games, "amd_gpus", return_value=fake):
            self.assertIn("sudo tee", games.gpu_perf_command("high"))
            self.assertIsNone(games.gpu_perf_command("overclock"))

    def test_launch_options(self):
        self.assertEqual(games.launch_options(), "%command%")
        self.assertEqual(
            games.launch_options(gamemode=True, mangohud=True),
            "MANGOHUD=1 gamemoderun %command%")
        self.assertEqual(
            games.launch_options(gamemode=True, mangohud=True,
                                 gamescope=True, width=1920, height=1080,
                                 fps=60),
            "gamemoderun gamescope -W 1920 -H 1080 -r 60 --mangoapp -- %command%")
        self.assertEqual(games.install_command("vkbasalt"),
                         "sudo pacman -S --needed vkbasalt lib32-vkbasalt")



GAME_KEYS = ["gameModeEnabled", "gameDnd", "gameCaffeine",
             "gameReduceAnimations", "gameAnalyzerOff", "gameUseGamemode",
             "gameUseMangohud", "gameUseGamescope", "gameHudPreset",
             "gameFpsLimit", "gameGamescopeWidth", "gameGamescopeHeight",
             "gameGamescopeRefresh", "gameGpuProfile", "gameCpuGovernor",
             "gameLaunchOptions"]


class TestGames(unittest.TestCase):
    def test_config_keys_and_known(self):
        text = (ROOT / "config/Config.qml").read_text(encoding="utf-8")
        for k in GAME_KEYS:
            self.assertRegex(text, rf"property \w+ {k}:", k)
            self.assertIn(f'"{k}"', text.split("knownKeys")[1], k)

    def test_service_singleton_ipc_gated(self):
        svc = (ROOT / "services/Games.qml").read_text(encoding="utf-8")
        self.assertIn("pragma Singleton", svc)
        self.assertIn('target: "sirius-games"', svc)
        # deteccao so com a aba aberta: refresh gated, Process nao nasce rodando
        self.assertIn("if (tabOpen) detect.running = true", svc)
        self.assertIn("running: false", svc)
        qmldir = (ROOT / "services/qmldir").read_text(encoding="utf-8")
        self.assertIn("singleton Games 1.0 Games.qml", qmldir)
        readme = (ROOT / "README.md").read_text(encoding="utf-8")
        self.assertIn("sirius-games", readme)

    def test_search_finds_jogos(self):
        s = (ROOT / "modules/settings/SettingsContent.qml").read_text(encoding="utf-8")
        catalog = (ROOT / "services/SettingsCatalog.qml").read_text(encoding="utf-8")
        self.assertIn('{ id: "jogos"', catalog)
        self.assertIn("gamemode gamescope mangohud", catalog)
        self.assertEqual(s.count('Section { sid: "jogos"'), 1)
        self.assertIn("GamesSection", s)
        self.assertIn('Section { sid: "jogos"', s)
        self.assertIn('property: "tabOpen"', s)

    def test_launch_wrappers(self):
        svc = (ROOT / "services/Games.qml").read_text(encoding="utf-8")
        for token in ("gamemoderun", "MANGOHUD=1", "gamescope -W",
                      "--mangoapp", "scripts/games.py", "governor-set",
                      "gpu-perf-set", "mangohud-preset", "install"):
            self.assertIn(token, svc)
        section = (ROOT / "modules/settings/GamesSection.qml").read_text(encoding="utf-8")
        for tid in ("gamemode", "gamescope", "mangohud", "goverlay",
                    "protonup-qt", "wine", "lutris", "heroic", "bottles",
                    "steam", "vkbasalt"):
            self.assertIn('id:"%s"' % tid, section)



if __name__ == "__main__":
    unittest.main()
