pragma Singleton
import QtQuick 2.0
QtObject {
    property var stack: null; property var window: null; property var cover: null
    // The phone's stand-ins: screen kept lit, taps and buzzes felt, sensors fed.
    property bool awake: false
    property int taps: 0
    property int buzzes: 0
    property var sensors: []
    function shake(x, y, z) { for (var i = 0; i < sensors.length; i++) if (sensors[i]) sensors[i].feed({ x: x, y: y, z: z }) }
}
