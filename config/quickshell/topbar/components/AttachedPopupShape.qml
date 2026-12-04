import QtQuick

// Fill for a popup that grows out of the bar. The edge the popup shares with
// the bar stays open, and the two corners on that edge curve into the bar with
// the same radius the unified + wrap frame uses. The other corners use the
// same window rounding so the whole popup agrees with the wrap frame. Drawn
// with Canvas so the concave fillets are real transparent cut-outs rather than
// extra rectangles stacked on top.
Canvas {
    id: shape

    property string edge: "top"
    property int filletRadius: 0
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
    onEdgeChanged: requestPaint()
    onFilletRadiusChanged: requestPaint()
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

    function arc(ctx, cx, cy, r, start, end, anticlockwise) {
        if (r > 0.01) {
            ctx.arc(cx, cy, r, start, end, anticlockwise);
        } else {
            ctx.lineTo(cx + Math.cos(end) * r, cy + Math.sin(end) * r);
        }
    }

    // Builds the popup outline as the current Canvas path.
    function trace(ctx, w, h, r, c) {
        ctx.beginPath();

        if (shape.edge === "top") {
            ctx.moveTo(0, 0);
            ctx.lineTo(w, 0);
            arc(ctx, w, r, r, -Math.PI / 2, -Math.PI, true);
            ctx.lineTo(w - r, h - c);
            arc(ctx, w - r - c, h - c, c, 0, Math.PI / 2, false);
            ctx.lineTo(r + c, h);
            arc(ctx, r + c, h - c, c, Math.PI / 2, Math.PI, false);
            ctx.lineTo(r, r);
            arc(ctx, 0, r, r, 0, -Math.PI / 2, true);
        } else if (shape.edge === "bottom") {
            ctx.moveTo(0, h);
            ctx.lineTo(w, h);
            arc(ctx, w, h - r, r, Math.PI / 2, Math.PI, false);
            ctx.lineTo(w - r, c);
            arc(ctx, w - r - c, c, c, 0, -Math.PI / 2, true);
            ctx.lineTo(r + c, 0);
            arc(ctx, r + c, c, c, -Math.PI / 2, -Math.PI, true);
            ctx.lineTo(r, h - r);
            arc(ctx, 0, h - r, r, 0, Math.PI / 2, false);
        } else if (shape.edge === "left") {
            ctx.moveTo(0, 0);
            arc(ctx, r, 0, r, Math.PI, Math.PI / 2, true);
            ctx.lineTo(w - c, r);
            arc(ctx, w - c, r + c, c, -Math.PI / 2, 0, false);
            ctx.lineTo(w, h - r - c);
            arc(ctx, w - c, h - r - c, c, 0, Math.PI / 2, false);
            ctx.lineTo(r, h - r);
            arc(ctx, r, h, r, -Math.PI / 2, -Math.PI, true);
            ctx.lineTo(0, 0);
        } else {
            ctx.moveTo(w, 0);
            arc(ctx, w - r, 0, r, 0, Math.PI / 2, false);
            ctx.lineTo(c, r);
            arc(ctx, c, r + c, c, -Math.PI / 2, -Math.PI, true);
            ctx.lineTo(0, h - r - c);
            arc(ctx, c, h - r - c, c, Math.PI, Math.PI / 2, true);
            ctx.lineTo(w - r, h - r);
            arc(ctx, w - r, h, r, -Math.PI / 2, 0, false);
            ctx.lineTo(w, 0);
        }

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

        const horizontal = shape.edge === "top" || shape.edge === "bottom";
        const maxFillet = (horizontal ? w : h) / 2;
        const r = Math.max(0, Math.min(shape.filletRadius, maxFillet));
        const maxCorner = horizontal
            ? Math.min((w - r * 2) / 2, h / 2)
            : Math.min(w / 2, (h - r * 2) / 2);
        const c = Math.max(0, Math.min(shape.cornerRadius, maxCorner));

        trace(ctx, w, h, r, c);
        ctx.fillStyle = shape.fillColor;
        ctx.fill();

        // Thin rim in the panel colour. Clipping to the popup outline keeps
        // only the inner half of the centred stroke, so the wrap sits inside
        // the surface and follows every corner (including the concave ones).
        if (shape.wrapWidth > 0 && shape.wrapColor.a > 0) {
            ctx.save();
            trace(ctx, w, h, r, c);
            ctx.clip();
            trace(ctx, w, h, r, c);
            ctx.lineWidth = shape.wrapWidth * 2;
            ctx.strokeStyle = shape.wrapColor;
            ctx.stroke();
            ctx.restore();
        }
    }
}
