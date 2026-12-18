import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../js/Characters.js" as Chars
import "../js/Resources.js" as Res
import "../js/LevelUp.js" as LevelUp

// The level-up, step by step, as the Omasheet app's wizard: which class
// gains the level, a new class's skill, hit points, an ability increase or a
// feat, a subclass, weapon masteries and new spells, then a last look before
// the sheet and the list are written. The plan and the lists come from
// sheet.py, which looks them up on the wiki (kept for offline use after).
Page {
    id: page
    property string characterId: ""
    property var c: Store.character(characterId)
    property var lv: null
    // What sheet.py is busy with: "plan", "features", "write", or "".
    property string busy: ""
    property string failure: ""
    property var feats: []
    property var subclasses: []
    property var spells: []
    property string spellsFor: ""
    property string filter: ""
    property bool done: false
    property string doneText: ""

    readonly property string step: LevelUp.stepName(lv)
    readonly property bool last: !!lv && lv.step === lv.steps.length - 1
    readonly property bool canGoOn: busy === "" && LevelUp.canGoOn(lv, c)

    Component.onCompleted: if (c) { lv = LevelUp.start(c); if (lv) requestPlan() }

    function helper(args, then) {
        Store.py.call("sailsheet.sheet", args, function(reply) { then(reply || { ok: false, error: "helper" }) })
    }

    function requestPlan() {
        busy = "plan"
        failure = ""
        var asked = lv.className
        helper(["plan", c.pdf || "-", "--class", lv.className, "--rules", lv.rules,
                "--from", String(lv.classFrom), "--to", String(lv.classTo)], function(r) {
            if (!lv || lv.className !== asked) return
            busy = ""
            if (!r.ok) { failure = qsTr("Couldn't work out the level-up (%1).").arg(r.error || "?"); return }
            lv = LevelUp.withPlan(lv, c, r.plan)
            loadLists()
        })
    }

    function loadLists() {
        if (lv.steps.indexOf("asi") >= 0 && feats.length === 0)
            helper(["feats", "-", "--rules", lv.rules], function(r) { if (r.ok) feats = r.feats || [] })
        if (lv.steps.indexOf("subclass") >= 0) {
            subclasses = []
            helper(["subclasses", lv.className, "--rules", lv.rules], function(r) { if (r.ok) subclasses = r.subclasses || [] })
        }
        var list = LevelUp.spellList(lv, c)
        if (list !== "" && spellsFor !== list + lv.rules) {
            spellsFor = list + lv.rules
            spells = []
            helper(["spells", list, "--rules", lv.rules], function(r) { if (r.ok) spells = r.spells || [] })
        }
    }

    function setRules(rules) {
        Store.change(c.id, { rules: rules })
        var name = lv.className
        lv = LevelUp.start(c)
        if (lv) {
            if (LevelUp.slug(name) !== LevelUp.slug(lv.className)) lv = LevelUp.levelClass(lv, c, name)
            feats = []
            spellsFor = ""
            requestPlan()
        }
    }

    function chooseClass(name) {
        if (busy !== "" || LevelUp.slug(name) === LevelUp.slug(lv.className)) return
        lv = LevelUp.levelClass(lv, c, name)
        requestPlan()
    }

    function chooseSubclass(s) {
        busy = "features"
        failure = ""
        helper(["features", s.url || s.name, "--class", lv.className, "--rules", lv.rules], function(r) {
            busy = ""
            if (!r.ok) { failure = qsTr("Couldn't look up %1 (%2).").arg(s.name).arg(r.error || "?"); return }
            var sub = r.subclass || {}
            var at = Number(lv.plan.subclassLevel) || 0
            sub["new"] = lv.classFrom < at && lv.classTo >= at
            lv = LevelUp.withSteps(LevelUp.setChoice(lv, "subclass", sub), c)
            loadLists()
        })
    }

    function rollHp() {
        var dice = LevelUp.hpDice(lv)
        var bonus = (lv.plan.conMod || 0) + (lv.plan.hpExtraPerLevel || 0)
        var entry = Store.roll(qsTr("Hit points"), dice)
        if (entry) lv = LevelUp.chooseHp(lv, "roll", entry.total - bonus)
    }

    function next() {
        if (!canGoOn) return
        filter = ""
        if (!last) {
            var out = LevelUp.copy(lv)
            out.step++
            lv = out
            flick.contentY = 0
        } else {
            write()
        }
    }

    function back() {
        if (busy === "write") return
        if (lv.step === 0) { pageStack.pop(); return }
        var out = LevelUp.copy(lv)
        out.step--
        lv = out
        filter = ""
    }

    function write() {
        busy = "write"
        failure = ""
        var who = c, plan = lv
        Store.py.call("sailsheet.back_up", [], function() {
            if (!who.pdf) { finished(who, plan, false, []); return }
            helper(["levelup", who.pdf].concat(LevelUp.levelupArgs(plan, who)), function(r) {
                if (!r.ok) {
                    busy = ""
                    failure = r.error === "changed" ? qsTr("The sheet changed while it was being written; nothing was changed. Try again.")
                                                    : qsTr("Couldn't write the sheet (%1); nothing was changed.").arg(r.error || "?")
                    return
                }
                finished(who, plan, true, r.notes || [])
            })
        })
    }

    function finished(who, plan, sheet, notes) {
        Store.editRaw(who.id, function(o) { LevelUp.finish(o, plan, sheet) })
        // The spells and features the sheet now has are read again.
        Store.spellbooks = ({})
        Store.traits = ({})
        var lines = [qsTr("%1 is level %2.").arg(who.name).arg(plan.to)]
        if (!sheet) lines.push(qsTr("Without a sheet, the numbers that follow from the level (attacks, saves, skills) are worked out by Omasheet on the computer at the next sync."))
        for (var i = 0; i < notes.length; i++) {
            var t = noteText(String(notes[i]))
            if (t !== "" && lines.indexOf(t) < 0) lines.push(t)
        }
        doneText = lines.join(" ")
        if (!sheet) { busy = ""; done = true; return }
        // The numbers the table rolls with, read back from the sheet just
        // written: an ability increase or a feat can change any of them.
        Store.py.call("sailsheet.sheet_stats", [who.pdf], function(r) {
            busy = ""
            done = true
            if (!r || !r.ok || !r.stats) return
            Store.editRaw(who.id, function(o) {
                o.stats = r.stats
                var max = Number(r.stats.maxHp) || 0
                if (max > 0 && o.hp && o.hp.max > 0) {
                    o.hp = { max: max, current: Math.max(0, Math.min(max, o.hp.current + max - o.hp.max)), temp: o.hp.temp || 0 }
                }
            })
        })
    }

    // What sheet.py says it couldn't do, as the Omasheet app says it.
    function noteText(n) {
        if (n === "ac") return qsTr("Dexterity changed: check your Armor Class, which depends on your armor.")
        if (n === "slots") return qsTr("This sheet has no spell slot boxes; write the new slots in yourself.")
        if (n === "features") return qsTr("This sheet has no features box; the new features weren't written.")
        if (n === "hp") return qsTr("The sheet's maximum hit points weren't a number, so they were left alone.")
        if (n === "spells" || n === "spells-full") return qsTr("There was no room for the new spells on the sheet.")
        if (n.indexOf("spell-full:") === 0) return qsTr("No free line for %1 on the sheet.").arg(n.slice(11))
        if (n.indexOf("weapon:") === 0) return qsTr("%1 could use Strength or Dexterity: check its attack and damage.").arg(n.slice(7))
        if (n.indexOf("skill-") === 0) return qsTr("The sheet has no box for %1; mark it yourself.").arg(skillName(n.slice(6)))
        if (n.indexOf("ability-") === 0) return qsTr("The sheet has no %1 score to raise.").arg(abilityName(n.slice(8)) || n.slice(8))
        if (n === "attacks-full") return qsTr("Not every attack fit on the sheet.")
        if (n === "items-full") return qsTr("Not every item fit on the sheet's equipment list.")
        return n
    }

    function matches(text) {
        return filter === "" || String(text).toLowerCase().indexOf(filter.toLowerCase()) >= 0
    }

    function stepTitle(s) {
        return s === "class" ? qsTr("Class") : s === "skill" ? qsTr("A skill from the new class")
             : s === "hp" ? qsTr("Hit points") : s === "asi" ? qsTr("Ability increase or feat")
             : s === "subclass" ? qsTr("Subclass") : s === "mastery" ? qsTr("Weapon mastery")
             : s === "spells" ? qsTr("New spells") : qsTr("Ready")
    }

    function abilityName(a) {
        return ({ str: qsTr("Strength"), dex: qsTr("Dexterity"), con: qsTr("Constitution"),
                  int: qsTr("Intelligence"), wis: qsTr("Wisdom"), cha: qsTr("Charisma") })[a]
    }

    function skillName(key) {
        return key.replace(/([A-Z])/g, " $1").replace(/^./, function(ch) { return ch.toUpperCase() })
    }

    function featureLines() {
        var out = []
        var levels = lv && lv.plan && lv.plan.levels || []
        for (var i = 0; i < levels.length; i++) {
            var parts = (levels[i].features || []).slice()
            var changes = levels[i].changes || []
            for (var j = 0; j < changes.length; j++) parts.push(changes[j].name + " " + changes[j].from + " → " + changes[j].to)
            if (parts.length) out.push(qsTr("%1 level %2: %3").arg(lv.className).arg(levels[i].level).arg(parts.join(" · ")))
        }
        var slots = (lv && lv.plan && lv.plan.slots || []).filter(function(n) { return n > 0 })
        if (slots.length) out.push(qsTr("Spell slots: %1").arg(slots.join(" / ")))
        if (lv && lv.plan && lv.plan.profTo > lv.plan.profFrom) out.push(qsTr("Proficiency bonus +%1 → +%2").arg(lv.plan.profFrom).arg(lv.plan.profTo))
        var sub = lv && lv.choices.subclass
        var subFeatures = sub && sub.features || []
        for (var k = 0; k < subFeatures.length; k++)
            if (subFeatures[k].level > lv.classFrom && subFeatures[k].level <= lv.classTo)
                out.push(qsTr("%1 level %2: %3").arg(sub.name).arg(subFeatures[k].level).arg(subFeatures[k].name))
        return out
    }

    function choiceLines() {
        var out = []
        if (!lv) return out
        var ch = lv.choices
        if (lv.classFrom === 0) out.push(qsTr("A new class: %1").arg(lv.className))
        if (ch.skill) out.push(qsTr("Skill: %1").arg(skillName(ch.skill)))
        if (ch.hp) out.push(ch.hp.how === "roll" ? qsTr("Hit points +%1 (rolled %2)").arg(ch.hp.gain).arg(ch.hp.face)
                                                 : qsTr("Hit points +%1 (average)").arg(ch.hp.gain))
        var asi = ch.asi || {}
        for (var a in asi) out.push(qsTr("%1 +%2").arg(abilityName(a)).arg(asi[a]))
        if (ch.asiMode === "feat" && ch.feat) out.push(qsTr("Feat: %1").arg(ch.feat.name))
        if (ch.subclass) out.push(qsTr("Subclass: %1").arg(ch.subclass.name))
        if (ch.masteries && ch.masteries.length) out.push(qsTr("Masters: %1").arg(ch.masteries.join(", ")))
        if (ch.spells && ch.spells.length) out.push(qsTr("Spells: %1").arg(ch.spells.map(function(s) { return s.name }).join(", ")))
        return out
    }

    SilicaFlickable {
        id: flick
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingSmall

            PageHeader {
                title: page.c && page.lv ? qsTr("Level %1 → %2").arg(page.lv.from).arg(page.lv.to) : qsTr("Level up")
                description: page.c ? page.c.name + (page.lv && !page.done ? " · " + page.stepTitle(page.step) : "") : ""
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: !page.lv && !page.done
                wrapMode: Text.Wrap
                color: Theme.secondaryHighlightColor
                text: qsTr("No level to gain: the character's XP doesn't reach the next level yet.")
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: page.failure !== ""
                wrapMode: Text.Wrap
                color: Theme.errorColor
                text: page.failure
            }

            // ---- Done
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: page.done
                wrapMode: Text.Wrap
                color: Theme.highlightColor
                text: page.doneText
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: page.done
                text: qsTr("Done")
                onClicked: pageStack.pop()
            }

            Item {
                width: parent.width
                height: Theme.itemSizeLarge
                visible: page.busy === "plan" || page.busy === "features"
                BusyIndicator { anchors.centerIn: parent; running: parent.visible; size: BusyIndicatorSize.Medium }
            }

            // ---- Class
            Column {
                width: parent.width
                visible: !page.done && page.step === "class"
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryHighlightColor
                    text: qsTr("The level goes to the class you pick: one you have, or a new one.")
                }
                TextSwitch {
                    automaticCheck: false
                    enabled: page.busy === ""
                    checked: page.lv && page.lv.rules === "2024"
                    text: qsTr("2024 rules")
                    description: qsTr("The class tables, feats and spells to follow. Off: the 2014 rules.")
                    onClicked: page.setRules(checked ? "2014" : "2024")
                }
                Repeater {
                    model: page.step === "class" && page.c ? LevelUp.classOptions(page.c) : []
                    BackgroundItem {
                        id: classRow
                        width: column.width
                        height: Theme.itemSizeSmall
                        highlighted: down || (page.lv && LevelUp.slug(page.lv.className) === modelData.key)
                        onClicked: page.chooseClass(modelData.name)
                        Label {
                            x: Theme.horizontalPageMargin
                            width: column.width - 2 * x
                            anchors.verticalCenter: parent.verticalCenter
                            truncationMode: TruncationMode.Fade
                            color: classRow.highlighted ? Theme.highlightColor : Theme.primaryColor
                            text: modelData.own ? qsTr("%1, level %2 → %3").arg(modelData.name).arg(modelData.level).arg(modelData.level + 1)
                                : modelData.missing.length ? qsTr("%1 (new; needs 13 %2)").arg(modelData.name).arg(modelData.missing.join(", ").toUpperCase())
                                : qsTr("%1 (new)").arg(modelData.name)
                        }
                    }
                }
            }

            // ---- A new class's skill
            Column {
                width: parent.width
                visible: !page.done && page.step === "skill"
                Repeater {
                    model: page.step === "skill" ? LevelUp.skillOptions(page.lv, page.c) : []
                    BackgroundItem {
                        id: skillChoice
                        width: column.width
                        enabled: !modelData.has
                        highlighted: down || modelData.chosen
                        onClicked: page.lv = LevelUp.setChoice(page.lv, "skill", modelData.key)
                        Label {
                            x: Theme.horizontalPageMargin
                            anchors.verticalCenter: parent.verticalCenter
                            color: skillChoice.highlighted ? Theme.highlightColor : modelData.has ? Theme.secondaryColor : Theme.primaryColor
                            text: modelData.has ? qsTr("%1 (already proficient)").arg(page.skillName(modelData.key)) : page.skillName(modelData.key)
                        }
                    }
                }
            }

            // ---- Hit points
            Column {
                width: parent.width
                spacing: Theme.paddingMedium
                visible: !page.done && page.step === "hp"
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    wrapMode: Text.Wrap
                    color: Theme.secondaryHighlightColor
                    font.pixelSize: Theme.fontSizeSmall
                    text: page.lv && page.lv.plan ? (page.lv.plan.conKnown
                          ? qsTr("Take the average, or roll %1. A roll stands once it's made.").arg(LevelUp.hpDice(page.lv))
                          : qsTr("The sheet has no Constitution modifier, so it isn't added: roll %1, or take the average.").arg(LevelUp.hpDice(page.lv))) : ""
                }
                Button {
                    anchors.horizontalCenter: parent.horizontalCenter
                    enabled: !(page.lv && page.lv.choices.hp && page.lv.choices.hp.how === "roll")
                    text: page.lv && page.lv.plan ? (page.lv.choices.hp && page.lv.choices.hp.how === "average" ? "✓ " : "")
                                                    + qsTr("Average: +%1").arg(page.lv.plan.hpAverage) : ""
                    onClicked: page.lv = LevelUp.chooseHp(page.lv, "average")
                }
                Button {
                    anchors.horizontalCenter: parent.horizontalCenter
                    enabled: !(page.lv && page.lv.choices.hp && page.lv.choices.hp.how === "roll")
                    text: page.lv && page.lv.choices.hp && page.lv.choices.hp.how === "roll"
                          ? qsTr("Rolled %1: +%2").arg(page.lv.choices.hp.face).arg(page.lv.choices.hp.gain)
                          : page.lv && page.lv.plan ? qsTr("Roll %1").arg(LevelUp.hpDice(page.lv)) : ""
                    onClicked: page.rollHp()
                }
            }

            // ---- Ability increase or feat
            Column {
                width: parent.width
                visible: !page.done && page.step === "asi"
                TextSwitch {
                    automaticCheck: false
                    checked: page.lv && page.lv.choices.asiMode === "feat"
                    text: qsTr("Take a feat instead")
                    description: checked ? qsTr("A feat, with one point to spend if it raises a score (a half feat).")
                                         : qsTr("Two points: +2 to one score or +1 to two. 20 at most.")
                    onClicked: page.lv = LevelUp.setAsiMode(page.lv, checked ? "scores" : "feat")
                }
                Label {
                    x: Theme.horizontalPageMargin
                    color: Theme.highlightColor
                    text: page.lv && page.step === "asi" ? qsTr("Points left: %1").arg(LevelUp.pointsLeft(page.lv)) : ""
                }
                Repeater {
                    model: page.step === "asi" ? LevelUp.ABILITIES : []
                    Item {
                        id: abilityRow
                        property int score: page.lv && page.lv.plan && page.lv.plan.abilities[modelData] !== undefined ? page.lv.plan.abilities[modelData] : -1
                        property int added: page.lv && page.lv.choices.asi && page.lv.choices.asi[modelData] || 0
                        width: column.width
                        height: Theme.itemSizeSmall
                        Label {
                            x: Theme.horizontalPageMargin
                            anchors.verticalCenter: parent.verticalCenter
                            color: abilityRow.added > 0 ? Theme.highlightColor : Theme.primaryColor
                            text: page.abilityName(modelData) + "  " + (abilityRow.score >= 0 ? (abilityRow.added > 0 ? abilityRow.score + " → " + (abilityRow.score + abilityRow.added) : String(abilityRow.score))
                                                                                             : (abilityRow.added > 0 ? "+" + abilityRow.added : ""))
                        }
                        IconButton {
                            anchors.right: plusButton.left
                            anchors.verticalCenter: parent.verticalCenter
                            icon.source: "image://theme/icon-m-remove"
                            enabled: abilityRow.added > 0
                            onClicked: page.lv = LevelUp.changeAbility(page.lv, modelData, -1)
                        }
                        IconButton {
                            id: plusButton
                            anchors.right: parent.right
                            anchors.rightMargin: Theme.horizontalPageMargin
                            anchors.verticalCenter: parent.verticalCenter
                            icon.source: "image://theme/icon-m-add"
                            enabled: page.lv && LevelUp.pointsLeft(page.lv) > 0 && (abilityRow.score < 0 || abilityRow.score + abilityRow.added < 20)
                            onClicked: page.lv = LevelUp.changeAbility(page.lv, modelData, 1)
                        }
                    }
                }
                SectionHeader {
                    visible: page.lv && page.lv.choices.asiMode === "feat"
                    text: page.lv && page.lv.choices.feat ? qsTr("Feat: %1").arg(page.lv.choices.feat.name) : qsTr("Feats")
                }
                TextField {
                    width: parent.width
                    visible: page.lv && page.lv.choices.asiMode === "feat"
                    placeholderText: qsTr("Search feats")
                    label: qsTr("Search feats")
                    text: page.filter
                    onTextChanged: page.filter = text
                }
                Label {
                    x: Theme.horizontalPageMargin
                    visible: page.lv && page.lv.choices.asiMode === "feat" && page.feats.length === 0
                    color: Theme.secondaryColor
                    text: qsTr("Looking up feats…")
                }
                Repeater {
                    model: page.step === "asi" && page.lv && page.lv.choices.asiMode === "feat"
                           ? page.feats.filter(function(f) { return page.matches(f.name) }).slice(0, 80) : []
                    BackgroundItem {
                        id: featRow
                        width: column.width
                        highlighted: down || (page.lv.choices.feat && page.lv.choices.feat.name === modelData.name)
                        onClicked: page.lv = LevelUp.setChoice(page.lv, "feat",
                            page.lv.choices.feat && page.lv.choices.feat.name === modelData.name ? undefined
                            : { name: modelData.name, url: modelData.url || "", category: modelData.category || "" })
                        Label {
                            x: Theme.horizontalPageMargin
                            width: column.width - 2 * x
                            anchors.verticalCenter: parent.verticalCenter
                            truncationMode: TruncationMode.Fade
                            color: featRow.highlighted ? Theme.highlightColor : Theme.primaryColor
                            text: modelData.name + (modelData.category ? "  ·  " + modelData.category : "")
                        }
                    }
                }
            }

            // ---- Subclass
            Column {
                width: parent.width
                visible: !page.done && page.step === "subclass"
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryHighlightColor
                    text: page.lv && page.lv.plan && page.lv.classFrom >= page.lv.plan.subclassLevel
                          ? qsTr("The subclass picked earlier isn't recorded yet: pick it once, so its features arrive with their levels.")
                          : qsTr("Pick a subclass.")
                }
                Label {
                    x: Theme.horizontalPageMargin
                    visible: page.subclasses.length === 0
                    color: Theme.secondaryColor
                    text: qsTr("Looking up subclasses…")
                }
                Repeater {
                    model: page.step === "subclass" ? page.subclasses : []
                    BackgroundItem {
                        id: subRow
                        width: column.width
                        enabled: page.busy === ""
                        highlighted: down || (page.lv.choices.subclass && page.lv.choices.subclass.name === modelData.name)
                        onClicked: page.chooseSubclass(modelData)
                        Label {
                            x: Theme.horizontalPageMargin
                            width: column.width - 2 * x
                            anchors.verticalCenter: parent.verticalCenter
                            truncationMode: TruncationMode.Fade
                            color: subRow.highlighted ? Theme.highlightColor : Theme.primaryColor
                            text: modelData.name + (modelData.ua ? "  ·  " + qsTr("playtest") : "")
                        }
                    }
                }
            }

            // ---- Weapon mastery
            Column {
                width: parent.width
                visible: !page.done && page.step === "mastery"
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryHighlightColor
                    text: page.step === "mastery" ? qsTr("Master %n more weapon(s). Optional: a sheet may already name them.", "", LevelUp.masteryCount(page.lv, page.c)) : ""
                }
                Repeater {
                    model: page.step === "mastery" ? LevelUp.masteryOptions(page.lv, page.c) : []
                    BackgroundItem {
                        id: masteryRow
                        width: column.width
                        enabled: !modelData.has
                        highlighted: down || modelData.chosen
                        onClicked: page.lv = LevelUp.toggleMastery(page.lv, page.c, modelData.weapon)
                        Label {
                            x: Theme.horizontalPageMargin
                            width: column.width - 2 * x
                            anchors.verticalCenter: parent.verticalCenter
                            truncationMode: TruncationMode.Fade
                            color: masteryRow.highlighted ? Theme.highlightColor : modelData.has ? Theme.secondaryColor : Theme.primaryColor
                            text: modelData.weapon + " (" + modelData.mastery + ")" + (modelData.has ? "  ·  " + qsTr("mastered") : "")
                        }
                    }
                }
            }

            // ---- Spells
            Column {
                width: parent.width
                visible: !page.done && page.step === "spells"
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryHighlightColor
                    text: page.step === "spells" ? qsTr("Spells this level learns or adds to the spellbook, up to level %1. Optional.").arg(LevelUp.spellMax(page.lv, page.c)) : ""
                }
                TextField {
                    width: parent.width
                    placeholderText: qsTr("Search spells")
                    label: qsTr("Search spells")
                    text: page.filter
                    onTextChanged: page.filter = text
                }
                Label {
                    x: Theme.horizontalPageMargin
                    visible: page.spells.length === 0
                    color: Theme.secondaryColor
                    text: qsTr("Looking up spells…")
                }
                Repeater {
                    model: page.step === "spells"
                           ? page.spells.filter(function(s) { return s.level <= LevelUp.spellMax(page.lv, page.c) && page.matches(s.name) }).slice(0, 80) : []
                    BackgroundItem {
                        id: spellRow
                        width: column.width
                        highlighted: down || (page.lv.choices.spells || []).some(function(s) { return s.name === modelData.name })
                        onClicked: page.lv = LevelUp.toggleSpell(page.lv, page.c, modelData)
                        Label {
                            x: Theme.horizontalPageMargin
                            width: column.width - 2 * x
                            anchors.verticalCenter: parent.verticalCenter
                            truncationMode: TruncationMode.Fade
                            color: spellRow.highlighted ? Theme.highlightColor : Theme.primaryColor
                            text: modelData.name + "  ·  " + (modelData.level === 0 ? qsTr("cantrip") : qsTr("level %1").arg(modelData.level))
                        }
                    }
                }
            }

            // ---- Review
            Column {
                width: parent.width
                spacing: Theme.paddingSmall
                visible: !page.done && page.step === "review"
                SectionHeader { text: qsTr("This level brings") }
                Repeater {
                    model: page.step === "review" ? page.featureLines() : []
                    Label {
                        x: Theme.horizontalPageMargin
                        width: column.width - 2 * x
                        wrapMode: Text.Wrap
                        text: modelData
                    }
                }
                Label {
                    x: Theme.horizontalPageMargin
                    width: column.width - 2 * x
                    visible: page.lv && page.lv.plan && page.lv.plan.wiki !== "" && page.lv.plan.wiki !== undefined
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryColor
                    text: qsTr("The class's features couldn't be looked up (no connection?): hit points, the proficiency bonus and your choices still go on.")
                }
                SectionHeader { text: qsTr("Your choices") }
                Repeater {
                    model: page.step === "review" ? page.choiceLines() : []
                    Label {
                        x: Theme.horizontalPageMargin
                        width: column.width - 2 * x
                        wrapMode: Text.Wrap
                        text: modelData
                    }
                }
                Label {
                    x: Theme.horizontalPageMargin
                    width: column.width - 2 * x
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryHighlightColor
                    text: page.c && page.c.pdf ? qsTr("The sheet and the list are both written; a backup of the list is made first.")
                                               : qsTr("The list is written; a backup is made first.")
                }
            }

            // ---- Back and next
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingLarge
                visible: !!page.lv && !page.done
                Button {
                    text: page.lv && page.lv.step === 0 ? qsTr("Cancel") : qsTr("Back")
                    enabled: page.busy !== "write"
                    onClicked: page.back()
                }
                Button {
                    text: page.busy === "write" ? qsTr("Writing…") : page.last ? qsTr("Level up") : qsTr("Next")
                    enabled: page.canGoOn
                    onClicked: page.next()
                }
            }
        }

        VerticalScrollDecorator {}
    }
}
