import QtQuick 2.0
import Sailfish.Silica 1.0
QtObject { property bool preventBlanking; onPreventBlankingChanged: MockState.awake = preventBlanking; Component.onDestruction: MockState.awake = false }
