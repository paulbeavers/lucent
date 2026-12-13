// A filled line graph of `values`, newest at the right edge, with an optional
// second line over the first. `peak` is the value at the top edge.

import QtQuick

Canvas {
    id: graph

    property var values: []
    property var values2: []
    property color lineColor: Theme.c("blue")
    property color lineColor2: Theme.c("pink")
    property real peak: 1

    onValuesChanged: requestPaint()
    onValues2Changed: requestPaint()
    onWidthChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const w = width, h = height;

        ctx.strokeStyle = Theme.alpha("surface0", 0.7);
        ctx.lineWidth = 1;
        for (let quarter = 1; quarter < 4; quarter++) {
            const at = Math.round(h * quarter / 4) + 0.5;
            ctx.beginPath();
            ctx.moveTo(0, at);
            ctx.lineTo(w, at);
            ctx.stroke();
        }

        const step = w / (Sys.historyLength - 1);
        const y = v => h - 2 - Math.min(1, v / peak) * (h - 4);
        const series = (list, color) => {
            if (list.length < 2)
                return;
            const x0 = w - (list.length - 1) * step;
            const trace = () => {
                for (let i = 0; i < list.length; i++)
                    ctx.lineTo(x0 + i * step, y(list[i]));
            };

            ctx.beginPath();
            ctx.moveTo(x0, h);
            trace();
            ctx.lineTo(w, h);
            ctx.closePath();
            const fill = ctx.createLinearGradient(0, 0, 0, h);
            fill.addColorStop(0, Qt.rgba(color.r, color.g, color.b, 0.45));
            fill.addColorStop(1, Qt.rgba(color.r, color.g, color.b, 0.03));
            ctx.fillStyle = fill;
            ctx.fill();

            ctx.beginPath();
            ctx.moveTo(x0, y(list[0]));
            trace();
            ctx.strokeStyle = color;
            ctx.lineWidth = 2;
            ctx.stroke();
        };
        series(values, lineColor);
        series(values2, lineColor2);
    }
}
