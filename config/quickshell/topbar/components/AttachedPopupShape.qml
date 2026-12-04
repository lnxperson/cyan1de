import QtQuick

// Fill for a popup that grows out of the bar. The edge the popup shares with
// the bar stays open, and the two corners on that edge curve into the bar with
// the same radius the unified + wrap frame uses. The other corners use the
// normal panel radius. Drawn with Canvas so the concave fillets are real
// transparent cut-outs rather than extra rectangles stacked on top.
Canvas {
    id: shape

    property string edge: "top"
    property int filletRadius: 0
    property int cornerRadius: 0
    property color fillColor: "black"

    antialiasing: true

    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onEdgeChanged: requestPaint()
    onFilletRadiusChanged: requestPaint()
    onCornerRadiusChanged: requestPaint()
    onFillColorChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()

    Connections {
        target: Theme
        function onWindowRoundingChanged() { shape.requestPaint() }
        function onPillRadiusChanged() { shape.requestPaint() }
        function onBarLayoutChanged() { shape.requestPaint() }
    }

    function arc(ctx, cx, cy, r, start, end, anticlockwise) {
        if (r > 0.01) {
            ctx.arc(cx, cy, r, start, end, anticlockwise);
        } else {
            ctx.lineTo(cx + Math.cos(end) * r, cy + Math.sin(end) * r);
        }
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

        ctx.fillStyle = shape.fillColor;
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
        ctx.fill();
    }
}
