import QtQuick 2.0
Item { width: parent ? parent.width : 0; height: 100; property string label; property real minimumValue: 0; property real maximumValue: 1; property real stepSize: 0; property real value: 0; property string valueText; property bool down: false; signal released() }
