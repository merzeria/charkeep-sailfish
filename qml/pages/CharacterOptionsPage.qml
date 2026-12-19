import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

// What a character page offers besides play: the sheet, pictures, cards
// and sharing. The actions are the character page's own (owner), so they
// behave the same from here.
Page {
    id: page
    property var owner
    readonly property var c: owner ? owner.c : null
    readonly property bool sheet: !!c && c.pdf !== ""
    readonly property bool hasPicture: !!owner && owner.portraitSource !== ""

    RemorsePopup { id: remorse }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            PageHeader { title: qsTr("Options"); description: page.c ? page.c.name : "" }

            SectionHeader { text: qsTr("Sheet") }
            OptionItem {
                visible: page.sheet
                title: qsTr("Open the sheet")
                detail: qsTr("The PDF, in the document viewer")
                onClicked: page.owner.openSheet()
            }
            OptionItem {
                visible: page.sheet
                title: qsTr("Read the sheet again")
                detail: qsTr("After it changed on the computer")
                onClicked: page.owner.readSheet()
            }
            OptionItem {
                title: page.sheet ? qsTr("Write to the sheet") : qsTr("Make a printable sheet")
                detail: page.sheet ? qsTr("Equipment, and what was added here, onto the PDF")
                                   : qsTr("The official 5e sheet, filled in, which becomes theirs")
                onClicked: page.sheet ? page.owner.writeSheet() : page.owner.makeSheet()
            }

            SectionHeader { text: qsTr("Pictures") }
            OptionItem {
                visible: page.hasPicture
                title: qsTr("Show the pictures")
                onClicked: page.owner.showPictures()
            }
            OptionItem {
                title: page.owner && page.owner.pictures.portrait ? qsTr("Another portrait") : qsTr("Choose a portrait")
                detail: qsTr("From the gallery or the camera")
                onClicked: page.owner.choosePicture("portrait")
            }
            OptionItem {
                title: page.owner && page.owner.pictures.full ? qsTr("Another full picture") : qsTr("Choose a full picture")
                detail: qsTr("From head to toe")
                onClicked: page.owner.choosePicture("full")
            }
            OptionItem {
                visible: page.hasPicture
                title: qsTr("The token's crop")
                detail: qsTr("Where the round picture sits on the portrait")
                onClicked: pageStack.push(Qt.resolvedUrl("CropPage.qml"), { characterId: page.c.id })
            }
            OptionItem {
                title: qsTr("Picture prompt")
                detail: qsTr("For any image generator, to make a picture of them")
                onClicked: pageStack.push(Qt.resolvedUrl("PromptPage.qml"), { characterId: page.c.id })
            }
            OptionItem {
                visible: page.hasPicture
                title: qsTr("Remove the pictures")
                onClicked: remorse.execute(qsTr("Removing the pictures"), function() { page.owner.removePictures() })
            }

            SectionHeader { text: qsTr("Print and share") }
            OptionItem {
                title: qsTr("Make a character card")
                detail: qsTr("One page to show the table who they are")
                onClicked: page.owner.makeCard()
            }
            OptionItem {
                title: qsTr("Share as a file")
                detail: qsTr("An .omasheet file with the sheet and pictures, in Documents/Omasheet")
                onClicked: page.owner.share()
            }

            SectionHeader { text: qsTr("Help"); visible: guideItem.visible }
            OptionItem {
                id: guideItem
                visible: !!page.owner && page.owner.guide !== ""
                title: qsTr("Guide to playing a %1").arg(page.c ? page.c.className : "")
                detail: qsTr("Opens in the browser")
                onClicked: Qt.openUrlExternally(page.owner.guide)
            }
        }
        VerticalScrollDecorator {}
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: !!page.owner && page.owner.reading
    }
}
