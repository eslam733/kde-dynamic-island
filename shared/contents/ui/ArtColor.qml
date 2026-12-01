// Picks a bright accent colour from the album art, for the music pill and panel.
// It reads a 24×24 copy of the picture on the GUI thread. (Kirigami.ImageColors did this on
// worker threads and crashed Plasma when the art changed while it was still reading it; browsers
// replace their album-art files in /tmp all the time.)
import QtQuick 2.15

Item {
    id: root
    property url source
    readonly property bool valid: found
    readonly property color color: picked
    property bool found: false
    property color picked: "#7fd1ff"
    property url loaded: ""   // the picture the canvas holds, unloaded when the art changes

    width: 24
    height: 24
    // The canvas only paints while it is part of the visible scene, so stay "visible" but unseen.
    opacity: 0.01

    onSourceChanged: {
        found = false;
        if (String(loaded) !== "") {
            canvas.unloadImage(loaded);
        }
        loaded = source;
        if (String(source) === "") {
            return;
        }
        if (canvas.isImageLoaded(source)) {
            canvas.requestPaint();
        } else {
            canvas.loadImage(source);
        }
        retry.left = 10;
        retry.restart();
    }

    // A picture shown before may not report "loaded" again; try a few more times.
    Timer {
        id: retry
        property int left: 0
        interval: 150
        repeat: true
        onTriggered: {
            if (root.found || String(root.source) === "" || --left < 0) {
                stop();
                return;
            }
            if (!canvas.isImageLoaded(root.source)) {
                canvas.loadImage(root.source);
            }
            canvas.requestPaint();
        }
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        renderTarget: Canvas.Image
        renderStrategy: Canvas.Immediate
        onImageLoaded: requestPaint()
        onPaint: {
            const src = root.source;
            if (String(src) === "" || !isImageLoaded(src) || isImageError(src)) {
                return;
            }
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            ctx.drawImage(src, 0, 0, width, height);
            root.pick(ctx.getImageData(0, 0, width, height).data);
        }
    }

    // The average of the colourful pixels, weighted by how colourful they are; grey art keeps
    // the default. Brightened so it reads well on the black island.
    function pick(data) {
        let r = 0, g = 0, b = 0, weight = 0;
        for (let i = 0; i + 3 < data.length; i += 4) {
            if (data[i + 3] < 128) {
                continue;
            }
            const max = Math.max(data[i], data[i + 1], data[i + 2]);
            const min = Math.min(data[i], data[i + 1], data[i + 2]);
            const chroma = (max - min) / 255;
            if (chroma < 0.15 || max < 40) {
                continue;
            }
            const w = chroma * chroma;
            r += data[i] * w;
            g += data[i + 1] * w;
            b += data[i + 2] * w;
            weight += w;
        }
        if (weight < 1) {
            found = false;
            return;
        }
        const c = Qt.rgba(r / weight / 255, g / weight / 255, b / weight / 255, 1);
        picked = Qt.hsla(c.hslHue, Math.max(0.45, c.hslSaturation), Math.max(0.62, c.hslLightness), 1);
        found = true;
    }
}
