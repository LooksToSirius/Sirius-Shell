"""Notificacao residente em loop: anti-piscada completo.

Contrato: residente nao e so expireTimeout 0. Emissor que fecha
a propria notificacao antes do timeout do toast e reabre a
mesma (resumo/corpo iguais a menos dos numeros) e update, nao
notificacao nova: sem toast novo, sem som, janela renovada a
cada update. Urgencia maior fura o silencio. Delegate de toast
recriado nao repete a animacao de entrada nem zera o relogio.
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read(p):
    return (ROOT / p).read_text(encoding="utf-8")


class ResidentLoop(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.qml = read("modules/notifications/Notifications.qml")

    def test_key_and_body_normalize_digits(self):
        self.assertIn("function normText(s)", self.qml)
        self.assertIn(r'replace(/\d+/g, "#")', self.qml)
        self.assertIn("normText(n.summary", self.qml)
        self.assertIn("normText(n.body", self.qml)

    def test_silence_not_only_expire_zero(self):
        self.assertIn("prev.resident && now - prev.at < residentMs",
                      self.qml)
        self.assertIn("bodyNorm === prev.body", self.qml)
        self.assertIn("expire === 0 && now - prev.at < silenceMs",
                      self.qml)
        # Urgencia maior continua furando o silencio.
        self.assertIn("urgency <= prev.urgency", self.qml)

    def test_early_close_marks_resident(self):
        self.assertIn("entry.resident = true", self.qml)
        self.assertIn("age < limitSec * 1000 - 500", self.qml)

    def test_silent_update_refreshes_window(self):
        # Sem renovar, residente continuo reabriria toast e som
        # ao fim da janela mesmo sem parar de atualizar.
        self.assertIn("if (alreadyShowing || silent)", self.qml)
        block = self.qml.split("if (alreadyShowing || silent)")[1]
        self.assertIn("at: now", block.split("return")[0])

    def test_sound_only_after_silence_check(self):
        self.assertLess(self.qml.index("if (alreadyShowing || silent)"),
                        self.qml.index('Sounds.play(urgency >= 2'))

    def test_remove_toast_by_uid_not_identity(self):
        # modelData do delegate e copia do objeto do array:
        # remover por identidade nao removia nada e o toast
        # entrava no loop dispensa/remove/pisca pra sempre.
        self.assertIn("toasts.filter(t => t.uid !== item.uid)",
                      self.qml)
        self.assertNotIn("toasts.filter(t => t !== item)", self.qml)

    def test_safety_timer_not_postponed_by_restart(self):
        self.assertIn("running: pending.length > 0", self.qml)
        self.assertNotIn("safetyTimer.restart()", self.qml)

    def test_toast_timer_uses_real_clock(self):
        # Somar 200ms por disparo estica o toast sob carga.
        self.assertNotIn("elapsedMs += 200", self.qml)
        self.assertIn("Date.now() - modelData.shownAt", self.qml)
        self.assertIn("toastHover.hoverMs", self.qml)

    def test_recreated_delegate_does_not_replay_enter(self):
        self.assertIn("Date.now() - modelData.shownAt", self.qml)
        self.assertIn("Motion.enter + 3 * Motion.stagger", self.qml)
        self.assertIn("property real elapsedMs: Math.max(0,", self.qml)


if __name__ == "__main__":
    unittest.main()
