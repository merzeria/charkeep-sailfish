import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../js/Encounter.js" as Fight

// Monsters for the fight: picked from Open5e's SRD creatures (looked up
// once, then kept for offline use), or typed in. Hit points can be a number
// or dice ("2d6+2"), rolled for each.
Page {
    id: page
    property string rules: Store.characters.some(function(c) { return c.rules === "2024" }) ? "2024" : "2014"
    property string search: ""
    property string failure: ""

    Component.onCompleted: Store.loadMonsters(rules)

    function pick(m) {
        name.text = m.name
        hp.text = m.dice || String(m.hp)
        ac.text = String(m.ac)
        init.text = String(m.init)
        type.text = m.type || ""
        ref = m.ref || ""
        flick.contentY = 0
    }
    property string ref: ""

    function add() {
        var r = Fight.addMonster(Store.fight, { name: name.text, count: count.text, hp: hp.text, ac: ac.text,
                                                init: init.text, type: type.text, ref: ref })
        if (!r.ok) {
            failure = r.error === "name" ? qsTr("Give the monster a name.")
                    : r.error === "hp" ? qsTr("Hit points are a number, or dice like 2d6+2.")
                    : qsTr("The fight is full: 60 at most.")
            return
        }
        Store.setFight(r.fight)
        pageStack.pop()
    }

    SilicaFlickable {
        id: flick
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            MenuItem {
                text: page.rules === "2024" ? qsTr("Use 2014 monsters") : qsTr("Use 2024 monsters")
                onClicked: { page.rules = page.rules === "2024" ? "2014" : "2024"; Store.loadMonsters(page.rules) }
            }
        }

        Column {
            id: column
            width: parent.width

            PageHeader { title: qsTr("Add monsters") }

            TextField { id: name; width: parent.width; label: qsTr("Name"); placeholderText: label }
            Row {
                width: parent.width
                TextField { id: count; width: parent.width / 2; text: "1"; label: qsTr("How many"); placeholderText: label
                            inputMethodHints: Qt.ImhDigitsOnly; validator: IntValidator { bottom: 1; top: 20 } }
                TextField { id: hp; width: parent.width / 2; label: qsTr("Hit points or dice"); placeholderText: qsTr("HP, like 2d6+2")
                            inputMethodHints: Qt.ImhNoPredictiveText }
            }
            Row {
                width: parent.width
                TextField { id: ac; width: parent.width / 2; label: qsTr("Armor class"); placeholderText: qsTr("AC")
                            inputMethodHints: Qt.ImhDigitsOnly }
                TextField { id: init; width: parent.width / 2; label: qsTr("Initiative bonus"); placeholderText: qsTr("Initiative +")
                            inputMethodHints: Qt.ImhFormattedNumbersOnly }
            }
            TextField { id: type; width: parent.width; label: qsTr("Type"); placeholderText: qsTr("Type, like Humanoid") }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: page.failure !== ""
                wrapMode: Text.Wrap
                color: Theme.errorColor
                text: page.failure
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Add")
                enabled: name.text.trim() !== "" && hp.text.trim() !== ""
                onClicked: page.add()
            }

            SectionHeader { text: qsTr("SRD monsters (%1 rules)").arg(page.rules) }
            TextField {
                width: parent.width
                label: qsTr("Search monsters")
                placeholderText: label
                inputMethodHints: Qt.ImhNoPredictiveText
                onTextChanged: page.search = text
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: Store.monsterList.length === 0 || Store.monsterRules !== page.rules
                wrapMode: Text.Wrap
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeSmall
                text: Store.monstersLoading ? qsTr("Looking up monsters…")
                    : qsTr("The monster list needs a connection the first time; type one in above meanwhile.")
            }
            Repeater {
                model: page.search.trim().length < 2 || Store.monsterRules !== page.rules ? [] : Store.monsterList.filter(function(m) {
                    return m.name.toLowerCase().indexOf(page.search.trim().toLowerCase()) >= 0
                }).slice(0, 60)
                BackgroundItem {
                    id: monsterRow
                    width: column.width
                    height: Theme.itemSizeMedium
                    onClicked: page.pick(modelData)
                    Column {
                        x: Theme.horizontalPageMargin
                        width: column.width - 2 * x
                        anchors.verticalCenter: parent.verticalCenter
                        Label {
                            width: parent.width
                            truncationMode: TruncationMode.Fade
                            color: monsterRow.highlighted ? Theme.highlightColor : Theme.primaryColor
                            text: modelData.name
                        }
                        Label {
                            width: parent.width
                            truncationMode: TruncationMode.Fade
                            font.pixelSize: Theme.fontSizeExtraSmall
                            color: Theme.secondaryColor
                            text: [modelData.type, qsTr("AC %1").arg(modelData.ac), qsTr("HP %1").arg(modelData.hp),
                                   modelData.xp ? qsTr("%1 XP").arg(modelData.xp) : ""].filter(function(t) { return t }).join(" · ")
                        }
                    }
                }
            }
        }

        VerticalScrollDecorator {}
    }
}
