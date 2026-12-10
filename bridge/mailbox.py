"""Durable, bounded local object exchange. All clients are trusted token holders.
No arbitrary URLs, shell commands, or deserialization of executable objects.
"""
import json
import math
import re
import sqlite3

NAME = re.compile(r"[A-Za-z0-9_-]{1,48}\Z")
IDENT = re.compile(r"[A-Za-z0-9_-]{1,80}\Z")
ROUTES = {"echo": "text", "uppercase": "text", "increment": "integer", "double": "integer"}


def name(value, pattern=NAME):
    if not isinstance(value, str) or not pattern.fullmatch(value):
        raise ValueError("invalid identifier")
    return value


def scalar(kind, value):
    if kind == "text":
        if not isinstance(value, str) or len(value.encode("utf-8")) > 1024 or "\x00" in value:
            raise ValueError("invalid text")
    elif kind == "integer":
        if type(value) is not int or abs(value) > 1000000000:
            raise ValueError("invalid integer")
    else:
        raise ValueError("unsupported type")
    return value


class Mailbox:
    def __init__(self, path, destinations):
        self.destinations = frozenset(name(v) for v in destinations)
        if not self.destinations or len(self.destinations) > 16:
            raise ValueError("configure 1 to 16 destinations")
        self.db = sqlite3.connect(path)
        self.db.execute("PRAGMA busy_timeout=2000")
        self.db.execute("PRAGMA journal_mode=WAL")
        self.db.execute("""CREATE TABLE IF NOT EXISTS objects(
            id TEXT PRIMARY KEY, route TEXT NOT NULL, destination TEXT NOT NULL,
            kind TEXT NOT NULL, value TEXT NOT NULL, state TEXT NOT NULL,
            result TEXT, status TEXT)""")
        self.db.commit()

    def submit(self, a):
        i = name(a.get("id"), IDENT)
        r = name(a.get("route"))
        d = name(a.get("destination"))
        k = a.get("kind")
        if r not in ROUTES or ROUTES[r] != k or d not in self.destinations:
            raise ValueError("route/type/destination not granted")
        v = json.dumps(scalar(k, a.get("value")), ensure_ascii=True)
        with self.db:
            old = self.db.execute("SELECT route,destination,kind,value,state FROM objects WHERE id=?", (i,)).fetchone()
            if old:
                if old[:4] != (r,d,k,v):
                    raise ValueError("id conflict")
                return {"id":i,"state":old[4],"duplicate":True}
            if self.db.execute("SELECT count(*) FROM objects").fetchone()[0] >= 4096:
                raise ValueError("history full; operator archive required")
            if self.db.execute("SELECT count(*) FROM objects WHERE state!='acked'").fetchone()[0] >= 128:
                raise ValueError("mailbox full")
            self.db.execute("INSERT INTO objects VALUES(?,?,?,?,?,'queued',NULL,NULL)", (i,r,d,k,v))
        return {"id":i,"state":"queued","duplicate":False}

    def next(self, a):
        # Read-only peek; pure world transformations can safely be replayed.
        row = self.db.execute("SELECT id,route,destination,kind,value FROM objects WHERE state='queued' ORDER BY rowid LIMIT 1").fetchone()
        if not row:
            return {"available":False}
        i,r,d,k,v=row
        return {"available":True,"object":{"id":i,"route":r,"destination":d,"kind":k,"value":json.loads(v)}}

    def complete(self, a):
        i=name(a.get("id"),IDENT)
        status=a.get("status")
        if status not in ("ok","rejected"):
            raise ValueError("invalid completion status")
        with self.db:
            row=self.db.execute("SELECT kind,state,result,status FROM objects WHERE id=?",(i,)).fetchone()
            if not row:
                raise ValueError("unknown object")
            k,state,old,old_status=row
            value=scalar(k,a.get("value")) if status=="ok" else scalar("text",a.get("value"))
            result=json.dumps(value,ensure_ascii=True)
            if state in ("ready","acked"):
                if (result,status)!=(old,old_status):
                    raise ValueError("completion conflict")
                return {"id":i,"state":state,"duplicate":True}
            self.db.execute("UPDATE objects SET state='ready',result=?,status=? WHERE id=?",(result,status,i))
        return {"id":i,"state":"ready","duplicate":False}

    def collect(self,a):
        d=name(a.get("destination"))
        if d not in self.destinations:
            raise ValueError("destination not granted")
        row=self.db.execute("SELECT id,route,kind,result,status FROM objects WHERE destination=? AND state='ready' ORDER BY rowid LIMIT 1",(d,)).fetchone()
        if not row:
            return {"available":False}
        i,r,k,v,s=row
        return {"available":True,"object":{"id":i,"route":r,"destination":d,"kind":k,"status":s,"value":json.loads(v)}}

    def ack(self,a):
        d=name(a.get("destination"))
        i=name(a.get("id"),IDENT)
        if d not in self.destinations:
            raise ValueError("destination not granted")
        with self.db:
            row=self.db.execute("SELECT destination,state FROM objects WHERE id=?",(i,)).fetchone()
            if not row or row[0]!=d or row[1] not in ("ready","acked"):
                raise ValueError("not deliverable")
            self.db.execute("UPDATE objects SET state='acked' WHERE id=?",(i,))
        return {"id":i,"state":"acked"}

    def inspect(self,a):
        d=name(a.get("destination"))
        i=name(a.get("id"),IDENT)
        if d not in self.destinations:
            raise ValueError("destination not granted")
        row=self.db.execute("SELECT route,kind,state,result,status FROM objects WHERE id=? AND destination=?",(i,d)).fetchone()
        if not row:
            return {"available":False}
        r,k,state,v,s=row
        result={"available":True,"id":i,"destination":d,"route":r,"kind":k,"state":state}
        if state in ("ready","acked"):
            result.update(status=s,value=json.loads(v))
        return result

    def register(self,registry):
        for suffix,fn,mode in (
            ("submit",self.submit,"effect"),("next",self.next,"read"),
            ("complete",self.complete,"effect"),("collect",self.collect,"read"),
            ("inspect",self.inspect,"read"),("ack",self.ack,"effect")):
            registry.register("objects."+suffix,"Object exchange: "+suffix,{},fn,mode=mode)
