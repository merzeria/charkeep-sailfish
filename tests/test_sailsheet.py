import json
import os
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "python"))
sys.path.insert(0, HERE)
import sailsheet  # noqa: E402
import make_shared  # noqa: E402


class PdfTest(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp()
        sailsheet.set_home(self.home)
        os.makedirs(os.path.join(self.home, "Downloads"))
        self.path = os.path.join(self.home, "Downloads", "ddb_123.pdf")
        make_shared.sheet_pdf(self.path, make_shared.WREN)

    def test_finds_pdfs_too(self):
        self.assertEqual([(f["file"], f["kind"]) for f in sailsheet.find_shared()], [("ddb_123.pdf", "pdf")])

    def test_reads_a_sheet_and_copies_it_beside_the_list(self):
        r = sailsheet.add_pdf(self.path)
        self.assertTrue(r["ok"], r)
        self.assertEqual(r["pdf"], os.path.join(sailsheet.folder(), "Wren Æsk.pdf"))
        self.assertTrue(os.path.isfile(r["pdf"]) and os.path.isfile(self.path))
        self.assertEqual((r["read"]["name"], r["read"]["className"], r["read"]["level"]), ("Wren Æsk", "Wizard", 3))
        self.assertEqual(r["stats"]["currentHp"], 15)
        self.assertEqual(r["stats"]["abilities"]["dex"]["mod"], 2)
        # Again: a second copy, never over the first.
        self.assertEqual(sailsheet.add_pdf(self.path)["pdf"], os.path.join(sailsheet.folder(), "Wren Æsk 2.pdf"))
        self.assertTrue(sailsheet.sheet_stats(r["pdf"])["ok"])

    def test_writes_equipment_and_extras_onto_the_sheet(self):
        r = sailsheet.add_pdf(self.path)
        c = {"name": "Wren Æsk", "className": "Wizard", "level": 3, "rules": "2014", "pdf": os.path.basename(r["pdf"]),
             "stats": r["stats"], "equipment": {"weapons": [{"name": "Dagger", "magic": 1}]},
             "extras": {"traits": [{"name": "Lucky Coin", "text": "Once a day."}], "profs": [{"type": "language", "name": "Elvish"}]}}
        w = sailsheet.write_to_sheet(json.dumps(c))
        self.assertTrue(w["ok"], w)
        # This small test sheet has an AC box but no weapon rows.
        self.assertIn("AC", w["written"])
        self.assertIn("attacks-full", w["notes"])
        self.assertIn("stats", w)
        c["pdf"] = "missing.pdf"
        self.assertEqual(sailsheet.write_to_sheet(json.dumps(c))["error"], "not-found")

    def test_spellbook_from_the_sheet(self):
        book = sailsheet.spellbook(self.path)
        self.assertTrue(book["ok"], book)
        names = [(x["name"], x["level"], x["prepared"]) for x in book["spells"]]
        self.assertEqual(names, [("Fire Bolt", 0, ""), ("Magic Missile", 1, "P"), ("Shield", 1, "O"),
                                 ("Detect Magic [R]", 1, "O"), ("Misty Step", 2, "P")])
        self.assertEqual(book["slots"][:3], [4, 2, 0])
        self.assertEqual(book["spells"][0]["notes"], "1d10 Fire")

    def test_spell_text_cache_is_the_apps_own(self):
        import sheet as helper
        sailsheet.sheet("read", self.path)
        self.assertEqual(helper.CACHE_DIR, os.path.join(self.home, ".cache", "io.github.merzeria", "SailSheet"))

    def test_names_fall_back_to_plain_letters(self):
        real = sailsheet.sys.getfilesystemencoding
        sailsheet.sys.getfilesystemencoding = lambda: "ascii"
        try:
            self.assertEqual(sailsheet.file_base("Wren Æsk Øyå", "X"), "Wren Aesk Oya")
            self.assertEqual(sailsheet.file_base("Ææ", "X"), "Aeae")
            self.assertEqual(sailsheet.file_base("日本", "X"), "X")
        finally:
            sailsheet.sys.getfilesystemencoding = real
        self.assertEqual(sailsheet.file_base("Wren Æsk", "X"), "Wren Æsk")

    def test_a_pdf_that_isnt_a_sheet(self):
        plain = os.path.join(self.home, "Downloads", "menu.pdf")
        make_shared.sheet_pdf(plain, {"Dinner": "soup"})
        self.assertFalse(sailsheet.add_pdf(plain)["ok"])
        with open(plain, "wb") as f:
            f.write(b"%PDF-1.4 broken")
        self.assertFalse(sailsheet.add_pdf(plain)["ok"])
        self.assertFalse(os.path.exists(sailsheet.folder()))


class ImportTest(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp()
        sailsheet.set_home(self.home)
        os.makedirs(os.path.join(self.home, "Downloads"))
        self.files = make_shared.write_all(os.path.join(self.home, "Downloads"))

    def store(self):
        with open(sailsheet.store_path(), encoding="utf-8") as f:
            return json.load(f)["characters"]

    def test_finds_shared_files(self):
        found = sailsheet.find_shared((".omasheet",))
        self.assertEqual(sorted(f["file"] for f in found), sorted(os.path.basename(p) for p in self.files))
        self.assertTrue(all(f["folder"] == "~/Downloads" for f in found))

    def test_import_places_files_and_new_ids(self):
        first = sailsheet.import_shared(self.files[0])
        again = sailsheet.import_shared(self.files[0])
        self.assertTrue(first["ok"] and again["ok"])
        self.assertEqual(first["id"], "ysolde-marr")
        self.assertEqual(again["id"], "ysolde-marr-2")
        chars = self.store()
        self.assertEqual(len(chars), 2)
        c = chars[0]
        self.assertEqual(c["pdf"], "Ysolde Marr.pdf")
        self.assertEqual(chars[1]["pdf"], "Ysolde Marr 2.pdf")
        self.assertTrue(os.path.isfile(os.path.join(sailsheet.folder(), c["pdf"])))
        for kind in ("portrait", "token", "full"):
            stored = c["build"]["picture"][kind]
            self.assertRegex(stored, r"^pictures/ysolde-marr-%s-\d+\.png$" % kind)
            self.assertTrue(os.path.isfile(os.path.join(sailsheet.folder(), stored)))
        self.assertIn("app", c["extras"])
        # Removing takes its pictures, never the sheet.
        self.assertEqual(sailsheet.remove_files(json.dumps(c)), 3)
        self.assertTrue(os.path.isfile(os.path.join(sailsheet.folder(), c["pdf"])))

    def test_import_without_files(self):
        r = sailsheet.import_shared(self.files[2])
        self.assertTrue(r["ok"])
        self.assertEqual(self.store()[0]["pdf"], "")

    def test_refuses_what_isnt_shared(self):
        bad = os.path.join(self.home, "Downloads", "bad.omasheet")
        for text in ["nope", json.dumps({"omasheet": "character", "version": 2, "character": {"name": "X"}}),
                     json.dumps({"omasheet": "character", "version": 1, "character": {"name": ""}}), "[]"]:
            with open(bad, "w") as f:
                f.write(text)
            self.assertFalse(sailsheet.import_shared(bad)["ok"], text)
        self.assertFalse(os.path.exists(sailsheet.store_path()))

    def test_paths_and_pictures_from_elsewhere_are_dropped(self):
        doc = make_shared.shared({"name": "Øyvind Ærø", "pdf": "/etc/passwd", "id": "root",
                                  "build": {"picture": {"portrait": "../../x.png", "notes": "kept"}}}, with_files=False)
        doc["files"] = {"portrait": {"ext": "png", "data": "bm90IGEgcG5n"}}  # "not a png"
        path = os.path.join(self.home, "Downloads", "x.omasheet")
        with open(path, "w", encoding="utf-8") as f:
            json.dump(doc, f)
        r = sailsheet.import_shared(path)
        self.assertTrue(r["ok"])
        c = self.store()[0]
        self.assertEqual(c["name"], "Øyvind Ærø")
        self.assertEqual(c["id"], "oeyvind-aeroe")
        self.assertEqual(c["pdf"], "")
        self.assertEqual(c["build"]["picture"], {"notes": "kept"})

    def test_share_and_add_again(self):
        first = sailsheet.import_shared(self.files[0])
        shared = sailsheet.share_character(first["id"])
        self.assertTrue(shared["ok"] and shared["sheet"] and shared["pictures"], shared)
        self.assertTrue(shared["path"].endswith("/Ysolde Marr.omasheet"))
        with open(shared["path"], encoding="utf-8") as f:
            doc = json.load(f)
        self.assertNotIn("id", doc["character"])
        self.assertNotIn("pdf", doc["character"])
        self.assertNotIn("picture", doc["character"]["build"])
        again = sailsheet.import_shared(shared["path"])
        self.assertEqual(again["id"], "ysolde-marr-2")
        c = self.store()[1]
        self.assertEqual(c["pdf"], "Ysolde Marr 2.pdf")
        self.assertEqual(sorted(c["build"]["picture"]), ["full", "portrait", "token"])
        self.assertEqual(c["extras"], self.store()[0]["extras"])
        self.assertFalse(sailsheet.share_character("nobody")["ok"])

    def test_restore_a_backup(self):
        sailsheet.write_store('{"version": 1, "characters": [{"id": "a"}]}')
        sailsheet.back_up()
        sailsheet.write_store('{"version": 1, "characters": []}')
        found = sailsheet.backups()
        self.assertEqual(found[0]["characters"], 1)
        self.assertTrue(sailsheet.restore_backup(found[0]["name"]))
        self.assertEqual(json.loads(sailsheet.read_store())["characters"], [{"id": "a"}])
        self.assertEqual(len(sailsheet.backups()), 2, "what was there is kept too")
        self.assertFalse(sailsheet.restore_backup("../characters.json"))

    def test_write_store_refuses_non_lists(self):
        self.assertFalse(sailsheet.write_store("{}"))
        self.assertFalse(sailsheet.write_store("not json"))
        self.assertTrue(sailsheet.write_store('{"version": 1, "characters": []}'))
        self.assertEqual(sailsheet.read_store(), '{"version": 1, "characters": []}')

    def test_backups_are_kept_to_a_few(self):
        sailsheet.write_store('{"characters": []}')
        directory = os.path.join(sailsheet.folder(), "backups")
        os.makedirs(directory)
        for n in range(15):
            open(os.path.join(directory, "2020-01-01 00.00.%02d.json" % n), "w").close()
        sailsheet.back_up()
        self.assertEqual(len(os.listdir(directory)), sailsheet.KEEP_BACKUPS)



class SampleTest(unittest.TestCase):
    def test_sample_in_a_folder_of_its_own(self):
        home = tempfile.mkdtemp()
        sailsheet.set_home(home)
        mine = sailsheet.folder()
        there = sailsheet.start_sample()
        self.assertTrue(sailsheet.sample())
        self.assertNotEqual(there, mine)
        self.assertEqual(sailsheet.folder(), there)
        names = [c["name"] for c in json.loads(sailsheet.read_store())["characters"]]
        self.assertEqual(names, ["Ysolde Marr", "Brindle Underbough", "Pell"])
        self.assertEqual(sailsheet.sync("192.168.0.2", "1234")["error"], "sample")
        self.assertEqual(sailsheet.leave_sample(), mine)
        self.assertFalse(sailsheet.sample())


class PictureTest(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp()
        sailsheet.set_home(self.home)
        os.makedirs(os.path.join(self.home, "Pictures"))

    def photo(self, name, data):
        path = os.path.join(self.home, "Pictures", name)
        with open(path, "wb") as f:
            f.write(data)
        return path

    def test_places_a_photo_by_what_is_in_it(self):
        path = self.photo("Bjørn på fjeldet.jpeg", b"\xff\xd8\xff\xe0" + b"0" * 100)
        r = sailsheet.place_picture("bjoern-aeroe", "portrait", "file://" + path.replace("ø", "%C3%B8").replace("å", "%C3%A5"))
        self.assertTrue(r["ok"], r)
        self.assertRegex(r["stored"], r"^pictures/bjoern-aeroe-portrait-\d+\.jpg$")
        self.assertTrue(os.path.isfile(os.path.join(sailsheet.folder(), r["stored"])))
        self.assertTrue(sailsheet.drop_picture("bjoern-aeroe", r["stored"]))
        self.assertFalse(os.path.exists(os.path.join(sailsheet.folder(), r["stored"])))

    def test_keeps_an_upright_copy_and_then_removes_it(self):
        original = self.photo("Søren.png", b"\x89PNG\r\n\x1a\n" + b"0" * 100)
        scratch = sailsheet.upright_scratch(original)
        self.assertRegex(os.path.basename(scratch), r"^\.upright-\d+\.png$")
        self.assertRegex(os.path.basename(sailsheet.upright_scratch("/x/photo.jpeg")), r"^\.upright-\d+\.jpg$")
        with open(scratch, "wb") as f:
            f.write(b"\x89PNG\r\n\x1a\n" + b"1" * 100)
        r = sailsheet.place_picture("soeren-aesk", "portrait", scratch)
        self.assertTrue(r["ok"], r)
        self.assertFalse(os.path.exists(scratch))
        # The phone's own photo is never removed.
        r = sailsheet.place_picture("soeren-aesk", "full", original)
        self.assertTrue(r["ok"] and os.path.isfile(original), r)
        sailsheet.forget_upright(original)
        self.assertTrue(os.path.isfile(original))

    def test_cuts_a_round_token(self):
        import struct
        import zlib
        # 8x8 RGB, each row with a different filter, as encoders write them.
        w = h = 8
        pixels = [[(x * 30 % 256, y * 30 % 256, 99) for x in range(w)] for y in range(h)]
        raw, prev = b"", [0] * (w * 3)
        for y in range(h):
            line = [v for px in pixels[y] for v in px]
            kind = y % 5
            out = []
            for x, v in enumerate(line):
                left = line[x - 3] if x >= 3 else 0
                up = prev[x]
                ul = prev[x - 3] if x >= 3 else 0
                if kind == 0:
                    pred = 0
                elif kind == 1:
                    pred = left
                elif kind == 2:
                    pred = up
                elif kind == 3:
                    pred = (left + up) >> 1
                else:
                    p = left + up - ul
                    pa, pb, pc = abs(p - left), abs(p - up), abs(p - ul)
                    pred = left if pa <= pb and pa <= pc else up if pb <= pc else ul
                out.append((v - pred) & 255)
            raw += bytes([kind]) + bytes(out)
            prev = line

        def chunk(k, b):
            return struct.pack(">I", len(b)) + k + b + struct.pack(">I", zlib.crc32(k + b) & 0xffffffff)
        png = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
               + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))
        got = sailsheet.png_pixels(png)
        self.assertEqual(got[2][5][3 * 4:3 * 4 + 3], bytes(pixels[5][3]))
        square = sailsheet.token_scratch()
        with open(square, "wb") as f:
            f.write(png)
        r = sailsheet.make_token("pell", square)
        self.assertTrue(r["ok"], r)
        self.assertFalse(os.path.exists(square))
        w2, h2, rows = sailsheet.png_pixels(open(os.path.join(sailsheet.folder(), r["stored"]), "rb").read())
        self.assertEqual((w2, h2), (8, 8))
        self.assertEqual(rows[0][3], 0)          # a corner is clear
        self.assertEqual(rows[4][4 * 4 + 3], 255)  # the middle is not
        self.assertEqual(rows[4][4 * 4:4 * 4 + 3], bytes(pixels[4][4]))

    def test_refuses_what_is_not_a_picture(self):
        self.assertFalse(sailsheet.place_picture("pell", "full", self.photo("x.png", b"not a picture"))["ok"])
        self.assertFalse(sailsheet.place_picture("pell", "token", self.photo("y.png", b"\x89PNG\r\n\x1a\n"))["ok"])
        self.assertFalse(sailsheet.place_picture("../pell", "full", self.photo("z.png", b"\x89PNG\r\n\x1a\n"))["ok"])
        self.assertFalse(sailsheet.drop_picture("pell", "characters.json"))
        self.assertFalse(sailsheet.drop_picture("pell", "pictures/brindle-full-1.png"))


class PhoneSettingsTest(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp()
        sailsheet.set_home(self.home)

    def test_defaults_until_changed_and_only_known_switches(self):
        self.assertEqual(sailsheet.settings(), {"keepAwake": True, "shake": True, "buzz": True})
        self.assertFalse(sailsheet.save_setting("shake", False)["shake"])
        self.assertFalse(sailsheet.settings()["shake"])
        self.assertTrue(sailsheet.settings()["buzz"])
        # Nothing unknown, nothing of the wrong kind.
        self.assertNotIn("volume", sailsheet.save_setting("volume", 3))
        self.assertTrue(sailsheet.save_setting("buzz", "no")["buzz"])
        path = os.path.join(self.home, ".local", "share", "harbour-sailsheet", "settings.json")
        with open(path, "w") as f:
            f.write("not json")
        self.assertEqual(sailsheet.settings()["shake"], True)


if __name__ == "__main__":
    unittest.main()
