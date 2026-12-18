import QtQuick 2.5

// Cuts the square for a round token from a picture, as the Omasheet app
// does (makeToken): crop {x, y, size} as fractions, the square scaled to
// 320 pixels, grabbed to a PNG; sailsheet.make_token makes it round.
// Keep it in a page, out of sight: it must be in the window to be grabbed.
Item {
    id: maker
    width: 320
    height: 320
    clip: true
    property string source: ""
    property var crop: ({ x: 0.5, y: 0.4, size: 0.8 })
    property var pending: null

    function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }

    Image {
        id: picture
        source: maker.source
        autoTransform: true
        asynchronous: false
        cache: false
        smooth: true
        sourceSize.width: 2048
        sourceSize.height: 2048
        readonly property real w: implicitWidth
        readonly property real h: implicitHeight
        readonly property real side: Math.max(1, maker.clamp(Number(maker.crop.size) || 0.8, 0.1, 1) * Math.min(w, h))
        readonly property real scaleBy: 320 / side
        width: w * scaleBy
        height: h * scaleBy
        x: -maker.clamp(maker.clamp(Number(maker.crop.x), 0, 1) * w - side / 2, 0, Math.max(0, w - side)) * scaleBy
        y: -maker.clamp(maker.clamp(Number(maker.crop.y), 0, 1) * h - side / 2, 0, Math.max(0, h - side)) * scaleBy
        onStatusChanged: maker.go()
    }

    // then(path) with the grabbed square, or "" when it couldn't be read.
    function make(source, crop, path, then) {
        pending = { path: path, then: then }
        maker.crop = crop
        if (maker.source === source && picture.status === Image.Ready) go()
        else maker.source = source
    }
    function go() {
        if (!pending) return
        if (picture.status === Image.Error) { var failed = pending; pending = null; failed.then(""); return }
        if (picture.status !== Image.Ready) return
        var job = pending
        pending = null
        var grabbed = maker.grabToImage(function(result) {
            job.then(result.saveToFile(job.path) ? job.path : "")
        }, Qt.size(320, 320))
        if (!grabbed) job.then("")
    }
}
