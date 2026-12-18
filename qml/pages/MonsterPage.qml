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

    function changeHp(input) {
        var next = Fight.monsterHp(Store.fight, key, input)
        if (!next) return false
        Store.setFight(next)
        return true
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
