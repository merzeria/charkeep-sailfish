"""Builds .omasheet files the way the app's share.cpp writes them, from the
app's made-up sample party (tests/fixtures/sample-characters.json)."""
import base64
import json
import os
import struct
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))


def png(color):
    """A tiny one-colour PNG."""
    w = h = 4
    raw = b"".join(b"\x00" + bytes(color) * w for _ in range(h))

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xffffffff)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))


def shared(c, with_files=True):
    c = json.loads(json.dumps(c))
    c.pop("id", None)
    c.pop("pdf", None)
    files = {}
    if with_files:
        files["sheet"] = {"name": "x.pdf", "data": base64.b64encode(b"%PDF-1.4\n% made up\n").decode()}
        files["portrait"] = {"ext": "png", "data": base64.b64encode(png((200, 80, 40))).decode()}
        files["token"] = {"ext": "png", "data": base64.b64encode(png((40, 80, 200))).decode()}
    return {"omasheet": "character", "version": 1, "character": c, "files": files}


def write_all(target):
    with open(os.path.join(HERE, "fixtures", "sample-characters.json"), encoding="utf-8") as f:
        party = json.load(f)["characters"]
    paths = []
    for i, c in enumerate(party):
        # The first as the app shares it after a save: with extras.app.
        if i == 0:
            c = json.loads(json.dumps(c))
            app = dict(c["stats"])
            app["level"] = c.get("sheetLevel") or c["level"]
            app["ac"] = 19
            c.setdefault("extras", {})["app"] = app
        path = os.path.join(target, c["name"] + ".omasheet")
        with open(path, "w", encoding="utf-8") as f:
            json.dump(shared(c, with_files=(i != 2)), f)
        paths.append(path)
    return paths


if __name__ == "__main__":
    import sys
    print("\n".join(write_all(sys.argv[1] if len(sys.argv) > 1 else ".")))
