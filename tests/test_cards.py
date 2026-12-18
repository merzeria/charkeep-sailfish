import json
import os
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "python"))
import sailsheet  # noqa: E402,F401  (puts the bundled pypdf on the path)
import cards  # noqa: E402
import rules  # noqa: E402
from pypdf import PdfReader  # noqa: E402

SAMPLE = os.path.join(HERE, "..", "python", "sample", "characters.json")


def sample(n):
    with open(SAMPLE, encoding="utf-8") as f:
        c = json.load(f)["characters"][n]
    c.setdefault("extras", {})["app"] = rules.for_plugin(rules.derive(c))
    return c


class CharacterCard(unittest.TestCase):
    def test_a_card_reads_as_the_app_writes_it(self):
        folder = tempfile.mkdtemp()
        c = sample(0)
        c["name"] = "Søren Æsk"
        c["extras"]["traits"] = [{"name": "Ærlig"}]
        r = cards.character_card(json.dumps(c), {"eyes": "Grå", "weight": "150"}, [], "", folder)
        self.assertTrue(r["ok"], r)
        self.assertEqual(os.path.basename(r["path"]), "Søren Æsk card.pdf")
        text = PdfReader(r["path"]).pages[0].extract_text()
        for expected in ("Søren Æsk", "Fighter 1", "Armor Class", "16", "Greatsword", "2d6+3 slashing", "Grå", "150 lb.", "Ærlig", "SÆ"):
            self.assertIn(expected, text)
        # Never over the first.
        again = cards.character_card(json.dumps(c), {}, [], "", folder)
        self.assertEqual(os.path.basename(again["path"]), "Søren Æsk card 2.pdf")

    def test_card_data_leaves_out_hidden_and_bookkeeping(self):
        c = sample(0)
        c["pdf"] = "x.pdf"
        c["extras"]["hiddenFeatures"] = ["Second Wind"]
        sections = [{"title": "Fighter Features", "features": [{"name": "Second Wind"}, {"name": "Fighting Style"}, {"name": "Languages"}]}]
        card = cards.card_data(c, {}, sections)
        self.assertEqual(card["features"], [{"title": "Fighter", "names": ["Fighting Style"]}])


class SpellCards(unittest.TestCase):
    def test_long_spells_go_on_over_the_next_card(self):
        folder = tempfile.mkdtemp()
        texts = {"shield": {"kind": "1st-level abjuration", "time": "1 reaction, which you take when you are hit",
                            "components": "V, S, M (a bit of glass)", "text": "A barrier. " * 300}}
        r = cards.spell_cards(json.dumps(sample(1)), [{"name": "Shield", "level": 1}, {"name": "Fire Bolt", "level": 0}],
                              texts, folder)
        self.assertTrue(r["ok"], r)
        self.assertEqual(r["spells"], 2)
        self.assertGreater(r["count"], 3)
        text = PdfReader(r["path"]).pages[0].extract_text()
        for expected in ("Fire Bolt", "Shield, continued", "1 reaction, which you take", "Material: A", "Not found on the wiki"):
            self.assertIn(expected, text)
        merged = cards.merge_spells(sample(1), [{"name": "Shield", "level": 1}], texts)[0]
        self.assertEqual((merged["time"], merged["components"]), ("1 reaction", "V, S, M"))

    def test_widths_measure_as_helvetica(self):
        self.assertAlmostEqual(cards.width("AW", 10), 6.67 + 9.44, places=2)
        self.assertEqual(cards.wrapped("one two three", 10, 40), ["one two", "three"])
        self.assertTrue(cards.elided("Brindle Underbough", 10, 30).endswith("…"))


if __name__ == "__main__":
    unittest.main()
