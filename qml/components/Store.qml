pragma Singleton
import QtQuick 2.0
import io.thp.pyotherside 1.5
import "../js/Characters.js" as Chars
import "../js/Encounter.js" as Fight
import "../js/SessionLog.js" as Log
import "../js/Dice.js" as Dice
import "../js/Resources.js" as Res

// Everything the pages share: the characters and their saving, the d20
// mode, and rolling. A singleton, so every page reaches the same one
// however the page stack creates it. Qt 5.6's JavaScript is ES5: no let,
// const, arrows or template strings here.
Item {
    id: store

    // A roll or message for the banner: what for, a big total (or ""), detail.
    signal shown(string label, string total, string detail)

    // For the pages: the Python side (sailsheet.py).
    property alias py: py

    // Where the list lives (~/Documents/Omasheet), from Python.
    property string folder: ""
    property var characters: []
    property bool ready: false
    property string error: ""

    // d20 rolls: "normal", "adv" or "dis". Goes back to normal after a roll,
    // as advantage is for one roll at a time.
    property string rollMode: "normal"
    property var history: []
    property var lastRoll: null
    // The phone's own switches (Options): screen kept lit, shake to roll,
    // a buzz on rolls. Saved beside the sample flag by sailsheet.save_setting.
    property var settings: ({ keepAwake: true, shake: true, buzz: true })
    function setSetting(key, value) {
        var next = {}
        for (var k in settings) next[k] = settings[k]
        next[key] = value
        settings = next
        py.call("sailsheet.save_setting", [key, value])
    }
    // The window's Buzz while the switch is on, else null.
    property var buzzer: null
    property string coverId: ""

    function character(id) {
        for (var i = 0; i < characters.length; i++) if (characters[i].id === id) return characters[i]
        return null
    }

    // The list as the file has it. The pages see each character checked by
    // Characters.js, which leaves out what it doesn't know; saving writes
    // this instead, with only the fields changed here replaced, so nothing
    // the computer's Omasheet keeps is lost on the way (and a sync never
    // mistakes a trimmed copy for a change).
    property var raw: ({ version: 1, characters: [] })

    // quiet: what changed is taken in without writing it in the session
    // log (after a sync, the changes come from the computer's own log).
    function load(then, quiet) {
        py.call("sailsheet.read_log", [], function(logText) {
            sessionLog = Log.parse(logText)
            py.call("sailsheet.read_store", [], function(text) {
                adopt(text)
                ready = true
                observe(quiet)
                // The fight too, for the cover to follow it from the start.
                loadFight(then)
            })
        })
    }

    // ---- The session log (session-log.json beside the list, as the app keeps it)

    property var sessionLog: Log.empty()
    // Ids whose next look leaves out hit points and conditions: a rest says
    // what it did itself.
    property var hushed: ({})

    function observe(quiet) {
        var r = Log.observe(sessionLog, characters, quiet ? allIds() : hushed)
        hushed = ({})
        if (quiet) {
            var log = Log.copy(sessionLog)
            log.seen = r.log.seen
            r = { log: log, changed: true }
        }
        if (r.changed) setLog(r.log)
    }

    function allIds() {
        var out = {}
        for (var i = 0; i < characters.length; i++) out[characters[i].id] = true
        return out
    }

    function setLog(log) {
        if (!log) return false
        sessionLog = log
        py.call("sailsheet.write_log", [Log.text(log)], function(ok) {
            if (!ok) error = qsTr("Couldn't save the session log")
        })
        return true
    }

    function logEntry(entry) { return setLog(Log.add(sessionLog, entry)) }

    function hush(id) { hushed = withKey(hushed, id, true) }

    // The list from the file's text: raw as it is, characters as checked.
    function adopt(text) {
        var data
        try { data = JSON.parse(String(text || "")) } catch (e) { data = null }
        if (!data || typeof data !== "object" || !Array.isArray(data.characters)) data = { version: 1, characters: [] }
        raw = data
        var list = Chars.parseStore(text, folder)
        // What the app keeps whole is used whole, however big.
        for (var i = 0; i < list.length; i++) {
            var r = rawOf(list[i].id)
            if (!r) continue
            var keys = ["build", "equipment", "extras"]
            for (var k = 0; k < keys.length; k++)
                if (r[keys[k]] && typeof r[keys[k]] === "object" && !Array.isArray(r[keys[k]])) list[i][keys[k]] = r[keys[k]]
        }
        characters = list
    }

    // Changes the file's copy of a character with edit(o), then saves and
    // shows it: for changes beyond what change() takes, like a level-up.
    function editRaw(id, edit) {
        var r = rawOf(id)
        if (!r) return false
        edit(r)
        adopt(JSON.stringify(raw))
        coverId = id
        save()
        return true
    }

    function rawOf(id) {
        for (var i = 0; i < raw.characters.length; i++)
            if (raw.characters[i] && raw.characters[i].id === id) return raw.characters[i]
        return null
    }

    function save() {
        py.call("sailsheet.write_store", [JSON.stringify(raw, null, 2) + "\n"], function(ok) {
            if (!ok) error = qsTr("Couldn't save the characters")
        })
        observe(false)
    }

    // As the file keeps a field: a sheet beside the list by its name there.
    function stored(key, value) {
        return key === "pdf" ? Chars.portablePdf(value, folder) : JSON.parse(JSON.stringify(value === undefined ? null : value))
    }

    // Changes some of a character's fields and saves.
    function change(id, changes) {
        characters = Chars.replaceCharacter(characters, id, changes)
        var r = rawOf(id)
        if (r) for (var k in changes) r[k] = stored(k, changes[k])
        coverId = id
        save()
    }

    // A character made from what sailsheet.add_pdf read off a sheet, added
    // and saved, as the bar plugin makes one: its id, or "".
    function addFromSheet(result) {
        var read = result.read || {}
        var c = Chars.fromSheet({
            name: read.name, className: read.className, xp: Number(read.xp) || 0,
            milestone: read.milestone === true, level: Number(read.level) || 0, rules: read.rules
        }, result.pdf, characters)
        if (c.pdf === "") return ""
        if (result.stats) {
            c.stats = Chars.normalizeStats(result.stats)
            c.hp = Chars.normalizeHp({ current: result.stats.currentHp, temp: result.stats.tempHp }, c.stats.maxHp)
        }
        characters = characters.concat([c])
        var copy = {}
        for (var k in c) copy[k] = stored(k, c[k])
        raw.characters.push(copy)
        save()
        return c.id
    }

    // A character made by the builder (rules.create's JSON), added and
    // saved as the Omasheet app adds one: its id, or "".
    function addBuilt(text) {
        var c
        try { c = JSON.parse(String(text || "")) } catch (e) { c = null }
        if (!c || typeof c !== "object" || !c.id || raw.characters.length >= 50 || rawOf(c.id)) return ""
        raw.characters.push(c)
        adopt(JSON.stringify(raw))
        if (!character(c.id)) {
            raw.characters.pop()
            adopt(JSON.stringify(raw))
            return ""
        }
        coverId = c.id
        save()
        return c.id
    }

    // A change as the Omasheet app makes it (rules.edit: equipment, bonuses,
    // feats, proficiencies, traits, styles, resources, spells), with the
    // numbers worked out again. One at a time, each on the character as the
    // last left it; then(error) with "" when it was made.
    // The app's rules.json lists: weapons, armor, gear, magic items, styles,
    // feats, masteries, conditions and the reference.
    property var ruleLists: ({})
    property var edits: []
    property bool editing: false
    function edit(id, action, args, then) {
        edits = edits.concat([{ id: id, action: action, args: args || [], then: then }])
        nextEdit()
    }
    function nextEdit() {
        if (editing || edits.length === 0) return
        var job = edits[0]
        edits = edits.slice(1)
        var r = rawOf(job.id)
        if (!r) { if (job.then) job.then("gone"); nextEdit(); return }
        editing = true
        py.call("rules.edit", [JSON.stringify(r), job.action].concat(job.args), function(res) {
            editing = false
            var error = res && res.ok ? "" : res ? (res.error || "unchanged") : "failed"
            if (error === "") {
                for (var i = 0; i < raw.characters.length; i++)
                    if (raw.characters[i] && raw.characters[i].id === job.id) raw.characters[i] = res.character
                adopt(JSON.stringify(raw))
                coverId = job.id
                save()
            }
            if (job.then) job.then(error)
            nextEdit()
        })
    }

    // What the app's rules make of a character (rules.derive): AC and its
    // parts, carrying, warnings, styles, resources; then(derived).
    function derive(id, then) {
        var r = rawOf(id)
        if (!r) return
        py.call("rules.sheet_view", [JSON.stringify(r)], function(d) { try { then(d || {}) } catch (e) {} })
    }

    // The numbers to roll with (extras.app) worked out again by the
    // Omasheet app's rules (python/rules.py), as the app does whenever it
    // saves a character: after a level-up here, they're right at once.
    function refreshNumbers(id, then) {
        var r = rawOf(id)
        if (!r) { if (then) then(false); return }
        py.call("rules.numbers", [JSON.stringify(r)], function(text) {
            var app
            try { app = JSON.parse(String(text || "")) } catch (e) { app = null }
            if (app && rawOf(id)) {
                editRaw(id, function(o) {
                    if (!o.extras || typeof o.extras !== "object" || Array.isArray(o.extras)) o.extras = {}
                    o.extras.app = app
                })
            }
            if (then) then(!!app)
        })
    }

    // The sheet's numbers again: the tracker keeps its own current HP.
    function takeStats(id, raw) {
        var c = character(id)
        if (!c || !raw) return false
        var stats = Chars.normalizeStats(raw)
        var fresh = !c.hp || c.hp.max <= 0
        var hp = fresh ? Chars.normalizeHp({ current: raw.currentHp, temp: raw.tempHp }, stats.maxHp)
                       : Chars.normalizeHp(c.hp, stats.maxHp !== null ? stats.maxHp : c.hp.max)
        change(id, { stats: stats, hp: hp })
        return true
    }

    // ---- Spells

    // What each character's sheet says of spells, read once a run:
    // {id: {pdf, book, loading, failed}}.
    property var spellbooks: ({})
    // Spell descriptions from the wiki by Chars.spellKey: the text,
    // {missing: true}, or {loading: true}.
    property var spellTexts: ({})

    function withKey(object, key, value) {
        var next = {}
        for (var k in object) next[k] = object[k]
        if (value === undefined) delete next[key]
        else next[key] = value
        return next
    }

    function loadSpellbook(c) {
        if (!c || c.pdf === "") return
        var entry = spellbooks[c.id]
        if (entry && entry.pdf === c.pdf && (entry.book || entry.loading)) return
        spellbooks = withKey(spellbooks, c.id, { pdf: c.pdf, book: null, loading: true, failed: false })
        var id = c.id, pdf = c.pdf
        py.call("sailsheet.spellbook", [pdf], function(result) {
            var ok = !!result && result.ok === true
            spellbooks = withKey(spellbooks, id, { pdf: pdf, book: ok ? Chars.normalizeSpellbook(result) : null,
                                                   loading: false, failed: !ok })
        })
    }

    function bookOf(c) {
        var entry = c ? spellbooks[c.id] : null
        return entry && entry.pdf === c.pdf ? entry.book : null
    }

    function loadSpellText(name, rules) {
        var key = Chars.spellKey(name)
        if (key === "" || spellTexts[key]) return
        spellTexts = withKey(spellTexts, key, { loading: true })
        py.call("sailsheet.spell_text", [String(name).replace(/\s*\[[^\]]*\]\s*$/, ""), rules], function(result) {
            spellTexts = withKey(spellTexts, key, result && result.ok && result.spell
                                 ? Chars.normalizeSpellText(result.spell) : { missing: true })
        })
    }

    // ---- Features: what each sheet says, read once a run, like spellbooks.
    property var traits: ({})

    function loadTraits(c) {
        if (!c || c.pdf === "") return
        var entry = traits[c.id]
        if (entry && entry.pdf === c.pdf && (entry.sections || entry.loading)) return
        traits = withKey(traits, c.id, { pdf: c.pdf, sections: null, loading: true, failed: false })
        var id = c.id, pdf = c.pdf
        py.call("sailsheet.traits", [pdf], function(result) {
            var ok = !!result && result.ok === true && Array.isArray(result.sections)
            traits = withKey(traits, id, { pdf: pdf, sections: ok ? Chars.normalizeTraits(result.sections) : null,
                                           loading: false, failed: !ok })
        })
    }

    // The sheet's sections less those hidden in Omasheet, then the
    // character's own; a character without a sheet has the builder's.
    // The round token from the portrait (or the full picture without one),
    // cut with a crop {x, y, size} by the window's TokenMaker, saved as the
    // Omasheet app saves it (build.picture.crop and .token). then(ok).
    // The sample characters instead of the user's, as the app's Try it
    // out: their own list is left as it is, and sync waits until they leave.
    property bool sample: false
    function useSample(on, then) {
        py.call(on ? "sailsheet.start_sample" : "sailsheet.leave_sample", [], function(f) {
            // The list goes first, so no picture is looked for in the other folder.
            characters = []
            store.sample = on
            store.folder = f
            spellbooks = ({})
            traits = ({})
            load(then, true)
        })
    }

    property var shrinker: null

    // A character card, as the app's Character card: how the sheet
    // describes them, the sheet's features, and the full picture (else the
    // portrait), made a JPEG here. then({ok, path}).
    function makeCard(id, then) {
        var c = character(id)
        var raw = rawOf(id)
        if (!c || !raw) { then({ ok: false }); return }
        var pics = Chars.picturesOf(c, folder)
        var source = pics.full || pics.portrait
        function write(appearance, picture) {
            // Read last: the sheet's features load in the same queue, first.
            var entry = traits[id]
            var sections = entry && entry.pdf === c.pdf && entry.sections ? entry.sections : []
            py.call("sailsheet.character_card", [JSON.stringify(raw), appearance, sections, picture], then)
        }
        function withPicture(appearance) {
            if (!source || !shrinker) { write(appearance, ""); return }
            py.call("sailsheet.card_scratch", [], function(path) {
                shrinker.make(source, path, function(made) { write(appearance, made) })
            })
        }
        if (c.pdf) py.call("sailsheet.sheet", ["appearance", c.pdf], function(r) { withPicture(r && r.ok ? r.appearance || {} : {}) })
        else withPicture({})
    }

    // A picture from the phone (path) kept as a character's portrait or
    // full picture, saved upright first (photos are often stored sideways
    // with a note saying which way is up, which not every viewer reads),
    // and turned `turn` degrees clockwise. The picture it replaces goes;
    // a new token is cut when the token comes from it. then(ok).
    function keepPicture(id, kind, path, turn, then) {
        function place(file) {
            py.call("sailsheet.place_picture", [id, kind, file], function(r) {
                if (!r || !r.ok) { if (then) then(false); return }
                var raw = rawOf(id)
                var build = JSON.parse(JSON.stringify(raw && raw.build || {}))
                var picture = build.picture && typeof build.picture === "object" ? build.picture : {}
                var old = [picture[kind]]
                picture[kind] = r.stored
                var tokenFromIt = kind === "portrait" || !picture.portrait
                if (tokenFromIt) {
                    old.push(picture.token)
                    delete picture.token
                    delete picture.crop
                }
                build.picture = picture
                change(id, { build: build })
                for (var i = 0; i < old.length; i++) if (old[i] && old[i] !== r.stored) py.call("sailsheet.drop_picture", [id, old[i]])
                // The app cuts a new token from a new portrait, or from a full
                // picture while there's no portrait: so does the phone.
                // Done once that token is cut, so no later cut crosses it.
                if (tokenFromIt) cutToken(id, defaultCrop(kind === "full"), function() { if (then) then(true) })
                else if (then) then(true)
            })
        }
        if (!shrinker) { place(path); return }
        py.call("sailsheet.upright_scratch", [path], function(scratch) {
            var url = "file://" + String(path).split("/").map(encodeURIComponent).join("/")
            shrinker.make(url, scratch, function(made) {
                // Unreadable here (a WebP, say): kept as it came, unless it was to be turned.
                if (made) place(made)
                else if (turn % 360 === 0) place(path)
                else if (then) then(false)
            }, { turn: turn, longest: 2048 })
        })
    }
    // A character's picture turned a quarter clockwise (or back, turn -90).
    function turnPicture(id, kind, turn, then) {
        var raw = rawOf(id)
        var stored = raw && raw.build && raw.build.picture && raw.build.picture[kind]
        if (!Chars.pictureUrl(stored, id, kind, folder)) { if (then) then(false); return }
        keepPicture(id, kind, folder + "/" + stored, turn, then)
    }

    property var tokenMaker: null
    function cutToken(id, crop, then) {
        var maker = tokenMaker
        var r = rawOf(id)
        var picture = r && r.build && r.build.picture || {}
        var fromFull = !picture.portrait
        var source = Chars.pictureUrl(fromFull ? picture.full : picture.portrait, id, fromFull ? "full" : "portrait", folder)
        if (!source || !maker) { if (then) then(false); return }
        py.call("sailsheet.token_scratch", [], function(path) {
            maker.make(source, crop, path, function(square) {
                if (!square) { if (then) then(false); return }
                py.call("sailsheet.make_token", [id, square], function(made) {
                    if (!made || !made.ok) { if (then) then(false); return }
                    var now = rawOf(id)
                    var build = JSON.parse(JSON.stringify(now && now.build || {}))
                    var pic = build.picture && typeof build.picture === "object" ? build.picture : {}
                    var old = pic.token
                    pic.crop = { x: crop.x, y: crop.y, size: crop.size }
                    pic.token = made.stored
                    build.picture = pic
                    change(id, { build: build })
                    if (old && old !== made.stored) py.call("sailsheet.drop_picture", [id, old])
                    if (then) then(true)
                })
            })
        })
    }
    function defaultCrop(fromFull) {
        return fromFull ? { x: 0.5, y: 0.2, size: 0.42 } : { x: 0.5, y: 0.4, size: 0.8 }
    }

    function featureSections(c, showHidden) {
        if (!c) return []
        var entry = traits[c.id]
        var own = Chars.ownFeatures(c)
        var sections = entry && entry.pdf === c.pdf && entry.sections ? entry.sections : []
        if (c.pdf === "") sections = [{ title: qsTr("From Omasheet's builder"), features: Chars.builtFeatures(c) }]
        sections = sections.concat([{ title: qsTr("Added in Omasheet"), features: own.features, own: true }])
        var out = []
        for (var i = 0; i < sections.length; i++) {
            var s = sections[i]
            var shown = []
            var list = s.features || []
            for (var j = 0; j < list.length; j++) {
                var hidden = !s.own && list[j].name !== "" && own.hidden.indexOf(list[j].name) >= 0
                if (hidden && !showHidden) continue
                var f = {}
                for (var k in list[j]) f[k] = list[j][k]
                f.hidden = hidden
                f.own = !!s.own
                shown.push(f)
            }
            if (shown.length > 0) out.push({ title: s.title, features: shown })
        }
        return out
    }

    function slotsOf(c) {
        var book = bookOf(c)
        return c ? Res.spellSlots(c, book ? book.slots : null) : { slots: [], pact: null }
    }

    // Uses (count 1) or gives back (-1) a slot of a level, -1 for a pact
    // slot. Whether there was one.
    function useSlot(c, level, count) {
        var book = bookOf(c)
        var extras = Res.useSlot(c, book ? book.slots : null, level, count)
        if (extras) change(c.id, { extras: extras })
        return !!extras
    }

    // Prepares or unprepares a spell, keeping the list in
    // extras.spellbook.prepared as the app does (begun from the sheet's).
    function setPrepared(c, spells, name, on) {
        var list = Chars.preparedNames(c, spells)
        var key = String(name).toLowerCase()
        var i = list.indexOf(key)
        if (on && i < 0) list.push(key)
        else if (!on && i >= 0) list.splice(i, 1)
        else return
        var extras = {}
        for (var k in (c.extras || {})) extras[k] = c.extras[k]
        var book = {}
        for (var b in (extras.spellbook || {})) book[b] = extras.spellbook[b]
        book.prepared = list
        extras.spellbook = book
        change(c.id, { extras: extras })
    }

    function remove(id) {
        var c = character(id)
        characters = Chars.removeCharacter(characters, id)
        raw.characters = raw.characters.filter(function(r) { return !r || r.id !== id })
        save()
        if (c) py.call("sailsheet.remove_files", [JSON.stringify(c)])
    }

    // ---- The fight (encounter.json beside the list, as the app keeps it)

    property var fight: Fight.empty()
    property var monsterList: []
    property string monsterRules: ""
    property bool monstersLoading: false

    function loadFight(then) {
        py.call("sailsheet.read_encounter", [], function(text) {
            fight = Fight.parse(text)
            if (then) then()
        })
    }

    // Who's up while a fight is on: {round, now, next} (rows from
    // Fight.rows), or null when there's no fight.
    function turnOf(e) {
        if (!e || e.round <= 0) return null
        var current = function(r) { return r.current }
        var now = Fight.rows(e, characters).filter(current)[0]
        if (!now) return null
        var after = Fight.rows(Fight.step(e, characters, 1), characters).filter(current)[0]
        return { round: e.round, now: now, next: after && after.key !== now.key ? after : null }
    }

    // The next turn, as the party page's Next turn and the cover do.
    function nextTurn() {
        if (fight.round <= 0) return
        setFight(Fight.step(fight, characters, 1))
        var t = turnOf(fight)
        if (t) notify(qsTr("Round %1").arg(t.round), qsTr("%1's turn").arg(t.now.name))
    }

    function setFight(next) {
        if (!next) return false
        fight = next
        py.call("sailsheet.write_encounter", [Fight.text(next)], function(ok) {
            if (!ok) error = qsTr("Couldn't save the fight")
        })
        return true
    }

    // Monsters' stat blocks by their Open5e key, as they arrive (sheet.py
    // keeps each for offline use): the block, or {loading} / {missing}.
    property var blocks: ({})

    function loadBlock(ref) {
        if (!/^[a-z0-9_-]{1,100}$/.test(String(ref || "")) || blocks[ref]) return
        blocks = withKey(blocks, ref, { loading: true })
        py.call("sailsheet.sheet", ["creature", ref], function(r) {
            blocks = withKey(blocks, ref, r && r.ok && r.creature ? r.creature : { missing: true })
        })
    }

    // Only the blocks that arrived, for group rolls.
    function knownBlocks() {
        var out = {}
        for (var k in blocks) if (blocks[k] && blocks[k].name) out[k] = blocks[k]
        return out
    }

    // Concentration after damage, said in the banner: the save to keep it,
    // or that it ends at 0 hit points. True when it ended.
    function concentrationAfterDamage(name, spell, damage, down) {
        var check = Fight.concentrationCheck(spell, damage, down)
        if (!check) return false
        if (check.ends) notify(qsTr("%1's concentration ends").arg(name), qsTr("%1 is down, and %2 ends.").arg(name).arg(spell))
        else notify(qsTr("Concentration: DC %1").arg(check.dc), qsTr("%1 is concentrating on %2: a DC %3 Constitution save to keep it.").arg(name).arg(spell).arg(check.dc))
        return check.ends
    }

    function loadMonsters(rules) {
        rules = rules === "2024" ? "2024" : "2014"
        if (monstersLoading || (monsterRules === rules && monsterList.length > 0)) return
        monstersLoading = true
        py.call("sailsheet.monsters", [rules], function(r) {
            monstersLoading = false
            if (!r || !r.ok) return
            monsterList = (r.monsters || []).slice(0, 4000)
            monsterRules = rules
        })
    }

    // Rolls dice notation; label says what for. The result, also kept in
    // the history and shown in the banner and on the cover.
    function roll(label, notation) {
        var parsed = Dice.parse(notation)
        if (!parsed.ok) {
            shown(qsTr("Can't roll “%1”").arg(notation), "", "")
            return null
        }
        var result = Dice.roll(parsed)
        var entry = {
            label: label || parsed.notation,
            notation: parsed.notation,
            total: result.total,
            detail: Dice.breakdown(result),
            outcome: result.natural === 20 ? "crit" : result.natural === 1 ? "fumble" : "",
            natural: result.natural,
            time: Date.now()
        }
        history = Dice.pushHistory(history, entry)
        lastRoll = entry
        if (buzzer) buzzer.buzz(entry.outcome !== "")
        shown(entry.label, String(entry.total), entry.detail + (entry.outcome === "crit" ? "  " + qsTr("Natural 20!")
                                                       : entry.outcome === "fumble" ? "  " + qsTr("Natural 1") : ""))
        return entry
    }

    // A d20 roll with a bonus, in the chosen mode, which then goes back to normal.
    function rollCheck(label, bonus) {
        var mode = rollMode
        rollMode = "normal"
        var suffix = mode === "adv" ? " " + qsTr("(advantage)") : mode === "dis" ? " " + qsTr("(disadvantage)") : ""
        return roll(label + suffix, Dice.checkNotation(bonus, mode))
    }

    // A short message in the banner, with no roll.
    function notify(title, detail) {
        shown(title, "", detail)
    }

    function signed(n) {
        n = Number(n) || 0
        return n >= 0 ? "+" + n : String(n)
    }

    Python {
        id: py
        Component.onCompleted: {
            addImportPath(Qt.resolvedUrl("../../python"))
            importModule("rules", function() {
                py.call("rules.catalog_lists", [], function(r) { store.ruleLists = r || {} })
            })
            importModule("sailsheet", function() {
                py.call("sailsheet.sample", [], function(on) { store.sample = on === true })
                py.call("sailsheet.settings", [], function(s) { if (s) store.settings = s })
                py.call("sailsheet.folder", [], function(f) {
                    store.folder = f
                    store.load()
                })
            })
        }
        onError: {
            console.log("python: " + traceback)
            store.error = qsTr("Something went wrong reading the files")
        }
    }

}
