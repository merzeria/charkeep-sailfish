import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../js/Characters.js" as Chars
import "../js/Encounter.js" as Fight

// Everyone rolls at once, as on the Omasheet app's party page: a save, an
// ability check or a skill check for the party, the monsters or everyone,
// with advantage or disadvantage and a DC if you like, and who passed.
Page {
    id: page
    property string kind: "save"
    property string ability: "dex"
    property string skill: "perception"
    property string who: "party"
    property string mode: "normal"
    property var result: null

    readonly property var abilityKeys: ["str", "dex", "con", "int", "wis", "cha"]

    function abilityName(a) {
        return ({ str: qsTr("Strength"), dex: qsTr("Dexterity"), con: qsTr("Constitution"),
                  int: qsTr("Intelligence"), wis: qsTr("Wisdom"), cha: qsTr("Charisma") })[a]
    }
    function skillName(key) {
        return key.replace(/([A-Z])/g, " $1").replace(/^./, function(ch) { return ch.toUpperCase() })
    }
    function what() {
        return kind === "save" ? "save:" + ability : kind === "check" ? "check:" + ability : "check:" + skill
    }
    function whatText() {
        return kind === "save" ? qsTr("%1 save").arg(abilityName(ability))
             : kind === "check" ? qsTr("%1 check").arg(abilityName(ability))
             : qsTr("%1 check").arg(skillName(skill))
    }

    function roll() {
        var dc = parseInt(dcField.text, 10) || 0
        var r = Fight.groupRoll(Store.fight, Store.characters, Store.knownBlocks(), what(), who, dc, mode)
        r.title = whatText()
        result = r
        flick.contentY = Math.max(0, resultsHeader.y - Theme.itemSizeLarge)
    }

    SilicaFlickable {
        id: flick
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            PageHeader { title: qsTr("Group roll"); description: page.whatText() }

            ComboBox {
                width: parent.width
                label: qsTr("Roll")
                currentIndex: ["save", "check", "skill"].indexOf(page.kind)
                menu: ContextMenu {
                    MenuItem { text: qsTr("Saving throw"); onClicked: page.kind = "save" }
                    MenuItem { text: qsTr("Ability check"); onClicked: page.kind = "check" }
                    MenuItem { text: qsTr("Skill check"); onClicked: page.kind = "skill" }
                }
            }
            ComboBox {
                width: parent.width
                visible: page.kind !== "skill"
                label: qsTr("Ability")
                currentIndex: page.abilityKeys.indexOf(page.ability)
                menu: ContextMenu {
                    Repeater {
                        model: page.abilityKeys
                        MenuItem { text: page.abilityName(modelData); onClicked: page.ability = modelData }
                    }
                }
            }
            ComboBox {
                width: parent.width
                visible: page.kind === "skill"
                label: qsTr("Skill")
                currentIndex: Chars.SKILLS.map(function(s) { return s[0] }).indexOf(page.skill)
                menu: ContextMenu {
                    Repeater {
                        model: Chars.SKILLS
                        MenuItem { text: page.skillName(modelData[0]); onClicked: page.skill = modelData[0] }
                    }
                }
            }
            ComboBox {
                width: parent.width
                label: qsTr("Who")
                currentIndex: ["party", "monsters", "everyone"].indexOf(page.who)
                menu: ContextMenu {
                    MenuItem { text: qsTr("The party"); onClicked: page.who = "party" }
                    MenuItem { text: qsTr("The monsters"); onClicked: page.who = "monsters" }
                    MenuItem { text: qsTr("Everyone"); onClicked: page.who = "everyone" }
                }
            }
            ComboBox {
                width: parent.width
                label: qsTr("Mode")
                currentIndex: ["normal", "adv", "dis"].indexOf(page.mode)
                menu: ContextMenu {
                    MenuItem { text: qsTr("Normal"); onClicked: page.mode = "normal" }
                    MenuItem { text: qsTr("Advantage"); onClicked: page.mode = "adv" }
                    MenuItem { text: qsTr("Disadvantage"); onClicked: page.mode = "dis" }
                }
            }
            TextField {
                id: dcField
                width: parent.width
                label: qsTr("DC, empty for none")
                placeholderText: qsTr("DC (optional)")
                inputMethodHints: Qt.ImhDigitsOnly
                validator: IntValidator { bottom: 0; top: 40 }
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: page.roll()
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Roll")
                onClicked: page.roll()
            }

            SectionHeader {
                id: resultsHeader
                visible: !!page.result
                text: !page.result ? "" : page.result.dc > 0
                      ? qsTr("%1, DC %2: %3 of %4 passed").arg(page.result.title).arg(page.result.dc)
                          .arg(page.result.results.filter(function(r) { return r.pass }).length).arg(page.result.results.length)
                      : page.result.title
            }
            Label {
                x: Theme.horizontalPageMargin
                visible: !!page.result && page.result.results.length === 0
                color: Theme.secondaryColor
                text: qsTr("No one to roll for.")
            }
            Repeater {
                model: page.result ? page.result.results : []
                Item {
                    width: column.width
                    height: Theme.itemSizeSmall
                    Label {
                        id: totalLabel
                        x: Theme.horizontalPageMargin
                        width: Theme.itemSizeSmall
                        anchors.verticalCenter: parent.verticalCenter
                        horizontalAlignment: Text.AlignHCenter
                        font.pixelSize: Theme.fontSizeLarge
                        color: modelData.pass === false ? Theme.errorColor : modelData.pass === true || modelData.natural === 20 ? Theme.highlightColor : Theme.primaryColor
                        text: modelData.total
                    }
                    Column {
                        anchors { left: totalLabel.right; leftMargin: Theme.paddingMedium; right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                        Label {
                            width: parent.width
                            truncationMode: TruncationMode.Fade
                            text: modelData.name + (modelData.pass === true ? "  ✓" : modelData.pass === false ? "  ✗" : "")
                        }
                        Label {
                            width: parent.width
                            truncationMode: TruncationMode.Fade
                            font.pixelSize: Theme.fontSizeExtraSmall
                            color: Theme.secondaryColor
                            text: modelData.rolls.join(qsTr(" or ")) + " " + (modelData.bonus >= 0 ? "+" : "−") + Math.abs(modelData.bonus)
                                  + (modelData.known ? "" : "  · " + qsTr("bonus not known"))
                                  + (modelData.natural === 20 ? "  · " + qsTr("natural 20") : modelData.natural === 1 ? "  · " + qsTr("natural 1") : "")
                        }
                    }
                }
            }
        }

        VerticalScrollDecorator {}
    }
}
