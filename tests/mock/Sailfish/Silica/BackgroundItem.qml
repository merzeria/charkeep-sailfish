import QtQuick 2.0
MouseArea {
    width: parent ? parent.width : 0; height: 80
    property bool down: pressed
    property bool highlighted: down
    property bool _debugClickable: true
}
