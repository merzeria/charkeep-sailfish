import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../js/Characters.js" as Chars
import "../js/Resources.js" as Res
import "../js/Encounter.js" as Fight

// The party and the monsters in initiative order, as the Omasheet app's
// party page keeps them (encounter.json beside the list): roll initiative,
// start, and step through the turns. A character's hit points and
// conditions are their own; a monster's are kept in the fight.
Page {
    id: page
    property var rows: Fight.rows(Store.fight, Store.characters)
    property bool fighting: Store.fight.round > 0

    Component.onCompleted: Store.loadFight()

    // Stat blocks for the monsters, for group rolls and their pages.
    onRowsChanged: {
        for (var i = 0; i < rows.length; i++) if (rows[i].ref) Store.loadBlock(rows[i].ref)
    }

    function set(next) { Store.setFight(next) }

    function hpText(r) {
        if (!(r.hp.max > 0)) return ""
        return r.hp.current + "/" + r.hp.max + (r.hp.temp > 0 ? " +" + r.hp.temp : "")
    }

    function detail(r) {
        var parts = []
        if (r.line) parts.push(r.line)
        if (r.ac !== null && r.ac !== undefined) parts.push(qsTr("AC %1").arg(r.ac))
        var h = hpText(r)
        if (h) parts.push(qsTr("HP %1").arg(h))
        if (r.kind === "pc" && r.deathSaves && r.deathSaves.down)
            parts.push(r.deathSaves.dead ? qsTr("dead") : r.deathSaves.stable ? qsTr("stable")
                       : qsTr("death saves %1✓ %2✗").arg(r.deathSaves.success).arg(r.deathSaves.fail))
        else if (r.down) parts.push(r.kind === "monster" ? qsTr("defeated") : qsTr("down"))
        if (r.conditions.length) parts.push(r.conditions.join(", "))
        if (r.exhaustion > 0) parts.push(qsTr("exhaustion %1").arg(r.exhaustion))
        if (r.concentration) parts.push(qsTr("concentrating on %1").arg(r.concentration))
        return parts.join(" · ")
    }

    function nextTurn() {
        set(Fight.step(Store.fight, Store.characters, 1))
        var now = Fight.rows(Store.fight, Store.characters).filter(function(r) { return r.current })[0]
        if (now) Store.notify(qsTr("Round %1").arg(Store.fight.round), qsTr("%1's turn").arg(now.name))
    }

    function endFight() {
        var s = Fight.summary(Store.fight, Store.characters)
        var rounds = Store.fight.round
        set(Fight.end(Store.fight))
        if (s.total > 0 && rounds > 0)
            Store.logEntry({ kind: "fight", monsters: s.names, rounds: rounds, defeated: s.defeated, total: s.total })
        if (s.total > 0)
            Store.notify(qsTr("The fight is over"), qsTr("%1 rounds · %2 of %3 defeated · %4").arg(rounds).arg(s.defeated).arg(s.total).arg(s.names))
    }

    RemorsePopup { id: remorse }

    SilicaListView {
        id: list
        anchors.fill: parent
        model: page.rows

        PullDownMenu {
            MenuItem {
                text: qsTr("End the fight")
                visible: page.fighting || Fight.hasMonsters(Store.fight)
                onClicked: remorse.execute(qsTr("Ending the fight"), page.endFight)
            }
            MenuItem {
                text: qsTr("Add monsters")
                onClicked: pageStack.push(Qt.resolvedUrl("AddMonsterPage.qml"))
            }
            MenuItem {
                text: qsTr("Add the party")
                visible: Store.characters.some(function(c) {
                    return !Store.fight.combatants.some(function(o) { return o.kind === "pc" && o.id === c.id })
                })
                onClicked: page.set(Fight.addParty(Store.fight, Store.characters))
            }
            MenuItem {
                text: qsTr("Group roll")
                visible: page.rows.length > 0
                onClicked: pageStack.push(Qt.resolvedUrl("GroupRollPage.qml"))
            }
            MenuItem {
                text: qsTr("Roll initiative")
                visible: page.rows.some(function(r) { return r.init === null })
                onClicked: page.set(Fight.rollInitiative(Store.fight, Store.characters))
            }
            MenuItem {
                text: qsTr("Start the fight")
                visible: !page.fighting && page.rows.length > 0
                onClicked: page.set(Fight.start(Store.fight, Store.characters))
            }
        }

        PushUpMenu {
            visible: page.fighting
            MenuItem { text: qsTr("Previous turn"); onClicked: page.set(Fight.step(Store.fight, Store.characters, -1)) }
        }

        header: Column {
            width: list.width
            PageHeader {
                title: qsTr("Party")
                description: page.fighting ? qsTr("Round %1").arg(Store.fight.round)
                             : page.rows.length ? qsTr("Not started") : ""
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: page.fighting
                text: qsTr("Next turn")
                onClicked: page.nextTurn()
            }
            Item { width: 1; height: page.fighting ? Theme.paddingMedium : 0 }
        }

        delegate: ListItem {
            id: rowItem
            width: list.width
            contentHeight: Math.max(Theme.itemSizeMedium, rowText.height + 2 * Theme.paddingSmall)
            highlighted: down || modelData.current
            opacity: modelData.kind === "monster" && modelData.down ? 0.5 : 1
            onClicked: {
                if (modelData.kind === "pc") pageStack.push(Qt.resolvedUrl("CharacterPage.qml"), { characterId: modelData.id })
                else pageStack.push(Qt.resolvedUrl("MonsterPage.qml"), { key: modelData.key })
            }
            menu: ContextMenu {
                MenuItem {
                    text: qsTr("Set initiative")
                    onClicked: pageStack.push(initDialog, { key: modelData.key, name: modelData.name, value: modelData.init === null ? "" : String(modelData.init) })
                }
                MenuItem {
                    text: qsTr("Take their turn now")
                    visible: page.fighting && !modelData.current
                    onClicked: { var f = Fight.copy(Store.fight); f.turn = modelData.key; page.set(f) }
                }
                MenuItem {
                    text: qsTr("Remove from the fight")
                    onClicked: rowItem.remorseAction(qsTr("Removing"), function() {
                        page.set(Fight.remove(Store.fight, Store.characters, modelData.key))
                    })
                }
            }

            Label {
                id: initLabel
                x: Theme.horizontalPageMargin
                width: Theme.itemSizeSmall
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: Theme.fontSizeLarge
                color: modelData.current ? Theme.highlightColor : Theme.primaryColor
                text: modelData.init === null ? "–" : String(modelData.init)
            }
            Column {
                id: rowText
                anchors.left: initLabel.right
                anchors.leftMargin: Theme.paddingMedium
                anchors.right: parent.right
                anchors.rightMargin: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    color: rowItem.highlighted ? Theme.highlightColor : Theme.primaryColor
                    text: (modelData.current ? "▶ " : "") + modelData.name
                }
                Label {
                    width: parent.width
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: rowItem.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
                    text: page.detail(modelData)
                }
            }
        }

        ViewPlaceholder {
            enabled: page.rows.length === 0
            text: qsTr("No one in the fight")
            hintText: qsTr("Pull down to add the party and monsters")
        }

        VerticalScrollDecorator {}
    }

    Component {
        id: initDialog
        Dialog {
            id: dialog
            property string key: ""
            property string name: ""
            property string value: ""
            canAccept: /^\s*(-?\d{1,2})?\s*$/.test(field.text)
            onAccepted: page.set(Fight.setInitiative(Store.fight, key, field.text))
            Column {
                width: parent.width
                DialogHeader { title: qsTr("Initiative") }
                TextField {
                    id: field
                    width: parent.width
                    focus: true
                    text: dialog.value
                    label: dialog.name
                    placeholderText: qsTr("Initiative, empty to roll it later")
                    inputMethodHints: Qt.ImhFormattedNumbersOnly
                    EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                    EnterKey.onClicked: dialog.accept()
                }
            }
        }
    }
}
