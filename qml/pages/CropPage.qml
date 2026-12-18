import QtQuick 2.5
import Sailfish.Silica 1.0
import "../components"
import "../js/Characters.js" as Chars

// Where the round token sits on the portrait (or the full picture without
// one), as the Omasheet app's crop: drag the circle, set its size, and the
// token is cut again.
Dialog {
    id: page
    property string characterId: ""
    readonly property var raw: Store.rawOf(characterId)
    readonly property var picture: raw && raw.build && raw.build.picture || {}
    readonly property bool fromFull: !picture.portrait
    readonly property string source: Chars.pictureUrl(fromFull ? picture.full : picture.portrait, characterId,
                                                      fromFull ? "full" : "portrait", Store.folder)
    property var crop: picture.crop && picture.crop.size ? picture.crop : Store.defaultCrop(fromFull)
    property real cx: Number(crop.x)
    property real cy: Number(crop.y)
    property real size: Number(crop.size)
    property bool cutting: false

    canAccept: source !== "" && !cutting
    onAccepted: Store.cutToken(characterId, { x: cx, y: cy, size: size }, function(ok) {
        if (!ok) Store.notify(qsTr("Couldn't cut the token"), "")
    })

    function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }


    Column {
        width: parent.width
        spacing: Theme.paddingMedium
        DialogHeader { title: qsTr("The token's crop"); acceptText: qsTr("Cut") }

        Item {
            id: frame
            width: parent.width
            height: Math.min(page.height * 0.6, width * 1.4)
            Image {
                id: shown
                anchors.fill: parent
                source: page.source
                autoTransform: true
                fillMode: Image.PreserveAspectFit
                sourceSize.width: 1024
                asynchronous: true
                readonly property real pw: paintedWidth
                readonly property real ph: paintedHeight
                readonly property real offX: (width - pw) / 2
                readonly property real offY: (height - ph) / 2
            }
            Rectangle {
                id: ring
                readonly property real d: page.size * Math.min(shown.pw, shown.ph)
                width: d
                height: d
                radius: d / 2
                color: "transparent"
                border.width: 3
                border.color: Theme.highlightColor
                x: shown.offX + page.clamp(page.cx * shown.pw - d / 2, 0, Math.max(0, shown.pw - d))
                y: shown.offY + page.clamp(page.cy * shown.ph - d / 2, 0, Math.max(0, shown.ph - d))
            }
            MouseArea {
                anchors.fill: parent
                function place(mouse) {
                    if (shown.pw <= 0 || shown.ph <= 0) return
                    page.cx = page.clamp((mouse.x - shown.offX) / shown.pw, 0, 1)
                    page.cy = page.clamp((mouse.y - shown.offY) / shown.ph, 0, 1)
                }
                onPressed: place(mouse)
                onPositionChanged: place(mouse)
            }
        }
        Slider {
            width: parent.width
            minimumValue: 10
            maximumValue: 100
            stepSize: 1
            value: Math.round(page.size * 100)
            label: qsTr("Size")
            valueText: Math.round(value) + " %"
            onValueChanged: page.size = value / 100
        }
        Label {
            x: Theme.horizontalPageMargin
            width: parent.width - 2 * x
            wrapMode: Text.Wrap
            font.pixelSize: Theme.fontSizeExtraSmall
            color: Theme.secondaryColor
            text: qsTr("Tap or drag where the face is. The token shows on the cover and in Omasheet's bar plugin.")
        }
    }
}
