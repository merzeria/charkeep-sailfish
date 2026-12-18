import QtQuick 2.0
// Like Silica's: accept() runs onAccepted when canAccept.
Item {
    width: 540; height: 960
    property bool canAccept: true
    signal accepted()
    signal rejected()
    function accept() { if (canAccept) { accepted(); MockState.stack.pop() } }
    function reject() { rejected(); MockState.stack.pop() }
}
