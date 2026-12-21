"""Character Keeper's file work, called from QML through PyOtherSide.

Characters live where the desktop app keeps them on a computer:
~/Documents/CharKeep/characters.json, with pictures/ and sheets beside it, so
the same folder works on both. The QML side owns what a character is (the
plugin's Characters.js); this file only reads, writes and imports.

Written for the Python 3 that Sailfish OS ships (3.8 or later).
"""
import base64
import binascii
import contextlib
import datetime
import io
import json
import os
import re
import shutil
import sys
import tempfile
import time
import urllib.parse

# pypdf, for reading D&D Beyond sheets: 7.2 needs Python 3.10, and 5.9 is
# the last for 3.8 and 3.9. Both come with the app, in python/vendor.
_here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(_here, "vendor", "py310" if sys.version_info >= (3, 10) else "py38"))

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


def _sample_flag():
    return os.path.join(_home, ".local", "share", "harbour-charkeep", "sample")


def sample():
    """Whether the app is showing the sample characters, as the Character Keeper
    app's Try it out does: in a folder of their own, the user's untouched."""
    return os.path.isfile(_sample_flag())


# The phone's own switches, beside the sample flag: not in the characters'
# folder, so they're the same with the sample characters and never synced.
SETTINGS = {"keepAwake": True, "shake": True, "buzz": True}


def _settings_file():
    return os.path.join(_home, ".local", "share", "harbour-charkeep", "settings.json")


def settings():
    """The switches, each its default until changed."""
    out = dict(SETTINGS)
    try:
        with open(_settings_file(), encoding="utf-8") as f:
            saved = json.load(f)
    except (OSError, ValueError):
        saved = {}
    if isinstance(saved, dict):
        for key, default in SETTINGS.items():
            if isinstance(saved.get(key), type(default)):
                out[key] = saved[key]
    return out


def save_setting(key, value):
    """One switch changed: all of them, as they now are."""
    out = settings()
    if key in SETTINGS and isinstance(value, type(SETTINGS[key])):
        out[key] = value
        os.makedirs(os.path.dirname(_settings_file()), exist_ok=True)
        write_whole(_settings_file(), json.dumps(out, indent=1).encode("utf-8"))
    return out


def folder():
    if sample():
        return os.path.join(_home, ".local", "share", "harbour-charkeep", "Sample")
    return os.path.join(_home, "Documents", "CharKeep")


def start_sample():
    """The sample characters, fresh each time (makeSample in the app's
    datafolder.cpp): the folder to show. Leave with leave_sample."""
    source = os.path.join(os.path.dirname(os.path.abspath(__file__)), "sample")
    target = os.path.join(_home, ".local", "share", "harbour-charkeep", "Sample")
    if os.path.isdir(target):
        shutil.rmtree(target)
    os.makedirs(target)
    for name in ("characters.json", "session-log.json", "encounter.json"):
        shutil.copyfile(os.path.join(source, name), os.path.join(target, name))
    with open(_sample_flag(), "w") as f:
        f.write("")
    return folder()


def leave_sample():
    """Back to the user's own characters: their folder."""
    try:
        os.unlink(_sample_flag())
    except FileNotFoundError:
        pass
    return folder()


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
    fd, tmp = tempfile.mkstemp(prefix=".charkeep-", dir=directory)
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
    stamp = datetime.datetime.now().strftime("%Y-%m-%d %H.%M.%S")
    target = os.path.join(directory, stamp + ".json")
    # Two in the same second (a restore's own backup) each keep their own.
    for n in range(2, 100):
        if not os.path.exists(target):
            break
        target = os.path.join(directory, "%s (%d).json" % (stamp, n))
    shutil.copyfile(store_path(), target)
    kept = sorted(f for f in os.listdir(directory) if f.endswith(".json"))
    for old in kept[:-KEEP_BACKUPS]:
        os.unlink(os.path.join(directory, old))
    return target


def backups():
    """The copies of the list kept in backups/, newest first:
    [{name, when, characters}]."""
    directory = os.path.join(folder(), BACKUPS)
    out = []
    try:
        names = sorted((f for f in os.listdir(directory) if f.endswith(".json")), reverse=True)
    except OSError:
        return out
    for name in names:
        count = 0
        try:
            with open(os.path.join(directory, name), encoding="utf-8") as f:
                data = json.load(f)
            count = len(data.get("characters") or []) if isinstance(data, dict) else 0
        except (OSError, ValueError):
            continue
        out.append({"name": name, "when": name[:19].replace(".", ":"), "characters": count})
    return out


def restore_backup(name):
    """Puts a backup back as the list, keeping what's there now as a backup
    first, so a restore can be undone: True when done."""
    if not re.match(r"^[\w .:()-]{1,60}\.json$", name or "") or "/" in name or ".." in name:
        return False
    source = os.path.join(folder(), BACKUPS, name)
    try:
        with open(source, encoding="utf-8") as f:
            text = f.read()
        data = json.loads(text)
    except (OSError, ValueError):
        return False
    if not isinstance(data, dict) or not isinstance(data.get("characters"), list):
        return False
    back_up()
    write_whole(store_path(), text.encode("utf-8"))
    return True


# ---------------------------------------------------------------- shared files

def places():
    """Where shared characters and sheets are looked for."""
    return [os.path.join(_home, "Downloads"), os.path.join(_home, "Documents"), folder(),
            os.path.join(_home, "android_storage", "Download")]


def find_shared(suffixes=(".charkeep", ".pdf")):
    """Every shared character (.charkeep) and PDF in places(), newest first:
    [{path, file, folder, kind ("shared" or "pdf"), size, modified}]."""
    found = []
    seen = set()
    for place in places():
        try:
            names = os.listdir(place)
        except OSError:
            continue
        for name in names:
            if not name.lower().endswith(tuple(suffixes)):
                continue
            path = os.path.join(place, name)
            real = os.path.realpath(path)
            if real in seen or not os.path.isfile(path):
                continue
            seen.add(real)
            st = os.stat(path)
            found.append({"path": path, "file": name,
                          "kind": "pdf" if name.lower().endswith(".pdf") else "shared",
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
    """The app's id for a name: Bjørn Ærø is bjoern-aeroe (rules.make_id)."""
    import rules
    return rules.make_id(clean_text(name, 40), taken)


def file_base(name, fallback):
    base = " ".join(re.sub(r"[^\w \-]+", "", name).split())[:40]
    # Where file names can't hold every letter (Python running without a
    # UTF-8 locale), plain letters: Æsk becomes Aesk, Ø becomes O.
    try:
        base.encode(sys.getfilesystemencoding())
    except UnicodeEncodeError:
        import unicodedata
        for a, b in (("Æ", "Ae"), ("æ", "ae"), ("Ø", "O"), ("ø", "o"), ("ß", "ss"), ("Œ", "Oe"), ("œ", "oe")):
            base = base.replace(a, b)
        base = unicodedata.normalize("NFKD", base).encode("ascii", "ignore").decode()
        base = " ".join(base.split())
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
    """Adds the character in a shared .charkeep file, as the app does: a new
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
    if doc.get("charkeep") != "character" or doc.get("version") != 1 or not name:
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


def share_character(ident):
    """The character as one .charkeep file to give someone, as the app's
    Share this character makes it: the character, its pictures and its PDF
    sheet, beside the list. {ok, path, sheet, pictures} or {ok: false, error}."""
    try:
        store = json.loads(read_store() or "{}")
    except ValueError:
        return {"ok": False, "error": "store"}
    found = [x for x in (store.get("characters") or []) if isinstance(x, dict) and x.get("id") == ident]
    if not found:
        return {"ok": False, "error": "gone"}
    c = json.loads(json.dumps(found[0]))
    files = {}
    pdf = c.get("pdf") or ""
    if pdf:
        sheet = pdf if os.path.isabs(pdf) else os.path.join(folder(), pdf)
        try:
            if os.path.isfile(sheet) and not os.path.islink(sheet) and os.path.getsize(sheet) <= MAX_SHEET:
                with open(sheet, "rb") as f:
                    data = f.read()
                if data.startswith(b"%PDF-"):
                    files["sheet"] = {"name": os.path.basename(sheet), "data": base64.b64encode(data).decode("ascii")}
        except OSError:
            pass
    build = c.get("build") if isinstance(c.get("build"), dict) else {}
    picture = build.get("picture") if isinstance(build.get("picture"), dict) else {}
    for kind in KINDS:
        stored = picture.pop(kind, None)
        if not isinstance(stored, str) or not stored.startswith("pictures/") or ".." in stored:
            continue
        path = os.path.join(folder(), stored)
        ext = stored.rsplit(".", 1)[-1].lower()
        try:
            if os.path.isfile(path) and not os.path.islink(path) and os.path.getsize(path) <= MAX_PICTURE:
                with open(path, "rb") as f:
                    data = f.read()
                if picture_is(data, ext):
                    files[kind] = {"ext": ext, "data": base64.b64encode(data).decode("ascii")}
        except OSError:
            pass
    if picture:
        build["picture"] = picture
    else:
        build.pop("picture", None)
    c["build"] = build
    c.pop("id", None)
    c.pop("pdf", None)
    doc = {"charkeep": "character", "version": 1, "character": c, "files": files}
    target = free_path(folder(), file_base(c.get("name") or "", "Character"), ".charkeep")
    try:
        os.makedirs(folder(), exist_ok=True)
        write_whole(target, json.dumps(doc, separators=(",", ":"), ensure_ascii=False).encode("utf-8"))
    except OSError:
        return {"ok": False, "error": "no-folder"}
    return {"ok": True, "path": target, "sheet": "sheet" in files,
            "pictures": "portrait" in files or "full" in files}


MAX_PHOTO = 40 * 1024 * 1024
PICTURE_KINDS = {b"\x89PNG\r\n\x1a\n": "png", b"\xff\xd8\xff": "jpg"}


def upright_scratch(source):
    """Where the phone puts a picture it turned upright before keeping it:
    a PNG for a PNG (it may be see-through), else a JPEG."""
    os.makedirs(os.path.join(folder(), "pictures"), exist_ok=True)
    ext = "png" if str(source or "").lower().endswith(".png") else "jpg"
    return os.path.join(folder(), "pictures", ".upright-%d.%s" % (int(time.time() * 1000), ext))


def place_picture(ident, kind, source):
    """A picture from the phone (the gallery, the camera) as a character's
    portrait or full picture, as the app's Choose picture does: checked by
    what's in it, not its name, and copied beside the list as
    pictures/<id>-<kind>-<time>.<ext>. {ok, stored} or {ok: false, error}.
    An upright copy the phone made (upright_scratch) is removed once kept."""
    ident = str(ident or "")
    if kind not in ("portrait", "full") or not re.match(r"^[^/\\.][^/\\]{0,99}$", ident):
        return {"ok": False, "error": "unknown"}
    path = str(source or "")
    if path.startswith("file://"):
        path = urllib.parse.unquote(path[7:])
    try:
        if not os.path.isfile(path) or os.path.getsize(path) > MAX_PHOTO:
            return {"ok": False, "error": "picture"}
        with open(path, "rb") as f:
            data = f.read(MAX_PHOTO + 1)
    except OSError:
        return {"ok": False, "error": "picture"}
    ext = next((e for magic, e in PICTURE_KINDS.items() if data.startswith(magic)), "")
    if not ext and picture_is(data, "webp"):
        ext = "webp"
    if not ext:
        return {"ok": False, "error": "picture"}
    stored = "pictures/%s-%s-%d.%s" % (ident, kind, int(time.time() * 1000), ext)
    os.makedirs(os.path.join(folder(), "pictures"), exist_ok=True)
    write_whole(os.path.join(folder(), stored), data)
    forget_upright(path)
    return {"ok": True, "stored": stored}


def forget_upright(path):
    """Removes an upright copy (upright_scratch), and nothing else."""
    path = str(path or "")
    if path.startswith("file://"):
        path = urllib.parse.unquote(path[7:])
    where = os.path.realpath(os.path.join(folder(), "pictures"))
    if os.path.dirname(os.path.realpath(path)) == where and re.match(r"^\.upright-\d{1,16}\.(jpg|png)$", os.path.basename(path)):
        try:
            os.unlink(path)
        except OSError:
            pass


def png_pixels(data):
    """A non-interlaced 8-bit RGB or RGBA PNG (as Qt saves one) as
    (width, height, rows of RGBA bytes); None for anything else."""
    import struct
    import zlib
    if not data.startswith(b"\x89PNG\r\n\x1a\n"):
        return None
    at, idat, head = 8, [], None
    while at + 8 <= len(data):
        length, kind = struct.unpack(">I4s", data[at:at + 8])
        body = data[at + 8:at + 8 + length]
        if kind == b"IHDR":
            head = struct.unpack(">IIBBBBB", body)
        elif kind == b"IDAT":
            idat.append(body)
        elif kind == b"IEND":
            break
        at += 12 + length
    if not head:
        return None
    w, h, depth, colour, _, _, interlace = head
    if depth != 8 or colour not in (2, 6) or interlace or w > 4096 or h > 4096:
        return None
    bpp = 4 if colour == 6 else 3
    try:
        raw = zlib.decompress(b"".join(idat))
    except zlib.error:
        return None
    stride = w * bpp
    if len(raw) < h * (stride + 1):
        return None
    rows, prev = [], bytearray(stride)
    for y in range(h):
        kind = raw[y * (stride + 1)]
        line = bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        if kind == 1:
            for x in range(bpp, stride):
                line[x] = (line[x] + line[x - bpp]) & 255
        elif kind == 2:
            for x in range(stride):
                line[x] = (line[x] + prev[x]) & 255
        elif kind == 3:
            for x in range(stride):
                left = line[x - bpp] if x >= bpp else 0
                line[x] = (line[x] + ((left + prev[x]) >> 1)) & 255
        elif kind == 4:
            for x in range(stride):
                a_ = line[x - bpp] if x >= bpp else 0
                b_ = prev[x]
                c_ = prev[x - bpp] if x >= bpp else 0
                p_ = a_ + b_ - c_
                pa, pb, pc = abs(p_ - a_), abs(p_ - b_), abs(p_ - c_)
                line[x] = (line[x] + (a_ if pa <= pb and pa <= pc else b_ if pb <= pc else c_)) & 255
        elif kind != 0:
            return None
        prev = line
        if bpp == 3:
            rgba = bytearray(w * 4)
            rgba[0::4], rgba[1::4], rgba[2::4] = line[0::3], line[1::3], line[2::3]
            rgba[3::4] = b"\xff" * w
            line = rgba
        rows.append(bytes(line))
    return w, h, rows


def png_bytes(w, h, rows):
    import struct
    import zlib

    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body) & 0xffffffff)
    raw = b"".join(b"\x00" + row for row in rows)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))


def make_token(ident, square):
    """The round token the app cuts from a portrait (makeToken in its
    pictures.cpp): the square the phone grabbed (a PNG), outside a circle
    made clear, edge smoothed, as pictures/<id>-token-<time>.png.
    {ok, stored} or {ok: false}. The grabbed file is removed."""
    ident = str(ident or "")
    path = str(square or "")
    try:
        if not re.match(r"^[a-z0-9-]{1,40}$", ident) or not os.path.isfile(path) or os.path.getsize(path) > MAX_PICTURE:
            return {"ok": False}
        with open(path, "rb") as f:
            read = png_pixels(f.read())
    except OSError:
        return {"ok": False}
    finally:
        if os.path.basename(path).startswith(".token-"):
            try:
                os.unlink(path)
            except OSError:
                pass
    if not read:
        return {"ok": False}
    w, h, rows = read
    r = min(w, h) / 2.0
    out = []
    for y in range(h):
        row = bytearray(rows[y])
        dy = y + 0.5 - h / 2.0
        for x in range(w):
            dx = x + 0.5 - w / 2.0
            edge = r - (dx * dx + dy * dy) ** 0.5
            if edge < 1:
                cover = max(0.0, edge)
                row[x * 4 + 3] = int(row[x * 4 + 3] * cover)
        out.append(bytes(row))
    stored = "pictures/%s-token-%d.png" % (ident, int(time.time() * 1000))
    os.makedirs(os.path.join(folder(), "pictures"), exist_ok=True)
    write_whole(os.path.join(folder(), stored), png_bytes(w, h, out))
    return {"ok": True, "stored": stored}


def token_scratch():
    """Where the phone puts the square it grabbed, for make_token."""
    os.makedirs(os.path.join(folder(), "pictures"), exist_ok=True)
    return os.path.join(folder(), "pictures", ".token-%d.png" % int(time.time() * 1000))


def card_scratch():
    """Where the phone puts the picture it made for a card."""
    os.makedirs(os.path.join(folder(), "pictures"), exist_ok=True)
    return os.path.join(folder(), "pictures", ".card-%d.jpg" % int(time.time() * 1000))


def character_card(character_json, appearance, sections, picture):
    """The app's character card, beside the list: {ok, path}."""
    import cards
    return cards.character_card(character_json, appearance, sections, picture, folder())


def spell_cards(character_json, chosen, rules_name):
    """The app's spell cards for the spells chosen, what they do from the
    wiki (the sheet's columns when it's out of reach): {ok, path, count}."""
    import cards
    names = []
    for s in chosen or []:
        name = " ".join(str((s or {}).get("name") or "").split())[:80]
        if name and name not in names:
            names.append(name)
    texts = {}
    if names:
        r = sheet("spell-texts", json.dumps(names[:cards.MAX_SPELLS]), "--rules", "2024" if rules_name == "2024" else "2014")
        if r.get("ok") and isinstance(r.get("spells"), dict):
            texts = r["spells"]
    return cards.spell_cards(character_json, chosen, texts, folder())


def card_has_picture(path):
    """For the tests: whether a card has a picture on it."""
    try:
        with open(path, "rb") as f:
            return b"/Subtype /Image" in f.read()
    except OSError:
        return False


def drop_picture(ident, stored):
    """Removes a picture file the character no longer uses: only one of
    theirs in the pictures folder. True when it went."""
    stored = str(stored or "")
    if not re.match(r"^pictures/%s-(portrait|full|token)-\d{1,16}\.(jpg|png|webp)$" % re.escape(str(ident or "")), stored):
        return False
    try:
        os.unlink(os.path.join(folder(), stored))
        return True
    except OSError:
        return False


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


# ---------------------------------------------------------------- sheets

def cache_dir():
    """Sailjail lets the app write ~/.cache/<organisation>/<app> only."""
    return os.path.join(_home, ".cache", "io.github.merzeria", "CharKeep")


def sheet(*args):
    """Runs one of the desktop app's sheet.py commands here, in this
    Python: its JSON answer, {ok: false, error} when it gave none."""
    import sheet as helper
    helper.CACHE_DIR = cache_dir()
    text = io.StringIO()
    try:
        with contextlib.redirect_stdout(text):
            helper.main([str(a) for a in args])
    except Exception as error:  # a sheet it can't make sense of
        return {"ok": False, "error": "failed", "message": str(error)[:300]}
    lines = text.getvalue().strip().splitlines()
    try:
        return json.loads(lines[-1]) if lines else {"ok": False, "error": "failed"}
    except ValueError:
        return {"ok": False, "error": "failed"}


def add_pdf(path):
    """Reads a D&D Beyond (or any fillable 5e) sheet and copies it beside
    the list: {ok, pdf (the copy), read (name, class, level...), stats},
    or {ok: false, error}. The character itself is made on the QML side."""
    if not os.path.isfile(path) or os.path.getsize(path) > MAX_SHEET:
        return {"ok": False, "error": "unreadable"}
    read = sheet("read", path)
    if not read.get("ok"):
        return read
    if not read.get("name") and not read.get("className"):
        return {"ok": False, "error": "not-a-sheet"}
    target = path
    if os.path.dirname(os.path.realpath(path)) != os.path.realpath(folder()):
        base = file_base(read.get("name") or "", "") or file_base(os.path.splitext(os.path.basename(path))[0], "Character")
        target = free_path(folder(), base, ".pdf")
        os.makedirs(folder(), exist_ok=True)
        with open(path, "rb") as f:
            write_whole(target, f.read())
    stats = sheet("stats", target)
    return {"ok": True, "pdf": target, "read": read, "stats": stats.get("stats") if stats.get("ok") else None}


def make_sheet(character_json):
    """A printable sheet for the character: the official fillable 5e sheet
    (fetched once), filled in with the app's numbers, beside the list, as
    the app's Printable sheet makes one. A character with a sheet already
    gets a new one carrying what the old one has. {ok, path, stats, notes}
    or {ok: false, error}."""
    import rules
    try:
        c = json.loads(character_json)
    except ValueError:
        return {"ok": False, "error": "unreadable"}
    values = rules.derive(c)
    target = free_path(folder(), file_base(c.get("name") or "", "Character"), ".pdf")
    os.makedirs(folder(), exist_ok=True)
    args = ["fill", target, "--values", json.dumps(values)]
    source = c.get("pdf") or ""
    if source and not os.path.isabs(source):
        source = os.path.join(folder(), source)
    if source and os.path.isfile(source):
        args += ["--from", source]
    r = sheet(*args)
    if r.get("ok"):
        r["path"] = target
    return r


def write_to_sheet(character_json):
    """The equipment, and what was added here, written onto the character's
    own sheet, as the app's Write to sheet does: {ok, stats, notes}."""
    import rules
    try:
        c = json.loads(character_json)
    except ValueError:
        return {"ok": False, "error": "unreadable"}
    pdf = c.get("pdf") or ""
    if pdf and not os.path.isabs(pdf):
        pdf = os.path.join(folder(), pdf)
    if not pdf or not os.path.isfile(pdf):
        return {"ok": False, "error": "not-found"}
    values = rules.derive(c)
    values["added"] = rules.added_in_app(c, values)
    return sheet("apply", pdf, "--values", json.dumps(values))


def sheet_stats(path):
    """The numbers on a character's sheet again (after a level-up on the
    computer, say): {ok, stats} or {ok: false, error}."""
    return sheet("stats", path)


def spellbook(path):
    """The spells, casting and slot counts on a character's sheet:
    {ok, spells, casting, slots} or {ok: false, error}."""
    return sheet("spellbook", path)


def spell_text(name, rules):
    """A spell's description from the wiki (kept for a month in the
    cache): {ok, spell: {kind, time, range, components, duration, text}}."""
    return sheet("spell", str(name)[:80], "--rules", "2024" if rules == "2024" else "2014")


def traits(path):
    """The features and traits on a character's sheet, by section:
    {ok, sections: [{title, features: [{name, source, uses, text, options}]}]}."""
    return sheet("traits", path)


# ---------------------------------------------------------------- syncing

def data_dir():
    """Sailjail lets the app keep its own files in
    ~/.local/share/<organisation>/<app>."""
    return os.path.join(_home, ".local", "share", "io.github.merzeria", "CharKeep")


def sync_state_path():
    return os.path.join(data_dir(), "sync.json")


def last_host():
    """The computer synced with last, "" before the first sync."""
    try:
        with open(sync_state_path(), encoding="utf-8") as f:
            return str(json.load(f).get("host") or "")
    except (OSError, ValueError, AttributeError):
        return ""


def sync(host, code):
    """Syncs with Character Keeper on the computer at `host` (its "Sync with phone"
    window open, showing `code`): {ok, added, changed, removed, sent,
    fetched} or {ok: false, error, message}."""
    if sample():
        return {"ok": False, "error": "sample"}
    import phonesync
    os.makedirs(folder(), exist_ok=True)
    back_up()
    try:
        return phonesync.sync(folder(), sync_state_path(), host, code, write_whole)
    except phonesync.SyncError as error:
        return {"ok": False, "error": error.code, "message": error.message}
    except (ValueError, KeyError, TypeError) as error:
        return {"ok": False, "error": "computer", "message": str(error)[:200]}


# ---------------------------------------------------------------- the fight

def encounter_path():
    return os.path.join(folder(), "encounter.json")


def read_encounter():
    """The fight as the desktop app keeps it, beside the list: its text,
    or "" when there is none."""
    try:
        if os.path.getsize(encounter_path()) > 1024 * 1024:
            return ""
        with open(encounter_path(), encoding="utf-8") as f:
            return f.read()
    except OSError:
        return ""


def write_encounter(text):
    try:
        data = json.loads(text)
    except ValueError:
        return False
    if not isinstance(data, dict) or not isinstance(data.get("combatants"), list) or len(text) > 1024 * 1024:
        return False
    write_whole(encounter_path(), (json.dumps(data, indent=2, ensure_ascii=False) + "\n").encode("utf-8"))
    return True


def monsters(rules):
    """Open5e's creatures for the rules (cached by sheet.py)."""
    return sheet("monsters", "2024" if rules == "2024" else "2014")


# ---------------------------------------------------------------- the session log

def log_path():
    return os.path.join(folder(), "session-log.json")


def read_log():
    """The session log as the desktop app keeps it, beside the list: its
    text, or "" when there is none."""
    try:
        if os.path.getsize(log_path()) > 8 * 1024 * 1024:
            return ""
        with open(log_path(), encoding="utf-8") as f:
            return f.read()
    except OSError:
        return ""


def write_log(text):
    try:
        data = json.loads(text)
    except ValueError:
        return False
    if not isinstance(data, dict) or not isinstance(data.get("entries"), list):
        return False
    write_whole(log_path(), json.dumps(data, ensure_ascii=False, separators=(",", ":")).encode("utf-8"))
    return True
