import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../js/Characters.js" as Chars
import "../js/Resources.js" as Res

// Conditions and exhaustion, kept in extras.table as the app and the bar
// plugin keep them, each with what it does under the character's rules.
Page {
    id: page
    property string characterId: ""
    property var c: Store.character(characterId)
    property var on: c ? Res.conditionsOf(c) : []
    property int exhaustion: c ? Res.exhaustionOf(c) : 0

    function set(extras) { if (extras) Store.change(c.id, { extras: extras }) }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            visible: page.on.length > 0 || page.exhaustion > 0
            MenuItem {
                text: qsTr("Clear all")
                onClicked: {
                    var extras = Res.setExhaustion(page.c, 0)
                    var table = extras.table
                    delete table.conditions
                    page.set(extras)
                }
            }
        }

        Column {
            id: column
            width: parent.width

            PageHeader {
                title: qsTr("Conditions")
                description: page.c ? page.c.name : ""
            }

            SectionHeader { text: qsTr("Exhaustion") }
            Row {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                Repeater {
                    model: 7
                    BackgroundItem {
                        id: level
                        width: parent.width / 7
                        height: Theme.itemSizeSmall
                        highlighted: down || page.exhaustion === index
                        onClicked: page.set(Res.setExhaustion(page.c, index))
                        Label {
                            anchors.centerIn: parent
                            text: index
                            font.pixelSize: Theme.fontSizeLarge
                            color: page.exhaustion === index ? Theme.highlightColor : Theme.primaryColor
                        }
                    }
                }
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: page.exhaustion > 0
                text: page.c ? Res.exhaustionText(page.c) : ""
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.highlightColor
            }

            SectionHeader { text: qsTr("Conditions") }
            Repeater {
                model: Res.CONDITIONS
                TextSwitch {
                    automaticCheck: false
                    checked: page.on.indexOf(modelData.name) >= 0
                    text: modelData.name
                    description: page.c ? Res.conditionText(modelData.name, page.c) : ""
                    onClicked: page.set(Res.toggleCondition(page.c, modelData.name))
                }
            }
        }

        VerticalScrollDecorator {}
    }
}
