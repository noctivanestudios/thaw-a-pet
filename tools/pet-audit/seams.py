"""Offline checks on a complete pet-audit export, using NSIE's convex part geometry.

node tools/pet-audit/run.mjs --steps export --out <dir>
C:/Noctivane/Tools/SpatialIntelligence/.venv/Scripts/python.exe tools/pet-audit/seams.py <dir>/dump.json

Normal poses only. A hidden joint is fine. Sample exterior, same-facing planes
for conflicting paint and check the complete end faces of known inset joints.
Run anim_audit.luau separately for moving limbs and render.py for visual review.
"""
import argparse
import itertools
import json
from pathlib import Path

import numpy as np
from nsie.geom import Box, aabb_overlap, sat


def surfaces(box):
    """Unit outward normals and support planes, including the sloping wedge face."""
    x, y, z = box.r.T
    if box.shape == "Wedge":
        normals = np.array([x, -x, -y, z, box.normals[3]])
    else:
        normals = np.array([x, -x, y, -y, z, -z])
    return normals, (box.vertices @ normals.T).max(axis=0)


def exposed(a, b, normal, plane, geometry):
    # Sample the common projected footprint. Restrict the grid to the overlap
    # so a thin mark on a large slab gets the same coverage as a full face.
    u = np.cross(normal, np.eye(3)[np.argmin(abs(normal))])
    u /= np.linalg.norm(u)
    axes = np.stack((u, np.cross(normal, u)))
    va, vb = a.vertices @ axes.T, b.vertices @ axes.T
    low = np.maximum(va.min(0), vb.min(0))
    high = np.minimum(va.max(0), vb.max(0))
    if np.any(high - low < 0.002):
        return False
    grid = np.linspace(low, high, 18)[1:-1]
    uv = np.array(list(itertools.product(*grid.T)))
    points = uv @ axes + normal * plane
    for box in (a, b):
        normals, levels = geometry[id(box)]
        # Stay inside the face edges. Adjacent rectangles sharing an edge
        # are safe, even if quantization pushes one across it by a few ulps.
        margins = np.where(normals @ normal > 0.99999, 0.001, -0.0005)
        points = points[np.all(points @ normals.T <= levels + margins, axis=1)]
    if len(points) == 0:
        return False
    for key, (normals, levels) in geometry.items():
        if key not in (id(a), id(b)):
            points = points[~np.all((points + normal * 0.001) @ normals.T <= levels, axis=1)]
            if len(points) == 0:
                return False
    return True


def seams(parts):
    boxes = {}
    paint = {}
    for p in parts:
        if p["shape"] not in ("Block", "Wedge") or p.get("mesh"):
            raise ValueError(f"unsupported primitive {p['name']}")
        if p["transparency"] > 0:
            continue
        boxes[p["name"]] = Box.from_cf(p["cframe"], p["size"], p["shape"])
        paint[p["name"]] = (p["color"], p["material"])
    geometry = {id(b): surfaces(b) for b in boxes.values()}
    for left, right in itertools.combinations(boxes, 2):
        a, b = boxes[left], boxes[right]
        if paint[left] == paint[right] or not aabb_overlap(a.aabb, b.aabb):
            continue
        na, da = geometry[id(a)]
        nb, db = geometry[id(b)]
        for i, j in np.argwhere(na @ nb.T > 0.9999999):
            if abs(da[i] - db[j]) <= 0.0005 and exposed(a, b, na[i], max(da[i], db[j]), geometry):
                yield f"exposed coplanar faces {left}/{right}"
                break

    # The wrist is the end closest to the hand. Checking just its centre
    # misses a rotated corner breaking through the light paint of the paw.
    for arm, cap in (("Arm", "Hand"), ("Arm2", "Hand2"), ("Arm", "ToePad"), ("Arm2", "ToePad3")):
        if arm not in boxes or cap not in boxes or paint[arm] == paint[cap]:
            continue
        bar, socket = boxes[arm], boxes[cap]
        # A narrow hand enters a wider sleeve, reversing the usual paw joint.
        # Measure its shoulder-facing end, including all four corners.
        if cap.startswith("Hand") and np.all(socket.half[[0, 2]] < bar.half[[0, 2]]):
            bar, socket = socket, bar
        direction = 1 if (socket.p - bar.p) @ bar.r[:, 1] >= 0 else -1
        end = bar.vertices[(bar.vertices - bar.p) @ bar.r[:, 1] * direction > 0]
        clearance = (socket.half - abs((end - socket.p) @ socket.r)).min()
        if clearance < -0.0005:
            yield f"{arm}/{cap} end clearance {clearance:.4f} studs"

    if "LilyPad" in boxes:
        pad, head = boxes["LilyPad"], boxes["HeadCore"]
        bottom = pad.vertices[(pad.vertices - pad.p) @ pad.r[:, 1] < 0]
        if np.any((bottom - head.p) @ head.r[:, 1] > head.half[1] - 0.005):
            yield "raised lily pad edge"
    if "Dorsal" in boxes:
        for name, box in boxes.items():
            if name.startswith("GoldScale") and sat(box, boxes["Dorsal"])[0] > 0:
                yield f"{name} intersects dorsal fin"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dump", type=Path)
    args = parser.parse_args()
    data = json.loads(args.dump.read_text(encoding="utf8"))
    species = data["species"]
    if data["failures"] or not species or {s["id"] for s in species} != {s["id"] for s in data["catalog"]}:
        raise SystemExit("need a successful full-catalog export")
    issues = []
    for entry in species:
        parts = entry["variants"]["normal"]["parts"]
        issues.extend(f"{entry['id']}: {msg}" for msg in seams(parts))
    for error in issues:
        print(error)
    print(f"Checked {len(species)} species, {len(issues)} findings")
    return int(bool(issues))


if __name__ == "__main__":
    raise SystemExit(main())
