import QtQuick 2.0
// A page stack and room for the cover, enough to drive pages in tests.
Item {
    id: w
    width: 540; height: 960
    property Component initialPage
    property var cover
    property int allowedOrientations: 0
    property int defaultAllowedOrientations: 1
    property alias pageStack: stack
    default property alias content: extra.data
    Item {
        id: stack
        anchors.fill: parent
        property var pages: []
        property int depth: pages.length
        property var currentPage: pages.length ? pages[pages.length - 1] : null
        function make(page, props) {
            var comp = page && page.createObject !== undefined ? page : Qt.createComponent(page)
            if (comp.status === Component.Error) { console.log("Error: " + comp.errorString()); return null }
            var p = comp.createObject(stack, props || {})
            if (!p) console.log("Error: could not create " + page)
            return p
        }
        function push(page, props) {
            var p = make(page, props)
            if (p) { if (currentPage) currentPage.visible = false; pages = pages.concat([p]) }
            return p
        }
        function pop() { var p = currentPage; pages = pages.slice(0, -1); if (p) p.destroy(); if (currentPage) currentPage.visible = true }
        function replace(page, props) { var p = currentPage; pages = pages.slice(0, -1); if (p) p.destroy(); return push(page, props) }
    }
    Item { id: extra; anchors.fill: parent; z: 10 }
    Component.onCompleted: {
        MockState.stack = stack
        MockState.window = w
        if (initialPage) stack.push(initialPage)
        if (cover) { var c = Qt.createComponent(cover); if (c.status === Component.Error) console.log("Error: " + c.errorString()); else MockState.cover = c.createObject(w) }
    }
}
