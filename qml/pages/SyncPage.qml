import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

// Syncing with Character Keeper on the computer: there, ☰ → Sync with phone shows
// the computer's address and a code to type here. Both lists end up the
// same; what changed on one side only is taken, and where both changed the
// same thing, the table's things (hit points, slots, resources, conditions,
// coins and gear) come from the phone and the rest from the computer.
Page {
    id: page
    property bool busy: false
    property var result: null

    Component.onCompleted: Store.py.call("charkeep.last_host", [], function(host) {
        if (host && address.text === "") address.text = host
    })

    function run() {
        if (busy || address.text.trim() === "" || code.text.length !== 6) return
        busy = true
        result = null
        Store.py.call("charkeep.sync", [address.text.trim(), code.text], function(r) {
            busy = false
            result = r || { ok: false, error: "computer" }
            if (result.ok) {
                Store.spellbooks = ({})
                Store.traits = ({})
                Store.load(null, true)
                code.text = ""
            }
        })
    }

    function errorText(r) {
        return r.error === "code" ? qsTr("The code isn't the one Character Keeper shows. Check it, or open Sync with phone again for a new one.")
             : r.error === "unreachable" ? qsTr("Can't reach Character Keeper at that address. Is its Sync with phone window open, and the phone on the same network? A firewall on the computer may need port 52790 opened.")
             : r.error === "address" ? qsTr("That isn't an address. Type the one Character Keeper shows, like 192.168.0.10.")
             : qsTr("The sync didn't finish; nothing was changed on this phone. (%1)").arg(r.message || r.error)
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium
            enabled: !page.busy

            PageHeader { title: qsTr("Sync with computer") }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
                text: qsTr("In Character Keeper on the computer, open ☰ → Sync with phone. Type the address and code it shows.")
            }

            TextField {
                id: address
                width: parent.width
                label: qsTr("Computer's address")
                placeholderText: qsTr("Address, like 192.168.0.10")
                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhUrlCharactersOnly
                EnterKey.iconSource: "image://theme/icon-m-enter-next"
                EnterKey.onClicked: code.focus = true
            }
            TextField {
                id: code
                width: parent.width
                label: qsTr("Code")
                placeholderText: qsTr("Code, 6 digits")
                inputMethodHints: Qt.ImhDigitsOnly
                validator: RegExpValidator { regExp: /^\d{0,6}$/ }
                EnterKey.enabled: text.length === 6
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: page.run()
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Sync")
                enabled: address.text.trim() !== "" && code.text.length === 6
                onClicked: page.run()
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: !!page.result
                wrapMode: Text.Wrap
                color: page.result && page.result.ok ? Theme.highlightColor : Theme.errorColor
                text: !page.result ? "" : !page.result.ok ? page.errorText(page.result)
                    : [qsTr("Synced."),
                       page.result.added.length ? qsTr("New here: %1.").arg(page.result.added.join(", ")) : "",
                       page.result.changed.length ? qsTr("Changed: %1.").arg(page.result.changed.join(", ")) : "",
                       page.result.removed.length ? qsTr("Removed: %1.").arg(page.result.removed.join(", ")) : "",
                       page.result.updated.length ? qsTr("Updated on the computer: %1.").arg(page.result.updated.join(", ")) : "",
                       page.result.added.length + page.result.changed.length + page.result.removed.length + page.result.updated.length === 0
                           ? qsTr("Both already had the same.") : "",
                       page.result.fetched + page.result.sent > 0
                           ? qsTr("Sheets and pictures: %1 fetched, %2 sent.").arg(page.result.fetched).arg(page.result.sent) : ""]
                      .filter(function(t) { return t !== "" }).join(" ")
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: qsTr("What changed on one side only is kept. Where both changed the same thing, hit points, slots, resources, conditions, coins and gear come from the phone, and the rest from the computer. Both make a backup first.")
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
