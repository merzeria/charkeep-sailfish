import QtQuick 2.0
import Sailfish.Silica 1.0
import "pages"
import "components"

// Character Keeper at the table, on a Sailfish OS phone. The state lives
// in the Store singleton; the window shows pages and the roll banner.
ApplicationWindow {
    id: window
    initialPage: Component { CharactersPage {} }
    cover: Qt.resolvedUrl("cover/CoverPage.qml")
    allowedOrientations: defaultAllowedOrientations

    // What was just rolled, over whatever page is open.
    RollBanner { id: banner }

    // Cuts tokens for Store.cutToken, out of sight; kept here so a page
    // closing doesn't stop one being cut.
    TokenMaker {
        x: -4000
        Component.onCompleted: Store.tokenMaker = this
    }
    PictureShrinker {
        x: -8000
        Component.onCompleted: Store.shrinker = this
    }

    // The phone at the table: the screen kept lit while Character Keeper is in
    // front, and a buzz on rolls; each as Options' switches say.
    Loader {
        active: Store.settings.keepAwake && Qt.application.state === Qt.ApplicationActive
        source: "components/KeepAwake.qml"
    }
    Loader {
        active: Store.settings.buzz
        source: "components/Buzz.qml"
        onItemChanged: Store.buzzer = item
    }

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
