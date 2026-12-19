import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

// A new character, one step at a time, as the Omasheet app's character
// builder makes one: the basics, species, background, ability scores
// (standard array, point buy, or 4d6 rolled here), the increases, skills,
// a Fighter's fighting style, starting equipment, level-1 spells, and a
// look at the numbers before it's made. The rules are the app's own, in
// python/rules.py; the class's features and spells come from the wikis.
Page {
    id: page
    property var v: ({})
    readonly property var d: v.draft || ({})
    readonly property string stepName: v.stepName || ""
    readonly property var preview: v.preview || ({})
    property string fetchedFor: ""
    property bool fetching: false
    property bool planFailed: false
    property string failure: ""
    readonly property var abilityKeys: ["str", "dex", "con", "int", "wis", "cha"]

    function act(action, args, then) {
        Store.py.call("rules.build", [action].concat(args || []), function(view) {
            if (!view) return
            v = view
            if (!view.active && action === "back") { pageStack.pop(); return }
            fetchClass()
            if (then) then(view)
        })
    }
    function set(key, value) { act("set", [key, value]) }

    Component.onCompleted: Store.py.importModule("rules", function() { act("start") })

    // The class's level-1 features and slots, and its spell list, from the
    // wikis (sheet.py keeps them a month, so once is enough).
    function fetchClass() {
        var cls = d.className || ""
        var rules = d.rules || ""
        var key = cls ? cls + "|" + rules : ""
        if (!v.active || key === "" || key === fetchedFor) return
        fetchedFor = key
        fetching = true
        planFailed = false
        Store.py.call("sailsheet.sheet", ["plan", "-", "--class", cls, "--rules", rules, "--from", "0", "--to", "1"], function(r) {
            if (fetchedFor !== key) return
            if (!r || !r.ok || !r.plan) { fetching = false; planFailed = true; return }
            // The wiki unreachable: the plan has the class's numbers, not its features.
            planFailed = !!r.plan.wiki
            act("take_plan", [cls, rules, r.plan], function() {
                var list = r.plan.spellList || ""
                if (!list) { fetching = false; return }
                Store.py.call("sailsheet.sheet", ["spells", list, "--rules", rules], function(sp) {
                    if (fetchedFor !== key) return
                    fetching = false
                    if (sp && sp.ok) act("take_spells", [cls, rules, sp.spells || []])
                })
            })
        })
    }

    // A species or background of one's own, looked up by name; or one
    // picked from the wikis' lists, read from where it's listed.
    function lookUp(kind) {
        act("look_up", [kind], function(view) {
            if (!view.ask) return
            var asked = view.ask
            Store.py.call("sailsheet.sheet", [kind, asked], function(r) {
                act("take_entry", [kind, asked, r && r.ok ? r[kind] : null, r ? r.error || "" : "offline"])
            })
        })
    }
    function pickEntry(kind, entry) {
        act("pick_entry", [kind, entry], function(view) {
            if (!view.ask) return
            var asked = view.ask
            Store.py.call("sailsheet.sheet", ["entry", entry.ref, "--rules", d.rules, "--from", entry.from, "--kind", kind], function(r) {
                act("take_entry", [kind, asked, r && r.ok ? r.entry : null, r ? r.error || "" : "offline"])
            })
        })
    }

    function choose(title, items, then) {
        var p = pageStack.push(Qt.resolvedUrl("PickPage.qml"), { title: title, items: items })
        p.picked.connect(function(item) { then(item) })
        return p
    }
    function chooseClass() {
        choose(qsTr("Class"), (v.classes || []).map(function(c) {
            var bits = [qsTr("d%1 hit die").arg(c.hitDie)]
            if (c.spellcasting) bits.push(qsTr("casts with %1").arg(c.spellcasting.toUpperCase()))
            if (c.saves.length) bits.push(qsTr("saves %1").arg(c.saves.join(", ").toUpperCase()))
            return { key: c.name, title: c.name, detail: bits.join(" · ") }
        }), function(item) { set("className", item.key) })
    }
    function chooseListed(kind) {
        var list = kind === "species" ? v.species : v.backgrounds
        var items = (list || []).map(function(e) {
            return { key: e.name, title: e.name, detail: kind === "species" ? speciesLine(e) : backgroundLine(e) }
        })
        items.push({ key: "custom", title: kind === "species" ? qsTr("Another species…") : qsTr("Another background…"),
                     detail: qsTr("Your own, or one found on the D&D 5e Wiki") })
        choose(kind === "species" ? qsTr("Species") : qsTr("Background"), items, function(item) { set(kind, item.key) })
    }
    function chooseCatalog(kind) {
        var p = pageStack.push(Qt.resolvedUrl("PickPage.qml"),
                               { title: kind === "species" ? qsTr("Species from the wikis") : qsTr("Backgrounds from the wikis"),
                                 catalog: kind, rules: d.rules })
        p.picked.connect(function(item) { page.pickEntry(kind, item.entry) })
    }

    function create() {
        failure = ""
        var ids = Store.characters.map(function(c) { return c.id })
        Store.py.call("rules.create", [ids], function(text) {
            var id = text ? Store.addBuilt(text) : ""
            if (id === "") { failure = qsTr("The character couldn't be made: the list may be full (50 characters)."); return }
            pageStack.replace(Qt.resolvedUrl("CharacterPage.qml"), { characterId: id })
        })
    }

    // ---- words

    function abilityName(a) {
        return { str: qsTr("Strength"), dex: qsTr("Dexterity"), con: qsTr("Constitution"),
                 "int": qsTr("Intelligence"), wis: qsTr("Wisdom"), cha: qsTr("Charisma") }[a]
    }
    function skillName(key) {
        return String(key).replace(/([A-Z])/g, " $1").replace(/^./, function(ch) { return ch.toUpperCase() })
    }
    function signed(n) { return Store.signed(n) }
    function bonusText(bonus) {
        var out = []
        for (var k in bonus || {}) if (bonus[k]) out.push(signed(bonus[k]) + " " + k.toUpperCase())
        return out.join(", ")
    }
    function speciesLine(e) {
        var bits = [qsTr("%1 ft.").arg(e.speed || 30), e.size === "Large" ? qsTr("Large") : e.size === "Small" ? qsTr("Small") : qsTr("Medium")]
        if (bonusText(e.bonus)) bits.push(bonusText(e.bonus))
        return bits.join(" · ")
    }
    function backgroundLine(e) {
        var bits = []
        if (e.skills && e.skills.length) bits.push(e.skills.map(skillName).join(", "))
        if (e.feat) bits.push(e.feat)
        if (e.abilities && e.abilities.length) bits.push(e.abilities.join(", ").toUpperCase())
        return bits.join(" · ")
    }
    function stepTitle(name) {
        return { basics: qsTr("Basics"), species: qsTr("Species"), background: qsTr("Background"),
                 abilities: qsTr("Ability scores"), bonuses: qsTr("Ability increases"), skills: qsTr("Skills"),
                 style: qsTr("Fighting style"), equipment: qsTr("Starting equipment"), spells: qsTr("Spells"),
                 review: qsTr("Review") }[name] || ""
    }
    function lookupText(kind) {
        var state = (v.lookups || {})[kind] || ""
        if (state === "searching") return qsTr("Looking…")
        if (state === "missing") return kind === "species"
            ? qsTr("Not on the D&D 5e Wiki by that name. It can still be your own: add its traits on the Omasheet app once the character is made.")
            : qsTr("Not on the D&D 5e Wiki by that name. It can still be your own: pick two skills in the skills step.")
        if (state === "offline") return qsTr("The D&D 5e Wiki couldn't be reached. It can still be your own.")
        return ""
    }
    function bonusHint() {
        var rule = v.bonusRule || {}
        if (d.rules === "2024") return qsTr("Your background raises one of these by 2 and another by 1, or all three by 1.")
        if ((rule.patterns || []).length === 2) return qsTr("Raise one score by 2 and another by 1, or three scores by 1.")
        return qsTr("Your species adds 1 to two scores of your choice.")
    }
    function methodHint() {
        if (d.method === "pointbuy") return qsTr("27 points: a score costs more the higher it goes, from 8 to 15.")
        if (d.method === "manual") return qsTr("Rolled with your own dice? Type each score in (3 to 18), or set it with − and +.")
        if (d.method === "roll") return (d.rolled || []).length === 6
            ? qsTr("Rolled %1. − and + move each number to where you want it.").arg(d.rolled.join(", "))
              + " " + (v.rollsLeft > 1 ? qsTr("Rolling again replaces these for good: %1 rolls left.").arg(v.rollsLeft)
                       : v.rollsLeft === 1 ? qsTr("Rolling again replaces these for good: one roll left.")
                       : qsTr("That was the last roll: these stand."))
            : qsTr("Roll 4d6 rolls six times, keeping the highest three each time. You can roll up to three times; each roll replaces the one before.")
        return qsTr("15, 14, 13, 12, 10 and 8, one to each. − and + trade a score with its neighbour.")
    }
    function spellsShown() {
        var most = Math.max(1, (v.plan || {}).spellMax || 0)
        var q = spellSearch.toLowerCase()
        return (v.spells || []).filter(function(s) {
            return s.level <= most && (q === "" || String(s.name).toLowerCase().indexOf(q) >= 0)
        })
    }
    function chosenSpell(name) {
        var list = d.spells || []
        for (var i = 0; i < list.length; i++) if (list[i].name === name) return true
        return false
    }
    property string spellSearch: ""

    SilicaFlickable {
        id: flick
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            visible: page.v.active === true
            MenuItem { text: qsTr("Start again"); onClicked: { page.fetchedFor = ""; page.act("start") } }
        }

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingSmall

            PageHeader {
                title: page.stepName === "review" && page.d.name ? page.d.name : qsTr("New character")
                description: page.v.active ? qsTr("%1 · step %2 of %3").arg(page.stepTitle(page.stepName))
                                                 .arg(page.v.step + 1).arg((page.v.steps || []).length) : ""
            }

            // ---------------------------------------------------------- basics
            Column {
                width: parent.width
                visible: page.stepName === "basics"
                TextField {
                    width: parent.width
                    label: qsTr("Name")
                    placeholderText: qsTr("Name")
                    text: page.d.name || ""
                    onTextChanged: if (text !== (page.d.name || "")) page.set("name", text)
                    EnterKey.iconSource: "image://theme/icon-m-enter-close"
                    EnterKey.onClicked: focus = false
                }
                ComboBox {
                    width: parent.width
                    label: qsTr("Rules")
                    currentIndex: page.d.rules === "2014" ? 1 : 0
                    menu: ContextMenu {
                        MenuItem { text: qsTr("2024 rules"); onClicked: page.set("rules", "2024") }
                        MenuItem { text: qsTr("2014 rules"); onClicked: page.set("rules", "2014") }
                    }
                }
                ValueButton {
                    width: parent.width
                    label: qsTr("Class")
                    value: page.d.className || qsTr("Choose")
                    onClicked: page.chooseClass()
                }
                Slider {
                    id: levelSlider
                    width: parent.width
                    label: qsTr("Starting level")
                    minimumValue: 1
                    maximumValue: 20
                    stepSize: 1
                    value: page.d.startLevel || 1
                    valueText: String(value)
                    onReleased: page.set("startLevel", Math.round(value))
                }
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    visible: (page.d.startLevel || 1) > 1
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: qsTr("Made at level 1, then levelled up one level at a time, where each level's class can be another: that's multiclassing.")
                }
                TextSwitch {
                    text: qsTr("Milestones")
                    description: qsTr("Levels come when the table says, not by experience points")
                    checked: page.d.milestone === true
                    automaticCheck: false
                    onClicked: page.set("milestone", !checked)
                }
                TextField {
                    width: parent.width
                    label: qsTr("Player (optional)")
                    placeholderText: label
                    text: page.d.player || ""
                    onTextChanged: if (text !== (page.d.player || "")) page.set("player", text)
                }
                TextField {
                    width: parent.width
                    label: qsTr("Alignment (optional)")
                    placeholderText: label
                    text: page.d.alignment || ""
                    onTextChanged: if (text !== (page.d.alignment || "")) page.set("alignment", text)
                }
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    visible: page.fetching || page.planFailed
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: page.fetching ? qsTr("Reading the class from the wiki…")
                                        : qsTr("The wiki couldn't be reached: the class's features and spells are left out, and can be added on the Omasheet app.")
                }
            }

            // ---------------------------------------------------------- species and background
            Repeater {
                model: ["species", "background"]
                Column {
                    id: entryStep
                    readonly property string kind: modelData
                    readonly property var entry: kind === "species" ? page.v.speciesData || ({}) : page.v.backgroundData || ({})
                    readonly property bool custom: page.d[kind] === "custom"
                    width: column.width
                    visible: page.stepName === kind

                    ValueButton {
                        width: parent.width
                        label: entryStep.kind === "species" ? qsTr("Species") : qsTr("Background")
                        value: entryStep.custom ? qsTr("Your own") : page.d[entryStep.kind] || qsTr("Choose")
                        onClicked: page.chooseListed(entryStep.kind)
                    }
                    BackgroundItem {
                        id: catalogButton
                        width: parent.width
                        onClicked: page.chooseCatalog(entryStep.kind)
                        Label {
                            x: Theme.horizontalPageMargin
                            width: catalogButton.width - 2 * x
                            anchors.verticalCenter: parent.verticalCenter
                            text: qsTr("Find one on the wikis and Open5e")
                            color: catalogButton.highlighted ? Theme.highlightColor : Theme.primaryColor
                        }
                    }
                    TextField {
                        width: parent.width
                        visible: entryStep.custom
                        label: entryStep.kind === "species" ? qsTr("Its name, like Giff") : qsTr("Its name, like Haunted One")
                        placeholderText: label
                        text: page.d[entryStep.kind + "Name"] || ""
                        onTextChanged: if (text !== (page.d[entryStep.kind + "Name"] || "")) page.set(entryStep.kind + "Name", text)
                        EnterKey.iconSource: "image://theme/icon-m-search"
                        EnterKey.onClicked: { focus = false; page.lookUp(entryStep.kind) }
                    }
                    Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: entryStep.custom && !page.d[entryStep.kind + "Ref"]
                        enabled: (page.d[entryStep.kind + "Name"] || "").trim() !== "" && (page.v.lookups || {})[entryStep.kind] !== "searching"
                        text: qsTr("Look it up")
                        onClicked: page.lookUp(entryStep.kind)
                    }
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        text: page.lookupText(entryStep.kind)
                        visible: text !== ""
                        wrapMode: Text.Wrap
                        color: Theme.secondaryHighlightColor
                    }
                    Label {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        wrapMode: Text.Wrap
                        textFormat: Text.PlainText
                        visible: text !== ""
                        text: {
                            var e = entryStep.entry
                            if (!e || !e.name && !e.skills && !e.traits) return ""
                            var lines = []
                            if (entryStep.kind === "species") {
                                lines.push(page.speciesLine(e))
                                if (e.skills && e.skills.length) lines.push(qsTr("Skills: %1").arg(e.skills.map(page.skillName).join(", ")))
                                if ((e.weapons || []).length || (e.armor || []).length)
                                    lines.push(qsTr("Trained with: %1").arg((e.armor || []).concat(e.weapons || []).join(", ")))
                                if (e.traits && e.traits.length) lines.push(e.traits.join(", "))
                            } else {
                                if (e.skills && e.skills.length) lines.push(qsTr("Skills: %1").arg(e.skills.map(page.skillName).join(", ")))
                                else lines.push(qsTr("Skills: two of your choice, in the skills step"))
                                if (e.tool) lines.push(qsTr("Tools: %1").arg(e.tool))
                                if (e.languages) lines.push(qsTr("Languages: %1").arg(e.languages))
                                if (e.feat) lines.push(qsTr("Origin feat: %1").arg(e.feat))
                                if (e.abilities && e.abilities.length) lines.push(qsTr("Increases: %1").arg(e.abilities.join(", ").toUpperCase()))
                            }
                            return lines.join("\n")
                        }
                    }
                }
            }

            // ---------------------------------------------------------- ability scores
            Column {
                width: parent.width
                visible: page.stepName === "abilities" || page.stepName === "bonuses"
                readonly property bool bonuses: page.stepName === "bonuses"

                ComboBox {
                    width: parent.width
                    visible: page.stepName === "abilities"
                    label: qsTr("Method")
                    currentIndex: ["array", "pointbuy", "roll", "manual"].indexOf(page.d.method || "array")
                    menu: ContextMenu {
                        MenuItem { text: qsTr("Standard array"); onClicked: page.set("method", "array") }
                        MenuItem { text: qsTr("Point buy"); onClicked: page.set("method", "pointbuy") }
                        MenuItem { text: qsTr("Roll 4d6"); onClicked: page.set("method", "roll") }
                        MenuItem { text: qsTr("Your own rolls"); onClicked: page.set("method", "manual") }
                    }
                }
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryHighlightColor
                    text: page.stepName === "bonuses" ? page.bonusHint() : page.methodHint()
                }
                Button {
                    readonly property bool again: (page.d.rolled || []).length === 6
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: page.stepName === "abilities" && page.d.method === "roll" && page.v.rollsLeft > 0
                    text: again ? qsTr("Roll again") : qsTr("Roll 4d6")
                    // A new roll throws the last one away: a moment to change one's mind.
                    onClicked: again ? rerollRemorse.execute(qsTr("Rolling again"), function() { page.act("roll") })
                                     : page.act("roll")
                }
                RemorsePopup { id: rerollRemorse }
                Label {
                    x: Theme.horizontalPageMargin
                    visible: page.stepName === "abilities" && page.d.method === "pointbuy"
                    text: qsTr("%1 points left").arg(page.v.pointsLeft || 0)
                    color: Theme.highlightColor
                }
                Repeater {
                    model: page.abilityKeys
                    Item {
                        id: abilityRow
                        readonly property var score: (page.v.scores || {})[modelData] || ({})
                        readonly property bool bonusStep: page.stepName === "bonuses"
                        readonly property bool open: !bonusStep || ((page.v.bonusRule || {}).allowed || []).indexOf(modelData) >= 0
                        readonly property bool typedIn: !bonusStep && page.d.method === "manual"
                        function typeIn(text) {
                            if (text !== "" && Number(text) !== score.base) page.act("set_score", [modelData, text])
                        }
                        width: column.width
                        height: Theme.itemSizeSmall
                        Label {
                            x: Theme.horizontalPageMargin
                            anchors.verticalCenter: parent.verticalCenter
                            text: page.abilityName(modelData)
                            color: abilityRow.open ? Theme.primaryColor : Theme.secondaryColor
                        }
                        // Scores from the table's own dice are typed in.
                        TextField {
                            id: typed
                            visible: abilityRow.typedIn
                            anchors.right: minus.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: Theme.itemSizeMedium * 1.4
                            horizontalAlignment: TextInput.AlignHCenter
                            font.pixelSize: Theme.fontSizeLarge
                            color: Theme.highlightColor
                            inputMethodHints: Qt.ImhDigitsOnly
                            validator: IntValidator { bottom: 0; top: 99 }
                            labelVisible: false
                            text: String(abilityRow.score.base === undefined ? "" : abilityRow.score.base)
                            EnterKey.onClicked: focus = false
                            onActiveFocusChanged: {
                                if (activeFocus) return
                                abilityRow.typeIn(text)
                                // Show what was kept (3 to 18) once the builder answers.
                                text = Qt.binding(function() { return String(abilityRow.score.base === undefined ? "" : abilityRow.score.base) })
                            }
                        }
                        Label {
                            visible: !abilityRow.typedIn
                            anchors.right: minus.left
                            anchors.rightMargin: Theme.paddingLarge
                            anchors.verticalCenter: parent.verticalCenter
                            font.pixelSize: Theme.fontSizeLarge
                            color: Theme.highlightColor
                            text: abilityRow.bonusStep
                                  ? (abilityRow.score.bonus ? page.signed(abilityRow.score.bonus) + "  " : "") + abilityRow.score.score
                                  : String(abilityRow.score.base === undefined ? "" : abilityRow.score.base)
                        }
                        IconButton {
                            id: minus
                            anchors.right: plus.left
                            anchors.verticalCenter: parent.verticalCenter
                            enabled: abilityRow.open
                            icon.source: "image://theme/icon-m-remove"
                            onClicked: page.act(abilityRow.bonusStep ? "change_bonus" : "change_score", [modelData, -1])
                        }
                        IconButton {
                            id: plus
                            anchors.right: parent.right
                            anchors.rightMargin: Theme.horizontalPageMargin
                            anchors.verticalCenter: parent.verticalCenter
                            enabled: abilityRow.open
                            icon.source: "image://theme/icon-m-add"
                            onClicked: page.act(abilityRow.bonusStep ? "change_bonus" : "change_score", [modelData, 1])
                        }
                    }
                }
            }

            // ---------------------------------------------------------- skills
            Column {
                width: parent.width
                visible: page.stepName === "skills"
                readonly property var rule: page.v.skillRule || ({})
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryHighlightColor
                    text: {
                        var r = parent.rule
                        var lines = [qsTr("%1 from the class's list").arg(r.classCount || 0)]
                        if (r.extraCount) lines.push(qsTr("%1 more from your species or background").arg(r.extraCount))
                        if ((r.fixed || []).length) lines.push(qsTr("From your background or species: %1").arg(r.fixed.map(page.skillName).join(", ")))
                        return lines.join("\n")
                    }
                }
                Repeater {
                    model: {
                        var r = page.v.skillRule || {}
                        var all = (r.classList || []).slice()
                        var extra = r.extraList || []
                        for (var i = 0; i < extra.length; i++) if (all.indexOf(extra[i]) < 0) all.push(extra[i])
                        return all.sort()
                    }
                    TextSwitch {
                        readonly property var rule: page.v.skillRule || ({})
                        text: page.skillName(modelData)
                        description: (rule.classList || []).indexOf(modelData) >= 0
                                     ? ((rule.extraList || []).indexOf(modelData) >= 0 ? qsTr("Class, species or background") : qsTr("Class"))
                                     : qsTr("Species or background")
                        checked: (rule.chosen || []).indexOf(modelData) >= 0
                        automaticCheck: false
                        onClicked: page.act("toggle_skill", [modelData])
                    }
                }
            }

            // ---------------------------------------------------------- fighting style
            Column {
                width: parent.width
                visible: page.stepName === "style"
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryHighlightColor
                    text: qsTr("A Fighter has one from level 1. It counts in the attacks and Armor Class.")
                }
                Repeater {
                    model: page.v.styleChoices || []
                    TextSwitch {
                        text: modelData
                        description: (page.v.styleTexts || {})[modelData] || ""
                        checked: page.d.style === modelData
                        automaticCheck: false
                        onClicked: page.set("style", modelData)
                    }
                }
            }

            // ---------------------------------------------------------- equipment
            Column {
                width: parent.width
                visible: page.stepName === "equipment"
                ComboBox {
                    width: parent.width
                    label: qsTr("From the class")
                    currentIndex: page.d.kit === "gold" ? 1 : 0
                    menu: ContextMenu {
                        MenuItem { text: qsTr("The kit"); onClicked: page.set("kit", "kit") }
                        MenuItem { text: qsTr("Gold to buy your own"); onClicked: page.set("kit", "gold") }
                    }
                }
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryColor
                    text: page.d.kit === "gold" ? qsTr("%1 gp").arg(page.v.classGold || 0) : (page.v.classKit || []).join(", ")
                }
                ComboBox {
                    width: parent.width
                    visible: (page.v.backgroundKit || []).length > 0
                    label: qsTr("From the background")
                    currentIndex: page.d.bgKit === "gold" ? 1 : 0
                    menu: ContextMenu {
                        MenuItem { text: qsTr("Its belongings"); onClicked: page.set("bgKit", "kit") }
                        MenuItem { text: page.d.rules === "2024" ? qsTr("50 gp") : qsTr("10 gp"); onClicked: page.set("bgKit", "gold") }
                    }
                }
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryColor
                    text: (page.v.backgroundKit || []).length === 0
                          ? (page.d.rules === "2024" ? qsTr("Your background adds 50 gp.") : qsTr("Your background adds 10 gp."))
                          : page.d.bgKit === "gold" ? "" : (page.v.backgroundKit || []).join(", ") + (page.v.backgroundGold ? ", " + qsTr("%1 gp").arg(page.v.backgroundGold) : "")
                    visible: text !== ""
                }
            }

            // ---------------------------------------------------------- spells
            Column {
                width: parent.width
                visible: page.stepName === "spells"
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryHighlightColor
                    text: {
                        var reminders = ((page.v.plan || {}).reminders || []).filter(function(r) { return r.kind === "spells" })
                        var head = reminders.map(function(r) { return r.name + ": " + r.to }).join("\n") || qsTr("Your class's cantrips and 1st-level spells.")
                        return head + "\n" + qsTr("%1 chosen").arg((page.d.spells || []).length)
                    }
                }
                SearchField {
                    width: parent.width
                    placeholderText: qsTr("Search spells")
                    onTextChanged: page.spellSearch = text
                }
                Repeater {
                    model: page.stepName === "spells" ? page.spellsShown() : []
                    TextSwitch {
                        text: modelData.name
                        description: (modelData.level === 0 ? qsTr("Cantrip") : qsTr("Level %1").arg(modelData.level))
                                     + (modelData.school ? " · " + modelData.school : "")
                        checked: page.chosenSpell(modelData.name)
                        automaticCheck: false
                        onClicked: page.act("toggle_spell", [modelData])
                    }
                }
            }

            // ---------------------------------------------------------- review
            Column {
                id: review
                width: parent.width
                visible: page.stepName === "review"
                spacing: Theme.paddingSmall
                readonly property var p: page.preview
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                    color: Theme.highlightColor
                    text: {
                        var p = parent.p
                        if (!p.className) return ""
                        return [qsTr("Level 1 %1").arg(p.className), p.race, p.background].filter(function(x) { return !!x }).join(" · ")
                    }
                }
                Row {
                    x: Theme.horizontalPageMargin
                    spacing: Theme.paddingLarge
                    StatCell { rolls: false; width: Theme.itemSizeLarge; caption: qsTr("HP"); value: String(page.v.hp || "") }
                    StatCell { rolls: false; width: Theme.itemSizeLarge; caption: qsTr("AC"); value: String(review.p.ac || "") }
                    StatCell { rolls: false; width: Theme.itemSizeLarge; caption: qsTr("Init"); value: page.signed(review.p.initiative || 0) }
                    StatCell { rolls: false; width: Theme.itemSizeLarge; caption: qsTr("Speed"); value: String(review.p.speed || "").replace(" ft.", "") }
                }
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeSmall
                    text: {
                        var p = parent.p
                        if (!p.abilities) return ""
                        var out = []
                        for (var i = 0; i < page.abilityKeys.length; i++) {
                            var k = page.abilityKeys[i]
                            out.push(k.toUpperCase() + " " + p.abilities[k].score + " (" + page.signed(p.abilities[k].mod) + ")")
                        }
                        return out.join("  ")
                    }
                }
                SectionHeader { text: qsTr("Proficient"); visible: !!parent.p.skills }
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryColor
                    text: {
                        var p = parent.p
                        if (!p.skills) return ""
                        var saves = [], skills = []
                        for (var a in p.saves) if (p.saves[a].prof > 0) saves.push(a.toUpperCase() + " " + page.signed(p.saves[a].value))
                        for (var s in p.skills) if (p.skills[s].prof > 0) skills.push(page.skillName(s) + " " + page.signed(p.skills[s].value))
                        return qsTr("Saves: %1").arg(saves.join(", ")) + "\n" + qsTr("Skills: %1").arg(skills.sort().join(", "))
                    }
                }
                SectionHeader { text: qsTr("Attacks"); visible: (parent.p.attacks || []).length > 0 }
                Repeater {
                    model: page.preview.attacks || []
                    Label {
                        x: Theme.horizontalPageMargin
                        width: column.width - 2 * x
                        wrapMode: Text.Wrap
                        textFormat: Text.PlainText
                        font.pixelSize: Theme.fontSizeSmall
                        text: modelData.name + "  " + modelData.bonus + "  " + modelData.damage + (modelData.notes ? "  · " + modelData.notes : "")
                    }
                }
                SectionHeader { text: qsTr("Spellcasting"); visible: !!parent.p.spellcasting }
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    visible: !!parent.p.spellcasting
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.Wrap
                    text: {
                        var c = parent.p.spellcasting
                        if (!c) return ""
                        var names = (page.d.spells || []).map(function(s) { return s.name })
                        return qsTr("Save DC %1, attack %2").arg(c.dc).arg(page.signed(c.attack)) + (names.length ? "\n" + names.join(", ") : "")
                    }
                }
                SectionHeader { text: qsTr("Features"); visible: !!parent.p.features }
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: String(parent.p.features || "").replace(/^\* /gm, "")
                }
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryHighlightColor
                    visible: (page.d.startLevel || 1) > 1
                    text: qsTr("Made at level 1; then the character page levels them up to %1, one level at a time.").arg(page.d.startLevel)
                }
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    wrapMode: Text.Wrap
                    color: Theme.errorColor
                    text: page.failure
                    visible: text !== ""
                }
            }

            Item { width: 1; height: Theme.paddingLarge }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingLarge
                visible: page.v.active === true
                Button {
                    text: page.v.step > 0 ? qsTr("Back") : qsTr("Cancel")
                    onClicked: page.act("back")
                }
                Button {
                    text: page.stepName === "review" ? qsTr("Create") : qsTr("Next")
                    enabled: page.v.canGoOn === true
                    onClicked: {
                        if (page.stepName === "review") page.create()
                        else page.act("next", [], function() { flick.contentY = 0 })
                    }
                }
            }
        }

        VerticalScrollDecorator {}
    }
}
