import QtQuick 2.0
// Like Silica's: children go into contentItem.
MouseArea {
    width: parent ? parent.width : 0
    property real contentHeight: 80
    height: contentHeight
    property var menu
    property bool down: pressed
    property bool highlighted: down
    default property alias content: inner.data
    property alias contentItem: inner
    Item { id: inner; anchors.fill: parent }
    function remorseAction(text, action) { action() }
    function openMenu() {}
}
