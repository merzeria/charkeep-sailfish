import QtQuick 2.0
import Nemo.KeepAlive 1.1

// Keeps the screen lit while it's loaded: the window loads it while
// SailSheet is in front and Options' switch is on.
Item {
    DisplayBlanking { preventBlanking: true }
}
