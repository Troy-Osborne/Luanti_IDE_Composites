import copy
import unittest
from threading import Thread

from bridge.capabilities import make_registry
from bridge.embodiment import Mailbox, MailboxError
from bridge.embodiment_client import ClientError, EmbodimentClient
from bridge.server import make_server

GAME = "worldTestToken123456"
APP = "applicationToken123456"
NSR = "reasonerChannelToken123456"
VISION = "visionChannelToken123456"


def frame(tick=0, generation=1):
    return {
        "channel": "nsr", "project": "p1", "source": "d1", "name": "Crane",
        "generation": generation, "tick": tick,
        "sensors": {"blocked": "Previous action blocked"}, "actuators": {"joint.arm": "Move the arm"},
        "observation": {
            "position": {"x": 0, "y": 0, "z": 0},
            "sensors": {"blocked": 0},
            "parts": {"core": {"x": 0, "y": 0, "z": 0, "yaw": 0}},
        },
    }


class MailboxTests(unittest.TestCase):
    def setUp(self):
        self.now = 0
        self.mailbox = Mailbox(clock=lambda: self.now)

    def exchange(self, selected, session="world"):
        return self.mailbox.exchange({"session": session, "frames": selected})

    def observe(self, channel="nsr", session=None):
        return self.mailbox.observe({"channel": channel, "session": session})["frames"]

    def submit(self, value, **kwargs):
        return self.mailbox.submit({"session": "world", "id": "b1", "generation": 1,
                                    "tick": 0, "kind": "actions", "value": value, **kwargs})

    def test_routing_uses_world_body_and_channel(self):
        self.exchange({"b1": frame(), "b2": {**frame(), "channel": "vision"}})
        self.exchange({"b1": frame(3)}, session="other")
        self.assertEqual([(f["session"], f["id"], f["tick"]) for f in self.observe()],
                         [("other", "b1", 3), ("world", "b1", 0)])
        self.assertEqual([f["id"] for f in self.observe("vision")], ["b2"])
        self.assertEqual([f["session"] for f in self.observe(session="world")], ["world"])

    def test_exact_retries_and_stale_replies(self):
        self.exchange({"b1": frame(0.0, 1.0)})
        self.assertEqual(self.submit({"joint.arm": .5}), {"duplicate": False, "queued": True})
        self.assertEqual(self.submit({"joint.arm": .5}), {"duplicate": True, "queued": True})
        with self.assertRaisesRegex(MailboxError, "frame_already_answered"):
            self.submit({})
        self.assertEqual(self.observe(), [])
        reply = self.exchange({"b1": frame()})["replies"]["b1"]
        self.assertEqual(reply["value"], {"joint.arm": .5})
        self.assertEqual(self.exchange({"b1": frame()})["replies"]["b1"], reply)
        self.exchange({"b1": frame(1)})
        with self.assertRaisesRegex(MailboxError, "stale_frame"):
            self.submit({})
        self.assertEqual(self.observe()[0]["tick"], 1)

    def test_generation_and_unpublish_clear_replies(self):
        self.exchange({"b1": frame()})
        self.submit({})
        self.assertEqual(self.exchange({"b1": frame(generation=2)})["replies"], {})
        with self.assertRaisesRegex(MailboxError, "stale_frame"):
            self.submit({})
        self.assertEqual(self.observe()[0]["generation"], 2)
        self.exchange(None)
        self.assertEqual(self.observe(), [])

    def test_expired_sessions_stop_advertising(self):
        self.exchange({"b1": frame()})
        self.now = 21
        self.assertEqual(self.observe(), [])
        with self.assertRaisesRegex(MailboxError, "stale_frame"):
            self.submit({})

    def test_frozen_observation(self):
        old_frame = frame()
        self.exchange({"b1": old_frame})
        changed = copy.deepcopy(old_frame)
        changed["observation"]["sensors"]["blocked"] = 1
        with self.assertRaisesRegex(MailboxError, "frame_version_reused"):
            self.exchange({"b1": changed})
        self.assertEqual(self.observe()[0]["observation"]["sensors"]["blocked"], 0)

    def test_invalid_action_and_proposal_leave_frame_available(self):
        self.exchange({"b1": frame()})
        for value in ({"other": 1}, {"joint.arm": True}, {"joint.arm": 1.01}):
            with self.assertRaisesRegex(MailboxError, "invalid_actuator_signal"):
                self.submit(value)
        with self.assertRaisesRegex(MailboxError, "proposal_too_large"):
            self.submit({"program": {"too_long": "x" * 17000}}, kind="proposal")
        self.assertEqual(len(self.observe()), 1)
        proposal = {"mobile": False}
        self.submit(proposal, kind="proposal")
        self.assertEqual(self.exchange({"b1": frame()})["replies"]["b1"]["value"], proposal)

    def test_invalid_frame_never_replaces_previous_batch(self):
        self.exchange({"b1": frame()})
        bad = frame(1)
        bad["observation"]["parts"]["core"]["yaw"] = "up"
        with self.assertRaisesRegex(MailboxError, "invalid_parts"):
            self.exchange({"b1": bad})
        self.assertEqual(self.observe()[0]["tick"], 0)


class EmbodimentHTTPTests(unittest.TestCase):
    def setUp(self):
        self.server = make_server(GAME, make_registry(), 0, embodiment_token=APP,
                                  embodiment_channels={"nsr": NSR, "vision": VISION})
        self.worker = Thread(target=self.server.serve_forever, daemon=True)
        self.worker.start()
        self.game = EmbodimentClient(GAME, self.server.server_port)
        self.app = EmbodimentClient(APP, self.server.server_port)
        self.addCleanup(self.server.server_close)
        self.addCleanup(self.worker.join, 3)
        self.addCleanup(self.server.shutdown)

    def test_separate_credentials_and_client_roundtrip(self):
        with self.assertRaises(ClientError) as error:
            self.game.observe("nsr")
        self.assertEqual(error.exception.status, 401)
        envelope = {"session": "world", "frames": {"b1": frame()}}
        with self.assertRaises(ClientError) as error:
            self.app._post("exchange", envelope)
        self.assertEqual(error.exception.status, 401)
        self.game._post("exchange", envelope)
        observed, = self.app.observe("nsr")
        self.assertTrue(self.app.act(observed, {"joint.arm": -0.7})["queued"])
        result = self.game._post("exchange", envelope)
        self.assertEqual(result["replies"]["b1"]["value"], {"joint.arm": -0.7})

    def test_scoped_token_controls_only_its_channel(self):
        reasoner = EmbodimentClient(NSR, self.server.server_port)
        vision = EmbodimentClient(VISION, self.server.server_port)
        self.game._post("exchange", {
            "session": "world", "frames": {"b1": frame(), "b2": {**frame(), "channel": "vision"}},
        })
        frames = reasoner.observe("nsr")
        self.assertEqual([obs["id"] for obs in frames], ["b1"])
        with self.assertRaises(ClientError) as error:
            reasoner.observe("vision")
        self.assertEqual(error.exception.status, 403)
        with self.assertRaises(ClientError) as error:
            reasoner.act({**frames[0], "id": "b2"}, {})
        self.assertEqual(error.exception.status, 409)
        self.assertTrue(reasoner.act(frames[0], {})["queued"])
        self.assertEqual([obs["id"] for obs in vision.observe("vision")], ["b2"])

    def test_world_and_application_credentials_must_differ(self):
        with self.assertRaisesRegex(ValueError, "distinct"):
            make_server(GAME, make_registry(), 0, embodiment_token=GAME)
        with self.assertRaisesRegex(ValueError, "distinct"):
            make_server(GAME, make_registry(), 0, embodiment_channels={"nsr": NSR, "vision": NSR})
