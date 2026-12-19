.pragma library
.import "Characters.js" as Chars
.import "Resources.js" as Res

// A fight at the table, as the Omasheet app keeps it in encounter.json
// beside the character list (src/encounter.cpp there), so a fight started
// on either goes on with the same file:
//
//   {"version": 1, "round": 2, "turn": "m3", "next": 5,
//    "combatants": [
//      {"key": "p1", "kind": "pc", "id": "hollis-aesk", "init": 17},
//      {"key": "m3", "kind": "monster", "name": "Goblin 1", "init": 12, "bonus": 2,
//       "ac": 15, "hp": {"max": 7, "current": 7, "temp": 0}, "conditions": ["Prone"],
//       "type": "Humanoid", "ref": "srd_goblin"}]}
//
// The party's hit points and conditions are the characters' own; a
// monster keeps its own here. Every change returns a new fight.

var MAX = 60
var NO_INIT = -1000

function clean(text, limit) {
  return String(text === undefined || text === null ? "" : text).replace(/[\u0000-\u001f\u007f]+/g, " ")
    .replace(/\s+/g, " ").trim().slice(0, limit)
}

function empty() { return { version: 1, round: 0, turn: "", next: 1, combatants: [] } }

function copy(e) { return JSON.parse(JSON.stringify(e)) }

function clamp(n, lo, hi) { return Math.max(lo, Math.min(hi, n)) }

// The file's text, checked as the app checks it.
function parse(text) {
  var root
  try { root = JSON.parse(String(text || "")) } catch (err) { root = null }
  var out = empty()
  if (!root || typeof root !== "object") return out
  var keys = []
  var list = Array.isArray(root.combatants) ? root.combatants : []
  for (var i = 0; i < list.length && out.combatants.length < MAX; i++) {
    var o = list[i]
    if (!o || typeof o !== "object") continue
    if (!/^[pm]\d{1,6}$/.test(String(o.key)) || keys.indexOf(o.key) >= 0) continue
    if (o.kind !== "pc" && o.kind !== "monster") continue
    if (o.kind === "pc" && !o.id) continue
    if (o.kind === "monster" && clean(o.name, 60) === "") continue
    keys.push(o.key)
    out.combatants.push(o)
  }
  out.round = clamp(Math.floor(Number(root.round) || 0), 0, 9999)
  out.turn = keys.indexOf(root.turn) >= 0 ? root.turn : ""
  out.next = Math.max(1, Math.floor(Number(root.next) || 1))
  if (out.round === 0) out.turn = ""
  return out
}

function text(e) { return JSON.stringify(e, null, 2) + "\n" }

// A number the app worked out for the character, else the sheet's.
function numberOf(c, key) {
  var app = c && c.extras && c.extras.app
  if (app && app[key] !== undefined && app[key] !== null && isFinite(Number(app[key]))) return Number(app[key])
  var s = c && c.stats
  if (s && s[key] !== undefined && s[key] !== null && isFinite(Number(s[key]))) return Number(s[key])
  return null
}

function bonusOf(o, characters) {
  if (o.kind === "monster") return Math.floor(Number(o.bonus) || 0)
  return numberOf(find(characters, o.id), "initiative") || 0
}

function find(characters, id) {
  for (var i = 0; i < characters.length; i++) if (characters[i].id === id) return characters[i]
  return null
}

// One combatant as the page shows it, or null for a character no longer
// in the list.
function row(o, e, characters) {
  var r = { key: o.key, kind: o.kind, init: typeof o.init === "number" ? o.init : null, bonus: bonusOf(o, characters) }
  if (o.kind === "pc") {
    var c = find(characters, o.id)
    if (!c) return null
    r.id = c.id
    r.name = c.name
    r.line = Res.classText(c)
    r.hp = c.hp || { max: 0, current: 0, temp: 0 }
    r.ac = numberOf(c, "ac")
    r.conditions = Res.conditionsOf(c)
    r.exhaustion = Res.exhaustionOf(c)
    r.deathSaves = Res.deathSaves(c)
    r.concentration = concentrationOfCharacter(c)
  } else {
    r.name = o.name
    r.line = o.type || ""
    r.hp = o.hp || { max: 0, current: 0, temp: 0 }
    r.ac = typeof o.ac === "number" ? o.ac : null
    r.conditions = Array.isArray(o.conditions) ? o.conditions : []
    r.exhaustion = 0
    r.concentration = clean(o.concentration, 60)
    r.ref = o.ref || ""
  }
  r.down = r.hp.max > 0 && r.hp.current <= 0
  r.current = e.turn !== "" && e.turn === o.key
  return r
}

// Highest initiative first; a tie goes to the higher bonus, then to whoever
// joined first. Those without an initiative wait at the bottom.
function rows(e, characters) {
  var list = []
  for (var i = 0; i < e.combatants.length; i++) {
    var r = row(e.combatants[i], e, characters)
    if (!r) continue
    r.order = i
    list.push(r)
  }
  list.sort(function(a, b) {
    var ia = a.init === null ? NO_INIT : a.init, ib = b.init === null ? NO_INIT : b.init
    if (ia !== ib) return ib - ia
    if (a.bonus !== b.bonus) return b.bonus - a.bonus
    return a.order - b.order
  })
  return list
}

function hasMonsters(e) {
  return e.combatants.some(function(o) { return o.kind === "monster" })
}

function addParty(e, characters) {
  var out = copy(e)
  var inFight = out.combatants.filter(function(o) { return o.kind === "pc" }).map(function(o) { return o.id })
  for (var i = 0; i < characters.length && out.combatants.length < MAX; i++) {
    if (inFight.indexOf(characters[i].id) >= 0) continue
    var o = { key: "p" + out.next++, kind: "pc", id: characters[i].id }
    if (out.round > 0) o.init = rollD20() + bonusOf(o, characters)
    out.combatants.push(o)
  }
  return out
}

var roller = function(sides) { return 1 + Math.floor(Math.random() * sides) }
function setRoller(f) { roller = f }
function rollD20() { return roller(20) }

// "2d6+2" rolled, or a plain number; -1 for anything else.
function rollHp(t, roll) {
  t = String(t || "").trim()
  var plain = /^(\d{1,5})$/.exec(t)
  if (plain) return parseInt(plain[1], 10) > 0 ? parseInt(plain[1], 10) : -1
  var m = /^(\d{1,2})\s*d\s*(\d{1,3})\s*(?:([+-])\s*(\d{1,4}))?$/i.exec(t)
  if (!m) return -1
  var count = parseInt(m[1], 10), sides = parseInt(m[2], 10)
  if (count < 1 || sides < 2) return -1
  var total = 0
  for (var i = 0; i < count; i++) total += clamp(roll(sides), 1, sides)
  if (m[3]) total += (m[3] === "-" ? -1 : 1) * parseInt(m[4], 10)
  return Math.max(1, total)
}

// A monster, or several: {name, count, hp ("7" or "2d6+2", rolled for
// each), ac, init (the bonus), type, ref}. {ok, fight} or {ok: false,
// error: "name" | "hp" | "full"}.
function addMonster(e, m) {
  var name = clean(m.name, 50)
  if (name === "") return { ok: false, error: "name" }
  var count = clamp(Math.floor(Number(m.count) || 1), 1, 20)
  var hpText = String(m.hp === undefined ? "" : m.hp).trim()
  if (rollHp(hpText, function(s) { return s }) < 0) return { ok: false, error: "hp" }
  if (e.combatants.length + count > MAX) return { ok: false, error: "full" }
  var out = copy(e)
  // Several of one kind are numbered, carrying on from those already here.
  var highest = 0, plainTaken = false
  var monsters = out.combatants.filter(function(o) { return o.kind === "monster" })
  for (var i = 0; i < monsters.length; i++) {
    if (monsters[i].name === name) plainTaken = true
    var n = /^(.*) (\d{1,3})$/.exec(monsters[i].name)
    if (n && n[1] === name) highest = Math.max(highest, parseInt(n[2], 10))
  }
  var number = count > 1 || plainTaken || highest > 0
  if (plainTaken && highest === 0) {
    for (var j = 0; j < monsters.length; j++)
      if (monsters[j].name === name) { monsters[j].name = name + " 1"; highest = 1; break }
  }
  var bonus = clamp(Math.floor(Number(m.init) || 0), -10, 30)
  for (var k = 0; k < count; k++) {
    var hp = rollHp(hpText, roller)
    var o = { key: "m" + out.next++, kind: "monster", name: number ? name + " " + (highest + k + 1) : name,
              bonus: bonus, hp: { max: hp, current: hp, temp: 0 } }
    if (m.ac !== undefined && m.ac !== null && String(m.ac).trim() !== "" && isFinite(Number(m.ac))) o.ac = clamp(Math.floor(Number(m.ac)), 0, 50)
    var type = clean(m.type, 30)
    if (type) o.type = type
    if (/^[a-z0-9_-]{1,100}$/.test(String(m.ref || ""))) o.ref = m.ref
    // Joining a fight under way: their initiative is rolled at once.
    if (out.round > 0) o.init = rollD20() + bonus
    out.combatants.push(o)
  }
  return { ok: true, fight: out }
}

function indexOf(e, key) {
  for (var i = 0; i < e.combatants.length; i++) if (e.combatants[i].key === key) return i
  return -1
}

// "17" sets the initiative, "" clears it; null when it isn't a number.
function setInitiative(e, key, t) {
  t = String(t || "").trim()
  var m = /^(-?\d{1,2})$/.exec(t)
  if (t !== "" && !m) return null
  var i = indexOf(e, key)
  if (i < 0) return null
  var out = copy(e)
  if (t === "") delete out.combatants[i].init
  else out.combatants[i].init = clamp(parseInt(m[1], 10), -10, 60)
  return out
}

// d20 plus the bonus, for everyone without an initiative yet.
function rollInitiative(e, characters) {
  var out = copy(e)
  for (var i = 0; i < out.combatants.length; i++) {
    var o = out.combatants[i]
    if (typeof o.init !== "number") o.init = rollD20() + bonusOf(o, characters)
  }
  return out
}

function outOfFight(r) { return r.kind === "monster" && r.down }

// Rolls what's missing, then round 1 at the top of the order.
function start(e, characters) {
  if (e.combatants.length === 0) return e
  var out = rollInitiative(e, characters)
  var list = rows(out, characters)
  if (list.length === 0) return e
  out.round = 1
  out.turn = list[0].key
  for (var i = 0; i < list.length; i++) if (!outOfFight(list[i])) { out.turn = list[i].key; break }
  return out
}

// The next (by 1) or the previous (by -1) turn, past monsters at 0 hit
// points; a character at 0 still has a turn, for their death saves.
function step(e, characters, by) {
  var list = rows(e, characters)
  if (list.length === 0 || e.round === 0) return e
  var out = copy(e)
  var at = 0
  for (var i = 0; i < list.length; i++) if (list[i].key === out.turn) at = i
  for (var tries = 0; tries < list.length; tries++) {
    at += by
    if (at >= list.length) { at = 0; out.round++ }
    else if (at < 0) {
      if (out.round <= 1) { at = 0; break }
      at = list.length - 1
      out.round--
    }
    if (!outOfFight(list[at])) break
  }
  out.turn = list[at].key
  return out
}

function monsterHp(e, key, input) {
  var i = indexOf(e, key)
  if (i < 0) return null
  var result = Chars.applyHpInput(input, e.combatants[i].hp || { max: 0, current: 0, temp: 0 })
  if (!result.ok) return null
  var out = copy(e)
  out.combatants[i].hp = result.hp
  return out
}

function toggleMonsterCondition(e, key, name) {
  var i = indexOf(e, key)
  if (i < 0) return e
  var out = copy(e)
  var o = out.combatants[i]
  var list = Array.isArray(o.conditions) ? o.conditions.slice() : []
  var at = list.indexOf(name)
  if (at >= 0) list.splice(at, 1)
  else list.push(name)
  if (list.length) o.conditions = list
  else delete o.conditions
  return out
}

function remove(e, characters, key) {
  var i = indexOf(e, key)
  if (i < 0) return e
  var out = copy(e)
  // Whose turn it was passes on to the next.
  if (out.turn === key) {
    var list = rows(e, characters)
    var after = ""
    for (var j = 0; j < list.length; j++)
      if (list[j].key === key && list.length > 1) after = list[(j + 1) % list.length].key
    out.turn = after
  }
  out.combatants.splice(i, 1)
  if (out.combatants.length === 0) { out.round = 0; out.turn = "" }
  return out
}

// The monsters leave, initiative is cleared and the round goes back to 0.
function end(e) {
  var out = copy(e)
  out.combatants = out.combatants.filter(function(o) { return o.kind === "pc" }).map(function(o) {
    return { key: o.key, kind: "pc", id: o.id }
  })
  out.round = 0
  out.turn = ""
  return out
}

// "How it went", for a note at the end: {total, defeated, names}.
function summary(e, characters) {
  var counts = {}, kinds = [], total = 0, defeated = 0
  var list = rows(e, characters)
  for (var i = 0; i < list.length; i++) {
    if (list[i].kind !== "monster") continue
    total++
    if (list[i].down) defeated++
    var m = /^(.*) \d{1,3}$/.exec(list[i].name)
    var kind = m ? m[1] : list[i].name
    if (!counts[kind]) { counts[kind] = 0; kinds.push(kind) }
    counts[kind]++
  }
  return { total: total, defeated: defeated,
           names: kinds.map(function(k) { return counts[k] > 1 ? k + " ×" + counts[k] : k }).join(", ") }
}

// ---- The DM's side: concentration, stat blocks and group rolls.

function abilityOfSkill(key) {
  for (var i = 0; i < Chars.SKILLS.length; i++) if (Chars.SKILLS[i][0] === key) return Chars.SKILLS[i][1]
  return ""
}

// What a combatant is concentrating on: a character's is their own
// (extras.table.concentration, as the app and the bar plugin keep it).
function concentrationOf(o, characters) {
  if (o.kind === "pc") return concentrationOfCharacter(find(characters, o.id))
  return clean(o.concentration, 60)
}

function concentrationOfCharacter(c) {
  return clean(Res.tableOf(c).concentration, 60)
}

// The character's extras with concentration set, or taken away with "".
function withConcentration(c, spell) {
  var text = clean(spell, 60)
  return Res.withTable(c, function(t) {
    if (text) t.concentration = text
    else delete t.concentration
  })
}

function setMonsterConcentration(e, key, spell) {
  var i = indexOf(e, key)
  if (i < 0) return e
  var out = copy(e)
  var text = clean(spell, 60)
  if (text) out.combatants[i].concentration = text
  else delete out.combatants[i].concentration
  return out
}

// After damage to someone concentrating: the Constitution save it calls
// for (DC 10 or half the damage, 30 at most), or the end of it at 0 hit
// points. {ends, dc} or null when there's nothing to say.
function concentrationCheck(spell, damage, down) {
  if (!spell || !(damage > 0)) return null
  if (down) return { ends: true, dc: 0 }
  return { ends: false, dc: Math.min(30, Math.max(10, Math.floor(damage / 2))) }
}

// A bonus to a save ("save:dex") or check ("check:stealth", "check:str"),
// and whether it's known (a monster without its stat block isn't).
function bonusFor(o, characters, blocks, what) {
  var parts = String(what).split(":"), kind = parts[0], name = parts[1]
  if (o.kind === "pc") {
    var stats = Chars.statsOf(find(characters, o.id))
    if (kind === "save") return { bonus: Chars.saveBonus(stats, name), known: !!stats }
    if (abilityOfSkill(name)) return { bonus: Chars.skillBonus(stats, name), known: !!stats }
    return { bonus: Chars.abilityMod(stats, name), known: !!stats }
  }
  var block = blocks[o.ref]
  if (!block) return { bonus: 0, known: false }
  var mods = {}
  for (var a in (block.abilities || {})) mods[a] = block.abilities[a].mod
  if (kind === "save") return { bonus: block.saves && block.saves[name] !== undefined ? block.saves[name] : mods[name] || 0, known: true }
  if (block.skills && block.skills[name] !== undefined) return { bonus: block.skills[name], known: true }
  // A skill a monster isn't proficient in: its ability's modifier.
  return { bonus: mods[abilityOfSkill(name) || name] || 0, known: true }
}

// Everyone of `who` ("party", "monsters", "everyone") rolls `what`, in the
// turn order; dc 0 rolls without one; mode "normal", "adv" or "dis".
function groupRoll(e, characters, blocks, what, who, dc, mode) {
  var results = []
  var list = rows(e, characters)
  for (var i = 0; i < list.length; i++) {
    var r = list[i]
    var monster = r.kind === "monster"
    if ((who === "party" && monster) || (who === "monsters" && !monster)) continue
    var o = e.combatants[indexOf(e, r.key)]
    var b = bonusFor(o, characters, blocks, what)
    var rolls = [roller(20)]
    if (mode === "adv" || mode === "dis") rolls.push(roller(20))
    var natural = rolls.length > 1 ? (mode === "adv" ? Math.max(rolls[0], rolls[1]) : Math.min(rolls[0], rolls[1])) : rolls[0]
    var out = { key: r.key, name: r.name, kind: r.kind, rolls: rolls, natural: natural, bonus: b.bonus,
                total: natural + b.bonus, known: b.known }
    if (dc > 0) out.pass = natural + b.bonus >= dc
    results.push(out)
  }
  return { what: what, who: who, dc: clamp(dc, 0, 40), mode: mode, results: results }
}
