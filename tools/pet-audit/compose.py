"""Pet audit: pixel metrics, near-duplicates, metrics.json and one contact sheet per species.

  python compose.py --dump dump.json --out OUTDIR --spec tests/PetBuilder.spec.luau [--ids a,b]

Needs Pillow + numpy (studio env: C:/Noctivane/Tools/Creative/.venv). Reads what render.py wrote
under OUTDIR/renders/<id>/ and writes OUTDIR/sheets/<NNN>_<id>.png, OUTDIR/metrics.json and
OUTDIR/excerpts/<id>.txt (the metrics text block printed on each sheet).
Everything printed is a measurement, never a verdict.
"""

import argparse
import json
import math
import os
import re

import numpy as np
from PIL import Image, ImageDraw, ImageFont

VIEWS = ["front", "back", "left", "right", "top", "under", "q34f", "q34b"]
FACE = {"Eye", "EyeShine", "Pupil"}
PATTERN_BASES = ("Spot", "Stripe", "Dot", "Shine", "Freckle", "Speck", "Scute", "Sparkle", "Gem", "Star", "Patch")
FONT = "C:/Windows/Fonts/segoeui.ttf"
FONT_B = "C:/Windows/Fonts/segoeuib.ttf"
MONO = "C:/Windows/Fonts/consola.ttf"


def base_name(n):
    return re.sub(r"\d+$", "", n) or n


def hex_rgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i : i + 2], 16) for i in (0, 2, 4)], dtype=float)


def rel_lum(rgb):
    c = np.asarray(rgb, dtype=float) / 255
    c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    return float(0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2])


def contrast(a, b):
    la, lb = rel_lum(a), rel_lum(b)
    hi, lo = max(la, lb), min(la, lb)
    return (hi + 0.05) / (lo + 0.05)


def to_lab(rgb):
    c = np.asarray(rgb, dtype=float) / 255
    c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    m = np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]])
    xyz = m @ c / np.array([0.95047, 1.0, 1.08883])
    f = np.where(xyz > 0.008856, np.cbrt(xyz), 7.787 * xyz + 16 / 116)
    return np.array([116 * f[1] - 16, 500 * (f[0] - f[1]), 200 * (f[1] - f[2])])


def decode_ids(path):
    a = np.asarray(Image.open(path).convert("RGB")).astype(int)
    bg = a.sum(axis=2) == 0
    q = np.clip(np.round((a - 16) / 32).astype(int), 0, 7)
    k = q[..., 0] + 8 * q[..., 1] + 64 * q[..., 2]
    k[bg] = 0
    return k


def parse_ranges(spec_path):
    out = {}
    if not spec_path or not os.path.exists(spec_path):
        return out
    txt = open(spec_path, encoding="utf-8").read()
    for m in re.finditer(
        r"(\w+)\s*=\s*\{\s*h\s*=\s*\{\s*([\d.]+),\s*([\d.]+)\s*\},\s*l\s*=\s*\{\s*([\d.]+),\s*([\d.]+)\s*\},\s*w\s*=\s*\{\s*([\d.]+),\s*([\d.]+)\s*\}",
        txt,
    ):
        v = [float(x) for x in m.groups()[1:]]
        out[m.group(1)] = {"h": v[0:2], "l": v[2:4], "w": v[4:6]}
    return out


def dilate(mask, r):
    out = mask.copy()
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            if dx * dx + dy * dy <= r * r:
                out |= np.roll(np.roll(mask, dy, 0), dx, 1)
    return out


def pool_mask(ids, n=64):
    h = ids.shape[0] // n
    m = (ids > 0).reshape(n, h, n, h)
    return m.mean(axis=(1, 3)) >= 0.5


def frame_of(p):
    c = p["cframe"]
    return np.array(c[:3]), np.array(c[3:]).reshape(3, 3)


def species_metrics(entry, rdir, ranges):
    normal = entry["variants"]["normal"]
    parts = normal["parts"]
    meta = json.load(open(os.path.join(rdir, "parts.json"), encoding="utf-8"))
    g = json.load(open(os.path.join(rdir, "geom.json"), encoding="utf-8"))
    names = {int(k): v for k, v in meta["ids"].items()}
    by_name = {p["name"]: p for p in parts}
    idmaps = {v: decode_ids(os.path.join(rdir, "id", v + ".png")) for v in VIEWS + ["phone64"]}
    px = {v: {} for v in idmaps}
    for v, k in idmaps.items():
        u, c = np.unique(k, return_counts=True)
        px[v] = {names[int(x)]: int(n) for x, n in zip(u, c) if x != 0}
    total_vis = {p["name"]: sum(px[v].get(p["name"], 0) for v in VIEWS) for p in parts}
    hidden = [n for n, c in total_vis.items() if c == 0]
    # palette by visible area over the eight views
    share = {}
    for p in parts:
        share[p["color"]] = share.get(p["color"], 0) + total_vis[p["name"]]
    tot = sum(share.values()) or 1
    palette = sorted(({"hex": h, "share": round(c / tot, 3)} for h, c in share.items()), key=lambda x: -x["share"])
    mean_rgb = sum(hex_rgb(h) * c for h, c in share.items()) / tot
    # size and contract
    lo, hi = np.array(g["bbox_lo"]), np.array(g["bbox_hi"])
    dims = hi - lo  # x, y, z
    s = float(entry["variants"]["normal"]["recipe"].get("s", 1) or 1)
    W, H, L = (float(x) for x in dims)
    rng = ranges.get(normal["plan"])
    out_of_range = []
    if rng:
        for ax, val in (("h", H / s), ("l", L / s), ("w", W / s)):
            a, b = rng[ax]
            if val < a - 1e-3 or val > b + 1e-3:
                out_of_range.append(f"{ax}={val:.2f} not in [{a},{b}]")
    pivot = np.array(normal["pivot"]) if normal.get("pivot") else None
    piv_pos_err = None
    piv_rot_err = None
    if pivot is not None:
        bc = np.array([(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2])
        piv_pos_err = float(np.linalg.norm(pivot[:3] - bc))
        piv_rot_err = float(np.abs(pivot[3:].reshape(3, 3) - np.eye(3)).max())
    # anatomy
    heads = [p for p in parts if base_name(p["name"]) == "Head"]
    body = by_name.get("Body")
    eyes = [p for p in parts if base_name(p["name"]) == "Eye"]
    facing = {}
    if body is not None:
        bz = frame_of(body)[0][2]
        if heads:
            facing["head_ahead_of_body"] = round(float(bz - np.mean([frame_of(h)[0][2] for h in heads])), 3)
        if eyes:
            facing["eyes_ahead_of_body"] = round(float(bz - np.mean([frame_of(e)[0][2] for e in eyes])), 3)
    eye_info = []
    q = idmaps["q34f"]
    for e in eyes:
        pos, rot = frame_of(e)
        head = min(heads, key=lambda h: np.linalg.norm(frame_of(h)[0] - pos)) if heads else body
        hsz = sorted(head["size"])[:2] if head else [1, 1]
        d = float(e["size"][1])
        ring_c = None
        eid = [k for k, n in names.items() if n == e["name"]][0]
        emask = q == eid
        cr = None
        if emask.any():
            # the ring around the eye, ignoring every eye, pupil and shine (another eye is not a background)
            eyeish = np.zeros_like(emask)
            for k, n in names.items():
                if base_name(n) in ("Eye", "EyeShine", "Pupil"):
                    eyeish |= q == k
            unit = emask.copy()
            for k, n in names.items():
                if base_name(n) in ("EyeShine", "Pupil") and np.any(dilate(emask, 2) & (q == k)):
                    unit |= q == k
            ring = dilate(unit, 3) & ~eyeish & (q > 0)
            if ring.any():
                u, c = np.unique(q[ring], return_counts=True)
                ring_c = names[int(u[np.argmax(c)])]
                cr = round(contrast(hex_rgb(e["color"]), hex_rgb(by_name[ring_c]["color"])), 2)
        ph = px["phone64"].get(e["name"], 0)
        eye_info.append(
            {
                "part": e["name"],
                "height": round(d, 3),
                "head": head["name"] if head else None,
                "ratio_to_head": round(d / max(1e-6, min(hsz)), 3) if head else None,
                "px_front256": px["front"].get(e["name"], 0),
                "px_card256": px["q34f"].get(e["name"], 0),
                "px_phone64": ph,
                "phone_diam_px": round(2 * math.sqrt(ph / math.pi), 2),
                "surround": ring_c,
                "contrast_card": cr,
                "material": e["material"],
                "color": e["color"],
            }
        )
    head_ratio = None
    if heads and body is not None:
        h0 = heads[0]
        head_ratio = round(float(max(h0["size"]) / max(1e-6, H)), 3)
    # symmetry facts
    # radial plans (jelly, octopus, star) and serpent body segments are not left/right pairs
    radial = normal["plan"] in ("jelly", "octopus", "star")
    skip = PATTERN_BASES + ("Seg", "RingBand")
    sym_off = [
        pr
        for pr in g["pairs"]
        if (pr["offset"] > 0.03 or pr["shape_diff"] > 0.05) and not base_name(pr["right"]).endswith(skip) and not radial
    ]
    unpaired = [u for u in g["unpaired"] if not base_name(u["part"]).endswith(skip) and not radial]
    # passes through with a real second piece
    pts = []
    for r in g["pass_through"]:
        pieces = sorted(r["pieces"], key=lambda x: -x["protrusion"])
        if len(pieces) >= 2 and pieces[1]["protrusion"] >= 0.05:
            pts.append({"part": r["part"], "through": r["through"], "second_piece_protrusion": pieces[1]["protrusion"]})
    pts.sort(key=lambda x: -x["second_piece_protrusion"])
    # primitives / materials
    prim = {}
    mats = {}
    for p in parts:
        k = "ell" if p.get("mesh") else (p.get("shape") or "Block").lower()
        prim[k] = prim.get(k, 0) + 1
        mats[p["material"]] = mats.get(p["material"], 0) + 1
    # variants
    var = {}
    geo_same = True
    for v, ve in entry["variants"].items():
        vp = ve["parts"]
        if len(vp) != len(parts) or any(
            a["name"] != b["name"] or np.abs(np.array(a["cframe"]) - np.array(b["cframe"])).max() > 1e-4 or np.abs(np.array(a["size"]) - np.array(b["size"])).max() > 1e-4
            for a, b in zip(vp, parts)
        ):
            geo_same = False
        vmean = sum(hex_rgb(b["color"]) * total_vis[a["name"]] for a, b in zip(parts, vp)) / tot
        var[v] = {
            "parts": len(vp),
            "mean_color_dE_vs_normal": round(float(np.linalg.norm(to_lab(vmean) - to_lab(mean_rgb))), 1),
            "max_transparency": round(max(b["transparency"] for b in vp), 2),
            "max_reflectance": round(max(b["reflectance"] for b in vp), 2),
            "neon": sum(1 for b in vp if b["material"] == "Neon"),
            "extras": [x.get("name") for x in ve.get("extras", [])],
        }
    return {
        "id": entry["id"],
        "name": normal["name"],
        "plan": normal["plan"],
        "rarity": normal["rarity"],
        "biome": normal["biome"],
        "feature": normal["feature"],
        "recipe_scale": s,
        "dims_studs": {"length_z": round(L, 3), "height_y": round(H, 3), "width_x": round(W, 3)},
        "longest_dim": round(max(L, H, W), 3),
        "length_vs_4_contract": round((L - 4) / 4, 3),
        "plan_range_check": out_of_range,
        "pivot_offset_from_bottom_centre": None if piv_pos_err is None else round(piv_pos_err, 4),
        "pivot_rotation_error": None if piv_rot_err is None else round(piv_rot_err, 5),
        "facing": facing,
        "parts": len(parts),
        "primitives": prim,
        "materials": mats,
        "transparent_parts": [p["name"] for p in parts if p["transparency"] > 0],
        "palette_visible": palette[:8],
        "mean_rgb": [round(float(x), 1) for x in mean_rgb],
        "eyes": eye_info,
        "head_height_share": head_ratio,
        "hidden_parts": hidden,
        "floating": g["floating"],
        "pass_through": pts,
        "coincident_surfaces": g["coincident"],
        "cylinder_ends_exposed": [c for c in g.get("cyl_ends", []) if min(c["end_minus_x"], c["end_plus_x"]) > 0.1],
        "below_ground": g["below_ground"],
        "ground_contact": g["ground_contact"],
        "symmetry_offsets": sym_off,
        "body_centre_x": g.get("body_centre_x"),
        "unpaired_offcentre": unpaired,
        "variants": var,
        "variant_geometry_identical": geo_same,
        "visible_px": {v: px[v] for v in ("front", "q34f", "phone64")},
    }


def similarity(all_ids, out):
    masks = {}
    for sid in all_ids:
        rd = os.path.join(out, "renders", sid, "id")
        ms = [decode_ids(os.path.join(rd, "phone64.png")) > 0]
        for v in ("front", "left", "top"):
            ms.append(pool_mask(decode_ids(os.path.join(rd, v + ".png"))))
        masks[sid] = ms
    res = {}
    ids = list(all_ids)
    for i, a in enumerate(ids):
        for b in ids[i + 1 :]:
            ious = []
            for ma, mb in zip(masks[a], masks[b]):
                inter = np.logical_and(ma, mb).sum()
                uni = np.logical_or(ma, mb).sum() or 1
                ious.append(inter / uni)
            res[(a, b)] = [float(x) for x in ious]
    return res


def font(path, size):
    try:
        return ImageFont.truetype(path, size)
    except OSError:
        return ImageFont.load_default()


def excerpt(m, near):
    d = m["dims_studs"]
    lines = []
    lines.append(
        f"Size L x H x W = {d['length_z']:.2f} x {d['height_y']:.2f} x {d['width_x']:.2f} studs (recipe s={m['recipe_scale']}); "
        f"longest {m['longest_dim']:.2f}; length vs 4-stud contract {m['length_vs_4_contract'] * 100:+.0f}%; "
        f"plan range: {'ok' if not m['plan_range_check'] else '; '.join(m['plan_range_check'])}"
    )
    f = m["facing"]
    lines.append(
        f"Pivot: offset from bottom-centre {m['pivot_offset_from_bottom_centre']} studs, rotation error {m['pivot_rotation_error']}; "
        f"head ahead of body (-Z) by {f.get('head_ahead_of_body')}, eyes ahead by {f.get('eyes_ahead_of_body')}; "
        f"parts {m['parts']}/40 {m['primitives']}; materials {m['materials']}"
    )
    eyes = m["eyes"]
    if eyes:
        es = "; ".join(
            f"{e['part']}: h={e['height']:.2f} ({e['ratio_to_head']}x {e['head']}), card px {e['px_card256']}, phone64 diam {e['phone_diam_px']}px, contrast {e['contrast_card']}:1 vs {e['surround']}"
            for e in eyes
        )
    else:
        es = "no part named Eye"
    lines.append(f"Eyes {len(eyes)}: {es}")
    fl = ", ".join(f"[{'+'.join(x['parts'])}] gap {x['gap_to_body_chain']}" for x in m["floating"]) or "none"
    pt = ", ".join(f"{x['part']} through {x['through']} ({x['second_piece_protrusion']})" for x in m["pass_through"][:6]) or "none"
    if len(m["pass_through"]) > 6:
        pt += f", +{len(m['pass_through']) - 6} more"
    co = ", ".join(f"{x['a']}~{x['b']} {x['area']}st2" for x in m["coincident_surfaces"][:5]) or "none"
    ce = ", ".join(f"{c['part']} ({c['end_minus_x']:.0%}/{c['end_plus_x']:.0%})" for c in m["cylinder_ends_exposed"][:6]) or "none"
    lines.append(f"Floating groups: {fl} | Passes through (2nd piece protrusion): {pt} | Cylinders with both flat ends exposed: {ce}")
    lines.append(f"Coincident same-facing surfaces (z-fight risk): {co} | Hidden in all 8 views: {', '.join(m['hidden_parts']) or 'none'} | Below ground: {m['below_ground'] or 'none'}; ground contact: {', '.join(m['ground_contact'][:6])}")
    so = ", ".join(f"{x['left']}/{x['right']} off {x['offset']} shape {x['shape_diff']}" for x in m["symmetry_offsets"][:5]) or "none"
    un = ", ".join(f"{x['part']}(x={x['x']})" for x in m["unpaired_offcentre"][:6]) or "none"
    lines.append(f"Mirror pairs off by >0.03 stud or >5% shape: {so} | Unpaired off-centre parts: {un}")
    vv = "; ".join(
        f"{k} dE {v['mean_color_dE_vs_normal']}, transp {v['max_transparency']}, refl {v['max_reflectance']}"
        for k, v in m["variants"].items()
        if k != "normal"
    )
    lines.append(f"Variants vs normal (visible mean colour): {vv}; geometry identical: {m['variant_geometry_identical']}; head height share {m['head_height_share']}")
    lines.append("Most similar silhouettes (IoU phone/front/left/top): " + ", ".join(f"{b} {s:.2f}" for b, s in near[:4]))
    return lines


def wrap(draw, text, fnt, width):
    words = text.split(" ")
    out, cur = [], ""
    for w in words:
        t = (cur + " " + w).strip()
        if draw.textlength(t, font=fnt) > width and cur:
            out.append(cur)
            cur = w
        else:
            cur = t
    if cur:
        out.append(cur)
    return out


def sheet(m, rdir, lines, path, index):
    cell, gap, lab = 300, 10, 22
    cols = 5
    W = cols * cell + (cols + 1) * gap
    f_lab = font(FONT, 15)
    f_head = font(FONT_B, 24)
    f_sub = font(FONT, 16)
    f_mono = font(MONO, 14)
    probe = ImageDraw.Draw(Image.new("RGB", (10, 10)))
    text_lines = []
    for ln in lines:
        text_lines += wrap(probe, ln, f_mono, W - 2 * gap)
    pal_h = 34
    text_h = len(text_lines) * 18 + pal_h + 16
    head_h = 62
    H = head_h + 3 * (cell + lab + gap) + text_h + gap
    im = Image.new("RGB", (W, H), (246, 247, 249))
    dr = ImageDraw.Draw(im)
    dr.text((gap, 6), f"#{index:03d}  {m['id']}  -  {m['name']}", font=f_head, fill=(20, 22, 28))
    dr.text(
        (gap, 36),
        f"plan {m['plan']} | {m['rarity']} | biome {m['biome']} | feature: {m['feature']}",
        font=f_sub,
        fill=(70, 74, 84),
    )

    def put(img, col, row, label):
        x = gap + col * (cell + gap)
        y = head_h + row * (cell + lab + gap)
        im.paste(img, (x, y))
        dr.text((x + 4, y + cell + 2), label, font=f_lab, fill=(40, 44, 52))

    def load(name):
        return Image.open(os.path.join(rdir, name)).convert("RGB").resize((cell, cell), Image.LANCZOS)

    row1 = [
        ("front.png", "front (faces camera)"),
        ("back.png", "back"),
        ("left.png", "left side (pet's left)"),
        ("right.png", "right side (pet's right)"),
        ("top.png", "top (front points up)"),
    ]
    for c, (fn, lb) in enumerate(row1):
        put(load(fn), c, 0, lb)
    put(load("q34f.png"), 0, 1, "3/4 front = in-game card view")
    put(load("q34b.png"), 1, 1, "3/4 back")
    put(load("under.png"), 2, 1, "underside (front points up)")
    # phone distance: true 64 px + 3x nearest
    ph = Image.open(os.path.join(rdir, "phone64.png")).convert("RGB")
    tile = Image.new("RGB", (cell, cell), (246, 247, 249))
    tile.paste(ph.resize((192, 192), Image.NEAREST), (0, 0))
    tile.paste(ph, (204, 0))
    ImageDraw.Draw(tile).text((204, 70), "actual\nsize", font=f_lab, fill=(60, 60, 60))
    ids = decode_ids(os.path.join(rdir, "id", "phone64.png"))
    sil = Image.fromarray(np.where(ids[..., None] > 0, 20, 235).repeat(3, axis=2).astype(np.uint8))
    tile.paste(sil, (204, 120))
    ImageDraw.Draw(tile).text((204, 186), "silhouette", font=f_lab, fill=(60, 60, 60))
    tile.paste(sil.resize((96, 96), Image.NEAREST), (0, 200))
    put(tile, 3, 1, "phone distance 64 px (x3 / actual / silhouette)")
    put(load("q34f.png"), 0, 2, "variant: normal")
    put(load("var_frost.png"), 1, 2, "variant: frost")
    put(load("var_golden.png"), 2, 2, "variant: golden")
    put(load("var_crystal.png"), 3, 2, "variant: crystal (no sparkle offline)")
    # cell (4,1)+(4,2): metric summary block
    x = gap + 4 * (cell + gap)
    y = head_h + 1 * (cell + lab + gap)
    dr.rectangle([x, y, x + cell, y + 2 * cell + lab + gap], fill=(255, 255, 255), outline=(210, 214, 220))
    d = m["dims_studs"]
    eyes = m["eyes"]
    summary = [
        f"L {d['length_z']:.2f}  H {d['height_y']:.2f}  W {d['width_x']:.2f}",
        f"recipe scale {m['recipe_scale']}",
        f"parts {m['parts']} / 40",
        f"eyes {len(eyes)}"
        + (f", phone {min(e['phone_diam_px'] for e in eyes):.1f}-{max(e['phone_diam_px'] for e in eyes):.1f} px" if eyes else ""),
        f"eye contrast min {min((e['contrast_card'] or 0) for e in eyes):.1f}:1" if eyes else "eye contrast -",
        f"floating groups {len(m['floating'])}",
        f"pass-through {len(m['pass_through'])}",
        f"cyl ends open {len(m['cylinder_ends_exposed'])}",
        f"coincident surf {len(m['coincident_surfaces'])}",
        f"hidden parts {len(m['hidden_parts'])}",
        f"mirror offsets {len(m['symmetry_offsets'])}",
        f"plan range {'ok' if not m['plan_range_check'] else 'OUT'}",
    ]
    for i, s in enumerate(summary):
        dr.text((x + 10, y + 10 + i * 24), s, font=f_sub, fill=(30, 34, 40))
    # palette swatches + text
    ty = head_h + 3 * (cell + lab + gap) + 4
    sx = gap
    dr.text((sx, ty + 6), "visible palette:", font=f_lab, fill=(40, 44, 52))
    sx += 120
    for p in m["palette_visible"]:
        rgb = tuple(int(v) for v in hex_rgb(p["hex"]))
        dr.rectangle([sx, ty, sx + 26, ty + 26], fill=rgb, outline=(120, 120, 120))
        lbl = f"{p['hex']} {p['share'] * 100:.0f}%"
        dr.text((sx + 30, ty + 5), lbl, font=f_lab, fill=(40, 44, 52))
        sx += 36 + int(dr.textlength(lbl, font=f_lab)) + 14
    ty += pal_h + 6
    for ln in text_lines:
        dr.text((gap, ty), ln, font=f_mono, fill=(25, 28, 34))
        ty += 18
    im.save(path, optimize=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dump", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--spec", default="")
    ap.add_argument("--ids", default="")
    a = ap.parse_args()
    dump = json.load(open(a.dump, encoding="utf-8"))
    ranges = parse_ranges(a.spec)
    order = [e["id"] for e in dump["species"]]
    want = [x for x in a.ids.split(",") if x] or order
    entries = {e["id"]: e for e in dump["species"]}
    metrics = {sid: species_metrics(entries[sid], os.path.join(a.out, "renders", sid), ranges) for sid in want}
    sims = similarity(want, a.out)
    near = {sid: [] for sid in want}
    for (x, y), ious in sims.items():
        s = float(np.mean(ious))
        near[x].append((y, s, ious))
        near[y].append((x, s, ious))
    pairs = []
    for (x, y), ious in sims.items():
        dE = float(np.linalg.norm(to_lab(metrics[x]["mean_rgb"]) - to_lab(metrics[y]["mean_rgb"])))
        pairs.append(
            {
                "a": x,
                "b": y,
                "plans": [metrics[x]["plan"], metrics[y]["plan"]],
                "iou_phone_front_left_top": [round(v, 3) for v in ious],
                "iou_mean": round(float(np.mean(ious)), 3),
                "mean_colour_dE": round(dE, 1),
            }
        )
    pairs.sort(key=lambda p: -p["iou_mean"])
    os.makedirs(os.path.join(a.out, "sheets"), exist_ok=True)
    os.makedirs(os.path.join(a.out, "excerpts"), exist_ok=True)
    for sid in want:
        nn = sorted(near[sid], key=lambda t: -t[1])
        metrics[sid]["most_similar"] = [{"id": b, "iou_mean": round(s, 3)} for b, s, _ in nn[:5]]
        lines = excerpt(metrics[sid], [(b, s) for b, s, _ in nn])
        with open(os.path.join(a.out, "excerpts", sid + ".txt"), "w", encoding="utf-8") as f:
            f.write("\n".join(lines) + "\n")
        idx = order.index(sid) + 1
        sheet(metrics[sid], os.path.join(a.out, "renders", sid), lines, os.path.join(a.out, "sheets", f"{idx:03d}_{sid}.png"), idx)
    result = {
        "builder": dump.get("builder"),
        "species_count": len(want),
        "species": metrics,
        "similar_pairs_top": pairs[:200],
        "similar_pairs_same_plan_top": [p for p in pairs if p["plans"][0] == p["plans"][1]][:60],
    }
    mpath = os.path.join(a.out, "metrics.json")
    if a.ids and os.path.exists(mpath):
        old = json.load(open(mpath, encoding="utf-8"))
        old.setdefault("species", {}).update(metrics)
        result["species"] = old["species"]
        result["species_count"] = len(old["species"])
    with open(mpath, "w", encoding="utf-8") as f:
        json.dump(result, f, indent=1)
    print(f"compose: {len(want)} sheets, {len(pairs)} pairs -> {mpath}")


if __name__ == "__main__":
    main()
