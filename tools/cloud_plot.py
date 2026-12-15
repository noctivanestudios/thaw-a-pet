"""Top-down plot and spread numbers of the cloud layout (Config/SkyData, Logic/SkyLogic), stdlib only.

Reads the layout JSON that tools/sim/aurora_stats.luau writes (every cloud's sections as boxes and its
rank), prints the spread numbers the Sky.spec checks (count, Clark-Evans ratio, nearest-neighbour spread,
neighbour directions, empty windows; plus the clump-scale variance / mean of window counts) for the full
sky and a few weather shares (a share shows the clouds with rank below it), and draws the full sky and
share 0.55: the wrap square with the shown clouds' sections white, the hidden ones faint, the fade circle
and the middle (red cross). Nothing here ships with the game. From the repository root:

  lune run tools/sim/aurora_stats.luau --json build/aurora_layout.json
  python -I tools/cloud_plot.py build/aurora_layout.json <out_dir> [prefix]
"""

import json
import math
import os
import struct
import sys
import zlib

WRAP = 900  # SkyData.WRAP: the field is the square of side 2 x WRAP
FADE = 0.72  # SkyData.FADE[1]: clouds start to fade this share of WRAP from the camera
SHARES = [1.0, 0.8, 0.55, 0.33, 0.3]
PX = 600  # image side, pixels
SIDE = 2 * WRAP


def wrap(d):
    return (d + WRAP) % SIDE - WRAP


def clouds_of(layout):
    out = []
    for c in layout["clouds"]:
        xs = [b["x"] for b in c["blocks"]]
        zs = [b["z"] for b in c["blocks"]]
        s = c["blocks"][0]["sx"]
        x0, x1 = min(xs) - s / 2, max(xs) + s / 2
        z0, z1 = min(zs) - s / 2, max(zs) + s / 2
        out.append(
            {
                "x": (x0 + x1) / 2,
                "z": (z0 + z1) / 2,
                "side": max(x1 - x0, z1 - z0),
                "rank": c["rank"],
                "blocks": c["blocks"],
            }
        )
    return out


def stats(cs):
    n = len(cs)
    nn, bonds = [], {}
    for i, a in enumerate(cs):
        near = []
        for j, b in enumerate(cs):
            if i != j:
                dx, dz = wrap(b["x"] - a["x"]), wrap(b["z"] - a["z"])
                near.append((math.hypot(dx, dz), j, math.degrees(math.atan2(dz, dx)) % 180))
        near.sort()
        nn.append(near[0][0])
        # each cloud's 3 nearest neighbours, every pair once: the directions a lattice would line up
        for d, j, ang in near[:3]:
            bonds[(min(i, j), max(i, j))] = ang
    mean = sum(nn) / n
    cv = math.sqrt(sum((d - mean) ** 2 for d in nn) / n) / mean
    ratio = mean / (0.5 * math.sqrt(SIDE * SIDE / n))
    bins = [0] * 12
    for a in bonds.values():
        bins[min(11, int(a // 15))] += 1
    # square windows of a sixth of the field's area, corners every 1/24 of the side, round the seams
    w = SIDE / math.sqrt(6)
    empty = 0
    for i in range(24):
        for j in range(24):
            ox, oz = -WRAP + i * SIDE / 24, -WRAP + j * SIDE / 24
            hit = any((c["x"] - ox) % SIDE < w and (c["z"] - oz) % SIDE < w for c in cs)
            empty += 0 if hit else 1
    # clumping at the clump scale: variance / mean of the clouds per window of a sixteenth of the area
    # (1 for a random scatter, above 1 for clumps, below 1 for an even spread)
    q = SIDE / 4
    counts = []
    for i in range(24):
        for j in range(24):
            ox, oz = -WRAP + i * SIDE / 24, -WRAP + j * SIDE / 24
            counts.append(sum(1 for c in cs if (c["x"] - ox) % SIDE < q and (c["z"] - oz) % SIDE < q))
    cm = sum(counts) / len(counts)
    vmr = sum((k - cm) ** 2 for k in counts) / len(counts) / cm
    touch = 0
    for i, a in enumerate(cs):
        for b in cs[i + 1 :]:
            need = (a["side"] + b["side"]) / 2 + 36 - 1e-6  # SkyData.GAP x SECTION
            if abs(wrap(a["x"] - b["x"])) < need and abs(wrap(a["z"] - b["z"])) < need:
                touch += 1
    return {
        "n": n,
        "ratio": ratio,
        "cv": cv,
        "nn_min": min(nn),
        "nn_mean": mean,
        "dir_bins": sum(1 for b in bins if b > 0),
        "dir_max": max(bins) / len(bonds),
        "empty_windows": empty,
        "touching": touch,
        "vmr": vmr,
    }


def png(path, rgb, size):
    raw = b"".join(b"\x00" + bytes(rgb[y * size * 3 : (y + 1) * size * 3]) for y in range(size))

    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        f.write(chunk(b"IEND", b""))


def draw(path, cs, share):
    img = bytearray([126, 172, 224] * PX * PX)  # sky blue
    k = PX / SIDE

    def put(x, y, col):
        if 0 <= x < PX and 0 <= y < PX:
            img[(y * PX + x) * 3 : (y * PX + x) * 3 + 3] = bytes(col)

    def rect(cx, cz, s, col):
        # one section, wrapped round the seams (studs -> pixels)
        x0 = int(((cx - s / 2 + WRAP) % SIDE) * k)
        z0 = int(((cz - s / 2 + WRAP) % SIDE) * k)
        w = max(1, round(s * k))
        for dy in range(w):
            for dx in range(w):
                put((x0 + dx) % PX, (z0 + dy) % PX, col)

    # fade circle and the middle
    r = FADE * WRAP * k
    for t in range(2000):
        a = t / 2000 * 2 * math.pi
        put(int(PX / 2 + r * math.cos(a)), int(PX / 2 + r * math.sin(a)), (70, 110, 170))
    for d in range(-6, 7):
        put(PX // 2 + d, PX // 2, (200, 40, 40))
        put(PX // 2, PX // 2 + d, (200, 40, 40))
    for c in sorted(cs, key=lambda c: c["rank"] < share):
        on = c["rank"] < share
        for b in c["blocks"]:
            rect(b["x"], b["z"], b["sx"], (250, 250, 250) if on else (150, 186, 228))
    png(path, img, PX)


def main():
    layout_path, out_dir = sys.argv[1], sys.argv[2]
    prefix = sys.argv[3] if len(sys.argv) > 3 else "clouds"
    os.makedirs(out_dir, exist_ok=True)
    cs = clouds_of(json.load(open(layout_path, encoding="utf-8")))
    sections = sum(len(c["blocks"]) for c in cs)
    print(f"{prefix}: {len(cs)} clouds, {sections} sections")
    for share in SHARES:
        shown = [c for c in cs if c["rank"] < share]
        s = stats(shown)
        print(
            f"  share {share:.2f}: n={s['n']} R={s['ratio']:.2f} cv={s['cv']:.2f} "
            f"nn min/mean={s['nn_min']:.0f}/{s['nn_mean']:.0f} dirs={s['dir_bins']}/12 max={s['dir_max']:.2f} "
            f"empty_windows={s['empty_windows']}/576 vmr={s['vmr']:.2f} touching={s['touching']}"
        )
        if share in (1.0, 0.55):
            draw(os.path.join(out_dir, f"{prefix}-share{int(share * 100):03d}.png"), cs, share)


main()
