// The music colour: the album art's most vivid colour, kept bright enough to read on black
// (like the KDE build's ArtColor.qml). Read synchronously, so a file replaced mid-read can't crash the shell.
import GdkPixbuf from 'gi://GdkPixbuf';

export const DEFAULT_ACCENT = '#7fd1ff';
const SAMPLE_SIZE = 24;
const MIN_SATURATION = 0.45;
const MIN_LIGHTNESS = 0.62;

const cache = new Map();

export function accentForArt(path) {
    if (!path)
        return DEFAULT_ACCENT;
    if (!cache.has(path)) {
        if (cache.size > 30)
            cache.delete(cache.keys().next().value);
        cache.set(path, computeAccent(path));
    }
    return cache.get(path);
}

function computeAccent(path) {
    let pixbuf;
    try {
        pixbuf = GdkPixbuf.Pixbuf.new_from_file_at_scale(path, SAMPLE_SIZE, SAMPLE_SIZE, false);
    } catch (e) {
        return DEFAULT_ACCENT;
    }
    const pixels = pixbuf.get_pixels();
    const channels = pixbuf.get_n_channels();
    const stride = pixbuf.get_rowstride();
    // Average weighted by saturation, so grey backgrounds don't wash the colour out.
    let r = 0, g = 0, b = 0, total = 0;
    for (let y = 0; y < pixbuf.get_height(); ++y) {
        for (let x = 0; x < pixbuf.get_width(); ++x) {
            const i = y * stride + x * channels;
            const [pr, pg, pb] = [pixels[i], pixels[i + 1], pixels[i + 2]];
            const weight = (Math.max(pr, pg, pb) - Math.min(pr, pg, pb)) / 255 + 0.05;
            r += pr * weight;
            g += pg * weight;
            b += pb * weight;
            total += weight;
        }
    }
    const [h, s, l] = rgbToHsl(r / total / 255, g / total / 255, b / total / 255);
    return hslToCss(h, Math.max(MIN_SATURATION, s), Math.max(MIN_LIGHTNESS, l));
}

function rgbToHsl(r, g, b) {
    const max = Math.max(r, g, b), min = Math.min(r, g, b);
    const l = (max + min) / 2;
    if (max === min)
        return [0, 0, l];
    const d = max - min;
    const s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
    let h;
    if (max === r)
        h = (g - b) / d + (g < b ? 6 : 0);
    else if (max === g)
        h = (b - r) / d + 2;
    else
        h = (r - g) / d + 4;
    return [h * 60, s, l];
}

// As #rrggbb, which every St version parses.
function hslToCss(h, s, l) {
    const k = n => (n + h / 30) % 12;
    const a = s * Math.min(l, 1 - l);
    const channel = n => l - a * Math.max(-1, Math.min(k(n) - 3, 9 - k(n), 1));
    const hex = n => Math.round(channel(n) * 255).toString(16).padStart(2, '0');
    return `#${hex(0)}${hex(8)}${hex(4)}`;
}
