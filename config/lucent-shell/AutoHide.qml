// Whether an auto-hiding dock or panel is out. It stays out while it is in use
// (`busy`: a menu open, an icon being dragged), and always with `active` false.

import QtQuick

Item {
    id: root

    property bool active: false
    property bool hovered: false
    property bool busy: false
    property bool revealed: true

    function update() {
        if (!active || hovered || busy) {
            hideTimer.stop();
            revealed = true;
        } else {
            hideTimer.restart();
        }
    }

    onActiveChanged: update()
    onHoveredChanged: update()
    onBusyChanged: update()
    // Out for a moment at login, then away, so it is seen to exist.
    Component.onCompleted: update()

    Timer {
        id: hideTimer
        interval: 400
        onTriggered: root.revealed = false
    }
}
