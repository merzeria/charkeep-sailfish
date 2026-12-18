import QtQuick 2.5

// A picture saved again as a JPEG of at most 1600 pixels, turned upright
// as the camera meant it: what a printable card can show as it is.
// Keep it in the window, out of sight: it must be there to be grabbed.
Item {
    id: shrinker
    property var pending: null
    readonly property real scaleBy: picture.implicitWidth > 0 ? Math.min(1, 1600 / Math.max(picture.implicitWidth, picture.implicitHeight)) : 1
    width: Math.max(1, Math.round(picture.implicitWidth * scaleBy))
    height: Math.max(1, Math.round(picture.implicitHeight * scaleBy))

    Image {
        id: picture
        anchors.fill: parent
        autoTransform: true
        asynchronous: false
        cache: false
        smooth: true
        sourceSize.width: 2048
        sourceSize.height: 2048
        onStatusChanged: shrinker.go()
    }

    // then(path), or "" when the picture couldn't be read.
    function make(source, path, then) {
        pending = { path: path, then: then }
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
