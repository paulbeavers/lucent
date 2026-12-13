// A tooltip for the item it is placed in. It opens past the bar's edge rather than
// against the item, or it would cover the panel.

import QtQuick
import Quickshell

Item {
    id: tip

    property Item target: parent
    property string text: ""
    // Only for text made here: it is drawn as HTML.
    property bool rich: false
    property bool hovered: false
    // Which way it opens: below a bar at the top, above one at the bottom.
    property bool below: Settings.barAtTop

    property bool shown: false
    property rect at: Qt.rect(0, 0, 0, 0)

    onHoveredChanged: {
        if (hovered && text !== "") {
            delay.restart();
        } else {
            delay.stop();
            shown = false;
        }
    }

    Timer {
        id: delay
        interval: 500
        onTriggered: {
            const win = tip.target.QsWindow.window;
            if (!win)
                return;
            const p = tip.target.mapToItem(null, 0, 0);
            tip.at = Qt.rect(p.x, tip.below ? win.height : 0, tip.target.width, 0);
            tip.shown = true;
        }
    }

    LazyLoader {
        active: tip.shown

        PopupWindow {
            visible: true
            anchor.window: tip.target.QsWindow.window
            anchor.rect.x: tip.at.x
            anchor.rect.y: tip.at.y
            anchor.rect.width: tip.at.width
            anchor.rect.height: 1
            anchor.edges: tip.below ? Edges.Bottom : Edges.Top
            anchor.gravity: tip.below ? Edges.Bottom : Edges.Top
            anchor.adjustment: PopupAdjustment.Slide
            color: "transparent"
            implicitWidth: label.implicitWidth + 20
            implicitHeight: label.implicitHeight + 14

            Rectangle {
                anchors.fill: parent
                anchors.topMargin: tip.below ? 4 : 0
                anchors.bottomMargin: tip.below ? 0 : 4
                radius: 8
                color: Theme.c("mantle")
                border.width: 1
                border.color: Theme.c("surface0")

                Label {
                    id: label
                    anchors.centerIn: parent
                    text: tip.text
                    textFormat: tip.rich ? Text.RichText : Text.PlainText
                    font.pixelSize: 13
                }
            }
        }
    }
}
