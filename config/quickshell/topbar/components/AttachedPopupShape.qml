import QtQuick

// Fill for a popup that grows out of the bar. The edge the popup shares with
// the bar stays open, and the two corners on that edge curve into the bar with
// a concave fillet, so the border between the popup and the panel is rounded
// instead of ending in a sharp right angle. The other corners use the normal
// corner radius. Drawn with Canvas so the concave fillets are real transparent
// cut-outs rather than extra rectangles stacked on top.
Canvas {
    id: shape

    property string edge: "top"
    property int filletRadius: 0
    property int cornerRadius: 0
    property color fillColor: "black"
    // Panel-coloured rim stroked centred on the outline, so it straddles the
    // border and is visible on both the inside and the outside of the popup.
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

    // Builds the popup outline for the given edge. Shared by the fill and the
    // wrap stroke so both follow exactly the same concave fillets. The edge
    // furthest from the bar is pulled in by `inset`, leaving room for the
    // outer half of the centred wrap stroke.
    function trace(ctx, w, h, edge, f, c, inset) {
        ctx.beginPath();

        if (edge === "top") {
            ctx.moveTo(0, 0);
            ctx.lineTo(w, 0);
            arc(ctx, w, f, f, -Math.PI / 2, -Math.PI, true);
            ctx.lineTo(w - f, h - inset - c);
            arc(ctx, w - f - c, h - inset - c, c, 0, Math.PI / 2, false);
            ctx.lineTo(f + c, h - inset);
            arc(ctx, f + c, h - inset - c, c, Math.PI / 2, Math.PI, false);
            ctx.lineTo(f, f);
            arc(ctx, 0, f, f, 0, -Math.PI / 2, true);
        } else if (edge === "bottom") {
            ctx.moveTo(0, h);
            ctx.lineTo(w, h);
            arc(ctx, w, h - f, f, Math.PI / 2, Math.PI, false);
            ctx.lineTo(w - f, inset + c);
            arc(ctx, w - f - c, inset + c, c, 0, -Math.PI / 2, true);
            ctx.lineTo(f + c, inset);
            arc(ctx, f + c, inset + c, c, -Math.PI / 2, -Math.PI, true);
            ctx.lineTo(f, h - f);
            arc(ctx, 0, h - f, f, 0, Math.PI / 2, false);
        } else if (edge === "left") {
            ctx.moveTo(0, 0);
            arc(ctx, f, 0, f, Math.PI, Math.PI / 2, true);
            ctx.lineTo(w - inset - c, f);
            arc(ctx, w - inset - c, f + c, c, -Math.PI / 2, 0, false);
            ctx.lineTo(w - inset, h - f - c);
            arc(ctx, w - inset - c, h - f - c, c, 0, Math.PI / 2, false);
            ctx.lineTo(f, h - f);
            arc(ctx, f, h, f, -Math.PI / 2, -Math.PI, true);
            ctx.lineTo(0, 0);
        } else {
            ctx.moveTo(w, 0);
            arc(ctx, w - f, 0, f, 0, Math.PI / 2, false);
            ctx.lineTo(inset + c, f);
            arc(ctx, inset + c, f + c, c, -Math.PI / 2, -Math.PI, true);
            ctx.lineTo(inset, h - f - c);
            arc(ctx, inset + c, h - f - c, c, Math.PI, Math.PI / 2, true);
            ctx.lineTo(w - f, h - f);
            arc(ctx, w - f, h, f, -Math.PI / 2, 0, false);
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
        // A visible wrap is stroked centred on the outline, so the outline is
        // pulled in by one stroke half-width on the edge away from the bar.
        // The other sides already have the fillet margin to stroke into.
        const inset = (shape.wrapWidth > 0 && shape.wrapColor.a > 0)
            ? shape.wrapWidth : 0;
        const maxFillet = (horizontal ? w : h) / 2;
        const f = Math.max(0, Math.min(shape.filletRadius, maxFillet));
        const maxCorner = horizontal
            ? Math.min((w - f * 2) / 2, (h - inset) / 2)
            : Math.min((w - inset) / 2, (h - f * 2) / 2);
        const c = Math.max(0, Math.min(shape.cornerRadius, maxCorner));

        trace(ctx, w, h, shape.edge, f, c, inset);
        ctx.fillStyle = shape.fillColor;
        ctx.fill();

        // Centred rim in the panel colour: half falls inside the popup and
        // half outside, so the border is rounded on both sides. Stroking
        // without clipping lets the outer half follow the concave fillets.
        if (shape.wrapWidth > 0 && shape.wrapColor.a > 0) {
            trace(ctx, w, h, shape.edge, f, c, inset);
            ctx.lineWidth = shape.wrapWidth * 2;
            ctx.strokeStyle = shape.wrapColor;
            ctx.stroke();
        }
    }
}
