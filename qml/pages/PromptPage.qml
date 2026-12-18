import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

// A prompt for any image generator, as the Omasheet app's Picture prompt
// makes one: from the species, classes, how the sheet describes the
// character, what they wear and carry, and notes and a style of the
// user's own, kept with the character. Copy it, make the picture, and
// choose it as the portrait or full picture.
Page {
    id: page
    property string characterId: ""
    property var c: Store.character(characterId)
    property var appearance: ({})
    property var prompts: ({})
    property string copied: ""

    function picture() {
        var raw = Store.rawOf(characterId)
        return raw && raw.build && raw.build.picture || {}
    }
    function refresh() {
        var raw = Store.rawOf(characterId)
        if (!raw) return
        Store.py.call("rules.picture_prompts", [JSON.stringify(raw), page.appearance], function(r) { page.prompts = r || {} })
    }
    function saveNotes() {
        var raw = Store.rawOf(characterId)
        if (!raw) return
        var id = characterId
        Store.py.call("rules.picture_notes", [raw.build || {}, notesField.text, styleField.text], function(build) {
            if (build) Store.change(id, { build: build })
            if (page) page.refresh()
        })
    }
    function copy(kind) {
        saveTimer.stop()
        saveNotes()
        Clipboard.text = prompts[kind] || ""
        copied = kind
    }

    Component.onCompleted: {
        notesField.text = picture().notes || ""
        styleField.text = picture().style || ""
        refresh()
        // How the sheet describes them, for a character with one.
        if (c && c.pdf) Store.py.call("sailsheet.sheet", ["appearance", c.pdf], function(r) {
            if (r && r.ok) { page.appearance = r.appearance || {}; page.refresh() }
        })
    }
    Component.onDestruction: if (saveTimer.running) saveNotes()

    Timer { id: saveTimer; interval: 800; onTriggered: page.saveNotes() }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingSmall

            PageHeader { title: qsTr("Picture prompt"); description: page.c ? page.c.name : "" }

            TextArea {
                id: notesField
                width: parent.width
                label: qsTr("Your notes, like a lost arm or new armour")
                placeholderText: label
                onTextChanged: if (activeFocus) saveTimer.restart()
            }
            TextField {
                id: styleField
                width: parent.width
                label: qsTr("Style (leave empty for a storybook painting)")
                placeholderText: label
                onTextChanged: if (activeFocus) saveTimer.restart()
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
                text: page.prompts.portrait || ""
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: page.copied === "portrait" ? qsTr("Copied") : qsTr("Copy portrait prompt")
                onClicked: page.copy("portrait")
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: page.copied === "full" ? qsTr("Copied") : qsTr("Copy full-body prompt")
                onClicked: page.copy("full")
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: qsTr("Paste it into any image generator, save the picture, then choose it from the character's pull-down menu.")
            }
        }
        VerticalScrollDecorator {}
    }
}
