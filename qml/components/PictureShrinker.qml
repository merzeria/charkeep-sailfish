import QtQuick 2.5

// A picture saved again, turned upright as the camera meant it and then by
// `turn` degrees clockwise, at most `longest` pixels on its long side: what
// a printable card, the desktop app and every page can show as it is.
// Keep it in the window, out of sight: it must be there to be grabbed.
Item {
    id: shrinker
    property var pending: null
    property int turn: 0
    property int longest: 1600
    readonly property bool sideways: turn % 180 !== 0
    readonly property real scaleBy: picture.implicitWidth > 0 ? Math.min(1, longest / Math.max(picture.implicitWidth, picture.implicitHeight)) : 1
    readonly property real pw: Math.max(1, Math.round(picture.implicitWidth * scaleBy))
    readonly property real ph: Math.max(1, Math.round(picture.implicitHeight * scaleBy))
    width: sideways ? ph : pw
    height: sideways ? pw : ph

    Image {
        id: picture
        anchors.centerIn: parent
        width: shrinker.pw
        height: shrinker.ph
        rotation: shrinker.turn
        autoTransform: true
        asynchronous: false
        cache: false
        smooth: true
        sourceSize.width: 2048
        sourceSize.height: 2048
        onStatusChanged: shrinker.go()
    }

    // then(path), or "" when the picture couldn't be read. options:
    // {turn: degrees clockwise, longest: pixels}.
    function make(source, path, then, options) {
        var o = options || {}
        pending = { path: path, then: then }
        turn = ((Number(o.turn) || 0) % 360 + 360) % 360
        longest = Number(o.longest) || 1600
        if (picture.source == source && picture.status === Image.Ready) go()
        else picture.source = source
    }
    function go() {
        if (!pending) return
        if (picture.status === Image.Error) { var failed = pending; pending = null; failed.then(""); return }
        if (picture.status !== Image.Ready) return
        var job = pending
        pending = null
        if (!shrinker.grabToImage(function(result) { job.then(result.saveToFile(job.path) ? job.path : "") },
                                  Qt.size(width, height))) job.then("")
    }
}
