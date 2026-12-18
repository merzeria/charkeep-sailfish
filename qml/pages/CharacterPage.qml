import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Characters.js" as Chars
import "../js/Resources.js" as Res
import "../js/LevelUp.js" as LevelUp
import "../js/Encounter.js" as Fight
import "../js/Dice.js" as Dice
import "../components"

// One character at the table: hit points, rolls for every number on the
// sheet, attacks, resources and rests. Everything is kept the way the
// Omasheet app and bar plugin keep it, so the file means the same there.
Page {
    id: page
    property string characterId: ""
    property var c: Store.character(characterId)
    property var stats: Chars.statsOf(c)
    property var resources: c ? Res.list(c) : []
    property var hitDice: c ? Res.hitDice(c) : null
    property var saves: c ? Res.deathSaves(c) : null
    // The weapon whose last attack was a natural 20: its damage is a crit.
    property string critWeapon: ""

    property bool reading: false
    // A guide to playing the class, as the app's Guide button opens.
    property string guide: ""
    function lookGuide() { if (c) Store.py.call("rules.guide_url", [c.className, c.rules], function(u) { if (page) page.guide = u || "" }) }
    onCChanged: lookGuide()
    property var slots: Store.slotsOf(c)
    // Whether to offer spells: a spellcaster's numbers, slots, or spells
    // on the sheet or from Omasheet.
    property bool casts: !!c && ((!!stats && !!stats.spellDc) || slots.slots.length > 0 || !!slots.pact
                                 || Chars.spellsOf(c, Store.bookOf(c), {}).length > 0)

    Component.onCompleted: {
        lookGuide()
        Store.coverId = characterId
        Store.loadSpellbook(c)
    }

    // The numbers off the sheet again, after it changed on the computer.

    // "300" or "+300" adds, "-100" takes away, "=2700" sets.

    property var pictures: c ? Chars.picturesOf(c, Store.folder) : ({ token: "", full: "", portrait: "" })
    property string portraitSource: pictures.portrait || pictures.full

    // A picture from the gallery or the camera as the portrait or the full
    // picture, as the app's Choose picture does. The app cuts a round token
    // from a portrait; until it next does, the portrait stands in for it.
    function choosePicture(kind) {
        var picker = pageStack.push(Qt.resolvedUrl("PicturePickerPage.qml"), { title: kind === "portrait" ? qsTr("Portrait") : qsTr("Full picture") })
        if (!picker) { Store.notify(qsTr("No picture picker on this phone"), ""); return }
        picker.selectedContentPropertiesChanged.connect(function() {
            var path = picker.selectedContentProperties && picker.selectedContentProperties.filePath
            if (path) setPicture(kind, path)
        })
    }
    function setPicture(kind, path) {
        var id = characterId
        Store.py.call("sailsheet.place_picture", [id, kind, path], function(r) {
            if (!r || !r.ok) { Store.notify(qsTr("That isn't a picture SailSheet can use"), qsTr("A JPEG, PNG or WebP picture")); return }
            var raw = Store.rawOf(id)
            var build = JSON.parse(JSON.stringify(raw && raw.build || {}))
            var picture = build.picture && typeof build.picture === "object" ? build.picture : {}
            var old = [picture[kind]]
            picture[kind] = r.stored
            if (kind === "portrait" || !picture.portrait) {
                old.push(picture.token)
                delete picture.token
                delete picture.crop
            }
            build.picture = picture
            Store.change(id, { build: build })
            for (var i = 0; i < old.length; i++) if (old[i]) Store.py.call("sailsheet.drop_picture", [id, old[i]])
            // The app cuts a new token from a new portrait, or from a full
            // picture while there's no portrait: so does the phone.
            if (kind === "portrait" || !picture.portrait) Store.cutToken(id, Store.defaultCrop(kind === "full"))
        })
    }
    RemorsePopup { id: pictureRemorse }

    function removePictures() {
        var raw = Store.rawOf(characterId)
        var build = JSON.parse(JSON.stringify(raw && raw.build || {}))
        var picture = build.picture && typeof build.picture === "object" ? build.picture : {}
        var old = [picture.portrait, picture.full, picture.token]
        delete picture.portrait
        delete picture.full
        delete picture.token
        delete picture.crop
        build.picture = picture
        Store.change(characterId, { build: build })
        for (var i = 0; i < old.length; i++) if (old[i]) Store.py.call("sailsheet.drop_picture", [characterId, old[i]])
    }


    function showPictures() {
        var list = []
        if (pictures.portrait) list.push({ title: qsTr("Portrait"), source: pictures.portrait })
        if (pictures.full) list.push({ title: qsTr("Full picture"), source: pictures.full })
        if (list.length) pageStack.push(Qt.resolvedUrl("PicturePage.qml"), { name: c.name, pictures: list })
    }
    function addXp() {
        var parsed = Chars.applyXpInput(xpField.text, c.xp)
        if (!parsed.ok) return
        var before = Chars.levelOf(c)
        Store.change(c.id, { xp: parsed.xp })
        xpField.text = ""
        xpField.focus = false
        var after = Chars.levelForXp(parsed.xp)
        Store.notify(qsTr("%1 XP").arg(parsed.xp), after > before ? qsTr("Level %1 reached: level up when you're ready.").arg(after) : "")
    }
    function readSheet() {
        reading = true
        var id = c.id
        Store.py.call("sailsheet.sheet_stats", [c.pdf], function(result) {
            reading = false
            if (result && result.ok && Store.takeStats(id, result.stats)) {
                Store.spellbooks = Store.withKey(Store.spellbooks, id, undefined)
                Store.traits = Store.withKey(Store.traits, id, undefined)
                Store.loadSpellbook(Store.character(id))
                Store.notify(qsTr("Read the sheet again"), "")
            }
            else Store.notify(qsTr("Couldn't read the sheet"), "")
        })
    }

    function changeHp(input) {
        var result = Chars.applyHpInput(input, c.hp)
        if (!result.ok) return false
        var damage = result.kind === "-"
        var spell = Fight.concentrationOfCharacter(c)
        var lost = (c.hp.current + c.hp.temp) - (result.hp.current + result.hp.temp)
        var extras = Res.afterHp(c, result.hp, null, damage)
        if (damage && Store.concentrationAfterDamage(c.name, spell, lost, result.hp.current <= 0 && result.hp.max > 0))
            extras = Fight.withConcentration({ extras: extras || c.extras }, "")
        setHp(result.hp, extras)
        return true
    }

    function setConcentration(spell) {
        Store.change(c.id, { extras: Fight.withConcentration(c, spell) })
    }

    function setHp(hp, extras) {
        var changes = { hp: hp }
        extras = hp.current > 0 ? Res.afterHp(c, hp, extras, false) : extras
        if (extras) changes.extras = extras
        Store.change(c.id, changes)
    }

    function setExtras(extras) {
        if (extras) Store.change(c.id, { extras: extras })
    }

    function rest(isLong) {
        var r = Res.rest(c, isLong)
        var before = c.hp ? c.hp.current : 0
        Store.hush(c.id)
        Store.logEntry({ kind: "rest", "long": isLong, id: c.id, name: c.name,
                         healed: isLong && c.hp && c.hp.max > 0 ? Math.max(0, c.hp.max - before) : 0 })
        if (isLong) {
            if (r.slots) r.back.push(qsTr("spell slots"))
            if (r.exhaustion) r.back.push(qsTr("a level of exhaustion"))
            setHp(Chars.longRest(c.hp), r.extras)
        } else {
            if (r.slots) r.back.push(qsTr("pact slots"))
            setExtras(r.extras)
        }
        Store.notify(isLong ? qsTr("Long rest") : qsTr("Short rest"),
                   r.back.length > 0 ? qsTr("Back: %1").arg(r.back.join(", ")) : "")
    }

    function spendHitDie() {
        var spend = Res.spendHitDie(c)
        if (!spend) return
        var result = Store.roll(qsTr("Hit die"), spend.notation)
        if (!result) return
        var hp = Chars.applyHpInput("+" + Math.max(0, result.total), c.hp).hp
        setHp(hp, spend.extras)
    }

    function deathSave() {
        var result = Store.roll(qsTr("Death save"), "1d20")
        if (!result) return
        var r = Res.deathSave(c, result.total)
        if (!r) return
        if (r.hp) setHp(r.hp, r.extras)
        else setExtras(r.extras)
    }

    // Weapon mastery: the weapon last attacked with while its mastery is
    // offered, and Vex's advantage waiting for the next attack.
    property var masteryWeapon: null
    property bool vexed: false

    function ammoName(kind) {
        return { bullets: qsTr("bullets"), arrows: qsTr("arrows"), bolts: qsTr("bolts"), slingBullets: qsTr("sling bullets"),
                 needles: qsTr("needles"), cells: qsTr("energy cells") }[kind] || kind
    }

    function gunText(why, w) {
        if (why === "misfired") return qsTr("%1 has misfired: repair it first (hold it for the menu)").arg(w.name)
        if (why === "out") return qsTr("No %1 left for the %2").arg(ammoName(w.ammo)).arg(w.name)
        return qsTr("%1 is empty: reload it (hold it for the menu)").arg(w.name)
    }

    // An attack: a gun that's empty, out of ammunition or misfired doesn't
    // fire; Vex's advantage is used up; a Misfire score or lower jams it.
    function attack(w) {
        var why = Res.canFire(c, w, 1)
        if (why !== "") {
            Store.notify(gunText(why, w), "")
            return
        }
        var mode = Chars.attackMode(Store.rollMode, vexed)
        Store.rollMode = "normal"
        var label = vexed ? qsTr("%1 attack, with Vex").arg(w.name) : qsTr("%1 attack").arg(w.name)
        if (mode === "adv") label += " " + qsTr("(advantage)")
        else if (mode === "dis") label += " " + qsTr("(disadvantage)")
        var result = Store.roll(label, Dice.checkNotation(w.atk || 0, mode))
        if (!result) return
        vexed = false
        var extras = Res.fire(c, w, 1)
        if (Res.misfires(w, result.natural)) {
            extras = Res.setMisfired(withExtras(extras), w, true)
            critWeapon = ""
            masteryWeapon = null
            Store.notify(qsTr("%1 misfired!").arg(w.name), qsTr("Repairing it takes an action and a DC %1 tinker's tools check.").arg(8 + w.misfire))
        } else {
            critWeapon = result.natural === 20 ? w.name : ""
            masteryWeapon = w.mastery ? w : null
        }
        if (extras) setExtras(extras)
    }

    // The character as it would be with these extras, for chained changes.
    function withExtras(extras) {
        var next = {}
        for (var k in c) next[k] = c[k]
        if (extras) next.extras = extras
        return next
    }

    // Burst fire: ten shots into a 10-foot cube, the damage for each
    // creature there that fails its save.
    function burstFire(w) {
        var why = Res.canFire(c, w, 10)
        if (why !== "") {
            Store.notify(why === "empty" ? qsTr("%1 needs 10 shots loaded for burst fire").arg(w.name) : gunText(why, w), "")
            return
        }
        var notation = Dice.damageNotation(w.damage)
        if (notation === "" || !Store.roll(qsTr("%1 burst fire (DC 15 Dexterity save)").arg(w.name), notation)) return
        critWeapon = ""
        masteryWeapon = null
        setExtras(Res.fire(c, w, 10))
    }

    function reloadWeapon(w) {
        var extras = Res.reload(c, w)
        if (extras) {
            setExtras(extras)
            Store.notify(qsTr("Reloaded the %1").arg(w.name), "")
        } else if (Res.shotsLeft(c, w) >= w.shots) {
            Store.notify(qsTr("The %1 is already loaded").arg(w.name), "")
        } else {
            Store.notify(qsTr("No %1 left to reload the %2").arg(ammoName(w.ammo)).arg(w.name), "")
        }
    }

    function repairWeapon(w) {
        setExtras(Res.setMisfired(c, w, false))
        Store.notify(qsTr("Repaired the %1").arg(w.name), "")
    }

    // Graze: a miss still deals the attack's ability modifier.
    function graze(w) {
        Store.roll(qsTr("%1 graze").arg(w.name), String(Math.max(0, w.mod || 0)))
        masteryWeapon = null
    }

    function damage(w) {
        var notation = Dice.damageNotation(w.damage)
        if (notation === "") return
        var crit = critWeapon === w.name
        critWeapon = ""
        Store.roll(crit ? qsTr("%1 critical damage").arg(w.name) : qsTr("%1 damage").arg(w.name),
                 crit ? Dice.critNotation(notation) : notation)
    }

    // A sheet for a character without one (the official 5e sheet, filled
    // in), which becomes theirs; or what changed here written onto theirs.
    function makeSheet() {
        reading = true
        Store.py.call("sailsheet.make_sheet", [JSON.stringify(Store.rawOf(characterId))], function(r) {
            reading = false
            if (!r || !r.ok) {
                Store.notify(qsTr("Couldn't make the sheet"), r && r.error === "offline"
                             ? qsTr("The blank sheet is fetched once from Wizards of the Coast; try again online.") : "")
                return
            }
            Store.change(characterId, { pdf: r.path })
            if (r.stats) Store.takeStats(characterId, r.stats)
            Store.notify(qsTr("Sheet made"), r.path.replace(/^.*\/Documents\//, "Documents/"))
        })
    }
    function writeSheet() {
        reading = true
        Store.py.call("sailsheet.write_to_sheet", [JSON.stringify(Store.rawOf(characterId))], function(r) {
            reading = false
            if (!r || !r.ok) { Store.notify(qsTr("Couldn't write the sheet"), r ? r.error || "" : ""); return }
            if (r.stats) Store.takeStats(characterId, r.stats)
            Store.spellbooks = ({})
            Store.traits = ({})
            Store.notify(qsTr("Written to the sheet"), "")
        })
    }

    function abilityName(a) {
        return { str: qsTr("Strength"), dex: qsTr("Dexterity"), con: qsTr("Constitution"),
                 "int": qsTr("Intelligence"), wis: qsTr("Wisdom"), cha: qsTr("Charisma") }[a]
    }

    function skillName(key) {
        return { acrobatics: qsTr("Acrobatics"), animalHandling: qsTr("Animal Handling"), arcana: qsTr("Arcana"),
                 athletics: qsTr("Athletics"), deception: qsTr("Deception"), history: qsTr("History"),
                 insight: qsTr("Insight"), intimidation: qsTr("Intimidation"), investigation: qsTr("Investigation"),
                 medicine: qsTr("Medicine"), nature: qsTr("Nature"), perception: qsTr("Perception"),
                 performance: qsTr("Performance"), persuasion: qsTr("Persuasion"), religion: qsTr("Religion"),
                 sleightOfHand: qsTr("Sleight of Hand"), stealth: qsTr("Stealth"), survival: qsTr("Survival") }[key]
    }

    function profMark(p) { return p === 2 ? "◆" : p === 1 ? "●" : p === 0.5 ? "◐" : "" }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            busy: page.reading
            MenuItem {
                text: qsTr("Open sheet")
                visible: !!page.c && page.c.pdf !== ""
                onClicked: Qt.openUrlExternally("file://" + page.c.pdf.split("/").map(encodeURIComponent).join("/"))
            }
            MenuItem {
                text: qsTr("Pictures")
                visible: page.portraitSource !== ""
                onClicked: page.showPictures()
            }
            MenuItem {
                text: qsTr("Read sheet again")
                visible: !!page.c && page.c.pdf !== ""
                onClicked: page.readSheet()
            }
            MenuItem {
                text: qsTr("Spells")
                visible: page.casts
                onClicked: pageStack.push(Qt.resolvedUrl("SpellsPage.qml"), { characterId: page.characterId })
            }
            MenuItem {
                text: page.c ? qsTr("Level up to %1").arg(LevelUp.target(page.c)) : ""
                visible: !!page.c && LevelUp.target(page.c) > 0
                onClicked: pageStack.push(Qt.resolvedUrl("LevelUpPage.qml"), { characterId: page.characterId })
            }
            MenuItem {
                text: page.c && page.c.pdf !== "" ? qsTr("Write to the sheet") : qsTr("Make a printable sheet")
                onClicked: page.c.pdf !== "" ? page.writeSheet() : page.makeSheet()
            }
            MenuItem {
                text: page.pictures.portrait ? qsTr("Another portrait") : qsTr("Choose a portrait")
                onClicked: page.choosePicture("portrait")
            }
            MenuItem {
                text: page.pictures.full ? qsTr("Another full picture") : qsTr("Choose a full picture")
                onClicked: page.choosePicture("full")
            }
            MenuItem {
                text: qsTr("Picture prompt")
                onClicked: pageStack.push(Qt.resolvedUrl("PromptPage.qml"), { characterId: page.characterId })
            }
            MenuItem {
                text: qsTr("The token's crop")
                visible: page.portraitSource !== ""
                onClicked: pageStack.push(Qt.resolvedUrl("CropPage.qml"), { characterId: page.characterId })
            }
            MenuItem {
                text: qsTr("Remove the pictures")
                visible: page.portraitSource !== ""
                onClicked: pictureRemorse.execute(qsTr("Removing the pictures"), function() { page.removePictures() })
            }
            MenuItem {
                text: qsTr("Guide to playing a %1").arg(page.c ? page.c.className : "")
                visible: page.guide !== ""
                onClicked: Qt.openUrlExternally(page.guide)
            }
            MenuItem {
                text: qsTr("Make a character card")
                onClicked: {
                    page.reading = true
                    Store.loadTraits(page.c)
                    Store.makeCard(page.characterId, function(r) {
                        if (page) page.reading = false
                        if (r && r.ok) Store.notify(qsTr("Card made"), r.path.replace(/^.*\/Documents\//, "Documents/"))
                        else Store.notify(qsTr("Couldn't make the card"), "")
                    })
                }
            }
            MenuItem {
                text: qsTr("Share as a file")
                onClicked: Store.py.call("sailsheet.share_character", [page.characterId], function(r) {
                    if (r && r.ok) Store.notify(qsTr("Saved to share"), r.path.replace(/^.*\/Documents\//, "Documents/"))
                    else Store.notify(qsTr("Couldn't save it"), "")
                })
            }
            MenuItem { text: qsTr("Long rest"); onClicked: page.rest(true) }
            MenuItem { text: qsTr("Short rest"); onClicked: page.rest(false) }
            MenuItem { text: qsTr("Dice"); onClicked: pageStack.push(Qt.resolvedUrl("DicePage.qml")) }
        }

        Column {
            id: column
            width: parent.width
            visible: !!page.c

            PageHeader {
                title: page.c ? page.c.name : ""
                description: page.c ? Res.classText(page.c) + " · " + qsTr("Level %1").arg(Chars.levelOf(page.c))
                                      + (page.c.rules ? " · " + page.c.rules : "") : ""
            }

            // ---- The portrait (or the full picture), from Omasheet: tap
            // for both, full screen.

            BackgroundItem {
                id: portraitItem
                width: parent.width
                height: visible ? Math.min(parent.width * 0.75, Theme.itemSizeExtraLarge * 3) : 0
                visible: page.portraitSource !== ""
                onClicked: page.showPictures()
                Image {
                    id: portraitImage
                    anchors.fill: parent
                    anchors.leftMargin: Theme.horizontalPageMargin
                    anchors.rightMargin: Theme.horizontalPageMargin
                    fillMode: Image.PreserveAspectFit
                    sourceSize.height: height
                    source: page.portraitSource
                    asynchronous: true
                }
            }

            // ---- Experience, and a level waiting

            TextField {
                id: xpField
                width: parent.width
                visible: !!page.c && !page.c.milestone
                inputMethodHints: Qt.ImhFormattedNumbersOnly | Qt.ImhNoPredictiveText
                label: page.c && !page.c.milestone
                       ? (Chars.nextThreshold(Chars.levelOf(page.c)) > 0
                          ? qsTr("%1 XP · level %2 at %3").arg(page.c.xp).arg(Chars.levelOf(page.c) + 1).arg(Chars.nextThreshold(Chars.levelOf(page.c)))
                          : qsTr("%1 XP").arg(page.c.xp)) : ""
                placeholderText: label + "  ·  " + qsTr("add XP")
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: page.addXp()
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !!page.c && LevelUp.due(page.c)
                text: page.c ? qsTr("Level up to %1").arg(LevelUp.target(page.c)) : ""
                onClicked: pageStack.push(Qt.resolvedUrl("LevelUpPage.qml"), { characterId: page.characterId })
            }

            // ---- Hit points

            Item {
                width: parent.width
                height: hpLabel.height + Theme.paddingMedium
                IconButton {
                    anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin; verticalCenter: hpLabel.verticalCenter }
                    icon.source: "image://theme/icon-m-remove"
                    onClicked: page.changeHp("1")
                }
                Column {
                    id: hpLabel
                    anchors.horizontalCenter: parent.horizontalCenter
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: page.c && page.c.hp ? page.c.hp.current + (page.c.hp.max > 0 ? " / " + page.c.hp.max : "") : ""
                        font.pixelSize: Theme.fontSizeHuge
                        color: page.c && page.c.hp && page.c.hp.current === 0 ? Theme.errorColor : Theme.highlightColor
                    }
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: page.c && page.c.hp && page.c.hp.temp > 0 ? qsTr("Hit points, +%1 temporary").arg(page.c.hp.temp) : qsTr("Hit points")
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryHighlightColor
                    }
                }
                IconButton {
                    anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: hpLabel.verticalCenter }
                    icon.source: "image://theme/icon-m-add"
                    onClicked: page.changeHp("+1")
                }
            }

            TextField {
                id: hpInput
                width: parent.width
                label: qsTr("7 damage · +5 heal · t5 temporary · =30 set")
                placeholderText: qsTr("Damage or healing")
                inputMethodHints: Qt.ImhNoPredictiveText
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: {
                    if (page.changeHp(text)) {
                        text = ""
                        focus = false
                    }
                }
            }

            // Death saves, while down.
            Column {
                width: parent.width
                visible: !!page.saves && page.saves.down
                SectionHeader { text: qsTr("Death saves") }
                Label {
                    x: Theme.horizontalPageMargin
                    text: !page.saves ? "" : page.saves.dead ? qsTr("Dead")
                          : page.saves.stable ? qsTr("Stable")
                          : qsTr("Successes %1 · Failures %2").arg("●●●".slice(0, page.saves.success) + "○○○".slice(page.saves.success))
                                                                   .arg("●●●".slice(0, page.saves.fail) + "○○○".slice(page.saves.fail))
                    color: Theme.highlightColor
                }
                Button {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("Roll death save")
                    enabled: !!page.saves && !page.saves.stable && !page.saves.dead
                    onClicked: page.deathSave()
                }
            }

            // ---- Conditions and exhaustion, always a tap away

            ListItem {
                id: conditionsRow
                width: column.width
                contentHeight: Theme.itemSizeSmall
                property var on: page.c ? Res.conditionsOf(page.c) : []
                property int tired: page.c ? Res.exhaustionOf(page.c) : 0
                onClicked: pageStack.push(Qt.resolvedUrl("ConditionsPage.qml"), { characterId: page.characterId })
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    anchors.verticalCenter: parent.verticalCenter
                    text: conditionsRow.on.length === 0 && conditionsRow.tired === 0 ? qsTr("No conditions")
                        : conditionsRow.on.concat(conditionsRow.tired > 0 ? [qsTr("Exhaustion %1").arg(conditionsRow.tired)] : []).join(", ")
                    truncationMode: TruncationMode.Fade
                    color: conditionsRow.on.length > 0 || conditionsRow.tired > 0 ? Theme.highlightColor : Theme.secondaryColor
                }
            }

            // ---- Concentration: set when a concentration spell is cast,
            // ended by hand or by dropping to 0.

            ListItem {
                id: concentrationRow
                width: column.width
                contentHeight: Theme.itemSizeSmall
                property string spell: page.c ? Fight.concentrationOfCharacter(page.c) : ""
                visible: spell !== ""
                menu: ContextMenu {
                    MenuItem { text: qsTr("End concentration"); onClicked: page.setConcentration("") }
                }
                onClicked: openMenu()
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    anchors.verticalCenter: parent.verticalCenter
                    truncationMode: TruncationMode.Fade
                    color: Theme.highlightColor
                    text: qsTr("Concentrating on %1").arg(concentrationRow.spell)
                }
            }

            Row {
                width: parent.width
                BackgroundItem {
                    id: featuresLink
                    width: parent.width / 3
                    height: Theme.itemSizeSmall
                    onClicked: pageStack.push(Qt.resolvedUrl("FeaturesPage.qml"), { characterId: page.characterId })
                    Label {
                        anchors.centerIn: parent
                        text: qsTr("Features")
                        color: featuresLink.highlighted ? Theme.highlightColor : Theme.primaryColor
                    }
                }
                BackgroundItem {
                    id: equipmentLink
                    width: parent.width / 3
                    height: Theme.itemSizeSmall
                    onClicked: pageStack.push(Qt.resolvedUrl("EquipmentPage.qml"), { characterId: page.characterId })
                    Label {
                        anchors.centerIn: parent
                        text: qsTr("Equipment")
                        color: equipmentLink.highlighted ? Theme.highlightColor : Theme.primaryColor
                    }
                }
                BackgroundItem {
                    id: extrasLink
                    width: parent.width / 3
                    height: Theme.itemSizeSmall
                    onClicked: pageStack.push(Qt.resolvedUrl("ExtrasPage.qml"), { characterId: page.characterId })
                    Label {
                        anchors.centerIn: parent
                        text: qsTr("Bonuses")
                        color: extrasLink.highlighted ? Theme.highlightColor : Theme.primaryColor
                    }
                }
            }

            // ---- d20 mode and the numbers everyone asks for

            ModeRow { width: parent.width }

            Row {
                width: parent.width
                property real cell: width / 5
                StatCell {
                    width: parent.cell
                    value: page.stats && page.stats.ac !== null && page.stats.ac !== undefined ? page.stats.ac : "–"
                    caption: qsTr("AC")
                    rolls: false
                }
                StatCell {
                    width: parent.cell
                    property int bonus: page.stats && page.stats.initiative !== null && page.stats.initiative !== undefined
                                        ? page.stats.initiative : Chars.abilityMod(page.stats, "dex")
                    value: Store.signed(bonus)
                    caption: qsTr("Init")
                    onClicked: Store.rollCheck(qsTr("Initiative"), bonus)
                }
                StatCell {
                    width: parent.cell
                    value: page.stats && page.stats.speed ? page.stats.speed.replace(/\s*ft\.?.*$/i, "") : "–"
                    caption: qsTr("Speed")
                    rolls: false
                }
                StatCell {
                    width: parent.cell
                    value: page.c ? "+" + Chars.proficiencyBonus(Chars.levelOf(page.c)) : ""
                    caption: qsTr("Prof")
                    rolls: false
                }
                StatCell {
                    width: parent.cell
                    value: page.stats && page.stats.passive ? page.stats.passive : "–"
                    caption: qsTr("Passive")
                    rolls: false
                }
            }

            // ---- Abilities and saves

            SectionHeader { text: qsTr("Abilities · tap to check") }
            Grid {
                width: parent.width
                columns: 3
                Repeater {
                    model: Chars.ABILITIES
                    StatCell {
                        width: column.width / 3
                        property int mod: Chars.abilityMod(page.stats, modelData)
                        property var ability: page.stats && page.stats.abilities ? page.stats.abilities[modelData] : null
                        value: Store.signed(mod)
                        caption: modelData.toUpperCase()
                        small: ability && ability.score !== null ? String(ability.score) : ""
                        onClicked: Store.rollCheck(qsTr("%1 check").arg(page.abilityName(modelData)), mod)
                    }
                }
            }

            SectionHeader { text: qsTr("Saving throws") }
            Grid {
                width: parent.width
                columns: 3
                Repeater {
                    model: Chars.ABILITIES
                    StatCell {
                        width: column.width / 3
                        property int bonus: Chars.saveBonus(page.stats, modelData)
                        property var save: page.stats && page.stats.saves ? page.stats.saves[modelData] : null
                        value: Store.signed(bonus)
                        caption: modelData.toUpperCase()
                        small: save ? page.profMark(save.prof) : ""
                        onClicked: Store.rollCheck(qsTr("%1 save").arg(page.abilityName(modelData)), bonus)
                    }
                }
            }

            // ---- Attacks: tap to hit, the damage on the right; hold for a
            // gun's reload, burst fire and repair.

            SectionHeader {
                text: qsTr("Attacks · tap to hit, damage on the right")
                visible: page.stats && page.stats.weapons && page.stats.weapons.length > 0
            }
            Repeater {
                model: page.stats && page.stats.weapons ? page.stats.weapons : []
                ListItem {
                    id: weaponItem
                    width: column.width
                    contentHeight: Theme.itemSizeMedium
                    property var w: modelData
                    property bool loads: w.shots > 0
                    property int shots: Res.shotsLeft(page.c, w)
                    property bool jammed: Res.misfired(page.c, w)
                    onClicked: page.attack(w)
                    menu: ContextMenu {
                        MenuItem {
                            visible: weaponItem.loads
                            text: qsTr("Reload (%1/%2)").arg(weaponItem.shots).arg(weaponItem.w.shots)
                            onClicked: page.reloadWeapon(weaponItem.w)
                        }
                        MenuItem {
                            visible: weaponItem.w.burst === true
                            text: qsTr("Burst fire (10 shots)")
                            onClicked: page.burstFire(weaponItem.w)
                        }
                        MenuItem {
                            visible: weaponItem.jammed
                            text: qsTr("Repair")
                            onClicked: page.repairWeapon(weaponItem.w)
                        }
                        MenuItem {
                            text: qsTr("Critical damage")
                            visible: Dice.damageNotation(weaponItem.w.damage) !== ""
                            onClicked: {
                                page.critWeapon = weaponItem.w.name
                                page.damage(weaponItem.w)
                            }
                        }
                    }
                    Column {
                        x: Theme.horizontalPageMargin
                        width: parent.width * 0.6 - x
                        anchors.verticalCenter: parent.verticalCenter
                        Label {
                            width: parent.width
                            text: Store.signed(weaponItem.w.atk) + "  " + weaponItem.w.name
                            truncationMode: TruncationMode.Fade
                            color: weaponItem.highlighted ? Theme.highlightColor : Theme.primaryColor
                        }
                        Label {
                            width: parent.width
                            text: [weaponItem.jammed ? qsTr("misfired") : "",
                                   weaponItem.loads ? qsTr("%1/%2 shots").arg(weaponItem.shots).arg(weaponItem.w.shots) : "",
                                   weaponItem.w.mastery || "", weaponItem.w.notes || ""].filter(function(t) { return t !== "" }).join(" · ")
                            visible: text !== ""
                            truncationMode: TruncationMode.Fade
                            font.pixelSize: Theme.fontSizeExtraSmall
                            color: weaponItem.jammed || (weaponItem.loads && weaponItem.shots === 0) ? Theme.errorColor : Theme.secondaryColor
                        }
                    }
                    BackgroundItem {
                        id: dmg
                        anchors.right: parent.right
                        width: parent.width * 0.4
                        height: parent.height
                        enabled: Dice.damageNotation(weaponItem.w.damage) !== ""
                        onClicked: page.damage(weaponItem.w)
                        Label {
                            anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                            width: dmg.width - Theme.horizontalPageMargin - Theme.paddingSmall
                            horizontalAlignment: Text.AlignRight
                            text: (page.critWeapon === weaponItem.w.name ? "✦ " : "") + weaponItem.w.damage
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            font.pixelSize: Theme.fontSizeSmall
                            color: page.critWeapon === weaponItem.w.name || dmg.highlighted ? Theme.highlightColor : Theme.primaryColor
                        }
                    }
                }
            }

            // What the last weapon's mastery offers, until it's used or put away.
            Column {
                id: mastery
                width: parent.width
                visible: !!page.masteryWeapon || page.vexed
                property var w: page.masteryWeapon
                property string name: w ? w.mastery : ""
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.highlightColor
                    text: page.vexed && !mastery.w ? qsTr("Vex: your next attack against that creature has advantage.")
                        : mastery.w ? mastery.name + ": " + (mastery.name === "Topple" && mastery.w.dc
                                      ? qsTr("on a hit, a DC %1 Constitution save or it's Prone.").arg(mastery.w.dc)
                                      : Chars.MASTERIES[mastery.name] || "") : ""
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Theme.paddingLarge
                    Button {
                        visible: mastery.name === "Vex" && !page.vexed
                        text: qsTr("Hit: advantage next")
                        onClicked: {
                            page.vexed = true
                            page.masteryWeapon = null
                        }
                    }
                    Button {
                        visible: mastery.name === "Graze"
                        text: qsTr("Missed: graze %1").arg(mastery.w ? Math.max(0, mastery.w.mod || 0) : 0)
                        onClicked: page.graze(mastery.w)
                    }
                    Button {
                        text: qsTr("Done")
                        onClicked: {
                            page.masteryWeapon = null
                            if (!mastery.w) page.vexed = false
                        }
                    }
                }
            }

            // Ammunition, when the table counts it (switched on in Omasheet).
            Repeater {
                model: {
                    if (!page.c || !Res.countsAmmo(page.c) || !page.stats || !page.stats.weapons) return []
                    var kinds = []
                    for (var i = 0; i < page.stats.weapons.length; i++) {
                        var k = page.stats.weapons[i].ammo
                        if (k && kinds.indexOf(k) < 0) kinds.push(k)
                    }
                    return kinds
                }
                Item {
                    width: column.width
                    height: Theme.itemSizeSmall
                    IconButton {
                        id: ammoMinus
                        anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                        icon.source: "image://theme/icon-m-remove"
                        onClicked: page.setExtras(Res.setAmmo(page.c, modelData, Res.ammoOf(page.c, modelData) - 1))
                    }
                    Label {
                        anchors.centerIn: parent
                        text: qsTr("%1 %2").arg(Res.ammoOf(page.c, modelData)).arg(page.ammoName(modelData))
                    }
                    IconButton {
                        anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                        icon.source: "image://theme/icon-m-add"
                        onClicked: page.setExtras(Res.setAmmo(page.c, modelData, Res.ammoOf(page.c, modelData) + 1))
                    }
                }
            }

            // ---- Spellcasting: the numbers, the slots left, and the spells page

            SectionHeader {
                text: qsTr("Spellcasting")
                visible: page.casts
            }
            Row {
                width: parent.width
                visible: !!page.stats && !!page.stats.spellDc
                StatCell {
                    width: parent.width / 2
                    value: page.stats && page.stats.spellAtk !== null && page.stats.spellAtk !== undefined ? Store.signed(page.stats.spellAtk) : ""
                    caption: qsTr("Spell attack")
                    onClicked: Store.rollCheck(qsTr("Spell attack"), page.stats.spellAtk)
                }
                StatCell {
                    width: parent.width / 2
                    value: page.stats && page.stats.spellDc ? page.stats.spellDc : ""
                    caption: qsTr("Spell save DC")
                    rolls: false
                }
            }
            ListItem {
                width: column.width
                contentHeight: Theme.itemSizeSmall
                visible: page.casts
                onClicked: pageStack.push(Qt.resolvedUrl("SpellsPage.qml"), { characterId: page.characterId })
                Label {
                    x: Theme.horizontalPageMargin
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Spells and slots")
                }
                Label {
                    anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                    text: page.slots.slots.map(function(s) { return s.left + "/" + s.max }).concat(
                              page.slots.pact ? [qsTr("pact %1/%2").arg(page.slots.pact.left).arg(page.slots.pact.max)] : []).join("  ")
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.highlightColor
                }
            }

            // ---- Resources and hit dice

            SectionHeader { text: qsTr("Resources · tap to use, hold to give back") }
            Repeater {
                model: page.resources
                ListItem {
                    width: column.width
                    contentHeight: Theme.itemSizeSmall
                    onClicked: {
                        var used = Res.use(page.c, modelData.name, 1)
                        if (used) Store.logEntry({ kind: "resource", id: page.c.id, name: page.c.name, resource: modelData.name })
                        page.setExtras(used)
                    }
                    onPressAndHold: page.setExtras(Res.use(page.c, modelData.name, -1))
                    Label {
                        x: Theme.horizontalPageMargin
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width * 0.6 - x
                        text: modelData.name
                        truncationMode: TruncationMode.Fade
                    }
                    Label {
                        anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                        text: modelData.max <= 6 ? "●●●●●●".slice(0, modelData.left) + "○○○○○○".slice(0, modelData.used)
                                                 : modelData.left + " / " + modelData.max
                        color: modelData.left > 0 ? Theme.highlightColor : Theme.secondaryColor
                    }
                }
            }
            ListItem {
                width: column.width
                contentHeight: Theme.itemSizeSmall
                visible: !!page.hitDice && page.hitDice.total > 0
                onClicked: page.spendHitDie()
                onPressAndHold: {
                    if (page.hitDice.used > 0)
                        page.setExtras(Res.withTable(page.c, function(t) {
                            if (page.hitDice.used > 1) t.hitDiceUsed = page.hitDice.used - 1
                            else delete t.hitDiceUsed
                        }))
                }
                Label {
                    x: Theme.horizontalPageMargin
                    anchors.verticalCenter: parent.verticalCenter
                    text: page.hitDice ? qsTr("Hit dice (%1) · tap to spend").arg(page.hitDice.text) : ""
                }
                Label {
                    anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                    text: page.hitDice ? page.hitDice.left + " / " + page.hitDice.total : ""
                    color: page.hitDice && page.hitDice.left > 0 ? Theme.highlightColor : Theme.secondaryColor
                }
            }

            // ---- Skills

            SectionHeader { text: qsTr("Skills · tap to check") }
            Repeater {
                model: Chars.SKILLS
                BackgroundItem {
                    id: skillRow
                    width: column.width
                    height: Theme.itemSizeExtraSmall
                    property int bonus: Chars.skillBonus(page.stats, modelData[0])
                    property var skill: page.stats && page.stats.skills ? page.stats.skills[modelData[0]] : null
                    onClicked: Store.rollCheck(page.skillName(modelData[0]), bonus)
                    Label {
                        x: Theme.horizontalPageMargin
                        anchors.verticalCenter: parent.verticalCenter
                        text: page.skillName(modelData[0]) + "  " + (skillRow.skill ? page.profMark(skillRow.skill.prof) : "")
                        color: skillRow.highlighted ? Theme.highlightColor : Theme.primaryColor
                    }
                    Label {
                        anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                        text: Store.signed(skillRow.bonus)
                        color: skillRow.highlighted ? Theme.highlightColor : Theme.secondaryColor
                    }
                }
            }
        }

        ViewPlaceholder {
            enabled: !page.c && Store.ready
            text: qsTr("This character is no longer in the list")
        }

        VerticalScrollDecorator {}
    }
}
