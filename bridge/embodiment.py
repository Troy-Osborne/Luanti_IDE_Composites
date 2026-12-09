"""Bounded, in-memory mailbox between one or more Luanti sessions and local adapters."""

from __future__ import annotations

import json
import re
import time
from dataclasses import dataclass

FRAME_LIMIT = 12
PROPOSAL_LIMIT = 16384
SESSION_LIMIT = 8
FRAME_TTL = 20
IDENTIFIER = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_.-]*")
BODY_ID = re.compile(r"b[1-9][0-9]{0,9}")


class MailboxError(ValueError):
    def __init__(self, message, status=400):
        super().__init__(message)
        self.status = status


def identifier(value, maximum=64):
    return isinstance(value, str) and len(value) <= maximum and IDENTIFIER.fullmatch(value) is not None


def revision(value):
    return number(value, 0, 1_000_000_000) and value == int(value)


def number(value, lo, hi):
    return type(value) in (int, float) and lo <= value <= hi


def ports(value):
    # An empty Lua table is serialized as null.
    if value is None:
        return {}
    if not isinstance(value, dict) or len(value) > 40 or not all(
        identifier(key, 72) and isinstance(label, str) and 0 < len(label) <= 100
        for key, label in value.items()
    ):
        raise MailboxError("invalid_ports")
    return value


def frame_data(frame):
    if not isinstance(frame, dict) or not revision(frame.get("generation")) or not revision(frame.get("tick")):
        raise MailboxError("invalid_frame_version")
    if not identifier(frame.get("channel"), 40) or not all(identifier(frame.get(k)) for k in ("project", "source")):
        raise MailboxError("invalid_frame_scope")
    name = frame.get("name")
    if not isinstance(name, str) or not name or len(name.encode("utf-8")) > 64:
        raise MailboxError("invalid_body_name")
    sensors, actuators = ports(frame.get("sensors")), ports(frame.get("actuators"))
    observation = frame.get("observation")
    if not isinstance(observation, dict):
        raise MailboxError("invalid_observation")
    signals, position = observation.get("sensors"), observation.get("position")
    if not isinstance(signals, dict) or signals.keys() != sensors.keys() or not all(
        number(n, -1, 1) for n in signals.values()
    ):
        raise MailboxError("invalid_sensor_values")
    if not isinstance(position, dict) or position.keys() != {"x", "y", "z"} or not all(
        number(n, -30500, 30500) for n in position.values()
    ):
        raise MailboxError("invalid_position")
    parts = observation.get("parts")
    if not isinstance(parts, dict) or not 1 <= len(parts) <= 32:
        raise MailboxError("invalid_parts")
    for key, pose in parts.items():
        if (not identifier(key) or not isinstance(pose, dict) or pose.keys() != {"x", "y", "z", "yaw"}
            or not all(number(pose[axis], -30927, 30927) for axis in ("x", "y", "z"))
            or not number(pose["yaw"], -50, 50)):
            raise MailboxError("invalid_parts")
    return {
        "name": name, "channel": frame["channel"], "project": frame["project"], "source": frame["source"],
        "generation": int(frame["generation"]), "tick": int(frame["tick"]), "sensors": sensors, "actuators": actuators,
        "observation": {"sensors": signals, "position": position, "parts": parts},
    }


@dataclass
class Slot:
    frame: dict
    reply: dict | None = None

    @property
    def version(self):
        return self.frame["generation"], self.frame["tick"]


@dataclass
class Session:
    expires: float
    slots: dict


class Mailbox:
    """A request runs to completion on the existing sequential HTTP server."""

    def __init__(self, *, clock=time.monotonic):
        self.clock = clock
        self.sessions = {}

    def expire(self):
        now = self.clock()
        for key in list(self.sessions):
            if self.sessions[key].expires <= now:
                del self.sessions[key]
        return now

    def exchange(self, body):
        session, frames = body.get("session"), body.get("frames")
        if not identifier(session) or (frames is not None and not isinstance(frames, dict)):
            raise MailboxError("invalid_session_or_frames")
        frames = {} if frames is None else frames
        if len(frames) > FRAME_LIMIT:
            raise MailboxError("frame_limit")
        proposed = {}
        for key, frame in frames.items():
            if not BODY_ID.fullmatch(key):
                raise MailboxError("invalid_body_id")
            proposed[key] = Slot(frame_data(frame))
        now = self.expire()
        if not proposed:
            self.sessions.pop(session, None)
            return {"replies": {}}
        current = self.sessions.get(session)
        if current is None and len(self.sessions) >= SESSION_LIMIT:
            raise MailboxError("session_limit", 429)
        if current is not None:
            for key, slot in proposed.items():
                old = current.slots.get(key)
                if old and slot.version < old.version:
                    raise MailboxError("stale_world_frame", 409)
                if old and slot.version == old.version:
                    if old.frame != slot.frame:
                        raise MailboxError("frame_version_reused", 409)
                    proposed[key] = old
        self.sessions[session] = Session(now + FRAME_TTL, proposed)
        return {"replies": {key: slot.reply for key, slot in proposed.items() if slot.reply is not None}}

    def observe(self, body, *, channel_scope=None):
        channel, selected_session = body.get("channel"), body.get("session")
        if not identifier(channel, 40) or (selected_session is not None and not identifier(selected_session)):
            raise MailboxError("invalid_channel_or_session")
        if channel_scope is not None and channel != channel_scope:
            raise MailboxError("channel_denied", 403)
        self.expire()
        frames = []
        for session_id, session in sorted(self.sessions.items()):
            if selected_session is not None and session_id != selected_session:
                continue
            for key, slot in sorted(session.slots.items()):
                if slot.frame["channel"] == channel and slot.reply is None:
                    frames.append({**slot.frame, "session": session_id, "id": key})
        return {"frames": frames}

    def submit(self, body, *, channel_scope=None):
        session_id, key = body.get("session"), body.get("id")
        version = body.get("generation"), body.get("tick")
        if not identifier(session_id) or not isinstance(key, str) or not BODY_ID.fullmatch(key) or not all(
            revision(n) for n in version
        ):
            raise MailboxError("invalid_frame_reference")
        version = tuple(map(int, version))
        self.expire()
        session = self.sessions.get(session_id)
        slot = session.slots.get(key) if session else None
        if not slot or slot.version != version or (channel_scope is not None and slot.frame["channel"] != channel_scope):
            raise MailboxError("stale_frame", 409)
        kind, value = body.get("kind"), body.get("value")
        if kind == "actions":
            if not isinstance(value, dict) or not value.keys() <= slot.frame["actuators"].keys() or not all(
                number(n, -1, 1) for n in value.values()
            ):
                raise MailboxError("invalid_actuator_signal")
        elif kind == "proposal":
            if not isinstance(value, dict) or not value or not value.keys() <= {"blueprint", "mobile", "program"}:
                raise MailboxError("invalid_proposal")
            if ("blueprint" in value and not isinstance(value["blueprint"], dict)) or (
                "program" in value and not isinstance(value["program"], dict)
            ) or ("mobile" in value and type(value["mobile"]) is not bool):
                raise MailboxError("invalid_proposal")
            if len(json.dumps(value, allow_nan=False, separators=(",", ":")).encode("utf-8")) > PROPOSAL_LIMIT:
                raise MailboxError("proposal_too_large", 413)
        else:
            raise MailboxError("invalid_reply_kind")
        reply = {"generation": version[0], "tick": version[1], "kind": kind, "value": value}
        if slot.reply is not None and slot.reply != reply:
            raise MailboxError("frame_already_answered", 409)
        duplicate = slot.reply is not None
        slot.reply = reply
        return {"queued": True, "duplicate": duplicate}
