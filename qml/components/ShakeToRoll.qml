import QtQuick 2.0
import QtSensors 5.0

// Says when the phone is shaken: a jolt past about twice gravity, at most
// once a second, so one shake is one roll.
Item {
    id: shake
    signal shaken()
    property double last: 0
    readonly property real threshold: 22   // m/s²; resting is 9.8

    Accelerometer {
        active: true
        onReadingChanged: {
            var r = reading
            if (!r) return
            var g = Math.sqrt(r.x * r.x + r.y * r.y + r.z * r.z)
            var now = Date.now()
            if (g > shake.threshold && now - shake.last > 1000) {
                shake.last = now
                shake.shaken()
            }
        }
    }
}
