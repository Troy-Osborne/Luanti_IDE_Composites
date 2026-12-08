"""Host-owned capability registry. Only trusted local code registers handlers."""
import math
from itertools import islice
from pathlib import Path


class Registry:
    def __init__(self):
        self._entries = {}

    def register(self, name, description, input_example, handler, *, mode="effect", panel=None):
        if mode not in ("read", "effect"):
            raise ValueError("invalid capability mode")
        if name in self._entries:
            raise ValueError("duplicate capability")
        self._entries[name] = (
            {"name": name, "description": description, "input": input_example, "mode": mode, "panel": panel},
            handler,
        )

    def catalog(self):
        return [entry[0] for entry in self._entries.values()]

    def invoke(self, name, args):
        if not isinstance(name, str) or name not in self._entries:
            raise ValueError("unknown capability")
        if not isinstance(args, dict):
            raise ValueError("args must be an object")
        return self._entries[name][1](args)


def add(args):
    a, b = args.get("a"), args.get("b")
    if any(type(x) not in (int, float) or abs(x) > 1e100 for x in (a, b)):
        raise ValueError("a and b must be bounded numbers")
    result = a + b
    if not math.isfinite(result):
        raise ValueError("result must be finite")
    return result


def workspace_path(root, args):
    path = args.get("path", ".")
    if not isinstance(path, str) or Path(path).is_absolute() or Path(path).drive:
        raise ValueError("expected relative path")
    resolved = (root / path).resolve()
    if not resolved.is_relative_to(root):
        raise ValueError("path outside workspace")
    return resolved


def make_registry(workspace=None):
    registry = Registry()
    registry.register("core.echo", "Return an input JSON object", {"message": "hello"}, lambda args: args, mode="read", panel={"version": 1, "title": "Echo", "fields": [{"key": "message", "kind": "text", "label": "Message", "default": "hello"}]})
    registry.register("math.add", "Add two bounded numbers", {"a": 2, "b": 3}, add, mode="read", panel={"version": 1, "title": "Add numbers", "fields": [{"key": k, "kind": "number", "label": k.upper(), "default": v, "min": -1e100, "max": 1e100} for k, v in (("a", 2), ("b", 3))]})
    if workspace is not None:
        root = Path(workspace).resolve(strict=True)
        if not root.is_dir():
            raise ValueError("workspace must be a directory")

        def list_files(args):
            directory = workspace_path(root, args)
            entries = list(islice(directory.iterdir(), 201))
            return {"entries": sorted(p.name for p in entries[:200]), "truncated": len(entries) > 200}

        def read_text(args):
            file = workspace_path(root, args)
            if not file.is_file():
                raise ValueError("expected regular file")
            with file.open("rb") as stream:
                data = stream.read(16385)
            if len(data) > 16384:
                raise ValueError("file exceeds 16 KiB preview limit")
            return {"text": data.decode("utf-8")}

        registry.register("workspace.list", "List selected workspace directory", {"path": "."}, list_files, mode="read", panel={"version": 1, "title": "List workspace", "fields": [{"key": "path", "kind": "text", "label": "Relative directory", "default": "."}]})
        registry.register("workspace.read", "Read small UTF-8 file in selected workspace", {"path": "README.md"}, read_text, mode="read", panel={"version": 1, "title": "Read workspace text", "fields": [{"key": "path", "kind": "text", "label": "Relative file", "default": "README.md"}]})
    return registry
