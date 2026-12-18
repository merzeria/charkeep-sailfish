"""python/rules.py: the Omasheet app's rules engine and builder, ported.
The numbers themselves are checked against the app's C++ by fuzzing (see
the README); these are the builder's steps and what it makes."""
import json
import os
import random
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "python"))
import rules  # noqa: E402


def fresh(**choices):
    b = rules.Builder()
    b.start()
    for key in ("rules", "name", "className", "species", "background"):
        if key in choices:
            b.set(key, choices[key])
    return b


class Numbers(unittest.TestCase):
    def test_a_plain_fighter(self):
        c = {"name": "Pell", "className": "Fighter", "level": 5, "rules": "2024",
             "build": {"abilities": {"str": 16, "dex": 12, "con": 14}, "saves": ["str", "con"], "skills": ["athletics"],
                       "styles": ["Dueling"]},
             "equipment": {"armor": {"name": "Chain Mail"}, "shield": {}, "weapons": [{"name": "Longsword", "magic": 1}]}}
        d = rules.derive(c)
        self.assertEqual(d["prof"], 3)
        self.assertEqual(d["ac"], 18)
        self.assertEqual(d["saves"]["str"]["value"], 6)
        self.assertEqual(d["skills"]["athletics"]["value"], 6)
        sword = d["attacks"][0]
        self.assertEqual((sword["name"], sword["bonus"], sword["damage"]), ("Longsword +1", "+7", "1d8+6 slashing"))
        self.assertEqual(d["resources"][0]["name"], "Second Wind")
        app = rules.for_plugin(d)
        self.assertEqual((app["level"], app["ac"], app["weapons"][0]["atk"]), (5, 18, 7))

    def test_multiclass_slots(self):
        c = {"name": "Brindle", "className": "Paladin", "level": 6, "rules": "2014",
             "build": {"classes": [{"name": "Paladin", "level": 4}, {"name": "Sorcerer", "level": 2}]}}
        slots = rules.spell_slots(c)["slots"]
        # Half of 4 plus 2: a 4th-level caster's slots.
        self.assertEqual([s["max"] for s in slots], [4, 3])
        self.assertEqual(rules.class_text(c), "Paladin 4 / Sorcerer 2")

    def test_numbers_answers_json(self):
        text = rules.numbers(json.dumps({"name": "X", "className": "Wizard", "level": 3}))
        self.assertEqual(json.loads(text)["spellDc"], 10)
        self.assertEqual(rules.numbers("not json"), "")


class Building(unittest.TestCase):
    def test_steps_follow_the_choices(self):
        b = fresh(name="Wren", className="Wizard", rules="2014")
        self.assertEqual(b.steps(), ["basics", "species", "background", "abilities", "skills", "equipment", "review"])
        b.set("species", "Human (Variant)") if any(s["name"] == "Human (Variant)" for s in b.species()) else None
        b.take_plan("Wizard", "2014", {"spellList": "wizard", "spellMax": 1})
        b.take_spells("Wizard", "2014", [{"name": "Shield", "level": 1}])
        self.assertIn("spells", b.steps())
        b.take_spells("Cleric", "2014", [])
        self.assertTrue(b.spells, "an answer for another class is ignored")

    def test_point_buy_keeps_to_27(self):
        b = fresh(name="Pell", className="Rogue")
        b.set("method", "pointbuy")
        for _ in range(10):
            b.change_score("dex", 1)
        for _ in range(10):
            b.change_score("con", 1)
        for _ in range(10):
            b.change_score("wis", 1)
        self.assertEqual((b.draft["base"]["dex"], b.draft["base"]["con"]), (15, 15))
        self.assertEqual((b.draft["base"]["wis"], b.points_left()), (15, 0))
        b.change_score("int", 1)
        self.assertEqual((b.draft["base"]["int"], b.points_left()), (8, 0), "nothing left to spend")

    def test_the_array_swaps(self):
        b = fresh(name="Pell", className="Rogue")
        b.change_score("cha", 1)
        self.assertEqual((b.draft["base"]["cha"], b.draft["base"]["wis"]), (10, 8))
        b.change_score("str", 1)
        self.assertEqual(b.draft["base"]["str"], 15, "the highest can't go higher")

    def test_a_roll_stands(self):
        b = fresh(name="Pell", className="Rogue")
        b.roll(random.Random(4))
        first = list(b.draft["rolled"])
        b.roll(random.Random(5))
        self.assertEqual(b.draft["rolled"], first)
        self.assertTrue(all(3 <= n <= 18 for n in first))
        self.assertEqual(sorted(b.draft["base"].values()), sorted(first))

    def test_a_2014_species_raises_its_own(self):
        b = fresh(name="Pell", className="Fighter", rules="2014", species="Dwarf (Mountain)")
        rule = b.bonus_rule()
        self.assertEqual(rule["fixed"], {"con": 2, "str": 2})
        self.assertEqual(rule["patterns"], [])
        self.assertEqual(b.scores()["str"]["score"], 17)

    def test_increases_take_a_shape(self):
        b = fresh(name="Pell", className="Fighter", background="Soldier")
        for ab in ("str", "str", "str"):
            b.change_bonus(ab, 1)
        self.assertEqual(b.draft["bonuses"], {"str": 2})
        b.change_bonus("wis", 1)
        self.assertEqual(b.draft["bonuses"], {"str": 2}, "Wisdom isn't the Soldier's")
        b.change_bonus("dex", 1)
        b.change_bonus("con", 1)
        self.assertEqual(b.draft["bonuses"], {"str": 2, "dex": 1})
        self.assertTrue(b.bonus_rule()["valid"])

    def test_a_background_of_ones_own(self):
        b = fresh(name="Pell", className="Fighter", background="custom")
        b.set("backgroundName", "Haunted One")
        asked = b.look_up("background")
        self.assertEqual(asked, "Haunted One")
        self.assertEqual(b.lookups["background"], "searching")
        b.take_entry("background", asked, None, "wiki-unavailable")
        self.assertEqual(b.lookups["background"], "offline")
        rule = b.skill_rule()
        self.assertEqual(rule["extraCount"], 2, "two skills of any kind")
        self.assertIn("arcana", rule["extraList"])

    def test_one_found_on_the_wiki(self):
        b = fresh(name="Pell", className="Fighter", rules="2014")
        ref = b.pick_entry("species", {"name": "Giff", "from": "fandom", "ref": "Giff (Race)"})
        self.assertEqual(ref, "fandom:Giff (Race)")
        b.take_entry("species", "fandom:Other", {"name": "Wrong"})
        self.assertEqual(b.lookups["species"], "searching", "an old answer is ignored")
        b.take_entry("species", ref, {"name": "Giff", "speed": 30, "size": "Medium", "bonus": {"str": 2, "con": 1},
                                      "weapons": ["firearms"], "hpPerLevel": 0, "ignoresLoading": True,
                                      "url": "https://dnd-5e.fandom.com/wiki/Giff_(Race)"})
        self.assertEqual(b.lookups["species"], "found")
        self.assertEqual(b.scores()["str"]["bonus"], 2)
        made = b.character()
        self.assertEqual(made["build"]["species"], "Giff")
        self.assertEqual(made["build"]["weapons"], ["firearms"])
        self.assertTrue(made["build"]["ignoresLoading"])
        self.assertEqual(made["build"]["sources"]["species"], "https://dnd-5e.fandom.com/wiki/Giff_(Race)")
        self.assertEqual(b.pick_entry("species", {"name": "X", "from": "elsewhere", "ref": "x"}), "")

    def test_skills_fit_their_slots(self):
        b = fresh(name="Pell", className="Fighter", background="Soldier")
        rule = b.skill_rule()
        self.assertEqual(rule["fixed"], ["athletics", "intimidation"])
        self.assertNotIn("athletics", rule["classList"])
        for skill in ("perception", "survival", "history", "arcana"):
            b.toggle_skill(skill)
        self.assertEqual(b.draft["skills"], ["perception", "survival"])
        b.toggle_skill("perception")
        self.assertEqual(b.draft["skills"], ["survival"])

    def test_made_at_a_higher_level(self):
        b = fresh(name="Bjørn Ærø", className="Cleric", species="Human", background="Acolyte")
        b.set("milestone", False)
        b.set("startLevel", 5)
        b.toggle_spell({"name": "Guidance", "level": 0, "time": "1 action"})
        made = b.create(["bjoern-aeroe"])
        self.assertEqual(made["id"], "bjoern-aeroe-2")
        self.assertEqual((made["level"], made["sheetLevel"], made["xp"]), (5, 1, 6500))
        self.assertEqual(made["extras"]["app"]["level"], 1)
        self.assertEqual(made["hp"]["temp"], 0)
        self.assertEqual(made["stats"]["spellDc"], made["extras"]["app"]["spellDc"])
        self.assertEqual(made["build"]["feats"], ["Magic Initiate (Cleric)"])
        self.assertEqual(made["equipment"]["coins"]["gp"] > 0, True)
        self.assertFalse(b.active)
        self.assertIsNone(b.create([]))

    def test_ids_like_the_app(self):
        self.assertEqual(rules.make_id("Zoë Ångström", set()), "zoe-aangstrom")
        self.assertEqual(rules.make_id("Søren Æsk", set()), "soeren-aesk")
        self.assertEqual(rules.make_id("!!!", set()), "character")

    def test_one_call_from_the_page(self):
        view = rules.build("start")
        self.assertTrue(view["active"])
        view = rules.build("set", "name", "Hollis")
        view = rules.build("set", "className", "Bard")
        self.assertTrue(view["canGoOn"])
        self.assertEqual(view["classGold"] > 0, True)
        view = rules.build("look_up", "species")
        self.assertEqual(view["ask"], "")
        self.assertFalse(rules.build("cancel")["active"])
        self.assertEqual(rules.create([]), "")


if __name__ == "__main__":
    unittest.main()
