import QtQuick 2.0
// Tests turn "EnterKey.onClicked:" into "onEnterClicked:" (the real one is
// an attached property, which QML alone can't make).
TextInput {
    width: parent ? parent.width : 0; height: 80
    property string label; property string placeholderText; property bool labelVisible: true
    signal enterClicked()
}
