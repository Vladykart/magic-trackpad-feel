"""Unit tests for the trackpad-feel engine, using synthetic touch streams (no hardware)."""
import importlib.machinery
import importlib.util
import pathlib
import random
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
_loader = importlib.machinery.SourceFileLoader("trackpad_feel", str(ROOT / "bin" / "trackpad-feel"))
_spec = importlib.util.spec_from_loader("trackpad_feel", _loader)
tf = importlib.util.module_from_spec(_spec)
_loader.exec_module(tf)
tf.CONFIG_PATH = "/nonexistent/trackpad-feel.toml"  # built-in defaults only

UPM = 46.0      # units per mm
REPORT = 0.011  # the trackpad reports every ~11 ms


class FakeTrackpad:
    def __init__(self):
        self.pulses = []

    def pulse(self, ss, cc=0x01, dd=0x01):
        self.pulses.append((ss, cc, dd))
        return True


class ScrollDetentTests(unittest.TestCase):
    def setUp(self):
        random.seed(7)
        self.cfg = tf.Config()

    def scroll(self, mm_s, secs, noise=2.0, pinch_mm_s=0.0, pressure=20):
        tp, sd = FakeTrackpad(), tf.ScrollDetents()
        t, y = 0.0, 0.0
        while t < secs:
            y += mm_s * UPM * REPORT
            cx, cy = random.gauss(0, noise), y + random.gauss(0, noise)
            spread = 900 + pinch_mm_s * UPM * t
            touches = [(1, cx - spread / 2, cy, pressure), (2, cx + spread / 2, cy, pressure)]
            sd.feed(self.cfg, UPM, touches, t, tp)
            t += REPORT
        return tp.pulses

    def test_very_slow_scroll_still_ticks(self):
        # 2 mm/s for 3 s = 6 mm of travel at a 2.5 mm slow spacing -> 2 detents
        self.assertEqual(len(self.scroll(2, 3.0)), 2)

    def test_slow_detents_are_firm_and_dense(self):
        pulses = self.scroll(5, 3.0)                   # 15 mm at 2.5 mm spacing
        self.assertIn(len(pulses), (5, 6))             # the 6th sits exactly on the boundary
        self.assertTrue(all(p[0] == self.cfg["scroll"]["strength_slow"] for p in pulses))

    def test_fast_detents_are_light_and_sparse(self):
        pulses = self.scroll(120, 3.0)                 # 360 mm of travel
        self.assertLess(len(pulses), 360 / 6.0)        # spread out (fast spacing 7 mm)
        self.assertTrue(all(p[0] == self.cfg["scroll"]["strength_fast"] for p in pulses[5:]))
        self.assertLess(len(pulses) / 3.0, 25)          # well under a buzz

    def test_pinch_does_not_tick(self):
        self.assertEqual(self.scroll(0.0, 2.0, pinch_mm_s=30.0), [])

    def test_resting_fingers_do_not_tick(self):
        self.assertEqual(self.scroll(0.0, 3.0, noise=3.0), [])

    def test_two_finger_click_does_not_tick(self):
        self.assertEqual(self.scroll(14, 2.0, pressure=200), [])


class GestureTests(unittest.TestCase):
    def setUp(self):
        self.cfg = tf.Config()

    def run_sequence(self, seq):
        tp, g = FakeTrackpad(), tf.Gestures()
        t = 0.0
        for n, x in seq:
            g.feed(self.cfg, UPM, [(i, x + i * 300, 0, 20) for i in range(n)], t, tp)
            t += REPORT
        return tp.pulses, g, t

    def test_three_finger_move_grab_and_drop(self):
        seq = [(3, 0)] + [(3, i * 30) for i in range(1, 30)] + [(2, 900), (1, 900), (0, 900)]
        pulses, _, _ = self.run_sequence(seq)
        g = self.cfg["gesture"]
        self.assertEqual([p[0] for p in pulses], [g["grab_strength"], g["drop_strength"]])

    def test_four_finger_swipe_lifting_one_by_one_has_no_drop(self):
        seq = [(4, 0)] + [(4, i * 30) for i in range(1, 30)] + [(3, 900), (2, 900), (1, 900), (0, 900)]
        pulses, _, _ = self.run_sequence(seq)
        self.assertEqual(pulses, [])

    def test_commit_gate(self):
        seq = [(4, 0)] + [(4, i * 30) for i in range(1, 30)] + [(0, 900)]
        _, g, end = self.run_sequence(seq)
        self.assertTrue(g.recent(self.cfg, end + 0.2))
        self.assertFalse(g.recent(self.cfg, end + 1.0))

    def test_keyboard_only_never_opens_gate(self):
        self.assertFalse(tf.Gestures().recent(self.cfg, 100.0))


class ProtocolTests(unittest.TestCase):
    def test_parse_touch_report(self):
        # One finger: x=100, y=-200 (y is inverted in the report), pressure 30, state "down".
        x, y = 100, 200
        b0 = x & 0xFF
        b1 = ((x >> 8) & 0x1F) | ((y & 0x07) << 5)
        b2 = (y >> 3) & 0xFF
        b3 = 0x80 | ((y >> 11) & 0x03)
        report = bytes([0x31, 0, 0, 0, b0, b1, b2, b3, 0, 0, 0, 30, 0x05])
        self.assertEqual(tf.parse_touches(report), [(5, 100, -200, 30)])

    def test_non_touch_report_is_ignored(self):
        self.assertIsNone(tf.parse_touches(bytes([0x90, 0x01, 0x64])))


if __name__ == "__main__":
    unittest.main()
