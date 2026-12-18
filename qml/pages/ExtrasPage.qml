import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

// What a player adds by hand beyond the rules, as on the Omasheet app's
// Bonuses and traits: bonuses from homebrew and items, fighting styles,
// feats, proficiencies, traits of their own and resources of their own.
// Every number they change is worked out again by the app's rules.
Page {
    id: page
    property string characterId: ""
    property var c: Store.character(characterId)
    property var raw: c ? Store.rawOf(characterId) : null
    property var d: ({})
    readonly property var extras: raw && raw.extras || ({})
    readonly property var bonuses: extras.bonuses || ({})
    readonly property bool sheet: !!c && c.pdf !== ""
    readonly property var abilityKeys: ["str", "dex", "con", "int", "wis", "cha"]
    readonly property var skillKeys: ["acrobatics", "animalHandling", "arcana", "athletics", "deception", "history", "insight",
                                      "intimidation", "investigation", "medicine", "nature", "perception", "performance",
                                      "persuasion", "religion", "sleightOfHand", "stealth", "survival"]

    function refresh() { if (c) { raw = Store.rawOf(characterId); Store.derive(characterId, function(x) { page.d = x }) } }
    onCChanged: refresh()
    Component.onCompleted: refresh()

    function edit(action, args, then) {
        Store.edit(characterId, action, args, function(error) {
            if (error === "exists") Store.notify(qsTr("Already there"), "")
            else if (error === "full") Store.notify(qsTr("No room for more"), "")
            else if (error === "max") Store.notify(qsTr("How many uses? 1 to 99"), "")
            refresh()
            if (then) then(error)
        })
    }

    function abilityName(a) {
        return { str: qsTr("Strength"), dex: qsTr("Dexterity"), con: qsTr("Constitution"),
                 "int": qsTr("Intelligence"), wis: qsTr("Wisdom"), cha: qsTr("Charisma") }[a] || a
    }
    function skillName(key) {
        return String(key).replace(/([A-Z])/g, " $1").replace(/^./, function(ch) { return ch.toUpperCase() })
    }
    function profText(p) {
        var name = p.type === "skill" || p.type === "expertise" ? skillName(p.name) : p.type === "save" ? abilityName(p.name) : p.name
        var kind = { skill: qsTr("Skill"), expertise: qsTr("Expertise"), save: qsTr("Saving throw"), armor: qsTr("Armor"),
                     weapon: qsTr("Weapon"), tool: qsTr("Tool"), language: qsTr("Language") }[p.type] || p.type
        return kind + ": " + name
    }
    function bonusValue(key) {
        if (key === "ac") return raw && raw.equipment ? raw.equipment.acBonus || 0 : 0
        if (key === "hp") return c && c.hp ? c.hp.max : 0
        return bonuses[key] || 0
    }
    function feats() {
        var out = []
        var own = raw && raw.feats || []
        for (var i = 0; i < own.length; i++) out.push(typeof own[i] === "string" ? own[i] : own[i] && own[i].name || "")
        var built = raw && raw.build && raw.build.feats || []
        for (var j = 0; j < built.length; j++) out.push(String(built[j]))
        return out
    }
    function traitName(t) { return typeof t === "string" ? t : t && t.name || "" }

    function addFeat() {
        var rules = c && c.rules === "2024" ? "2024" : "2014"
        var items = (Store.ruleLists.feats || []).filter(function(f) { return !f.rules || f.rules === rules }).map(function(f) {
            return { key: f.name, title: f.name, detail: "" }
        })
        items.push({ key: "", title: qsTr("Another feat…"), detail: qsTr("Type its name") })
        var p = pageStack.push(Qt.resolvedUrl("PickPage.qml"), { title: qsTr("Feat"), items: items })
        p.picked.connect(function(it) {
            if (it.key === "") pageStack.push(nameDialog, { title: qsTr("Feat"), kind: "feat" })
            else if (it.key === "Resilient") pageStack.push(resilientDialog)
            else page.edit("add_extra", [{ kind: "feat", name: it.key }])
        })
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            MenuItem { text: qsTr("Add a resource"); onClicked: pageStack.push(resourceDialog) }
            MenuItem { text: qsTr("Add a trait"); onClicked: pageStack.push(traitDialog, { index: -1 }) }
            MenuItem { text: qsTr("Add a proficiency"); onClicked: pageStack.push(profDialog) }
            MenuItem { text: qsTr("Add a feat"); onClicked: page.addFeat() }
        }

        Column {
            id: column
            width: parent.width

            PageHeader { title: qsTr("Bonuses and traits"); description: page.c ? page.c.name : "" }

            // ---- bonuses

            SectionHeader { text: qsTr("Bonuses") }
            Repeater {
                model: [{ key: "ac", name: qsTr("Armor Class") }, { key: "hp", name: qsTr("Hit point maximum") },
                        { key: "initiative", name: qsTr("Initiative") }, { key: "speed", name: qsTr("Speed (feet)") },
                        { key: "attack", name: qsTr("Attack rolls") }, { key: "damage", name: qsTr("Damage") },
                        { key: "saves", name: qsTr("Saving throws") }, { key: "spellDc", name: qsTr("Spell save DC") },
                        { key: "spellAttack", name: qsTr("Spell attack") }, { key: "passive", name: qsTr("Passive Perception") }]
                Item {
                    id: bonusRow
                    width: column.width
                    height: Theme.itemSizeSmall
                    visible: modelData.key !== "hp" || !page.sheet
                    Label {
                        x: Theme.horizontalPageMargin
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - x - minus.width * 2 - valueLabel.width - Theme.horizontalPageMargin
                        truncationMode: TruncationMode.Fade
                        text: modelData.name
                    }
                    Label {
                        id: valueLabel
                        anchors.right: minus.left
                        anchors.rightMargin: Theme.paddingMedium
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.highlightColor
                        text: modelData.key === "hp" ? String(page.bonusValue("hp")) : Store.signed(page.bonusValue(modelData.key))
                    }
                    IconButton {
                        id: minus
                        anchors.right: plus.left
                        anchors.verticalCenter: parent.verticalCenter
                        icon.source: "image://theme/icon-m-remove"
                        onClicked: page.edit("change_bonus", [modelData.key, -1])
                    }
                    IconButton {
                        id: plus
                        anchors.right: parent.right
                        anchors.rightMargin: Theme.horizontalPageMargin
                        anchors.verticalCenter: parent.verticalCenter
                        icon.source: "image://theme/icon-m-add"
                        onClicked: page.edit("change_bonus", [modelData.key, 1])
                    }
                }
            }

            // ---- fighting styles

            SectionHeader {
                text: page.d.styleCount ? qsTr("Fighting styles · %1 of %2").arg((page.d.styles || []).length).arg(page.d.styleCount) : qsTr("Fighting styles")
                visible: styleRepeater.count > 0
            }
            Repeater {
                id: styleRepeater
                model: {
                    var out = (page.d.styleOptions || []).slice()
                    var have = page.d.styles || []
                    for (var i = 0; i < have.length; i++) if (out.indexOf(have[i].name) < 0) out.push(have[i].name)
                    return out
                }
                TextSwitch {
                    readonly property var style: {
                        var have = page.d.styles || []
                        for (var i = 0; i < have.length; i++) if (have[i].name === modelData) return have[i]
                        return null
                    }
                    text: modelData
                    description: {
                        var all = Store.ruleLists.styles || []
                        for (var i = 0; i < all.length; i++)
                            if (all[i].name === modelData) return page.c && page.c.rules === "2024" && all[i].text2024 ? all[i].text2024 : all[i].text || ""
                        return ""
                    }
                    checked: !!style
                    enabled: !style || !style.sheet
                    automaticCheck: false
                    onClicked: page.edit("toggle_style", [modelData])
                }
            }

            // ---- feats

            SectionHeader { text: qsTr("Feats") }
            Repeater {
                model: page.feats()
                ListItem {
                    id: featItem
                    readonly property int at: index
                    width: column.width
                    contentHeight: Theme.itemSizeSmall
                    onClicked: openMenu()
                    menu: ContextMenu {
                        MenuItem { text: qsTr("Remove"); onClicked: featItem.remorseAction(qsTr("Removing"), function() { page.edit("remove_extra", ["feat", featItem.at]) }) }
                    }
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        anchors.verticalCenter: parent.verticalCenter
                        truncationMode: TruncationMode.Fade
                        text: modelData
                    }
                }
            }
            Label {
                x: Theme.horizontalPageMargin
                visible: page.feats().length === 0
                text: qsTr("None · pull down to add one")
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeSmall
            }

            // ---- proficiencies

            SectionHeader { text: qsTr("Proficiencies added here") }
            Repeater {
                model: page.extras.profs || []
                ListItem {
                    id: profItem
                    readonly property int at: index
                    width: column.width
                    contentHeight: Theme.itemSizeSmall
                    onClicked: openMenu()
                    menu: ContextMenu {
                        MenuItem { text: qsTr("Remove"); onClicked: page.edit("remove_extra", ["prof", profItem.at]) }
                    }
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        anchors.verticalCenter: parent.verticalCenter
                        truncationMode: TruncationMode.Fade
                        text: page.profText(modelData)
                    }
                }
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: (page.extras.profs || []).length === 0
                wrapMode: Text.Wrap
                text: page.sheet ? qsTr("None. A sheet's own proficiencies are on the sheet; ones added here count beside them.")
                                 : qsTr("None · pull down to add one")
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeSmall
            }

            // ---- traits

            SectionHeader { text: qsTr("Traits of your own") }
            Repeater {
                model: page.extras.traits || []
                ListItem {
                    id: traitItem
                    readonly property int at: index
                    width: column.width
                    contentHeight: traitText.height + 2 * Theme.paddingSmall
                    onClicked: pageStack.push(traitDialog, { index: traitItem.at, start: typeof modelData === "string" ? { name: modelData } : modelData })
                    menu: ContextMenu {
                        MenuItem { text: qsTr("Remove"); onClicked: traitItem.remorseAction(qsTr("Removing"), function() { page.edit("remove_extra", ["trait", traitItem.at]) }) }
                    }
                    Column {
                        id: traitText
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        anchors.verticalCenter: parent.verticalCenter
                        Label {
                            width: parent.width
                            wrapMode: Text.Wrap
                            text: page.traitName(modelData) + (modelData.uses ? " (" + modelData.uses + ")" : "")
                            color: traitItem.highlighted ? Theme.highlightColor : Theme.primaryColor
                        }
                        Label {
                            width: parent.width
                            wrapMode: Text.Wrap
                            visible: !!modelData.text
                            text: modelData.text || ""
                            textFormat: Text.PlainText
                            maximumLineCount: 3
                            elide: Text.ElideRight
                            font.pixelSize: Theme.fontSizeExtraSmall
                            color: Theme.secondaryColor
                        }
                    }
                }
            }

            // ---- resources

            SectionHeader { text: qsTr("Resources of your own"); visible: ((page.extras.table || {}).custom || []).length > 0 }
            Repeater {
                model: (page.extras.table || {}).custom || []
                ListItem {
                    id: resourceItem
                    width: column.width
                    contentHeight: Theme.itemSizeSmall
                    onClicked: openMenu()
                    menu: ContextMenu {
                        MenuItem { text: qsTr("Remove"); onClicked: page.edit("remove_resource", [modelData.name]) }
                    }
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        anchors.verticalCenter: parent.verticalCenter
                        truncationMode: TruncationMode.Fade
                        text: modelData.name + (modelData.max ? " · " + qsTr("%1 uses").arg(modelData.max) : " · " + qsTr("by the rules"))
                    }
                }
            }
        }

        VerticalScrollDecorator {}
    }

    // ---- dialogs

    Component {
        id: nameDialog
        Dialog {
            id: named
            property string title
            property string kind
            canAccept: field.text.trim() !== ""
            onAccepted: page.edit("add_extra", [{ kind: kind, name: field.text }])
            Column {
                width: parent.width
                DialogHeader { title: named.title }
                TextField { id: field; width: parent.width; label: qsTr("Name"); placeholderText: label; focus: true }
            }
        }
    }

    Component {
        id: resilientDialog
        Dialog {
            id: resilient
            property string ability: "con"
            onAccepted: page.edit("add_extra", [{ kind: "feat", name: "Resilient (" + page.abilityName(ability) + ")" }])
            Column {
                width: parent.width
                DialogHeader { title: qsTr("Resilient") }
                ComboBox {
                    width: parent.width
                    label: qsTr("Saving throw")
                    currentIndex: page.abilityKeys.indexOf(resilient.ability)
                    menu: ContextMenu {
                        Repeater {
                            model: page.abilityKeys
                            MenuItem { text: page.abilityName(modelData); onClicked: resilient.ability = modelData }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: profDialog
        Dialog {
            id: prof
            property string kind: "skill"
            property string choice: "acrobatics"
            readonly property var choices: kind === "skill" || kind === "expertise" ? page.skillKeys
                                          : kind === "save" ? page.abilityKeys
                                          : kind === "armor" ? ["light", "medium", "heavy", "shields"] : []
            canAccept: choices.length > 0 ? choices.indexOf(choice) >= 0 : typed.text.trim() !== ""
            onKindChanged: if (choices.length) choice = choices[0]
            onAccepted: page.edit("add_extra", [{ kind: kind, name: choices.length ? choice : typed.text }])
            Column {
                width: parent.width
                DialogHeader { title: qsTr("Proficiency") }
                ComboBox {
                    width: parent.width
                    label: qsTr("Kind")
                    currentIndex: ["skill", "expertise", "save", "armor", "weapon", "tool", "language"].indexOf(prof.kind)
                    menu: ContextMenu {
                        MenuItem { text: qsTr("Skill"); onClicked: prof.kind = "skill" }
                        MenuItem { text: qsTr("Expertise"); onClicked: prof.kind = "expertise" }
                        MenuItem { text: qsTr("Saving throw"); onClicked: prof.kind = "save" }
                        MenuItem { text: qsTr("Armor"); onClicked: prof.kind = "armor" }
                        MenuItem { text: qsTr("Weapon"); onClicked: prof.kind = "weapon" }
                        MenuItem { text: qsTr("Tool"); onClicked: prof.kind = "tool" }
                        MenuItem { text: qsTr("Language"); onClicked: prof.kind = "language" }
                    }
                }
                ComboBox {
                    width: parent.width
                    visible: prof.choices.length > 0
                    label: qsTr("Which")
                    currentIndex: prof.choices.indexOf(prof.choice)
                    menu: ContextMenu {
                        Repeater {
                            model: prof.choices
                            MenuItem {
                                text: prof.kind === "save" ? page.abilityName(modelData) : prof.kind === "armor" ? modelData : page.skillName(modelData)
                                onClicked: prof.choice = modelData
                            }
                        }
                    }
                }
                TextField {
                    id: typed
                    width: parent.width
                    visible: prof.choices.length === 0
                    label: prof.kind === "weapon" ? qsTr("Weapon, like Longbow or martial") : prof.kind === "tool" ? qsTr("Tool, like Thieves' Tools") : qsTr("Language, like Elvish")
                    placeholderText: label
                }
            }
        }
    }

    Component {
        id: traitDialog
        Dialog {
            id: trait
            property int index: -1
            property var start: ({})
            canAccept: traitName.text.trim() !== ""
            onAccepted: page.edit("save_feature", [index, { name: traitName.text, uses: traitUses.text, text: traitBody.text }])
            SilicaFlickable {
                anchors.fill: parent
                contentHeight: traitColumn.height
                Column {
                    id: traitColumn
                    width: parent.width
                    DialogHeader { title: trait.index < 0 ? qsTr("New trait") : qsTr("Trait") }
                    TextField { id: traitName; width: parent.width; label: qsTr("Name"); placeholderText: label; text: trait.start.name || "" }
                    TextField { id: traitUses; width: parent.width; label: qsTr("Uses (optional), like 3 a day"); placeholderText: label; text: trait.start.uses || "" }
                    TextArea { id: traitBody; width: parent.width; label: qsTr("What it does"); placeholderText: label; text: trait.start.text || "" }
                }
            }
        }
    }

    Component {
        id: resourceDialog
        Dialog {
            id: resource
            property var known: ({})
            property string recharge: "long"
            canAccept: resName.text.trim() !== "" && (!!known.name || (parseInt(resMax.text, 10) >= 1 && parseInt(resMax.text, 10) <= 99))
            onAccepted: page.edit("add_resource", [resName.text, parseInt(resMax.text, 10) || 0, recharge])
            Column {
                width: parent.width
                DialogHeader { title: qsTr("Resource") }
                TextField {
                    id: resName
                    width: parent.width
                    label: qsTr("Name, like Luck or Rage")
                    placeholderText: label
                    onTextChanged: {
                        var asked = text
                        Store.py.call("rules.resource_for", [JSON.stringify(page.raw), asked], function(r) {
                            if (resName.text === asked) resource.known = r || {}
                        })
                    }
                }
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    visible: !!resource.known.name
                    wrapMode: Text.Wrap
                    color: Theme.secondaryHighlightColor
                    text: resource.known.name ? qsTr("%1 follows the rules: %2 uses at this level.").arg(resource.known.name).arg(resource.known.max) : ""
                }
                TextField {
                    id: resMax
                    width: parent.width
                    visible: !resource.known.name
                    label: qsTr("Uses")
                    placeholderText: label
                    inputMethodHints: Qt.ImhDigitsOnly
                }
                ComboBox {
                    width: parent.width
                    visible: !resource.known.name
                    label: qsTr("Comes back on")
                    currentIndex: ["long", "short", "shortOne"].indexOf(resource.recharge)
                    menu: ContextMenu {
                        MenuItem { text: qsTr("A long rest"); onClicked: resource.recharge = "long" }
                        MenuItem { text: qsTr("A short or long rest"); onClicked: resource.recharge = "short" }
                        MenuItem { text: qsTr("One on a short rest, all on a long"); onClicked: resource.recharge = "shortOne" }
                    }
                }
            }
        }
    }
}
