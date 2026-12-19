import QtQuick 2.0
import QtFeedback 5.0

// A tap felt for a roll, and a longer buzz for a natural 20 or 1.
Item {
    function buzz(hard) {
        if (hard) strong.start()
        else tap.play()
    }
    ThemeEffect { id: tap; effect: ThemeEffect.Press }
    HapticsEffect { id: strong; intensity: 1.0; duration: 300 }
}
