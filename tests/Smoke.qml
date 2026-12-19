import QtQuick 2.0
import Sailfish.Silica 1.0
import "qml/components"
import "qml/js/Resources.js" as Res
import "qml/js/Characters.js" as Chars
import "qml/js/Equipment.js" as Eq
import "qml/js/LevelUp.js" as LevelUp
import "qml/js/Encounter.js" as Fight
import "qml/js/SessionLog.js" as Log

// Drives the real app on the stand-in Silica: import a shared character,
// change hit points, roll, rest, use the dice tray. Run by tests/run-qml.
// Anything going wrong prints "Error:" or ends with exit code 1.
Item {
    id: root
    width: 540; height: 960
    Loader { id: main; source: "qml/harbour-sailsheet.qml" }

    property int step: 0
    property int waited: 0
    property var steps: []

    function fail(text) { console.log("Error: " + text); Qt.exit(1) }
    function check(ok, text) { if (!ok) fail(text); return ok }
    function findBanner(it) {
        if (it.objectName === "rollBanner") return it
        for (var i = 0; i < it.children.length; i++) { var f = findBanner(it.children[i]); if (f) return f }
        return null
    }
    function bannerText(b) {
        var out = []
        function walk(it) { if (it.text !== undefined && typeof it.text === "string") out.push(it.text); for (var i = 0; i < it.children.length; i++) walk(it.children[i]) }
        walk(b)
        return out.join(" ")
    }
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
            check(p.c.hp.current === 3 && field.text === "", "HP field applies on Enter: " + JSON.stringify(p.c.hp) + " [" + field.text + "]")
            check(MockState.cover.c && MockState.cover.c.id === "ysolde-marr", "cover shows the character")

            // Guns: four shots, then empty until reloaded; a 1 misfires.
            function weapon(name) { return p.stats.weapons.filter(function(x) { return x.name === name })[0] }
            var pistol = weapon("Pistol")
            check(pistol && pistol.shots === 4, "pistol loads 4: " + JSON.stringify(pistol))
            for (var n = 0; n < 6; n++) { p.attack(pistol); if (Res.misfired(p.c, pistol)) p.repairWeapon(pistol) }
            check(Res.shotsLeft(p.c, pistol) === 0, "pistol emptied")
            var before = Store.history.length
            p.attack(pistol)
            check(Store.history.length === before, "an empty gun doesn't fire")
            p.reloadWeapon(pistol)
            check(Res.shotsLeft(p.c, pistol) === 4, "reloaded")
            p.setExtras(Res.setMisfired(p.c, pistol, true))
            p.attack(pistol)
            check(Store.history.length === before, "a misfired gun doesn't fire")
            p.repairWeapon(pistol)

            // Mastery: Vex gives the next attack advantage; Graze rolls the modifier.
            var rapier = weapon("Rapier")
            p.attack(rapier)
            check(p.masteryWeapon && p.masteryWeapon.mastery === "Vex", "Vex offered")
            p.vexed = true
            p.masteryWeapon = null
            p.attack(rapier)
            check(/kh1/.test(Store.lastRoll.notation) && !p.vexed, "Vex attack has advantage: " + Store.lastRoll.notation)
            p.attack(weapon("Greataxe"))
            p.graze(p.masteryWeapon)
            check(Store.lastRoll.total === 3 && !p.masteryWeapon, "graze deals the modifier")

            // Conditions and exhaustion.
            // The pictures that came in the shared file: the portrait on the
            // page, both full screen.
            var cp = page()
            check(/\/pictures\/ysolde-marr-portrait-\d+\.png$/.test(cp.portraitSource), "portrait shown: " + cp.portraitSource)
            check(/full-\d+\.png$/.test(cp.pictures.full), "full picture kept: " + cp.pictures.full)
            cp.showPictures()
            check(page().pictures.length === 2 && page().pictures[1].title === "Full picture", "both full screen")
            MockState.stack.pop()
            MockState.stack.push(Qt.resolvedUrl("qml/pages/ConditionsPage.qml"), { characterId: "ysolde-marr" })
            var cp = page()
            cp.set(Res.toggleCondition(cp.c, "Poisoned"))
            cp.set(Res.setExhaustion(cp.c, 2))
            check(cp.on.length === 1 && cp.on[0] === "Poisoned" && cp.exhaustion === 2, "poisoned, exhaustion 2")
            MockState.stack.pop()
            p.rest(true)
            check(Res.exhaustionOf(p.c) === 1 && Res.conditionsOf(p.c).length === 1, "a long rest takes one exhaustion level")

            // Equipment: coins, gear, attunement up to three.
            MockState.stack.push(Qt.resolvedUrl("qml/pages/EquipmentPage.qml"), { characterId: "ysolde-marr" })
            var ep = page()
            ep.set(Eq.setCoin(ep.e, "gp", 25))
            ep.set(Eq.addItem(ep.e, "Rope, hempen (50 feet)", 1))
            ep.set(Eq.addItem(ep.e, "rope, hempen (50 feet)", 1))
            var rope = Eq.list(ep.e, "items").filter(function(x) { return /rope/i.test(x.name) })[0]
            check(ep.coins.gp === 25 && rope.qty === 2, "coins and gear: " + JSON.stringify(rope))
            check(Eq.toggleAttuned(ep.e, 3).error === "full", "no fourth attunement")
            ep.set(Eq.toggleAttuned(ep.e, 0).equipment)
            ep.set(Eq.toggleAttuned(ep.e, 3).equipment)
            check(Eq.list(ep.e, "magic")[3].attuned === true, "attuned after ending one")
            ep.set(Eq.setCountAmmo(ep.e, true))
            MockState.stack.pop()
            check(Res.countsAmmo(p.c), "the table counts ammunition")
            p.changeHp("=3")
            MockState.stack.push(Qt.resolvedUrl("qml/pages/DicePage.qml"))
            var d = page()
            d.pool = d.pool
            d.modifier = 2
            check(d.notation === "1d20+2", "empty pool is a d20: " + d.notation)
            var banner = findBanner(MockState.window)
            banner.shown = false
            d.rollPool()
            check(Store.lastRoll.notation.replace(/ /g, "") === "1d20+2", "pool rolled")
            check(!banner.shown, "no banner on the dice page, which lists the roll")
            check(MockState.taps + MockState.buzzes > 0, "the roll is felt")
            check(MockState.awake, "the screen is kept on")
            var before = Store.lastRoll
            MockState.shake(0.3, 9.7, 0.5)
            check(Store.lastRoll === before, "tilting isn't shaking")
            MockState.shake(18, 14, 6)
            check(Store.lastRoll === before, "a 2.4 g jolt isn't enough")
            MockState.shake(22, 14, 6)
            var shaken = Store.lastRoll
            check(shaken !== before && shaken.notation.replace(/ /g, "") === "1d20+2", "a shake rolls the pool")
            MockState.shake(24, 14, 6)
            check(Store.lastRoll === shaken, "one shake, one roll")
            var status = find(d, function(it) { return typeof it.text === "string" && it.text.indexOf("Shake to roll:") === 0 })
            check(!status, "nothing said while shaking works: " + (status && status.text))
            MockState.stack.pop()
            Store.roll("Elsewhere", "1d6")
            check(banner.shown, "a roll elsewhere shows the banner")
            MockState.stack.pop()
            check(MockState.stack.depth === 1, "back on the list")
            MockState.stack.push(Qt.resolvedUrl("qml/pages/ImportPage.qml"))
        })
        after(function() { return page().looked }, function() {
            check(page().files.every(function(f) { return f.file !== "Ysolde Marr.pdf" }), "Ysolde's own sheet isn't offered")
            var pdf = page().files.filter(function(f) { return f.file === "ddb_123.pdf" })[0]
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
            MockState.stack.push(Qt.resolvedUrl("qml/pages/FeaturesPage.qml"), { characterId: "wren-sk" })
        })
        after(function() { return page().entry && !page().entry.loading }, function() {
            var fp = page()
            check(fp.sections.length === 1 && fp.sections[0].title === "Wizard Features"
                  && fp.sections[0].features[0].name === "Arcane Recovery", "features from the sheet: " + JSON.stringify(fp.sections))
            fp.toggle("0/0")
            check(fp.open["0/0"] === true, "a feature opens")
            MockState.stack.pop()
            check(page().casts, "a wizard casts")
            MockState.stack.push(Qt.resolvedUrl("qml/pages/SpellsPage.qml"), { characterId: "wren-sk" })
        })
        after(function() { return page().entry && !page().entry.loading }, function() {
            var p = page()
            check(p.spells.length === 5, "five spells, got " + p.spells.length)
            check(p.slots.slots.length === 2 && p.slots.slots[0].max === 4 && p.slots.slots[1].max === 2, "slots 4 and 2: " + JSON.stringify(p.slots))
            check(p.prepares && p.prepared.indexOf("magic missile") >= 0 && p.prepared.indexOf("shield") < 0, "prepared from the sheet")
            var shield = p.spells.filter(function(x) { return x.name === "Shield" })[0]
            check(!p.ready(shield), "Shield not prepared")
            Store.setPrepared(p.c, p.spells, "Shield", true)
            check(p.ready(shield) && p.c.extras.spellbook.prepared.indexOf("shield") >= 0, "Shield prepared")
            p.onlyPrepared = true
            var shown = 0
            var groups = p.groups()
            for (var i = 0; i < groups.length; i++) shown += groups[i].spells.length
            check(shown === 4, "only prepared hides Detect Magic: " + shown)
            check(Store.useSlot(p.c, 1, 1) && p.slots.slots[0].used === 1, "slot used")
            MockState.stack.push(Qt.resolvedUrl("qml/pages/SpellPage.qml"), { characterId: "wren-sk", spellName: "Magic Missile" })
            var sp = page()
            var ways = sp.ways()
            check(ways.length === 2 && ways[0].slot === 1 && ways[0].left === 3, "cast at 1 or 2: " + JSON.stringify(ways))
            sp.cast(ways[0])
            check(Store.slotsOf(sp.c).slots[0].used === 2, "casting used a slot")
            MockState.stack.pop()
            MockState.stack.push(Qt.resolvedUrl("qml/pages/SpellPage.qml"), { characterId: "wren-sk", spellName: "Detect Magic [R]" })
            check(page().ways().some(function(w) { return w.slot === 0 }), "ritual offered")
            MockState.stack.pop()
            MockState.stack.push(Qt.resolvedUrl("qml/pages/SpellPage.qml"), { characterId: "wren-sk", spellName: "Fire Bolt" })
            check(page().dice === "1d10" && page().ways().length === 0, "cantrip rolls its damage: " + page().dice)
        })
        after(function() { return !page().info.loading }, function() {
            check(page().info.missing, "no description offline")
            MockState.stack.pop()
            MockState.stack.pop()
            page().rest(true)
            check(Store.slotsOf(page().c).slots[0].used === 0, "long rest gives slots back")
            // A level-up: XP past level 4, then the wizard, offline (the
            // wiki's lists can't be had, so hit points and the review).
            check(LevelUp.target(page().c) === 0, "no level due at 900 XP")
            Store.change("wren-sk", { xp: 2700 })
            check(LevelUp.due(page().c) && LevelUp.target(page().c) === 4, "level 4 due at 2700 XP")
            MockState.stack.push(Qt.resolvedUrl("qml/pages/LevelUpPage.qml"), { characterId: "wren-sk" })
        })
        after(function() { return page().busy === "" && page().lv && page().lv.plan }, function() {
            var p = page()
            check(p.lv.className === "Wizard" && p.lv.classFrom === 3 && p.lv.classTo === 4, "levels the wizard: " + JSON.stringify(p.lv))
            check(p.lv.steps.join() === "class,hp,review", "steps offline: " + p.lv.steps)
            check(p.lv.plan.hitDie === 6, "wizard's hit die")
            p.next()
            check(p.step === "hp" && !p.canGoOn, "hit points wanted")
            p.rollHp()
            check(p.lv.choices.hp.how === "roll" && p.lv.choices.hp.gain >= 1, "rolled: " + JSON.stringify(p.lv.choices.hp))
            p.lv = LevelUp.chooseHp(p.lv, "average")
            check(p.lv.choices.hp.how === "roll", "a roll stands")
            hpGain = p.lv.choices.hp.gain
            p.next()
            check(p.step === "review" && p.last, "review last")
            p.next()
            check(p.busy === "write", "writing")
        })
        after(function() { return page().done && page().busy === "" }, function() {
            var w = Store.character("wren-sk")
            check(w.sheetLevel === 4, "sheet level 4: " + w.sheetLevel)
            check(w.hp.max === 17 + hpGain && w.hp.current === 17 + hpGain, "hit points gained: " + JSON.stringify(w.hp) + " +" + hpGain)
            check(w.stats.maxHp === 17 + hpGain, "the sheet says so too: " + w.stats.maxHp)
            check(LevelUp.target(w) === 0, "nothing more due")
            MockState.stack.pop()
            Store.remove("wren-sk")
            MockState.stack.pop()

            // The rules on their own, on made-up characters.
            var fighter = { id: "x", name: "X", className: "Fighter", xp: 0, milestone: true, level: 3, sheetLevel: 3,
                            rules: "2024", pdf: "", stats: { abilities: { str: { score: 16 }, dex: { score: 12 }, int: { score: 9 } },
                            saves: {}, skills: { athletics: { value: 5, prof: 1 } }, weapons: [] },
                            hp: { max: 28, current: 20, temp: 0 }, feats: [], spells: [], build: null, extras: null, equipment: null }
            check(LevelUp.target(fighter) === 4, "milestone levels when asked")
            var opts = LevelUp.classOptions(fighter)
            var wizard = opts.filter(function(o) { return o.key === "wizard" })[0]
            check(opts[0].own && opts[0].name === "Fighter" && wizard && wizard.missing.join() === "int", "multiclass needs: " + JSON.stringify(wizard))
            var lv = LevelUp.withPlan(LevelUp.start(fighter), fighter,
                                      { hitDie: 10, reminders: [{ kind: "asi", level: 4 }], subclassLevel: 3, levels: [] })
            check(lv.steps.join() === "class,hp,asi,subclass,mastery,review", "fighter 4 steps: " + lv.steps)
            check(lv.plan.hpAverage === 6, "average without a sheet: " + lv.plan.hpAverage)
            check(LevelUp.masteryCount(lv, fighter) === 4, "four masteries to choose")
            lv = LevelUp.toggleMastery(lv, fighter, "Rapier")
            lv = LevelUp.changeAbility(LevelUp.changeAbility(LevelUp.changeAbility(lv, "str", 1), "str", 1), "dex", 1)
            check(lv.choices.asi.str === 2 && !lv.choices.asi.dex && LevelUp.pointsLeft(lv) === 0, "two points")
            lv = LevelUp.levelClass(lv, fighter, "Rogue")
            lv = LevelUp.withPlan(lv, fighter, { hitDie: 8, reminders: [], subclassLevel: 3, levels: [] })
            check(lv.classFrom === 0 && lv.steps.join() === "class,skill,hp,mastery,review", "new rogue: " + lv.steps)
            check(LevelUp.skillOptions(lv, fighter).filter(function(o) { return o.has }).length === 1, "athletics already")
            lv = LevelUp.setChoice(LevelUp.chooseHp(lv, "average"), "skill", "stealth")
            var o = LevelUp.finish(JSON.parse(JSON.stringify(fighter)), lv, false)
            check(o.sheetLevel === 4 && o.level === 4 && o.build.classes.length === 2 && o.build.classes[1].name === "Rogue"
                  && o.build.classes[1].level === 1 && o.build.classes[0].level === 3, "classes after: " + JSON.stringify(o.build))
            check(o.hp.max === 28 + 5 && o.extras.profs[0].name === "stealth", "hit points and the skill: " + JSON.stringify(o))
            check(LevelUp.levelupArgs(lv, fighter).join(" ").indexOf("--class-text Fighter 3 / Rogue 1") >= 0, "class box for the sheet")

            // The party page: Ysolde, two goblins, initiative and turns.
            Fight.setRoller(function(sides) { return sides === 20 ? 10 : 3 })
            MockState.stack.push(Qt.resolvedUrl("qml/pages/PartyPage.qml"))
        })
        after(function() { return page().rows !== undefined }, function() {
            var p = page()
            check(p.rows.length === 0, "an empty fight")
            p.set(Fight.addParty(Store.fight, Store.characters))
            check(p.rows.length === 1 && p.rows[0].name === "Ysolde Marr" && p.rows[0].kind === "pc", "the party joins: " + JSON.stringify(p.rows))
            MockState.stack.push(Qt.resolvedUrl("qml/pages/AddMonsterPage.qml"))
            var a = page()
            a.pick({ name: "Goblin", dice: "2d6", hp: 7, ac: 15, init: 2, type: "Humanoid", ref: "srd_goblin" })
            var fields = []
            function walk(it) { if (it.label !== undefined && it.validator !== undefined) fields.push(it); for (var i = 0; i < it.children.length; i++) walk(it.children[i]) }
            walk(a)
            fields.filter(function(f) { return f.label === "How many" })[0].text = "2"
            a.add()
            p = page()
            check(p.rows.length === 3, "two goblins: " + p.rows.map(function(r) { return r.name }))
            var goblins = p.rows.filter(function(r) { return r.kind === "monster" })
            check(goblins[0].name === "Goblin 1" && goblins[1].name === "Goblin 2" && goblins[0].hp.max === 6 && goblins[0].ac === 15,
                  "numbered, hit dice rolled: " + JSON.stringify(goblins[0]))
            p.set(Fight.setInitiative(Store.fight, goblins[1].key, "19"))
            p.set(Fight.start(Store.fight, Store.characters))
            check(Store.fight.round === 1 && p.rows[0].name === "Goblin 2" && p.rows[0].current, "goblin 2 first: " + JSON.stringify(p.rows[0]))
            check(p.rows.every(function(r) { return r.init !== null }), "initiative rolled for the rest")
            p.set(Fight.monsterHp(Store.fight, p.rows.filter(function(r) { return r.name === "Goblin 1" })[0].key, "6"))
            p.nextTurn()
            var now = p.rows.filter(function(r) { return r.current })[0]
            check(now.kind === "pc", "a defeated goblin is skipped: " + now.name)
            p.nextTurn()
            check(Store.fight.round === 2 && p.rows[0].current, "round 2 at the top")
            // The cover follows the fight, and its next action passes the turn.
            var t = MockState.cover.turn
            check(t && t.round === 2 && t.now.key === p.rows[0].key && !!t.next && t.next.key !== t.now.key, "cover: " + JSON.stringify(t && { now: t.now.name, next: t.next && t.next.name }))
            var nextAction = find(MockState.cover, function(it) { return it.iconSource === "image://theme/icon-cover-next" })
            check(!!nextAction && nextAction.parent.parent.enabled, "a next-turn action during the fight")
            nextAction.triggered()
            check(MockState.cover.turn.now.key === t.next.key, "the cover passed the turn")
            p.set(Fight.step(Store.fight, Store.characters, -1))
            check(Store.fight.round === 2 && p.rows[0].current, "and back")
            // Group rolls: the goblins' stat blocks can't be had offline,
            // so their bonus isn't known; Ysolde's DEX save is the sheet's.
            MockState.stack.push(Qt.resolvedUrl("qml/pages/GroupRollPage.qml"))
            var g = page()
            g.who = "everyone"
            g.roll()
            check(g.result.results.length === 3 && g.result.what === "save:dex", "everyone rolls: " + JSON.stringify(g.result))
            var ys = g.result.results.filter(function(r) { return r.kind === "pc" })[0]
            check(ys.known && ys.natural === 10 && ys.total === 10 + Chars.saveBonus(Chars.statsOf(Store.character("ysolde-marr")), "dex"), "Ysolde's save: " + JSON.stringify(ys))
            check(g.result.results.filter(function(r) { return r.kind === "monster" }).every(function(r) { return !r.known }), "monsters' bonus not known offline")
            var withDc = Fight.groupRoll(Store.fight, Store.characters, { srd_goblin: { name: "Goblin", abilities: { dex: { score: 14, mod: 2 } }, saves: { dex: 2 }, skills: { stealth: 6 } } },
                                         "check:stealth", "monsters", 15, "adv")
            check(withDc.results.length === 2 && withDc.results[0].bonus === 6 && withDc.results[0].rolls.length === 2 && withDc.results[0].pass === true,
                  "monsters' stealth with advantage and DC: " + JSON.stringify(withDc.results[0]))
            MockState.stack.pop()

            // Concentration: a goblin concentrating takes damage; then drops.
            var gob = p.rows.filter(function(r) { return r.name === "Goblin 2" })[0]
            p.set(Fight.setMonsterConcentration(Store.fight, gob.key, "Bless"))
            check(page().rows.filter(function(r) { return r.key === gob.key })[0].concentration === "Bless", "goblin concentrating")
            MockState.stack.push(Qt.resolvedUrl("qml/pages/MonsterPage.qml"), { key: gob.key })
            var mp = page()
            check(mp.block && (mp.block.missing || mp.block.loading), "no stat block offline: " + JSON.stringify(mp.block))
            Store.blocks = Store.withKey(Store.blocks, "srd_goblin", { name: "Goblin Warrior", size: "Small", type: "Fey", ac: 15, hp: 10, dice: "3d6",
                abilities: { str: { score: 8, mod: -1 }, dex: { score: 15, mod: 2 }, con: { score: 10, mod: 0 } }, saves: { str: -1, dex: 2, con: 0 },
                skills: { stealth: 6 }, passive: 9, languages: "Common, Goblin", cr: "1/4", xp: 50, traits: [],
                actions: [{ name: "Scimitar", kind: "action", text: "Melee Attack Roll: +4 <x>", hit: 4, damage: "1d6+2", damageType: "slashing" },
                          { name: "Nimble Escape", kind: "bonus", text: "Disengage or Hide." }] })
            check(mp.block.name === "Goblin Warrior" && mp.abilityLine() === "STR 8 (-1)  DEX 15 (+2)  CON 10 (+0)" && mp.skillsLine() === "Stealth +6"
                  && mp.savesLine() === "", "stat block lines: " + mp.abilityLine() + " | " + mp.skillsLine())
            var banner = findBanner(MockState.window)
            mp.changeHp("2")
            check(banner.shown && /DC 10 Constitution/.test(Store.history.length >= 0 ? bannerText(banner) : ""), "concentration save: " + bannerText(banner))
            check(mp.row.concentration === "Bless", "still concentrating")
            mp.changeHp("99")
            check(mp.row.concentration === "" && /ends/.test(bannerText(banner)), "ends at 0: " + bannerText(banner))
            MockState.stack.pop()
            p = page()

            // A character concentrating, from casting: Ysolde's page.
            Store.change("ysolde-marr", { extras: Fight.withConcentration(Store.character("ysolde-marr"), "Hunter's Mark") })
            MockState.stack.push(Qt.resolvedUrl("qml/pages/CharacterPage.qml"), { characterId: "ysolde-marr" })
            var yp = page()
            var ymax = Store.character("ysolde-marr").hp.max
            yp.changeHp("=" + ymax)
            var hurt = Math.min(ymax - 1, 24)
            yp.changeHp(String(hurt))
            check(Fight.concentrationOfCharacter(Store.character("ysolde-marr")) === "Hunter's Mark"
                  && new RegExp("DC " + Math.max(10, Math.floor(hurt / 2)) + " Constitution").test(bannerText(banner)),
                  "character's save after " + hurt + " damage: " + bannerText(banner))
            yp.setConcentration("")
            check(Fight.concentrationOfCharacter(Store.character("ysolde-marr")) === "", "ended by hand")
            yp.changeHp("=3")
            MockState.stack.pop()
            p = page()

            p.endFight()
            check(Store.fight.round === 0 && p.rows.length === 1, "the monsters leave")
        })
        after(function() { return true }, function() {
            Store.py.call("sailsheet.read_encounter", [], function(text) {
                var saved = Fight.parse(text)
                check(saved.combatants.length === 1 && saved.combatants[0].id === "ysolde-marr" && saved.round === 0, "encounter.json saved: " + text)
                fightSaved = true
            })
        })
        after(function() { return fightSaved }, function() {
            MockState.stack.pop()
            // Everything above went into the session log as it happened.
            var kinds = Store.sessionLog.entries.map(function(e) { return e.kind })
            var says = Store.sessionLog.entries.map(Log.say)
            for (var k = 0; k < ["damage", "heal", "rest", "cast", "level", "xp", "fight", "condition"].length; k++) {
                var want = ["damage", "heal", "rest", "cast", "level", "xp", "fight", "condition"][k]
                check(kinds.indexOf(want) >= 0, "logged a " + want + ": " + kinds.join())
            }
            check(says.some(function(t) { return /^Wren Æsk reached level 4$/.test(t) }), "level-up in words: " + says.join(" | "))
            check(says.some(function(t) { return /^A fight with Goblin ×2 ended after 2 rounds: 2 of 2 defeated$/.test(t) }), "the fight in words")
            MockState.stack.push(Qt.resolvedUrl("qml/pages/SessionLogPage.qml"))
            var lp = page()
            check(lp.session && lp.session.number === 1 && lp.session.entries.length === Store.sessionLog.entries.length, "one session so far")
            check(lp.addNote({ text: "Met the ferryman", focus: true }), "a note")
            check(Store.sessionLog.entries[Store.sessionLog.entries.length - 1].text === "Met the ferryman", "note kept")
            Store.setLog(Log.startSession(Store.sessionLog))
            check(lp.sessions.length === 2 && lp.session.entries.length === 0, "a new session: " + lp.sessions.length)
            Store.setLog(Log.setTitle(Store.sessionLog, lp.session.start, "The smugglers' cove"))
            check(lp.session.title === "The smugglers' cove", "named")
            MockState.stack.pop()
            // A sync takes changes in without logging them.
            var count = Store.sessionLog.entries.length
            Store.change("ysolde-marr", { hp: { max: Store.character("ysolde-marr").hp.max, current: 1, temp: 0 } })
            check(Store.sessionLog.entries.length === count + 1, "damage logged")
            logCount = Store.sessionLog.entries.length
            Store.py.call("sailsheet.read_store", [], function(text) {
                var d = JSON.parse(text)
                d.characters[0].hp.current = 2
                Store.py.call("sailsheet.write_store", [JSON.stringify(d)], function() {
                    Store.load(function() { quietDone = true }, true)
                })
            })
        })
        after(function() { return quietDone }, function() {
            check(Store.sessionLog.entries.length === logCount, "a quiet load logs nothing")
            check(Store.sessionLog.seen["ysolde-marr"].hp.current === 2, "but sees it")
            Store.py.call("sailsheet.read_log", [], function(text) {
                check(Log.parse(text).entries.length === logCount, "session-log.json saved")
                logSaved = true
            })
        })
        after(function() { return logSaved }, function() {
            Store.change("ysolde-marr", { hp: { max: Store.character("ysolde-marr").hp.max, current: 3, temp: 0 } })
        })
        after(function() { return true }, function() {
            Store.py.call("sailsheet.read_store", [], function(text) {
                var saved = JSON.parse(text).characters
                check(saved.length === 1 && saved[0].hp.current === 3, "saved HP")
                check(saved[0].pdf === "Ysolde Marr.pdf", "sheet path saved relative: " + saved[0].pdf)
                check(saved[0].extras && saved[0].extras.app, "extras.app kept")
                check(saved[0].extras.bulk && saved[0].extras.bulk.length === 40000 && saved[0].extras.table,
                      "big extras kept whole beside the table's changes")
                Store.remove("ysolde-marr")
                done = true
            })
        })
        after(function() { return done }, function() {
            MockState.stack.push(Qt.resolvedUrl("qml/pages/SyncPage.qml"))
            var sp = page()
            var fields = []
            function walk(it) { if (it.enterClicked !== undefined) fields.push(it); for (var i = 0; i < it.children.length; i++) walk(it.children[i]); if (it.contentItem) walk(it.contentItem) }
            walk(sp)
            fields[0].text = "127.0.0.1:1"
            fields[1].text = "123456"
            sp.run()
            check(sp.busy, "syncing")
        })
        after(function() { return !page().busy }, function() {
            check(page().result && page().result.error === "unreachable", "no computer there: " + JSON.stringify(page().result))
            MockState.stack.pop()
            check(Store.characters.length === 0, "removed")

            // The builder: a level-1 Fighter made here, offline (so without
            // the wiki's features), with the app's own numbers.
            MockState.stack.push(Qt.resolvedUrl("qml/pages/BuilderPage.qml"))
        })
        after(function() { return page().v && page().v.active }, function() {
            var b = page()
            check(b.stepName === "basics" && !b.v.canGoOn, "basics first, needing a name and class")
            b.set("name", "Hollis Æsk")
            b.set("className", "Fighter")
            b.set("startLevel", 2)
        })
        after(function() { return page().d.className === "Fighter" && !page().fetching }, function() {
            var b = page()
            check(b.planFailed && b.d.name === "Hollis Æsk" && b.v.canGoOn, "offline: no plan, but can go on: " + [b.planFailed, b.d.name, b.v.canGoOn, JSON.stringify(b.v.plan)])
            check(b.v.steps.join() === "basics,species,background,abilities,skills,style,equipment,review", "steps: " + b.v.steps.join())
            b.act("next")
        })
        after(function() { return page().stepName === "species" }, function() {
            check(!page().v.canGoOn, "a species is needed")
            page().set("species", "Dwarf")
        })
        after(function() { return page().d.species === "Dwarf" }, function() { page().act("next") })
        after(function() { return page().stepName === "background" }, function() { page().set("background", "Soldier") })
        after(function() { return page().d.background === "Soldier" }, function() { page().act("next") })
        after(function() { return page().stepName === "abilities" }, function() {
            var b = page()
            check(b.v.scores.str.base === 15 && b.v.scores.cha.base === 8, "the standard array: " + JSON.stringify(b.v.scores.str))
            b.set("method", "manual")
        })
        after(function() { return page().d.method === "manual" }, function() {
            // Scores from the table's own dice, typed in.
            var fields = []
            function walk(it) { if (it.inputMethodHints === Qt.ImhDigitsOnly && it.visible) fields.push(it); for (var i = 0; i < it.children.length; i++) walk(it.children[i]) }
            walk(page())
            check(fields.length === 6 && fields[0].text === "10", "six fields, each at 10: " + fields.length)
            typedStr = fields[0]
            typedStr.forceActiveFocus()
            typedStr.text = "25"
            typedStr.focus = false
        })
        after(function() { return page().v.scores.str.base !== 10 }, function() {
            var b = page()
            check(b.v.scores.str.base === 18 && typedStr.text === "18", "25 is kept as 18, and shown so: " + b.v.scores.str.base + " " + typedStr.text)
            b.set("method", "pointbuy")
            for (var i = 0; i < 7; i++) b.act("change_score", ["str", 1])
            for (var j = 0; j < 7; j++) b.act("change_score", ["con", 1])
            b.act("change_score", ["dex", 1])
        })
        after(function() { return page().v.scores.dex.base === 9 }, function() {
            var b = page()
            check(b.v.scores.str.base === 15 && b.v.scores.con.base === 15 && b.v.pointsLeft === 8, "point buy: " + b.v.pointsLeft)
            b.act("next")
        })
        after(function() { return page().stepName === "bonuses" }, function() {
            var b = page()
            check(!b.v.canGoOn && b.v.bonusRule.allowed.join() === "str,dex,con", "the Soldier's three: " + b.v.bonusRule.allowed.join())
            b.act("change_bonus", ["str", 1])
            b.act("change_bonus", ["str", 1])
            b.act("change_bonus", ["con", 1])
            b.act("change_bonus", ["dex", 1])
        })
        after(function() { return page().v.scores.con.score === 16 }, function() {
            var b = page()
            check(b.v.scores.str.score === 17 && b.v.scores.dex.score === 9 && b.v.canGoOn, "+2 and +1, no more: " + JSON.stringify(b.v.bonusRule.chosen))
            b.act("next")
        })
        after(function() { return page().stepName === "skills" }, function() {
            var b = page()
            check(b.v.skillRule.fixed.join() === "athletics,intimidation" && b.v.skillRule.classCount === 2, "the Soldier's skills fixed: " + JSON.stringify(b.v.skillRule))
            b.act("toggle_skill", ["perception"])
            b.act("toggle_skill", ["survival"])
            b.act("toggle_skill", ["history"])
        })
        after(function() { return page().v.skillRule.chosen.length === 2 && page().v.canGoOn }, function() {
            check(page().v.skillRule.chosen.join() === "perception,survival", "two, no more")
            page().act("next")
        })
        after(function() { return page().stepName === "style" }, function() { page().set("style", "Defense") })
        after(function() { return page().d.style === "Defense" }, function() { page().act("next") })
        after(function() { return page().stepName === "equipment" }, function() {
            check(page().v.classKit.indexOf("Chain Mail") >= 0 && page().v.classKit.indexOf("8 Javelin") >= 0, "the kit: " + page().v.classKit.join(", "))
            page().act("next")
        })
        after(function() { return page().stepName === "review" }, function() {
            var p = page().preview
            check(p.ac === 17, "chain mail and Defense: AC " + p.ac + " " + JSON.stringify(p.acParts))
            check(page().v.hp === 14, "d10, +3 from Constitution, +1 Dwarven Toughness: " + page().v.hp)
            check(p.skills.athletics.value === 5 && p.saves.con.value === 5 && p.speed === "30 ft.", "proficiencies: " + p.skills.athletics.value)
            var sword = p.attacks.filter(function(a) { return a.name === "Greatsword" })[0]
            check(sword && sword.bonus === "+5" && sword.damage === "2d6+3 slashing", "greatsword: " + JSON.stringify(sword))
            page().create()
        })
        after(function() { return page().characterId === "hollis-aesk" && !!page().c }, function() {
            var c = Store.character("hollis-aesk")
            check(c.name === "Hollis Æsk" && c.className === "Fighter" && c.hp.max === 14 && c.hp.current === 14, "made: " + JSON.stringify(c.hp))
            check(page().stats.ac === 17 && Chars.skillBonus(page().stats, "athletics") === 5, "rolls with the app's numbers")
            var r = Store.rawOf("hollis-aesk")
            check(r.build.styles[0] === "Defense" && r.equipment.armor.name === "Chain Mail" && r.extras.app.level === 1 && r.pdf === "",
                  "kept as the app keeps it")
            check(c.level === 2 && c.sheetLevel === 1 && LevelUp.target(c) === 2, "made at level 1, with level 2 to come: " + [c.level, c.sheetLevel, LevelUp.due(c), JSON.stringify(Store.rawOf("hollis-aesk")).slice(0, 160)])
            MockState.stack.push(Qt.resolvedUrl("qml/pages/LevelUpPage.qml"), { characterId: "hollis-aesk" })
        })
        after(function() { return page().busy === "" && page().lv && page().lv.plan }, function() {
            var p = page()
            // The builder leaves the masteries to the first level-up, as the app's does.
            check(p.lv.steps.join() === "class,hp,mastery,review", "a fighter's level 2, offline: " + p.lv.steps)
            p.next()
            p.lv = LevelUp.chooseHp(p.lv, "average")
            p.next()
            var c = Store.character("hollis-aesk")
            p.lv = LevelUp.toggleMastery(LevelUp.toggleMastery(LevelUp.toggleMastery(p.lv, c, "Greatsword"), c, "Flail"), c, "Javelin")
            check(p.canGoOn, "three masteries")
            p.next()
            p.next()
        })
        after(function() { return page().done && page().busy === "" }, function() {
            var r = Store.rawOf("hollis-aesk")
            check(r.sheetLevel === 2 && r.hp.max === 14 + 6 + 1 + 3, "level 2 hit points: " + JSON.stringify(r.hp))
            check(r.extras.app.level === 2 && r.extras.app.ac === 17, "the numbers worked out here, for level 2: " + JSON.stringify(r.extras.app).slice(0, 200))
            MockState.stack.push(Qt.resolvedUrl("qml/pages/ExtrasPage.qml"), { characterId: "hollis-aesk" })
            check(!!page().c, "bonuses page opens")
            MockState.stack.pop()
            MockState.stack.push(Qt.resolvedUrl("qml/pages/EquipmentPage.qml"), { characterId: "hollis-aesk" })
            check(!!page().c, "equipment page opens")
            page().edit("add_equipment", [{ kind: "shield" }])
            page().edit("add_equipment", [{ kind: "magic", name: "Cloak of Protection" }])
            page().edit("change_equipment", ["magic", 0, "attune"])
        })
        after(function() { return !Store.editing && Store.edits.length === 0 && Store.rawOf("hollis-aesk").extras.app.ac === 20 }, function() {
            check(page().e.magic[0].attuned === true, "attuned")
            check(Chars.statsOf(Store.character("hollis-aesk")).ac === 20, "shield and cloak count at once")
            MockState.stack.pop()
            MockState.stack.push(Qt.resolvedUrl("qml/pages/SpellsPage.qml"), { characterId: "hollis-aesk" })
            Store.edit("hollis-aesk", "add_spell", [{ name: "Shield", level: 1 }])
        })
        after(function() { return page().spells && page().spells.length === 1 }, function() {
            check(page().spells[0].name === "Shield" && page().spells[0].own, "a spell of their own")
            page().makeCards()
        })
        after(function() { return !page().making }, function() {
            check(/Hollis Æsk spell cards\.pdf$/.test(lastNotice), "spell cards: " + lastNotice)
            MockState.stack.pop()
            MockState.stack.push(Qt.resolvedUrl("qml/pages/ReferencePage.qml"))
            check(page().sections.length > 3 && page().sections[0].title === "Conditions", "rules reference: " + page().sections.length)
            page().search = "prone"
            check(page().sections[0].rows.map(function(r) { return r.name }).join() === "Prone,Unconscious", "searched: " + JSON.stringify(page().sections).slice(0, 120))
            MockState.stack.pop()
            MockState.stack.push(Qt.resolvedUrl("qml/pages/BackupsPage.qml"))
        })
        after(function() { return page().looked }, function() {
            check(page().list.length > 0, "backups listed")
            backupsBefore = page().list.length
            Store.py.call("sailsheet.back_up", [], function() { page().look() })
        })
        after(function() { return page().list.length === backupsBefore + 1 || page().list.length >= 10 }, function() {
            Store.edit("hollis-aesk", "hide_feature", ["Dwarf: Stonecunning", true])
        })
        after(function() { return (Store.rawOf("hollis-aesk").extras.hiddenFeatures || []).length === 1 }, function() {
            var shown = Store.featureSections(Store.character("hollis-aesk"), false)
            var all = Store.featureSections(Store.character("hollis-aesk"), true)
            var names = function(list) { var n = []; list.forEach(function(s) { s.features.forEach(function(f) { n.push(f.name + (f.hidden ? "*" : "")) }) }); return n.join() }
            check(names(shown).indexOf("Stonecunning") < 0 && names(all).indexOf("Dwarf: Stonecunning*") >= 0, "hidden: " + names(all))
            MockState.stack.pop()
            Store.py.call("sailsheet.share_character", ["hollis-aesk"], function(r) { shared = r })
        })
        after(function() { return !!shared }, function() {
            MockState.stack.push(Qt.resolvedUrl("qml/pages/CharacterPage.qml"), { characterId: "hollis-aesk" })
        })
        after(function() { return page().guide !== "" }, function() {
            check(page().guide === "https://rpgbot.net/2024-dnd/classes/fighter/", "guide: " + page().guide)
            MockState.stack.push(Qt.resolvedUrl("qml/pages/CharacterOptionsPage.qml"), { owner: page() })
            var options = page()
            var choose = find(options, function(it) { return it.title === "Choose a portrait" })
            check(!!choose && !!find(options, function(it) { return it.title === "Make a character card" }), "character options")
            choose.clicked(null)
            check(page() !== options && page().selectedContentProperties !== undefined, "picker opens from options")
            page().selectedContentProperties = { filePath: "/w/home/Pictures/Bjørn på fjeldet.png" }
            MockState.stack.pop()   // as the picker goes back by itself
            MockState.stack.pop()   // and the options
        })
        after(function() { return !!(Store.rawOf("hollis-aesk").build.picture || {}).portrait }, function() {
            check(/^pictures\/hollis-aesk-portrait-\d+\.png$/.test(Store.rawOf("hollis-aesk").build.picture.portrait), "portrait chosen")
            check(page().portraitSource.indexOf("hollis-aesk-portrait-") > 0, "and shown")
        })
        after(function() { return !!Store.rawOf("hollis-aesk").build.picture.token }, function() {
            var pic = Store.rawOf("hollis-aesk").build.picture
            check(/^pictures\/hollis-aesk-token-\d+\.png$/.test(pic.token) && pic.crop.size === 0.8, "token cut: " + JSON.stringify(pic))
            firstToken = pic.token
            MockState.stack.push(Qt.resolvedUrl("qml/pages/CropPage.qml"), { characterId: "hollis-aesk" })
            check(page().source.indexOf("hollis-aesk-portrait-") > 0, "crop page shows the portrait")
            turnedFrom = Store.rawOf("hollis-aesk").build.picture.portrait
            page().turn(90)
        })
        after(function() { return !page().turning }, function() {
            var pic = Store.rawOf("hollis-aesk").build.picture
            check(pic.portrait !== turnedFrom && /^pictures\/hollis-aesk-portrait-\d+\.png$/.test(pic.portrait), "turned: " + JSON.stringify(pic))
            var shown = Qt.createQmlObject('import QtQuick 2.5; Image { autoTransform: true; asynchronous: false; cache: false }', root)
            shown.source = page().source
            check(shown.implicitWidth === 4 && shown.implicitHeight === 6, "the 6×4 picture stands 4×6: " + shown.implicitWidth + "×" + shown.implicitHeight)
            shown.destroy()
            check(page().source.indexOf(pic.portrait.replace("pictures/", "")) > 0, "crop page shows the turned picture")
            firstToken = pic.token
            page().cx = 0.3
            page().size = 0.5
            page().accept()
        })
        after(function() { return Store.rawOf("hollis-aesk").build.picture.token !== firstToken }, function() {
            var pic = Store.rawOf("hollis-aesk").build.picture
            check(pic.crop.x === 0.3 && pic.crop.size === 0.5, "new crop: " + JSON.stringify(pic.crop))
            MockState.stack.push(Qt.resolvedUrl("qml/pages/PromptPage.qml"), { characterId: "hollis-aesk" })
            find(page(), function(it) { return it.label === "Your notes, like a lost arm or new armour" }).text = "A scar over one eye"
            page().saveNotes()
        })
        after(function() { return (page().prompts.portrait || "").indexOf("scar") > 0 }, function() {
            check(page().prompts.portrait.indexOf("Hollis Æsk, a Dwarf fighter") === 0, "prompt: " + page().prompts.portrait)
            check(Store.rawOf("hollis-aesk").build.picture.notes === "A scar over one eye", "notes kept")
            page().copy("full")
            check(page().copied === "full", "copied")
            MockState.stack.pop()
            MockState.stack.pop()
            Store.makeCard("hollis-aesk", function(r) { cardMade = r })
        })
        after(function() { return !!cardMade }, function() {
            check(cardMade.ok && /Hollis Æsk card\.pdf$/.test(cardMade.path), "card: " + JSON.stringify(cardMade))
            Store.py.call("sailsheet.card_has_picture", [cardMade.path], function(r) { cardRead = { picture: r } })
        })
        after(function() { return !!cardRead }, function() {
            check(cardRead.picture === true, "the portrait is on the card")
            mineBefore = Store.characters.length
            MockState.stack.push(Qt.resolvedUrl("qml/pages/OptionsPage.qml"))
            find(page(), function(it) { return it.text === "Keep the screen on" }).clicked(null)
            check(Store.settings.keepAwake === false && !MockState.awake, "the screen may go dark again")
            Store.py.call("sailsheet.settings", [], function(r) { savedSettings = r })
        })
        after(function() { return !!savedSettings }, function() {
            check(savedSettings.keepAwake === false && savedSettings.shake === true, "switch saved: " + JSON.stringify(savedSettings))
            find(page(), function(it) { return it.text === "Keep the screen on" }).clicked(null)
            check(Store.settings.keepAwake === true && MockState.awake, "and kept on again")
            find(page(), function(it) { return it.title === "Try the sample characters" }).clicked(null)
        })
        after(function() { return Store.sample && Store.characters.length === 3 }, function() {
            check(Store.characters.map(function(c) { return c.name }).join() === "Ysolde Marr,Brindle Underbough,Pell", "samples")
            check(Store.folder.indexOf("/Sample") > 0, "in their own folder")
            Store.useSample(false)
        })
        after(function() { return !Store.sample && Store.characters.length === mineBefore }, function() {
            check(Store.character("hollis-aesk") !== null, "back to their own")

            check(shared.ok && /Hollis Æsk\.omasheet$/.test(shared.path), "shared: " + JSON.stringify(shared))
            check(page().doneText.indexOf("computer") < 0, "no waiting for the computer: " + page().doneText)
            var res = Store.characters.filter(function(x) { return x.id === "hollis-aesk" })[0]
            check(Chars.statsOf(res).ac === 20, "rolls with them")
            MockState.stack.pop()
            Store.remove("hollis-aesk")
            console.log("SMOKE OK")
            Qt.quit()
        })
    }
    property bool done: false
    property int hpGain: 0
    property bool fightSaved: false
    property bool quietDone: false
    property bool logSaved: false
    property int logCount: 0
    property var shared: null
    property int backupsBefore: 0
    property string firstToken: ""
    property string turnedFrom: ""
    property int mineBefore: 0
    property var cardMade: null
    property var cardRead: null
    property var savedSettings: null
    property var typedStr: null
    property string lastNotice: ""
    Connections { target: Store; onShown: if (total === "") lastNotice = label + " | " + detail }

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
