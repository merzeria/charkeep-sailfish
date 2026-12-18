import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

// The .omasheet files on the phone (Downloads, Documents), newest first.
// Tapping one adds that character; the file itself stays where it is.
Page {
    id: page
    property var files: []
    property bool looked: false
    property bool busy: false
    property string failure: ""

    function look() {
        Store.py.call("sailsheet.find_shared", [], function(found) {
            files = found
            looked = true
        })
    }

    Component.onCompleted: look()

    function importFile(path) {
        busy = true
        Store.py.call("sailsheet.import_shared", [path], function(result) {
            busy = false
            if (result.ok) {
                Store.load(function() {
                    pageStack.replace(Qt.resolvedUrl("CharacterPage.qml"), { characterId: result.id })
                })
            } else {
                failure = result.error === "not-shared" ? qsTr("That file isn't a character shared from Omasheet.")
                             : result.error === "full" ? qsTr("The list is full (50 characters).")
                             : result.error === "store" ? qsTr("The character list on this phone can't be read, so nothing was added.")
                             : qsTr("That file can't be read.")
            }
        })
    }

    SilicaListView {
        anchors.fill: parent
        model: page.files
        enabled: !page.busy

        header: Column {
            width: page.width
            PageHeader { title: qsTr("Import character") }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                text: page.failure
                wrapMode: Text.Wrap
                color: Theme.errorColor
                visible: text !== ""
            }
            Item { width: 1; height: Theme.paddingLarge; visible: page.failure !== "" }
        }

        PullDownMenu {
            MenuItem { text: qsTr("Look again"); onClicked: page.look() }
        }

        ViewPlaceholder {
            enabled: page.looked && page.files.length === 0
            text: qsTr("No shared characters found")
            hintText: qsTr("Share a character in Omasheet on your computer (Ctrl+E) and copy the .omasheet file into Downloads or Documents on this phone.")
        }

        delegate: ListItem {
            contentHeight: Theme.itemSizeMedium
            onClicked: page.importFile(modelData.path)
            Column {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                anchors.verticalCenter: parent.verticalCenter
                Label {
                    width: parent.width
                    text: modelData.file.replace(/\.omasheet$/i, "")
                    truncationMode: TruncationMode.Fade
                }
                Label {
                    width: parent.width
                    text: modelData.folder + " · " + Format.formatDate(new Date(modelData.modified * 1000), Formatter.DurationElapsed)
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryColor
                    truncationMode: TruncationMode.Fade
                }
            }
        }
        VerticalScrollDecorator {}
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.busy
    }
}
