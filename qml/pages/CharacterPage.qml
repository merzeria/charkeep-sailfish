import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Characters.js" as Chars
import "../js/Resources.js" as Res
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
    property var slots: Store.slotsOf(c)
    // Whether to offer spells: a spellcaster's numbers, slots, or spells
    // on the sheet or from Omasheet.
    property bool casts: !!c && ((!!stats && !!stats.spellDc) || slots.slots.length > 0 || !!slots.pact
                                 || Chars.spellsOf(c, Store.bookOf(c), {}).length > 0)

    Component.onCompleted: {
        Store.coverId = characterId
        Store.loadSpellbook(c)
    }

    // The numbers off the sheet again, after it changed on the computer.
    function readSheet() {
        reading = true
        var id = c.id
        Store.py.call("sailsheet.sheet_stats", [c.pdf], function(result) {
            reading = false
            if (result && result.ok && Store.takeStats(id, result.stats)) {
                Store.spellbooks = Store.withKey(Store.spellbooks, id, undefined)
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
        setHp(result.hp, Res.afterHp(c, result.hp, null, damage))
        return true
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

    function attack(w) {
        var result = Store.rollCheck(qsTr("%1 attack").arg(w.name), w.atk)
        if (result) critWeapon = result.natural === 20 ? w.name : ""
    }

    function damage(w) {
        var notation = Dice.damageNotation(w.damage)
        if (notation === "") return
        var crit = critWeapon === w.name
        critWeapon = ""
        Store.roll(crit ? qsTr("%1 critical damage").arg(w.name) : qsTr("%1 damage").arg(w.name),
                 crit ? Dice.critNotation(notation) : notation)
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
                text: qsTr("Read sheet again")
                visible: !!page.c && page.c.pdf !== ""
                onClicked: page.readSheet()
            }
            MenuItem {
                text: qsTr("Spells")
                visible: page.casts
                onClicked: pageStack.push(Qt.resolvedUrl("SpellsPage.qml"), { characterId: page.characterId })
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

            // ---- Attacks

            SectionHeader {
                text: qsTr("Attacks · tap to hit, damage on the right")
                visible: page.stats && page.stats.weapons && page.stats.weapons.length > 0
            }
            Repeater {
                model: page.stats && page.stats.weapons ? page.stats.weapons : []
                Item {
                    width: column.width
                    height: Theme.itemSizeMedium
                    property var w: modelData
                    BackgroundItem {
                        id: hit
                        width: parent.width * 0.6
                        height: parent.height
                        onClicked: page.attack(parent.w)
                        Column {
                            x: Theme.horizontalPageMargin
                            width: parent.width - x
                            anchors.verticalCenter: parent.verticalCenter
                            Label {
                                width: parent.width
                                text: Store.signed(hit.parent.w.atk) + "  " + hit.parent.w.name
                                truncationMode: TruncationMode.Fade
                                color: hit.highlighted ? Theme.highlightColor : Theme.primaryColor
                            }
                            Label {
                                width: parent.width
                                text: [hit.parent.w.mastery || "", hit.parent.w.notes || ""].filter(function(t) { return t !== "" }).join(" · ")
                                visible: text !== ""
                                truncationMode: TruncationMode.Fade
                                font.pixelSize: Theme.fontSizeExtraSmall
                                color: Theme.secondaryColor
                            }
                        }
                    }
                    BackgroundItem {
                        id: dmg
                        anchors.right: parent.right
                        width: parent.width * 0.4
                        height: parent.height
                        enabled: Dice.damageNotation(parent.w.damage) !== ""
                        onClicked: page.damage(parent.w)
                        Label {
                            anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                            width: parent.width - Theme.horizontalPageMargin - Theme.paddingSmall
                            horizontalAlignment: Text.AlignRight
                            text: (page.critWeapon === dmg.parent.w.name ? "✦ " : "") + dmg.parent.w.damage
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            font.pixelSize: Theme.fontSizeSmall
                            color: page.critWeapon === dmg.parent.w.name || dmg.highlighted ? Theme.highlightColor : Theme.primaryColor
                        }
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
                    onClicked: page.setExtras(Res.use(page.c, modelData.name, 1))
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
