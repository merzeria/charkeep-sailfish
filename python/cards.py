"""Printable cards, as the desktop app makes them: a character card (its
card.cpp) and spell cards (its spellcards.cpp). The app paints them with
Qt's PDF writer; here they are written as PDF by hand, with the standard
Helvetica fonts every PDF reader has, measured with python/helvetica.json
(bin/font-widths), laid out as the app lays them out, in millimetres.

Pictures come as JPEG files the phone made (scaled and turned upright by
Qt): a PDF can show a JPEG as it is."""

import json
import os
import re
import struct
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(HERE, "helvetica.json"), encoding="utf-8") as _f:
    WIDTHS = json.load(_f)

PT = 72 / 25.4
# Line metrics of the sans-serif the app draws with (Liberation Sans), so
# text sits where it does in the app's cards.
ASCENT, DESCENT = 0.905, 0.212
LINE = 1.149

INK, SOFT, LINE_GREY, FILL = (0x1c, 0x1c, 0x1e), (0x6b, 0x6b, 0x70), (0xc8, 0xc8, 0xcc), (0xf2, 0xf2, 0xf4)
WHITE = (255, 255, 255)


def width(text, size, bold=False):
    """How wide text is at size (mm), in mm."""
    table = WIDTHS["Helvetica-Bold" if bold else "Helvetica"]
    return sum(table.get(ch, 556) for ch in text) * size / 1000.0


def elided(text, size, room, bold=False):
    if width(text, size, bold) <= room:
        return text
    while text and width(text + "…", size, bold) > room:
        text = text[:-1]
    return text.rstrip() + "…" if text else ""


def wrapped(text, size, room, bold=False):
    """Lines of text as Qt's word wrap makes them: at spaces, a word too
    long for a line broken where it must."""
    lines = []
    for paragraph in str(text).split("\n"):
        line = ""
        for word in paragraph.split(" "):
            trial = word if not line else line + " " + word
            if width(trial, size, bold) <= room:
                line = trial
                continue
            if line:
                lines.append(line)
            while width(word, size, bold) > room and len(word) > 1:
                cut = len(word)
                while cut > 1 and width(word[:cut], size, bold) > room:
                    cut -= 1
                lines.append(word[:cut])
                word = word[cut:]
            line = word
        lines.append(line)
    return lines


def _pdf_text(text):
    data = str(text).encode("cp1252", "replace")
    return b"(" + data.replace(b"\\", b"\\\\").replace(b"(", b"\\(").replace(b")", b"\\)").replace(b"\r", b"") + b")"


def _num(v):
    return ("%.3f" % v).rstrip("0").rstrip(".") or "0"


class Pdf:
    """Pages of drawing in millimetres from the top left, as QPainter's."""

    def __init__(self, letter=False):
        self.w_mm = 215.9 if letter else 210.0
        self.h_mm = 279.4 if letter else 297.0
        self.pages = []
        self.images = []
        self.ops = None

    def page(self):
        self.ops = []
        self.pages.append(self.ops)

    def _y(self, y):
        return (self.h_mm - y) * PT

    def _colour(self, rgb, stroke=False):
        r, g, b = (c / 255.0 for c in rgb)
        self.ops.append("%s %s %s %s" % (_num(r), _num(g), _num(b), "RG" if stroke else "rg"))

    def _round_path(self, x, y, w, h, r):
        r = max(0.0, min(r, w / 2, h / 2))
        k = 0.5523 * r
        x0, y0, x1, y1 = x * PT, self._y(y + h), (x + w) * PT, self._y(y)
        rp, kp = r * PT, k * PT
        o = self.ops
        o.append("%s %s m" % (_num(x0 + rp), _num(y0)))
        o.append("%s %s l" % (_num(x1 - rp), _num(y0)))
        o.append("%s %s %s %s %s %s c" % (_num(x1 - rp + kp), _num(y0), _num(x1), _num(y0 + rp - kp), _num(x1), _num(y0 + rp)))
        o.append("%s %s l" % (_num(x1), _num(y1 - rp)))
        o.append("%s %s %s %s %s %s c" % (_num(x1), _num(y1 - rp + kp), _num(x1 - rp + kp), _num(y1), _num(x1 - rp), _num(y1)))
        o.append("%s %s l" % (_num(x0 + rp), _num(y1)))
        o.append("%s %s %s %s %s %s c" % (_num(x0 + rp - kp), _num(y1), _num(x0), _num(y1 - rp + kp), _num(x0), _num(y1 - rp)))
        o.append("%s %s l" % (_num(x0), _num(y0 + rp)))
        o.append("%s %s %s %s %s %s c" % (_num(x0), _num(y0 + rp - kp), _num(x0 + rp - kp), _num(y0), _num(x0 + rp), _num(y0)))
        o.append("h")

    def round_rect(self, x, y, w, h, r, fill=None, stroke=None, pen=0.3):
        if fill:
            self._colour(fill)
        if stroke:
            self._colour(stroke, True)
            self.ops.append("%s w" % _num(pen * PT))
        self._round_path(x, y, w, h, r)
        self.ops.append("B" if fill and stroke else "f" if fill else "S")

    def disc(self, x, y, d, fill):
        self.round_rect(x, y, d, d, d / 2, fill=fill)

    def line(self, x0, y0, x1, y1, colour, pen):
        self._colour(colour, True)
        self.ops.append("%s w %s %s m %s %s l S" % (_num(pen * PT), _num(x0 * PT), _num(self._y(y0)), _num(x1 * PT), _num(self._y(y1))))

    def text(self, x, baseline, text, size, colour=INK, bold=False, italic=False):
        if not text:
            return
        self._colour(colour)
        font = "/F2" if bold else "/F3" if italic else "/F1"
        self.ops.append("BT %s %s Tf %s %s Td %s Tj ET" % (font, _num(size * PT), _num(x * PT), _num(self._y(baseline)),
                                                         _pdf_text(text).decode("latin-1")))

    def text_in(self, box, text, size, colour=INK, bold=False, italic=False, align="left", valign="center", elide=True):
        """One line in box (x, y, w, h), as drawText with TextSingleLine."""
        x, y, w, h = box
        if elide:
            text = elided(text, size, w, bold)
        tw = width(text, size, bold)
        left = x if align == "left" else x + w - tw if align == "right" else x + (w - tw) / 2
        height = (ASCENT + DESCENT) * size
        top = y if valign == "top" else y + (h - height) / 2
        self.text(left, top + ASCENT * size, text, size, colour, bold, italic)

    def paragraph(self, box, text, size, colour=INK, bold=False, align="left"):
        """Wrapped text from the top of box, as far as it goes: the height used."""
        x, y, w, h = box
        lines = wrapped(text, size, w, bold)
        step = LINE * size
        used = 0.0
        for n, line in enumerate(lines):
            if (n + 1) * step > h + 0.01 and n > 0:
                break
            tw = width(line, size, bold)
            left = x if align == "left" else x + (w - tw) / 2
            self.text(left, y + n * step + ASCENT * size, line, size, colour, bold)
            used = (n + 1) * step
        return used

    @staticmethod
    def paragraph_height(text, size, room, bold=False):
        return len(wrapped(text, size, room, bold)) * LINE * size

    def image(self, path, x, y, w, h, clip_radius=0):
        name = "/Im%d" % (len(self.images) + 1)
        with open(path, "rb") as f:
            data = f.read()
        size = jpeg_size(data)
        if not size:
            return False
        self.images.append((name, data, size))
        self.ops.append("q")
        if clip_radius:
            self._round_path(x, y, w, h, clip_radius)
            self.ops.append("W n")
        self.ops.append("%s 0 0 %s %s %s cm %s Do Q" % (_num(w * PT), _num(h * PT), _num(x * PT), _num(self._y(y + h)), name))
        return True

    def write(self, path, title):
        objects = []

        def add(body):
            objects.append(body)
            return len(objects)

        fonts = {}
        for key, base in (("F1", "Helvetica"), ("F2", "Helvetica-Bold"), ("F3", "Helvetica-Oblique")):
            fonts[key] = add(b"<< /Type /Font /Subtype /Type1 /BaseFont /" + base.encode() + b" /Encoding /WinAnsiEncoding >>")
        images = {}
        for name, data, (w, h, components) in self.images:
            space = {1: b"/DeviceGray", 3: b"/DeviceRGB", 4: b"/DeviceCMYK"}.get(components, b"/DeviceRGB")
            images[name] = add(b"<< /Type /XObject /Subtype /Image /Width %d /Height %d /ColorSpace %s /BitsPerComponent 8"
                               b" /Filter /DCTDecode /Length %d >>\nstream\n" % (w, h, space, len(data)) + data + b"\nendstream")
        resources = (b"<< /Font << " + b" ".join(b"/%s %d 0 R" % (k.encode(), v) for k, v in fonts.items()) + b" >>"
                     + (b" /XObject << " + b" ".join(b"%s %d 0 R" % (k.encode(), v) for k, v in images.items()) + b" >>" if images else b"")
                     + b" >>")
        pages_id = len(objects) + 1 + 2 * len(self.pages)
        kids = []
        for ops in self.pages:
            content = zlib.compress("\n".join(ops).encode("latin-1"))
            c = add(b"<< /Length %d /Filter /FlateDecode >>\nstream\n" % len(content) + content + b"\nendstream")
            kids.append(add(b"<< /Type /Page /Parent %d 0 R /MediaBox [0 0 %s %s] /Resources %s /Contents %d 0 R >>"
                            % (pages_id, _num(self.w_mm * PT).encode(), _num(self.h_mm * PT).encode(), resources, c)))
        add(b"<< /Type /Pages /Kids [" + b" ".join(b"%d 0 R" % k for k in kids) + b"] /Count %d >>" % len(kids))
        catalog = add(b"<< /Type /Catalog /Pages %d 0 R >>" % pages_id)
        info = add(b"<< /Title " + _title(title) + b" /Creator (Character Keeper) >>")
        out = bytearray(b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")
        offsets = []
        for n, body in enumerate(objects, 1):
            offsets.append(len(out))
            out += b"%d 0 obj\n" % n + body + b"\nendobj\n"
        xref = len(out)
        out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objects) + 1)
        for at in offsets:
            out += b"%010d 00000 n \n" % at
        out += b"trailer\n<< /Size %d /Root %d 0 R /Info %d 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (len(objects) + 1, catalog, info, xref)
        partial = path + ".part"
        with open(partial, "wb") as f:
            f.write(bytes(out))
        os.replace(partial, path)


def _title(text):
    # A title in UTF-16, so any name reads right in the viewer.
    return b"<feff" + str(text).encode("utf-16-be").hex().encode() + b">"


def jpeg_size(data):
    """(width, height, components) of a baseline or progressive JPEG."""
    if not data.startswith(b"\xff\xd8"):
        return None
    at = 2
    while at + 9 < len(data):
        if data[at] != 0xFF:
            at += 1
            continue
        marker = data[at + 1]
        if marker in (0xD8, 0x01) or 0xD0 <= marker <= 0xD7:
            at += 2
            continue
        length = struct.unpack(">H", data[at + 2:at + 4])[0]
        if marker in (0xC0, 0xC1, 0xC2):
            h, w = struct.unpack(">HH", data[at + 5:at + 9])
            return w, h, data[at + 9]
        at += 2 + length
    return None


def file_for(folder, name, suffix):
    """Never over a file: "Hollis card.pdf", then "Hollis card 2.pdf"."""
    base = re.sub(r"[^\w \-]+", "", str(name or ""), flags=re.UNICODE)
    base = " ".join(base.split())[:40] or "Character"
    base = "%s %s" % (base, suffix)
    path = os.path.join(folder, base + ".pdf")
    n = 2
    while os.path.exists(path) and n < 1000:
        path = os.path.join(folder, "%s %d.pdf" % (base, n))
        n += 1
    return path


def letter_paper():
    """Letter where it's the paper people have (the US), A4 elsewhere."""
    lang = os.environ.get("LC_PAPER") or os.environ.get("LC_ALL") or os.environ.get("LANG") or ""
    return bool(re.match(r"^[a-z]{2,3}_(US|CA|MX|PH|CL|CO|VE)\b", lang))


# ---------------------------------------------------------------- character card

def _signed(n):
    return "+%d" % n if n >= 0 else str(n)


def _number_of(c, key):
    app = ((c.get("extras") or {}).get("app") or {})
    if isinstance(app, dict) and app.get(key) is not None:
        return app.get(key)
    return (c.get("stats") or {}).get(key)


def _int(v):
    try:
        return int(round(float(v)))
    except (TypeError, ValueError):
        return 0


BOOKKEEPING = re.compile(r"^(core .* traits|.* subclass|languages|creature type|size|speed|.*ability score improvements?)$", re.I)
TITLE_NOISE = re.compile(r"\s*(\(.*\)|features|species traits|traits)\s*$", re.I)


def card_data(c, appearance, sections):
    """cardData in the app's card.cpp: what goes on the card."""
    import rules
    appearance = appearance if isinstance(appearance, dict) else {}
    build = c.get("build") if isinstance(c.get("build"), dict) else {}
    card = {"name": str(c.get("name") or "").strip()}
    species = str(build.get("species") or "").strip() or str(appearance.get("species") or "").strip()
    background = str(build.get("background") or "").strip() or str(appearance.get("background") or "").strip()
    if rules.multiclassed(c):
        classes = rules.class_text(c)
    else:
        classes = "%s %d" % (c.get("className") or "Adventurer", rules.level_of(c))
        sub = str(((c.get("subclass") or {}) if isinstance(c.get("subclass"), dict) else {}).get("name") or "").strip()
        if sub:
            classes += " (%s)" % sub
    card["line"] = " · ".join(p for p in (species, classes, background) if p)
    card["rules"] = "2024 rules" if c.get("rules") == "2024" else "2014 rules"

    tiles = []

    def tile(label, value):
        if value:
            tiles.append({"label": label, "value": value})
    ac = _number_of(c, "ac")
    tile("Armor Class", str(_int(ac)) if ac is not None else "")
    max_hp = _int(((c.get("hp") or {}) if isinstance(c.get("hp"), dict) else {}).get("max"))
    tile("Hit points", str(max_hp) if max_hp > 0 else "")
    init = _number_of(c, "initiative")
    tile("Initiative", _signed(_int(init)) if init is not None else "")
    speed_text = str(_number_of(c, "speed") or "")
    m = re.match(r"^\s*(\d{1,3})\s*ft", speed_text)
    tile("Speed", "%s ft." % m.group(1) if m else speed_text[:12])
    passive = _number_of(c, "passive")
    tile("Passive Perception", str(_int(passive)) if passive is not None else "")
    tile("Proficiency", _signed(rules.prof_bonus(rules.level_of(c))))
    card["tiles"] = tiles

    abilities = []
    scores = _number_of(c, "abilities") or {}
    for key in ("str", "dex", "con", "int", "wis", "cha"):
        a = scores.get(key) if isinstance(scores, dict) else None
        if not isinstance(a, dict) or "score" not in a:
            continue
        score = _int(a.get("score"))
        mod = _int(a["mod"]) if "mod" in a else (score - 10) // 2
        abilities.append({"key": key, "score": score, "mod": _signed(mod)})
    card["abilities"] = abilities

    attacks = []
    for w in _number_of(c, "weapons") or []:
        if not isinstance(w, dict):
            continue
        name = str(w.get("name") or "").strip()[:40]
        if not name:
            continue
        attacks.append({"name": name, "atk": "" if w.get("atk") is None else _signed(_int(w.get("atk"))),
                        "damage": str(w.get("damage") or "").strip()[:40]})
        if len(attacks) >= 6:
            break
    card["attacks"] = attacks

    looks = []
    for key, label in (("age", "Age"), ("height", "Height"), ("weight", "Weight"), ("eyes", "Eyes"), ("skin", "Skin"), ("hair", "Hair")):
        value = str(appearance.get(key) or "").strip()[:40]
        if not value:
            continue
        if key == "weight" and re.match(r"^\d+$", value):
            value = "%s lb." % value
        looks.append({"label": label, "value": value})
    card["looks"] = looks

    hidden = [str(h) for h in ((c.get("extras") or {}).get("hiddenFeatures") or [])]
    features, seen = [], []

    def group(title, names):
        kept = []
        for raw in names:
            name = str(raw or "").strip()[:50]
            if not name or name in hidden or BOOKKEEPING.match(name) or name.lower() in seen:
                continue
            seen.append(name.lower())
            kept.append(name)
        title = TITLE_NOISE.sub("", str(title or "")).strip()[:40]
        if kept:
            features.append({"title": title, "names": kept})
    if c.get("pdf") and sections:
        for section in sections:
            group(section.get("title"), [f.get("name") for f in section.get("features") or [] if isinstance(f, dict)])
    else:
        group("Features", [str(f) for f in build.get("features") or []])
    own = [t.get("name") if isinstance(t, dict) else t for t in ((c.get("extras") or {}).get("traits") or [])]
    group("Their own", own)
    card["features"] = features
    card["about"] = str(appearance.get("text") or "").strip()[:600]
    return card


def paint_card(pdf, card, picture):
    """paintCard in the app's card.cpp, on one page."""
    pdf.page()
    left_x, top, right_x, bottom = 14.0, 14.0, pdf.w_mm - 14.0, pdf.h_mm - 12.0
    area_w = right_x - left_x
    y = top
    pdf.text_in((left_x, y, area_w, 13), card["name"], 11, INK, bold=True)
    y += 13
    pdf.text_in((left_x, y, area_w, 7), " · ".join(p for p in (card["line"], card["rules"]) if p), 4.2, SOFT)
    y += 9
    pdf.line(left_x, y, right_x, y, INK, 0.6)
    y += 7

    gap = 8.0
    left_w = area_w * 0.56
    has_features = bool(card["features"])
    left = (left_x, y, left_w, (bottom - y) * (0.66 if has_features else 1.0))
    right = (left_x + left_w + gap, y, area_w - left_w - gap, bottom - y)

    radius = 3.0
    picture_bottom = left[1]
    size = None
    if picture:
        with open(picture, "rb") as f:
            size = jpeg_size(f.read())
    if size:
        iw, ih = size[0], size[1]
        scale = min(left[2] / iw, left[3] / ih)
        w, h = iw * scale, ih * scale
        x = left[0] + (left[2] - w) / 2
        pdf.image(picture, x, left[1], w, h, clip_radius=radius)
        pdf.round_rect(x, left[1], w, h, radius, stroke=LINE_GREY, pen=0.3)
        picture_bottom = left[1] + h
    else:
        h = min(left[3], left[2] * 4 / 3)
        pdf.round_rect(left[0], left[1], left[2], h, radius, fill=FILL)
        picture_bottom = left[1] + h
        words = card["name"].split()
        letters = (words[0][:1] + (words[-1][:1] if len(words) > 1 else "")) if words else "?"
        pdf.text_in((left[0], left[1], left[2], h), letters.upper(), 28, SOFT, bold=True, align="center")

    rx, ry, rw, rbottom = right[0], right[1], right[2], right[1] + right[3]

    def heading(text):
        nonlocal ry
        pdf.text_in((rx, ry, rw, 6), text.upper(), 3.3, SOFT, bold=True)
        ry += 7

    def tiles(items, height, value_size):
        nonlocal ry
        columns, tgap = 3, 2.5
        w = (rw - tgap * (columns - 1)) / columns
        for n, t in enumerate(items):
            bx = rx + (n % columns) * (w + tgap)
            by = ry + (n // columns) * (height + tgap)
            pdf.round_rect(bx, by, w, height, 2, fill=FILL)
            pdf.text_in((bx, by + 1.2, w, height - 1.2 - height * 0.38), t["value"], value_size, INK, bold=True, align="center")
            pdf.paragraph((bx + 1, by + height * 0.6, w - 2, height * 0.4 - 1), t["label"], 2.9, SOFT, align="center")
        rows = (len(items) + columns - 1) // columns
        ry += rows * height + max(0, rows - 1) * tgap + 7

    tiles(card["tiles"], 20, 7.5)
    if card["abilities"]:
        heading("Abilities")
        tiles([{"value": a["mod"], "label": "%s %d" % (a["key"].upper(), a["score"])} for a in card["abilities"]], 17, 6.5)

    if card["attacks"]:
        heading("Attacks")
        for a in card["attacks"]:
            if ry + 7 > rbottom:
                break
            pdf.text_in((rx, ry, rw * 0.45, 6.5), a["name"], 3.8, INK, bold=True)
            pdf.text_in((rx + rw * 0.45, ry, rw * 0.55, 6.5), "   ".join(p for p in (a["atk"], a["damage"]) if p).strip(), 3.8, INK)
            ry += 6.5
            pdf.line(rx, ry, rx + rw, ry, LINE_GREY, 0.2)
            ry += 0.8
        ry += 6

    if card["looks"] or card["about"]:
        heading("Looks")
        for look in card["looks"]:
            if ry + 6 > rbottom:
                break
            pdf.text_in((rx, ry, rw * 0.35, 6), look["label"], 3.6, SOFT, elide=False)
            pdf.text_in((rx + rw * 0.35, ry, rw * 0.65, 6), look["value"], 3.6, INK)
            ry += 6
        if card["about"] and ry + 10 < rbottom:
            ry += 2
            room = max(0.0, picture_bottom - ry)
            ry += pdf.paragraph((rx, ry, rw, room), card["about"], 3.4, INK) if room > 0 else 0

    fy = max(picture_bottom, ry - 6) + 9
    if has_features and fy + 14 < bottom:
        pdf.text_in((left_x, fy, area_w, 6), "FEATURES", 3.3, SOFT, bold=True)
        fy += 8
        title_w = 34.0
        for g in card["features"]:
            names = "  ·  ".join(g["names"])
            used = pdf.paragraph_height(names, 3.7, area_w - title_w)
            if fy + used > bottom:
                break
            pdf.paragraph((left_x + title_w, fy, area_w - title_w, used + 0.1), names, 3.7, INK)
            pdf.text_in((left_x, fy, title_w - 3, 3.7 * (ASCENT + DESCENT)), g["title"], 3.7, INK, bold=True, valign="top")
            fy += used + 3


def character_card(character_json, appearance, sections, picture, folder):
    """A character card for the character, beside the list: {ok, path} or
    {ok: false, error}. picture: a JPEG the phone made of the full picture
    (else the portrait), or ""; it is removed afterwards."""
    try:
        c = json.loads(character_json)
        card = card_data(c, appearance, sections)
        os.makedirs(folder, exist_ok=True)
        path = file_for(folder, c.get("name"), "card")
        pdf = Pdf(letter_paper())
        paint_card(pdf, card, picture if picture and os.path.isfile(picture) else "")
        pdf.write(path, "%s, a character card" % c.get("name"))
        return {"ok": True, "path": path}
    except (OSError, ValueError) as error:
        return {"ok": False, "error": "card", "message": str(error)}
    finally:
        if picture and os.path.basename(picture).startswith(".card-"):
            try:
                os.unlink(picture)
            except OSError:
                pass


# ---------------------------------------------------------------- spell cards

CARD_W, CARD_H = 63.5, 88.9
MAX_SPELLS = 120
SPELL_LINE = (0xb8, 0xb8, 0xbc)


def ordinal_level(level):
    if level <= 0:
        return "Cantrip"
    suffix = "th" if 11 <= level % 100 <= 13 or level % 10 > 3 else ("th", "st", "nd", "rd")[level % 10]
    return "%d%s level" % (level, suffix)


def _text_box(x, y, first):
    pad = 3.5
    top = 33.0 if first else 19.0
    return (x + pad, y + top, CARD_W - 2 * pad, CARD_H - top - 7)


def _fits(text, box, size):
    return Pdf.paragraph_height(text, size, box[2]) <= box[3]


def merge_spells(c, chosen, texts):
    """writeSpellCards' merge: the wiki's text and details with the sheet's
    columns where it has none, sorted by level, then name."""
    import rules
    owner = "%s · %s" % (c.get("name") or "", rules.class_text(c) if rules.multiclassed(c)
                         else "%s %d" % (c.get("className") or "Adventurer", rules.level_of(c)))
    merged, seen = [], []
    for s in chosen:
        if not isinstance(s, dict):
            continue
        name = " ".join(str(s.get("name") or "").split())[:80]
        if not name or name.lower() in seen:
            continue
        seen.append(name.lower())
        wiki = texts.get(name.lower()) if isinstance(texts.get(name.lower()), dict) else {}

        def pick(wiki_key, sheet_key):
            w = " ".join(str(wiki.get(wiki_key) or "").split())
            return (w or " ".join(str(s.get(sheet_key) or "").split()))[:200]
        text = str(wiki.get("text") or "").strip()
        if not text:
            text = str(s.get("notes") or "").strip() or "Not found on the wiki: see the book for what it does."
        time, components = pick("time", "time"), pick("components", "components")
        lead = []
        comma = time.find(",")
        if comma > 0:
            lead.append(time + ("" if time.endswith(".") else "."))
            time = time[:comma]
        m = re.match(r"^(.*?)\s*\((.+)\)\s*$", components)
        if m:
            what = m.group(2).strip()
            if what:
                what = what[0].upper() + what[1:]
            lead.append("Material: %s" % what + ("" if what.endswith(".") else "."))
            components = m.group(1)
        if lead:
            text = " ".join(lead) + "\n\n" + text
        duration = re.sub(r"^Concentration,\s*up to", "Conc., up to", pick("duration", "duration"), flags=re.I)
        try:
            level = int(s.get("level"))
        except (TypeError, ValueError):
            level = -1
        lm = re.search(r"(\d)(?:st|nd|rd|th)?[- ]level|level (\d)", str(wiki.get("kind") or ""), re.I)
        if level < 0 and lm:
            level = int(lm.group(1) or lm.group(2))
        merged.append({"name": name, "level": max(0, min(9, level)), "kind": " ".join(str(wiki.get("kind") or "").split())[:60],
                       "time": time, "range": pick("range", "range"), "components": components, "duration": duration,
                       "text": text[:6000], "source": " ".join(str(wiki.get("source") or "").split())[:40], "owner": owner})
        if len(merged) >= MAX_SPELLS:
            break
    merged.sort(key=lambda m: (m["level"], m["name"].lower()))
    return merged


def cards_from(spells):
    """spellCardsFrom: a card or several for each spell, the text split
    where a card is full, each part at the size it fits."""
    cards = []
    for spell in spells:
        text = spell["text"].strip()
        size = next((s for s in (2.9, 2.65, 2.4, 2.2) if _fits(text, _text_box(0, 0, True), s)), 0)
        if size or not text:
            cards.append(dict(spell, part=text, size=size or 2.9, first=True))
            continue
        words = text.split(" ")
        start, first = 0, True
        while start < len(words):
            box = _text_box(0, 0, first)
            low, high = start + 1, len(words)
            while low < high:
                mid = (low + high + 1) // 2
                # A part that goes on ends in " …", which must fit too.
                if _fits(" ".join(words[start:mid]) + (" …" if mid < len(words) else ""), box, 2.2):
                    low = mid
                else:
                    high = mid - 1
            cards.append(dict(spell, part=" ".join(words[start:low]), size=2.2, first=first, more=low < len(words)))
            start, first = low, False
            if len(cards) > MAX_SPELLS * 4:
                break
    return cards


def paint_spell_card(pdf, x, y, c):
    pad = 3.5
    pdf.round_rect(x + 0.6, y + 0.6, CARD_W - 1.2, CARD_H - 1.2, 3, fill=WHITE, stroke=SPELL_LINE, pen=0.25)
    first = c.get("first", True)
    level = c["level"]
    disc = 7.0
    bx, by = x + CARD_W - pad - disc, y + pad
    pdf.disc(bx, by, disc, INK)
    pdf.text_in((bx, by, disc, disc), str(level) if level > 0 else "C", 3.8 if level > 0 else 2.6, WHITE, bold=True, align="center")

    name_box = (x + pad, y + pad - 0.5, CARD_W - 2 * pad - disc - 2, 8)
    name = c["name"] if first else "%s, continued" % c["name"]
    size = 4.4
    while size > 3.0 and width(name, size, True) > name_box[2]:
        size -= 0.2
    pdf.text_in(name_box, name, size, INK, bold=True)
    pdf.text_in((x + pad, y + pad + 7.5, name_box[2], 4.5), c["kind"] or ordinal_level(level), 2.7, SOFT, italic=True)

    if first:
        cells = (("Casting time", c["time"]), ("Range", c["range"]), ("Components", c["components"]), ("Duration", c["duration"]))
        grid_top = y + pad + 13
        cw, ch = (CARD_W - 2 * pad - 1.5) / 2, 7.0
        for n, (label, value) in enumerate(cells):
            cx = x + pad + (n % 2) * (cw + 1.5)
            cy = grid_top + (n // 2) * (ch + 1.2)
            pdf.round_rect(cx, cy, cw, ch, 1.5, fill=FILL)
            pdf.text_in((cx + 1.5, cy + 0.8, cw - 2.5, 3), label.upper(), 1.9, SOFT, bold=True, valign="top")
            value = value or "—"
            vs = 2.5
            while vs > 2.0 and width(value, vs, True) > cw - 2.5:
                vs -= 0.1
            pdf.text_in((cx + 1.5, cy + 3.4, cw - 2.5, 4), value, vs, INK, bold=True, valign="top")

    box = _text_box(x, y, first)
    pdf.line(box[0], box[1] - 0.6, box[0] + box[2], box[1] - 0.6, SPELL_LINE, 0.2)
    text = c["part"] + (" …" if c.get("more") else "")
    pdf.paragraph(box, text, c["size"], INK)

    foot = (x + pad, y + CARD_H - pad - 3.5, CARD_W - 2 * pad, 3.5)
    source = c["source"]
    pdf.text_in((foot[0], foot[1], foot[2] * (0.5 if source else 1.0), foot[3]), c["owner"], 2.1, SOFT)
    if source:
        pdf.text_in((foot[0] + foot[2] * 0.52, foot[1], foot[2] * 0.48, foot[3]), source, 2.1, SOFT, align="right")


def spell_cards(character_json, chosen, texts, folder):
    """Spell cards for the spells chosen, nine to a page, beside the list:
    {ok, path, count, spells}. texts: sheet.py spell-texts' answer."""
    try:
        c = json.loads(character_json)
        merged = merge_spells(c, chosen or [], texts or {})
        if not merged:
            return {"ok": False, "error": "no-spells"}
        cards = cards_from(merged)
        pdf = Pdf(letter_paper())
        left, top = (pdf.w_mm - 3 * CARD_W) / 2, (pdf.h_mm - 3 * CARD_H) / 2
        for n, card in enumerate(cards):
            if n % 9 == 0:
                pdf.page()
            at = n % 9
            paint_spell_card(pdf, left + (at % 3) * CARD_W, top + (at // 3) * CARD_H, card)
        os.makedirs(folder, exist_ok=True)
        path = file_for(folder, c.get("name"), "spell cards")
        pdf.write(path, "%s's spell cards" % c.get("name"))
        return {"ok": True, "path": path, "count": len(cards), "spells": len(merged)}
    except (OSError, ValueError) as error:
        return {"ok": False, "error": "card", "message": str(error)}
