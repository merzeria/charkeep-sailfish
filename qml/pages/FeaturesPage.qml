import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../js/Characters.js" as Chars

// A character's features and traits, from the sheet (as D&D Beyond writes
// them, by class, species and feats) and those added in Omasheet. Tap one
// to read what it does.
Page {
    id: page
    property string characterId: ""
    property var c: Store.character(characterId)
    property var entry: c ? Store.traits[c.id] : null
    property var sections: Store.featureSections(c)
    property var open: ({})

    Component.onCompleted: Store.loadTraits(c)

    function toggle(key) {
        open = Store.withKey(open, key, open[key] ? undefined : true)
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            PageHeader {
                title: qsTr("Features")
                description: page.c ? page.c.name : ""
            }

            Repeater {
                model: page.sections
                Column {
                    id: section
                    width: column.width
                    property int sectionIndex: index
                    SectionHeader { text: modelData.title }
                    Repeater {
                        model: modelData.features
                        ListItem {
                            id: feature
                            width: column.width
                            property var f: modelData
                            property string key: section.sectionIndex + "/" + index
                            property bool isOpen: !!page.open[key]
                            property bool hasMore: f.text !== "" || f.options.length > 0
                            contentHeight: body.height + 2 * Theme.paddingMedium
                            onClicked: if (hasMore) page.toggle(key)
                            Column {
                                id: body
                                x: Theme.horizontalPageMargin
                                y: Theme.paddingMedium
                                width: feature.width - 2 * x
                                Label {
                                    width: parent.width
                                    text: feature.f.name + (feature.hasMore && !feature.isOpen ? " …" : "")
                                    wrapMode: Text.Wrap
                                    color: feature.highlighted || feature.isOpen ? Theme.highlightColor : Theme.primaryColor
                                }
                                Label {
                                    width: parent.width
                                    text: [feature.f.source].concat(feature.f.uses).filter(function(t) { return t !== "" }).join(" · ")
                                    visible: text !== ""
                                    wrapMode: Text.Wrap
                                    font.pixelSize: Theme.fontSizeExtraSmall
                                    color: Theme.secondaryHighlightColor
                                }
                                Label {
                                    width: parent.width
                                    visible: feature.isOpen && feature.f.text !== ""
                                    text: feature.f.text
                                    wrapMode: Text.Wrap
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: Theme.secondaryColor
                                }
                                Repeater {
                                    model: feature.isOpen ? feature.f.options : []
                                    Label {
                                        width: body.width
                                        text: "• " + modelData.name + (modelData.uses.length ? " (" + modelData.uses.join(", ") + ")" : "")
                                              + (modelData.text ? ": " + modelData.text : "")
                                        wrapMode: Text.Wrap
                                        font.pixelSize: Theme.fontSizeSmall
                                        color: Theme.secondaryColor
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        ViewPlaceholder {
            enabled: !!page.c && page.sections.length === 0 && !(page.entry && page.entry.loading)
            text: page.entry && page.entry.failed ? qsTr("Couldn't read the features on the sheet") : qsTr("No features")
        }

        VerticalScrollDecorator {}
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: !!page.entry && page.entry.loading
    }
}
