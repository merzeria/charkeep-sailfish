import QtQuick 2.0
import Sailfish.Silica 1.0
import "qml/components"
import "qml/js/Resources.js" as Res
import "qml/js/Characters.js" as Chars

// Drives the real app on the stand-in Silica: import a shared character,
// change hit points, roll, rest, use the dice tray. Run by tests/run-qml.
// Anything going wrong prints "Error:" or ends with exit code 1.
Item {
    width: 540; height: 960
    Loader { id: main; source: "qml/harbour-sailsheet.qml" }

    property int step: 0
    property int waited: 0
    property var steps: []

    function fail(text) { console.log("Error: " + text); Qt.exit(1) }
    function check(ok, text) { if (!ok) fail(text); return ok }
    function page() { return MockState.stack.currentPage }
    function after(test, then) { steps.push({ test: test, then: then }) }
    function find(item, test) {
        if (test(item)) return item
        for (var i = 0; i < item.children.length; i++) { var f = find(item.children[i], test); if (f) return f }
        if (item.contentItem) return find(item.contentItem, test)
        return null
    }

    Component.onCompleted: {
        after(function() { return Store.ready }, function() {
            check(Store.characters.length === 0, "list should start empty")
            check(Store.folder.indexOf("/Documents/Omasheet") > 0, "folder " + Store.folder)
            MockState.stack.push(Qt.resolvedUrl("qml/pages/ImportPage.qml"))
        })
        after(function() { return page().looked }, function() {
            check(page().files.length === 4, "three shared files and a PDF, got " + page().files.length)
            var ysolde = page().files.filter(function(f) { return f.file === "Ysolde Marr.omasheet" })[0]
            page().importFile(ysolde)
        })
        after(function() { return page().characterId === "ysolde-marr" && !!page().c }, function() {
            var p = page()
            check(Store.characters.length === 1, "one character")
            check(p.stats.ac === 19, "AC from extras.app, got " + p.stats.ac)
            var max = p.c.hp.max
            check(max > 10, "has max HP")
            p.changeHp("=" + max)
            p.changeHp("7")
            check(p.c.hp.current === max - 7, "7 damage: " + JSON.stringify(p.c.hp))
            p.changeHp("+3")
            check(p.c.hp.current === max - 4, "3 healing")
            p.changeHp("t5")
            p.changeHp("6")
            check(p.c.hp.temp === 0 && p.c.hp.current === max - 5, "temporary HP soak first: " + JSON.stringify(p.c.hp))
            check(!p.changeHp("nonsense"), "nonsense refused")
            // What the rows show is what they roll.
            var athletics = find(p, function(it) { return it.bonus !== undefined && it.skill !== undefined && Chars.SKILLS.length && it.bonus === Chars.skillBonus(p.stats, "athletics") && it.bonus !== 0 })
            check(!!athletics, "a skill row with a bonus")
            var shown = find(athletics, function(it) { return it.text === Store.signed(athletics.bonus) })
            check(!!shown, "skill row shows " + Store.signed(athletics.bonus))
            var w = p.stats.weapons[0]
            check(!!w, "has a weapon")
            p.attack(w)
            p.damage(w)
            check(Store.history.length === 2, "two rolls in history")
            Store.rollMode = "adv"
            var r = Store.rollCheck("Stealth", 3)
            check(r.notation.replace(/ /g, "") === "2d20kh1+3" && Store.rollMode === "normal", "advantage once: " + r.notation)
            p.spendHitDie()
            check(p.hitDice.used === 1, "hit die spent")
            for (var i = 0; i < p.resources.length; i++) p.setExtras(Res.use(p.c, p.resources[i].name, 1))
            p.rest(true)
            check(p.c.hp.current === max && p.hitDice.used === 0, "long rest heals and gives dice back")
            for (var j = 0; j < p.resources.length; j++) check(p.resources[j].used === 0, "resource back: " + p.resources[j].name)
            p.changeHp("=0")
            check(p.saves.down, "down at 0")
            p.changeHp("1")
            check(p.saves.fail === 1, "damage while down fails a save")
            p.deathSave()
            p.changeHp("+5")
            check(!p.saves.down && !p.c.extras.table.deathSaves, "saves end when healed")
            var field = find(p, function(it) { return it.enterClicked !== undefined && it.placeholderText === "Damage or healing" })
            check(!!field, "HP field")
            field.text = "2"
            field.enterClicked()
            check(p.c.hp.current === 3 && field.text === "", "HP field applies on Enter")
            check(MockState.cover.c && MockState.cover.c.id === "ysolde-marr", "cover shows the character")
            MockState.stack.push(Qt.resolvedUrl("qml/pages/DicePage.qml"))
            var d = page()
            d.pool = d.pool
            d.modifier = 2
            check(d.notation === "1d20+2", "empty pool is a d20: " + d.notation)
            d.rollPool()
            check(Store.lastRoll.notation.replace(/ /g, "") === "1d20+2", "pool rolled")
            MockState.stack.pop()
            MockState.stack.pop()
            check(MockState.stack.depth === 1, "back on the list")
            MockState.stack.push(Qt.resolvedUrl("qml/pages/ImportPage.qml"))
        })
        after(function() { return page().looked }, function() {
            var pdf = page().files.filter(function(f) { return f.kind === "pdf" })[0]
            page().importFile(pdf)
        })
        after(function() { if (page().failure) fail("import: " + page().failure); return page().characterId === "wren-sk" && !!page().c }, function() {
            var p = page()
            check(p.c.className === "Wizard" && p.c.level === 3, "class and level from the sheet")
            check(p.c.hp.current === 15 && p.c.hp.max === 17, "HP from the sheet: " + JSON.stringify(p.c.hp))
            check(/\/Documents\/Omasheet\/Wren Æsk\.pdf$/.test(p.c.pdf), "sheet copied: " + p.c.pdf)
            p.changeHp("5")
            p.readSheet()
        })
        after(function() { return !page().reading }, function() {
            check(page().c.hp.current === 10, "reading again keeps the tracked HP")
            Store.remove("wren-sk")
            MockState.stack.pop()
        })
        after(function() { return true }, function() {
            Store.py.call("sailsheet.read_store", [], function(text) {
                var saved = JSON.parse(text).characters
                check(saved.length === 1 && saved[0].hp.current === 3, "saved HP")
                check(saved[0].pdf === "Ysolde Marr.pdf", "sheet path saved relative: " + saved[0].pdf)
                check(saved[0].extras && saved[0].extras.app, "extras.app kept")
                Store.remove("ysolde-marr")
                done = true
            })
        })
        after(function() { return done }, function() {
            check(Store.characters.length === 0, "removed")
            console.log("SMOKE OK")
            Qt.quit()
        })
    }
    property bool done: false

    Timer {
        interval: 50; repeat: true; running: true
        onTriggered: {
            if (step >= steps.length) return
            if (++waited > 100) { fail("timed out at step " + step); return }
            if (!steps[step].test()) return
            waited = 0
            var s = steps[step++]
            s.then()
        }
    }
}
