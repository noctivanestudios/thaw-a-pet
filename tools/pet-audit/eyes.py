"""Eye style metrics per species from an export dump (normal variant), and a before/after diff.

  python eyes.py <dump.json> [--csv out.csv]
  python eyes.py <before/dump.json> --after <after/dump.json> [--changed-only]

Per species: the face box the eyes were sized on (export.luau `face`: Features.eyes' A.headSize and
eye mode), the eye height d over the face height (the head's height, the body's on a plan without
a Head part; the length for eyes on the top face), the eye aspect (height / width), the eye colour, the EyeShine offset and size as shares of d,
and the other face parts (rims, lids, pupils, brows). All sizes are divided by the recipe scale.
Everything printed is a measurement, never a verdict.
"""

import argparse
import csv
import json
import re

import numpy as np


def base(n):
    return re.sub(r"\d+$", "", n) or n


def frame(p):
    c = p["cframe"]
    return np.array(c[:3], dtype=float), np.array(c[3:], dtype=float).reshape(3, 3)


def species_eyes(v):
    s = float(v["recipe"].get("s", 1) or 1)
    face = v.get("face") or {}
    hs = face.get("headSize")
    mode = face.get("eyeMode")
    parts = v["parts"]
    eyes = [p for p in parts if p["name"] == "Eye"]
    shines = [p for p in parts if p["name"] == "EyeShine"]
    # the face the eye band is measured on (Features.eyeHeight): the head, or the body on a plan
    # without a Head part
    box = hs if face.get("hasHead", True) else face.get("bodySize", hs)
    faceh = None
    if box:
        faceh = box[2] if mode == "top" else box[1]
    out = {
        "plan": v["plan"],
        "mode": mode,
        "style": face.get("eyeStyle"),
        "stalk": face.get("eyeStalk"),
        "eyeScale": face.get("eyeScale"),
        "head": hs,
        "eyes": len(eyes),
        "d": None,
        "ratio": None,
        "aspect": None,
        "color": None,
        "shine": None,
        "others": sorted({base(p["name"]) for p in parts if re.search(r"Eye|Brow|Lid|Pupil|Iris", p["name"])} - {"Eye", "EyeShine"}),
    }
    if not eyes:
        return out
    e = eyes[0]
    h, w = e["size"][1] / s, e["size"][0] / s
    out["d"] = round(h, 3)
    out["aspect"] = round(h / w, 3) if w > 0 else None
    out["color"] = e["color"]
    if faceh:
        out["ratio"] = round(h / faceh, 3)
    if shines:
        pe, re_ = frame(e)
        best = min(shines, key=lambda x: np.linalg.norm(frame(x)[0] - pe))
        ps, _ = frame(best)
        loc = re_.T @ (ps - pe) / s
        out["shine"] = [round(float(abs(loc[0]) / h), 3), round(float(loc[1] / h), 3), round(best["size"][1] / s / h, 3)]
    return out


def load(path):
    with open(path, encoding="utf-8") as f:
        dump = json.load(f)
    return {sp["id"]: sp["variants"] for sp in dump["species"]}


def same_model(a, b):
    pa, pb = a["parts"], b["parts"]
    if len(pa) != len(pb):
        return False
    for x, y in zip(pa, pb):
        if x["name"] != y["name"] or x["color"] != y["color"]:
            return False
        if np.abs(np.array(x["cframe"]) - np.array(y["cframe"])).max() > 1e-4:
            return False
        if np.abs(np.array(x["size"]) - np.array(y["size"])).max() > 1e-4:
            return False
    return True


def fmt(m):
    sh = m["shine"]
    return (
        f"{m['plan']:<10} {str(m['mode']):<6} {str(m['style'] or ''):<6} n={m['eyes']} "
        f"d={m['d']} ratio={m['ratio']} aspect={m['aspect']} {m['color']} "
        f"shine={sh} {','.join(m['others'])}"
    )


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("dump")
    ap.add_argument("--after")
    ap.add_argument("--csv")
    ap.add_argument("--changed-only", action="store_true")
    a = ap.parse_args()
    before = load(a.dump)
    if not a.after:
        rows = []
        for sid, vs in before.items():
            m = species_eyes(vs["normal"])
            rows.append((sid, m))
            print(f"{sid:<22} {fmt(m)}")
        r = [m["ratio"] for _, m in rows if m["ratio"] is not None]
        print(f"species {len(rows)}; ratio min {min(r):.3f} median {float(np.median(r)):.3f} max {max(r):.3f}")
        if a.csv:
            with open(a.csv, "w", newline="", encoding="utf-8") as f:
                w = csv.writer(f)
                w.writerow(["id", "plan", "mode", "style", "eyes", "d", "ratio", "aspect", "color", "shine", "others"])
                for sid, m in rows:
                    w.writerow([sid, m["plan"], m["mode"], m["style"], m["eyes"], m["d"], m["ratio"], m["aspect"], m["color"], m["shine"], " ".join(m["others"])])
        return
    after = load(a.after)
    changed = []
    for sid, vs in before.items():
        va = after.get(sid)
        if va is None:
            print(f"{sid}: missing after")
            continue
        diff = [v for v in vs if not same_model(vs[v], va[v])]
        if diff:
            changed.append(sid)
        if diff or not a.changed_only:
            mb, ma = species_eyes(vs["normal"]), species_eyes(va["normal"])
            print(f"{sid:<22} {'CHANGED' if diff else 'same':<7} ratio {mb['ratio']} -> {ma['ratio']}  aspect {mb['aspect']} -> {ma['aspect']}  d {mb['d']} -> {ma['d']}")
    print(f"changed {len(changed)} of {len(before)}: {','.join(changed)}")


if __name__ == "__main__":
    main()
