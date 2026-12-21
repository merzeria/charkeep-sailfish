"""The desktop app's rules engine, in Python, for Character Keeper.

A port of the desktop app's src/character.cpp, classes.cpp, styles.cpp,
resources.cpp and spells.cpp (what a character's numbers come to: abilities,
saves, skills, Armor Class, attacks, spellcasting, resources, slots), and of
its builder.cpp (a new character, one step at a time). It reads the same
rules.json, which bin/sync copies beside it. Kept as close to the C++ as
Python allows, so the phone and the computer agree on every number.

Python 3.8, like Sailfish OS 5.
"""

import json
import math
import os
import random
import re
import unicodedata

HERE = os.path.dirname(os.path.abspath(__file__))
ABILITIES = ["str", "dex", "con", "int", "wis", "cha"]
# Times the builder lets ability scores be rolled: many tables allow two
# rerolls, each replacing the roll before (the desktop app the same).
MAX_ROLLS = 3
# Scores typed in from the table's own dice: what 4d6 can give.
MANUAL_LOW, MANUAL_HIGH = 3, 18
SKILL_ABILITY = [
    ("acrobatics", "dex"), ("animalHandling", "wis"), ("arcana", "int"), ("athletics", "str"),
    ("deception", "cha"), ("history", "int"), ("insight", "wis"), ("intimidation", "cha"),
    ("investigation", "int"), ("medicine", "wis"), ("nature", "int"), ("perception", "wis"),
    ("performance", "cha"), ("persuasion", "cha"), ("religion", "int"), ("sleightOfHand", "dex"),
    ("stealth", "dex"), ("survival", "wis"),
]

_rules = None


def rules():
    global _rules
    if _rules is None:
        try:
            with open(os.path.join(HERE, "rules.json"), encoding="utf-8") as f:
                _rules = json.load(f)
        except (OSError, ValueError):
            _rules = {}
        if not isinstance(_rules, dict):
            _rules = {}
    return _rules


# ---------------------------------------------------------------- JSON as Qt reads it

def o(v):
    return v if isinstance(v, dict) else {}


def a(v):
    return v if isinstance(v, list) else []


def s(v, default=""):
    return v if isinstance(v, str) else default


def isnum(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool)


def i(v, default=0):
    """QJsonValue::toInt: a whole number, or the default."""
    if isnum(v) and not (isinstance(v, float) and (math.isnan(v) or math.isinf(v))) and float(v).is_integer() \
            and -2 ** 31 <= v < 2 ** 31:
        return int(v)
    return default


def f(v, default=0.0):
    return float(v) if isnum(v) else default


def b(v):
    return v is True


def qint(text):
    """QString::toInt: "+5" is 5, anything else not a number is 0."""
    m = re.match(r"^\s*([+-]?\d+)\s*$", s(text))
    return int(m.group(1)) if m else 0


def clamp(n, low, high):
    return max(low, min(high, n))


def simplified(text):
    return " ".join(s(text).split())


def same(x, y):
    return s(x).lower() == s(y).lower()


def to_s(v):
    """QJsonValue::toString."""
    return s(v)


# ---------------------------------------------------------------- the rules' lists

def slug(class_name):
    m = re.search(r"[a-z]+", s(class_name).lower())
    return m.group(0) if m else ""


def class_data(class_name):
    return o(o(rules().get("classes")).get(slug(class_name)))


def class_title(key):
    name = s(o(o(rules().get("classes")).get(key)).get("name"))
    return name if name else key[:1].upper() + key[1:]


def class_in_rules(key, rules_name):
    only = s(o(o(rules().get("classes")).get(key)).get("rules"))
    return not only or only == rules_name


def rules_of(c):
    return "2024" if s(c.get("rules")) == "2024" else "2014"


def level_of(c):
    sheet = i(c.get("sheetLevel"))
    return clamp(sheet if sheet > 0 else i(c.get("level"), 1), 1, 20)


def prof_bonus(level):
    return 2 + (clamp(level, 1, 20) - 1) // 4


def modifier(score):
    return int(math.floor((score - 10) / 2.0))


def signed_text(n):
    return "+%d" % n if n >= 0 else str(n)


def weapon(name, rules_name):
    fallback = {}
    for v in a(rules().get("weapons")):
        w = o(v)
        if not same(w.get("name"), name):
            continue
        r = s(w.get("rules"))
        if r == rules_name:
            return w
        if r == "both":
            fallback = w
        elif not fallback:
            fallback = w
    return fallback


def find_by_name(kind, name):
    for v in a(rules().get(kind)):
        if same(o(v).get("name"), name):
            return o(v)
    return {}


def armor(name):
    return find_by_name("armor", name)


def magic_item(name):
    return find_by_name("magicItems", name)


def gear(name):
    return find_by_name("gear", name)


def species_data(c):
    name = s(o(c.get("build")).get("species"))
    for v in a(o(rules().get("species")).get(rules_of(c))):
        if s(o(v).get("name")) == name:
            return o(v)
    return {}


# ---------------------------------------------------------------- feats, styles, bonuses

def properties_of(w):
    return [s(p).lower() for p in a(w.get("properties"))]


def has_property(props, start):
    return any(p.startswith(start) for p in props)


def capitalized(text):
    return text[:1].upper() + text[1:] if text else text


def ammo_kind(weapon_name, firearm):
    n = weapon_name.lower()
    if "laser" in n or "antimatter" in n:
        return "cells"
    if firearm:
        return "bullets"
    if "crossbow" in n:
        return "bolts"
    if "bow" in n:
        return "arrows"
    if "sling" in n:
        return "slingBullets"
    if "blowgun" in n:
        return "needles"
    return ""


def damage_text(dice, bonus):
    """"1d8" plus a bonus: "1d8+3"; a flat "1" plus 3 is "4"."""
    if not dice:
        return ""
    if "d" not in dice:
        return str(max(1, qint(dice) + bonus))
    if bonus == 0:
        return dice
    return dice + ("+" if bonus > 0 else "") + str(bonus)


def list_has(values, value):
    return any(isinstance(v, str) and same(v, value) for v in a(values))


def style_data(name):
    for v in a(rules().get("styles")):
        if same(o(v).get("name"), s(name).strip()):
            return o(v)
    return {}


def known_style(name):
    return s(style_data(name).get("name"))


def styles_of(c):
    out = []
    build = o(c.get("build"))
    for key in ("sheetStyles", "styles"):
        for v in a(build.get(key)):
            name = known_style(to_s(v))
            if name and name not in out:
                out.append(name)
    return out


def style_text(name, rules_name):
    st = style_data(name)
    if rules_name == "2024" and "text2024" in st:
        return s(st.get("text2024"))
    return s(st.get("text"))


def _style_options_one(c):
    rules_name = rules_of(c)
    cls = slug(c.get("className"))
    out = []
    for v in a(rules().get("styles")):
        st = o(v)
        for name in a(o(st.get("classes")).get(rules_name)):
            if slug(name) == cls:
                out.append(st.get("name"))
                break
    return out


def _style_count_one(c):
    cls = slug(c.get("className"))
    level = level_of(c)
    is2024 = rules_of(c) == "2024"
    sub = s(o(c.get("subclass")).get("name")).lower()
    n = 0
    if cls == "fighter":
        n = 1
        if "champion" in sub and level >= (7 if is2024 else 10):
            n = 2
    elif cls in ("paladin", "ranger") and level >= 2:
        n = 1
    return n


def style_options(c):
    out = []
    for v in classes_of(c):
        for name in _style_options_one(as_class(c, v)):
            if name not in out:
                out.append(name)
    return out


def style_count(c):
    return sum(_style_count_one(as_class(c, v)) for v in classes_of(c))


def feat_names(c):
    out = []

    def add(values):
        for v in a(values):
            name = s(o(v).get("name")) if isinstance(v, dict) else to_s(v)
            if name:
                out.append(name.lower())

    add(c.get("feats"))
    add(o(c.get("build")).get("feats"))
    for style in styles_of(c):
        out.append(style.lower())
    return out


def feat_data(name, rules_name):
    """The rules' entry for a feat the character has, matched by the start
    of its name, so "Resilient (Wisdom)" finds Resilient."""
    found = {}
    for v in a(rules().get("feats")):
        ft = o(v)
        of = s(ft.get("rules"))
        if of and of != rules_name:
            continue
        if name.startswith(s(ft.get("name")).lower()):
            found = ft
    return found


def feat_sum(feats, rules_name, key):
    return sum(i(feat_data(ft, rules_name).get(key)) for ft in feats)


def feat_list(feats, rules_name, key):
    out = []
    for ft in feats:
        data = feat_data(ft, rules_name)
        use = key + "2024" if rules_name == "2024" and key + "2024" in data else key
        out.extend(a(data.get(use)))
    return out


ABILITY_NAMES = {"strength": "str", "dexterity": "dex", "constitution": "con", "intelligence": "int",
                 "wisdom": "wis", "charisma": "cha", "str": "str", "dex": "dex", "con": "con", "int": "int",
                 "wis": "wis", "cha": "cha"}


def resilient_saves(feats):
    out = []
    for ft in feats:
        m = re.match(r"^resilient\s*\(\s*(\w+)\s*\)", ft)
        if m and m.group(1) in ABILITY_NAMES:
            out.append(ABILITY_NAMES[m.group(1)])
    return out


def bonus_of(c, key):
    return i(o(o(c.get("extras")).get("bonuses")).get(key))


def extra_profs(c, kind):
    out = []
    for v in a(o(c.get("extras")).get("profs")):
        p = o(v)
        if s(p.get("type")) == kind:
            out.append(s(p.get("name")))
    return out


def has_feat(feats, name):
    return any(ft.startswith(name.lower()) for ft in feats)


def checked_effect(effect):
    out = {}
    for key in ("ac", "saves", "spellAttack", "spellDc", "unarmoredAc"):
        n = i(effect.get(key))
        if n != 0:
            out[key] = clamp(n, -3, 3)
    scores = {}
    given = o(effect.get("score"))
    for ab in ABILITIES:
        if isnum(given.get(ab)):
            scores[ab] = clamp(i(given.get(ab)), 1, 30)
    if scores:
        out["score"] = scores
    return out


def active_effects(equipment):
    """The magic items whose effects apply: carried ones that need no
    attunement, and attuned ones."""
    out = []
    for v in a(equipment.get("magic")):
        item = o(v)
        known = magic_item(s(item.get("name")))
        if not known:
            known = {"attunement": b(item.get("attunement")), "effect": checked_effect(o(item.get("effect")))}
        if b(known.get("attunement")) and not b(item.get("attuned")):
            continue
        out.append(o(known.get("effect")))
    return out


def effect_sum(effects, key):
    return sum(i(e.get(key)) for e in effects)


def spell_ability(c):
    ability = s(class_data(s(c.get("className"))).get("spellcasting"))
    if ability:
        return ability
    sub = s(o(c.get("subclass")).get("name")).lower()
    if "eldritch knight" in sub or "arcane trickster" in sub:
        return "int"
    return ""


# ---------------------------------------------------------------- several classes

def classes_of(c):
    """build.classes, with the total level winning: [{name, level, subclass}]."""
    total = level_of(c)
    out = []
    total_sum = 0
    for v in a(o(c.get("build")).get("classes")):
        e = o(v)
        name = s(e.get("name"))
        level = clamp(i(e.get("level")), 1, 20)
        if not class_data(name) or len(out) >= 13:
            continue
        if any(slug(x["name"]) == slug(name) for x in out):
            continue
        out.append({"name": name, "level": level, "subclass": o(e.get("subclass"))})
        total_sum += level
    if len(out) < 2:
        return [{"name": s(c.get("className")), "level": total, "subclass": o(c.get("subclass"))}]
    first = dict(out[0])
    first["name"] = s(c.get("className")) or first["name"]
    if isinstance(c.get("subclass"), dict):
        first["subclass"] = c.get("subclass")
    diff = total - total_sum
    first["level"] = max(1, first["level"] + diff)
    diff -= first["level"] - out[0]["level"]
    out[0] = first
    for n in range(len(out) - 1, 0, -1):
        if diff >= 0:
            break
        e = dict(out[n])
        give = min(e["level"] - 1, -diff)
        e["level"] -= give
        diff += give
        out[n] = e
    return out


def multiclassed(c):
    return len(classes_of(c)) > 1


def as_class(c, entry):
    one = dict(c)
    one["className"] = entry.get("name")
    one["sheetLevel"] = entry.get("level")
    one["level"] = entry.get("level")
    if not o(entry.get("subclass")):
        one.pop("subclass", None)
    else:
        one["subclass"] = entry.get("subclass")
    build = dict(o(one.get("build")))
    build.pop("classes", None)
    one["build"] = build
    return one


def class_text(c):
    found = classes_of(c)
    if len(found) < 2:
        return s(c.get("className"))
    return " / ".join("%s %d" % (e["name"], e["level"]) for e in found)


def class_proficiencies(c, kind):
    out = []
    for n, e in enumerate(classes_of(c)):
        cls = class_data(e["name"])
        if n > 0:
            granted = a(o(cls.get("multiclass")).get(kind))
        elif kind == "weapons" and rules_of(c) == "2024" and "weapons2024" in cls:
            granted = a(cls.get("weapons2024"))
        else:
            granted = a(cls.get(kind))
        for v in granted:
            if v not in out:
                out.append(v)
    return out


def proficient_with(c, w):
    build = o(c.get("build"))
    granted = list(class_proficiencies(c, "weapons"))
    granted += a(species_data(c).get("weapons"))
    granted += a(build.get("weapons"))
    granted += feat_list(feat_names(c), rules_of(c), "weapons")
    granted += [x.lower() for x in extra_profs(c, "weapon")]
    category = s(w.get("category"))
    name = s(w.get("name"))
    props = properties_of(w)
    for v in granted:
        g = to_s(v).lower()
        if g == category:
            return True
        if g.startswith(category + ":") and has_property(props, g.split(":", 1)[1]):
            return True
        if g == "firearms" and (has_property(props, "firearm") or name in ("Pistol", "Musket")):
            return True
        if g == name.lower():
            return True
    return False


# ---------------------------------------------------------------- kit

def kit_of(names, rules_name):
    weapons, items, equipment = [], [], {}
    for v in a(names):
        name = to_s(v)
        if weapon(name, rules_name):
            for held in weapons:
                if held["name"] == name:
                    held["qty"] = i(held.get("qty"), 1) + 1
                    break
            else:
                weapons.append({"name": name, "magic": 0})
        elif armor(name):
            equipment["armor"] = {"name": name, "magic": 0}
        elif name == "Shield":
            equipment["shield"] = {"magic": 0}
        else:
            merged = False
            for item in items:
                if item["name"] == name:
                    item["qty"] = i(item.get("qty")) + 1
                    merged = True
            if not merged:
                items.append({"name": name, "qty": 1, "weight": f(gear(name).get("weight"))})
    equipment["weapons"] = weapons
    equipment["items"] = items
    return equipment


def kit(class_name, rules_name):
    cls = class_data(class_name)
    equipment = kit_of(cls.get("kit"), rules_name)
    equipment["coins"] = {"gp": i(cls.get("kitGold"))}
    return equipment


# ---------------------------------------------------------------- hit points, masteries

def hp_per_level(c):
    return i(species_data(c).get("hpPerLevel")) + i(o(c.get("build")).get("hpPerLevel")) \
        + feat_sum(feat_names(c), rules_of(c), "hpPerLevel")


def hp_per_level_of_feat(feat, rules_name):
    return i(feat_data(feat.lower(), rules_name).get("hpPerLevel"))


MASTERIES = ["Cleave", "Graze", "Nick", "Push", "Sap", "Slow", "Topple", "Vex"]


def masteries_of(c):
    out, seen = [], []

    def add(values):
        for v in a(values):
            m = o(v)
            wp = simplified(m.get("weapon"))[:40]
            mastery = ""
            for k in MASTERIES:
                if same(k, m.get("mastery")):
                    mastery = k
            if not wp or not mastery or wp.lower() in seen or len(out) >= 12:
                continue
            seen.append(wp.lower())
            out.append((wp, mastery))

    add(o(c.get("build")).get("masteries"))
    add(o(c.get("stats")).get("masteries"))
    return out


# ---------------------------------------------------------------- resources and slots

def _table(c):
    return o(o(c.get("extras")).get("table"))


def known_resource(name, rules_name):
    fallback = {}
    for v in a(rules().get("resources")):
        r = o(v)
        if not same(r.get("name"), name):
            continue
        edition = s(r.get("rules"))
        if edition == rules_name:
            return r
        if edition == "both" or not fallback:
            fallback = r
    return fallback


def resource_max(r, level, mod):
    if level < i(r.get("from"), 1):
        return 0
    if "uses" in r:
        uses = 0
        for step in a(r.get("uses")):
            step = a(step)
            if len(step) > 1 and level >= i(step[0]):
                uses = i(step[1])
        return uses
    if "ability" in r:
        return max(1, mod.get(s(r.get("ability")), 0) + i(r.get("plus")))
    if "times" in r:
        return level * i(r.get("times"))
    return max(0, i(r.get("max")))


def resource_recharge(r, level):
    if "shortFrom" in r and level >= i(r.get("shortFrom")):
        return "short"
    recharge = s(r.get("recharge"))
    return recharge if recharge in ("short", "shortOne") else "long"


def resources(c, mod):
    rules_name = rules_of(c)
    used = o(_table(c).get("used"))
    out, seen = [], []
    level = [level_of(c)]

    def add(r, custom):
        name = s(r.get("name"))
        most = resource_max(r, level[0], mod)
        if not name or most <= 0 or name.lower() in seen:
            return
        seen.append(name.lower())
        spent = clamp(i(used.get(name)), 0, most)
        out.append({"name": name, "max": most, "used": spent, "left": most - spent,
                    "recharge": resource_recharge(r, level[0]), "custom": custom})

    for entry in classes_of(c):
        cls = slug(entry["name"])
        subclass = s(o(entry.get("subclass")).get("name"))
        level[0] = entry["level"]
        for v in a(rules().get("resources")):
            r = o(v)
            edition = s(r.get("rules"))
            if edition != "both" and edition != rules_name:
                continue
            if ("class" in r and s(r.get("class")) == cls) or \
                    ("subclass" in r and subclass and same(r.get("subclass"), subclass)):
                add(r, False)
    level[0] = level_of(c)
    for v in a(_table(c).get("custom")):
        own = o(v)
        known = known_resource(s(own.get("name")), rules_name)
        if known and "max" not in own:
            r = dict(known)
            r.pop("from", None)
            add(r, True)
        else:
            add({"name": s(own.get("name"))[:40], "max": clamp(i(own.get("max")), 1, 99),
                 "recharge": s(own.get("recharge"))}, True)
    return out


def hit_dice_used(c):
    return clamp(i(_table(c).get("hitDiceUsed")), 0, level_of(c))


FULL = [
    [2, 0, 0, 0, 0, 0, 0, 0, 0], [3, 0, 0, 0, 0, 0, 0, 0, 0], [4, 2, 0, 0, 0, 0, 0, 0, 0],
    [4, 3, 0, 0, 0, 0, 0, 0, 0], [4, 3, 2, 0, 0, 0, 0, 0, 0], [4, 3, 3, 0, 0, 0, 0, 0, 0],
    [4, 3, 3, 1, 0, 0, 0, 0, 0], [4, 3, 3, 2, 0, 0, 0, 0, 0], [4, 3, 3, 3, 1, 0, 0, 0, 0],
    [4, 3, 3, 3, 2, 0, 0, 0, 0], [4, 3, 3, 3, 2, 1, 0, 0, 0], [4, 3, 3, 3, 2, 1, 0, 0, 0],
    [4, 3, 3, 3, 2, 1, 1, 0, 0], [4, 3, 3, 3, 2, 1, 1, 0, 0], [4, 3, 3, 3, 2, 1, 1, 1, 0],
    [4, 3, 3, 3, 2, 1, 1, 1, 0], [4, 3, 3, 3, 2, 1, 1, 1, 1], [4, 3, 3, 3, 3, 1, 1, 1, 1],
    [4, 3, 3, 3, 3, 2, 1, 1, 1], [4, 3, 3, 3, 3, 2, 2, 1, 1],
]
FULL_CASTERS = ("bard", "cleric", "druid", "sorcerer", "wizard")


def _third_caster(c):
    sub = s(o(c.get("subclass")).get("name"))
    return same(sub, "Eldritch Knight") or same(sub, "Arcane Trickster")


def _caster_level(c):
    cls = slug(c.get("className"))
    level = level_of(c)
    if cls in FULL_CASTERS:
        return level
    if cls == "artificer":
        return (level + 1) // 2
    if cls in ("paladin", "ranger"):
        if rules_of(c) != "2024" and level < 2:
            return 0
        return (level + 1) // 2
    if cls in ("fighter", "rogue") and _third_caster(c) and level >= 3:
        return (level + 2) // 3
    return 0


def _multiclass_caster_level(c):
    found = classes_of(c)
    if len(found) < 2:
        return _caster_level(c)
    total = 0
    for e in found:
        one = as_class(c, e)
        cls = slug(e["name"])
        level = e["level"]
        if cls in FULL_CASTERS:
            total += level
        elif cls == "artificer":
            total += (level + 1) // 2
        elif cls in ("paladin", "ranger"):
            total += level // 2
        elif cls in ("fighter", "rogue") and _third_caster(one):
            total += level // 3
    return total


def prepares_spells(c):
    return any(slug(e["name"]) in ("cleric", "druid", "wizard", "paladin", "artificer") for e in classes_of(c))


def spell_slots(c):
    table = _table(c)
    used = o(table.get("slotsUsed"))
    levels = []
    row = clamp(_multiclass_caster_level(c), 0, 20)
    for n in range(9 if row > 0 else 0):
        most = FULL[row - 1][n]
        if most <= 0:
            continue
        spent = clamp(i(used.get(str(n + 1))), 0, most)
        levels.append({"level": n + 1, "max": most, "used": spent, "left": most - spent})
    pact = None
    warlock = 0
    for e in classes_of(c):
        if slug(e["name"]) == "warlock":
            warlock = e["level"]
    if warlock > 0:
        most = 4 if warlock >= 17 else 3 if warlock >= 11 else 2 if warlock >= 2 else 1
        spent = clamp(i(table.get("pactUsed")), 0, most)
        pact = {"level": min(5, (warlock + 1) // 2), "max": most, "used": spent, "left": most - spent}
    return {"slots": levels, "pact": pact, "prepares": prepares_spells(c)}


# ---------------------------------------------------------------- what it all comes to

def derive(c):
    """Character::derive: every number the character's sheet shows."""
    build = o(c.get("build"))
    equipment = o(c.get("equipment"))
    stats = o(c.get("stats"))
    rules_name = rules_of(c)
    class_name = s(c.get("className"))
    cls = class_data(class_name)
    species = species_data(c)
    level = level_of(c)
    prof = prof_bonus(level)
    feats = feat_names(c)
    effects = active_effects(equipment)
    warnings = []
    the_classes = classes_of(c)

    abilities, mod = {}, {}
    for ab in ABILITIES:
        score = 10
        if ab in o(build.get("abilities")):
            score = i(o(build.get("abilities")).get(ab), 10)
        elif isnum(o(o(stats.get("abilities")).get(ab)).get("score")):
            score = i(o(o(stats.get("abilities")).get(ab)).get("score"))
        for e in effects:
            score = max(score, i(o(e.get("score")).get(ab), 0))
        score = clamp(score, 1, 30)
        mod[ab] = modifier(score)
        abilities[ab] = {"score": score, "mod": mod[ab]}

    from_sheet = bool(s(c.get("pdf"))) and "skills" not in build
    save_bonus = effect_sum(effects, "saves")
    resilient = resilient_saves(feats)
    saves = {}
    for ab in ABILITIES:
        if "saves" in build:
            lv = 1.0 if list_has(build.get("saves"), ab) else 0.0
        elif ab in o(stats.get("saves")):
            lv = f(o(o(stats.get("saves")).get(ab)).get("prof"))
        else:
            lv = 1.0 if list_has(cls.get("saves"), ab) else 0.0
        if not from_sheet and (ab in extra_profs(c, "save") or ab in resilient):
            lv = max(lv, 1.0)
        saves[ab] = {"value": mod[ab] + int(math.floor(lv * prof)) + save_bonus
                     + (0 if from_sheet else bonus_of(c, "saves")),
                     "prof": _number(lv)}

    skills = {}
    for key, ab in SKILL_ABILITY:
        lv = 0.0
        if "skills" in build:
            lv = 1.0 if list_has(build.get("skills"), key) else 0.0
            if list_has(build.get("expertise"), key):
                lv = 2.0
        elif key in o(stats.get("skills")):
            lv = f(o(o(stats.get("skills")).get(key)).get("prof"))
        if not from_sheet:
            if key in extra_profs(c, "skill"):
                lv = max(lv, 1.0)
            if key in extra_profs(c, "expertise"):
                lv = 2.0
        skills[key] = {"value": mod[ab] + int(math.floor(lv * prof)), "prof": _number(lv), "ability": ab}
    passive = 10 + skills["perception"]["value"] \
        + (0 if from_sheet else feat_sum(feats, rules_name, "passive") + bonus_of(c, "passive"))

    initiative = mod["dex"] + bonus_of(c, "initiative")
    if has_feat(feats, "alert"):
        initiative += prof if rules_name == "2024" else 5

    # Armor Class, and the parts it is made of.
    ac_parts = []
    worn = o(equipment.get("armor"))
    armor_data = armor(s(worn.get("name")))
    if not armor_data and isnum(worn.get("base")):
        armor_data = {"name": worn.get("name"), "type": s(worn.get("type"), "light"), "base": worn.get("base")}
        if "dexMax" in worn:
            armor_data["dexMax"] = worn.get("dexMax")
    wearing = bool(armor_data)
    shield = isinstance(equipment.get("shield"), dict)
    armor_prof = list(class_proficiencies(c, "armor"))
    armor_prof += a(species.get("armor"))
    armor_prof += a(build.get("armor"))
    armor_prof += feat_list(feats, rules_name, "armor")
    armor_prof += [x.lower() for x in extra_profs(c, "armor")]
    if wearing:
        kind = s(armor_data.get("type"))
        dex = mod["dex"]
        if kind == "heavy":
            dex = 0
        elif kind == "medium":
            dex = min(dex, max(i(armor_data.get("dexMax"), 2), feat_sum(feats, rules_name, "dexMax")))
        magic = i(worn.get("magic"))
        ac = i(armor_data.get("base")) + dex + magic
        ac_parts.append({"part": "armor", "name": armor_data.get("name"), "value": i(armor_data.get("base")) + magic})
        if dex != 0:
            ac_parts.append({"part": "dex", "value": dex})
        if not list_has(armor_prof, kind):
            warnings.append("armor-untrained")
        needs = i(armor_data.get("strength"))
        if needs > 0 and abilities["str"]["score"] < needs:
            warnings.append("armor-strength:%d" % needs)
        if b(armor_data.get("stealthDisadvantage")):
            warnings.append("stealth-disadvantage")
    else:
        ac = 10 + mod["dex"]
        ac_parts.append({"part": "base", "value": 10})
        if mod["dex"] != 0:
            ac_parts.append({"part": "dex", "value": mod["dex"]})
        extra = ""
        for e in the_classes:
            if not extra:
                extra = s(class_data(e["name"]).get("unarmored"))
        if extra and not (extra == "wis" and shield):
            ac += mod.get(extra, 0)
            ac_parts.append({"part": "unarmored", "ability": extra, "value": mod.get(extra, 0)})
        if not shield:
            bracers = effect_sum(effects, "unarmoredAc")
            if bracers:
                ac += bracers
                ac_parts.append({"part": "items", "value": bracers})
    if shield:
        value = 2 + i(o(equipment.get("shield")).get("magic"))
        ac += value
        ac_parts.append({"part": "shield", "value": value})
        if not list_has(armor_prof, "shields"):
            warnings.append("shield-untrained")
    item_ac = effect_sum(effects, "ac")
    if item_ac:
        ac += item_ac
        ac_parts.append({"part": "items", "value": item_ac})
    if wearing and has_feat(feats, "defense"):
        ac += 1
        ac_parts.append({"part": "style", "name": "Defense", "value": 1})
    other_ac = i(equipment.get("acBonus"))
    if other_ac:
        ac += other_ac
        ac_parts.append({"part": "other", "value": other_ac})

    # Attacks: each weapon carried, then any other weapon the sheet itself
    # lists, then an unarmed strike.
    attacks = []
    weapons = a(equipment.get("weapons"))
    mastered = masteries_of(c) if rules_name == "2024" else []
    mastery_texts = o(rules().get("masteries"))

    def mastery_of(name, data):
        if rules_name != "2024":
            return ""
        for wp, mastery in mastered:
            if same(wp, name) or same(wp, data.get("name")):
                return mastery
        return s(data.get("mastery")) if not mastered else ""

    named = []
    ignores_loading = b(build.get("ignoresLoading")) or b(stats.get("ignoresLoading"))

    def attack_for(held, data, index):
        data = dict(data)
        if "name" not in data:
            data["name"] = held.get("name")
        props = properties_of(data)
        ranged = b(data.get("ranged"))
        thrown = has_property(props, "thrown")
        ability = "dex" if ranged else "str"
        if has_property(props, "finesse"):
            ability = "dex" if mod["dex"] > mod["str"] else "str"
        proficient = held.get("proficient") if isinstance(held.get("proficient"), bool) else proficient_with(c, data)
        magic = i(held.get("magic"))
        hit = mod[ability] + (prof if proficient else 0) + magic + i(held.get("hitBonus")) + bonus_of(c, "attack")
        if ranged and has_feat(feats, "archery"):
            hit += 2
        dmg = mod[ability] + magic + i(held.get("damageBonus")) + bonus_of(c, "damage")
        if not ranged and not has_property(props, "two-handed") and has_feat(feats, "dueling"):
            dmg += 2
        notes = []
        firearm = has_property(props, "firearm")
        for p in props:
            notes.append("Loading ignored" if p == "loading" and firearm and ignores_loading else capitalized(p))
        shots = misfire = 0
        for p in props:
            m = re.match(r"^reload\s*\(?\s*(\d{1,3})", p)
            if m:
                shots = min(100, int(m.group(1)))
            m = re.match(r"^misfire\s*(\d)", p)
            if m:
                misfire = int(m.group(1))
        if thrown and has_feat(feats, "thrown weapon"):
            notes.append("+2 damage thrown")
        if not ranged and (has_property(props, "two-handed") or has_property(props, "versatile")) \
                and has_feat(feats, "great weapon fighting"):
            notes.append("Great Weapon Fighting")
        if not ranged and has_property(props, "light") and has_feat(feats, "two-weapon fighting"):
            notes.append("Two-Weapon Fighting")
        mastery = mastery_of(s(held.get("name")), data)
        if mastery:
            notes.insert(0, "Mastery: " + mastery)
        kind = s(data.get("type"))
        name = s(held.get("name")) + (" +%d" % magic if magic else "")
        named.extend([s(held.get("name")).lower(), s(data.get("name")).lower(), name.lower()])
        attack = {"index": index, "name": name, "bonus": signed_text(hit),
                  "damage": (damage_text(s(data.get("damage")), dmg) + " " + kind).strip(),
                  "notes": ", ".join(notes), "ability": ability, "proficient": proficient, "ranged": ranged,
                  "qty": max(1, i(held.get("qty"), 1))}
        if shots > 0:
            attack["shots"] = shots
        if misfire > 0:
            attack["misfire"] = misfire
        if has_property(props, "burst fire"):
            attack["burst"] = True
        if has_property(props, "ammunition"):
            attack["ammo"] = ammo_kind(s(data.get("name")), firearm)
        if mastery:
            attack["mastery"] = mastery
            attack["masteryText"] = mastery_texts.get(mastery)
            attack["mod"] = mod[ability]
            if mastery == "Topple":
                attack["dc"] = 8 + mod[ability] + prof
        return attack

    for n, v in enumerate(weapons):
        held = o(v)
        data = o(held.get("custom"))
        if not data:
            data = weapon(s(held.get("name")), rules_name)
        if not data:
            continue
        attacks.append(attack_for(held, data, n))
    mastered_only = []
    for name, mastery in mastered:
        if name.lower() in named:
            continue
        data = weapon(name, rules_name)
        mastered_only.append({"name": s(data.get("name")) if data else name, "mastery": mastery,
                              "masteryText": mastery_texts.get(mastery), "known": bool(data)})
    dropped = [to_s(v).lower() for v in a(equipment.get("dropped"))]
    sheet_weapons = a(stats.get("weapons")) if s(c.get("pdf")) else []
    for v in sheet_weapons:
        w = o(v)
        name = s(w.get("name")).strip()
        if not name or s(w.get("from")) == "app" or same(name, "Unarmed Strike") \
                or name.lower() in named or name.lower() in dropped:
            continue
        named.append(name.lower())
        attack = {"index": -3, "name": name[:40],
                  "bonus": signed_text(i(w.get("atk"))) if isnum(w.get("atk")) else "",
                  "damage": s(w.get("damage"))[:40], "notes": s(w.get("notes"))[:80], "fromSheet": True}
        mastery = mastery_of(name, weapon(name, rules_name))
        if mastery:
            attack["mastery"] = mastery
            attack["masteryText"] = mastery_texts.get(mastery)
        attacks.append(attack)

    monk_level = 0
    for e in the_classes:
        if slug(e["name"]) == "monk":
            monk_level = e["level"]
    monk = monk_level > 0
    ability = "dex" if monk and mod["dex"] > mod["str"] else "str"
    dice = "1"
    if monk:
        step = 3 if monk_level >= 17 else 2 if monk_level >= 11 else 1 if monk_level >= 5 else 0
        dice = (["1d6", "1d8", "1d10", "1d12"] if rules_name == "2024" else ["1d4", "1d6", "1d8", "1d10"])[step]
    unarmed_note = ""
    if has_feat(feats, "unarmed fighting"):
        empty = not weapons and not shield
        styled = "1d8" if empty else "1d6"
        if dice == "1" or qint(dice[2:]) < qint(styled[2:]):
            dice = styled
        if not empty:
            unarmed_note = "1d8 with no weapon or shield in hand"
    attacks.append({"index": -1, "name": "Unarmed Strike",
                    "bonus": signed_text(mod[ability] + prof + bonus_of(c, "attack")),
                    "damage": damage_text(dice, mod[ability] + bonus_of(c, "damage")) + " bludgeoning",
                    "notes": unarmed_note, "ability": ability, "proficient": True, "ranged": False})

    # What the character carries, and its weight.
    items = []
    weight = [0.0]

    def carry(name, qty, each):
        for item in items:
            if item["name"] == name:
                item["qty"] += qty
                weight[0] += qty * each
                return
        items.append({"name": name, "qty": qty, "weight": each})
        weight[0] += qty * each

    for v in weapons:
        held = o(v)
        data = o(held.get("custom")) or weapon(s(held.get("name")), rules_name)
        magic = i(held.get("magic"))
        carry(s(held.get("name")) + (" +%d" % magic if magic else ""), max(1, i(held.get("qty"), 1)),
              f(data.get("weight")))
    if wearing:
        magic = i(worn.get("magic"))
        carry(s(armor_data.get("name")) + (" +%d" % magic if magic else ""), 1,
              f(armor_data.get("weight"), f(worn.get("weight"))))
    if shield:
        magic = i(o(equipment.get("shield")).get("magic"))
        carry("Shield" + (" +%d" % magic if magic else ""), 1, 6.0)
    for v in a(equipment.get("items")):
        item = o(v)
        carry(s(item.get("name")), max(0, i(item.get("qty"), 1)), f(item.get("weight")))
    attuned = []
    for v in a(equipment.get("magic")):
        item = o(v)
        carry(s(item.get("name")), 1, f(magic_item(s(item.get("name"))).get("weight")))
        if b(item.get("attuned")):
            attuned.append(item.get("name"))
    if len(attuned) > 3:
        warnings.append("attunement-full")
    coins = o(equipment.get("coins"))
    coin_count = sum(max(0, i(coins.get(k))) for k in ("cp", "sp", "ep", "gp", "pp"))
    total_weight = round((weight[0] + coin_count / 50.0) * 100) / 100
    larger = b(build.get("carryLarger")) or b(stats.get("carryLarger")) or s(species.get("size")) == "Large"
    capacity = abilities["str"]["score"] * 15 * (2 if larger else 1)
    if total_weight > capacity:
        warnings.append("over-capacity")

    speed = s(stats.get("speed"))
    if isnum(build.get("speed")) or (not from_sheet and bonus_of(c, "speed") != 0):
        found = re.search(r"\d+", speed)
        feet = i(build.get("speed")) if isnum(build.get("speed")) else int(found.group(0)) if found else 30
        feet = max(0, feet + feat_sum(feats, rules_name, "speed") + bonus_of(c, "speed"))
        if wearing and i(armor_data.get("strength")) > abilities["str"]["score"]:
            feet -= 10
        speed = "%d ft." % feet

    spellcasting = None
    castings = []
    for e in the_classes:
        cast_with = spell_ability(as_class(c, e))
        if not cast_with:
            continue
        one = {"class": e["name"], "ability": cast_with.upper(),
               "dc": 8 + prof + mod.get(cast_with, 0) + effect_sum(effects, "spellDc") + bonus_of(c, "spellDc"),
               "attack": prof + mod.get(cast_with, 0) + effect_sum(effects, "spellAttack") + bonus_of(c, "spellAttack")}
        if not castings:
            spellcasting = one
        castings.append(one)

    proficiencies = ""
    if build and "skills" in build:
        armor_text, weapon_text = [], []
        for v in armor_prof:
            armor_text.append(capitalized(to_s(v)) + ("" if to_s(v) == "shields" else " armor"))
        granted = list(class_proficiencies(c, "weapons"))
        granted += a(species.get("weapons"))
        granted += a(build.get("weapons"))
        granted += feat_list(feats, rules_name, "weapons")
        granted += [x.lower() for x in extra_profs(c, "weapon")]
        for v in granted:
            w = to_s(v)
            if ":" in w:
                w = "Martial weapons with the %s property" % capitalized(w.split(":", 1)[1])
            elif w in ("simple", "martial", "firearms"):
                w = capitalized(w) + ("" if w == "firearms" else " weapons")
            weapon_text.append(w)
        weapon_text = _unique(weapon_text)
        armor_text = _unique(armor_text)
        proficiencies = "=== ARMOR ===\n%s\n\n=== WEAPONS ===\n%s" % (
            ", ".join(armor_text) if armor_text else "None", ", ".join(weapon_text))
        tools, languages = [], []
        if s(build.get("tools")):
            tools.append(s(build.get("tools")))
        tools += extra_profs(c, "tool")
        if s(build.get("languages")):
            languages.append(s(build.get("languages")))
        languages += extra_profs(c, "language")
        if tools:
            proficiencies += "\n\n=== TOOLS ===\n" + ", ".join(tools)
        if languages:
            proficiencies += "\n\n=== LANGUAGES ===\n" + ", ".join(languages)

    lines = ["* " + to_s(v) for v in a(build.get("features"))]
    for v in a(o(c.get("extras")).get("traits")):
        if not isinstance(v, dict):
            lines.append("* " + to_s(v))
            continue
        uses = s(v.get("uses"))
        lines.append("* " + s(v.get("name")) + (" (" + uses + ")" if uses else ""))
        if s(v.get("text")):
            lines.append(s(v.get("text")))
    sub = s(o(c.get("subclass")).get("name"))
    if sub:
        lines.append("* Subclass: " + sub)
    for v in a(c.get("feats")):
        name = s(v.get("name")) if isinstance(v, dict) else to_s(v)
        if name:
            lines.append("* Feat: " + name)
    for v in a(build.get("feats")):
        if to_s(v):
            lines.append("* Feat: " + to_s(v))
    features = "\n".join(lines) if lines and "skills" in build else ""

    hp = o(c.get("hp"))
    all_dice, dice_count = [], {}
    for e in the_classes:
        die = i(class_data(e["name"]).get("hitDie"))
        if die <= 0:
            continue
        all_dice += [die] * e["level"]
        dice_count[die] = dice_count.get(die, 0) + e["level"]
    all_dice.sort(reverse=True)
    spent_dice = min(hit_dice_used(c), len(all_dice))
    dice_left = all_dice[spent_dice:]
    hit_die = dice_left[0] if dice_left else (all_dice[0] if all_dice else 0)
    die_names = ["d%d" % k for k in sorted(dice_count, reverse=True)]
    dice_total = ["%dd%d" % (dice_count[k], k) for k in sorted(dice_count, reverse=True)]

    styles = styles_of(c)
    sheet_style_names = [known_style(to_s(v)) for v in a(build.get("sheetStyles"))]
    style_list = [{"name": name, "text": style_text(name, rules_name), "sheet": name in sheet_style_names}
                  for name in styles]
    if not s(c.get("pdf")) and len(styles) < style_count(c):
        warnings.append("style-choose")

    return {
        "name": c.get("name"),
        "className": class_name,
        "classLevel": class_text(c) if multiclassed(c) else ("%s %d" % (class_name, level)).strip(),
        "classes": the_classes,
        "castings": castings,
        "background": build.get("background"),
        "race": s(build.get("species")),
        "alignment": build.get("alignment"),
        "player": build.get("player"),
        "xp": "Milestone" if b(c.get("milestone")) else str(i(c.get("xp"))),
        "level": level,
        "rules": rules_name,
        "prof": prof,
        "abilities": abilities,
        "saves": saves,
        "skills": skills,
        "passive": passive,
        "initiative": initiative,
        "ac": ac,
        "acParts": ac_parts,
        "armorWorn": armor_data.get("name") if wearing else None,
        "speed": speed,
        "hpMax": hp.get("max") if "max" in hp else None,
        "hpCurrent": hp.get("current") if "current" in hp else None,
        "hitDice": ", ".join(die_names),
        "hitDiceTotal": " + ".join(dice_total),
        "hitDie": hit_die,
        "hitDiceList": dice_left,
        "hitDiceLeft": len(all_dice) - spent_dice,
        "resources": resources(c, mod),
        "attacks": attacks,
        "masteredNotCarried": mastered_only,
        "coins": {k: i(coins.get(k)) for k in ("cp", "sp", "ep", "gp", "pp")},
        "items": items,
        "attuned": attuned,
        "weightCarried": _number(total_weight),
        "capacity": capacity,
        "pushDragLift": capacity * 2,
        "proficiencies": proficiencies,
        "features": features,
        "spellcasting": spellcasting,
        "slots": build.get("slots"),
        "spellSlots": spell_slots(c),
        "spells": build.get("spells"),
        "warnings": warnings,
        "styles": style_list,
        "styleOptions": style_options(c),
        "styleCount": style_count(c),
    }


def _number(n):
    """As JSON writes a double: 1.0 is 1."""
    return int(n) if float(n).is_integer() else n


def _unique(values):
    out = []
    for v in values:
        if v not in out:
            out.append(v)
    return out


def for_plugin(d):
    """Character::forPlugin: the numbers the bar plugin and Character Keeper roll
    with, kept in extras.app."""
    abilities = {k: {"score": v["score"], "mod": v["mod"]} for k, v in d["abilities"].items()}
    saves = {k: {"value": v["value"], "prof": v["prof"]} for k, v in d["saves"].items()}
    skills = {k: {"value": v["value"], "prof": v["prof"]} for k, v in d["skills"].items()}
    weapons = []
    for at in d["attacks"]:
        if len(weapons) >= 12:
            break
        w = {"name": s(at.get("name"))[:40], "atk": qint(at.get("bonus")), "damage": s(at.get("damage"))[:40]}
        if s(at.get("notes")):
            w["notes"] = s(at.get("notes"))[:80]
        for key in ("shots", "misfire", "burst", "ammo"):
            if key in at:
                w[key] = at[key]
        if s(at.get("mastery")):
            w["mastery"] = at["mastery"]
            for key in ("mod", "dc"):
                if key in at:
                    w[key] = at[key]
        weapons.append(w)
    spells = o(d.get("spellcasting"))
    out = {"level": d["level"], "abilities": abilities, "saves": saves, "skills": skills, "weapons": weapons,
           "initiative": d["initiative"], "ac": d["ac"], "passive": d["passive"], "speed": s(d["speed"])[:30]}
    if spells:
        out["spellAtk"] = spells.get("attack")
        out["spellDc"] = spells.get("dc")
    if len(d["castings"]) > 1:
        out["castings"] = [{"class": e["class"], "dc": e["dc"], "attack": e["attack"]} for e in d["castings"]]
    return out


def stats_from(d):
    """statsFrom in the app's equipment.cpp: a made character's stats."""
    weapons = []
    for n, at in enumerate(d["attacks"]):
        weapons.append({"index": n + 1, "name": at.get("name"), "atk": qint(at.get("bonus")), "damage": at.get("damage")})
        if len(weapons) >= 8:
            break
    cast = o(d.get("spellcasting"))
    return {"abilities": d["abilities"], "saves": d["saves"], "skills": d["skills"], "weapons": weapons,
            "initiative": d["initiative"], "ac": d["ac"], "speed": d["speed"], "passive": d["passive"],
            "spellAtk": cast.get("attack") if cast else None, "spellDc": cast.get("dc") if cast else None,
            "maxHp": d["hpMax"], "currentHp": None, "tempHp": None}


def numbers(character_json):
    """A character's extras.app as the desktop app would write it, for
    Character Keeper to keep up to date after a change here: the JSON, or ""."""
    try:
        c = json.loads(character_json)
    except ValueError:
        return ""
    if not isinstance(c, dict):
        return ""
    return json.dumps(for_plugin(derive(c)))


def sheet_view(character_json):
    """What derive makes of a character, for the pages that show it."""
    try:
        c = json.loads(character_json)
    except ValueError:
        return {}
    return derive(c) if isinstance(c, dict) else {}


# ---------------------------------------------------------------- the builder

CUSTOM = "custom"
XP_FOR_LEVEL = [0, 300, 900, 2700, 6500, 14000, 23000, 34000, 48000, 64000, 85000, 100000, 120000, 140000,
                165000, 195000, 225000, 265000, 305000, 355000]


def clean_text(text, limit=60):
    return simplified(re.sub(r"[\x00-\x1f\x7f]+", " ", s(text)))[:limit]


def _shape(bonuses):
    return sorted([i(bonuses.get(ab)) for ab in ABILITIES if i(bonuses.get(ab)) > 0], reverse=True)


def make_id(name, taken):
    """Backend::insertCharacter's id: the name in lowercase letters and
    dashes, with letters beyond a to z spelled out (Bjørn Ærø:
    bjoern-aeroe) and accents dropped (Zoë: zoe)."""
    base = s(name).lower()
    for x, y in (("\u00e6", "ae"), ("\u00f8", "oe"), ("\u00e5", "aa"), ("\u00df", "ss"), ("\u0153", "oe"),
                 ("\u00fe", "th"), ("\u00f0", "d")):
        base = base.replace(x, y)
    base = unicodedata.normalize("NFKD", base)
    base = "".join(ch for ch in base if not unicodedata.category(ch).startswith("M"))
    base = re.sub(r"[^a-z0-9]+", "-", base)[:30].strip("-") or "character"
    ident, n = base, 2
    while ident in taken:
        ident = "%s-%d" % (base, n)
        n += 1
    return ident


class Builder(object):
    """builder.cpp's Builder, without the waiting: the plan and spell list
    the class needs are fetched by Character Keeper and handed in with take_plan
    and take_spells, and wiki answers with take_entry."""

    def __init__(self):
        self.draft = {}
        self.step = 0
        self.plan = {}
        self.spells = []
        self.lookups = {}
        self.active = False

    # ---- the steps

    def start(self):
        self.draft = {
            "name": "", "player": "", "alignment": "", "rules": "2024", "className": "", "milestone": True,
            "species": "", "speciesName": "", "background": "", "backgroundName": "", "method": "array",
            "rolled": [], "bonuses": {}, "skills": [], "kit": "kit", "bgKit": "kit", "spells": [], "startLevel": 1,
        }
        self.reset_scores()
        self.lookups = {}
        self.step = 0
        self.spells = []
        self.plan = {}
        self.active = True

    def steps(self):
        out = ["basics", "species", "background", "abilities"]
        if self.bonus_rule()["patterns"]:
            out.append("bonuses")
        out.append("skills")
        if self.style_choices() and slug(self.draft.get("className")) == "fighter":
            out.append("style")
        out.append("equipment")
        if s(self.plan.get("spellList")) and self.spells:
            out.append("spells")
        out.append("review")
        return out

    def step_name(self):
        found = self.steps()
        return found[self.step] if 0 <= self.step < len(found) else ""

    def next(self):
        if self.active and self.can_go_on() and self.step_name() != "review":
            self.step = min(self.step + 1, len(self.steps()) - 1)

    def back(self):
        if not self.active:
            return
        if self.step == 0:
            self.active = False
            return
        self.step -= 1

    def class_data(self):
        return class_data(self.draft.get("className"))

    def style_choices(self):
        return [to_s(v) for v in style_options({"className": self.draft.get("className"),
                                                 "rules": self.draft.get("rules")})]

    def species_data(self):
        name = s(self.draft.get("species"))
        if name == CUSTOM:
            return o(self.draft.get("speciesWiki"))
        for v in a(o(rules().get("species")).get(s(self.draft.get("rules")))):
            if s(o(v).get("name")) == name:
                return o(v)
        return {}

    def background_data(self):
        name = s(self.draft.get("background"))
        if name == CUSTOM:
            return o(self.draft.get("backgroundWiki"))
        for v in a(o(rules().get("backgrounds")).get(s(self.draft.get("rules")))):
            if s(o(v).get("name")) == name:
                return o(v)
        return {}

    def own_background(self):
        return s(self.draft.get("background")) == CUSTOM and not a(self.background_data().get("skills"))

    def classes(self):
        out = []
        found = o(rules().get("classes"))
        for key in sorted(found):
            c = o(found[key])
            if not class_in_rules(key, s(self.draft.get("rules"))):
                continue
            out.append({"name": class_title(key), "hitDie": i(c.get("hitDie")),
                        "spellcasting": s(c.get("spellcasting")), "saves": [to_s(v) for v in a(c.get("saves"))]})
        return out

    def species(self):
        return a(o(rules().get("species")).get(s(self.draft.get("rules"))))

    def backgrounds(self):
        return a(o(rules().get("backgrounds")).get(s(self.draft.get("rules"))))

    # ---- choices

    def set(self, key, value):
        if not self.active:
            return
        d = self.draft
        if key in ("name", "player", "alignment", "speciesName", "backgroundName"):
            d[key] = re.sub(r"[\x00-\x1f\x7f]+", " ", s(value))[:30 if key == "alignment" else 60]
            if key in ("speciesName", "backgroundName"):
                kind = "species" if key == "speciesName" else "background"
                d.pop(kind + "Ref", None)
                if kind + "Wiki" in d or self.lookups.get(kind):
                    d.pop(kind + "Wiki", None)
                    self.lookups.pop(kind, None)
                    d["bonuses"] = {}
        elif key == "rules":
            r = "2014" if value == "2014" else "2024"
            if r == d.get("rules"):
                return
            d["rules"] = r
            if not class_in_rules(slug(d.get("className")), r):
                d["className"] = ""
            d["species"] = ""
            d["background"] = ""
            d["bonuses"] = {}
            d["skills"] = []
            d["spells"] = []
            d.pop("style", None)
            self.plan, self.spells = {}, []
        elif key == "className":
            if not class_data(value) or not class_in_rules(slug(value), s(d.get("rules"))):
                return
            if value != d.get("className"):
                self.plan, self.spells = {}, []
            d["className"] = s(value)
            d["skills"] = []
            d.pop("style", None)
            d["spells"] = []
        elif key == "startLevel":
            d["startLevel"] = clamp(i(value, 1) if isnum(value) else qint(value), 1, 20)
        elif key == "milestone":
            d["milestone"] = b(value)
        elif key in ("species", "background"):
            name = s(value)
            known = name == CUSTOM or any(
                s(o(v).get("name")) == name
                for v in a(o(rules().get("species" if key == "species" else "backgrounds")).get(s(d.get("rules")))))
            if not known:
                return
            d[key] = name
            d.pop(key + "Ref", None)
            d["bonuses"] = {}
            d["skills"] = []
        elif key == "method":
            if value not in ("array", "pointbuy", "roll", "manual"):
                return
            d["method"] = value
            self.reset_scores()
        elif key == "style":
            if value not in self.style_choices():
                return
            d["style"] = value
        elif key in ("kit", "bgKit"):
            d[key] = "gold" if value == "gold" else "kit"

    def reset_scores(self):
        method = s(self.draft.get("method"))
        if method == "pointbuy":
            base = {ab: 8 for ab in ABILITIES}
        elif method == "manual":
            # Scores rolled at the table, typed in: each starts at 10.
            base = {ab: 10 for ab in ABILITIES}
        else:
            pool = a(self.draft.get("rolled")) if method == "roll" else a(rules().get("standardArray"))
            base = {ab: (i(pool[n]) if len(pool) == 6 else 10) for n, ab in enumerate(ABILITIES)}
        self.draft["base"] = base

    def rolls_used(self):
        """How many times the scores were rolled (a draft from before rerolls
        counts its roll as one)."""
        used = i(self.draft.get("rolls"))
        return used if used else (1 if len(a(self.draft.get("rolled"))) == 6 else 0)

    def roll(self, rng=None):
        """4d6 six times, keeping the highest three. Up to MAX_ROLLS times,
        as many tables allow: each roll replaces the last, which is gone."""
        if not self.active or self.rolls_used() >= MAX_ROLLS:
            return
        used = self.rolls_used()
        rng = rng or random.SystemRandom()
        rolled = []
        for _ in range(6):
            dice = sorted(rng.randint(1, 6) for _ in range(4))
            rolled.append(sum(dice[1:]))
        self.draft["rolled"] = rolled
        self.draft["rolls"] = used + 1
        self.draft["method"] = "roll"
        self.reset_scores()

    def points_left(self):
        if s(self.draft.get("method")) != "pointbuy":
            return 0
        cost = o(o(rules().get("pointBuy")).get("cost"))
        spent = sum(i(cost.get(str(i(o(self.draft.get("base")).get(ab))))) for ab in ABILITIES)
        return i(o(rules().get("pointBuy")).get("budget")) - spent

    def set_score(self, ability, value):
        """A score typed in, for scores rolled with the table's own dice."""
        if not self.active or ability not in ABILITIES or s(self.draft.get("method")) != "manual":
            return
        try:
            n = int(str(value).strip())
        except ValueError:
            return
        base = dict(o(self.draft.get("base")))
        base[ability] = clamp(n, MANUAL_LOW, MANUAL_HIGH)
        self.draft["base"] = base

    def change_score(self, ability, delta):
        if not self.active or ability not in ABILITIES or not delta:
            return
        base = dict(o(self.draft.get("base")))
        if s(self.draft.get("method")) == "manual":
            base[ability] = clamp(i(base.get(ability)) + (1 if delta > 0 else -1), MANUAL_LOW, MANUAL_HIGH)
            self.draft["base"] = base
            return
        if s(self.draft.get("method")) == "pointbuy":
            now = i(base.get(ability))
            to = clamp(now + (1 if delta > 0 else -1), 8, 15)
            if to == now:
                return
            base[ability] = to
            self.draft["base"] = base
            if self.points_left() < 0:
                base[ability] = now
                self.draft["base"] = dict(base)
            return
        # An array or a roll keeps its six numbers: raising one swaps it
        # with the next higher number (lowering, the next lower), past any
        # equal to it, so a tie never swallows a press. Of two that hold
        # that number, the first in the abilities' order.
        mine = i(base.get(ability))
        others = [ab for ab in ABILITIES if ab != ability]
        if delta > 0:
            higher = [ab for ab in others if i(base.get(ab)) > mine]
            if not higher:
                return
            other = min(higher, key=lambda ab: (i(base.get(ab)), ABILITIES.index(ab)))
        else:
            lower = [ab for ab in others if i(base.get(ab)) < mine]
            if not lower:
                return
            other = max(lower, key=lambda ab: (i(base.get(ab)), -ABILITIES.index(ab)))
        base[ability], base[other] = base.get(other), base.get(ability)
        self.draft["base"] = base

    def bonus_rule(self):
        r = s(self.draft.get("rules"))
        fixed, allowed, patterns = {}, [], []
        two_one = [[2, 1], [1, 1, 1]]
        if r == "2024":
            allowed = [to_s(v) for v in a(self.background_data().get("abilities"))]
            if len(allowed) != 3 and s(self.draft.get("background")) == CUSTOM:
                allowed = list(ABILITIES)
            if s(self.draft.get("background")):
                patterns = two_one
        elif s(self.draft.get("species")) == CUSTOM and "bonus" not in self.species_data():
            allowed = list(ABILITIES)
            patterns = two_one
        else:
            sp = self.species_data()
            fixed = o(sp.get("bonus"))
            points = a(o(sp.get("choose")).get("points"))
            if points:
                allowed = [ab for ab in ABILITIES if ab not in fixed]
                patterns = [points]
        chosen = o(self.draft.get("bonuses"))
        now = _shape(chosen)
        valid = not patterns or any([i(n) for n in p] == now for p in patterns)
        return {"fixed": fixed, "allowed": allowed, "patterns": patterns, "chosen": chosen, "valid": valid}

    def change_bonus(self, ability, delta):
        rule = self.bonus_rule()
        if not self.active or ability not in rule["allowed"]:
            return
        most = total = count = 0
        for p in rule["patterns"]:
            most = max([most] + [i(n) for n in p])
            total = max(total, sum(i(n) for n in p))
            count = max(count, len(p))
        bonuses = dict(o(self.draft.get("bonuses")))
        to = clamp(i(bonuses.get(ability)) + (1 if delta > 0 else -1), 0, most)
        trial = dict(bonuses)
        if to == 0:
            trial.pop(ability, None)
        else:
            trial[ability] = to
        if sum(i(trial.get(ab)) for ab in ABILITIES) > total or len(_shape(trial)) > count or trial == bonuses:
            return
        self.draft["bonuses"] = trial

    def scores(self):
        rule = self.bonus_rule()
        chosen = o(self.draft.get("bonuses"))
        out = {}
        for ab in ABILITIES:
            base = i(o(self.draft.get("base")).get(ab), 10)
            bonus = i(rule["fixed"].get(ab)) + i(chosen.get(ab))
            score = min(20, base + bonus)
            out[ab] = {"base": base, "bonus": bonus, "score": score, "mod": modifier(score)}
        return out

    def fixed_skills(self):
        out = []
        if not self.own_background():
            out += [to_s(v) for v in a(self.background_data().get("skills"))]
        out += [to_s(v) for v in a(self.species_data().get("skills"))]
        return _unique(out)

    def skill_rule(self):
        cls = self.class_data()
        is2024 = s(self.draft.get("rules")) == "2024"
        class_list = [to_s(v) for v in a(cls.get("skills2024" if is2024 and "skills2024" in cls else "skills"))]
        class_count = i(cls.get("skillCount"))
        choose = o(self.species_data().get("choose"))
        extra_count = i(choose.get("skills"))
        extra_list = [to_s(v) for v in a(choose.get("skillsFrom"))]
        every = sorted(o(rules().get("skills")))
        if extra_count > 0 and not extra_list:
            extra_list = list(every)
        if self.own_background():
            extra_count += 2
            extra_list = list(every)
        fixed = self.fixed_skills()
        class_list = [x for x in class_list if x not in fixed]
        extra_list = [x for x in extra_list if x not in fixed]
        return {"fixed": fixed, "classList": class_list, "classCount": class_count, "extraList": extra_list,
                "extraCount": extra_count, "chosen": [to_s(v) for v in a(self.draft.get("skills"))],
                "required": class_count + extra_count}

    def toggle_skill(self, skill):
        if not self.active:
            return
        rule = self.skill_rule()
        chosen = list(rule["chosen"])
        if skill in chosen:
            chosen = [x for x in chosen if x != skill]
        else:
            if skill not in rule["classList"] and skill not in rule["extraList"]:
                return
            trial = chosen + [skill]
            only_class = sum(1 for x in trial if x in rule["classList"] and x not in rule["extraList"])
            only_extra = sum(1 for x in trial if x in rule["extraList"] and x not in rule["classList"])
            if len(trial) > rule["required"] or only_class > rule["classCount"] or only_extra > rule["extraCount"]:
                return
            chosen = trial
        self.draft["skills"] = chosen

    def toggle_spell(self, spell):
        spell = o(spell)
        name = clean_text(spell.get("name"))
        level = i(spell.get("level"))
        if not self.active or not name or level > max(1, i(self.plan.get("spellMax"))):
            return
        chosen = list(a(self.draft.get("spells")))
        for n, entry in enumerate(chosen):
            if s(o(entry).get("name")) == name:
                del chosen[n]
                self.draft["spells"] = chosen
                return
        if len(chosen) >= 20:
            return
        entry = {"name": name, "level": level}
        for key in ("time", "range", "duration", "components"):
            entry[key] = clean_text(spell.get(key), 40)
        chosen.append(entry)
        self.draft["spells"] = chosen

    def can_go_on(self):
        step = self.step_name()
        d = self.draft
        if step == "basics":
            return bool(s(d.get("name")).strip()) and bool(self.class_data())
        if step == "species":
            return bool(s(d.get("speciesName")).strip()) if d.get("species") == CUSTOM else bool(self.species_data())
        if step == "background":
            return bool(s(d.get("backgroundName")).strip()) if d.get("background") == CUSTOM \
                else bool(self.background_data())
        if step == "abilities":
            return d.get("method") != "roll" or len(a(d.get("rolled"))) == 6
        if step == "bonuses":
            return self.bonus_rule()["valid"]
        if step == "style":
            return d.get("style") in self.style_choices()
        if step == "skills":
            rule = self.skill_rule()
            pickable = _unique(rule["classList"] + rule["extraList"])
            return len(rule["chosen"]) >= min(rule["required"], len(pickable))
        return True

    def hp(self):
        die = i(self.class_data().get("hitDie"), 8)
        con = self.scores()["con"]["mod"]
        feat = s(self.background_data().get("feat"))
        tough = hp_per_level_of_feat(feat, s(self.draft.get("rules"))) if feat else 0
        return max(1, die + con + i(self.species_data().get("hpPerLevel")) + tough)

    # ---- what comes back from the wiki

    def take_plan(self, class_name, rules_name, plan):
        if class_name == self.draft.get("className") and rules_name == self.draft.get("rules"):
            self.plan = o(plan)

    def take_spells(self, class_name, rules_name, spells):
        if class_name == self.draft.get("className") and rules_name == self.draft.get("rules"):
            self.spells = a(spells)

    def look_up(self, kind):
        """Before asking the wiki: the name to ask for, or ""."""
        if not self.active or kind not in ("species", "background") or self.draft.get(kind) != CUSTOM:
            return ""
        name = simplified(self.draft.get(kind + "Name"))
        if not name or self.lookups.get(kind) == "searching":
            return ""
        self.draft.pop(kind + "Wiki", None)
        self.draft.pop(kind + "Ref", None)
        self.lookups[kind] = "searching"
        return name

    def pick_entry(self, kind, entry):
        """A species or background from the wikis' and Open5e's lists: the
        ref to read, or ""."""
        entry = o(entry)
        name = clean_text(entry.get("name"))
        source = s(entry.get("from"))
        ref = s(entry.get("ref"))[:100]
        if not self.active or kind not in ("species", "background") or not name or not ref \
                or source not in ("fandom", "wikidot", "open5e"):
            return ""
        self.draft[kind] = CUSTOM
        self.draft[kind + "Name"] = name
        self.draft[kind + "Ref"] = source + ":" + ref
        self.draft.pop(kind + "Wiki", None)
        self.draft["bonuses"] = {}
        self.draft["skills"] = []
        self.lookups[kind] = "searching"
        return self.draft[kind + "Ref"]

    def take_entry(self, kind, asked, found, error=""):
        """What the wiki said of a species or background asked for by name
        (asked is the name) or picked from a list (asked is its ref)."""
        if not self.active or kind not in ("species", "background"):
            return
        now = s(self.draft.get(kind + "Ref")) or simplified(self.draft.get(kind + "Name"))
        if now != asked:
            return
        if isinstance(found, dict) and found:
            self.draft[kind + "Wiki"] = found
            self.lookups[kind] = "found"
            self.draft["bonuses"] = {}
            self.draft["skills"] = []
        else:
            self.lookups[kind] = "offline" if error in ("wiki-unavailable", "offline", "network") else "missing"

    # ---- the character

    def character(self):
        d = self.draft
        r = s(d.get("rules"))
        class_name = s(d.get("className"))
        cls = self.class_data()
        sp = self.species_data()
        bg = self.background_data()
        custom_species = d.get("species") == CUSTOM and not sp
        custom_background = d.get("background") == CUSTOM and not bg
        scores = self.scores()
        abilities = {ab: scores[ab]["score"] for ab in ABILITIES}
        skills = self.fixed_skills()
        for v in a(d.get("skills")):
            if v not in skills:
                skills.append(v)
        features = []
        for lv in a(self.plan.get("levels")):
            for ft in a(o(lv).get("features")):
                features.append("%s: %s" % (class_name, to_s(ft)))
        species_name = clean_text(d.get("speciesName")) if custom_species else s(sp.get("name"))
        for t in a(sp.get("traits")):
            features.append("%s: %s" % (species_name, to_s(t)))
        for v in a(sp.get("speeds")):
            parts = to_s(v).split(" ")
            features.append("%s: %s ft. %s speed" % (species_name, " ".join(parts[1:2]), parts[0]))
        feats = [bg.get("feat")] if not custom_background and s(bg.get("feat")) else []
        slot_list = [i(n) if isnum(n) else qint(n) for n in a(self.plan.get("slots"))]
        build = {
            "species": species_name,
            "background": clean_text(d.get("backgroundName")) if custom_background else s(bg.get("name")),
            "alignment": clean_text(d.get("alignment"), 30),
            "player": clean_text(d.get("player")),
            "speed": i(sp.get("speed"), 30),
            "size": s(sp.get("size"), "Medium") or "Medium",
            "carryLarger": s(sp.get("name")) == "Goliath" or b(sp.get("carryLarger")),
            "ignoresLoading": b(sp.get("ignoresLoading")),
            "abilities": abilities,
            "saves": cls.get("saves"),
            "skills": skills,
            "expertise": [],
            "tools": "" if custom_background else s(bg.get("tool")),
            "languages": "Common; " + s(bg.get("languages")) if s(bg.get("languages")) else "Common",
            "features": features,
            "feats": feats,
            "styles": [d["style"]] if d.get("style") in self.style_choices() and "style" in self.steps() else [],
            "slots": slot_list,
            "spells": a(d.get("spells")),
        }
        if d.get("species") == CUSTOM and sp:
            build["weapons"] = sp.get("weapons")
            build["armor"] = sp.get("armor")
            if i(sp.get("hpPerLevel")) > 0:
                build["hpPerLevel"] = i(sp.get("hpPerLevel"))
        sources = {}

        def linkable(url):
            url = s(url)
            return len(url) < 300 and (url.startswith("https://dnd-5e.fandom.com/")
                                       or url.startswith("https://dnd2024.wikidot.com/"))

        if linkable(sp.get("url")):
            sources["species"] = sp.get("url")
        if linkable(bg.get("url")):
            sources["background"] = bg.get("url")
        if sources:
            build["sources"] = sources

        if d.get("kit") == "kit":
            equipment = kit(class_name, r)
        else:
            equipment = {"coins": {"gp": i(cls.get("startingGold"))}}
        coins = dict(o(equipment.get("coins")))
        bg_kit = not custom_background and a(bg.get("kit")) and d.get("bgKit") != "gold"
        if bg_kit:
            extra = kit_of(bg.get("kit"), r)
            weapons = list(a(equipment.get("weapons")))
            for w in extra["weapons"]:
                for held in weapons:
                    if held.get("name") == w.get("name"):
                        held["qty"] = i(held.get("qty"), 1) + i(w.get("qty"), 1)
                        break
                else:
                    weapons.append(w)
            equipment["weapons"] = weapons
            items = list(a(equipment.get("items")))
            for it in extra["items"]:
                for have in items:
                    if have.get("name") == it.get("name"):
                        have["qty"] = i(have.get("qty")) + i(it.get("qty"))
                        break
                else:
                    items.append(it)
            equipment["items"] = items
            coins["gp"] = i(coins.get("gp")) + i(bg.get("kitGold"))
        else:
            coins["gp"] = i(coins.get("gp")) + (50 if r == "2024" else 10)
        equipment["coins"] = coins
        hp = self.hp()
        return {"name": clean_text(d.get("name")), "className": class_name, "rules": r,
                "milestone": b(d.get("milestone")), "level": 1, "sheetLevel": 1, "xp": 0,
                "hp": {"max": hp, "current": hp}, "build": build, "equipment": equipment}

    def preview(self):
        if not self.active or not self.class_data():
            return {}
        return derive(self.character())

    def create(self, taken):
        """Backend::addCharacter: the character as the list keeps it, with
        its id, numbers and stats; None when it can't be made yet."""
        if not self.active:
            return None
        made = self.character()
        if not made["name"] or not class_data(made["className"]):
            return None
        hp = clamp(made["hp"]["max"], 1, 999)
        c = {"id": make_id(made["name"], set(taken)), "name": made["name"], "className": made["className"],
             "xp": 0, "milestone": made["milestone"], "level": 1, "sheetLevel": 1,
             "rules": "2024" if made["rules"] == "2024" else "2014", "pdf": "",
             "build": made["build"], "equipment": made["equipment"],
             "hp": {"max": hp, "current": hp, "temp": 0}}
        derived = derive(c)
        c["stats"] = stats_from(derived)
        c["extras"] = {"app": for_plugin(derived)}
        start = clamp(i(self.draft.get("startLevel"), 1), 1, 20)
        if start > 1:
            c["level"] = start
            if not c["milestone"]:
                c["xp"] = XP_FOR_LEVEL[start - 1]
        self.active = False
        return c

    def view(self):
        """Everything the builder page shows, in one answer."""
        if not self.active:
            return {"active": False}
        rule = self.bonus_rule()
        return {
            "active": True, "draft": self.draft, "steps": self.steps(), "step": self.step,
            "stepName": self.step_name(), "canGoOn": self.can_go_on(), "classes": self.classes(),
            "species": self.species(), "backgrounds": self.backgrounds(), "plan": self.plan,
            "spells": self.spells, "lookups": self.lookups, "scores": self.scores(),
            "pointsLeft": self.points_left(), "rollsLeft": MAX_ROLLS - self.rolls_used(), "bonusRule": rule, "skillRule": self.skill_rule(),
            "styleChoices": self.style_choices(), "hp": self.hp(), "preview": self.preview(),
            "speciesData": self.species_data(), "backgroundData": self.background_data(),
            "styleTexts": {name: style_text(name, s(self.draft.get("rules"))) for name in self.style_choices()},
            "classKit": _kit_names(kit(s(self.draft.get("className")), s(self.draft.get("rules")))),
            "classGold": i(self.class_data().get("startingGold")),
            "backgroundKit": [to_s(v) for v in _unique(a(self.background_data().get("kit")))],
            "backgroundGold": i(self.background_data().get("kitGold")),
        }


def _kit_names(equipment):
    """A class's kit as it reads: "Chain Mail", "8 Javelin"..."""
    out = []
    if o(equipment.get("armor")):
        out.append(s(o(equipment.get("armor")).get("name")))
    if isinstance(equipment.get("shield"), dict):
        out.append("Shield")
    for v in a(equipment.get("weapons")) + a(equipment.get("items")):
        qty = i(o(v).get("qty"), 1)
        out.append(("%d %s" % (qty, s(o(v).get("name")))) if qty > 1 else s(o(v).get("name")))
    return out


builder = Builder()


def build(action, *args):
    """One call from the builder page: does action with args, and answers
    with the view. start, cancel, next, back, set, roll, change_score, set_score,
    change_bonus, toggle_skill, toggle_spell, take_plan, take_spells,
    take_entry; look_up and pick_entry answer {view, ask}."""
    ask = ""
    if action == "cancel":
        builder.active = False
    elif action in ("look_up", "pick_entry"):
        ask = getattr(builder, action)(*args)
    elif action in ("start", "next", "back", "set", "roll", "change_score", "set_score", "change_bonus", "toggle_skill",
                    "toggle_spell", "take_plan", "take_spells", "take_entry"):
        getattr(builder, action)(*args)
    view = builder.view()
    if action in ("look_up", "pick_entry"):
        view["ask"] = ask
    return view


def create(taken):
    """Makes the drafted character: its JSON for the list, or ""."""
    made = builder.create([s(t) for t in a(taken)])
    return json.dumps(made) if made else ""


# ---------------------------------------------------------------- changes, as the app makes them

MAX_WEAPONS, MAX_ITEMS, MAX_MAGIC, MAX_EXTRAS, MAX_OWN_SPELLS = 30, 200, 50, 100, 60
BONUS_KEYS = ["initiative", "speed", "attack", "damage", "saves", "spellDc", "spellAttack", "passive"]
PROF_TYPES = ["skill", "expertise", "save", "armor", "weapon", "tool", "language"]
SKILLS = [k for k, _ in SKILL_ABILITY]


def _custom_weapon(raw):
    """customWeapon in the app's equipment.cpp: a weapon of one's own."""
    raw = o(raw)
    damage = s(raw.get("damage")).strip().lower()
    if not re.match(r"^(\d{1,2}d\d{1,3}|\d{1,3})$", damage):
        return {}
    props = []
    for p in a(raw.get("properties")):
        text = clean_text(to_s(p), 30).lower()
        if text and len(props) < 8:
            props.append(text)
    return {"damage": damage, "type": clean_text(raw.get("type"), 20).lower(), "ranged": b(raw.get("ranged")),
            "category": "simple" if s(raw.get("category")) == "simple" else "martial", "properties": props,
            "weight": clamp(f(raw.get("weight")), 0.0, 100.0)}


def _toughness(c, feat, sign):
    """The hit points a feat such as Tough adds at the character's level."""
    if s(c.get("pdf")):
        return
    per = hp_per_level_of_feat(feat, rules_of(c))
    hp = dict(o(c.get("hp")))
    if per == 0 or i(hp.get("max")) <= 0:
        return
    change = sign * per * level_of(c)
    hp["max"] = max(1, i(hp.get("max")) + change)
    hp["current"] = clamp(i(hp.get("current")) + change, 0, hp["max"])
    c["hp"] = hp


def _equipment_change(c, e, action, args):
    """The app's addEquipment, changeEquipment, changeAcBonus, toggleStyle,
    changeBonus, addExtra, removeExtra and saveFeature, on c and its
    equipment e: True when something changed, or an error's name."""
    if action == "add_equipment":
        entry = o(args[0])
        kind = s(entry.get("kind"))
        name = clean_text(entry.get("name"))
        if not name and kind != "shield":
            return False
        if kind == "weapon":
            lst = a(e.get("weapons"))
            if len(lst) >= MAX_WEAPONS:
                return "full"
            held = {"name": name, "magic": clamp(i(entry.get("magic")), 0, 3)}
            dropped = [v for v in a(e.get("dropped")) if not same(v, name)]
            if dropped:
                e["dropped"] = dropped
            else:
                e.pop("dropped", None)
            if "custom" not in entry and held["magic"] == 0:
                for n, other in enumerate(lst):
                    other = o(other)
                    if same(other.get("name"), name) and i(other.get("magic")) == 0 and "custom" not in other:
                        other = dict(other)
                        other["qty"] = min(99, i(other.get("qty"), 1) + 1)
                        lst[n] = other
                        e["weapons"] = lst
                        return True
            if "custom" in entry:
                custom = _custom_weapon(entry.get("custom"))
                if not custom:
                    return "damage"
                held["custom"] = custom
            elif not weapon(name, rules_of(c)):
                return False
            e["weapons"] = lst + [held]
            return True
        if kind == "armor":
            known = armor(name)
            if not known:
                return False
            e["armor"] = {"name": known.get("name"), "magic": 0}
            return True
        if kind == "shield":
            if isinstance(e.get("shield"), dict):
                return False
            e["shield"] = {"magic": 0}
            return True
        if kind == "magic":
            lst = a(e.get("magic"))
            if len(lst) >= MAX_MAGIC:
                return "full"
            known = magic_item(name)
            item = {"name": s(known.get("name")) if known else name, "attuned": False}
            if not known and "wiki" in entry:
                wiki = o(entry.get("wiki"))
                item["attunement"] = b(wiki.get("attunement"))
                item["effect"] = checked_effect(o(wiki.get("effect")))
                url = s(wiki.get("url"))
                if (url.startswith("https://dnd-5e.fandom.com/wiki/") or url.startswith("https://dnd2024.wikidot.com/magic-item:")) \
                        and len(url) < 300:
                    item["url"] = url
                rarity = s(wiki.get("rarity"))
                if len(rarity) < 20:
                    item["rarity"] = rarity
            e["magic"] = lst + [item]
            return True
        lst = a(e.get("items"))
        qty = clamp(i(entry.get("qty")) if i(entry.get("qty")) > 0 else 1, 1, 9999)
        for n, item in enumerate(lst):
            item = o(item)
            if same(item.get("name"), name):
                item = dict(item)
                item["qty"] = min(9999, i(item.get("qty")) + qty)
                lst[n] = item
                e["items"] = lst
                return True
        if len(lst) >= MAX_ITEMS:
            return "full"
        known = gear(name)
        weight = f(entry.get("weight")) if "weight" in entry else f(known.get("weight"))
        e["items"] = lst + [{"name": s(known.get("name")) if known else name, "qty": qty,
                             "weight": clamp(weight, 0.0, 1000.0)}]
        return True

    if action == "change_equipment":
        kind, index, what = s(args[0]), i(args[1], -1), s(args[2])
        amount = i(args[3]) if len(args) > 3 else 0
        if kind in ("armor", "shield"):
            if not isinstance(e.get(kind), dict):
                return False
            if what == "remove":
                e.pop(kind, None)
                return True
            if what != "magic":
                return False
            worn = dict(e[kind])
            magic = clamp(i(worn.get("magic")) + amount, 0, 3)
            if magic == i(worn.get("magic")):
                return False
            worn["magic"] = magic
            e[kind] = worn
            return True
        list_name = {"weapon": "weapons", "item": "items", "magic": "magic"}.get(kind)
        if not list_name:
            return False
        lst = a(e.get(list_name))
        if index < 0 or index >= len(lst):
            return False
        entry = dict(o(lst[index]))
        if what == "remove" and kind == "weapon" and i(entry.get("qty"), 1) > 1:
            entry["qty"] = i(entry.get("qty")) - 1
            lst[index] = entry
        elif what == "remove":
            del lst[index]
            if kind == "weapon":
                dropped = list(a(e.get("dropped")))
                name = s(entry.get("name"))
                if name and not any(same(v, name) for v in dropped):
                    dropped.append(name)
                    e["dropped"] = dropped[-30:]
        elif kind == "weapon" and what == "magic":
            magic = clamp(i(entry.get("magic")) + amount, 0, 3)
            if magic == i(entry.get("magic")):
                return False
            entry["magic"] = magic
            lst[index] = entry
        elif kind == "weapon" and what == "mastery":
            if rules_of(c) != "2024":
                return False
            name = s(entry.get("name"))
            build = dict(o(c.get("build")))
            chosen = [m for m in a(build.get("masteries")) if not same(o(m).get("weapon"), name)]
            if len(chosen) == len(a(build.get("masteries"))):
                mastery = s(weapon(name, "2024").get("mastery"))
                if not mastery or len(chosen) >= 12:
                    return False
                chosen.append({"weapon": name, "mastery": mastery})
            if chosen:
                build["masteries"] = chosen
            else:
                build.pop("masteries", None)
            c["build"] = build
            return True
        elif kind == "weapon" and what == "proficient":
            data = o(entry.get("custom")) or weapon(s(entry.get("name")), rules_of(c))
            now = entry["proficient"] if isinstance(entry.get("proficient"), bool) else proficient_with(c, data)
            if (not now) == proficient_with(c, data):
                entry.pop("proficient", None)
            else:
                entry["proficient"] = not now
            lst[index] = entry
        elif kind == "item" and what == "qty":
            qty = i(entry.get("qty")) + amount
            if qty <= 0:
                del lst[index]
            else:
                entry["qty"] = min(9999, qty)
                lst[index] = entry
        elif kind == "magic" and what == "attune":
            on = not b(entry.get("attuned"))
            if on and sum(1 for v in lst if b(o(v).get("attuned"))) >= 3:
                return "attunement-full"
            entry["attuned"] = on
            lst[index] = entry
        else:
            return False
        e[list_name] = lst
        return True

    if action == "toggle_style":
        name = s(args[0])
        if not any(s(o(v).get("name")) == name for v in a(rules().get("styles"))):
            return False
        build = dict(o(c.get("build")))
        styles = list(a(build.get("styles")))
        styles = [x for x in styles if x != name] if name in styles else styles + [name]
        build["styles"] = styles
        c["build"] = build
        return True

    if action == "change_bonus":
        key, amount = s(args[0]), i(args[1])
        if key == "ac":
            now = clamp(i(e.get("acBonus")) + amount, -5, 10)
            if now == i(e.get("acBonus")):
                return False
            e["acBonus"] = now
            return True
        if key == "hp":
            if s(c.get("pdf")):
                return False
            hp = dict(o(c.get("hp")))
            most = i(hp.get("max"))
            now = clamp(most + amount, 1, 999)
            if most <= 0 or now == most:
                return False
            hp["max"] = now
            hp["current"] = clamp(i(hp.get("current")) + now - most, 0, now)
            c["hp"] = hp
            return True
        if key not in BONUS_KEYS:
            return False
        extras = dict(o(c.get("extras")))
        bonuses = dict(o(extras.get("bonuses")))
        step = 5 if key == "speed" else 1
        low, high = (-60, 120) if key == "speed" else (-20, 20)
        now = clamp(i(bonuses.get(key)) + amount * step, low, high)
        if now == i(bonuses.get(key)):
            return False
        if now == 0:
            bonuses.pop(key, None)
        else:
            bonuses[key] = now
        extras["bonuses"] = bonuses
        c["extras"] = extras
        return True

    if action == "add_extra":
        entry = o(args[0])
        kind = s(entry.get("kind"))
        name = simplified(s(entry.get("name")).replace("\0", ""))[:200 if kind == "trait" else 60 if kind == "feat" else 80]
        if not name:
            return False
        if kind in ("skill", "expertise") and name not in SKILLS:
            return False
        if kind == "save" and name not in ABILITIES:
            return False
        if kind == "armor":
            name = name.lower()
            if name not in ("light", "medium", "heavy", "shields"):
                return False
        if kind == "feat":
            feats = list(a(c.get("feats")))
            if len(feats) >= 40 or name in feats:
                return False
            c["feats"] = feats + [name]
            _toughness(c, name, 1)
            return True
        extras = dict(o(c.get("extras")))
        if kind == "trait":
            traits = list(a(extras.get("traits")))
            if len(traits) >= MAX_EXTRAS:
                return "full"
            if any(same(s(o(v).get("name")) if isinstance(v, dict) else to_s(v), name) for v in traits):
                return "exists"
            extras["traits"] = traits + [name]
        elif kind in PROF_TYPES:
            profs = list(a(extras.get("profs")))
            if len(profs) >= MAX_EXTRAS:
                return "full"
            if any(s(o(v).get("type")) == kind and same(o(v).get("name"), name) for v in profs):
                return "exists"
            extras["profs"] = profs + [{"type": kind, "name": name}]
        else:
            return False
        c["extras"] = extras
        return True

    if action == "remove_extra":
        kind, index = s(args[0]), i(args[1], -1)
        if kind == "feat":
            feats = list(a(c.get("feats")))
            if 0 <= index < len(feats):
                gone = feats.pop(index)
                c["feats"] = feats
                _toughness(c, s(o(gone).get("name")) if isinstance(gone, dict) else to_s(gone), -1)
                return True
            build = dict(o(c.get("build")))
            more = list(a(build.get("feats")))
            at = index - len(feats)
            if at < 0 or at >= len(more):
                return False
            gone = to_s(more.pop(at))
            build["feats"] = more
            c["build"] = build
            _toughness(c, gone, -1)
            return True
        extras = dict(o(c.get("extras")))
        key = "traits" if kind == "trait" else "profs"
        lst = list(a(extras.get(key)))
        if index < 0 or index >= len(lst):
            return False
        del lst[index]
        extras[key] = lst
        c["extras"] = extras
        return True

    if action == "save_feature":
        index, feature = i(args[0], -1), o(args[1])
        name = clean_text(feature.get("name"), 80)
        if not name:
            return "name"
        text = re.sub(r"[\x00-\x09\x0b-\x1f\x7f]", " ", s(feature.get("text"))[:4000])
        text = re.sub(r"\n{3,}", "\n\n", text).strip()
        entry = {"name": name, "text": text, "uses": clean_text(feature.get("uses"), 80)}
        extras = dict(o(c.get("extras")))
        traits = list(a(extras.get("traits")))
        for n, v in enumerate(traits):
            if n != index and same(s(o(v).get("name")) if isinstance(v, dict) else to_s(v), name):
                return "exists"
        if 0 <= index < len(traits):
            traits[index] = entry
        else:
            if len(traits) >= MAX_EXTRAS:
                return "full"
            traits.append(entry)
        extras["traits"] = traits
        c["extras"] = extras
        return True

    if action == "add_resource":
        name, most, recharge = simplified(args[0])[:40], i(args[1]), s(args[2])
        if not name:
            return "name"
        if any(same(r["name"], name) for r in derive(c)["resources"]):
            return "exists"
        known = known_resource(name, rules_of(c))
        if not known and (most < 1 or most > 99):
            return "max"
        entry = {"name": s(known.get("name")) if known else name}
        if not known:
            entry["max"] = most
            entry["recharge"] = recharge if recharge in ("short", "shortOne") else "long"
        extras = dict(o(c.get("extras")))
        table = dict(o(extras.get("table")))
        custom = list(a(table.get("custom")))
        if len(custom) >= 20:
            return "full"
        table["custom"] = custom + [entry]
        extras["table"] = table
        c["extras"] = extras
        return True

    if action == "remove_resource":
        name = s(args[0])
        extras = dict(o(c.get("extras")))
        table = dict(o(extras.get("table")))
        table["custom"] = [v for v in a(table.get("custom")) if not same(o(v).get("name"), name)]
        used = dict(o(table.get("used")))
        used.pop(name, None)
        table["used"] = used
        extras["table"] = table
        c["extras"] = extras
        return True

    if action == "add_spell":
        spell = o(args[0])
        name = clean_text(spell.get("name"), 80)
        if not name:
            return "name"
        extras = dict(o(c.get("extras")))
        book = dict(o(extras.get("spellbook")))
        own = list(a(book.get("own")))
        if any(same(o(v).get("name"), name) for v in own):
            return "exists"
        if len(own) >= MAX_OWN_SPELLS:
            return "full"
        entry = {"name": name, "level": clamp(i(spell.get("level")), 0, 9)}
        classes = [to_s(x) for x in a(spell.get("classes")) if to_s(x)]
        if classes:
            entry["class"] = clean_text(classes[0], 40)
        for key in ("school", "time", "range", "duration", "components"):
            value = clean_text(spell.get(key), 60)
            if value:
                entry[key] = value
        book["own"] = own + [entry]
        extras["spellbook"] = book
        c["extras"] = extras
        return True

    if action == "remove_spell":
        index = i(args[0], -1)
        extras = dict(o(c.get("extras")))
        book = dict(o(extras.get("spellbook")))
        own = list(a(book.get("own")))
        if index < 0 or index >= len(own):
            return False
        name = s(o(own.pop(index)).get("name"))
        book["own"] = own
        if "prepared" in book:
            book["prepared"] = [v for v in a(book.get("prepared")) if not same(v, name)]
        extras["spellbook"] = book
        c["extras"] = extras
        return True
    if action == "hide_feature":
        # hideFeature in extras.cpp: a sheet's feature out of sight, or back.
        key = simplified(s(args[0]).replace("\x00", ""))[:80]
        hidden = bool(args[1]) if len(args) > 1 else True
        if not key:
            return False
        extras = dict(o(c.get("extras")))
        hidden_list = list(a(extras.get("hiddenFeatures")))
        there = key in hidden_list
        if there == hidden or (hidden and len(hidden_list) >= 200):
            return False
        if hidden:
            hidden_list.append(key)
        else:
            hidden_list = [v for v in hidden_list if v != key]
        extras["hiddenFeatures"] = hidden_list
        c["extras"] = extras
        return True
    return False


def edit(character_json, action, *args):
    """One change to a character, as the desktop app makes it, with the
    numbers worked out again as its save does: {ok, character} or
    {ok: false, error}, where error is "" when nothing changed."""
    try:
        c = json.loads(character_json)
    except ValueError:
        return {"ok": False, "error": "unreadable"}
    if not isinstance(c, dict):
        return {"ok": False, "error": "unreadable"}
    e = dict(o(c.get("equipment")))
    done = _equipment_change(c, e, action, list(args))
    if done is not True:
        return {"ok": False, "error": done if isinstance(done, str) else ""}
    c["equipment"] = e
    derived = derive(c)
    if not s(c.get("pdf")):
        c["stats"] = stats_from(derived)
    extras = dict(o(c.get("extras")))
    extras["app"] = for_plugin(derived)
    c["extras"] = extras
    return {"ok": True, "character": c}


def resource_for(character_json, name):
    """A resource the rules know (Rage, Ki), with its number at the
    character's level: {name, max, recharge}, or {}."""
    try:
        c = json.loads(character_json)
    except ValueError:
        return {}
    known = known_resource(simplified(name), rules_of(o(c)))
    if not known:
        return {}
    r = dict(known)
    r.pop("from", None)
    mods = {k: v["mod"] for k, v in derive(o(c))["abilities"].items()}
    return {"name": s(known.get("name")), "max": resource_max(r, level_of(o(c)), mods), "recharge": s(known.get("recharge"))}


def catalog_lists():
    """The rules' weapons, armor, gear, magic items, styles, feats and
    masteries, for the pages that add them."""
    r = rules()
    return {k: r.get(k) for k in ("weapons", "armor", "gear", "magicItems", "styles", "feats", "masteries", "conditions",
                                  "exhaustion", "reference", "about")}


def added_in_app(c, derived):
    """addedInApp in the app's equipment.cpp: proficiencies, feats and
    traits added here, for writing onto the character's own sheet."""
    skills, expertise, saves, profs = [], [], [], []
    extras = o(c.get("extras"))
    for v in a(extras.get("profs")):
        kind, name = s(o(v).get("type")), s(o(v).get("name"))
        if kind == "skill":
            skills.append(name)
        elif kind == "expertise":
            expertise.append(name)
        elif kind == "save":
            saves.append(name)
        else:
            profs.append({"type": kind, "name": name})
    feats = [{"name": to_s(v), "hpPerLevel": hp_per_level_of_feat(to_s(v).lower(), rules_of(c))} for v in a(c.get("feats"))]
    traits = [{"name": v.get("name"), "text": v.get("text")} if isinstance(v, dict) else {"name": to_s(v)}
              for v in a(extras.get("traits"))]
    return {"prof": derived["prof"], "level": derived["level"], "skills": skills, "expertise": expertise,
            "saves": saves, "profs": profs, "feats": feats, "traits": traits}


# ---------------------------------------------------------------- picture prompts
#
# picturePrompt in the app's pictures.cpp: a prompt to paste into any image
# generator, from the species, classes, how the sheet describes them, what
# they wear and carry, the user's notes and a style line. In English.

SPECIES_HINTS = {
    "giff": "a hippopotamus-headed humanoid",
    "aarakocra": "a bird-like humanoid with feathers and wings",
    "owlin": "an owl-like humanoid with feathers and wings",
    "kenku": "a crow-like humanoid with black feathers",
    "tabaxi": "a cat-like humanoid with fur and a tail",
    "harengon": "a rabbit-like humanoid with long ears",
    "tortle": "a turtle-like humanoid with a shell",
    "loxodon": "an elephant-headed humanoid with a trunk",
    "minotaur": "a bull-headed humanoid with horns",
    "centaur": "a centaur, human above the waist and horse below",
    "satyr": "a satyr, with goat legs and small horns",
    "firbolg": "a tall, gentle giant-kin with a cow-like nose",
    "goliath": "a towering, grey-skinned giant-kin with dark markings",
    "dragonborn": "a dragon-like humanoid with scales and a snout, no wings or tail",
    "kobold": "a small dragon-like humanoid with scales",
    "lizardfolk": "a reptilian humanoid with scales and a tail",
    "tiefling": "a humanoid with horns and a tail",
    "aasimar": "a humanoid with a faint celestial glow",
    "warforged": "a living construct of wood and metal plates",
    "autognome": "a small mechanical gnome-like construct",
    "triton": "a sea-dwelling humanoid with blue-green skin",
    "yuan": "a snake-like humanoid with scaled features",
    "changeling": "a pale humanoid with colourless eyes",
    "plasmoid": "an amorphous humanoid of translucent ooze",
    "thri": "an insect-like humanoid with a hard carapace",
    "hadozee": "an ape-like humanoid with gliding membranes",
    "bugbear": "a hulking, hairy goblinoid with long arms",
    "goblin": "a small goblin with large ears",
    "hobgoblin": "a tall, disciplined goblinoid",
    "orc": "an orc with tusks",
    "genasi": "a humanoid touched by an elemental plane",
}
DEFAULT_PICTURE_STYLE = "Detailed fantasy painting in a storybook style, soft natural light"


def species_hint(species):
    for w in re.findall(r"[a-z]+", s(species).lower()):
        if w in SPECIES_HINTS:
            return SPECIES_HINTS[w]
    return ""


def _article(following):
    return "an" if re.match(r"^[aeiouAEIOU]", following) else "a"


def picture_prompt(c, appearance, full):
    appearance = o(appearance)
    build = o(c.get("build"))
    picture = o(build.get("picture"))
    parts = []
    species = s(build.get("species")).strip() or s(appearance.get("species")).strip()
    classes = []
    for v in classes_of(c):
        name = s(o(v).get("name")).strip().lower()
        sub = s(o(o(v).get("subclass")).get("name")).strip()
        if name:
            classes.append("%s (%s)" % (name, sub) if sub else name)
    who = s(appearance.get("gender")).strip().lower()
    if species:
        hint = species_hint(species)
        who = (who + " " + species + (" (%s)" % hint if hint else "")).strip()
    who = (who + " " + " and ".join(classes)).strip() or "fantasy adventurer"
    subject = "%s, %s %s" % (s(c.get("name")).strip(), _article(who), who)
    age = s(appearance.get("age")).strip()
    if age:
        subject += ", aged %s" % age
    parts.append(subject + ".")
    looks = []
    for key in ("height", "weight", "skin", "eyes", "hair"):
        value = s(appearance.get(key)).strip()
        if not value:
            continue
        if key == "weight" and re.match(r"^\d+$", value):
            value += " lb"
        looks.append("%s: %s" % (key, value))
    if looks:
        parts.append("Looks: %s." % "; ".join(looks))
    text = s(appearance.get("text")).strip()
    if text:
        parts.append(text)
    e = o(c.get("equipment"))
    wearing, weapons = [], []
    armor = s(o(e.get("armor")).get("name")).strip()
    if armor:
        wearing.append(armor.lower())
    if "shield" in e and e.get("shield") is not None:
        wearing.append("a shield")
    for w in a(e.get("weapons")):
        name = s(o(w).get("name")).strip().lower()
        if name and name not in weapons and len(weapons) < 4:
            weapons.append(name)
    if wearing:
        parts.append("Wearing %s." % " and ".join(wearing))
    if weapons:
        parts.append("Armed with %s." % ", ".join(weapons))
    notes = simplified(s(picture.get("notes")))
    if notes:
        parts.append(notes + ("" if notes.endswith(".") else "."))
    parts.append("Full-body picture from head to toe, standing in a setting that suits them." if full
                 else "Head-and-shoulders portrait, facing the viewer.")
    style = simplified(s(picture.get("style")))
    parts.append((style or DEFAULT_PICTURE_STYLE) + ("" if style.endswith(".") else "."))
    return " ".join(parts)


def picture_prompts(character_json, appearance=None):
    """{portrait, full}: the two prompts the app's Picture prompt copies."""
    try:
        c = json.loads(character_json)
    except ValueError:
        return {}
    return {"portrait": picture_prompt(c, appearance, False), "full": picture_prompt(c, appearance, True)}


def picture_notes(build, notes, style):
    """setPictureNotes: the user's notes (up to 1000) and style (200) in
    build.picture; the build back, or None when nothing changed."""
    build = dict(o(build))
    picture = dict(o(build.get("picture")))
    n = re.sub(r"[\x00-\x09\x0b-\x1f\x7f]+", " ", s(notes))[:1000].strip()
    st = simplified(re.sub(r"[\x00-\x09\x0b-\x1f\x7f]+", " ", s(style)))[:200]
    if s(picture.get("notes")) == n and s(picture.get("style")) == st:
        return None
    for key, value in (("notes", n), ("style", st)):
        if value:
            picture[key] = value
        else:
            picture.pop(key, None)
    if picture:
        build["picture"] = picture
    else:
        build.pop("picture", None)
    return build



def guide_url(class_name, rules_name):
    """guideFor in the app's equipment.cpp: a guide to playing the class,
    or "" for a class without one there (Blood Hunter, the Mystic)."""
    key = slug(class_name)
    data = class_data(class_name)
    if not key or not data or data.get("guide", True) is False:
        return ""
    pattern = s(o(rules().get("guides")).get("2024" if rules_name == "2024" else "2014"))
    return pattern.replace("%s", key)
