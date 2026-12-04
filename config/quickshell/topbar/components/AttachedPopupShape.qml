import QtQuick

// Fill for a popup that sits against the bar. The popup is a fully rounded
// rectangle so the panel-coloured wrap can run around the top edge as well,
// instead of curving into the bar with concave fillets. Drawn with Canvas so
// the wrap follows the rounded outline exactly.
Canvas {
    id: shape

    property int cornerRadius: 0
    property color fillColor: "black"
    // Optional panel-coloured rim drawn just inside the outline. The popup
    // uses this to read as a wrapped surface, while the dim overlay leaves it
    // disabled.
    property color wrapColor: "transparent"
    property int wrapWidth: 0

    antialiasing: true

    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onCornerRadiusChanged: requestPaint()
    onFillColorChanged: requestPaint()
    onWrapColorChanged: requestPaint()
    onWrapWidthChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()

    Connections {
        target: Theme
        function onWindowRoundingChanged() { shape.requestPaint() }
        function onPillRadiusChanged() { shape.requestPaint() }
        function onBarLayoutChanged() { shape.requestPaint() }
        function onPillFillChanged() { shape.requestPaint() }
    }

    function arc(ctx, cx, cy, r, start, end) {
        if (r > 0.01)
            ctx.arc(cx, cy, r, start, end, false);
        else
            ctx.lineTo(cx, cy);
    }

    // Builds the rounded rectangle as the current Canvas path.
    function trace(ctx, w, h, c) {
        ctx.beginPath();
        ctx.moveTo(c, 0);
        ctx.lineTo(w - c, 0);
        arc(ctx, w - c, c, c, -Math.PI / 2, 0);
        ctx.lineTo(w, h - c);
        arc(ctx, w - c, h - c, c, 0, Math.PI / 2);
        ctx.lineTo(c, h);
        arc(ctx, c, h - c, c, Math.PI / 2, Math.PI);
        ctx.lineTo(0, c);
        arc(ctx, c, c, c, Math.PI, Math.PI * 1.5);
        ctx.closePath();
    }

    onPaint: {
        const ctx = shape.getContext("2d");
        if (!ctx)
            return;

        const w = shape.width;
        const h = shape.height;
        if (w <= 0 || h <= 0)
            return;

        ctx.clearRect(0, 0, w, h);

        const c = Math.max(0, Math.min(shape.cornerRadius, Math.min(w, h) / 2));

        trace(ctx, w, h, c);
        ctx.fillStyle = shape.fillColor;
        ctx.fill();

        // Thin rim in the panel colour. Clipping to the popup outline keeps
        // only the inner half of the centred stroke, so the wrap sits inside
        // the surface and follows all four rounded corners.
        if (shape.wrapWidth > 0 && shape.wrapColor.a > 0) {
            ctx.save();
            trace(ctx, w, h, c);
            ctx.clip();
            trace(ctx, w, h, c);
            ctx.lineWidth = shape.wrapWidth * 2;
            ctx.strokeStyle = shape.wrapColor;
            ctx.stroke();
            ctx.restore();
        }
    }
}
