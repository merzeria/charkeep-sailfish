import QtQuick 2.5
import Sailfish.Silica 1.0
import "../components"
import "../js/Characters.js" as Chars

// Where the round token sits on the portrait (or the full picture without
// one), as the Omasheet app's crop: drag the circle, set its size, and the
// token is cut again. A picture lying on its side can be turned here.
Dialog {
    id: page
    property string characterId: ""
    // Read again whenever the list changes: the stored character is edited
    // in place, so rawOf alone wouldn't tell this page about a new picture.
    readonly property var raw: Store.characters ? Store.rawOf(characterId) : null
    readonly property var picture: raw && raw.build && raw.build.picture ? raw.build.picture : {}
    readonly property bool fromFull: !picture.portrait
    readonly property string source: Chars.pictureUrl(fromFull ? picture.full : picture.portrait, characterId,
                                                      fromFull ? "full" : "portrait", Store.folder)
    property var crop: picture.crop && picture.crop.size ? picture.crop : Store.defaultCrop(fromFull)
    property real cx: Number(crop.x)
    property real cy: Number(crop.y)
    property real size: Number(crop.size)
    property bool cutting: false
    property bool turning: false

    canAccept: source !== "" && !cutting && !turning
    onAccepted: Store.cutToken(characterId, { x: cx, y: cy, size: size }, function(ok) {
        if (!ok) Store.notify(qsTr("Couldn't cut the token"), "")
    })

    function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }

    // The picture itself turned, by degrees clockwise: saved that way for
    // the app and the cards too. The circle starts over on the new picture.
    function turn(degrees) {
        turning = true
        Store.turnPicture(characterId, fromFull ? "full" : "portrait", degrees, function(ok) {
            if (!page) return
            page.turning = false
            if (!ok) { Store.notify(qsTr("Couldn't turn the picture"), ""); return }
            var start = Store.defaultCrop(page.fromFull)
            page.cx = start.x
            page.cy = start.y
            page.size = start.size
        })
    }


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
            BusyIndicator {
                anchors.centerIn: parent
                size: BusyIndicatorSize.Large
                running: page.turning
            }
            MouseArea {
                anchors.fill: parent
                enabled: !page.turning
                function place(mouse) {
                    if (shown.pw <= 0 || shown.ph <= 0) return
                    page.cx = page.clamp((mouse.x - shown.offX) / shown.pw, 0, 1)
                    page.cy = page.clamp((mouse.y - shown.offY) / shown.ph, 0, 1)
                }
                onPressed: place(mouse)
                onPositionChanged: place(mouse)
            }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.paddingLarge
            Button {
                text: qsTr("Turn left")
                enabled: page.source !== "" && !page.turning
                onClicked: page.turn(-90)
            }
            Button {
                text: qsTr("Turn right")
                enabled: page.source !== "" && !page.turning
                onClicked: page.turn(90)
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
