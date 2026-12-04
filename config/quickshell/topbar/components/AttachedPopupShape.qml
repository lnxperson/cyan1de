import QtQuick

// Fill for a popup that sits against the bar. The panel-coloured wrap is
// flush with the bar along the top (so it hugs the panel) and curves around
// the popup's rounded top corners, then runs down the sides and around the
// bottom. The popup fill is a normal rounded rectangle inset by the wrap.
Canvas {
    id: shape

    property int cornerRadius: 0
    property color fillColor: "black"
    // Panel-coloured band drawn around the popup fill.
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

    // Outer wrap boundary: square along the top so it meets the bar, rounded
    // along the bottom.
    function traceOuter(ctx, w, h, r) {
        ctx.beginPath();
        ctx.moveTo(0, 0);
        ctx.lineTo(w, 0);
        ctx.lineTo(w, h - r);
        arc(ctx, w - r, h - r, r, 0, Math.PI / 2);
        ctx.lineTo(r, h);
        arc(ctx, r, h - r, r, Math.PI / 2, Math.PI);
        ctx.lineTo(0, 0);
        ctx.closePath();
    }

    // Popup fill: rounded rectangle inset by the wrap width.
    function traceInner(ctx, w, h, inset, r) {
        const x0 = inset, y0 = inset, x1 = w - inset, y1 = h - inset;
        ctx.beginPath();
        ctx.moveTo(x0 + r, y0);
        ctx.lineTo(x1 - r, y0);
        arc(ctx, x1 - r, y0 + r, r, -Math.PI / 2, 0);
        ctx.lineTo(x1, y1 - r);
        arc(ctx, x1 - r, y1 - r, r, 0, Math.PI / 2);
        ctx.lineTo(x0 + r, y1);
        arc(ctx, x0 + r, y1 - r, r, Math.PI / 2, Math.PI);
        ctx.lineTo(x0, y0 + r);
        arc(ctx, x0 + r, y0 + r, r, Math.PI, Math.PI * 1.5);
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

        const wrap = Math.max(0, Math.min(shape.wrapWidth,
            Math.min(w, h) / 2 - 1));
        const maxFill = Math.max(0, Math.min((w - wrap * 2) / 2,
            (h - wrap * 2) / 2));
        const fillRadius = Math.max(0, Math.min(shape.cornerRadius, maxFill));
        const outerRadius = Math.min(fillRadius + wrap, Math.min(w, h) / 2);

        // Panel-coloured wrap, flush with the bar along the top.
        traceOuter(ctx, w, h, outerRadius);
        ctx.fillStyle = shape.wrapColor.a > 0 ? shape.wrapColor : shape.fillColor;
        ctx.fill();

        // Popup fill, inset by the wrap.
        if (wrap > 0) {
            traceInner(ctx, w, h, wrap, fillRadius);
            ctx.fillStyle = shape.fillColor;
            ctx.fill();
        }
    }
}
