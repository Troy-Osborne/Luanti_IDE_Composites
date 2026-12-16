"""Set NSR_TEST=1 with the trusted checkout on PYTHONPATH for peer checks."""
import os
import unittest

from bridge.capabilities import make_registry
from bridge.nsr import NSR


class Defaults(unittest.TestCase):
    def test_no_implicit_controller(self):
        with self.assertRaises(ValueError):
            make_registry().invoke("nsr.propose", {})


@unittest.skipUnless(os.getenv("NSR_TEST") == "1", "requires trusted NSR checkout")
class Peer(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.adapter = NSR()

    def setUp(self):
        self.obs = dict(schema="slf.observation/1", ticket="17-22-1", task="seek", mind="iris",
                        body="m4", revision=2.0, distance=2., bearing=.5, right=.15, left=-.15)

    def test_calibration_and_correction(self):
        for sign in (1, -1):
            for bearing in (-.3, 0., .3):
                obs = dict(self.obs, right=.15*sign, left=-.15*sign, bearing=bearing)
                p = self.adapter.propose(obs)
                expected = "forward" if not bearing else "right" if bearing*sign > 0 else "left"
                self.assertEqual(p, dict(schema="slf.proposal/1", ticket=obs["ticket"], action=expected))
        self.assertEqual(self.adapter.propose(dict(self.obs, distance=.4))["action"], "stop")

    def test_reject_untrusted_observations(self):
        for key, value in [("schema", "v2"), ("right", -.15), ("right", .01), ("left", False),
                           ("mind", "other"), ("revision", 2.2), ("revision", True), ("ticket", ""),
                           ("distance", float("nan")), ("bearing", 3.2), ("code", "execute")]:
            with self.subTest(key=key), self.assertRaises(ValueError):
                self.adapter.propose(dict(self.obs, **{key: value}))

    def test_bounded_design_selection(self):
        obs = dict(schema="slf.observation/1", ticket="1", task="compose",
                   candidates=[dict(parts=7, moving_tool=False), dict(parts=10, moving_tool=True),
                               dict(parts=8, moving_tool=True), dict(parts=11, moving_tool=True)])
        self.assertEqual(self.adapter.propose(obs)["choice"], 3)
        obs["candidates"] = obs["candidates"][-1:]
        self.assertEqual(self.adapter.propose(obs)["choice"], 0)
        for v in ([], obs["candidates"]*9, [dict(parts=3, moving_tool=1)]):
            with self.assertRaises(ValueError):
                self.adapter.propose(dict(obs, candidates=v))
