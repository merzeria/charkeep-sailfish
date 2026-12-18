import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../js/Equipment.js" as Eq

// What a character carries, changed as the Omasheet app changes it: armor,
// a shield, weapons (magic, proficiency, mastery), magic items and their
// attunement, gear and coins. The attacks and Armor Class follow at once,
// worked out by the app's own rules (python/rules.py).
Page {
    id: page
    property string characterId: ""
    property var c: Store.character(characterId)
    property var e: c && c.equipment ? c.equipment : {}
    property var coins: Eq.coinsOf(e)
    property var d: ({})
    property string problem: ""
    readonly property bool is2024: !!c && c.rules === "2024"

    function set(equipment) { if (equipment) Store.change(c.id, { equipment: equipment }) }
    function refresh() { if (c) Store.derive(c.id, function(x) { if (page) page.d = x || ({}) }) }
    function edit(action, args) {
        problem = ""
        Store.edit(characterId, action, args, function(error) {
            if (error === "attunement-full") Store.notify(qsTr("Already attuned to three items"), qsTr("End one first."))
            else if (error === "full") Store.notify(qsTr("No room for more"), "")
            else if (error === "damage") Store.notify(qsTr("Damage like 1d8 or 2d6"), "")
            refresh()
        })
    }
    onCChanged: refresh()
    Component.onCompleted: refresh()

    function attackOf(index) {
        var list = d.attacks || []
        for (var i = 0; i < list.length; i++) if (list[i].index === index) return list[i]
        return null
    }
    function masteredWeapon(name) {
        var list = c && c.build && c.build.masteries || []
        for (var i = 0; i < list.length; i++) if (String(list[i].weapon).toLowerCase() === String(name).toLowerCase()) return true
        return false
    }
    function warningText(w) {
        if (w === "armor-untrained") return qsTr("Not trained with this armor: disadvantage on Strength and Dexterity rolls, and no spells.")
        if (w.indexOf("armor-strength:") === 0) return qsTr("This armor needs Strength %1: 10 feet less speed.").arg(w.slice(15))
        if (w === "stealth-disadvantage") return qsTr("This armor gives disadvantage on Stealth.")
        if (w === "shield-untrained") return qsTr("Not trained with shields: disadvantage on Strength and Dexterity rolls, and no spells.")
        if (w === "attunement-full") return qsTr("Attuned to more than three items.")
        if (w === "over-capacity") return qsTr("Carrying more than they can.")
        if (w === "style-choose") return qsTr("A fighting style to choose, under Bonuses and traits.")
        return ""
    }
    function acText() {
        var parts = (d.acParts || []).map(function(p) {
            var name = p.part === "armor" ? p.name : p.part === "dex" ? qsTr("Dexterity")
                     : p.part === "base" ? qsTr("base") : p.part === "unarmored" ? qsTr("Unarmored Defense")
                     : p.part === "shield" ? qsTr("shield") : p.part === "items" ? qsTr("items")
                     : p.part === "style" ? p.name : qsTr("other")
            return name + " " + Store.signed(p.value).replace(/^\+/, p.part === "armor" || p.part === "base" ? "" : "+")
        })
        return qsTr("Armor Class %1").arg(d.ac) + (parts.length ? " · " + parts.join(", ") : "")
    }

    // ---- adding

    function pick(title, items, then) {
        var p = pageStack.push(Qt.resolvedUrl("PickPage.qml"), { title: title, items: items })
        p.picked.connect(then)
    }
    function inRules(x) { return !x.rules || x.rules === "both" || x.rules === (page.is2024 ? "2024" : "2014") }
    function addWeapon() {
        var seen = {}
        var items = (Store.ruleLists.weapons || []).filter(function(w) {
            if (!page.inRules(w) || seen[w.name]) return false
            seen[w.name] = true
            return true
        }).map(function(w) {
            return { key: w.name, title: w.name,
                     detail: [w.damage + " " + (w.type || ""), w.category, (w.properties || []).join(", "), page.is2024 && w.mastery ? qsTr("mastery %1").arg(w.mastery) : ""]
                             .filter(function(x) { return !!x }).join(" · ") }
        })
        pick(qsTr("Add weapon"), items, function(it) { page.edit("add_equipment", [{ kind: "weapon", name: it.key }]) })
    }
    function addArmor() {
        var items = (Store.ruleLists.armor || []).map(function(a) {
            return { key: a.name, title: a.name,
                     detail: qsTr("AC %1").arg(a.base) + " · " + a.type + (a.strength ? " · " + qsTr("Str %1").arg(a.strength) : "")
                             + (a.stealthDisadvantage ? " · " + qsTr("Stealth disadvantage") : "") }
        })
        pick(qsTr("Armor"), items, function(it) { page.edit("add_equipment", [{ kind: "armor", name: it.key }]) })
    }
    function effectText(e) {
        if (!e) return ""
        var out = []
        if (e.ac) out.push(qsTr("AC %1").arg(Store.signed(e.ac)))
        if (e.saves) out.push(qsTr("saves %1").arg(Store.signed(e.saves)))
        if (e.spellAttack) out.push(qsTr("spell attack %1").arg(Store.signed(e.spellAttack)))
        if (e.spellDc) out.push(qsTr("spell DC %1").arg(Store.signed(e.spellDc)))
        if (e.unarmoredAc) out.push(qsTr("AC %1 without armor").arg(Store.signed(e.unarmoredAc)))
        for (var k in e.score || {}) out.push(k.toUpperCase() + " " + e.score[k])
        return out.join(", ")
    }
    function addMagic() {
        var items = (Store.ruleLists.magicItems || []).map(function(m) {
            return { key: m.name, title: m.name,
                     detail: [page.effectText(m.effect), m.attunement ? qsTr("needs attunement") : ""].filter(function(x) { return !!x }).join(" · ") }
        })
        pick(qsTr("Magic item"), items, function(it) { page.edit("add_equipment", [{ kind: "magic", name: it.key }]) })
    }
    function findMagic() {
        var p = pageStack.push(Qt.resolvedUrl("PickPage.qml"), { title: qsTr("Magic items from the wikis"), catalog: "items",
                                                                 rules: page.is2024 ? "2024" : "2014" })
        p.picked.connect(function(it) {
            var entry = it.entry
            Store.py.call("sailsheet.sheet", ["entry", entry.ref, "--rules", page.is2024 ? "2024" : "2014", "--from", entry.from, "--kind", "items"], function(r) {
                if (r && r.ok && r.entry) page.edit("add_equipment", [{ kind: "magic", name: r.entry.name || entry.name, wiki: r.entry }])
                else page.edit("add_equipment", [{ kind: "magic", name: entry.name }])
            })
        })
    }
    function addGear() {
        var items = (Store.ruleLists.gear || []).map(function(g) {
            return { key: g.name, title: g.name, detail: g.weight ? qsTr("%1 lb.").arg(g.weight) : "" }
        })
        pick(qsTr("Gear"), items, function(it) { page.edit("add_equipment", [{ kind: "item", name: it.key, qty: 1 }]) })
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            MenuItem { text: qsTr("Gear from the list"); onClicked: page.addGear() }
            MenuItem { text: qsTr("Magic item from the wikis"); onClicked: page.findMagic() }
            MenuItem { text: qsTr("Add magic item"); onClicked: page.addMagic() }
            MenuItem { text: qsTr("Add a shield"); visible: !page.e.shield; onClicked: page.edit("add_equipment", [{ kind: "shield" }]) }
            MenuItem { text: page.e.armor ? qsTr("Other armor") : qsTr("Add armor"); onClicked: page.addArmor() }
            MenuItem { text: qsTr("A weapon of your own"); onClicked: pageStack.push(weaponDialog) }
            MenuItem { text: qsTr("Add weapon"); onClicked: page.addWeapon() }
        }

        Column {
            id: column
            width: parent.width

            PageHeader {
                title: qsTr("Equipment")
                description: page.c ? page.c.name : ""
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: page.d.ac !== undefined
                wrapMode: Text.Wrap
                color: Theme.highlightColor
                text: page.d.ac !== undefined ? page.acText() : ""
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: page.d.capacity !== undefined
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
                text: qsTr("Carrying %1 of %2 lb.").arg(page.d.weightCarried).arg(page.d.capacity)
            }
            Repeater {
                model: page.d.warnings || []
                Label {
                    x: Theme.horizontalPageMargin
                    width: column.width - 2 * x
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.errorColor
                    text: page.warningText(modelData)
                    visible: text !== ""
                }
            }

            // ---- Coins

            SectionHeader { text: qsTr("Coins") }
            Row {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                Repeater {
                    model: Eq.COINS
                    TextField {
                        width: parent.width / 5
                        label: modelData
                        text: String(page.coins[modelData])
                        horizontalAlignment: TextInput.AlignHCenter
                        inputMethodHints: Qt.ImhDigitsOnly
                        validator: IntValidator { bottom: 0; top: 10000000 }
                        EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                        EnterKey.onClicked: focus = false
                        onActiveFocusChanged: {
                            if (!activeFocus && Number(text) !== page.coins[modelData])
                                page.set(Eq.setCoin(page.e, modelData, text))
                        }
                    }
                }
            }

            // ---- Armor and shield

            SectionHeader { text: qsTr("Armor · tap for more") }
            Repeater {
                model: ["armor", "shield"]
                ListItem {
                    id: wornItem
                    readonly property string kind: modelData
                    readonly property var worn: page.e[kind]
                    width: column.width
                    visible: kind === "armor" || !!worn
                    contentHeight: Theme.itemSizeSmall
                    onClicked: worn ? openMenu() : page.addArmor()
                    menu: ContextMenu {
                        MenuItem { text: qsTr("Magic +1"); onClicked: page.edit("change_equipment", [wornItem.kind, 0, "magic", 1]) }
                        MenuItem { text: qsTr("Magic −1"); visible: !!wornItem.worn && wornItem.worn.magic > 0; onClicked: page.edit("change_equipment", [wornItem.kind, 0, "magic", -1]) }
                        MenuItem { text: wornItem.kind === "armor" ? qsTr("Take off") : qsTr("Put away"); onClicked: page.edit("change_equipment", [wornItem.kind, 0, "remove"]) }
                    }
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        anchors.verticalCenter: parent.verticalCenter
                        truncationMode: TruncationMode.Fade
                        color: wornItem.worn ? (wornItem.highlighted ? Theme.highlightColor : Theme.primaryColor) : Theme.secondaryColor
                        text: wornItem.kind === "shield" ? qsTr("Shield") + Eq.magicSuffix(wornItem.worn ? wornItem.worn.magic : 0)
                              : wornItem.worn && wornItem.worn.name ? wornItem.worn.name + Eq.magicSuffix(wornItem.worn.magic) : qsTr("No armor · tap to put some on")
                    }
                }
            }

            // ---- Weapons

            SectionHeader { text: qsTr("Weapons · tap for more") }
            Repeater {
                model: Eq.list(page.e, "weapons")
                ListItem {
                    id: weaponItem
                    readonly property int at: index
                    readonly property var attack: page.attackOf(index)
                    width: column.width
                    contentHeight: weaponText.height + 2 * Theme.paddingSmall
                    onClicked: openMenu()
                    menu: ContextMenu {
                        MenuItem { text: qsTr("Another one"); visible: !modelData.custom && !modelData.magic; onClicked: page.edit("add_equipment", [{ kind: "weapon", name: modelData.name }]) }
                        MenuItem { text: qsTr("Magic +1"); onClicked: page.edit("change_equipment", ["weapon", weaponItem.at, "magic", 1]) }
                        MenuItem { text: qsTr("Magic −1"); visible: modelData.magic > 0; onClicked: page.edit("change_equipment", ["weapon", weaponItem.at, "magic", -1]) }
                        MenuItem {
                            text: weaponItem.attack && weaponItem.attack.proficient ? qsTr("Not proficient") : qsTr("Proficient")
                            onClicked: page.edit("change_equipment", ["weapon", weaponItem.at, "proficient"])
                        }
                        MenuItem {
                            visible: page.is2024
                            text: page.masteredWeapon(modelData.name) ? qsTr("Stop mastering it") : qsTr("Master it")
                            onClicked: page.edit("change_equipment", ["weapon", weaponItem.at, "mastery"])
                        }
                        MenuItem { text: modelData.qty > 1 ? qsTr("Remove one") : qsTr("Remove"); onClicked: page.edit("change_equipment", ["weapon", weaponItem.at, "remove"]) }
                    }
                    Column {
                        id: weaponText
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        anchors.verticalCenter: parent.verticalCenter
                        Label {
                            width: parent.width
                            truncationMode: TruncationMode.Fade
                            color: weaponItem.highlighted ? Theme.highlightColor : Theme.primaryColor
                            text: modelData.name + Eq.magicSuffix(modelData.magic) + (modelData.qty > 1 ? "  × " + modelData.qty : "")
                        }
                        Label {
                            width: parent.width
                            wrapMode: Text.Wrap
                            visible: text !== ""
                            font.pixelSize: Theme.fontSizeExtraSmall
                            color: Theme.secondaryColor
                            text: weaponItem.attack ? [weaponItem.attack.bonus + "  " + weaponItem.attack.damage,
                                                       weaponItem.attack.proficient ? "" : qsTr("not proficient"),
                                                       weaponItem.attack.notes].filter(function(x) { return !!x }).join(" · ") : ""
                        }
                    }
                }
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: (page.d.masteredNotCarried || []).length > 0
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: qsTr("Mastered, not carried: %1").arg((page.d.masteredNotCarried || []).map(function(m) { return m.name + " (" + m.mastery + ")" }).join(", "))
            }

            // ---- Magic items

            SectionHeader {
                text: qsTr("Magic items · tap to attune (%1 of 3)").arg(Eq.attunedCount(page.e))
                visible: Eq.list(page.e, "magic").length > 0
            }
            Repeater {
                model: Eq.list(page.e, "magic")
                ListItem {
                    id: magicItem
                    readonly property int at: index
                    width: column.width
                    contentHeight: magicText.height + 2 * Theme.paddingSmall
                    onClicked: page.edit("change_equipment", ["magic", magicItem.at, "attune"])
                    menu: ContextMenu {
                        MenuItem { text: modelData.attuned ? qsTr("End attunement") : qsTr("Attune"); onClicked: page.edit("change_equipment", ["magic", magicItem.at, "attune"]) }
                        MenuItem { text: qsTr("Remove"); onClicked: magicItem.remorseAction(qsTr("Removing"), function() { page.edit("change_equipment", ["magic", magicItem.at, "remove"]) }) }
                    }
                    Column {
                        id: magicText
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        anchors.verticalCenter: parent.verticalCenter
                        Label {
                            width: parent.width
                            truncationMode: TruncationMode.Fade
                            color: modelData.attuned ? Theme.highlightColor : Theme.primaryColor
                            text: (modelData.attuned ? "◆ " : "") + modelData.name
                        }
                        Label {
                            width: parent.width
                            wrapMode: Text.Wrap
                            visible: text !== ""
                            font.pixelSize: Theme.fontSizeExtraSmall
                            color: Theme.secondaryColor
                            text: [modelData.attuned ? qsTr("attuned") : "", modelData.rarity || "",
                                   modelData.attunement ? qsTr("needs attunement") : "", page.effectText(modelData.effect)]
                                  .filter(function(t) { return !!t }).join(" · ")
                        }
                    }
                }
            }

            // ---- Gear

            SectionHeader { text: qsTr("Gear · %1 lb.").arg(Eq.gearWeight(page.e)) }
            Repeater {
                model: Eq.list(page.e, "items")
                ListItem {
                    id: item
                    width: column.width
                    contentHeight: Theme.itemSizeSmall
                    property int at: index
                    menu: ContextMenu {
                        MenuItem { text: qsTr("One more"); onClicked: page.set(Eq.changeQty(page.e, item.at, 1)) }
                        MenuItem { text: qsTr("One less"); onClicked: page.set(Eq.changeQty(page.e, item.at, -1)) }
                        MenuItem {
                            text: qsTr("Remove")
                            onClicked: {
                                var at = item.at, qty = modelData.qty || 1
                                item.remorseAction(qsTr("Removing"), function() { page.set(Eq.changeQty(page.e, at, -qty)) })
                            }
                        }
                    }
                    onClicked: openMenu()
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width * 0.7 - x
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.name
                        truncationMode: TruncationMode.Fade
                    }
                    Label {
                        anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                        text: (modelData.qty > 1 ? "× " + modelData.qty : "")
                              + (modelData.weight > 0 ? "  " + qsTr("%1 lb.").arg(modelData.weight) : "")
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.secondaryColor
                    }
                }
            }
            TextField {
                id: newItem
                width: parent.width
                placeholderText: qsTr("Add gear")
                label: qsTr("Something carried")
                EnterKey.iconSource: "image://theme/icon-m-add"
                EnterKey.onClicked: {
                    if (text.trim() === "") return
                    page.edit("add_equipment", [{ kind: "item", name: text, qty: 1 }])
                    text = ""
                }
            }

            // ---- The table's choice

            TextSwitch {
                automaticCheck: false
                checked: page.e.countAmmo === true
                text: qsTr("Count ammunition")
                description: qsTr("Firing uses arrows, bolts and bullets; many tables leave this out. Reloading is counted either way.")
                onClicked: page.set(Eq.setCountAmmo(page.e, !checked))
            }
        }

        VerticalScrollDecorator {}
    }

    Component {
        id: weaponDialog
        Dialog {
            id: dialog
            canAccept: nameField.text.trim() !== "" && /^(\d{1,2}d\d{1,3}|\d{1,3})$/i.test(damageField.text.trim())
            property bool ranged: false
            property bool simple: false
            onAccepted: page.edit("add_equipment", [{ kind: "weapon", name: nameField.text, custom: {
                damage: damageField.text, type: typeField.text, ranged: ranged, category: simple ? "simple" : "martial",
                properties: propsField.text.split(",").map(function(p) { return p.trim() }).filter(function(p) { return p !== "" }) } }])
            SilicaFlickable {
                anchors.fill: parent
                contentHeight: dialogColumn.height
                Column {
                    id: dialogColumn
                    width: parent.width
                    DialogHeader { title: qsTr("A weapon of your own") }
                    TextField { id: nameField; width: parent.width; label: qsTr("Name"); placeholderText: label }
                    TextField { id: damageField; width: parent.width; label: qsTr("Damage, like 1d8"); placeholderText: label }
                    TextField { id: typeField; width: parent.width; label: qsTr("Damage type, like slashing"); placeholderText: label }
                    TextField { id: propsField; width: parent.width; label: qsTr("Properties, like finesse, light"); placeholderText: label }
                    TextSwitch { text: qsTr("Ranged"); checked: dialog.ranged; automaticCheck: false; onClicked: dialog.ranged = !dialog.ranged }
                    TextSwitch { text: qsTr("A simple weapon"); description: qsTr("Otherwise martial"); checked: dialog.simple; automaticCheck: false; onClicked: dialog.simple = !dialog.simple }
                }
            }
        }
    }
}
