import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../js/Characters.js" as Chars

// On the home screen: the character last looked at, their hit points, and
// the last roll. The cover action rolls a d20.
CoverBackground {
    id: cover
    property var c: Store.coverId !== "" ? Store.character(Store.coverId) : (Store.characters.length > 0 ? Store.characters[0] : null)

    Column {
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.paddingLarge }
        spacing: Theme.paddingSmall

        Label {
            width: parent.width
            text: cover.c ? cover.c.name : "SailSheet"
            truncationMode: TruncationMode.Fade
            color: Theme.highlightColor
        }
        Label {
            width: parent.width
            visible: !!cover.c && !!cover.c.hp && cover.c.hp.max > 0
            text: cover.c && cover.c.hp ? qsTr("HP %1/%2").arg(cover.c.hp.current).arg(cover.c.hp.max)
                                          + (cover.c.hp.temp > 0 ? " +" + cover.c.hp.temp : "") : ""
            font.pixelSize: Theme.fontSizeSmall
        }
        Item { width: 1; height: Theme.paddingLarge }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Store.lastRoll ? Store.lastRoll.total : ""
            font.pixelSize: Theme.fontSizeHuge
            color: Theme.highlightColor
        }
        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: Store.lastRoll ? Store.lastRoll.label : ""
            wrapMode: Text.Wrap
            maximumLineCount: 2
            font.pixelSize: Theme.fontSizeExtraSmall
            color: Theme.secondaryColor
        }
    }

    CoverActionList {
        CoverAction {
            iconSource: "image://theme/icon-cover-refresh"
            onTriggered: Store.roll(qsTr("d20"), "1d20")
        }
    }
}
