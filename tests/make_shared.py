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
        files["full"] = {"ext": "png", "data": base64.b64encode(png((40, 160, 60))).decode()}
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
            app["weapons"] = app.get("weapons", []) + [
                {"name": "Pistol", "atk": 5, "damage": "1d10+3 Piercing", "notes": "Reload 4, Misfire 1",
                 "shots": 4, "misfire": 1, "ammo": "bullets"},
                {"name": "Rapier", "atk": 5, "damage": "1d8+3 Piercing", "mastery": "Vex", "mod": 3},
                {"name": "Greataxe", "atk": 5, "damage": "1d12+3 Slashing", "mastery": "Graze", "mod": 3}]
            c["equipment"]["magic"] = [{"name": "Ring of Protection", "attuned": True, "attunement": True},
                                       {"name": "Cloak of Elvenkind", "attuned": True, "attunement": True},
                                       {"name": "Boots of Speed", "attuned": True, "attunement": True},
                                       {"name": "Amulet of Health", "attuned": False, "attunement": True}]
            c.setdefault("extras", {})["app"] = app
            # What the phone doesn't know, and more than Characters.js keeps.
            c["extras"]["bulk"] = "x" * 40000
        path = os.path.join(target, c["name"] + ".omasheet")
        with open(path, "w", encoding="utf-8") as f:
            json.dump(shared(c, with_files=(i != 2)), f)
        paths.append(path)
    return paths


if __name__ == "__main__":
    import sys
    print("\n".join(write_all(sys.argv[1] if len(sys.argv) > 1 else ".")))


def sheet_pdf(path, values):
    """A one-page fillable PDF with these fields filled in, like a D&D
    Beyond sheet (from the Omasheet app's tests). Needs pypdf on sys.path."""
    from pypdf import PdfWriter
    from pypdf.generic import ArrayObject, DictionaryObject, FloatObject, NameObject, TextStringObject

    writer = PdfWriter()
    page = writer.add_blank_page(612, 792)
    refs = ArrayObject()
    for i, (name, value) in enumerate(values.items()):
        top = 720 - 30 * i
        field = DictionaryObject({
            NameObject("/Type"): NameObject("/Annot"),
            NameObject("/Subtype"): NameObject("/Widget"),
            NameObject("/FT"): NameObject("/Tx"),
            NameObject("/T"): TextStringObject(name),
            NameObject("/V"): TextStringObject(value),
            NameObject("/Rect"): ArrayObject([FloatObject(50), FloatObject(top - 20), FloatObject(250), FloatObject(top)]),
        })
        refs.append(writer._add_object(field))
    page[NameObject("/Annots")] = refs
    writer._root_object[NameObject("/AcroForm")] = DictionaryObject({NameObject("/Fields"): ArrayObject(refs)})
    with open(path, "wb") as handle:
        writer.write(handle)


WREN = {"CharacterName": "Wren Æsk", "ClassLevel": "Wizard 3", "XP": "900", "HPMax": "17",
        "HPCurrent": "15", "HPTemp": "", "AC": "12", "STR": "8", "STRmod": "-1", "DEX": "14", "DEXmod": "+2",
        "spellName0": "=== CANTRIPS ===", "spellName1": "Fire Bolt", "spellSaveHit1": "+5", "spellNotes1": "1d10 Fire",
        "spellCastingTime1": "1A", "spellRange1": "120 ft.",
        "spellName2": "=== 1st LEVEL ===", "spellName3": "Magic Missile", "spellPrepared3": "P",
        "spellName4": "Shield", "spellPrepared4": "O", "spellName5": "Detect Magic [R]", "spellPrepared5": "O",
        "spellName6": "=== 2nd LEVEL ===", "spellName7": "Misty Step", "spellPrepared7": "P",
        "SlotsTotal19": "4", "SlotsTotal20": "2",
        "FeaturesTraits1": "=== WIZARD FEATURES ===\n* Arcane Recovery • 1 / Long Rest\nRegain spell slots on a short rest.\n\n* Spellcasting\nYou cast wizard spells."}
