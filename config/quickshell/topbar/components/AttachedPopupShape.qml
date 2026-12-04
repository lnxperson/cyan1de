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
    // border so both follow exactly the same concave fillets.
    function trace(ctx, w, h, edge, f, c) {
        ctx.beginPath();

        if (edge === "top") {
            ctx.moveTo(0, 0);
            ctx.lineTo(w, 0);
            arc(ctx, w, f, f, -Math.PI / 2, -Math.PI, true);
            ctx.lineTo(w - f, h - c);
            arc(ctx, w - f - c, h - c, c, 0, Math.PI / 2, false);
            ctx.lineTo(f + c, h);
            arc(ctx, f + c, h - c, c, Math.PI / 2, Math.PI, false);
            ctx.lineTo(f, f);
            arc(ctx, 0, f, f, 0, -Math.PI / 2, true);
        } else if (edge === "bottom") {
            ctx.moveTo(0, h);
            ctx.lineTo(w, h);
            arc(ctx, w, h - f, f, Math.PI / 2, Math.PI, false);
            ctx.lineTo(w - f, c);
            arc(ctx, w - f - c, c, c, 0, -Math.PI / 2, true);
            ctx.lineTo(f + c, 0);
            arc(ctx, f + c, c, c, -Math.PI / 2, -Math.PI, true);
            ctx.lineTo(f, h - f);
            arc(ctx, 0, h - f, f, 0, Math.PI / 2, false);
        } else if (edge === "left") {
            ctx.moveTo(0, 0);
            arc(ctx, f, 0, f, Math.PI, Math.PI / 2, true);
            ctx.lineTo(w - c, f);
            arc(ctx, w - c, f + c, c, -Math.PI / 2, 0, false);
            ctx.lineTo(w, h - f - c);
            arc(ctx, w - c, h - f - c, c, 0, Math.PI / 2, false);
            ctx.lineTo(f, h - f);
            arc(ctx, f, h, f, -Math.PI / 2, -Math.PI, true);
            ctx.lineTo(0, 0);
        } else {
            ctx.moveTo(w, 0);
            arc(ctx, w - f, 0, f, 0, Math.PI / 2, false);
            ctx.lineTo(c, f);
            arc(ctx, c, f + c, c, -Math.PI / 2, -Math.PI, true);
            ctx.lineTo(0, h - f - c);
            arc(ctx, c, h - f - c, c, Math.PI, Math.PI / 2, true);
            ctx.lineTo(w - f, h - f);
            arc(ctx, w - f, h, f, -Math.PI / 2, 0, false);
            ctx.lineTo(w, 0);
        }

        ctx.closePath();
    }

    // Rounded rectangle used for the popup surface itself. Its corners are
    // convex on every side, so the inside of the junction is rounded as well
    // as the outside fillet.
    function traceRoundRect(ctx, x, y, w, h, r) {
        ctx.beginPath();
        ctx.moveTo(x + r, y);
        ctx.lineTo(x + w - r, y);
        arc(ctx, x + w - r, y + r, r, -Math.PI / 2, 0, false);
        ctx.lineTo(x + w, y + h - r);
        arc(ctx, x + w - r, y + h - r, r, 0, Math.PI / 2, false);
        ctx.lineTo(x + r, y + h);
        arc(ctx, x + r, y + h - r, r, Math.PI / 2, Math.PI, false);
        ctx.lineTo(x, y + r);
        arc(ctx, x + r, y + r, r, Math.PI, Math.PI * 1.5, false);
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
        // A visible border is drawn as a panel-coloured base with the popup
        // surface inset from it, so the border thickness is uniform.
        const inset = (shape.wrapWidth > 0 && shape.wrapColor.a > 0)
            ? shape.wrapWidth : 0;
        const maxFillet = (horizontal ? w : h) / 2;
        const f = Math.max(0, Math.min(shape.filletRadius, maxFillet));
        const maxCorner = horizontal
            ? Math.min((w - f * 2) / 2, h / 2)
            : Math.min(w / 2, (h - f * 2) / 2);
        const c = Math.max(0, Math.min(shape.cornerRadius, maxCorner));

        if (inset > 0) {
            // Panel-coloured base: the concave fillet where the popup meets
            // the bar, plus the border around the rest of the surface.
            trace(ctx, w, h, shape.edge, f, c);
            ctx.fillStyle = shape.wrapColor;
            ctx.fill();

            // Popup surface inset from the base, with convex corners on all
            // four sides. At the bar the fill now curves out of the border
            // instead of being scooped by the concave fillet, so the inside
            // and the outside of the junction are both rounded.
            const r = Math.max(0, c - inset);
            let ix, iy, iw, ih;
            if (horizontal) {
                ix = f + inset;
                iy = inset;
                iw = w - 2 * (f + inset);
                ih = h - 2 * inset;
            } else {
                ix = inset;
                iy = f + inset;
                iw = w - 2 * inset;
                ih = h - 2 * (f + inset);
            }
            traceRoundRect(ctx, ix, iy, iw, ih, r);
            ctx.fillStyle = shape.fillColor;
            ctx.fill();
        } else {
            trace(ctx, w, h, shape.edge, f, c);
            ctx.fillStyle = shape.fillColor;
            ctx.fill();
        }
    }
}
