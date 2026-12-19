import QtQuick 2.0
import Sailfish.Silica 1.0

// A row on an options page: what it does, and a line about it.
BackgroundItem {
    id: row
    property string title
    property string detail
    width: parent ? parent.width : 0
    height: Math.max(Theme.itemSizeMedium, rowText.height + 2 * Theme.paddingMedium)
    Column {
        id: rowText
        x: Theme.horizontalPageMargin
        width: row.width - 2 * x
        anchors.verticalCenter: parent.verticalCenter
        Label {
            width: parent.width
            wrapMode: Text.Wrap
            text: row.title
            color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
        }
        Label {
            width: parent.width
            wrapMode: Text.Wrap
            visible: text !== ""
            text: row.detail
            font.pixelSize: Theme.fontSizeExtraSmall
            color: row.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
        }
    }
}
