import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../js/Characters.js" as Chars
import "../js/Resources.js" as Res

// Everyone in the list. Tap one for their sheet; pull down to import a
// character shared from Omasheet, or for the dice.
Page {
    id: page

    SilicaListView {
        id: list
        anchors.fill: parent
        model: Store.characters

        header: PageHeader { title: "SailSheet"; description: Store.sample ? qsTr("Sample characters · yours are kept as they are") : "" }

        PullDownMenu {
            MenuItem {
                text: Store.sample ? qsTr("Back to my characters") : qsTr("Try the sample characters")
                onClicked: Store.useSample(!Store.sample)
            }
            MenuItem {
                text: qsTr("Backups")
                onClicked: pageStack.push(Qt.resolvedUrl("BackupsPage.qml"))
            }
            MenuItem {
                text: qsTr("Rules reference")
                onClicked: pageStack.push(Qt.resolvedUrl("ReferencePage.qml"))
            }
            MenuItem {
                text: qsTr("Session log")
                onClicked: pageStack.push(Qt.resolvedUrl("SessionLogPage.qml"))
            }
            MenuItem {
                text: qsTr("Party and initiative")
                visible: Store.characters.length > 0
                onClicked: pageStack.push(Qt.resolvedUrl("PartyPage.qml"))
            }
            MenuItem {
                text: qsTr("Sync with computer")
                visible: !Store.sample
                onClicked: pageStack.push(Qt.resolvedUrl("SyncPage.qml"))
            }
            MenuItem {
                text: qsTr("Dice")
                onClicked: pageStack.push(Qt.resolvedUrl("DicePage.qml"))
            }
            MenuItem {
                text: qsTr("New character")
                onClicked: pageStack.push(Qt.resolvedUrl("BuilderPage.qml"))
            }
            MenuItem {
                text: qsTr("Add character")
                onClicked: pageStack.push(Qt.resolvedUrl("ImportPage.qml"))
            }
        }

        ViewPlaceholder {
            enabled: Store.ready && Store.characters.length === 0
            text: qsTr("No characters yet")
            hintText: qsTr("Pull down to make a new character, or to add a character sheet PDF from D&D Beyond or a character shared from Omasheet on your computer (Ctrl+E), put in this phone's Downloads or Documents.")
        }

        delegate: ListItem {
            id: item
            contentHeight: Theme.itemSizeLarge
            property var c: modelData
            property var pictures: Chars.picturesOf(c, Store.folder)

            onClicked: pageStack.push(Qt.resolvedUrl("CharacterPage.qml"), { characterId: c.id })

            menu: ContextMenu {
                MenuItem {
                    text: qsTr("Remove")
                    onClicked: {
                        var id = item.c.id
                        item.remorseAction(qsTr("Removing"), function() { Store.remove(id) })
                    }
                }
            }

            Image {
                id: token
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.iconSizeLarge
                height: width
                sourceSize.width: width
                sourceSize.height: height
                fillMode: Image.PreserveAspectCrop
                source: item.pictures.token || item.pictures.portrait
                visible: source != ""
                asynchronous: true
            }
            Rectangle {
                anchors.fill: token
                radius: width / 2
                color: Theme.rgba(Theme.highlightBackgroundColor, 0.3)
                visible: !token.visible
                Label {
                    anchors.centerIn: parent
                    text: item.c.name.charAt(0).toUpperCase()
                    font.pixelSize: Theme.fontSizeLarge
                }
            }

            Column {
                anchors {
                    left: token.right; leftMargin: Theme.paddingLarge
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: item.c.name
                    truncationMode: TruncationMode.Fade
                    color: item.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: {
                        var parts = []
                        var cls = Res.classText(item.c)
                        if (cls) parts.push(cls)
                        if (item.c.hp && item.c.hp.max > 0)
                            parts.push(qsTr("HP %1/%2").arg(item.c.hp.current).arg(item.c.hp.max)
                                       + (item.c.hp.temp > 0 ? " +" + item.c.hp.temp : ""))
                        return parts.join(" · ")
                    }
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeSmall
                    color: item.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
                }
            }
        }

        VerticalScrollDecorator {}
    }

    Label {
        visible: Store.error !== ""
        text: Store.error
        anchors { bottom: parent.bottom; margins: Theme.horizontalPageMargin; horizontalCenter: parent.horizontalCenter }
        color: Theme.errorColor
        wrapMode: Text.Wrap
        width: parent.width - 2 * Theme.horizontalPageMargin
    }
}
