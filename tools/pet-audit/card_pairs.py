"""Find pets that may be hard to tell apart in a mixed inventory.

python tools/pet-audit/card_pairs.py --dump full.json --base base/renders \
    --maxed max/renders --out report.json

Use uncomposited, normal-color 64 px q34f renders with matching camera and
lighting at both stages. The alpha silhouette includes translucent details
only at >= 50% opacity. The colors use the full alpha over the inventory
background. Small scores in color or luminance indicate similar cards.
These measurements guide inspection and cannot establish recognition.
"""
import argparse
from hashlib import sha256
from itertools import combinations
import json
from pathlib import Path

import numpy as np
from PIL import Image


BACKGROUND = (74, 127, 168)
SIZE = 64


def roster(data):
    keys = [item["id"] for item in data["species"]]
    if data.get("failures") or len(keys) < 2 or len(set(keys)) != len(keys):
        raise ValueError("expected a successful export of distinct species")
    if any(not k or not k.isascii() or not k.replace("_", "").isalnum() for k in keys):
        raise ValueError("invalid species id")
    return sorted(keys)


def load_card(path):
    with Image.open(path) as image:
        if image.size != (SIZE, SIZE) or image.mode != "RGBA":
            raise ValueError(f"need a 64 px RGBA card at {path}")
        rgba = np.array(image)
    alpha = rgba[:, :, 3:4].astype(np.float32) / 255
    mask = rgba[:, :, 3] >= 128
    if not mask.any() or mask.all():
        raise ValueError(f"empty or opaque card background at {path}")
    rgb = (rgba[:, :, :3] * alpha + np.asarray(BACKGROUND, np.float32) * (1 - alpha)) / 255
    return mask, rgb


def compare(first, second):
    a, x = first
    b, y = second
    union = a | b
    iou = np.count_nonzero(a & b) / np.count_nonzero(union)
    delta = x - y
    rgb = np.sqrt(np.square(delta[union]).mean())
    # Average each 4 by 4 patch. Fine marking differences wash out when
    # a player glances at a grid. Keep this separate from full color.
    patch = delta.reshape(16, 4, 16, 4, 3).mean(axis=(1, 3))
    blocks = union.reshape(16, 4, 16, 4).any(axis=(1, 3))
    gray = patch[blocks] @ np.array([0.2126, 0.7152, 0.0722])
    return dict(iou=float(iou), rgb=float(rgb),
                gray16=float(np.sqrt(np.square(gray).mean())))


def review(keys, base, maxed, limit):
    cards, digest = {}, sha256()
    for stage, root in (("base", base), ("max", maxed)):
        for key in keys:
            path = root / key / "q34f.png"
            cards[stage, key] = load_card(path)
            digest.update(f"{stage}/{key}/".encode() + sha256(path.read_bytes()).digest())
    groups = {"base": [], "max": [], "mixed": [], "evolution": []}
    for ((tier_a, a), x), ((tier_b, b), y) in combinations(cards.items(), 2):
        group = tier_a if tier_a == tier_b else ("evolution" if a == b else "mixed")
        groups[group].append(dict(left=a, right=b, **compare(x, y)))
    result = {"species": len(keys), "renderSha256": digest.hexdigest(),
              "background": "#4A7FA8", "mixedOrder": "base left, max right"}
    for name, pairs in groups.items():
        def shortlist(metric, reverse=False):
            ordered = sorted(pairs, key=lambda p: p[metric], reverse=reverse)
            return [{k: round(v, 6) if isinstance(v, float) else v for k, v in row.items()}
                    for row in ordered[:limit]]

        result[name] = {
            "count": len(pairs),
            "identical": sum(row["rgb"] == 0 for row in pairs),
            "highOverlap": sum(row["iou"] >= 0.80 for row in pairs),
            "shape": shortlist("iou", reverse=True),
            "color": shortlist("rgb"),
            "coarseGray": shortlist("gray16"),
        }
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("dump", "base", "maxed", "out"):
        parser.add_argument("--" + name, type=Path, required=True)
    parser.add_argument("--limit", type=int, default=10)
    args = parser.parse_args()
    if args.limit < 1 or args.maxed.resolve() == args.base.resolve():
        parser.error("use different render folders and a positive shortlist length")
    keys = roster(json.loads(args.dump.read_text(encoding="utf-8")))
    result = review(keys, args.base, args.maxed, args.limit)
    args.out.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    for group in ("base", "max", "mixed", "evolution"):
        table = result[group]
        print(group, table["count"], "pairs,", table["highOverlap"], "high overlap,", table["color"][0])


if __name__ == "__main__":
    main()
