import QtQuick 2.0
import Sailfish.Silica 1.0
import "pages"
import "components"

// SailSheet: Omasheet at the table, on a Sailfish OS phone. The state lives
// in the Store singleton; the window shows pages and the roll banner.
ApplicationWindow {
    id: window
    initialPage: Component { CharactersPage {} }
    cover: Qt.resolvedUrl("cover/CoverPage.qml")
    allowedOrientations: defaultAllowedOrientations

    // What was just rolled, over whatever page is open.
    RollBanner { id: banner }

    Connections {
        target: Store
        // A page that lists the rolls itself (the dice tray) needs no banner
        // for them; messages without a total still show.
        onShown: {
            var p = pageStack.currentPage
            if (total !== "" && p && p.showsRolls === true) return
            banner.show(label, total, detail)
        }
    }
}
