import QtQuick 2.0
MouseArea {
    width: parent ? parent.width : 0
    property real contentHeight: 80
    height: contentHeight
    property var menu
    property bool down: pressed
    property bool highlighted: down
    function remorseAction(text, action) { action() }
}
