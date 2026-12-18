pragma Singleton
import QtQuick 2.0
import io.thp.pyotherside 1.5
import "../js/Characters.js" as Chars
import "../js/Dice.js" as Dice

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
    property string coverId: ""

    function character(id) {
        for (var i = 0; i < characters.length; i++) if (characters[i].id === id) return characters[i]
        return null
    }

    function load(then) {
        py.call("sailsheet.read_store", [], function(text) {
            characters = Chars.parseStore(text, folder)
            ready = true
            if (then) then()
        })
    }

    function save() {
        py.call("sailsheet.write_store", [Chars.serializeStore(characters, folder)], function(ok) {
            if (!ok) error = qsTr("Couldn't save the characters")
        })
    }

    // Changes some of a character's fields and saves.
    function change(id, changes) {
        characters = Chars.replaceCharacter(characters, id, changes)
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
        save()
        return c.id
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

    function remove(id) {
        var c = character(id)
        characters = Chars.removeCharacter(characters, id)
        save()
        if (c) py.call("sailsheet.remove_files", [JSON.stringify(c)])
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
            importModule("sailsheet", function() {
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
