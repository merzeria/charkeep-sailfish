import QtQuick 2.0
import Sailfish.Silica 1.0

// The next d20 roll: normal, with advantage or with disadvantage. It goes
// back to normal after that roll.
Row {
    id: row
    property var modes: [["normal", qsTr("Normal")], ["adv", qsTr("Advantage")], ["dis", qsTr("Disadvantage")]]

    Repeater {
        model: row.modes
        BackgroundItem {
            id: mode
            width: row.width / row.modes.length
            height: Theme.itemSizeExtraSmall
            property bool on: Store.rollMode === modelData[0]
            highlighted: down || on
            onClicked: Store.rollMode = on && modelData[0] !== "normal" ? "normal" : modelData[0]
            Label {
                anchors.centerIn: parent
                text: modelData[1]
                font.pixelSize: Theme.fontSizeSmall
                color: mode.on ? Theme.highlightColor : Theme.secondaryColor
            }
        }
    }
}
