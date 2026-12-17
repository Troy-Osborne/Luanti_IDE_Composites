"""Optional offline truth-table audit with trusted NSR and CommonsRelay R0."""
import json
from contextlib import closing
from pathlib import Path
from tempfile import TemporaryDirectory

from bridge.nsr import NSR


def audit():
    import relay

    nsr = NSR()
    # Compose the fitted steering correction with a binary steering
    # intervention (gate 6). The third bit is the actual mapping at execution.
    gate = sum(nsr.correct.evaluate((a, b, 0, 0)) << (2*a+b)
               for a in (0, 1) for b in (0, 1))
    job = relay.job(gate, 6)
    with TemporaryDirectory() as folder:
        path = Path(folder) / "spool.sqlite"
        with closing(relay.open_db(path)) as db:
            relay.submit(db, job)
            relay.process(db, 1)
        with closing(relay.open_db(path)) as db:
            bundle = relay.export(db)
    if relay.verify_bundle(bundle) != 1:
        raise ValueError("missing relay receipt")
    rows = bundle["records"][0]["receipt"]["rows"]
    for i, applied in enumerate(rows):
        desired, inferred, actual = i >> 2, (i >> 1) & 1, i & 1
        sign = -1 if inferred else 1
        obs = dict(schema="slf.observation/1", ticket=str(i), task="seek", mind="iris",
                   body="m4", revision=2, distance=2, bearing=.5 if desired else -.5,
                   right=.15*sign, left=-.15*sign)
        proposal = nsr.propose(obs)["action"]
        if (proposal not in ("left", "right")
                or nsr.bench.applied(proposal, -1 if actual else 1) != ("left", "right")[applied]
                or (desired == applied) != (inferred == actual)):
            raise ValueError("steering mismatch on row " + str(i))
    return bundle


if __name__ == "__main__":
    print(json.dumps(audit(), indent=2))
