import QtQuick 2.0
import Sailfish.Silica 1.0

// The roll just made, at the top over every page: what for, the total big,
// and each die. Goes after a few seconds, or at a tap.
Rectangle {
    id: banner
    objectName: "rollBanner"
    z: 1000
    width: parent ? parent.width : 0
    height: column.height + 2 * Theme.paddingLarge
    y: shown ? 0 : -height
    color: Theme.rgba(Theme.highlightDimmerColor, 0.97)
    visible: y > -height

    property bool shown: false

    Behavior on y { NumberAnimation { duration: 180; easing.type: Easing.InOutQuad } }

    function show(label, total, detail) {
        labelText.text = label
        totalText.text = total
        detailText.text = detail
        shown = true
        timer.restart()
    }

    Timer { id: timer; interval: 5000; onTriggered: banner.shown = false }

    MouseArea { anchors.fill: parent; onClicked: banner.shown = false }

    Row {
        id: column
        x: Theme.horizontalPageMargin
        y: Theme.paddingLarge
        width: parent.width - 2 * Theme.horizontalPageMargin
        spacing: Theme.paddingLarge

        Label {
            id: totalText
            font.pixelSize: Theme.fontSizeHuge
            color: Theme.highlightColor
            anchors.verticalCenter: parent.verticalCenter
            visible: text !== ""
        }
        Column {
            width: parent.width - (totalText.visible ? totalText.width + parent.spacing : 0)
            anchors.verticalCenter: parent.verticalCenter
            Label {
                id: labelText
                width: parent.width
                wrapMode: Text.Wrap
                color: Theme.highlightColor
            }
            Label {
                id: detailText
                width: parent.width
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
                visible: text !== ""
            }
        }
    }
}
