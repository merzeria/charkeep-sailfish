import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

// One of a list: a class, species or background for the builder. With
// catalog set ("species" or "background"), the list is every entry the D&D
// 5e Wiki, the 2024 wiki and Open5e have for the rules, read through the
// Omasheet app's sheet.py. Picking one calls picked(item) and goes back.
Page {
    id: page
    property string title
    property var items: []          // {key, title, detail}
    property string catalog: ""
    property string rules: "2024"
    property bool loading: false
    property string failure: ""
    property string search: ""
    signal picked(var item)

    readonly property var shown: {
        var q = search.trim().toLowerCase()
        if (q === "") return items
        return items.filter(function(it) {
            return String(it.title).toLowerCase().indexOf(q) >= 0 || String(it.detail || "").toLowerCase().indexOf(q) >= 0
        })
    }

    function sourceName(from) {
        return from === "open5e" ? "Open5e" : from === "wikidot" ? "dnd2024.wikidot.com" : qsTr("D&D 5e Wiki")
    }

    function load() {
        loading = true
        failure = ""
        Store.py.call("sailsheet.sheet", ["catalog", catalog, "--rules", rules], function(r) {
            loading = false
            if (!r || !r.ok) {
                failure = qsTr("The wikis and Open5e couldn't be reached.")
                return
            }
            items = (r.entries || []).map(function(e) {
                return { key: e.ref, title: e.name, detail: page.sourceName(e.from) + (e.group && e.group !== "D&D 5e Wiki" ? " · " + e.group : ""), entry: e }
            })
        })
    }

    function pick(item) {
        picked(item)
        pageStack.pop()
    }

    Component.onCompleted: if (catalog !== "") load()

    SilicaListView {
        anchors.fill: parent
        model: page.shown

        header: Column {
            width: page.width
            PageHeader { title: page.title }
            SearchField {
                width: parent.width
                placeholderText: qsTr("Search")
                visible: page.items.length > 12
                onTextChanged: page.search = text
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                text: page.failure
                visible: text !== ""
                wrapMode: Text.Wrap
                color: Theme.errorColor
            }
        }

        delegate: BackgroundItem {
            id: row
            width: ListView.view.width
            height: Math.max(Theme.itemSizeSmall, rowText.height + 2 * Theme.paddingMedium)
            onClicked: page.pick(modelData)
            Column {
                id: rowText
                x: Theme.horizontalPageMargin
                width: row.width - 2 * x
                anchors.verticalCenter: parent.verticalCenter
                Label {
                    width: parent.width
                    text: modelData.title
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: modelData.detail || ""
                    textFormat: Text.PlainText
                    visible: text !== ""
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                }
            }
        }

        BusyIndicator {
            anchors.centerIn: parent
            size: BusyIndicatorSize.Large
            running: page.loading
        }

        ViewPlaceholder {
            enabled: !page.loading && page.shown.length === 0
            text: page.search !== "" ? qsTr("Nothing by that name") : qsTr("Nothing to pick")
        }

        VerticalScrollDecorator {}
    }
}
