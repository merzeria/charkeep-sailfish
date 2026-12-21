import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../js/Characters.js" as Chars

// A character's features and traits, from the sheet (as D&D Beyond writes
// them, by class, species and feats) and those added in Character Keeper. Tap one
// to read what it does.
Page {
    id: page
    property string characterId: ""
    property var c: Store.character(characterId)
    property var entry: c ? Store.traits[c.id] : null
    property bool showHidden: false
    property var sections: Store.featureSections(c, showHidden)
    property int hiddenCount: c ? Chars.ownFeatures(c).hidden.length : 0
    property var open: ({})

    Component.onCompleted: Store.loadTraits(c)

    function toggle(key) {
        open = Store.withKey(open, key, open[key] ? undefined : true)
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            visible: page.hiddenCount > 0 || page.showHidden
            MenuItem {
                text: page.showHidden ? qsTr("Leave hidden features out") : qsTr("Show hidden features (%1)").arg(page.hiddenCount)
                onClicked: page.showHidden = !page.showHidden
            }
        }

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
                            menu: feature.f.own || feature.f.name === "" ? null : hideMenu
                            Component {
                                id: hideMenu
                                ContextMenu {
                                    MenuItem {
                                        text: feature.f.hidden ? qsTr("Show it again") : qsTr("Hide it")
                                        onClicked: Store.edit(page.characterId, "hide_feature", [feature.f.name, !feature.f.hidden])
                                    }
                                }
                            }
                            Column {
                                id: body
                                x: Theme.horizontalPageMargin
                                y: Theme.paddingMedium
                                width: feature.width - 2 * x
                                Label {
                                    width: parent.width
                                    text: (feature.f.hidden ? qsTr("(hidden) ") : "") + feature.f.name + (feature.hasMore && !feature.isOpen ? " …" : "")
                                    opacity: feature.f.hidden ? 0.6 : 1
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
