// One module in the bar: a label on a rounded background, with clicks, scroll and
// a tooltip. Everything is tighter in the panel, where the modules share a strip
// with the dock.

import QtQuick

Item {
    id: pill

    property string text: ""
    // Apart from the text, so that the gap does not depend on the font's space.
    property string icon: ""
    property color fg: Theme.c("text")
    property color bg: "transparent"
    property color hoverBg: bg
    property color hoverFg: fg
    property string tip: ""
    // Only for text made here: it is drawn as HTML.
    property bool richTip: false
    property int padX: Settings.panelMode ? 6 : 10
    property int fontSize: 14
    property int iconSize: fontSize + 2
    property int fontWeight: Font.DemiBold
    readonly property bool hovered: mouse.containsMouse

    // button is Qt.LeftButton, Qt.MiddleButton or Qt.RightButton.
    signal clicked(int button)
    // One step per notch, whatever the device: +1 up, -1 down.
    signal scrolled(int step)

    visible: text !== "" || icon !== ""
    implicitWidth: box.width + (Settings.panelMode ? 2 : 4)
    implicitHeight: Settings.pillHeight

    Rectangle {
        id: box
        anchors.centerIn: parent
        width: content.implicitWidth + 2 * pill.padX
        height: parent.height
        radius: 8
        color: pill.hovered ? pill.hoverBg : pill.bg
        Behavior on color { ColorAnimation { duration: 150 } }
        Behavior on width { NumberAnimation { duration: 150 } }

        Row {
            id: content
            anchors.centerIn: parent
            spacing: pill.icon !== "" && pill.text !== "" ? 4 : 0

            Label {
                visible: pill.icon !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: pill.icon
                color: pill.hovered ? pill.hoverFg : pill.fg
                font.pixelSize: pill.iconSize
                font.weight: pill.fontWeight
                Behavior on color { ColorAnimation { duration: 150 } }
            }

            Label {
                visible: pill.text !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: pill.text
                color: pill.hovered ? pill.hoverFg : pill.fg
                font.pixelSize: pill.fontSize
                font.weight: pill.fontWeight
                Behavior on color { ColorAnimation { duration: 150 } }
            }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        property real wheel: 0
        onClicked: event => pill.clicked(event.button)
        // A touchpad sends many small deltas; a notch is 120.
        onWheel: event => {
            wheel += event.angleDelta.y;
            while (Math.abs(wheel) >= 120) {
                const step = wheel > 0 ? 1 : -1;
                wheel -= step * 120;
                pill.scrolled(step);
            }
        }
    }

    HoverTip {
        target: box
        text: pill.tip
        rich: pill.richTip
        hovered: mouse.containsMouse
    }
}
