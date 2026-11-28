// Generates NYX Sakura GUI image assets (PNG) without dependencies.
const zlib = require("zlib");
const fs = require("fs");
const path = require("path");

const OUT = path.join(__dirname, "..", "assets", "new");

// ---------- minimal PNG encoder ----------
const CRC_TABLE = (() => {
    const t = new Uint32Array(256);
    for (let n = 0; n < 256; n++) {
        let c = n;
        for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
        t[n] = c >>> 0;
    }
    return t;
})();
function crc32(buf) {
    let c = 0xffffffff;
    for (let i = 0; i < buf.length; i++) c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
    return (c ^ 0xffffffff) >>> 0;
}
function chunk(type, data) {
    const len = Buffer.alloc(4);
    len.writeUInt32BE(data.length);
    const body = Buffer.concat([Buffer.from(type, "ascii"), data]);
    const crc = Buffer.alloc(4);
    crc.writeUInt32BE(crc32(body));
    return Buffer.concat([len, body, crc]);
}
function encodePNG(width, height, rgba) {
    const sig = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
    const ihdr = Buffer.alloc(13);
    ihdr.writeUInt32BE(width, 0);
    ihdr.writeUInt32BE(height, 4);
    ihdr[8] = 8;  // bit depth
    ihdr[9] = 6;  // RGBA
    const raw = Buffer.alloc(height * (1 + width * 4));
    for (let y = 0; y < height; y++) {
        const row = y * (1 + width * 4);
        raw[row] = 0; // filter none
        rgba.copy(raw, row + 1, y * width * 4, (y + 1) * width * 4);
    }
    const idat = zlib.deflateSync(raw, { level: 9 });
    return Buffer.concat([
        sig,
        chunk("IHDR", ihdr),
        chunk("IDAT", idat),
        chunk("IEND", Buffer.alloc(0)),
    ]);
}

// pixel buffer helpers: rgba is a flat Uint8Array/Buffer of w*h*4
function setPx(buf, w, h, x, y, r, g, b, a) {
    if (x < 0 || y < 0 || x >= w || y >= h) return;
    const i = (y * w + x) * 4;
    buf[i] = r; buf[i + 1] = g; buf[i + 2] = b; buf[i + 3] = a;
}
function blendPx(buf, w, h, x, y, r, g, b, a) {
    x = Math.round(x); y = Math.round(y);
    if (x < 0 || y < 0 || x >= w || y >= h) return;
    const i = (y * w + x) * 4;
    const sa = a / 255, da = buf[i + 3] / 255;
    const oa = sa + da * (1 - sa);
    if (oa <= 0) { buf[i + 3] = 0; return; }
    buf[i]     = Math.round((r * sa + buf[i]     * da * (1 - sa)) / oa);
    buf[i + 1] = Math.round((g * sa + buf[i + 1] * da * (1 - sa)) / oa);
    buf[i + 2] = Math.round((b * sa + buf[i + 2] * da * (1 - sa)) / oa);
    buf[i + 3] = Math.round(oa * 255);
}

const lerp = (a, b, t) => a + (b - a) * t;
const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));
const smooth = (t) => t * t * (3 - 2 * t);

// ---------- sakuraflower.png : 5-petal cherry blossom ----------
function sakuraFlower(size = 128) {
    const w = size, h = size;
    const buf = Buffer.alloc(w * h * 4);
    const cx = w / 2, cy = h / 2;
    const R = w * 0.44;

    const petalColor = (t) => { // t: 0 edge -> 1 center-ish
        // deep sakura pink -> soft pink
        return [
            Math.round(lerp(214, 255, t)),
            Math.round(lerp(96, 158, t)),
            Math.round(lerp(158, 205, t)),
        ];
    };

    for (let y = 0; y < h; y++) {
        for (let x = 0; x < w; x++) {
            const dx = x - cx, dy = y - cy;
            const r = Math.hypot(dx, dy);
            if (r > R) continue;
            let ang = Math.atan2(dy, dx); // -pi..pi
            // distance to nearest petal axis (5 petals, one pointing up)
            const sector = (Math.PI * 2) / 5;
            const up = -Math.PI / 2;
            let d = ang - up;
            d = ((d % sector) + sector) % sector - sector / 2; // -sector/2..sector/2
            const ad = Math.abs(d);
            // petal half-width in radians grows toward outer radius
            const petalHalf = 0.42 * (0.35 + 0.65 * (r / R));
            if (ad > petalHalf) continue;
            // petal radial profile: wide in middle, pointed tip & base
            const radial = r / R;
            const widthProfile = Math.sin(Math.PI * clamp(radial * 0.92 + 0.06, 0, 1));
            const edge = clamp(1 - (ad / petalHalf), 0, 1) * widthProfile;
            if (edge <= 0.02) continue;
            const alpha = smooth(clamp(edge * 1.6, 0, 1)) * 255;
            const t = clamp(1 - radial * 0.9, 0, 1);
            const [pr, pg, pb] = petalColor(t);
            // slight vertical shading
            const shade = 0.92 + 0.08 * Math.sin(ang + Math.PI / 2);
            blendPx(buf, w, h, x, y,
                Math.min(255, pr * shade), Math.min(255, pg * shade), Math.min(255, pb * shade),
                alpha * 0.96);
        }
    }

    // center: soft warm-pink disc with stamens dots
    const cr = w * 0.085;
    for (let y = 0; y < h; y++) {
        for (let x = 0; x < w; x++) {
            const dx = x - cx, dy = y - cy;
            const r = Math.hypot(dx, dy);
            if (r > cr) continue;
            const fall = smooth(clamp(1 - r / cr, 0, 1));
            // stamens: tiny dots on ring
            const dotR = cr * 0.45;
            const dots = Math.abs(((Math.atan2(dy, dx) + Math.PI * 2) % (Math.PI / 5)) - Math.PI / 10) < 0.12
                && Math.abs(r - dotR) < cr * 0.16;
            const col = dots ? [255, 214, 120] : [255, 236, 242];
            blendPx(buf, w, h, x, y, col[0], col[1], col[2], fall * 235);
        }
    }
    return encodePNG(w, h, buf);
}

// ---------- sakurapetal.png : single petal for floating decoration ----------
function sakuraPetal(w = 64, h = 64) {
    const buf = Buffer.alloc(w * h * 4);
    const cx = w / 2;
    // petal: teardrop pointing up, from y=6 to y=h-4
    const top = 4, bottom = h - 2;
    const maxHalf = w * 0.34;
    for (let y = 0; y < h; y++) {
        const t = (y - top) / (bottom - top); // 0 top -> 1 bottom
        if (t < 0 || t > 1) continue;
        // width profile: narrow tip, widest ~35% down, rounded base
        const prof = Math.sin(Math.PI * clamp(t * 0.9 + 0.05, 0, 1));
        const half = maxHalf * prof;
        for (let x = 0; x < w; x++) {
            const dx = Math.abs(x - cx);
            if (dx > half) continue;
            const edge = clamp(1 - dx / Math.max(half, 0.001), 0, 1);
            // darker pink toward base, lighter at tip
            const tt = clamp(t, 0, 1);
            const r = Math.round(lerp(255, 233, tt));
            const g = Math.round(lerp(150, 120, tt));
            const b = Math.round(lerp(196, 168, tt));
            const a = smooth(clamp(edge * 2.2, 0, 1)) * 255 * (0.75 + 0.25 * edge);
            blendPx(buf, w, h, x, y, r, g, b, a);
        }
    }
    return encodePNG(w, h, buf);
}

// ---------- nyxbadge.png : pixel-font "NYX" text, white (tinted at runtime) ----------
const FONT5x7 = {
    N: ["10001","11001","10101","10011","10001","10001","10001"],
    Y: ["10001","10001","01010","00100","00100","00100","00100"],
    X: ["10001","10001","01010","00100","01010","10001","10001"],
    V: ["10001","10001","10001","10001","01010","01010","00100"],
    "4": ["01110","10001","10001","11110","00100","00100","00100"],
};
function nyxBadge() {
    const scale = 3, gap = 2 * scale;
    const gw = 5 * scale, gh = 7 * scale;
    const w = 6 * gw + 5 * gap + 8;
    const h = gh + 10;
    const buf = Buffer.alloc(w * h * 4);
    let ox = 4;
    const oy = 5;
    for (const ch of ["N", "Y", "X", " ", "V", "4"]) {
        if (ch !== " ") {
            const glyph = FONT5x7[ch];
            for (let gy = 0; gy < 7; gy++) {
                for (let gx = 0; gx < 5; gx++) {
                    if (glyph[gy][gx] !== "1") continue;
                    for (let sy = 0; sy < scale; sy++) {
                        for (let sx = 0; sx < scale; sx++) {
                            setPx(buf, w, h, ox + gx * scale + sx, oy + gy * scale + sy, 255, 255, 255, 255);
                        }
                    }
                }
            }
        }
        ox += gw + gap;
    }
    return encodePNG(w, h, buf);
}

fs.writeFileSync(path.join(OUT, "sakuraflower.png"), sakuraFlower(128));
fs.writeFileSync(path.join(OUT, "sakurapetal.png"), sakuraPetal(64, 64));
fs.writeFileSync(path.join(OUT, "nyxbadge.png"), nyxBadge());
console.log("wrote sakuraflower.png, sakurapetal.png, nyxbadge.png to", OUT);
