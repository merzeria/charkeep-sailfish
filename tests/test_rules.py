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

    def test_three_rolls_each_replacing_the_last(self):
        b = fresh(name="Pell", className="Rogue")
        self.assertEqual(b.view()["rollsLeft"], 3)
        rolls = []
        for seed in (4, 5, 6, 7):
            b.roll(random.Random(seed))
            rolls.append(list(b.draft["rolled"]))
            self.assertEqual(sorted(b.draft["base"].values()), sorted(rolls[-1]), "the scores are the latest roll")
        self.assertEqual(len({tuple(r) for r in rolls[:3]}), 3, "each roll new")
        self.assertEqual(rolls[3], rolls[2], "a fourth roll isn't allowed")
        self.assertEqual(b.view()["rollsLeft"], 0)
        self.assertTrue(all(3 <= n <= 18 for r in rolls for n in r))
        # A draft from before rerolls counts its roll as one.
        b.draft.pop("rolls")
        self.assertEqual(b.view()["rollsLeft"], 2)

    def test_scores_rolled_at_the_table_are_typed_in(self):
        b = fresh(name="Pell", className="Rogue")
        b.set("method", "manual")
        self.assertEqual(set(b.draft["base"].values()), {10})
        b.set_score("str", "17")
        b.set_score("dex", 25)
        b.set_score("con", 1)
        b.set_score("int", "ten")
        b.change_score("wis", 1)
        b.change_score("cha", -1)
        base = [b.draft["base"][ab] for ab in rules.ABILITIES]
        self.assertEqual(base, [17, 18, 3, 10, 11, 9], "typed, kept within 3 to 18, and nudged by one")
        self.assertTrue(b.can_go_on())
        b.set("method", "array")
        b.set_score("str", 4)
        self.assertEqual(b.draft["base"]["str"], 15, "typing is only for one's own rolls")

    def test_a_tie_never_swallows_a_press(self):
        b = fresh(name="Pell", className="Rogue")
        b.draft["method"] = "roll"
        b.draft["rolled"] = [13, 15, 13, 10, 12, 8]
        b.reset_scores()
        base = lambda: [b.draft["base"][ab] for ab in rules.ABILITIES]
        b.change_score("str", -1)
        self.assertEqual(base(), [12, 15, 13, 10, 13, 8], "13 trades with the 12, past Constitution's 13")
        b.change_score("con", 1)
        self.assertEqual(base(), [12, 13, 15, 10, 13, 8])
        b.change_score("con", 1)
        self.assertEqual(base(), [12, 13, 15, 10, 13, 8], "the highest can't go higher")
        b.change_score("cha", -1)
        self.assertEqual(base(), [12, 13, 15, 10, 13, 8], "the lowest can't go lower")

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


def fighter():
    return {"id": "pell", "name": "Pell", "className": "Fighter", "level": 4, "sheetLevel": 4, "rules": "2024", "pdf": "",
            "hp": {"max": 36, "current": 30, "temp": 0},
            "build": {"abilities": {"str": 16, "dex": 14, "con": 14}, "saves": ["str", "con"], "skills": ["athletics"]},
            "equipment": {"weapons": [{"name": "Longsword", "magic": 0}]}}


class Editing(unittest.TestCase):
    def edit(self, c, action, *args):
        r = rules.edit(json.dumps(c), action, *args)
        return r["character"] if r["ok"] else r["error"]

    def test_armor_and_shield_change_the_numbers(self):
        c = self.edit(fighter(), "add_equipment", {"kind": "armor", "name": "chain mail"})
        self.assertEqual(c["equipment"]["armor"], {"name": "Chain Mail", "magic": 0})
        self.assertEqual((c["extras"]["app"]["ac"], c["stats"]["ac"]), (16, 16))
        c = self.edit(c, "add_equipment", {"kind": "shield"})
        self.assertEqual(c["extras"]["app"]["ac"], 18)
        self.assertEqual(self.edit(c, "add_equipment", {"kind": "shield"}), "", "one shield")
        c = self.edit(c, "change_equipment", "armor", 0, "magic", 1)
        self.assertEqual(c["extras"]["app"]["ac"], 19)
        c = self.edit(c, "change_equipment", "shield", 0, "remove")
        self.assertEqual(c["extras"]["app"]["ac"], 17)
        c = self.edit(c, "change_bonus", "ac", 2)
        self.assertEqual(c["extras"]["app"]["ac"], 19)

    def test_weapons(self):
        c = self.edit(fighter(), "add_equipment", {"kind": "weapon", "name": "Longsword"})
        self.assertEqual(c["equipment"]["weapons"], [{"name": "Longsword", "magic": 0, "qty": 2}])
        c = self.edit(c, "change_equipment", "weapon", 0, "magic", 2)
        self.assertEqual(c["extras"]["app"]["weapons"][0]["name"], "Longsword +2")
        self.assertEqual(c["extras"]["app"]["weapons"][0]["atk"], 3 + 2 + 2)
        c = self.edit(c, "change_equipment", "weapon", 0, "proficient")
        self.assertEqual(c["extras"]["app"]["weapons"][0]["atk"], 3 + 2)
        c = self.edit(c, "change_equipment", "weapon", 0, "mastery")
        self.assertEqual(c["build"]["masteries"], [{"weapon": "Longsword", "mastery": "Sap"}])
        c = self.edit(c, "change_equipment", "weapon", 0, "remove")
        c = self.edit(c, "change_equipment", "weapon", 0, "remove")
        self.assertEqual(c["equipment"]["weapons"], [])
        self.assertEqual(c["equipment"]["dropped"], ["Longsword"])
        self.assertEqual(self.edit(c, "add_equipment", {"kind": "weapon", "name": "Laser Sword"}), "")
        own = self.edit(c, "add_equipment", {"kind": "weapon", "name": "Hook", "custom": {"damage": "1D6", "type": "Piercing",
                                                                                         "properties": ["light"]}})
        self.assertEqual(own["equipment"]["weapons"][0]["custom"]["damage"], "1d6")
        back = self.edit(c, "add_equipment", {"kind": "weapon", "name": "longsword"})
        self.assertNotIn("dropped", back["equipment"], "carried again")
        self.assertEqual(self.edit(c, "add_equipment", {"kind": "weapon", "name": "Hook", "custom": {"damage": "lots"}}), "damage")

    def test_magic_items_and_attunement(self):
        c = fighter()
        for name in ("Cloak of Protection", "Ring of Protection", "Amulet of Health", "Belt of Giant Strength"):
            c = self.edit(c, "add_equipment", {"kind": "magic", "name": name})
        self.assertEqual(c["extras"]["app"]["ac"], 12, "not attuned yet")
        for n in range(3):
            c = self.edit(c, "change_equipment", "magic", n, "attune")
        self.assertEqual(c["extras"]["app"]["ac"], 14)
        self.assertEqual(c["extras"]["app"]["abilities"]["con"]["score"], 19)
        self.assertEqual(self.edit(c, "change_equipment", "magic", 3, "attune"), "attunement-full")
        wiki = self.edit(c, "add_equipment", {"kind": "magic", "name": "Odd Charm", "wiki": {
            "attunement": False, "effect": {"ac": 9}, "url": "https://example.com/x", "rarity": "rare"}})
        item = wiki["equipment"]["magic"][-1]
        self.assertEqual((item["effect"], item["rarity"], "url" in item), ({"ac": 3}, "rare", False))

    def test_bonuses_feats_and_proficiencies(self):
        c = self.edit(fighter(), "change_bonus", "initiative", 2)
        self.assertEqual(c["extras"]["bonuses"], {"initiative": 2})
        c = self.edit(c, "change_bonus", "speed", 2)
        self.assertEqual(c["extras"]["bonuses"]["speed"], 10)
        c = self.edit(c, "change_bonus", "hp", 3)
        self.assertEqual(c["hp"], {"max": 39, "current": 33, "temp": 0})
        c = self.edit(c, "add_extra", {"kind": "feat", "name": "Tough"})
        self.assertEqual(c["hp"]["max"], 39 + 8, "Tough: 2 a level")
        c = self.edit(c, "remove_extra", "feat", 0)
        self.assertEqual(c["hp"]["max"], 39)
        c = self.edit(c, "add_extra", {"kind": "skill", "name": "stealth"})
        self.assertEqual(c["extras"]["app"]["skills"]["stealth"]["value"], 2 + 2)
        self.assertEqual(self.edit(c, "add_extra", {"kind": "skill", "name": "stealth"}), "exists")
        self.assertEqual(self.edit(c, "add_extra", {"kind": "skill", "name": "flying"}), "")
        c = self.edit(c, "add_extra", {"kind": "language", "name": "Elvish"})
        c = self.edit(c, "remove_extra", "skill", 0)
        self.assertEqual(c["extras"]["profs"], [{"type": "language", "name": "Elvish"}])

    def test_styles_traits_resources_spells(self):
        c = self.edit(fighter(), "toggle_style", "Dueling")
        self.assertEqual(c["extras"]["app"]["weapons"][0]["damage"], "1d8+5 slashing")
        self.assertEqual(c["build"]["styles"], ["Dueling"])
        c = self.edit(c, "toggle_style", "Dueling")
        self.assertEqual(c["build"]["styles"], [])
        c = self.edit(c, "save_feature", -1, {"name": "Lucky", "uses": "3 a day", "text": "Reroll.\n\n\n\nAgain."})
        self.assertEqual(c["extras"]["traits"], [{"name": "Lucky", "text": "Reroll.\n\nAgain.", "uses": "3 a day"}])
        c = self.edit(c, "save_feature", 0, {"name": "Lucky", "text": "Better"})
        self.assertEqual(c["extras"]["traits"][0]["text"], "Better")
        self.assertEqual(self.edit(c, "add_resource", "Second Wind", 0, ""), "exists")
        self.assertEqual(self.edit(c, "add_resource", "Luck", 0, ""), "max")
        c = self.edit(c, "add_resource", "Luck", 3, "short")
        c = self.edit(c, "add_resource", "rage", 0, "")
        self.assertEqual(c["extras"]["table"]["custom"], [{"name": "Luck", "max": 3, "recharge": "short"}, {"name": "Rage"}])
        self.assertEqual(rules.resource_for(json.dumps(c), "rage")["max"], 3)
        c = self.edit(c, "remove_resource", "Luck")
        self.assertEqual(c["extras"]["table"]["custom"], [{"name": "Rage"}])
        c = self.edit(c, "add_spell", {"name": "Shield", "level": 1, "classes": ["Wizard"], "school": "Abjuration"})
        self.assertEqual(self.edit(c, "add_spell", {"name": "shield"}), "exists")
        c["extras"]["spellbook"]["prepared"] = ["Shield"]
        c = self.edit(c, "remove_spell", 0)
        self.assertEqual(c["extras"]["spellbook"], {"own": [], "prepared": []})

    def test_a_sheet_keeps_its_own_stats(self):
        c = fighter()
        c["pdf"] = "Pell.pdf"
        c["stats"] = {"ac": 99}
        c = self.edit(c, "change_bonus", "attack", 1)
        self.assertEqual(c["stats"], {"ac": 99})
        self.assertEqual(self.edit(c, "change_bonus", "hp", 1), "", "a sheet's maximum is the sheet's")



class Hiding(unittest.TestCase):
    def test_hide_and_show_a_feature(self):
        c = {"name": "Pell", "className": "Cleric", "level": 1, "rules": "2014", "pdf": "Pell.pdf", "stats": {}}
        r = rules.edit(json.dumps(c), "hide_feature", "  Channel   Divinity ", True)
        self.assertTrue(r["ok"], r)
        self.assertEqual(r["character"]["extras"]["hiddenFeatures"], ["Channel Divinity"])
        self.assertFalse(rules.edit(json.dumps(r["character"]), "hide_feature", "Channel Divinity", True)["ok"])
        back = rules.edit(json.dumps(r["character"]), "hide_feature", "Channel Divinity", False)
        self.assertEqual(back["character"]["extras"]["hiddenFeatures"], [])


class Prompts(unittest.TestCase):
    def test_prompts_as_the_app_writes_them(self):
        c = {"name": "Bjørn Ærø", "className": "Fighter", "level": 3, "rules": "2014", "pdf": "x.pdf",
             "subclass": {"name": "Gunslinger"},
             "equipment": {"armor": {"name": "Studded Leather"}, "shield": {"magic": 0},
                           "weapons": [{"name": "Pistol"}, {"name": "Pistol"}, {"name": "Dagger"}]},
             "build": {"picture": {"notes": "  Missing his  left ear", "style": "Ink sketch."}}}
        r = rules.picture_prompts(json.dumps(c), {"species": "Giff", "gender": "Male", "age": "44", "weight": "300",
                                                 "eyes": "brown", "text": "Always smiling."})
        self.assertEqual(r["portrait"],
                         "Bjørn Ærø, a male Giff (a hippopotamus-headed humanoid) fighter (Gunslinger), aged 44. "
                         "Looks: weight: 300 lb; eyes: brown. Always smiling. Wearing studded leather and a shield. "
                         "Armed with pistol, dagger. Missing his left ear. Head-and-shoulders portrait, facing the viewer. Ink sketch.")
        self.assertTrue(rules.picture_prompts(json.dumps({"name": "Pell"}))["full"].startswith("Pell, a fantasy adventurer."))
        self.assertTrue(rules.picture_prompts(json.dumps({"name": "Pell"}))["full"].endswith(rules.DEFAULT_PICTURE_STYLE + "."))

    def test_notes_kept_in_the_build(self):
        b = rules.picture_notes({"species": "Elf"}, " Æblerød kappe\n", "")
        self.assertEqual(b, {"species": "Elf", "picture": {"notes": "Æblerød kappe"}})
        self.assertIsNone(rules.picture_notes(b, "Æblerød kappe", ""))
        self.assertEqual(rules.picture_notes(b, "", ""), {"species": "Elf"})


class Guides(unittest.TestCase):
    def test_guide_for_a_class(self):
        self.assertEqual(rules.guide_url("Fighter", "2024"), "https://rpgbot.net/2024-dnd/classes/fighter/")
        self.assertEqual(rules.guide_url("Fighter", "2014"), "https://rpgbot.net/dnd5/characters/classes/fighter/")
        self.assertEqual(rules.guide_url("Nobody", "2014"), "")

if __name__ == "__main__":
    unittest.main()
