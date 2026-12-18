import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

// The rules looked up most at the table, from the Omasheet app's rules.json:
// conditions, exhaustion under both rules, cover, typical DCs and the rest.
Page {
    id: page
    property string search: ""
    readonly property var lists: Store.ruleLists

    function matches(row) {
        var q = search.trim().toLowerCase()
        return q === "" || String(row.name).toLowerCase().indexOf(q) >= 0 || String(row.text).toLowerCase().indexOf(q) >= 0
    }
    readonly property var sections: {
        var out = []
        var conditions = (lists.conditions || []).filter(matches)
        if (conditions.length) out.push({ title: qsTr("Conditions"), rows: conditions })
        var ex = lists.exhaustion || {}
        var exRows = []
        if (Array.isArray(ex["2014"]))
            exRows.push({ name: qsTr("2014 rules"), text: ex["2014"].map(function(t, i) { return (i + 1) + ". " + t }).join("\n") })
        if (ex["2024"]) exRows.push({ name: qsTr("2024 rules"), text: String(ex["2024"]) })
        exRows = exRows.filter(matches)
        if (exRows.length) out.push({ title: qsTr("Exhaustion"), rows: exRows })
        var more = lists.reference || []
        for (var i = 0; i < more.length; i++) {
            var rows = (more[i].rows || []).filter(matches)
            if (rows.length) out.push({ title: more[i].title, rows: rows })
        }
        return out
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            PageHeader { title: qsTr("Rules reference") }
            SearchField {
                width: parent.width
                placeholderText: qsTr("Search")
                onTextChanged: page.search = text
            }
            Repeater {
                model: page.sections
                Column {
                    width: column.width
                    SectionHeader { text: modelData.title }
                    Repeater {
                        model: modelData.rows
                        Column {
                            x: Theme.horizontalPageMargin
                            width: column.width - 2 * x
                            Label {
                                width: parent.width
                                wrapMode: Text.Wrap
                                color: Theme.highlightColor
                                text: modelData.name
                            }
                            Label {
                                width: parent.width
                                wrapMode: Text.Wrap
                                textFormat: Text.PlainText
                                font.pixelSize: Theme.fontSizeSmall
                                text: modelData.text
                            }
                            Item { width: 1; height: Theme.paddingMedium }
                        }
                    }
                }
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: page.lists.about || ""
            }
        }
        VerticalScrollDecorator {}
    }
}
