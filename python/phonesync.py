"""Syncing Character Keeper with Character Keeper on a computer, over the home network.

Character Keeper on the computer listens while its "Sync with phone" window is open
(src/syncserver.cpp there) and answers requests carrying the code it shows.
This side does the merging, three ways: what each character was at the last
sync (the base, kept on the phone), what the phone has, what the computer
has. A change made on one side only is taken. Where both changed the same
thing, what happens at the table is the phone's (hit points, extras.table:
slots, resources, conditions; coins, gear and attunement; prepared spells)
and the rest is the computer's (the build, class, level, stats). At the
first sync there's no base, so every difference counts as made on both.

Written for Python 3.8 and later, standard library only.
"""
import json
import os
import re
import urllib.error
import urllib.parse
import urllib.request

PORT = 52790
TIMEOUT = 15

# Paths into a character that are the phone's when both sides changed them.
PHONE_OWNS = [("hp",), ("extras", "table"), ("equipment", "coins"), ("equipment", "items"),
              ("equipment", "magic"), ("equipment", "countAmmo"), ("extras", "spellbook", "prepared")]


class _Sentinel(object):
    def __init__(self, name):
        self.name = name

    def __repr__(self):
        return self.name


# Not there: in the base, or on one side.
ABSENT = _Sentinel("ABSENT")
# No base at all: the first sync.
NOBASE = _Sentinel("NOBASE")


def phone_owns(path):
    return any(tuple(path[:len(p)]) == p for p in PHONE_OWNS)


def merge(base, mine, theirs, path=()):
    """Three-way merge of one value. `mine` is the phone's, `theirs` the
    computer's; ABSENT where a side doesn't have it."""
    if mine == theirs:
        return mine
    if base is not NOBASE:
        if mine == base:
            return theirs
        if theirs == base:
            return mine
    if isinstance(mine, dict) and isinstance(theirs, dict):
        out = {}
        keys = list(theirs.keys()) + [k for k in mine.keys() if k not in theirs]
        for key in keys:
            if base is NOBASE:
                b = NOBASE
            elif isinstance(base, dict):
                b = base.get(key, ABSENT)
            else:
                b = ABSENT
            value = merge(b, mine.get(key, ABSENT), theirs.get(key, ABSENT), path + (key,))
            if value is not ABSENT:
                out[key] = value
        return out
    return mine if phone_owns(path) else theirs


def merge_lists(base, mine, theirs):
    """The merged characters, the computer's order first. `base` maps id to
    the character at the last sync, or is None before the first."""
    mine_by = dict((c["id"], c) for c in mine if isinstance(c, dict) and c.get("id"))
    theirs_by = dict((c["id"], c) for c in theirs if isinstance(c, dict) and c.get("id"))
    order = [c["id"] for c in theirs if isinstance(c, dict) and c.get("id")]
    order += [i for i in (c["id"] for c in mine if isinstance(c, dict) and c.get("id")) if i not in theirs_by]
    out = []
    for ident in order:
        b = NOBASE if base is None else base.get(ident, ABSENT)
        m = mine_by.get(ident, ABSENT)
        t = theirs_by.get(ident, ABSENT)
        if m is ABSENT or t is ABSENT:
            # Gone on one side: gone, unless the other changed it since
            # (or it's new there).
            have = t if m is ABSENT else m
            if b is NOBASE or b is ABSENT or have != b:
                out.append(have)
            continue
        out.append(merge(b, m, t))
    return out


def files_of(characters):
    """The files the characters name in the folder: sheets and pictures."""
    out = []
    for c in characters:
        pdf = str(c.get("pdf") or "")
        if pdf and "/" not in pdf and pdf.lower().endswith(".pdf"):
            out.append(pdf)
        picture = (c.get("build") or {}).get("picture") or {}
        if isinstance(picture, dict):
            for kind in ("portrait", "full", "token"):
                p = str(picture.get(kind) or "")
                if re.match(r"^pictures/[a-z0-9-]{1,40}-(portrait|full|token)-\d{1,16}\.(jpg|png|webp)$", p):
                    out.append(p)
    return sorted(set(out))


class SyncError(Exception):
    def __init__(self, code, message=""):
        Exception.__init__(self, code)
        self.code = code
        self.message = message


class Computer(object):
    """Character Keeper on the computer, at host[:port], with its code."""

    def __init__(self, host, code):
        host = host.strip()
        if not re.match(r"^[A-Za-z0-9.\-]{1,253}(:\d{1,5})?$", host):
            raise SyncError("address")
        self.base = "http://%s" % (host if ":" in host else "%s:%d" % (host, PORT))
        self.code = re.sub(r"\D", "", code)

    def request(self, method, route, body=None, query=None):
        url = self.base + route + ("?" + urllib.parse.urlencode(query) if query else "")
        req = urllib.request.Request(url, data=body, method=method, headers={"X-Omasheet-Code": self.code})
        try:
            with urllib.request.urlopen(req, timeout=TIMEOUT) as reply:
                return reply.status, reply.read()
        except urllib.error.HTTPError as error:
            with error:
                return error.code, error.read()
        except (urllib.error.URLError, OSError) as error:
            raise SyncError("unreachable", str(error)[:200])


def read_json(path, fallback):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return fallback


def sync(folder, state_path, host, code, write_whole):
    """Syncs the list in `folder` with the computer. `state_path` keeps the
    base and the last address; `write_whole(path, bytes)` writes a file
    safely. {ok, added, changed, removed, sent, fetched} or raises SyncError."""
    computer = Computer(host, code)
    store_path = os.path.join(folder, "characters.json")
    state = read_json(state_path, {})
    for attempt in range(2):
        status, body = computer.request("GET", "/omasheet/store")
        if status == 403:
            raise SyncError("code")
        if status != 200:
            raise SyncError("computer", "GET store: %d" % status)
        reply = json.loads(body.decode("utf-8"))
        theirs_store = json.loads(reply.get("store") or "{}") if reply.get("store") else {}
        theirs = theirs_store.get("characters") if isinstance(theirs_store.get("characters"), list) else []
        mine_store = read_json(store_path, {})
        mine = mine_store.get("characters") if isinstance(mine_store.get("characters"), list) else []
        base = state.get("base") if isinstance(state.get("base"), dict) else None
        merged = merge_lists(base, mine, theirs)

        # What the computer lacks goes first, so the list never names a
        # file that isn't there.
        have = set(reply.get("have") or [])
        sent = 0
        for rel in files_of(merged):
            local = os.path.join(folder, rel)
            if rel not in have and os.path.isfile(local):
                with open(local, "rb") as f:
                    s, _ = computer.request("PUT", "/omasheet/file", f.read(), {"path": rel})
                if s == 200:
                    sent += 1
                elif s != 409:
                    raise SyncError("computer", "PUT file: %d" % s)

        out_store = dict(theirs_store) if isinstance(theirs_store, dict) else {}
        out_store["version"] = out_store.get("version", 1)
        out_store["characters"] = merged
        text = (json.dumps(out_store, indent=2, ensure_ascii=False) + "\n").encode("utf-8")
        status, _ = computer.request("PUT", "/omasheet/store", text, {"base": reply.get("hash", "")})
        if status == 409 and attempt == 0:
            continue  # changed on the computer meanwhile: once more from the top
        if status != 200:
            raise SyncError("computer", "PUT store: %d" % status)
        break

    write_whole(store_path, text)
    state = {"host": host.strip(), "base": dict((c["id"], c) for c in merged)}
    write_whole(state_path, json.dumps(state, ensure_ascii=False).encode("utf-8"))

    fetched = 0
    for rel in files_of(merged):
        local = os.path.join(folder, rel)
        if rel in have and not os.path.exists(local):
            s, data = computer.request("GET", "/omasheet/file", None, {"path": rel})
            if s == 200:
                write_whole(local, data)
                fetched += 1
    computer.request("POST", "/omasheet/done")

    before = dict((c.get("id"), c) for c in mine if isinstance(c, dict))
    after = dict((c.get("id"), c) for c in merged)
    there = dict((c.get("id"), c) for c in theirs if isinstance(c, dict))
    return {"ok": True,
            "added": sorted(after[i].get("name", i) for i in after if i not in before),
            "changed": sorted(after[i].get("name", i) for i in after if i in before and after[i] != before[i]),
            "removed": sorted(before[i].get("name", i) for i in before if i not in after),
            # What the computer got from here.
            "updated": sorted(after[i].get("name", i) for i in after if there.get(i) != after[i]),
            "sent": sent, "fetched": fetched}
