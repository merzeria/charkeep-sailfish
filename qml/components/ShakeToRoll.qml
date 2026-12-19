import QtQuick 2.0
import QtSensors 5.0

// Says when the phone is shaken: a jolt past `threshold` (resting is 9.8
// m/s², gravity), at most once a second, so one shake is one roll. Also
// whether the sensor answers, for the dice tray to say when it doesn't.
Item {
    id: shake
    signal shaken()
    property double last: 0
    readonly property real threshold: 24.5   // 2.5 g
    readonly property bool connected: sensor.connectedToBackend
    property bool reading: false   // a reading has come in
    property bool silent: false    // and none had after a few seconds

    Timer {
        interval: 3000
        running: !shake.reading
        onTriggered: shake.silent = true
    }

    Accelerometer {
        id: sensor
        active: true
        onReadingChanged: {
            var r = reading
            if (!r) return
            shake.reading = true
            shake.silent = false
            var g = Math.sqrt(r.x * r.x + r.y * r.y + r.z * r.z)
            var now = Date.now()
            if (g > shake.threshold && now - shake.last > 1000) {
                shake.last = now
                shake.shaken()
            }
        }
    }
}
