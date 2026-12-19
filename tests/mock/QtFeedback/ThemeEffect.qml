import QtQuick 2.0
import Sailfish.Silica 1.0
QtObject {
    enum Effect { Basic, Press }
    property int effect
    function play() { MockState.taps++ }
}
