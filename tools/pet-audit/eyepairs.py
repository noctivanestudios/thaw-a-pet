"""Blind before/after pairs of pet faces from two pet-audit runs (render step output).

  python eyepairs.py --a <run A dir> --b <run B dir> --ids a,b,c --out <dir> [--seed 1] [--label A,B]

For each species one image <out>/pairs/<NN>_<id>.png: two columns, "1" on the left and "2" on the
right, each with a front close-up of the face, a card-view (q34f) close-up of the face and the whole
card view. Which run is which column is drawn at random per species (seeded); the hidden key goes to
<out>/key.json only. Close-ups frame the eyes (Eye, EyeShine, EyeRim, Pupil, EyeLid, EyeBall
pixels of the flat id pass) of both runs together, so both columns show the same window.
Needs Pillow + numpy (studio env: C:/Noctivane/Tools/Creative/.venv).
"""

import argparse
import json
import os
import random
import re

import numpy as np
from PIL import Image, ImageDraw, ImageFont

FACE = {"Eye", "EyeShine", "EyeRim", "Pupil", "EyeLid", "EyeBall"}
TILE = 300
FONT_B = "C:/Windows/Fonts/segoeuib.ttf"


def base(n):
    return re.sub(r"\d+$", "", n) or n


def eye_box(rdir, view):
    """eye pixel box (x0, y0, x1, y1) as shares of the id image, or None"""
    meta = json.load(open(os.path.join(rdir, "parts.json"), encoding="utf-8"))
    ids = [int(k) for k, n in meta["ids"].items() if base(n) in FACE]
    # the flat id pass, decoded as compose.py does (render.py id_color)
    im = np.asarray(Image.open(os.path.join(rdir, "id", view + ".png")).convert("RGB")).astype(int)
    q = np.clip(np.round((im - 16) / 32).astype(int), 0, 7)
    k = q[..., 0] + 8 * q[..., 1] + 64 * q[..., 2]
    k[im.sum(axis=2) == 0] = 0
    mask = np.isin(k, ids)
    if not mask.any():
        return None
    ys, xs = np.nonzero(mask)
    h, w = mask.shape
    return xs.min() / w, ys.min() / h, (xs.max() + 1) / w, (ys.max() + 1) / h


def crop(img, box, pad=2.4, minimum=0.16):
    x0, y0, x1, y1 = box
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    s = max(x1 - x0, y1 - y0) * pad
    s = min(max(s, minimum), 1.0)
    cx = min(max(cx, s / 2), 1 - s / 2)
    cy = min(max(cy, s / 2), 1 - s / 2)
    W, H = img.size
    return img.crop((int((cx - s / 2) * W), int((cy - s / 2) * H), int((cx + s / 2) * W), int((cy + s / 2) * H))).resize((TILE, TILE), Image.LANCZOS)


def union(a, b):
    if a is None:
        return b
    if b is None:
        return a
    return min(a[0], b[0]), min(a[1], b[1]), max(a[2], b[2]), max(a[3], b[3])


def column(rdir, boxes):
    tiles = []
    for view in ("front", "q34f"):
        img = Image.open(os.path.join(rdir, view + ".png")).convert("RGB")
        box = boxes[view]
        tiles.append(crop(img, box) if box else img.resize((TILE, TILE), Image.LANCZOS))
    tiles.append(Image.open(os.path.join(rdir, "q34f.png")).convert("RGB").resize((TILE, TILE), Image.LANCZOS))
    return tiles


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--a", required=True)
    ap.add_argument("--b", required=True)
    ap.add_argument("--ids", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--label", default="before,after")
    a = ap.parse_args()
    la, lb = a.label.split(",")
    ids = [x for x in a.ids.split(",") if x]
    rng = random.Random(a.seed)
    os.makedirs(os.path.join(a.out, "pairs"), exist_ok=True)
    font = ImageFont.truetype(FONT_B, 26)
    key = {}
    for n, sid in enumerate(ids, start=1):
        ra, rb = os.path.join(a.a, "renders", sid), os.path.join(a.b, "renders", sid)
        boxes = {v: union(eye_box(ra, v), eye_box(rb, v)) for v in ("front", "q34f")}
        swap = rng.random() < 0.5
        left, right = (rb, ra) if swap else (ra, rb)
        key[sid] = {"1": lb if swap else la, "2": la if swap else lb}
        cols = [column(left, boxes), column(right, boxes)]
        head = 40
        sheet = Image.new("RGB", (2 * TILE + 12, head + 3 * TILE + 8), (245, 245, 245))
        d = ImageDraw.Draw(sheet)
        for c, tiles in enumerate(cols):
            x = c * (TILE + 12)
            d.text((x + TILE // 2 - 8, 4), str(c + 1), fill=(20, 20, 20), font=font)
            for r, t in enumerate(tiles):
                sheet.paste(t, (x, head + r * (TILE + 4)))
        sheet.save(os.path.join(a.out, "pairs", f"{n:02d}_{sid}.png"))
    with open(os.path.join(a.out, "key.json"), "w", encoding="utf-8") as f:
        json.dump({"seed": a.seed, "a": a.a, "b": a.b, "key": key}, f, indent=1)
    print(f"eyepairs: {len(ids)} pairs -> {a.out}")


if __name__ == "__main__":
    main()
