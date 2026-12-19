import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Dice.js" as Dice
import "../components"

// The dice tray: tap dice into a pool (hold to take one out), set a
// modifier, roll, or shake the phone. Or type any notation, like 4d6kh3 or
// 2d8+1d6+3.
Page {
    id: page
    property var pool: Dice.emptyPool()
    property int modifier: 0
    // The roll shows at the top of the list below, so no banner here.
    readonly property bool showsRolls: true
    property string notation: Dice.poolNotation(pool, modifier, Store.rollMode)

    function rollPool() {
        var mode = Store.rollMode
        Store.rollMode = "normal"
        Store.roll("", Dice.poolNotation(pool, modifier, mode))
    }

    // Shaking the phone rolls the pool (a d20 when it's empty).
    Loader {
        id: shaker
        active: Store.settings.shake && Qt.application.state === Qt.ApplicationActive
        source: "../components/ShakeToRoll.qml"
    }
    Connections {
        target: shaker.item
        onShaken: page.rollPool()
    }

    SilicaListView {
        id: list
        anchors.fill: parent
        model: Store.history

        PullDownMenu {
            MenuItem {
                text: qsTr("Clear history")
                onClicked: Store.history = []
            }
        }

        header: Column {
            width: list.width

            PageHeader { title: qsTr("Dice") }

            // How shaking is going: a missing module or a sensor that doesn't
            // answer says so; else the strongest jolt lately, against the
            // one needed (resting is 1 g).
            Label {
                id: shakeStatus
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: Store.settings.shake === true && text !== ""
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                function g(v) { return (v / 9.81).toFixed(1) + " g" }
                text: shaker.status === Loader.Error ? qsTr("Shake to roll: this phone lacks the motion sensor's module (QtSensors)")
                    : !shaker.item ? ""
                    : !shaker.item.connected ? qsTr("Shake to roll: the motion sensor doesn't answer")
                    : !shaker.item.reading ? qsTr("Shake to roll: waiting for the motion sensor")
                    : qsTr("Shake to roll · strongest lately %1, a roll takes %2").arg(g(shaker.item.peak)).arg(g(shaker.item.threshold))
            }

            Grid {
                id: dice
                columns: 4
                width: parent.width
                Repeater {
                    model: Dice.DIE_SIDES
                    BackgroundItem {
                        id: die
                        width: dice.width / 4
                        height: Theme.itemSizeLarge
                        property int count: page.pool[modelData] || 0
                        highlighted: down || count > 0
                        onClicked: page.pool = Dice.addDie(page.pool, modelData, 1)
                        onPressAndHold: page.pool = Dice.addDie(page.pool, modelData, -1)
                        Column {
                            anchors.centerIn: parent
                            Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "d" + modelData
                                font.pixelSize: Theme.fontSizeLarge
                                color: die.count > 0 ? Theme.highlightColor : Theme.primaryColor
                            }
                            Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: die.count > 0 ? "× " + die.count : " "
                                font.pixelSize: Theme.fontSizeExtraSmall
                                color: Theme.secondaryHighlightColor
                            }
                        }
                    }
                }
                BackgroundItem {
                    id: clear
                    width: dice.width / 4
                    height: Theme.itemSizeLarge
                    enabled: !Dice.poolIsEmpty(page.pool) || page.modifier !== 0
                    onClicked: {
                        page.pool = Dice.emptyPool()
                        page.modifier = 0
                    }
                    Label {
                        anchors.centerIn: parent
                        text: qsTr("Clear")
                        color: clear.enabled ? Theme.primaryColor : Theme.secondaryColor
                    }
                }
            }

            Item {
                width: parent.width
                height: Theme.itemSizeMedium
                IconButton {
                    id: minus
                    anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                    icon.source: "image://theme/icon-m-remove"
                    onClicked: page.modifier = Math.max(-99, page.modifier - 1)
                }
                Label {
                    anchors.centerIn: parent
                    text: qsTr("Modifier %1").arg(Store.signed(page.modifier))
                }
                IconButton {
                    anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                    icon.source: "image://theme/icon-m-add"
                    onClicked: page.modifier = Math.min(99, page.modifier + 1)
                }
            }

            ModeRow { width: parent.width }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Roll %1").arg(page.notation)
                onClicked: page.rollPool()
            }

            TextField {
                id: typed
                width: parent.width
                placeholderText: qsTr("Or type dice, like 4d6kh3")
                label: qsTr("Dice to roll")
                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: {
                    if (text.trim() !== "" && Store.roll("", text.trim())) {
                        text = ""
                        focus = false
                    }
                }
            }

            SectionHeader {
                text: qsTr("Rolled")
                visible: Store.history.length > 0
            }
        }

        delegate: ListItem {
            contentHeight: Theme.itemSizeMedium
            // The newest roll stands out.
            highlighted: down || index === 0
            onClicked: Store.roll(modelData.label, modelData.notation)
            Label {
                id: total
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.itemSizeMedium
                text: modelData.total
                font.pixelSize: index === 0 ? Theme.fontSizeExtraLarge : Theme.fontSizeLarge
                color: modelData.outcome === "crit" ? Theme.highlightColor
                     : modelData.outcome === "fumble" ? Theme.errorColor : Theme.primaryColor
            }
            Column {
                anchors { left: total.right; right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                Label {
                    width: parent.width
                    text: modelData.label
                    truncationMode: TruncationMode.Fade
                }
                Label {
                    width: parent.width
                    text: modelData.notation + ": " + modelData.detail
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    truncationMode: TruncationMode.Fade
                }
            }
        }

        VerticalScrollDecorator {}
    }
}
