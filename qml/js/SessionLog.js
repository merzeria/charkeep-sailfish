.pragma library

// What happened at the table, session by session, as the Omasheet app
// keeps it in session-log.json beside the list (src/sessionlog.cpp there):
// damage and healing, XP and levels, conditions, rests, spells cast,
// resources used and fights, with notes of the player's own. A character's
// numbers are compared with how the log last saw them, so every change is
// written down, wherever on the phone it was made.
//
//   {"version": 1,
//    "seen": {"hollis-aesk": {"hp": {...}, "xp": 900, "milestone": false, "level": 3,
//                             "conditions": ["Prone"], "exhaustion": 0}},
//    "titles": {"1797427577302": "The smugglers' cove"},
//    "entries": [{"n": 1, "t": 1797427577302, "kind": "damage", "id": "hollis-aesk",
//                 "name": "Hollis Æsk", "amount": 7, "current": 29, "max": 36}]}
//
// A session is a run of entries with no gap of 8 hours or more, or one
// begun by hand ("start"); it's known by its first entry's time.

var MAX_ENTRIES = 5000
var GAP = 8 * 60 * 60 * 1000

var clock = function() { return Date.now() }
function setClock(f) { clock = f }

function empty() { return { version: 1, seen: {}, titles: {}, entries: [] } }

function copy(log) { return JSON.parse(JSON.stringify(log)) }

function parse(text) {
  var root
  try { root = JSON.parse(String(text || "")) } catch (e) { root = null }
  var out = empty()
  if (!root || typeof root !== "object") return out
  if (root.seen && typeof root.seen === "object" && !Array.isArray(root.seen)) out.seen = root.seen
  if (root.titles && typeof root.titles === "object" && !Array.isArray(root.titles)) out.titles = root.titles
  var list = Array.isArray(root.entries) ? root.entries : []
  for (var i = 0; i < list.length; i++) {
    var e = list[i]
    if (!e || typeof e !== "object" || !(Number(e.n) > 0) || !(Number(e.t) > 0) || !e.kind) continue
    out.entries.push(e)
  }
  return out
}

function text(log) { return JSON.stringify(log) }

function nextNumber(log) {
  var n = 0
  for (var i = 0; i < log.entries.length; i++) n = Math.max(n, Number(log.entries[i].n) || 0)
  return n + 1
}

function cleanText(t, limit) {
  return String(t === undefined || t === null ? "" : t).replace(/[\u0000-\u0009\u000b-\u001f\u007f]+/g, " ").trim().slice(0, limit)
}

// What the log keeps of a character, to compare with next time.
function snapshot(c) {
  var hp = c.hp || {}
  var table = c.extras && c.extras.table && typeof c.extras.table === "object" ? c.extras.table : {}
  var conditions = (Array.isArray(table.conditions) ? table.conditions : []).filter(function(x) { return typeof x === "string" })
  return { hp: { current: Math.floor(Number(hp.current) || 0), max: Math.floor(Number(hp.max) || 0), temp: Math.floor(Number(hp.temp) || 0) },
           xp: Math.floor(Number(c.xp) || 0), milestone: c.milestone === true,
           level: Math.floor(Number(c.sheetLevel) || 0), conditions: conditions,
           exhaustion: Math.floor(Number(table.exhaustion) || 0) }
}

function append(log, entries) {
  var n = nextNumber(log)
  for (var i = 0; i < entries.length; i++) {
    entries[i].n = n++
    entries[i].t = clock()
    log.entries.push(entries[i])
  }
  while (log.entries.length > MAX_ENTRIES) log.entries.shift()
  return log
}

// An entry: kind and its fields; the time and number are added.
function add(log, entry) {
  return append(copy(log), [entry])
}

// The characters as they are now: what changed since the log last saw them
// is written down. hushed: ids whose hit points, conditions and exhaustion
// aren't written this time (a rest says what it did itself). Returns
// {log, changed}: changed when anything is to be saved.
function observe(log, characters, hushed) {
  var out = copy(log)
  var seen = {}, found = []
  hushed = hushed || {}
  for (var i = 0; i < characters.length; i++) {
    var c = characters[i]
    var now = snapshot(c)
    seen[c.id] = now
    var before = log.seen[c.id]
    if (!before) continue   // first seen: nothing to compare with
    var entry = function(kind, fields) {
      fields.kind = kind
      fields.id = c.id
      fields.name = c.name
      found.push(fields)
    }
    var level = now.level, levelBefore = Number(before.level) || 0
    if (level > levelBefore && levelBefore > 0) entry("level", { level: level, className: c.className || "" })
    if (!now.milestone && !before.milestone) {
      var xp = now.xp - (Number(before.xp) || 0)
      if (xp !== 0) entry("xp", { amount: xp, total: now.xp })
    }
    if (hushed[c.id]) continue
    var hp = now.hp, was = before.hp || { current: 0, max: 0, temp: 0 }
    if (hp.max !== was.max) {
      // A level-up's new maximum is said by the level.
      if (level === levelBefore && hp.max > 0) entry("maxHp", { max: hp.max })
    } else if (hp.max > 0) {
      var tempGained = hp.temp - was.temp
      if (tempGained > 0) entry("temp", { amount: tempGained })
      // Damage counts what temporary hit points took too.
      var change = (hp.current + Math.min(hp.temp, was.temp)) - (was.current + was.temp)
      var lost = tempGained > 0 ? was.current - hp.current : -change
      if (lost > 0) entry("damage", { amount: lost, current: hp.current, max: hp.max })
      else if (hp.current > was.current) entry("heal", { amount: hp.current - was.current, current: hp.current, max: hp.max })
    }
    var had = before.conditions || [], has = now.conditions
    for (var a = 0; a < has.length; a++) if (had.indexOf(has[a]) < 0) entry("condition", { condition: has[a], on: true })
    for (var b = 0; b < had.length; b++) if (has.indexOf(had[b]) < 0) entry("condition", { condition: had[b], on: false })
    if (now.exhaustion !== (Number(before.exhaustion) || 0)) entry("exhaustion", { level: now.exhaustion })
  }
  var same = JSON.stringify(seen) === JSON.stringify(log.seen)
  out.seen = seen
  if (found.length) append(out, found)
  return { log: out, changed: found.length > 0 || !same }
}

function note(log, t) {
  var clean = cleanText(t, 2000)
  if (clean === "") return null
  return add(log, { kind: "note", text: clean })
}

function startSession(log) { return add(log, { kind: "start" }) }

function setTitle(log, start, title) {
  if (!/^\d{1,16}$/.test(String(start))) return log
  var out = copy(log)
  var clean = cleanText(title, 80).replace(/\s+/g, " ")
  if (clean === "") delete out.titles[start]
  else out.titles[start] = clean
  return out
}

function remove(log, n) {
  var out = copy(log)
  out.entries = out.entries.filter(function(e) { return e.n !== n })
  return out
}

// Newest first: {start, number, title, entries}, entries oldest first.
function sessions(log) {
  var out = [], last = 0
  for (var i = 0; i < log.entries.length; i++) {
    var e = log.entries[i]
    var t = Number(e.t)
    if (out.length === 0 || e.kind === "start" || t - last >= GAP) {
      var start = String(Math.floor(t))
      out.push({ start: start, number: out.length + 1, title: log.titles[start] || "", entries: [] })
    }
    last = t
    if (e.kind === "start") continue
    out[out.length - 1].entries.push(e)
  }
  return out.reverse()
}

// An entry in words, as the app says it.
function say(e) {
  var who = e.name || ""
  switch (e.kind) {
  case "damage": return e.current === 0 ? qsTr("%1 took %2 damage and dropped to 0 hit points").arg(who).arg(e.amount)
                                        : qsTr("%1 took %2 damage (%3 of %4 left)").arg(who).arg(e.amount).arg(e.current).arg(e.max)
  case "heal": return qsTr("%1 regained %2 hit points (%3 of %4)").arg(who).arg(e.amount).arg(e.current).arg(e.max)
  case "temp": return qsTr("%1 got %2 temporary hit points").arg(who).arg(e.amount)
  case "maxHp": return qsTr("%1's hit point maximum is now %2").arg(who).arg(e.max)
  case "xp": return e.amount >= 0 ? qsTr("%1 gained %2 XP (%3 in all)").arg(who).arg(e.amount).arg(e.total)
                                  : qsTr("%1 lost %2 XP (%3 in all)").arg(who).arg(-e.amount).arg(e.total)
  case "level": return qsTr("%1 reached level %2").arg(who).arg(e.level)
  case "condition": return e.on ? qsTr("%1 is %2").arg(who).arg(e.condition) : qsTr("%1 is no longer %2").arg(who).arg(e.condition)
  case "exhaustion": return e.level > 0 ? qsTr("%1's exhaustion is now level %2").arg(who).arg(e.level)
                                        : qsTr("%1 is no longer exhausted").arg(who)
  case "rest":
    if (e["long"]) return qsTr("%1 took a long rest").arg(who)
    return e.dice > 0 ? qsTr("%1 took a short rest, spending %2 hit dice for %3 hit points").arg(who).arg(e.dice).arg(e.healed)
                      : qsTr("%1 took a short rest").arg(who)
  case "cast": return e.slot > 0 ? qsTr("%1 cast %2 with a level %3 slot").arg(who).arg(e.spell).arg(e.slot)
                    : e.slot < 0 ? qsTr("%1 cast %2 with a pact slot").arg(who).arg(e.spell)
                    : qsTr("%1 cast %2 as a ritual").arg(who).arg(e.spell)
  case "resource": return qsTr("%1 used %2").arg(who).arg(e.resource)
  case "fight": return qsTr("A fight with %1 ended after %2 rounds: %3 of %4 defeated")
                       .arg(e.monsters).arg(e.rounds).arg(e.defeated).arg(e.total)
  case "note": return e.text
  }
  return ""
}

function icon(kind) {
  return ({ damage: "−", heal: "+", temp: "+", maxHp: "♥", xp: "★", level: "▲", condition: "•", exhaustion: "•",
            rest: "☾", cast: "✦", resource: "•", fight: "⚔", note: "✎" })[kind] || "•"
}

// The session as plain text, to copy.
function plain(session, dateText, timeText) {
  var lines = [(session.title || qsTr("Session %1").arg(session.number)) + " · " + dateText(session.start)]
  for (var i = 0; i < session.entries.length; i++)
    lines.push(timeText(session.entries[i].t) + "  " + say(session.entries[i]))
  return lines.join("\n")
}
