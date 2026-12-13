// Panel style: one strip across the screen edge, in one window. The workspaces and
// the dock are at one end, the status modules and the clock at the other.
//
// Auto-hide (Settings.autohide) takes the whole strip off the edge; see
// DockWindow for the input region. The background is on the content rather than
// the window, so that nothing is left drawn at the edge.

import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: panel

    WlrLayershell.namespace: "lucent-bar"
    WlrLayershell.layer: WlrLayer.Top

    readonly property bool atTop: Settings.edge === "top"

    anchors.bottom: !atTop
    anchors.top: atTop
    anchors.left: true
    anchors.right: true
    exclusionMode: Settings.autohide ? ExclusionMode.Ignore : ExclusionMode.Auto

    implicitHeight: Settings.panelHeight
    color: "transparent"

    mask: Region {
        item: shown.revealed ? content : strip
        Region { item: strip }
    }

    IdleInhibitor {
        window: panel
        enabled: Settings.idleInhibited
    }

    AutoHide {
        id: shown
        active: Settings.autohide
        hovered: hover.hovered
        busy: dockRow.busy
    }

    Item {
        anchors.fill: parent

        HoverHandler { id: hover }

        Item {
            id: strip
            width: parent.width
            height: 3
            y: panel.atTop ? 0 : parent.height - height
        }

        Rectangle {
            id: content
            width: parent.width
            height: parent.height
            y: shown.revealed ? 0 : panel.atTop ? -height : height
            color: Theme.alpha("base", 0.92)

            Behavior on y {
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }

            // A border on the side that faces the desktop.
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                y: panel.atTop ? parent.height - 1 : 0
                height: 1
                color: Theme.alpha("surface1", 0.9)
            }

            Row {
                id: workspaceRow
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                Workspaces { screen: panel.screen; anchors.verticalCenter: parent.verticalCenter }
                Submap { anchors.verticalCenter: parent.verticalCenter }
            }

            DockRow {
                id: dockRow
                screen: panel.screen
                anchors.left: workspaceRow.right
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                visible: !Settings.dockHidden
                maxWidth: statusRow.x - x - 12
            }

            Row {
                id: statusRow
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                StatusRow { anchors.verticalCenter: parent.verticalCenter }
                Clock { anchors.verticalCenter: parent.verticalCenter }
                Power { anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }
}
