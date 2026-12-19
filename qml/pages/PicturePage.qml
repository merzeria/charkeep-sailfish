import QtQuick 2.5
import Sailfish.Silica 1.0

// A character's portrait and full picture, filling the screen: swipe
// between them, pinch or double-tap to zoom.
Page {
    id: page
    property string name: ""
    // [{title, source}]
    property var pictures: []
    property int index: 0
    allowedOrientations: Orientation.All

    SlideshowView {
        id: slides
        anchors.fill: parent
        model: page.pictures
        currentIndex: page.index
        onCurrentIndexChanged: page.index = currentIndex
        itemWidth: width
        itemHeight: height

        delegate: Flickable {
            id: zoom
            width: slides.itemWidth
            height: slides.itemHeight
            clip: true
            contentWidth: Math.max(width, picture.width * picture.scale)
            contentHeight: Math.max(height, picture.height * picture.scale)
            interactive: picture.scale > 1

            Image {
                id: picture
                anchors.centerIn: parent
                width: zoom.width
                height: zoom.height
                fillMode: Image.PreserveAspectFit
                source: modelData.source
                autoTransform: true
                asynchronous: true
                smooth: true
                transformOrigin: Item.Center
                Behavior on scale { NumberAnimation { duration: 150 } }
            }

            PinchArea {
                anchors.fill: parent
                pinch.target: picture
                pinch.minimumScale: 1
                pinch.maximumScale: 4
                MouseArea {
                    anchors.fill: parent
                    onDoubleClicked: picture.scale = picture.scale > 1 ? 1 : 2.5
                }
            }
        }
    }

    Label {
        anchors { bottom: parent.bottom; bottomMargin: Theme.paddingLarge; horizontalCenter: parent.horizontalCenter }
        visible: page.pictures.length > 0
        color: Theme.highlightColor
        font.pixelSize: Theme.fontSizeSmall
        text: page.pictures.length ? page.name + " · " + page.pictures[page.index].title
                                     + (page.pictures.length > 1 ? "  (" + (page.index + 1) + "/" + page.pictures.length + ")" : "") : ""
    }
}
