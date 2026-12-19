import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

// What the app offers besides the characters and play.
Page {
    id: page

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            PageHeader { title: qsTr("Options") }

            SectionHeader { text: qsTr("At the table") }
            OptionItem {
                title: qsTr("Rules reference")
                detail: qsTr("Conditions, exhaustion, cover, typical DCs")
                onClicked: pageStack.push(Qt.resolvedUrl("ReferencePage.qml"))
            }

            SectionHeader { text: qsTr("Your characters") }
            OptionItem {
                title: qsTr("Backups")
                detail: qsTr("A copy is kept before each sync and import; put one back")
                onClicked: pageStack.push(Qt.resolvedUrl("BackupsPage.qml"))
            }
            OptionItem {
                title: Store.sample ? qsTr("Back to my characters") : qsTr("Try the sample characters")
                detail: Store.sample ? qsTr("Leave the sample characters") : qsTr("Three made-up characters to try things on; yours are kept as they are")
                onClicked: {
                    Store.useSample(!Store.sample)
                    pageStack.pop()
                }
            }
        }
        VerticalScrollDecorator {}
    }
}
