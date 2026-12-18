import copy
import hashlib
import http.server
import json
import os
import sys
import tempfile
import threading
import unittest
import urllib.parse

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "python"))
import phonesync  # noqa: E402
import sailsheet  # noqa: E402
from phonesync import ABSENT, NOBASE, merge, merge_lists  # noqa: E402


def hollis(**changes):
    c = {"id": "hollis", "name": "Hollis", "className": "Fighter", "level": 3, "pdf": "Hollis.pdf",
         "hp": {"max": 30, "current": 30, "temp": 0},
         "build": {"picture": {"token": "pictures/hollis-token-1.png"}, "notes": "PC"},
         "extras": {"table": {"used": {"Second Wind": 1}}, "app": {"level": 3}},
         "equipment": {"coins": {"gp": 10}, "weapons": [{"name": "Pistol"}]}}
    for k, v in changes.items():
        c[k] = v
    return c


class MergeTest(unittest.TestCase):
    def test_one_side_changed_wins(self):
        base = {"a": 1, "b": {"x": 1, "y": 2}}
        self.assertEqual(merge(base, {"a": 2, "b": {"x": 1, "y": 2}}, base), {"a": 2, "b": {"x": 1, "y": 2}})
        self.assertEqual(merge(base, base, {"a": 1, "b": {"x": 5, "y": 2}}), {"a": 1, "b": {"x": 5, "y": 2}})
        # Different parts changed on each side: both kept.
        self.assertEqual(merge(base, {"a": 2, "b": {"x": 1, "y": 2}}, {"a": 1, "b": {"x": 1, "y": 9}}),
                         {"a": 2, "b": {"x": 1, "y": 9}})

    def test_added_and_removed_keys(self):
        base = {"a": 1, "gone": True}
        self.assertEqual(merge(base, {"a": 1, "gone": True, "new": 3}, {"a": 1}), {"a": 1, "new": 3})

    def test_both_changed_goes_by_who_owns_it(self):
        base = hollis()
        phone = hollis(hp={"max": 30, "current": 12, "temp": 0}, level=4)
        pc = hollis(hp={"max": 38, "current": 38, "temp": 0}, level=5)
        out = merge(base, phone, pc)
        self.assertEqual(out["hp"], {"max": 38, "current": 12, "temp": 0})  # each part from the side that changed it
        self.assertEqual(out["level"], 5)  # the computer's
        # The same hit point changed on both sides: the table's.
        phone2 = hollis(hp={"max": 30, "current": 12, "temp": 0})
        pc2 = hollis(hp={"max": 30, "current": 20, "temp": 0})
        self.assertEqual(merge(base, phone2, pc2)["hp"]["current"], 12)
        phone["extras"] = {"table": {"used": {"Second Wind": 0}}, "app": {"level": 4}}
        pc["extras"] = {"table": {"used": {"Second Wind": 1, "Action Surge": 1}}, "app": {"level": 5}}
        out = merge(base, phone, pc)
        self.assertEqual(out["extras"]["table"]["used"], {"Second Wind": 0, "Action Surge": 1})
        self.assertEqual(out["extras"]["app"], {"level": 5})

    def test_first_sync_has_no_base(self):
        phone = hollis(hp={"max": 30, "current": 5, "temp": 0}, build=None, pdf="Hollis 2.pdf")
        pc = hollis()
        out = merge(NOBASE, phone, pc)
        self.assertEqual(out["hp"]["current"], 5)
        self.assertEqual(out["build"], pc["build"])
        self.assertEqual(out["pdf"], "Hollis.pdf")

    def test_lists(self):
        base = {"hollis": hollis(), "mira": {"id": "mira", "name": "Mira"}, "tove": {"id": "tove", "name": "Tove"}}
        phone = [hollis(), {"id": "tove", "name": "Tove", "hp": {"current": 1}}, {"id": "wren", "name": "Wren"}]
        pc = [{"id": "mira", "name": "Mira"}, hollis(level=4), {"id": "ash", "name": "Ash"}]
        out = merge_lists(base, phone, pc)
        # Mira removed on the phone, unchanged on the computer: gone. Tove
        # removed on the computer but changed on the phone: kept. New ones
        # on each side come along, the computer's order first.
        self.assertEqual([c["id"] for c in out], ["hollis", "ash", "tove", "wren"])
        self.assertEqual(out[0]["level"], 4)
        self.assertEqual(merge_lists(None, [hollis()], []), [hollis()])

    def test_files_named(self):
        self.assertEqual(phonesync.files_of([hollis(), {"id": "x", "pdf": "/abs/elsewhere.pdf",
                                                        "build": {"picture": {"full": "../../etc"}}}]),
                         ["Hollis.pdf", "pictures/hollis-token-1.png"])


class FakeComputer(object):
    """Omasheet's sync server as src/syncserver.cpp answers, on a folder."""

    def __init__(self, folder, code="123456"):
        self.folder, self.code, self.done, self.changed_once = folder, code, 0, None
        outer = self

        class Handler(http.server.BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass

            def reply(self, status, body, kind="application/json"):
                body = body if isinstance(body, bytes) else json.dumps(body).encode()
                self.send_response(status)
                self.send_header("Content-Type", kind)
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

            def route(self, method):
                if self.headers.get("X-Omasheet-Code") != outer.code:
                    return self.reply(403, {"ok": False})
                url = urllib.parse.urlparse(self.path)
                q = dict(urllib.parse.parse_qsl(url.query))
                body = self.rfile.read(int(self.headers.get("Content-Length") or 0))
                store = os.path.join(outer.folder, "characters.json")
                if url.path == "/omasheet/store" and method == "GET":
                    return self.reply(200, {"ok": True, "store": outer.read(store).decode(), "hash": outer.hash(),
                                            "have": outer.have()})
                if url.path == "/omasheet/store" and method == "PUT":
                    if outer.changed_once:
                        outer.changed_once()
                        outer.changed_once = None
                    if q.get("base") != outer.hash():
                        return self.reply(409, {"ok": False})
                    with open(store, "wb") as f:
                        f.write(body)
                    return self.reply(200, {"ok": True})
                if url.path == "/omasheet/file":
                    path = os.path.join(outer.folder, q["path"])
                    if method == "GET":
                        return self.reply(200, outer.read(path), "application/octet-stream") if os.path.exists(path) \
                            else self.reply(404, {"ok": False})
                    if os.path.exists(path):
                        return self.reply(409, {"ok": False})
                    os.makedirs(os.path.dirname(path), exist_ok=True)
                    with open(path, "wb") as f:
                        f.write(body)
                    return self.reply(200, {"ok": True})
                if url.path == "/omasheet/done":
                    outer.done += 1
                    return self.reply(200, {"ok": True})
                return self.reply(404, {"ok": False})

            def do_GET(self):
                self.route("GET")

            def do_PUT(self):
                self.route("PUT")

            def do_POST(self):
                self.route("POST")

        self.server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.host = "127.0.0.1:%d" % self.server.server_port

    def read(self, path):
        try:
            with open(path, "rb") as f:
                return f.read()
        except OSError:
            return b""

    def hash(self):
        return hashlib.sha256(self.read(os.path.join(self.folder, "characters.json"))).hexdigest()

    def have(self):
        out = [n for n in os.listdir(self.folder) if n.endswith(".pdf")]
        pictures = os.path.join(self.folder, "pictures")
        if os.path.isdir(pictures):
            out += ["pictures/" + n for n in os.listdir(pictures)]
        return out

    def write_list(self, characters):
        with open(os.path.join(self.folder, "characters.json"), "w") as f:
            json.dump({"version": 1, "characters": characters, "theirs": "kept"}, f)

    def characters(self):
        return json.loads(self.read(os.path.join(self.folder, "characters.json")))["characters"]


class SyncTest(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp()
        sailsheet.set_home(self.home)
        self.pc_folder = tempfile.mkdtemp()
        self.pc = FakeComputer(self.pc_folder)
        os.makedirs(os.path.join(self.pc_folder, "pictures"))
        with open(os.path.join(self.pc_folder, "Hollis.pdf"), "wb") as f:
            f.write(b"%PDF-1.4 hollis")
        with open(os.path.join(self.pc_folder, "pictures", "hollis-token-1.png"), "wb") as f:
            f.write(b"\x89PNG token")
        self.pc.write_list([hollis()])

    def tearDown(self):
        self.pc.server.shutdown()

    def phone(self):
        return json.loads(sailsheet.read_store() or '{"characters": []}')["characters"]

    def write_phone(self, characters):
        sailsheet.write_store(json.dumps({"version": 1, "characters": characters}))

    def test_first_sync_brings_the_computers_characters_and_files(self):
        r = sailsheet.sync(self.pc.host, "123456")
        self.assertTrue(r["ok"], r)
        self.assertEqual(r["added"], ["Hollis"])
        self.assertEqual(r["fetched"], 2)
        self.assertEqual(self.phone(), [hollis()])
        self.assertTrue(os.path.isfile(os.path.join(sailsheet.folder(), "pictures", "hollis-token-1.png")))
        self.assertEqual(sailsheet.last_host(), self.pc.host)
        self.assertEqual(self.pc.done, 1)

    def test_changes_go_both_ways(self):
        sailsheet.sync(self.pc.host, "123456")
        # At the table: damage and a used resource. On the computer: a level-up.
        mine = self.phone()
        mine[0]["hp"]["current"] = 9
        mine[0]["extras"]["table"]["used"]["Second Wind"] = 0
        wren = {"id": "wren", "name": "Wren", "pdf": "Wren.pdf"}
        with open(os.path.join(sailsheet.folder(), "Wren.pdf"), "wb") as f:
            f.write(b"%PDF-1.4 wren")
        self.write_phone(mine + [wren])
        pc = self.pc.characters()
        pc[0]["level"] = 4
        pc[0]["hp"]["max"] = 38
        self.pc.write_list(pc)

        r = sailsheet.sync(self.pc.host, "123456")
        self.assertTrue(r["ok"], r)
        self.assertEqual(r["sent"], 1)
        self.assertEqual(r["updated"], ["Hollis", "Wren"])
        both = [self.phone(), self.pc.characters()]
        self.assertEqual(both[0], both[1])
        h = both[0][0]
        self.assertEqual((h["level"], h["hp"]["max"], h["hp"]["current"]), (4, 38, 9))
        self.assertEqual(h["extras"]["table"]["used"]["Second Wind"], 0)
        self.assertEqual(both[0][1]["name"], "Wren")
        self.assertTrue(os.path.isfile(os.path.join(self.pc_folder, "Wren.pdf")))
        # The computer's own keys at the top of the list stay.
        with open(os.path.join(self.pc_folder, "characters.json")) as f:
            self.assertEqual(json.load(f)["theirs"], "kept")

    def test_a_list_changed_meanwhile_is_merged_again(self):
        sailsheet.sync(self.pc.host, "123456")
        mine = self.phone()
        mine[0]["hp"]["current"] = 3
        self.write_phone(mine)

        def meanwhile():
            pc = self.pc.characters()
            pc[0]["className"] = "Fighter (Gunslinger)"
            self.pc.write_list(pc)
        self.pc.changed_once = meanwhile
        r = sailsheet.sync(self.pc.host, "123456")
        self.assertTrue(r["ok"], r)
        h = self.pc.characters()[0]
        self.assertEqual((h["className"], h["hp"]["current"]), ("Fighter (Gunslinger)", 3))

    def test_wrong_code_or_no_computer_changes_nothing(self):
        self.write_phone([{"id": "wren", "name": "Wren"}])
        before = sailsheet.read_store()
        self.assertEqual(sailsheet.sync(self.pc.host, "000000")["error"], "code")
        self.assertEqual(sailsheet.sync("127.0.0.1:1", "123456")["error"], "unreachable")
        self.assertEqual(sailsheet.sync("bad host!", "123456")["error"], "address")
        self.assertEqual(sailsheet.read_store(), before)
        self.assertEqual(self.pc.characters(), [hollis()])

    def test_removed_on_the_computer_goes_from_the_phone(self):
        sailsheet.sync(self.pc.host, "123456")
        self.pc.write_list([])
        r = sailsheet.sync(self.pc.host, "123456")
        self.assertEqual(r["removed"], ["Hollis"])
        self.assertEqual(self.phone(), [])


if __name__ == "__main__":
    unittest.main()
