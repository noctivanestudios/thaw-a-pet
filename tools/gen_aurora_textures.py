"""Original procedural aurora ribbon textures (Noctivane). Pure Python, no deps.
image x = across the ribbon (column 0 = top edge, last column = lower edge), image y = along it (tiles seamlessly).
Outputs art/textures/aurora/aurora_ribbon.png (pleated) and aurora_glow.png (smooth)."""
import math, random, struct, zlib, os, sys

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art", "textures", "aurora")
W, H = 512, 128  # W along the ribbon, H across it


def png(path, px):
    # A Roblox Beam maps image x ACROSS the beam and image y ALONG it (measured in Studio), so the
    # ribbon is written transposed: image width = H (across), image height = W (along).
    t = [[0] * (H * 4) for _ in range(W)]
    for y in range(H):
        for x in range(W):
            t[x][y * 4:y * 4 + 4] = px[y][x * 4:x * 4 + 4]
    px = t
    raw = b"".join(b"\x00" + bytes(row) for row in px)
    def chunk(t, d):
        c = struct.pack(">I", len(d)) + t + d
        return c + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", H, W, 8, 6, 0, 0, 0))
    data += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    open(path, "wb").write(data)


def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def mix(c0, c1, t):
    return tuple(c0[i] + (c1[i] - c0[i]) * t for i in range(3))


# colour stops by height above the lower edge (0 = lower edge, 1 = top)
STOPS = [
    (0.00, (60, 255, 140)),   # emerald
    (0.16, (55, 255, 160)),   # emerald
    (0.34, (40, 235, 215)),   # turquoise
    (0.52, (85, 165, 255)),   # light blue
    (0.70, (150, 100, 250)),  # blue-violet
    (0.88, (190, 70, 235)),   # violet
    (1.00, (200, 60, 230)),
]


def colour(h):
    for i in range(len(STOPS) - 1):
        a, b = STOPS[i], STOPS[i + 1]
        if h <= b[0]:
            return mix(a[1], b[1], smooth(a[0], b[0], h))
    return STOPS[-1][1]


def periodic(rng, ks):
    ph = [(k, rng.random() * 6.283, rng.uniform(0.5, 1.0)) for k in ks]
    tot = sum(p[2] for p in ph)
    return lambda x: sum(a * math.sin(6.283185 * k * x / W + f) for k, f, a in ph) / tot  # -1..1


def build(pleated):
    # v5 (round 2): the lower edge rises softly over the first third (no bright crisp line), the rays are
    # broad and low-frequency (no needles), the upper part keeps a violet veil that fades to transparent.
    rng = random.Random(11 if pleated else 13)
    striate = periodic(rng, [9, 14, 21, 29, 41])
    sharp = periodic(rng, [17, 33])
    height = periodic(rng, [7, 13, 19])
    px = []
    for y in range(H):
        row = []
        h = 1.0 - (y + 0.5) / H  # 0 = lower edge, 1 = top
        for x in range(W):
            if pleated:
                s = 0.5 + 0.5 * striate(x)
                ray = 0.5 + 0.5 * (s ** 1.2) + 0.12 * max(0.0, sharp(x))
                top = 0.66 + 0.34 * (0.5 + 0.5 * height(x))  # each ray reaches its own height
                ray = 1 - smooth(0.08, 0.55, h) * (1 - min(1.0, ray))  # smooth base, rays grow upward
            else:
                ray, top = 1.0, 0.9
            hh = h / top
            rise = smooth(0.0, 0.34, h) ** 1.15                       # soft lower edge
            body = 1 - smooth(0.26, 1.0, hh)                          # fades to transparent at the top
            veil = 0.30 * (1 - smooth(0.34, 1.0, hh)) * smooth(0.12, 0.5, h)  # violet upper veil
            a = (rise * (body ** 1.15) + veil) * ray * 1.25
            a *= 1 - smooth(0.9, 1.0, h)
            a = max(0.0, min(1.0, a))
            r, g, b = colour(min(1.0, h * 1.05))
            # premultiplied: the beam is additive (LightEmission 1) and ignores alpha, so transparent texels must be black
            row += [min(255, int(r * a)), min(255, int(g * a)), min(255, int(b * a)), int(a * 255)]
        px.append(row)
    return px


os.makedirs(OUT, exist_ok=True)
rib, glw = build(True), build(False)
png(os.path.join(OUT, "aurora_ribbon.png"), rib)
png(os.path.join(OUT, "aurora_glow.png"), glw)
if len(sys.argv) > 1:  # optional previews (opaque, as seen additively on black), not transposed
    for name, px in (("ribbon", rib), ("glow", glw)):
        rows = [b"\x00" + bytes(v for i, v in enumerate(r) if i % 4 != 3) for r in px]
        d = b"\x89PNG\r\n\x1a\n"
        def ch(t, dd):
            c = struct.pack(">I", len(dd)) + t + dd
            return c + struct.pack(">I", zlib.crc32(t + dd) & 0xFFFFFFFF)
        d += ch(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 2, 0, 0, 0)) + ch(b"IDAT", zlib.compress(b"".join(rows), 9)) + ch(b"IEND", b"")
        open(os.path.join(sys.argv[1], "preview_" + name + ".png"), "wb").write(d)
print("ok", OUT)
