import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../js/Resources.js" as Res
import "../js/Encounter.js" as Fight

// One monster in the fight: its hit points (7 damages, +5 heals, t5 gives
// temporary ones, =30 sets them), conditions and initiative.
Page {
    id: page
    property string key: ""
    property var row: {
        var list = Fight.rows(Store.fight, Store.characters)
        for (var i = 0; i < list.length; i++) if (list[i].key === key) return list[i]
        return null
    }

    property var block: row && row.ref ? Store.blocks[row.ref] || null : null
    Component.onCompleted: if (row && row.ref) Store.loadBlock(row.ref)

    function changeHp(input) {
        var before = row
        var next = Fight.monsterHp(Store.fight, key, input)
        if (!next) return false
        Store.setFight(next)
        var after = row
        var lost = (before.hp.current + before.hp.temp) - (after.hp.current + after.hp.temp)
        if (Store.concentrationAfterDamage(after.name, before.concentration, lost, after.down))
            Store.setFight(Fight.setMonsterConcentration(Store.fight, key, ""))
        return true
    }

    function signed(n) { return n >= 0 ? "+" + n : String(n) }

    function abilityLine() {
        var a = block && block.abilities || {}
        return ["str", "dex", "con", "int", "wis", "cha"].filter(function(k) { return a[k] }).map(function(k) {
            return k.toUpperCase() + " " + a[k].score + " (" + signed(a[k].mod) + ")"
        }).join("  ")
    }

    function savesLine() {
        var sv = block && block.saves || {}, a = block && block.abilities || {}
        return ["str", "dex", "con", "int", "wis", "cha"].filter(function(k) {
            return sv[k] !== undefined && a[k] && sv[k] !== a[k].mod
        }).map(function(k) { return k.toUpperCase() + " " + signed(sv[k]) }).join(", ")
    }

    function skillsLine() {
        var sk = block && block.skills || {}
        return Object.keys(sk).map(function(k) {
            return k.replace(/([A-Z])/g, " $1").replace(/^./, function(ch) { return ch.toUpperCase() }) + " " + signed(sk[k])
        }).join(", ")
    }

    function kindTitle(kind) {
        return ({ bonus: qsTr("Bonus actions"), reaction: qsTr("Reactions"), legendary: qsTr("Legendary actions"),
                  lair: qsTr("Lair actions"), mythic: qsTr("Mythic actions") })[kind] || qsTr("Actions")
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            MenuItem {
                text: qsTr("Remove from the fight")
                onClicked: remorse.execute(qsTr("Removing"), function() {
                    Store.setFight(Fight.remove(Store.fight, Store.characters, page.key))
                    pageStack.pop()
                })
            }
            MenuItem {
                text: qsTr("Roll initiative")
                onClicked: {
                    var e = Fight.setInitiative(Store.fight, page.key, "")
                    Store.setFight(Fight.rollInitiative(e, Store.characters))
                }
            }
        }
        RemorsePopup { id: remorse }

        Column {
            id: column
            width: parent.width
            visible: !!page.row

            PageHeader {
                title: page.row ? page.row.name : ""
                description: page.row ? [page.row.line, page.row.ac !== null ? qsTr("AC %1").arg(page.row.ac) : "",
                                         page.row.init !== null ? qsTr("Initiative %1").arg(page.row.init) : ""]
                                        .filter(function(t) { return t }).join(" · ") : ""
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                font.pixelSize: Theme.fontSizeHuge
                color: page.row && page.row.down ? Theme.secondaryColor : Theme.highlightColor
                text: page.row ? page.row.hp.current + " / " + page.row.hp.max + (page.row.hp.temp > 0 ? "  +" + page.row.hp.temp : "") : ""
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !!page.row && page.row.down
                color: Theme.secondaryHighlightColor
                text: qsTr("Defeated: skipped in the turn order")
            }
            TextField {
                id: hpField
                width: parent.width
                label: qsTr("7 damages, +5 heals, t5 temporary, =30 sets")
                placeholderText: qsTr("Damage or healing")
                inputMethodHints: Qt.ImhNoPredictiveText
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: if (page.changeHp(text)) text = ""
            }

            TextField {
                id: concentrationField
                width: parent.width
                label: page.row && page.row.concentration ? qsTr("Concentrating on %1").arg(page.row.concentration) : qsTr("Concentrating on")
                placeholderText: qsTr("Concentrating on (a spell)")
                text: page.row ? page.row.concentration : ""
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: { Store.setFight(Fight.setMonsterConcentration(Store.fight, page.key, text)); focus = false }
            }

            // ---- The stat block, from Open5e

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: !!page.row && page.row.ref !== "" && (!page.block || !page.block.name)
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryColor
                text: page.block && page.block.loading ? qsTr("Looking up the stat block…")
                    : qsTr("The stat block couldn't be looked up (no connection?).")
            }
            Column {
                width: parent.width
                visible: !!page.block && !!page.block.name
                SectionHeader { text: qsTr("Stat block") }
                Repeater {
                    model: page.block && page.block.name ? [
                        [page.block.size, page.block.type, page.block.alignment].filter(function(t) { return t }).join(" "),
                        qsTr("AC %1").arg(page.block.ac) + (page.block.acDetail ? " (" + page.block.acDetail + ")" : "")
                            + " · " + qsTr("HP %1").arg(page.block.hp) + (page.block.dice ? " (" + page.block.dice + ")" : "")
                            + (page.block.speed ? " · " + page.block.speed : ""),
                        page.abilityLine(),
                        page.savesLine() ? qsTr("Saves: %1").arg(page.savesLine()) : "",
                        page.skillsLine() ? qsTr("Skills: %1").arg(page.skillsLine()) : "",
                        page.block.vulnerable ? qsTr("Vulnerable: %1").arg(page.block.vulnerable) : "",
                        page.block.resist ? qsTr("Resists: %1").arg(page.block.resist) : "",
                        page.block.immune ? qsTr("Immune: %1").arg(page.block.immune) : "",
                        page.block.conditionImmune ? qsTr("Condition immunities: %1").arg(page.block.conditionImmune) : "",
                        [page.block.senses, page.block.passive !== null && page.block.passive !== undefined ? qsTr("passive Perception %1").arg(page.block.passive) : ""]
                            .filter(function(t) { return t }).join(", "),
                        page.block.languages ? qsTr("Languages: %1").arg(page.block.languages) : "",
                        page.block.cr ? qsTr("Challenge %1").arg(page.block.cr) + (page.block.xp ? " (" + qsTr("%1 XP").arg(page.block.xp) + ")" : "") : ""
                    ].filter(function(t) { return t }) : []
                    Label {
                        x: Theme.horizontalPageMargin
                        width: column.width - 2 * x
                        wrapMode: Text.Wrap
                        font.pixelSize: Theme.fontSizeSmall
                        text: modelData
                    }
                }
                Repeater {
                    model: page.block && page.block.traits ? page.block.traits : []
                    Label {
                        x: Theme.horizontalPageMargin
                        width: column.width - 2 * x
                        wrapMode: Text.Wrap
                        font.pixelSize: Theme.fontSizeSmall
                        textFormat: Text.StyledText
                        text: "<b>" + modelData.name.replace(/&/g, "&amp;").replace(/</g, "&lt;") + ".</b> "
                              + modelData.text.replace(/&/g, "&amp;").replace(/</g, "&lt;")
                    }
                }
                Repeater {
                    model: page.block && page.block.actions ? page.block.actions : []
                    Column {
                        width: column.width
                        SectionHeader {
                            visible: index === 0 || page.block.actions[index - 1].kind !== modelData.kind
                            text: page.kindTitle(modelData.kind)
                        }
                        Label {
                            x: Theme.horizontalPageMargin
                            width: column.width - 2 * x
                            wrapMode: Text.Wrap
                            font.pixelSize: Theme.fontSizeSmall
                            textFormat: Text.StyledText
                            text: "<b>" + modelData.name.replace(/&/g, "&amp;").replace(/</g, "&lt;")
                                  + (modelData.usage ? " (" + modelData.usage + ")" : "") + ".</b> "
                                  + modelData.text.replace(/&/g, "&amp;").replace(/</g, "&lt;")
                        }
                        Row {
                            x: Theme.horizontalPageMargin
                            spacing: Theme.paddingMedium
                            visible: modelData.hit !== undefined || !!modelData.damage
                            Button {
                                visible: modelData.hit !== undefined
                                text: qsTr("Attack %1").arg(page.signed(modelData.hit || 0))
                                onClicked: Store.rollCheck(page.row.name + ": " + modelData.name, modelData.hit)
                            }
                            Button {
                                visible: !!modelData.damage
                                text: qsTr("Damage %1").arg(modelData.damage || "")
                                onClicked: Store.roll(page.row.name + ": " + modelData.name + (modelData.damageType ? " (" + modelData.damageType + ")" : ""), modelData.damage)
                            }
                        }
                    }
                }
            }

            SectionHeader { text: qsTr("Conditions") }
            Repeater {
                model: Res.CONDITIONS
                TextSwitch {
                    automaticCheck: false
                    checked: !!page.row && page.row.conditions.indexOf(modelData.name) >= 0
                    text: modelData.name
                    description: checked ? modelData.text : ""
                    onClicked: Store.setFight(Fight.toggleMonsterCondition(Store.fight, page.key, modelData.name))
                }
            }
        }

        VerticalScrollDecorator {}
    }
}
