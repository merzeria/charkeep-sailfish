"""Random characters through python/rules.py and the Omasheet app's C++
(the derive harness): every number should agree.

  tests/fuzz/fuzz.py <seed> <count> <path to the built derive harness>
"""
import json, os, random, subprocess, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "python"))
import rules as R
rng = random.Random(int(sys.argv[1]) if len(sys.argv) > 1 else 1)
RU = R.rules()
def pick(x): return rng.choice(x) if x else None
def maybe(p=0.5): return rng.random() < p
chars = []
for n in range(int(sys.argv[2]) if len(sys.argv) > 2 else 1500):
    b = R.Builder(); b.start()
    b.set("rules", pick(["2014", "2024"]))
    b.set("name", "Test %d" % n)
    b.set("className", pick(b.classes())["name"])
    sp = pick(b.species()); b.set("species", sp["name"])
    bg = pick(b.backgrounds()); b.set("background", bg["name"])
    b.set("method", pick(["array", "pointbuy", "roll"]))
    if b.draft["method"] == "roll": b.roll(rng)
    for _ in range(10): b.change_score(pick(R.ABILITIES), pick([-1, 1]))
    rule = b.bonus_rule()
    for _ in range(6):
        if rule["allowed"]: b.change_bonus(pick(rule["allowed"]), 1)
    sr = b.skill_rule()
    for _ in range(8): b.toggle_skill(pick(sr["classList"] + sr["extraList"] or ["x"]))
    if b.style_choices(): b.set("style", pick(b.style_choices()))
    b.set("kit", pick(["kit", "gold"])); b.set("bgKit", pick(["kit", "gold"]))
    b.plan = {"slots": [2], "levels": [{"features": ["Thing"]}]}
    c = b.character()
    c["level"] = c["sheetLevel"] = rng.randint(1, 20)
    if maybe(0.3): c["sheetLevel"] = 0
    if maybe(0.3): c["xp"] = rng.randint(0, 400000); c["milestone"] = False
    eq = c["equipment"]
    if maybe(0.6):
        eq.setdefault("weapons", []).extend({"name": pick(RU["weapons"])["name"], "magic": pick([0, 0, 1, 2]), "qty": rng.randint(1, 3)} for _ in range(rng.randint(1, 4)))
    if maybe(0.1): eq.setdefault("weapons", []).append({"name": "Odd Blade", "custom": {"damage": "1d6", "type": "piercing", "category": "martial", "properties": ["finesse", "light"], "weight": 2}})
    if maybe(0.1): eq.setdefault("weapons", []).append({"name": "Lucky", "proficient": False, "hitBonus": 1, "damageBonus": 2})
    if maybe(0.5): eq["armor"] = {"name": pick(RU["armor"])["name"], "magic": pick([0, 0, 1])}
    if maybe(0.05): eq["armor"] = {"name": "Bark", "base": 13, "type": "medium"}
    if maybe(0.3): eq["shield"] = {"magic": pick([0, 1])}
    if maybe(0.2): eq["acBonus"] = rng.randint(-1, 2)
    if maybe(0.5):
        eq["magic"] = [{"name": pick(RU["magicItems"])["name"], "attuned": maybe()} for _ in range(rng.randint(1, 5))]
        if maybe(0.2): eq["magic"].append({"name": "Homebrew", "attunement": maybe(), "attuned": maybe(), "effect": {"ac": 5, "score": {"str": 21}, "saves": 1}})
    if maybe(0.2): eq["dropped"] = ["Longsword"]
    if maybe(0.5):
        names = [f["name"] for f in RU["feats"]] + ["Resilient (Wisdom)", "Resilient (con)", "Tough", "Alert"]
        c["feats"] = [pick(names) if maybe() else {"name": pick(names)} for _ in range(rng.randint(1, 4))]
    if maybe(0.3): c["build"]["styles"] = [pick(RU["styles"])["name"] for _ in range(2)]
    if maybe(0.2): c["build"]["sheetStyles"] = [pick(RU["styles"])["name"].upper()]
    if maybe(0.4): c["build"]["masteries"] = [{"weapon": pick(RU["weapons"])["name"], "mastery": pick(R.MASTERIES + ["nope"]).lower()} for _ in range(rng.randint(1, 5))]
    if maybe(0.3):
        cl = [k for k in RU["classes"]]
        c["build"]["classes"] = [{"name": R.class_title(pick(cl)), "level": rng.randint(1, 10), "subclass": {"name": pick(["Champion", "Eldritch Knight", "Arcane Trickster", "Path of Rage", ""])}} for _ in range(rng.randint(1, 4))]
    if maybe(0.4): c["subclass"] = {"name": pick(["Champion", "Eldritch Knight", "Arcane Trickster", "Battle Master", "Way of Shadow", "Circle of the Moon"])}
    if maybe(0.3): c["extras"] = {"bonuses": {k: rng.randint(-1, 2) for k in ["saves", "passive", "initiative", "attack", "damage", "speed", "spellDc", "spellAttack"] if maybe()},
                                  "profs": [{"type": pick(["skill", "expertise", "save", "armor", "weapon", "tool", "language"]), "name": pick(["stealth", "wis", "heavy", "Longbow", "Lute", "Elvish", "martial"])} for _ in range(3)],
                                  "traits": [{"name": "Lucky", "uses": "3", "text": "x"}, "Plain"],
                                  "table": {"used": {"Second Wind": 1, "Rage": 2}, "hitDiceUsed": rng.randint(0, 5), "slotsUsed": {"1": 1, "3": 2}, "pactUsed": 1, "custom": [{"name": "Luck", "max": 3}, {"name": "Grit"}]}}
    if maybe(0.25):
        c["pdf"] = "/x/y.pdf"
        if maybe(): del c["build"]["skills"]
        if maybe(): del c["build"]["abilities"]
        if maybe(): del c["build"]["saves"]
        c["stats"] = {"abilities": {"dex": {"score": 14}, "wis": {"score": 17}}, "saves": {"wis": {"prof": 1}, "dex": {"prof": 0.5}},
                      "skills": {"stealth": {"prof": 2}, "perception": {"prof": 0.5}}, "speed": "35 ft., fly 30 ft.",
                      "weapons": [{"name": "Sheet Sword", "atk": 7, "damage": "1d8+4", "notes": "magic"}, {"name": "Longsword", "atk": 5}, {"name": "Unarmed Strike"}, {"name": "App", "from": "app"}],
                      "masteries": [{"weapon": "Sheet Sword", "mastery": "Vex"}], "ignoresLoading": maybe(), "carryLarger": maybe()}
    if maybe(0.1): c["build"]["speed"] = "fast"
    chars.append(c)
text = json.dumps(chars)
cpp = json.loads(subprocess.run([sys.argv[3] if len(sys.argv) > 3 else "h"], input=text.encode(), capture_output=True).stdout)
bad = 0
for c, want in zip(chars, cpp):
    got = json.loads(json.dumps({"derive": R.derive(c), "plugin": R.for_plugin(R.derive(c))}))
    for part in ("derive", "plugin"):
        w, g = want[part], got[part]
        diffs = sorted(k for k in set(w) | set(g) if w.get(k) != g.get(k))
        if diffs:
            bad += 1
            if bad <= 6:
                print(c["name"], part, diffs)
                for k in diffs[:3]: print("   want", json.dumps(w.get(k))[:400]); print("   got ", json.dumps(g.get(k))[:400])
print("checked", len(chars), "characters,", bad, "differences")
