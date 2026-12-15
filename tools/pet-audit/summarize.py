"""Aggregate metrics.json into markdown tables for the audit report (stdout).

  python summarize.py <audit dir>/metrics.json
"""

import json
import sys

m = json.load(open(sys.argv[1], encoding="utf-8"))
S = m["species"]
ids = list(S)


def row(*c):
    print("| " + " | ".join(str(x) for x in c) + " |")


def section(title, items, cols, fn):
    print(f"\n### {title} ({len(items)})\n")
    if not items:
        print("none")
        return
    row(*cols)
    row(*["---"] * len(cols))
    for it in items:
        row(*fn(it))


print(f"species: {len(ids)}")
parts = sorted(S[i]["parts"] for i in ids)
print(f"parts per pet: min {parts[0]} median {parts[len(parts) // 2]} max {parts[-1]}")
prims = {}
for i in ids:
    for k, v in S[i]["primitives"].items():
        prims[k] = prims.get(k, 0) + v
print("primitives:", prims)
mats = {}
for i in ids:
    for k, v in S[i]["materials"].items():
        mats[k] = mats.get(k, 0) + v
print("materials:", mats)

section(
    "Pivot or facing off",
    [i for i in ids if (S[i]["pivot_offset_from_bottom_centre"] or 0) > 0.01 or (S[i]["pivot_rotation_error"] or 0) > 1e-3 or (S[i]["facing"].get("head_ahead_of_body") or 0) < 0],
    ["species", "pivot offset", "rot err", "head ahead", "eyes ahead"],
    lambda i: (i, S[i]["pivot_offset_from_bottom_centre"], S[i]["pivot_rotation_error"], S[i]["facing"].get("head_ahead_of_body"), S[i]["facing"].get("eyes_ahead_of_body")),
)
section(
    "Outside the plan size range (builder test ranges)",
    [i for i in ids if S[i]["plan_range_check"]],
    ["species", "plan", "out"],
    lambda i: (i, S[i]["plan"], "; ".join(S[i]["plan_range_check"])),
)
longest = sorted(ids, key=lambda i: S[i]["longest_dim"])
print("\nlongest dimension (studs): min", longest[0], S[longest[0]]["longest_dim"], "max", longest[-1], S[longest[-1]]["longest_dim"])
lens = sorted(ids, key=lambda i: S[i]["dims_studs"]["length_z"])
print("length (z): min", lens[0], S[lens[0]]["dims_studs"]["length_z"], "max", lens[-1], S[lens[-1]]["dims_studs"]["length_z"])
section(
    "Floating groups",
    [i for i in ids if S[i]["floating"]],
    ["species", "groups"],
    lambda i: (i, "; ".join(f"{'+'.join(g['parts'])} (gap {g['gap_to_body_chain']})" for g in S[i]["floating"])),
)
section(
    "Passes through (second piece sticks out >= 0.05 stud)",
    [i for i in ids if S[i]["pass_through"]],
    ["species", "parts"],
    lambda i: (i, "; ".join(f"{p['part']} through {p['through']} ({p['second_piece_protrusion']})" for p in S[i]["pass_through"][:5]) + (f" +{len(S[i]['pass_through']) - 5}" if len(S[i]["pass_through"]) > 5 else "")),
)
section(
    "Cylinders with both flat ends exposed (>10% of each end)",
    [i for i in ids if S[i]["cylinder_ends_exposed"]],
    ["species", "cylinders (end -x / end +x exposed)"],
    lambda i: (i, "; ".join(f"{c['part']} {c['end_minus_x']:.0%}/{c['end_plus_x']:.0%}" for c in S[i]["cylinder_ends_exposed"][:6])),
)
section(
    "Coincident same-facing surfaces (z-fight risk)",
    [i for i in ids if S[i]["coincident_surfaces"]],
    ["species", "pairs (area stud^2)"],
    lambda i: (i, "; ".join(f"{c['a']}~{c['b']} {c['area']}" for c in S[i]["coincident_surfaces"][:5])),
)
section(
    "Parts hidden in all 8 views",
    [i for i in ids if S[i]["hidden_parts"]],
    ["species", "parts"],
    lambda i: (i, ", ".join(S[i]["hidden_parts"])),
)
section("Below ground", [i for i in ids if S[i]["below_ground"]], ["species", "parts"], lambda i: (i, S[i]["below_ground"]))
section(
    "Mirror pairs offset > 0.03 stud or shape > 5% (pattern parts excluded)",
    [i for i in ids if S[i]["symmetry_offsets"]],
    ["species", "pairs"],
    lambda i: (i, "; ".join(f"{p['left']}/{p['right']} off {p['offset']} shape {p['shape_diff']}" for p in S[i]["symmetry_offsets"][:4])),
)
eye_rows = []
for i in ids:
    eyes = S[i]["eyes"]
    if not eyes:
        eye_rows.append((i, 0, "-", "-", "-", "-"))
        continue
    dmin = min(e["phone_diam_px"] for e in eyes)
    cmin = min((e["contrast_card"] or 0) for e in eyes)
    card = min(e["px_card256"] for e in eyes)
    ratio = min((e["ratio_to_head"] or 0) for e in eyes)
    eye_rows.append((i, len(eyes), dmin, cmin, card, ratio))
section(
    "Eyes: small at phone size (< 2.5 px) or low contrast (< 3:1) or not visible in card view",
    [r for r in eye_rows if r[1] == 0 or r[2] == "-" or r[2] < 2.5 or r[3] < 3 or r[4] == 0],
    ["species", "eyes", "min phone diam px", "min contrast", "min card px (256)", "min eye/head"],
    lambda r: r,
)
ds = sorted(r[2] for r in eye_rows if r[2] != "-")
print(f"\nphone eye diameter px: min {ds[0]} p25 {ds[len(ds) // 4]} median {ds[len(ds) // 2]} max {ds[-1]}")
section(
    "Variants that barely change the colour (dE < 15 vs normal)",
    [(i, v) for i in ids for v, x in S[i]["variants"].items() if v != "normal" and x["mean_color_dE_vs_normal"] < 15],
    ["species", "variant", "dE"],
    lambda t: (t[0], t[1], S[t[0]]["variants"][t[1]]["mean_color_dE_vs_normal"]),
)
section(
    "Most similar pairs, any plan (silhouette IoU mean of phone/front/left/top)",
    m["similar_pairs_top"][:25],
    ["a", "b", "plans", "IoU phone/front/left/top", "mean", "colour dE"],
    lambda p: (p["a"], p["b"], "/".join(p["plans"]), p["iou_phone_front_left_top"], p["iou_mean"], p["mean_colour_dE"]),
)
section(
    "Near twins: silhouette IoU mean >= 0.8 and colour dE < 20",
    [p for p in m["similar_pairs_top"] if p["iou_mean"] >= 0.8 and p["mean_colour_dE"] < 20],
    ["a", "b", "plans", "IoU mean", "colour dE"],
    lambda p: (p["a"], p["b"], "/".join(p["plans"]), p["iou_mean"], p["mean_colour_dE"]),
)
