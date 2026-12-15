"""Contact sheets of pet animation frames (anim_render.py output).

  python tools/pet-audit/anim_sheet.py --out OUTDIR --tags before[,after] [--ids a,b]
      [--states idle,walk,run,celebrate] [--views side,top,q34] [--cell 160] [--name sheet]

One sheet per species: a row per state and view, POSE_FRAMES columns across the cycle; with two tags
the blocks sit side by side (before | after). Titles carry the audit's defects for the species from
OUTDIR/audit-<tag>.json when it is there. Writes OUTDIR/sheets/<name>-<id>.png.
"""

import argparse
import json
import os

from PIL import Image, ImageDraw, ImageFont

ap = argparse.ArgumentParser()
ap.add_argument("--out", required=True)
ap.add_argument("--tags", default="now")
ap.add_argument("--ids", default="")
ap.add_argument("--states", default="idle,walk,run,celebrate")
ap.add_argument("--views", default="side,top,q34")
ap.add_argument("--cell", type=int, default=160)
ap.add_argument("--frames", type=int, default=5)
ap.add_argument("--name", default="sheet")
a = ap.parse_args()

tags = [t for t in a.tags.split(",") if t]
states = [s for s in a.states.split(",") if s]
views = [v for v in a.views.split(",") if v]
cell = a.cell
LABEL = 118
TITLE = 46
GAP = 14

try:
    font = ImageFont.truetype("arial.ttf", 13)
    big = ImageFont.truetype("arialbd.ttf", 16)
except OSError:
    font = big = ImageFont.load_default()


def audit_of(tag):
    p = os.path.join(a.out, f"audit-{tag}.json")
    if not os.path.exists(p):
        return {}
    with open(p, encoding="utf-8") as f:
        d = json.load(f)
    return {e["id"]: e for e in d["species"]}


audits = {t: audit_of(t) for t in tags}


def summary(entry):
    if not entry:
        return ""
    seen = {}
    for st, per in entry["states"].items():
        for fps, r in per.items():
            for d in r["defects"]:
                seen.setdefault(d["code"], set()).add(st)
    parts = [f"{c} ({len(s)})" for c, s in sorted(seen.items())]
    if entry.get("kinds"):
        parts.append(f"kinds {len(entry['kinds'])}")
    if entry.get("pairs"):
        parts.append(f"pairs {len(entry['pairs'])}")
    return ", ".join(parts) if parts else "clean"


ids = [x for x in a.ids.split(",") if x]
if not ids:
    ids = sorted(os.listdir(os.path.join(a.out, "frames", tags[0])))
os.makedirs(os.path.join(a.out, "sheets"), exist_ok=True)
block_w = a.frames * cell
W = LABEL + len(tags) * block_w + (len(tags) - 1) * GAP
rows = [(s, v) for s in states for v in views]
H = TITLE + 20 + len(rows) * cell
for sid in ids:
    sheet = Image.new("RGB", (W, H), (245, 246, 248))
    dr = ImageDraw.Draw(sheet)
    fam = ""
    for t in tags:
        e = audits[t].get(sid)
        if e:
            fam = e["family"]
    dr.text((8, 6), f"{sid}  ({fam})", fill=(20, 20, 30), font=big)
    for b, t in enumerate(tags):
        x0 = LABEL + b * (block_w + GAP)
        dr.text((x0 + 4, 28), f"{t}: {summary(audits[t].get(sid))}"[:90], fill=(60, 60, 80), font=font)
        for r, (st, v) in enumerate(rows):
            y = TITLE + 20 + r * cell
            if b == 0:
                dr.text((6, y + cell // 2 - 14), st, fill=(20, 20, 30), font=big)
                dr.text((6, y + cell // 2 + 6), v, fill=(90, 90, 100), font=font)
            for k in range(a.frames):
                p = os.path.join(a.out, "frames", t, sid, f"{st}_{k}_{v}.png")
                if os.path.exists(p):
                    im = Image.open(p).convert("RGB").resize((cell, cell), Image.LANCZOS)
                    sheet.paste(im, (x0 + k * cell, y))
                else:
                    dr.rectangle((x0 + k * cell, y, x0 + (k + 1) * cell - 1, y + cell - 1), outline=(200, 200, 200))
            dr.line((x0, y, x0 + block_w, y), fill=(225, 225, 230))
    out = os.path.join(a.out, "sheets", f"{a.name}-{sid}.png")
    sheet.save(out, optimize=True)
    print(f"[anim-sheet] {out}")
