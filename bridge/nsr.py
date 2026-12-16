"""Opt-in, stateless NSR proposals. The caller owns all motion and construction."""
import math
import re


def require(value):
    if not value:
        raise ValueError("invalid laboratory observation")


def number(value, limit):
    return type(value) in (int, float) and abs(value) <= limit


def integer(value, limit):
    # Luanti 5.10 serializes integral Lua numbers as JSON floats.
    return number(value, limit) and value >= 0 and value == int(value)


class NSR:
    def __init__(self):
        from research import embodiment_bench as bench
        from experiments import conditional_microcircuits as circuits

        self.bench = bench

        def fit(labels):
            rows = [((a, b, 0, 0), labels[2*a+b]) for a in (0, 1) for b in (0, 1)]
            _, circuit = circuits.fit(rows, families={"primitive"})
            require(circuits.errors(circuit, rows) == 0)
            return circuit

        # Supervised examples for direction correction and two simultaneous
        # design requirements. Fitted once, frozen for all episodes.
        self.correct = fit([0, 1, 1, 0])
        self.accept = fit([0, 0, 0, 1])

    def propose(self, obs):
        require(type(obs) is dict and obs.get("schema") == "slf.observation/1")
        require(isinstance(obs.get("ticket"), str) and
                re.fullmatch(r"[0-9-]{1,96}", obs["ticket"]))
        reply = dict(schema="slf.proposal/1", ticket=obs["ticket"])
        if obs.get("task") == "compose":
            require(set(obs) == {"schema", "ticket", "task", "candidates"})
            choices = obs["candidates"]
            require(type(choices) is list and 1 <= len(choices) <= 8)
            eligible = []
            for i, c in enumerate(choices, 1):
                require(type(c) is dict and set(c) == {"parts", "moving_tool"})
                require(integer(c["parts"], 32) and c["parts"] and type(c["moving_tool"]) is bool)
                if self.accept.evaluate((int(c["moving_tool"]), int(c["parts"] <= 10), 0, 0)):
                    eligible.append((c["parts"], i))
            return dict(reply, choice=min(eligible)[1] if eligible else 0)

        require(set(obs) == {"schema", "ticket", "task", "mind", "body", "revision",
                             "distance", "bearing", "right", "left"})
        require(obs["task"] == "seek" and obs["mind"] in ("iris", "reed"))
        require(isinstance(obs["body"], str) and re.fullmatch(r"m[1-9][0-9]{0,9}", obs["body"]))
        require(integer(obs["revision"], 10**9) and number(obs["distance"], 12)
                and obs["distance"] >= 0 and number(obs["bearing"], math.pi))
        probes = []
        for turn in ("right", "left"):
            require(number(obs[turn], .2))
            probes.append(dict(proposed=turn, before={"yaw": 0}, after={"yaw": obs[turn]}))
        sign = self.bench.infer_steering(probes)
        require(sign in (-1, 1))
        action = self.bench.choose(obs, 1)
        if action in ("left", "right"):
            bit = self.correct.evaluate((int(action == "right"), int(sign == -1), 0, 0))
            action = ("left", "right")[bit]
        return dict(reply, action=action)

    def register(self, registry):
        registry.register("nsr.propose", "One inert NSR action or candidate index.",
                          {}, self.propose, mode="read")
