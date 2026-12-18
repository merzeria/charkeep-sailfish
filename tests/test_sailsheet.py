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
        found = sailsheet.find_shared()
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
        for kind in ("portrait", "token"):
            stored = c["build"]["picture"][kind]
            self.assertRegex(stored, r"^pictures/ysolde-marr-%s-\d+\.png$" % kind)
            self.assertTrue(os.path.isfile(os.path.join(sailsheet.folder(), stored)))
        self.assertIn("app", c["extras"])
        # Removing takes its pictures, never the sheet.
        self.assertEqual(sailsheet.remove_files(json.dumps(c)), 2)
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
        self.assertEqual(c["id"], "yvind-r")
        self.assertEqual(c["pdf"], "")
        self.assertEqual(c["build"]["picture"], {"notes": "kept"})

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


if __name__ == "__main__":
    unittest.main()
