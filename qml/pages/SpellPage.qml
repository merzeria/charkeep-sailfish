import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Encounter.js" as Fight
import "../components"
import "../js/Characters.js" as Chars
import "../js/Resources.js" as Res
import "../js/Dice.js" as Dice

// One spell: what the sheet says of it, its description from the wiki, and
// casting it with a slot of its level or higher, a pact slot, or as a ritual.
Page {
    id: page
    property string characterId: ""
    property string spellName: ""
    property var c: Store.character(characterId)
    property var spells: Chars.spellsOf(c, Store.bookOf(c), Store.spellTexts)
    property var s: {
        for (var i = 0; i < spells.length; i++) if (spells[i].name === spellName) return spells[i]
        return null
    }
    property var info: Store.spellTexts[Chars.spellKey(spellName)] || { loading: true }
    property var slots: Store.slotsOf(c)
    property string plainName: spellName.replace(/\s*\[[^\]]*\]\s*$/, "")
    property var stats: Chars.statsOf(c)

    Component.onCompleted: if (c) Store.loadSpellText(spellName, Chars.rulesOf(c))

    // Slots of the spell's level or higher with some left, the pact slot,
    // and as a ritual without one.
    function ways() {
        var out = []
        if (!s || s.level <= 0) return out
        for (var i = 0; i < slots.slots.length; i++)
            if (slots.slots[i].level >= s.level && slots.slots[i].left > 0) out.push({ slot: slots.slots[i].level, left: slots.slots[i].left })
        if (slots.pact && slots.pact.level >= s.level && slots.pact.left > 0) out.push({ slot: -1, level: slots.pact.level, left: slots.pact.left })
        if (Chars.isRitual(s)) out.push({ slot: 0 })
        return out
    }

    // A spell that needs concentration takes the place of any other.
    property bool concentration: /concentration/i.test((s && s.duration || "") + " " + (info.duration || "") + " " + (s && s.name || ""))

    function concentrate() {
        if (!concentration) return
        var before = Fight.concentrationOfCharacter(c)
        Store.change(c.id, { extras: Fight.withConcentration(c, plainName) })
        if (before && before !== plainName) Store.notify(qsTr("Concentrating on %1").arg(plainName), qsTr("%1 ends.").arg(before))
    }

    function cast(way) {
        if (way.slot === 0) {
            Store.notify(qsTr("%1, as a ritual").arg(plainName), qsTr("No slot used; it takes 10 minutes longer."))
            Store.logEntry({ kind: "cast", id: c.id, name: c.name, spell: plainName, slot: 0 })
            concentrate()
        } else if (Store.useSlot(c, way.slot, 1)) {
            Store.notify(qsTr("Cast %1").arg(plainName), way.slot < 0 ? qsTr("Used a pact slot") : qsTr("Used a level %1 slot").arg(way.slot))
            Store.logEntry({ kind: "cast", id: c.id, name: c.name, spell: plainName, slot: way.slot })
            concentrate()
        }
    }

    // A roll in the sheet's notes or the description: "2d6 Fire", "1d10".
    property string dice: {
        var m = /\b(\d{1,2}d\d{1,3}(?:\s*[+-]\s*\d{1,3})?)\b/.exec((s && s.notes || "") + " " + (info.text || ""))
        return m ? m[1].replace(/\s+/g, "") : ""
    }
    property bool attackRoll: /spell attack/i.test(info.text || "") || /^[+-]\d/.test(s && s.saveHit || "")

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            visible: !!page.s && page.s.own === true
            MenuItem {
                text: qsTr("Remove from the spellbook")
                onClicked: {
                    var raw = Store.rawOf(page.characterId)
                    var own = raw && raw.extras && raw.extras.spellbook && raw.extras.spellbook.own || []
                    for (var i = 0; i < own.length; i++) {
                        if (String(own[i].name).toLowerCase() !== page.plainName.toLowerCase()) continue
                        Store.edit(page.characterId, "remove_spell", [i])
                        pageStack.pop()
                        return
                    }
                }
            }
        }

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader {
                title: page.plainName
                description: page.s ? (page.s.level === 0 ? qsTr("Cantrip") : page.s.level > 0 ? qsTr("Level %1").arg(page.s.level) : "")
                                      + (page.info.kind ? (page.s.level >= 0 ? " · " : "") + page.info.kind : "") : ""
            }

            // ---- Casting

            Repeater {
                model: page.ways()
                Button {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: modelData.slot === 0 ? qsTr("Cast as a ritual")
                        : modelData.slot < 0 ? qsTr("Cast with a pact slot (%1 left)").arg(modelData.left)
                        : qsTr("Cast at level %1 (%2 left)").arg(modelData.slot).arg(modelData.left)
                    onClicked: page.cast(modelData)
                }
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: !!page.s && page.s.level > 0 && page.ways().length === 0
                text: qsTr("No slots left of level %1 or higher. A long rest brings them back.").arg(page.s ? page.s.level : 0)
                wrapMode: Text.Wrap
                color: Theme.secondaryHighlightColor
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingLarge
                Button {
                    visible: page.attackRoll && !!page.stats && page.stats.spellAtk !== null && page.stats.spellAtk !== undefined
                    text: qsTr("Attack %1").arg(page.stats ? Store.signed(page.stats.spellAtk) : "")
                    onClicked: Store.rollCheck(qsTr("%1 attack").arg(page.plainName), page.stats.spellAtk)
                }
                Button {
                    visible: page.dice !== ""
                    text: qsTr("Roll %1").arg(page.dice)
                    onClicked: Store.roll(page.plainName, page.dice)
                }
            }

            // ---- What it is

            DetailItem { label: qsTr("Casting time"); value: page.s && page.s.time || page.info.time || ""; visible: value !== "" }
            DetailItem { label: qsTr("Range"); value: page.s && page.s.range || page.info.range || ""; visible: value !== "" }
            DetailItem { label: qsTr("Components"); value: page.s && page.s.components || page.info.components || ""; visible: value !== "" }
            DetailItem { label: qsTr("Duration"); value: page.s && page.s.duration || page.info.duration || ""; visible: value !== "" }
            DetailItem { label: qsTr("Save or hit"); value: page.s && page.s.saveHit || ""; visible: value !== "" }
            DetailItem { label: qsTr("Source"); value: page.s && (page.s.source || page.s["class"]) || ""; visible: value !== "" }
            DetailItem { label: qsTr("Notes"); value: page.s && page.s.notes || ""; visible: value !== "" }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                text: page.info.loading ? qsTr("Looking up the description…")
                    : page.info.missing ? qsTr("No description found. The wiki needs the internet the first time; after that it's kept on the phone.")
                    : page.info.text || ""
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: page.info.text ? Theme.highlightColor : Theme.secondaryHighlightColor
            }
        }

        VerticalScrollDecorator {}
    }
}
