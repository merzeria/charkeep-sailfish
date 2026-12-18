import QtQuick 2.0
import Sailfish.Silica 1.0

// A small number with a caption (AC 17, STR +3), tappable when it rolls.
BackgroundItem {
    id: cell
    property string value: ""
    property string caption: ""
    property string small: ""
    property bool rolls: true

    enabled: rolls
    height: Theme.itemSizeLarge

    Column {
        anchors.centerIn: parent
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: cell.value
            font.pixelSize: Theme.fontSizeLarge
            color: cell.highlighted ? Theme.highlightColor : Theme.primaryColor
        }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: cell.caption + (cell.small !== "" ? " " + cell.small : "")
            font.pixelSize: Theme.fontSizeExtraSmall
            color: cell.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
        }
    }
}
