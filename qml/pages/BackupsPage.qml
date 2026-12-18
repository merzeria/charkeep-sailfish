import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

// The copies of the character list kept before each sync and import.
// Putting one back keeps what's there now as a backup first, so it can be
// undone the same way.
Page {
    id: page
    property var list: []
    property bool looked: false

    function look() {
        Store.py.call("sailsheet.backups", [], function(found) { list = found || []; looked = true })
    }
    function restore(name) {
        Store.py.call("sailsheet.restore_backup", [name], function(ok) {
            if (!ok) { Store.notify(qsTr("That backup can't be read"), ""); return }
            // Quietly: the restored hit points aren't healing for the log.
            Store.load(function() { Store.notify(qsTr("Backup put back"), ""); page.look() }, true)
        })
    }
    Component.onCompleted: look()

    SilicaListView {
        anchors.fill: parent
        model: page.list
        header: PageHeader { title: qsTr("Backups") }
        PullDownMenu {
            MenuItem {
                text: qsTr("Back up now")
                onClicked: Store.py.call("sailsheet.back_up", [], function(path) {
                    Store.notify(path ? qsTr("Backed up") : qsTr("Nothing to back up yet"), "")
                    page.look()
                })
            }
        }
        delegate: ListItem {
            id: row
            width: ListView.view.width
            contentHeight: Theme.itemSizeMedium
            onClicked: openMenu()
            menu: ContextMenu {
                MenuItem {
                    text: qsTr("Put this back")
                    onClicked: row.remorseAction(qsTr("Putting back"), function() { page.restore(modelData.name) })
                }
            }
            Column {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                anchors.verticalCenter: parent.verticalCenter
                Label { text: modelData.when; color: row.highlighted ? Theme.highlightColor : Theme.primaryColor }
                Label {
                    text: qsTr("%1 characters").arg(modelData.characters)
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryColor
                }
            }
        }
        ViewPlaceholder {
            enabled: page.looked && page.list.length === 0
            text: qsTr("No backups yet")
            hintText: qsTr("One is kept before each sync and import.")
        }
        VerticalScrollDecorator {}
    }
}
