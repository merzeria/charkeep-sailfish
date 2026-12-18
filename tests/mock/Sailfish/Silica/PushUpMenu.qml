import QtQuick 2.0
Item { id: m; property bool busy; default property alias items: holder.data; Item { id: holder } function pick(text) { for (var i = 0; i < holder.children.length; i++) if (holder.children[i].text === text) { holder.children[i].clicked(); return true } console.log("Error: no menu item " + text); return false } }
