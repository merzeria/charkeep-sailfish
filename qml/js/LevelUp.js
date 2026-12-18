.pragma library
.import "LevelRules.js" as Rules
.import "Resources.js" as Res
.import "Characters.js" as Chars

// The level-up, as the Omasheet app's wizard does it (src/backend.cpp
// there): one level at a time, to a class the character has or a new one,
// with hit points, an ability increase or a feat, a subclass, weapon
// masteries and new spells where the level brings them. sheet.py works out
// the plan and writes the sheet; this file decides the steps and what the
// character list keeps afterwards.

var ABILITIES = ["str", "dex", "con", "int", "wis", "cha"]

function slug(name) {
  var text = String(name || "").toLowerCase().trim()
  if (Rules.CLASSES[text]) return text
  if (/\bblood\s*hunter\b/.test(text)) return "blood"
  if (/\bmystic\b/.test(text)) return "mystic"
  return Res.classKey(text)
}

function classTitle(key) {
  return Rules.CLASSES[key] ? Rules.CLASSES[key].title : String(key || "")
}

function sheetLevel(c) {
  return Math.max(1, Math.min(20, Math.floor(Number(c && c.sheetLevel) || Chars.levelOf(c))))
}

// The level the next level-up takes the character to, or 0: one level at
// a time, so each level's choices are its own. A milestone character
// levels when the table says so.
function target(c) {
  if (!c) return 0
  var sheet = sheetLevel(c)
  if (sheet >= 20) return 0
  return Chars.levelOf(c) > sheet || c.milestone ? sheet + 1 : 0
}

// A level waiting: XP past the sheet's level.
function due(c) {
  return !!c && !c.milestone && Chars.levelOf(c) > sheetLevel(c)
}

function scores(c) {
  var stats = Chars.statsOf(c)
  var out = {}
  for (var i = 0; i < ABILITIES.length; i++) {
    var a = ABILITIES[i]
    var built = c && c.build && c.build.abilities && c.build.abilities[a]
    var s = typeof built === "number" ? built : stats && stats.abilities[a] ? stats.abilities[a].score : null
    if (typeof s === "number") out[a] = s
  }
  return out
}

// Abilities short of 13 for a class, as multiclassing asks.
function missingFor(key, have) {
  var req = Rules.CLASSES[key] ? Rules.CLASSES[key].requires || {} : {}
  var out = []
  var all = req.all || [], any = req.any || []
  for (var i = 0; i < all.length; i++)
    if (have[all[i]] !== undefined && have[all[i]] < 13) out.push(all[i])
  if (any.length > 0) {
    var ok = false, known = false
    for (var j = 0; j < any.length; j++) {
      if (have[any[j]] === undefined) continue
      known = true
      if (have[any[j]] >= 13) ok = true
    }
    if (known && !ok) out.push(any.join("/"))
  }
  return out
}

function inRules(key, rules) {
  var r = Rules.CLASSES[key] ? Rules.CLASSES[key].rules : ""
  return r === "both" || r === rules
}

// The classes to level: the character's own, then the others it could
// take up, each {name, key, level, own, missing}.
function classOptions(c) {
  var have = Res.classesOf(c)
  var abilities = scores(c)
  var out = [], seen = {}, ownMissing = []
  for (var i = 0; i < have.length; i++) {
    var key = slug(have[i].name)
    seen[key] = true
    ownMissing = ownMissing.concat(missingFor(key, abilities))
    out.push({ name: have[i].name, key: key, level: have[i].level, own: true, missing: [] })
  }
  var keys = Object.keys(Rules.CLASSES).sort()
  for (var k = 0; k < keys.length; k++) {
    if (seen[keys[k]] || !inRules(keys[k], Chars.rulesOf(c))) continue
    var missing = missingFor(keys[k], abilities)
    for (var m = 0; m < ownMissing.length; m++) if (missing.indexOf(ownMissing[m]) < 0) missing.push(ownMissing[m])
    out.push({ name: classTitle(keys[k]), key: keys[k], level: 0, own: false, missing: missing })
  }
  return out
}

// A fresh level-up for the character: lv is the whole state, and every
// change makes a new one (QML sees a new object).
function start(c) {
  var to = target(c)
  if (!to) return null
  var first = Res.classesOf(c)[0]
  return levelClass({ id: c.id, from: sheetLevel(c), to: to, rules: Chars.rulesOf(c) }, c, first.name)
}

function copy(lv) { return JSON.parse(JSON.stringify(lv)) }

function levelClass(lv, c, name) {
  var out = copy(lv)
  out.className = name
  out.classFrom = 0
  var have = Res.classesOf(c)
  for (var i = 0; i < have.length; i++)
    if (slug(have[i].name) === slug(name)) out.classFrom = have[i].level
  out.classTo = Math.min(20, out.classFrom + (out.to - out.from))
  out.plan = null
  out.choices = { asiMode: "scores" }
  out.lists = {}
  out.steps = ["class"]
  out.step = 0
  return out
}

// The plan from sheet.py, filled in where there's no sheet to read.
function withPlan(lv, c, plan) {
  var out = copy(lv)
  plan = plan || {}
  if (!plan.abilities || Object.keys(plan.abilities).length === 0) plan.abilities = scores(c)
  if (!c.pdf && plan.hitDie > 0) {
    var con = Res.modOf(c, "con")
    var extra = hpPerLevel(c)
    var gained = Math.max(0, (plan.to || out.classTo) - (plan.from || out.classFrom))
    plan.conMod = con
    plan.conKnown = true
    plan.hpExtraPerLevel = extra
    plan.hpAverage = Math.max(1, plan.hitDie / 2 + 1 + con + extra) * gained
  }
  plan.profFrom = Chars.proficiencyBonus(Math.max(1, out.from))
  plan.profTo = Chars.proficiencyBonus(Math.max(1, out.to))
  out.plan = plan
  return withSteps(out, c)
}

function featNames(c) {
  var out = (c && c.feats || []).slice()
  var built = c && c.build && Array.isArray(c.build.feats) ? c.build.feats : []
  for (var i = 0; i < built.length; i++) {
    var n = typeof built[i] === "string" ? built[i] : built[i] && built[i].name
    if (n) out.push(n)
  }
  return out
}

// As the app's Character::hpPerLevel: the species' (a Dwarf's Toughness),
// the build's own (a species from the wiki), and the feats'.
function hpPerLevel(c) {
  var n = Number(c && c.build && c.build.hpPerLevel) || 0
  var edition = c && c.rules === "2024" ? "2024" : "2014"
  var species = c && c.build && typeof c.build.species === "string" ? c.build.species : ""
  if (species && Rules.SPECIES_HP[edition] && Rules.SPECIES_HP[edition].hasOwnProperty(species)) n += Rules.SPECIES_HP[edition][species]
  var feats = featNames(c)
  for (var i = 0; i < feats.length; i++) n += Rules.FEAT_HP[String(feats[i]).toLowerCase()] || 0
  return n
}

// The skills a new class lets the character pick one of.
function skillKeys(lv) {
  if (!lv || lv.classFrom > 0) return []
  var data = Rules.CLASSES[slug(lv.className)]
  return data && data.oneSkill ? data.skills.slice() : []
}

function skillOptions(lv, c) {
  var stats = Chars.statsOf(c)
  var keys = skillKeys(lv)
  return keys.map(function(k) {
    var s = stats && stats.skills[k]
    return { key: k, has: !!(s && s.prof >= 1), chosen: lv.choices.skill === k }
  })
}

function masteryCountFor(key, level) {
  if (level < 1) return 0
  if (key === "fighter") return level >= 16 ? 6 : level >= 10 ? 5 : level >= 4 ? 4 : 3
  if (key === "barbarian") return level >= 10 ? 4 : level >= 4 ? 3 : 2
  if (key === "paladin" || key === "ranger" || key === "rogue") return 2
  return 0
}

// Weapons mastered already: chosen in the app, then as the sheet names them.
function mastered(c) {
  var out = []
  var lists = [c && c.build && c.build.masteries, Chars.statsOf(c) && Chars.statsOf(c).masteries,
               c && c.stats && c.stats.masteries]
  for (var l = 0; l < lists.length; l++) {
    var list = Array.isArray(lists[l]) ? lists[l] : []
    for (var i = 0; i < list.length; i++) {
      var w = String(list[i] && (list[i].weapon || list[i].name) || list[i] || "").replace(/\s*\(.*$/, "").trim().toLowerCase()
      if (w && out.indexOf(w) < 0) out.push(w)
    }
  }
  return out
}

function masteryCount(lv, c) {
  if (!lv || lv.rules !== "2024") return 0
  return Math.max(0, masteryCountFor(slug(lv.className), lv.classTo) - mastered(c).length)
}

function hasProperty(props, wanted) {
  for (var i = 0; i < props.length; i++) if (String(props[i]).toLowerCase().indexOf(wanted) === 0) return true
  return false
}

// Trained with a weapon: by the classes, or as the app has it written down.
function proficientWith(c, w) {
  var granted = []
  var have = Res.classesOf(c)
  for (var i = 0; i < have.length; i++) {
    var data = Rules.CLASSES[slug(have[i].name)]
    if (data) granted = granted.concat(i === 0 ? data.weapons : data.mcWeapons)
  }
  var built = c && c.build && Array.isArray(c.build.weapons) ? c.build.weapons : []
  granted = granted.concat(built)
  var name = w.name, category = w.category
  for (var j = 0; j < granted.length; j++) {
    var g = String(granted[j]).toLowerCase()
    if (g === category || g === name.toLowerCase()) return true
    if (g.indexOf(category + ":") === 0 && hasProperty(w.properties, g.split(":")[1])) return true
    if (g === "firearms" && (hasProperty(w.properties, "firearm") || name === "Pistol" || name === "Musket")) return true
  }
  return false
}

function masteryOptions(lv, c) {
  if (masteryCount(lv, c) === 0) return []
  var done = mastered(c)
  var chosen = lv.choices.masteries || []
  return Rules.WEAPONS.filter(function(w) {
    return (w.rules === "both" || w.rules === "2024") && proficientWith(c, w)
  }).map(function(w) {
    return { weapon: w.name, mastery: w.mastery, text: Rules.MASTERIES[w.mastery] || "",
             has: done.indexOf(w.name.toLowerCase()) >= 0, chosen: chosen.indexOf(w.name) >= 0 }
  })
}

function toggleMastery(lv, c, weapon) {
  var out = copy(lv)
  var chosen = (out.choices.masteries || []).slice()
  var at = chosen.indexOf(weapon)
  if (at >= 0) chosen.splice(at, 1)
  else {
    var ok = masteryOptions(lv, c).some(function(o) { return o.weapon === weapon && !o.has })
    if (!ok) return lv
    chosen.push(weapon)
    while (chosen.length > masteryCount(lv, c)) chosen.shift()
  }
  out.choices.masteries = chosen
  return out
}

function knownSubclass(lv, c) {
  var have = Res.classesOf(c)
  for (var i = 0; i < have.length; i++)
    if (slug(have[i].name) === slug(lv.className)) return have[i].subclass && have[i].subclass.name || ""
  return ""
}

function subclassName(lv, c) {
  return lv.choices.subclass && lv.choices.subclass.name || knownSubclass(lv, c)
}

function thirdCaster(name) {
  return /^(eldritch knight|arcane trickster)$/i.test(String(name || "").trim())
}

function spellList(lv, c) {
  var list = lv.plan && lv.plan.spellList || ""
  return list === "" && thirdCaster(subclassName(lv, c)) ? "wizard" : list
}

function spellMax(lv, c) {
  var max = lv.plan && Number(lv.plan.spellMax) || 0
  if (max > 0 || !thirdCaster(subclassName(lv, c))) return max
  var t = lv.classTo
  return t < 3 ? 0 : t < 7 ? 1 : t < 13 ? 2 : t < 19 ? 3 : 4
}

function withSteps(lv, c) {
  var out = copy(lv)
  var was = out.steps[out.step] || "class"
  var steps = ["class"]
  if (skillKeys(out).length > 0) steps.push("skill")
  var plan = out.plan || {}
  if (plan.hitDie > 0) steps.push("hp")
  var reminders = plan.reminders || []
  for (var i = 0; i < reminders.length; i++)
    if (reminders[i].kind === "asi" && reminders[i].level === out.classTo && steps.indexOf("asi") < 0) steps.push("asi")
  var at = Number(plan.subclassLevel) || 0
  if (!knownSubclass(out, c) && at > 0 && out.classTo >= at) steps.push("subclass")
  if (masteryCount(out, c) > 0) steps.push("mastery")
  if (spellList(out, c) !== "" && spellMax(out, c) > 0) steps.push("spells")
  steps.push("review")
  out.steps = steps
  out.step = Math.max(0, steps.indexOf(was))
  return out
}

function stepName(lv) { return lv && lv.steps ? lv.steps[lv.step] : "" }

function pointsLeft(lv) {
  var budget = lv.choices.asiMode === "feat" ? 1 : 2
  var used = 0
  var asi = lv.choices.asi || {}
  for (var k in asi) used += asi[k]
  return budget - used
}

function canGoOn(lv, c) {
  if (!lv || !lv.plan) return false
  var step = stepName(lv)
  if (step === "hp") return !!lv.choices.hp
  if (step === "asi") {
    if (lv.choices.asiMode === "feat") return !!(lv.choices.feat && lv.choices.feat.name)
    if (pointsLeft(lv) === 0) return true
    var s = lv.plan.abilities || {}, asi = lv.choices.asi || {}
    for (var i = 0; i < ABILITIES.length; i++) {
      var a = ABILITIES[i]
      if (s[a] === undefined || s[a] + (asi[a] || 0) < 20) return false
    }
    return true
  }
  if (step === "subclass") return !!lv.choices.subclass
  if (step === "skill") {
    if (lv.choices.skill) return true
    return skillOptions(lv, c).every(function(o) { return o.has })
  }
  return true
}

function setChoice(lv, key, value) {
  var out = copy(lv)
  if (value === undefined) delete out.choices[key]
  else out.choices[key] = value
  return out
}

function setAsiMode(lv, mode) {
  if (lv.choices.asiMode === mode) return lv
  var out = copy(lv)
  out.choices.asiMode = mode
  delete out.choices.asi
  if (mode === "scores") delete out.choices.feat
  return out
}

function changeAbility(lv, ability, delta) {
  var asi = lv.choices.asi || {}
  var n = (asi[ability] || 0) + delta
  var s = lv.plan && lv.plan.abilities || {}
  if (n < 0 || (delta > 0 && pointsLeft(lv) <= 0) || (delta > 0 && s[ability] !== undefined && s[ability] + n > 20)) return lv
  var out = copy(lv)
  out.choices.asi = out.choices.asi || {}
  if (n === 0) delete out.choices.asi[ability]
  else out.choices.asi[ability] = n
  return out
}

// "average", or a roll's face: a roll stands once it's made.
function chooseHp(lv, how, face) {
  var plan = lv.plan || {}
  if (!(plan.hitDie > 0) || (lv.choices.hp && lv.choices.hp.how === "roll")) return lv
  var bonus = (plan.conMod || 0) + (plan.hpExtraPerLevel || 0)
  if (how === "average") return setChoice(lv, "hp", { how: "average", gain: plan.hpAverage })
  return setChoice(lv, "hp", { how: "roll", face: face, gain: Math.max(1, face + bonus) })
}

function hpDice(lv) {
  var plan = lv.plan || {}
  var bonus = (plan.conMod || 0) + (plan.hpExtraPerLevel || 0)
  return "1d" + plan.hitDie + (bonus > 0 ? "+" + bonus : bonus < 0 ? String(bonus) : "")
}

function toggleSpell(lv, c, spell) {
  var out = copy(lv)
  var chosen = out.choices.spells || []
  for (var i = 0; i < chosen.length; i++) {
    if (chosen[i].name === spell.name) {
      chosen.splice(i, 1)
      out.choices.spells = chosen
      return out
    }
  }
  if (chosen.length >= 30 || Number(spell.level) > spellMax(lv, c)) return lv
  chosen.push(spell)
  out.choices.spells = chosen
  return out
}

// The class list after the level-up, as the app keeps it.
function withLevelClass(o, lv, subclass) {
  var list = Res.classesOf(o).map(function(e) {
    var copyE = { name: e.name, level: e.level }
    if (e.subclass && e.subclass.name) copyE.subclass = e.subclass
    return copyE
  })
  var gained = lv.classTo - lv.classFrom
  var found = false
  for (var i = 0; i < list.length; i++) {
    if (slug(list[i].name) !== slug(lv.className)) continue
    list[i].level += gained
    if (subclass) list[i].subclass = subclass
    found = true
  }
  if (!found) {
    var e = { name: lv.className, level: gained }
    if (subclass) e.subclass = subclass
    list.push(e)
  }
  if (list[0].subclass) o.subclass = list[0].subclass
  var build = o.build && typeof o.build === "object" ? o.build : {}
  if (list.length > 1) build.classes = list
  else delete build.classes
  if (Object.keys(build).length === 0) delete o.build
  else o.build = build
  var total = 0
  for (var j = 0; j < list.length; j++) total += list[j].level
  o.sheetLevel = Math.min(20, total)
  return o
}

// "Fighter 3 / Wizard 1" after the level-up, for the sheet's class box.
function classTextAfter(c, lv) {
  var o = withLevelClass(JSON.parse(JSON.stringify(c)), lv, null)
  var list = Res.classesOf(o)
  return { multi: list.length > 1, text: list.map(function(e) { return e.name + " " + e.level }).join(" / "), total: o.sheetLevel }
}

// What sheet.py's --choices takes.
function choicesFor(lv) {
  var ch = lv.choices, out = {}
  if (ch.asi && Object.keys(ch.asi).length > 0) out.asi = ch.asi
  if (ch.asiMode === "feat" && ch.feat) out.feat = ch.feat
  if (ch.subclass) out.subclass = ch.subclass
  if (ch.spells && ch.spells.length > 0) out.spells = ch.spells
  if (ch.skill) out.skills = [ch.skill]
  var m = (ch.masteries || []).map(function(w) { return { weapon: w, mastery: masteryOf(w) } })
  if (m.length > 0) out.masteries = m
  return out
}

function masteryOf(weapon) {
  for (var i = 0; i < Rules.WEAPONS.length; i++)
    if (Rules.WEAPONS[i].name === weapon && (Rules.WEAPONS[i].rules === "both" || Rules.WEAPONS[i].rules === "2024"))
      return Rules.WEAPONS[i].mastery
  return ""
}

// The arguments for `sheet.py levelup`, after the PDF.
function levelupArgs(lv, c) {
  var gain = lv.choices.hp ? lv.choices.hp.gain : 0
  var args = ["--class", lv.className, "--rules", lv.rules, "--from", String(lv.classFrom),
              "--to", String(lv.classTo), "--hp-gain", String(gain)]
  args = args.concat(c.milestone ? ["--milestone"] : ["--xp", String(c.xp)])
  if (c.hp && c.hp.max > 0)
    args = args.concat(["--hp-current", String(Math.max(0, Math.min(9999, c.hp.current + gain))),
                        "--hp-temp", String(Math.max(0, Math.min(9999, c.hp.temp)))])
  args = args.concat(["--choices", JSON.stringify(choicesFor(lv))])
  var after = classTextAfter(c, lv)
  if (after.multi) args = args.concat(["--total", String(lv.to), "--class-text", after.text])
  return args
}

// The character as the list keeps it after the level-up: o is the file's
// copy, changed in place and returned.
function finish(o, lv, hasSheet) {
  var ch = lv.choices
  var gain = ch.hp ? ch.hp.gain : 0
  var feat = ch.asiMode === "feat" && ch.feat ? ch.feat.name : ""
  if (ch.masteries && ch.masteries.length > 0) {
    var build = o.build && typeof o.build === "object" ? o.build : {}
    var list = Array.isArray(build.masteries) ? build.masteries : []
    for (var m = 0; m < ch.masteries.length; m++)
      if (list.length < 12) list.push({ weapon: ch.masteries[m], mastery: masteryOf(ch.masteries[m]) })
    build.masteries = list
    o.build = build
  }
  var sub = ch.subclass ? { name: ch.subclass.name || "", url: ch.subclass.url || "" } : null
  withLevelClass(o, lv, sub)
  o.sheetLevel = lv.to
  if (o.milestone && (Number(o.level) || 0) < lv.to) o.level = lv.to
  if (feat) {
    var feats = Array.isArray(o.feats) ? o.feats : []
    if (feats.length < 40) feats.push(feat)
    o.feats = feats
  }
  if (ch.skill && !hasSheet) {
    var b = o.build && typeof o.build === "object" ? o.build : {}
    if (Array.isArray(b.skills)) {
      if (b.skills.indexOf(ch.skill) < 0) b.skills.push(ch.skill)
      o.build = b
    } else {
      var extras = o.extras && typeof o.extras === "object" ? o.extras : {}
      var profs = Array.isArray(extras.profs) ? extras.profs : []
      profs.push({ type: "skill", name: ch.skill })
      extras.profs = profs
      o.extras = extras
    }
  }
  var known = Array.isArray(o.spells) ? o.spells : []
  var spells = ch.spells || []
  for (var s = 0; s < spells.length; s++)
    if (known.indexOf(spells[s].name) < 0 && known.length < 200) known.push(spells[s].name)
  if (known.length > 0) o.spells = known
  if (o.hp && o.hp.max > 0) {
    var tough = !hasSheet && feat ? (Rules.FEAT_HP[feat.toLowerCase()] || 0) * lv.to : 0
    o.hp = { max: o.hp.max + gain + tough, current: o.hp.current + gain + tough, temp: o.hp.temp || 0 }
  }
  return o
}
