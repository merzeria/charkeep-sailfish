import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../js/Characters.js" as Chars
import "../js/Resources.js" as Res

// A character's spell slots and spells, by level, as the bar plugin and the
// desktop app keep them: slots used in extras.table, prepared spells in
// extras.spellbook.prepared. Tap a spell for what it does and to cast it.
Page {
    id: page
    property string characterId: ""
    property var c: Store.character(characterId)
    property var book: Store.bookOf(c)
    property var entry: c ? Store.spellbooks[c.id] : null
    property var spells: Chars.spellsOf(c, book, Store.spellTexts)
    property var slots: Store.slotsOf(c)
    property bool prepares: !!c && Res.preparesSpells(c)
    property var prepared: Chars.preparedNames(c, spells)
    property bool onlyPrepared: false
    property var stats: Chars.statsOf(c)

    Component.onCompleted: Store.loadSpellbook(c)

    // Spells known only by name get their level from the wiki.
    onSpellsChanged: {
        for (var i = 0; i < spells.length; i++)
            if (spells[i].level < 0) Store.loadSpellText(spells[i].name, Chars.rulesOf(c))
    }

    // Whether a spell needs preparing: with several classes, only one cast
    // through a class that prepares.
    function needsPreparing(s) {
        if (!c || !Res.multiclassed(c)) return prepares
        var key = Res.classKey(s["class"] || "") || Res.classKey(c.className)
        return ["cleric", "druid", "wizard", "paladin", "artificer"].indexOf(key) >= 0
    }

    function ready(s) {
        return !prepares || !needsPreparing(s) || s.level === 0 || Chars.alwaysPrepared(s)
               || prepared.indexOf(s.name.toLowerCase()) >= 0
    }

    // The class's spell list from the wiki (a fighter or rogue who casts
    // uses the wizard's), to add a spell from.
    property bool listLoading: false
    function spellList() {
        var sub = c && c.subclass && c.subclass.name || ""
        if (/eldritch knight|arcane trickster/i.test(sub)) return "wizard"
        return String(c && c.className || "").toLowerCase().replace(/[^a-z].*$/, "")
    }
    function added(text) {
        return function(error) {
            if (error === "exists") Store.notify(qsTr("Already in the spellbook"), "")
            else if (error === "") Store.notify(text, "")
        }
    }
    function addSpell() {
        var rules = Chars.rulesOf(c)
        listLoading = true
        Store.py.call("charkeep.sheet", ["spells", spellList(), "--rules", rules], function(r) {
            listLoading = false
            var list = r && r.ok ? r.spells || [] : []
            if (list.length === 0) {
                Store.notify(qsTr("No spell list to add from"), qsTr("Add a spell of your own instead."))
                return
            }
            var items = list.map(function(sp) {
                return { key: sp.name, title: sp.name, spell: sp,
                         detail: (sp.level === 0 ? qsTr("Cantrip") : qsTr("Level %1").arg(sp.level)) + (sp.school ? " · " + sp.school : "") }
            })
            var p = pageStack.push(Qt.resolvedUrl("PickPage.qml"), { title: qsTr("Add a spell"), items: items })
            p.picked.connect(function(it) {
                Store.edit(page.characterId, "add_spell", [it.spell], page.added(qsTr("%1 added").arg(it.spell.name)))
            })
        })
    }

    // Cards for the spells shown, as the app's Spell cards: nine to a page,
    // to print and cut out. The sheet's shorthand ("1A", "D: 1m") made words.
    property bool making: false
    function timeText(t) {
        return String(t || "").replace(/^1A\b/, "Action").replace(/^1BA\b/, "Bonus action").replace(/^1R\b/, "Reaction")
    }
    function notesText(s) {
        return String(s.notes || "").split(/,\s*/).filter(function(part) {
            return part !== "" && !/^D:/.test(part) && !/^[VSM](\/[VSM])*$/.test(part) && String(s.range || "").indexOf(part) < 0
        }).join(", ")
    }
    function makeCards() {
        var out = []
        var shown = spells.filter(function(s) { return !onlyPrepared || ready(s) })
        for (var i = 0; i < shown.length; i++) {
            var s = shown[i]
            out.push({ name: String(s.name).replace(/\s*\[[^\]]*\]\s*$/, "").replace(/\s*\([^)]*\)\s*$/, ""), level: s.level,
                       time: timeText(s.time), range: s.range || "", components: s.components || "", duration: s.duration || "",
                       notes: notesText(s) })
        }
        if (out.length === 0) return
        making = true
        Store.py.call("charkeep.spell_cards", [JSON.stringify(Store.rawOf(characterId)), out, Chars.rulesOf(c)], function(r) {
            if (page) page.making = false
            if (r && r.ok) Store.notify(qsTr("%1 spell cards made").arg(r.count), r.path.replace(/^.*\/Documents\//, "Documents/"))
            else Store.notify(qsTr("Couldn't make the cards"), "")
        })
    }

    function levelTitle(level) {
        return level === 0 ? qsTr("Cantrips") : level > 0 ? qsTr("Level %1").arg(level) : qsTr("Level not known")
    }

    function groups() {
        var shown = spells.filter(function(s) { return !onlyPrepared || ready(s) })
        var levels = []
        for (var i = 0; i < shown.length; i++) if (levels.indexOf(shown[i].level) < 0) levels.push(shown[i].level)
        levels.sort(function(a, b) { return (a < 0 ? 99 : a) - (b < 0 ? 99 : b) })
        return levels.map(function(level) {
            return { level: level, spells: shown.filter(function(s) { return s.level === level }) }
        })
    }

    function pips(left, used) {
        var out = ""
        for (var i = 0; i < left; i++) out += "●"
        for (var j = 0; j < used; j++) out += "○"
        return out
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            busy: page.listLoading || page.making
            MenuItem {
                text: page.onlyPrepared ? qsTr("Cards for the prepared spells") : qsTr("Spell cards")
                visible: page.spells.length > 0
                onClicked: page.makeCards()
            }
            MenuItem { text: qsTr("A spell of your own"); onClicked: pageStack.push(ownSpellDialog) }
            MenuItem { text: qsTr("Add a spell"); onClicked: page.addSpell() }
            MenuItem {
                visible: page.prepares
                text: page.onlyPrepared ? qsTr("Show every spell") : qsTr("Show only prepared spells")
                onClicked: page.onlyPrepared = !page.onlyPrepared
            }
        }

        Column {
            id: column
            width: parent.width

            PageHeader {
                title: qsTr("Spells")
                description: page.c ? page.c.name : ""
            }

            Row {
                width: parent.width
                visible: !!page.stats && !!page.stats.spellDc
                StatCell {
                    width: parent.width / 2
                    value: page.stats && page.stats.spellAtk !== null && page.stats.spellAtk !== undefined ? Store.signed(page.stats.spellAtk) : "–"
                    caption: qsTr("Spell attack")
                    rolls: !!page.stats && page.stats.spellAtk !== null && page.stats.spellAtk !== undefined
                    onClicked: Store.rollCheck(qsTr("Spell attack"), page.stats.spellAtk)
                }
                StatCell {
                    width: parent.width / 2
                    value: page.stats && page.stats.spellDc ? page.stats.spellDc : "–"
                    caption: qsTr("Spell save DC")
                    rolls: false
                }
            }

            // ---- Slots

            SectionHeader {
                text: qsTr("Spell slots · tap to use, hold to give back")
                visible: page.slots.slots.length > 0 || !!page.slots.pact
            }
            Repeater {
                model: page.slots.slots
                ListItem {
                    width: column.width
                    contentHeight: Theme.itemSizeSmall
                    onClicked: Store.useSlot(page.c, modelData.level, 1)
                    onPressAndHold: Store.useSlot(page.c, modelData.level, -1)
                    Label {
                        x: Theme.horizontalPageMargin
                        anchors.verticalCenter: parent.verticalCenter
                        text: page.levelTitle(modelData.level)
                    }
                    Label {
                        anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                        text: page.pips(modelData.left, modelData.used)
                        font.pixelSize: Theme.fontSizeLarge
                        color: modelData.left > 0 ? Theme.highlightColor : Theme.secondaryColor
                    }
                }
            }
            ListItem {
                width: column.width
                contentHeight: Theme.itemSizeSmall
                visible: !!page.slots.pact
                onClicked: Store.useSlot(page.c, -1, 1)
                onPressAndHold: Store.useSlot(page.c, -1, -1)
                Label {
                    x: Theme.horizontalPageMargin
                    anchors.verticalCenter: parent.verticalCenter
                    text: page.slots.pact ? qsTr("Pact slots (level %1)").arg(page.slots.pact.level) : ""
                }
                Label {
                    anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                    text: page.slots.pact ? page.pips(page.slots.pact.left, page.slots.pact.used) : ""
                    font.pixelSize: Theme.fontSizeLarge
                    color: page.slots.pact && page.slots.pact.left > 0 ? Theme.highlightColor : Theme.secondaryColor
                }
            }

            // ---- Spells, by level

            Repeater {
                model: page.groups()
                Column {
                    id: group
                    width: column.width
                    property var g: modelData
                    SectionHeader { text: page.levelTitle(group.g.level) }
                    Repeater {
                        model: group.g.spells
                        ListItem {
                            id: spellItem
                            width: column.width
                            contentHeight: Theme.itemSizeMedium
                            property var s: modelData
                            property bool isReady: page.ready(s)
                            property var info: Store.spellTexts[Chars.spellKey(s.name)] || {}
                            onClicked: pageStack.push(Qt.resolvedUrl("SpellPage.qml"),
                                                      { characterId: page.characterId, spellName: s.name })
                            menu: ContextMenu {
                                MenuItem {
                                    visible: page.prepares && page.needsPreparing(spellItem.s) && spellItem.s.level > 0
                                             && !Chars.alwaysPrepared(spellItem.s)
                                    text: spellItem.isReady ? qsTr("Unprepare") : qsTr("Prepare")
                                    onClicked: Store.setPrepared(page.c, page.spells, spellItem.s.name, !spellItem.isReady)
                                }
                            }
                            Column {
                                x: Theme.horizontalPageMargin
                                width: parent.width - 2 * x - mark.width
                                anchors.verticalCenter: parent.verticalCenter
                                Label {
                                    width: parent.width
                                    text: spellItem.s.name
                                    truncationMode: TruncationMode.Fade
                                    color: spellItem.highlighted ? Theme.highlightColor
                                         : spellItem.isReady ? Theme.primaryColor : Theme.secondaryColor
                                }
                                Label {
                                    width: parent.width
                                    text: [spellItem.s.time || spellItem.info.time || "", spellItem.s.range || spellItem.info.range || "",
                                           spellItem.s.saveHit || "", spellItem.s.duration || spellItem.info.duration || ""]
                                          .filter(function(t) { return t !== "" }).join(" · ")
                                    visible: text !== ""
                                    truncationMode: TruncationMode.Fade
                                    font.pixelSize: Theme.fontSizeExtraSmall
                                    color: Theme.secondaryColor
                                }
                            }
                            Label {
                                id: mark
                                anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                                text: Chars.alwaysPrepared(spellItem.s) ? "◆" : page.prepares && spellItem.isReady && spellItem.s.level > 0 ? "●" : ""
                                color: Theme.highlightColor
                            }
                        }
                    }
                }
            }

            Item { width: 1; height: Theme.paddingLarge }
        }

        ViewPlaceholder {
            enabled: !!page.c && page.spells.length === 0 && !(page.entry && page.entry.loading)
            text: page.entry && page.entry.failed ? qsTr("Couldn't read the spells on the sheet") : qsTr("No spells")
            hintText: page.c && page.c.pdf === "" ? qsTr("This character has no sheet, and no spells from the character builder.") : ""
        }

        VerticalScrollDecorator {}
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: !!page.entry && page.entry.loading
    }

    Component {
        id: ownSpellDialog
        Dialog {
            id: ownSpell
            property int level: 1
            canAccept: ownName.text.trim() !== ""
            onAccepted: Store.edit(page.characterId, "add_spell", [{ name: ownName.text, level: level }], page.added(qsTr("%1 added").arg(ownName.text.trim())))
            Column {
                width: parent.width
                DialogHeader { title: qsTr("A spell of your own") }
                TextField { id: ownName; width: parent.width; label: qsTr("Name"); placeholderText: label }
                ComboBox {
                    width: parent.width
                    label: qsTr("Level")
                    currentIndex: ownSpell.level
                    menu: ContextMenu {
                        Repeater {
                            model: 10
                            MenuItem { text: index === 0 ? qsTr("Cantrip") : String(index); onClicked: ownSpell.level = index }
                        }
                    }
                }
            }
        }
    }
}
