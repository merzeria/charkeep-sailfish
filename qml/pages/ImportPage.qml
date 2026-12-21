import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

// Characters to add: .charkeep files shared from Character Keeper, and character
// sheet PDFs (D&D Beyond's, or any fillable 5e sheet), in Downloads and
// Documents, newest first. A shared file stays where it is; a PDF is
// copied into ~/Documents/CharKeep beside the list.
Page {
    id: page
    property var files: []
    property bool looked: false
    property bool busy: false
    property string failure: ""

    function look() {
        Store.py.call("charkeep.find_shared", [], function(found) {
            // A sheet that's already someone's isn't offered again.
            var used = Store.characters.map(function(c) { return c.pdf })
            files = (found || []).filter(function(f) { return f.kind !== "pdf" || used.indexOf(f.path) < 0 })
            looked = true
        })
    }

    Component.onCompleted: look()

    function importFile(file) {
        busy = true
        failure = ""
        if (file.kind === "pdf") {
            Store.py.call("charkeep.add_pdf", [file.path], function(result) {
                busy = false
                result = result || { ok: false }
                var id = result.ok ? Store.addFromSheet(result) : ""
                if (id !== "") pageStack.replace(Qt.resolvedUrl("CharacterPage.qml"), { characterId: id })
                else failure = result.error === "no-form" || result.error === "not-a-sheet"
                               ? qsTr("That PDF isn't a character sheet Character Keeper can read: it needs the fillable fields of a D&D Beyond or official 5e sheet.")
                               : qsTr("That PDF can't be read.")
            })
            return
        }
        Store.py.call("charkeep.import_shared", [file.path], function(result) {
            busy = false
            result = result || { ok: false }
            if (result.ok) {
                Store.load(function() {
                    pageStack.replace(Qt.resolvedUrl("CharacterPage.qml"), { characterId: result.id })
                })
            } else {
                failure = result.error === "not-shared" ? qsTr("That file isn't a character shared from Character Keeper.")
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
            PageHeader { title: qsTr("Add character") }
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
            MenuItem { text: qsTr("Make a new character"); onClicked: pageStack.replace(Qt.resolvedUrl("BuilderPage.qml")) }
            MenuItem { text: qsTr("Look again"); onClicked: page.look() }
        }

        ViewPlaceholder {
            enabled: page.looked && page.files.length === 0
            text: qsTr("No characters found")
            hintText: qsTr("Put a character sheet PDF (from D&D Beyond), or a character shared from Character Keeper on your computer (Ctrl+E), in Downloads or Documents on this phone.")
        }

        delegate: ListItem {
            contentHeight: Theme.itemSizeMedium
            onClicked: page.importFile(modelData)
            Column {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                anchors.verticalCenter: parent.verticalCenter
                Label {
                    width: parent.width
                    text: modelData.file.replace(/\.charkeep$/i, "")
                    truncationMode: TruncationMode.Fade
                }
                Label {
                    width: parent.width
                    text: modelData.kind === "pdf" ? qsTr("Character sheet (PDF)") : qsTr("Shared from Character Keeper")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryHighlightColor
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
