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
        onShown: banner.show(label, total, detail)
    }
}
