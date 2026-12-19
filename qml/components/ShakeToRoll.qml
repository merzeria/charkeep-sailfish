import QtQuick 2.0
import QtSensors 5.0

// Says when the phone is shaken: a jolt past `threshold` (resting is 9.8
// m/s², gravity), at most once a second, so one shake is one roll. Also
// what the dice tray shows about it: whether the sensor answers, and the
// strongest jolt in the last two seconds.
Item {
    id: shake
    signal shaken()
    property double last: 0
    property real threshold: 20
    readonly property bool connected: sensor.connectedToBackend
    property bool reading: false   // a reading has come in
    property real peak: 0
    property double peakAt: 0

    Accelerometer {
        id: sensor
        active: true
        onReadingChanged: {
            var r = reading
            if (!r) return
            shake.reading = true
            var g = Math.sqrt(r.x * r.x + r.y * r.y + r.z * r.z)
            var now = Date.now()
            if (g > shake.peak || now - shake.peakAt > 2000) {
                shake.peak = g
                shake.peakAt = now
            }
            if (g > shake.threshold && now - shake.last > 1000) {
                shake.last = now
                shake.shaken()
            }
        }
    }
}
