import QtQuick 2.5
import Sailfish.Silica 1.0
import "../components"
import "../js/Characters.js" as Chars

// On the home screen. During a fight: the round, whose turn it is and who's
// next, with an action for the next turn. Else the character last looked
// at, with their token and hit points. Always the last roll, and an action
// that rolls a d20.
CoverBackground {
    id: cover
    property var c: Store.coverId !== "" ? Store.character(Store.coverId) : (Store.characters.length > 0 ? Store.characters[0] : null)
    readonly property var turn: Store.turnOf(Store.fight)
    readonly property string token: {
        if (!c) return ""
        var p = Chars.picturesOf(c, Store.folder)
        return p.token || p.portrait
    }

    function hpText(hp) {
        if (!hp || !(hp.max > 0)) return ""
        return qsTr("HP %1/%2").arg(hp.current).arg(hp.max) + (hp.temp > 0 ? " +" + hp.temp : "")
    }

    Column {
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.paddingLarge }
        spacing: Theme.paddingSmall

        // ---- A fight on
        Label {
            visible: !!cover.turn
            text: cover.turn ? qsTr("Round %1").arg(cover.turn.round) : ""
            font.pixelSize: Theme.fontSizeExtraSmall
            color: Theme.secondaryHighlightColor
        }
        Label {
            visible: !!cover.turn
            width: parent.width
            text: cover.turn ? cover.turn.now.name : ""
            truncationMode: TruncationMode.Fade
            color: Theme.highlightColor
        }
        Label {
            visible: !!cover.turn && text !== ""
            text: cover.turn ? (cover.turn.now.down ? qsTr("Down") : cover.hpText(cover.turn.now.hp)) : ""
            font.pixelSize: Theme.fontSizeSmall
        }
        Label {
            visible: !!cover.turn && !!cover.turn.next
            width: parent.width
            text: cover.turn && cover.turn.next ? qsTr("Next: %1").arg(cover.turn.next.name) : ""
            truncationMode: TruncationMode.Fade
            font.pixelSize: Theme.fontSizeExtraSmall
            color: Theme.secondaryColor
        }

        // ---- No fight: the character
        Image {
            visible: !cover.turn && cover.token !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            width: Theme.iconSizeLarge
            height: width
            sourceSize.width: width
            sourceSize.height: height
            fillMode: Image.PreserveAspectCrop
            autoTransform: true
            source: cover.turn ? "" : cover.token
            asynchronous: true
        }
        Label {
            visible: !cover.turn
            width: parent.width
            horizontalAlignment: cover.token !== "" ? Text.AlignHCenter : Text.AlignLeft
            text: cover.c ? cover.c.name : "Character Keeper"
            truncationMode: TruncationMode.Fade
            color: Theme.highlightColor
        }
        Label {
            visible: !cover.turn && text !== ""
            anchors.horizontalCenter: cover.token !== "" ? parent.horizontalCenter : undefined
            text: cover.c ? cover.hpText(cover.c.hp) : ""
            font.pixelSize: Theme.fontSizeSmall
        }

        // ---- The last roll
        Item { width: 1; height: Theme.paddingMedium }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Store.lastRoll ? Store.lastRoll.total : ""
            font.pixelSize: cover.turn ? Theme.fontSizeExtraLarge : Theme.fontSizeHuge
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

    // A d20 always; during a fight, the next turn beside it.
    CoverActionList {
        enabled: !cover.turn
        CoverAction {
            iconSource: "image://theme/icon-cover-refresh"
            onTriggered: Store.roll(qsTr("d20"), "1d20")
        }
    }
    CoverActionList {
        enabled: !!cover.turn
        CoverAction {
            iconSource: "image://theme/icon-cover-refresh"
            onTriggered: Store.roll(qsTr("d20"), "1d20")
        }
        CoverAction {
            iconSource: "image://theme/icon-cover-next"
            onTriggered: Store.nextTurn()
        }
    }
}
