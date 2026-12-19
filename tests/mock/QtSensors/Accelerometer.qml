import QtQuick 2.0
import Sailfish.Silica 1.0
// MockState.shake(x, y, z) feeds a reading to every active one.
QtObject {
    id: a
    property bool active
    property bool connectedToBackend: true
    property var reading: null
    function feed(r) { if (a.active) a.reading = r }
    Component.onCompleted: MockState.sensors = MockState.sensors.concat([a])
    Component.onDestruction: MockState.sensors = MockState.sensors.filter(function(s) { return s !== a })
}
