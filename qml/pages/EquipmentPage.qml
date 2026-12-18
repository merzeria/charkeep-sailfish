import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../js/Equipment.js" as Eq

// What a character carries. Coins, gear and attunement change here; weapons
// and armor in Omasheet on the computer, which works out their attacks and
// AC. Saved the way the app keeps it, so it's the same there.
Page {
    id: page
    property string characterId: ""
    property var c: Store.character(characterId)
    property var e: c && c.equipment ? c.equipment : {}
    property var coins: Eq.coinsOf(e)

    function set(equipment) { if (equipment) Store.change(c.id, { equipment: equipment }) }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            PageHeader {
                title: qsTr("Equipment")
                description: page.c ? page.c.name : ""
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

            // ---- Armor and weapons (changed in Omasheet)

            SectionHeader { text: qsTr("Armor and weapons") }
            DetailItem {
                label: qsTr("Armor")
                value: page.e.armor && page.e.armor.name ? page.e.armor.name + Eq.magicSuffix(page.e.armor.magic) : qsTr("None")
            }
            DetailItem {
                label: qsTr("Shield")
                visible: !!page.e.shield
                value: page.e.shield ? qsTr("Shield") + Eq.magicSuffix(page.e.shield.magic) : ""
            }
            Repeater {
                model: Eq.list(page.e, "weapons")
                DetailItem {
                    label: modelData.name + Eq.magicSuffix(modelData.magic)
                    value: modelData.qty > 1 ? "× " + modelData.qty : ""
                }
            }

            // ---- Magic items

            SectionHeader {
                text: qsTr("Magic items · tap to attune (%1 of 3)").arg(Eq.attunedCount(page.e))
                visible: Eq.list(page.e, "magic").length > 0
            }
            Repeater {
                model: Eq.list(page.e, "magic")
                TextSwitch {
                    automaticCheck: false
                    checked: modelData.attuned === true
                    text: modelData.name
                    description: [modelData.rarity || "", modelData.attunement ? qsTr("needs attunement") : ""]
                                 .filter(function(t) { return t !== "" }).join(" · ")
                    onClicked: {
                        var r = Eq.toggleAttuned(page.e, index)
                        if (r.error === "full") Store.notify(qsTr("Already attuned to three items"), qsTr("End one first."))
                        else page.set(r.equipment)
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
                    var e = Eq.addItem(page.e, text, 1)
                    if (e) {
                        page.set(e)
                        text = ""
                    }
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
}
