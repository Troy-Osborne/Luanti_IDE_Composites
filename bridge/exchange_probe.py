"""Explicit end-to-end probe of a running, locally configured Luanti mailbox."""
import argparse
import json
import os
import time
import uuid
from urllib.request import Request, urlopen


def call(token, port, mode, capability, args):
    body=json.dumps({"capability":"objects."+capability,"args":args},allow_nan=False).encode()
    req=Request(f"http://127.0.0.1:{port}/v1/{mode}",data=body,
                headers={"Authorization":"Bearer "+token,"Content-Type":"application/json"})
    with urlopen(req,timeout=5) as response:
        raw=response.read(65537)
    if len(raw)>65536:
        raise ValueError("oversized response")
    data=json.loads(raw)
    if not data.get("ok"):
        raise ValueError("bridge rejected request")
    return data["result"]


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--port",type=int,default=8765)
    p.add_argument("--destination",default="demo")
    p.add_argument("--id",default=None,help="reuse this ID to resume the identical probe")
    p.add_argument("--wait",type=int,default=30)
    p.add_argument("--ack",action="store_true",help="acknowledge only a verified result")
    a=p.parse_args()
    token=os.environ.get("LUANTI_IDE_TOKEN","")
    if not token or not 1<=a.port<=65535 or not 1<=a.wait<=300:
        p.error("set LUANTI_IDE_TOKEN; use a valid port and 1-300 second wait")
    i=a.id or ("probe-"+uuid.uuid4().hex)
    print("Probe ID:",i,flush=True)
    call(token,a.port,"invoke","submit",dict(id=i,route="increment",kind="integer",value=41,destination=a.destination))
    deadline=time.monotonic()+a.wait
    while time.monotonic()<deadline:
        r=call(token,a.port,"read","inspect",dict(id=i,destination=a.destination))
        if r.get("state") in ("ready","acked"):
            print(json.dumps(r,ensure_ascii=True),flush=True)
            if r.get("status")!="ok" or r.get("value")!=42:
                raise SystemExit("FAIL: unexpected result; not acknowledged")
            if a.ack:
                call(token,a.port,"invoke","ack",dict(id=i,destination=a.destination))
            print("PASS: object 41 -> 42 through configured world")
            return
        time.sleep(1)
    raise SystemExit("PENDING: start /routes mailbox polling; resume with the printed --id")


if __name__=="__main__":
    main()
