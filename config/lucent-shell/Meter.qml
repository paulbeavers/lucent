// A horizontal bar, filled to `value` (0 to 1).

import QtQuick

Rectangle {
    id: meter

    property real value: 0
    property color barColor: Theme.c("teal")

    height: 10
    radius: 5
    color: Theme.alpha("surface0", 0.8)

    Rectangle {
        // Nothing at all for 0, rather than a dot.
        width: meter.value <= 0 ? 0
             : Math.max(meter.radius * 2, meter.width * Math.min(1, meter.value))
        height: meter.height
        radius: meter.radius
        color: meter.barColor
    }
}
