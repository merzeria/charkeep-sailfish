import QtQuick 2.0
Item { property int allowedOrientations: 0;
    anchors.fill: parent
    property var pageStack: MockState.stack
    property int orientation: 1
}
