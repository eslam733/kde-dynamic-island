// A thin ring that empties as the timer runs down.
import QtQuick 2.15

Canvas {
    id: ring
    property real value: 0     // 0..1
    property color color: "orange"

    onValueChanged: requestPaint()
    onColorChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        const r = Math.min(width, height) / 2 - 2;
        ctx.reset();
        ctx.lineWidth = 2.5;
        ctx.lineCap = "round";
        ctx.strokeStyle = Qt.rgba(ring.color.r, ring.color.g, ring.color.b, 0.25);
        ctx.beginPath();
        ctx.arc(width / 2, height / 2, r, 0, 2 * Math.PI);
        ctx.stroke();
        ctx.strokeStyle = ring.color;
        ctx.beginPath();
        ctx.arc(width / 2, height / 2, r, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * Math.max(0, Math.min(1, value)));
        ctx.stroke();
    }
}
