import QtQuick 2.0
// Like Silica's: what's declared inside goes into contentItem, so a child's
// `parent` is the content item, never the BackgroundItem itself.
MouseArea {
    width: parent ? parent.width : 0; height: 80
    property bool down: pressed
    property bool highlighted: down
    default property alias content: inner.data
    property alias contentItem: inner
    Item { id: inner; anchors.fill: parent }
}
