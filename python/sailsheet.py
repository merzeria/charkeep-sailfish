"""SailSheet's file work, called from QML through PyOtherSide.

Characters live where the Omasheet app keeps them on a computer:
~/Documents/Omasheet/characters.json, with pictures/ and sheets beside it, so
the same folder works on both. The QML side owns what a character is (the
plugin's Characters.js); this file only reads, writes and imports.

Written for the Python 3 that Sailfish OS ships (3.8 or later).
"""
import base64
import binascii
import datetime
import json
import os
import re
import shutil
import tempfile
import time

STORE = "characters.json"
BACKUPS = "backups"
KEEP_BACKUPS = 10

# The same limits as the app's share.cpp.
MAX_FILE = 80 * 1024 * 1024
MAX_SHEET = 25 * 1024 * 1024
MAX_PICTURE = 12 * 1024 * 1024
MAX_CHARACTER = 512 * 1024
MAX_CHARACTERS = 50
FIELDS = ["className", "xp", "milestone", "level", "sheetLevel", "rules", "hp", "stats",
          "subclass", "feats", "spells", "build", "equipment", "extras"]
KINDS = ["portrait", "full", "token"]

_home = os.path.expanduser("~")


def set_home(path):
    """For tests: work in another home folder."""
    global _home
    _home = path


def folder():
    return os.path.join(_home, "Documents", "Omasheet")


def store_path():
    return os.path.join(folder(), STORE)


# ---------------------------------------------------------------- the store

def read_store():
    """The list's text, "" when there is none yet."""
    try:
        with open(store_path(), encoding="utf-8") as f:
            return f.read()
    except FileNotFoundError:
        return ""


def write_whole(path, data):
    """Writes bytes so the file is either the old one or the new one."""
    directory = os.path.dirname(path)
    os.makedirs(directory, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=".sailsheet-", dir=directory)
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise
    return True


def write_store(text):
    """Saves the list. A list that isn't JSON with characters is refused."""
    try:
        data = json.loads(text)
    except ValueError:
        return False
    if not isinstance(data, dict) or not isinstance(data.get("characters"), list):
        return False
    write_whole(store_path(), text.encode("utf-8"))
    return True


def back_up():
    """Copies the list into backups/<time>.json, keeping the latest few."""
    if not os.path.isfile(store_path()):
        return ""
    directory = os.path.join(folder(), BACKUPS)
    os.makedirs(directory, exist_ok=True)
    name = datetime.datetime.now().strftime("%Y-%m-%d %H.%M.%S") + ".json"
    target = os.path.join(directory, name)
    shutil.copyfile(store_path(), target)
    kept = sorted(f for f in os.listdir(directory) if f.endswith(".json"))
    for old in kept[:-KEEP_BACKUPS]:
        os.unlink(os.path.join(directory, old))
    return target


# ---------------------------------------------------------------- shared files

def places():
    """Where shared characters are looked for."""
    return [os.path.join(_home, "Downloads"), os.path.join(_home, "Documents"), folder(),
            os.path.join(_home, "android_storage", "Download")]


def find_shared():
    """Every .omasheet file in places(), newest first:
    [{path, file, folder, size, modified}]."""
    found = []
    seen = set()
    for place in places():
        try:
            names = os.listdir(place)
        except OSError:
            continue
        for name in names:
            if not name.lower().endswith(".omasheet"):
                continue
            path = os.path.join(place, name)
            real = os.path.realpath(path)
            if real in seen or not os.path.isfile(path):
                continue
            seen.add(real)
            st = os.stat(path)
            found.append({"path": path, "file": name,
                          "folder": place.replace(_home, "~", 1),
                          "size": st.st_size, "modified": int(st.st_mtime)})
    found.sort(key=lambda f: -f["modified"])
    return found


CONTROL = re.compile(r"[\x00-\x1f\x7f]+")


def clean_name(text, limit):
    text = CONTROL.sub(" ", str(text or ""))
    return " ".join(text.split())[:limit]


def clean_text(value, limit):
    """Characters.js cleanText: one plain line, never starting with a dash."""
    text = re.sub(r"[\u0000-\u001f\u007f-\u009f\u2028\u2029]", " ", str(value if value is not None else ""))
    text = re.sub(r"\s+", " ", text).strip()
    text = re.sub(r"^-+\s*", "", text)
    return text[:limit].strip()


def make_id(name, taken):
    """Characters.js makeId."""
    base = re.sub(r"[^a-z0-9]+", "-", clean_text(name, 40).lower()).strip("-") or "character"
    base = base[:32]
    ident, n = base, 2
    while ident in taken:
        ident = "%s-%d" % (base, n)
        n += 1
    return ident


def file_base(name, fallback):
    base = " ".join(re.sub(r"[^\w \-]+", "", name).split())[:40]
    return base or fallback


def free_path(directory, base, suffix):
    path = os.path.join(directory, base + suffix)
    n = 2
    while os.path.exists(path):
        path = os.path.join(directory, "%s %d%s" % (base, n, suffix))
        n += 1
    return path


def picture_is(data, ext):
    if ext == "png":
        return data.startswith(b"\x89PNG\r\n\x1a\n")
    if ext == "jpg":
        return data.startswith(b"\xff\xd8\xff")
    if ext == "webp":
        return len(data) > 12 and data.startswith(b"RIFF") and data[8:12] == b"WEBP"
    return False


def decode(entry):
    if not isinstance(entry, dict) or not isinstance(entry.get("data"), str):
        return b""
    try:
        return base64.b64decode(entry["data"], validate=True)
    except (binascii.Error, ValueError):
        return b""


def import_shared(path):
    """Adds the character in a shared .omasheet file, as the app does: a new
    id, its sheet and pictures placed beside the list, nothing overwritten.
    {ok, id, name} or {ok: false, error}."""
    try:
        if not os.path.isfile(path) or os.path.getsize(path) > MAX_FILE:
            return {"ok": False, "error": "unreadable"}
        with open(path, "rb") as f:
            doc = json.loads(f.read().decode("utf-8"))
    except (OSError, ValueError):
        return {"ok": False, "error": "unreadable"}
    if not isinstance(doc, dict):
        return {"ok": False, "error": "not-shared"}
    given = doc.get("character")
    given = given if isinstance(given, dict) else {}
    name = clean_name(given.get("name"), 40)
    if doc.get("omasheet") != "character" or doc.get("version") != 1 or not name:
        return {"ok": False, "error": "not-shared"}

    c = {"name": name, "pdf": ""}
    for field in FIELDS:
        if field in given:
            c[field] = given[field]
    c["className"] = clean_name(c.get("className"), 40)
    c["rules"] = "2024" if c.get("rules") == "2024" else "2014"
    build = c.get("build") if isinstance(c.get("build"), dict) else {}
    picture = build.get("picture") if isinstance(build.get("picture"), dict) else {}
    picture = {k: v for k, v in picture.items() if k not in KINDS}
    if picture:
        build["picture"] = picture
    else:
        build.pop("picture", None)
    c["build"] = build
    if len(json.dumps(c, separators=(",", ":"))) > MAX_CHARACTER:
        return {"ok": False, "error": "not-shared"}

    text = read_store()
    try:
        store = json.loads(text) if text else {"characters": []}
    except ValueError:
        return {"ok": False, "error": "store"}
    if not isinstance(store, dict) or not isinstance(store.get("characters"), list):
        return {"ok": False, "error": "store"}
    characters = store["characters"]
    if len(characters) >= MAX_CHARACTERS:
        return {"ok": False, "error": "full"}
    taken = set(str(x.get("id")) for x in characters if isinstance(x, dict))
    c["id"] = make_id(name, taken)

    files = doc.get("files") if isinstance(doc.get("files"), dict) else {}
    os.makedirs(folder(), exist_ok=True)
    sheet = decode(files.get("sheet"))
    if sheet.startswith(b"%PDF-") and len(sheet) <= MAX_SHEET:
        target = free_path(folder(), file_base(name, "Character"), ".pdf")
        write_whole(target, sheet)
        c["pdf"] = os.path.basename(target)
    placed = {}
    stamp = int(time.time() * 1000)
    for kind in KINDS:
        entry = files.get(kind)
        ext = entry.get("ext") if isinstance(entry, dict) else ""
        data = decode(entry)
        if not data or len(data) > MAX_PICTURE or not picture_is(data, ext):
            continue
        stored = "pictures/%s-%s-%d.%s" % (c["id"], kind, stamp, ext)
        stamp += 1
        write_whole(os.path.join(folder(), stored), data)
        placed[kind] = stored
    if placed:
        picture.update(placed)
        build["picture"] = picture

    back_up()
    characters.append(c)
    write_whole(store_path(), json.dumps(store, indent=2, ensure_ascii=False).encode("utf-8"))
    return {"ok": True, "id": c["id"], "name": name}


def remove_files(character_json):
    """Removes a character's pictures and sheet after it left the list.
    Only files in the list's folder that the character names."""
    try:
        c = json.loads(character_json)
    except ValueError:
        return 0
    ident = str(c.get("id") or "")
    gone = 0
    picture = (c.get("build") or {}).get("picture") or {}
    for kind in KINDS:
        stored = str(picture.get(kind) or "")
        if re.match(r"^pictures/%s-%s-\d{1,16}\.(jpg|png|webp)$" % (re.escape(ident), kind), stored):
            try:
                os.unlink(os.path.join(folder(), stored))
                gone += 1
            except OSError:
                pass
    return gone
