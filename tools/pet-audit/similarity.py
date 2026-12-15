"""Rank lookalikes using the actual Block/Wedge geometry from export.luau.

  lune run tools/pet-audit/export.luau src/shared <dump.json>
  python tools/pet-audit/similarity.py --dump <dump.json> --out <directory>

Uses the same Pillow + numpy environment as compose.py. Each orthographic view
is centered and fit independently into 58 of 64 pixels. The score is the mean
intersection over union of the front, three-quarter and side silhouettes.
Compare scores from the same cameras. These are candidates for visual review,
not recognition rates. The scan ignores color, transparency, world size and
animation. See render.py for the perspective card camera and actual palette.
"""

import argparse
from itertools import combinations, product
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

VIEWS = ((0, 0), (0.7, 0.26), (math.pi / 2, 0))
CORNERS = list(product((-1, 1), repeat=3))
VERTICES = {
    "Block": np.array(CORNERS),
    "Wedge": np.array([p for p in CORNERS if p[1] <= p[2]]),
}


def vertices(part):
    if part.get("mesh") or part["shape"] not in VERTICES:
        raise ValueError(f"unsupported geometry for {part['name']}")
    frame = np.array(part["cframe"])
    points = VERTICES[part["shape"]] * np.array(part["size"]) / 2
    return points @ frame[3:].reshape(3, 3).T + frame[:3]


def project(shapes, yaw, elevation):
    c, s = math.cos(yaw), math.sin(yaw)
    v, u = math.cos(elevation), math.sin(elevation)
    axes = np.array([[c, 0, s], [s * u, -v, -c * u]])
    projected = [shape @ axes.T for shape in shapes]
    xy = np.vstack(projected)
    middle = (xy.min(0) + xy.max(0)) / 2
    scale = 232 / np.ptp(xy, axis=0).max()
    image = Image.new("L", (256, 256), 0)
    draw = ImageDraw.Draw(image)
    for shape in projected:
        points = (shape - middle) * scale + 128
        # The union of these triangles is the projected convex hull. No depth
        # ordering or face culling is needed for an opaque silhouette.
        for triangle in combinations(map(tuple, points.tolist()), 3):
            draw.polygon(triangle, fill=255)
    return image.resize((64, 64), Image.Resampling.LANCZOS)


def bits(mask):
    return int.from_bytes(np.packbits(np.asarray(mask) > 127).tobytes(), "big")


def rank(masks):
    packed = {key: [bits(m) for m in views] for key, views in masks.items()}
    result = []
    for a, b in combinations(packed, 2):
        scores = [(x & y).bit_count() / (x | y).bit_count() for x, y in zip(packed[a], packed[b])]
        result.append((round(sum(scores) / len(scores), 4), a, b))
    return sorted(result, reverse=True)


def sheets(masks, out):
    try:
        font = ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", 14)
    except OSError:
        font = ImageFont.load_default()
    keys = list(masks)
    for start in range(0, len(keys), 55):
        page = keys[start : start + 55]
        image = Image.new("RGB", (1040, 90 * math.ceil(len(page) / 5)), "white")
        draw = ImageDraw.Draw(image)
        for i, key in enumerate(page):
            x, y = i % 5 * 208, i // 5 * 90
            draw.text((x + 6, y + 66), key, font=font, fill="#254a6f")
            for j, mask in enumerate(masks[key]):
                left = x + j * 66 + 4
                image.paste("#122437", (left, y, left + 64, y + 64), mask)
        image.save(out / f"silhouettes-{start // 55 + 1}.png")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dump", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    data = json.loads(args.dump.read_text(encoding="utf-8"))
    if data.get("failures"):
        raise ValueError("resolve pet export failures before comparing silhouettes")
    masks = {}
    for entry in data["species"]:
        key = entry["id"]
        if key in masks:
            raise ValueError(f"duplicate species {key}")
        shapes = [vertices(part) for part in entry["variants"]["normal"]["parts"]]
        masks[key] = [project(shapes, *angles) for angles in VIEWS]
    if len(masks) < 2:
        raise ValueError("at least two species are required")
    scores = rank(masks)
    args.out.mkdir(parents=True, exist_ok=True)
    (args.out / "scores.json").write_text(json.dumps(scores), encoding="utf-8")
    sheets(masks, args.out)
    print(f"{len(masks)} species, {len(scores)} pairs")
    for score, first, second in scores[:10]:
        print(f"{score:.4f}  {first}  {second}")


if __name__ == "__main__":
    main()
