import QtQuick 2.0
import Sailfish.Silica 1.0
QtObject { property real intensity; property int duration; function start() { MockState.buzzes++ } }
