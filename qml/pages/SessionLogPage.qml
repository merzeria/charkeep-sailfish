import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../js/SessionLog.js" as Log

// What happened at the table, newest session first: damage and healing, XP
// and levels, conditions, rests, spells, resources and fights, written as
// they happen, with notes of your own. A session is a run with no gap of 8
// hours, or one begun from the pull-down. Kept in session-log.json beside
// the list, as the Omasheet app keeps it.
Page {
    id: page
    property var sessions: Log.sessions(Store.sessionLog)
    // Which session is open: its start, or "" for the newest.
    property string open: ""
    property var session: {
        for (var i = 0; i < sessions.length; i++) if (sessions[i].start === open) return sessions[i]
        return sessions.length ? sessions[0] : null
    }

    function dateText(t) { return Qt.formatDate(new Date(Number(t)), Qt.DefaultLocaleLongDate) }
    function timeText(t) { return Qt.formatTime(new Date(Number(t)), "hh:mm") }

    function addNote(field) {
        var log = Log.note(Store.sessionLog, field.text)
        if (!log) return false
        Store.setLog(log)
        field.text = ""
        field.focus = false
        open = ""
        return true
    }

    SilicaListView {
        id: list
        anchors.fill: parent
        model: page.session ? page.session.entries.slice().reverse() : []

        PullDownMenu {
            MenuItem {
                text: qsTr("Copy this session")
                visible: !!page.session
                onClicked: Clipboard.text = Log.plain(page.session, page.dateText, page.timeText)
            }
            MenuItem {
                text: qsTr("Earlier sessions")
                visible: page.sessions.length > 1
                onClicked: pageStack.push(sessionsList)
            }
            MenuItem {
                text: qsTr("Name this session")
                visible: !!page.session
                onClicked: pageStack.push(titleDialog, { start: page.session.start, value: page.session.title })
            }
            MenuItem {
                text: qsTr("Start a new session")
                onClicked: { Store.setLog(Log.startSession(Store.sessionLog)); page.open = "" }
            }
        }

        header: Column {
            width: list.width
            PageHeader {
                title: page.session ? (page.session.title || qsTr("Session %1").arg(page.session.number)) : qsTr("Session log")
                description: page.session ? page.dateText(page.session.start) : ""
            }
            TextField {
                id: noteField
                width: parent.width
                visible: !page.session || page.session === page.sessions[0]
                label: qsTr("A note for the log")
                placeholderText: qsTr("Add a note: who you met, what you found…")
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: page.addNote(noteField)
            }
        }

        delegate: ListItem {
            id: entryItem
            width: list.width
            contentHeight: Math.max(Theme.itemSizeExtraSmall, entryText.height + 2 * Theme.paddingSmall)
            menu: ContextMenu {
                MenuItem {
                    text: qsTr("Remove")
                    onClicked: entryItem.remorseAction(qsTr("Removing"), function() {
                        Store.setLog(Log.remove(Store.sessionLog, modelData.n))
                    })
                }
            }
            Label {
                id: timeLabel
                x: Theme.horizontalPageMargin
                anchors.top: entryText.top
                width: Theme.itemSizeSmall
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: page.timeText(modelData.t)
            }
            Label {
                id: entryText
                anchors.left: timeLabel.right
                anchors.right: parent.right
                anchors.rightMargin: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                font.italic: modelData.kind === "note"
                color: modelData.kind === "damage" ? Theme.errorColor
                     : modelData.kind === "note" ? Theme.secondaryHighlightColor : Theme.primaryColor
                text: Log.icon(modelData.kind) + "  " + Log.say(modelData)
            }
        }

        ViewPlaceholder {
            enabled: !page.session || page.session.entries.length === 0
            text: qsTr("Nothing yet this session")
            hintText: qsTr("Damage, healing, XP, rests, spells and fights are written here as they happen")
        }

        VerticalScrollDecorator {}
    }

    Component {
        id: sessionsList
        Page {
            SilicaListView {
                anchors.fill: parent
                model: page.sessions
                header: PageHeader { title: qsTr("Sessions") }
                delegate: BackgroundItem {
                    id: sessionRow
                    height: Theme.itemSizeMedium
                    onClicked: { page.open = modelData.start; pageStack.pop() }
                    Column {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * x
                        anchors.verticalCenter: parent.verticalCenter
                        Label {
                            width: parent.width
                            truncationMode: TruncationMode.Fade
                            color: sessionRow.highlighted ? Theme.highlightColor : Theme.primaryColor
                            text: modelData.title || qsTr("Session %1").arg(modelData.number)
                        }
                        Label {
                            width: parent.width
                            font.pixelSize: Theme.fontSizeExtraSmall
                            color: Theme.secondaryColor
                            text: qsTr("%1 · %2 entries").arg(page.dateText(modelData.start)).arg(modelData.entries.length)
                        }
                    }
                }
                VerticalScrollDecorator {}
            }
        }
    }

    Component {
        id: titleDialog
        Dialog {
            id: dialog
            property string start: ""
            property string value: ""
            onAccepted: Store.setLog(Log.setTitle(Store.sessionLog, start, field.text))
            Column {
                width: parent.width
                DialogHeader { title: qsTr("Session name") }
                TextField {
                    id: field
                    width: parent.width
                    focus: true
                    text: dialog.value
                    label: qsTr("Name, like “The smugglers' cove”")
                    placeholderText: label
                    EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                    EnterKey.onClicked: dialog.accept()
                }
            }
        }
    }
}
