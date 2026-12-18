pragma Singleton
import QtQuick 2.0
QtObject {
    property color primaryColor: "white"; property color secondaryColor: "#aaa"
    property color highlightColor: "cyan"; property color secondaryHighlightColor: "#088"
    property color highlightBackgroundColor: "teal"; property color highlightDimmerColor: "#022"
    property color errorColor: "red"
    property int fontSizeExtraSmall: 20; property int fontSizeSmall: 24; property int fontSizeMedium: 28
    property int fontSizeLarge: 40; property int fontSizeExtraLarge: 50; property int fontSizeHuge: 64
    property int paddingSmall: 6; property int paddingMedium: 12; property int paddingLarge: 24
    property int horizontalPageMargin: 24
    property int itemSizeExtraSmall: 70; property int itemSizeSmall: 80; property int itemSizeMedium: 100
    property int itemSizeLarge: 110; property int itemSizeExtraLarge: 130; property int iconSizeLarge: 96
    function rgba(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }
}
