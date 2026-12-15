"""Likeness review inputs: blind silhouette sheets, zone size lineups, a size CSV and the Codex brief.

  python likeness.py --dump dump.json --out OUTDIR [--seed 20261204] [--real real-sizes.json] [--biomes Biomes.luau]

Reads what render.py (renders/<id>/{left,front,q34f}.png) and likeness_render.py (renders/<id>/sil/,
lineup/raw/) wrote. Writes:
  blind/Lnnn.png                one sheet per species, opaque code only: side, front, 3/4 (colour) over
                                the same three as black silhouettes on white
  _coordinator/key.json         code -> species map (never hand it to the reviewer)
  _coordinator/batchN-names.md  intended species per code, handed over after the blind step (a)
  batches/batchN.md             30 blind codes per batch (balanced by zone), self-contained
  lineup/Zn_<zone>.png          every species of a zone at its in-game size, 1-stud grid, R15 player bar
  lineup/sizes.csv              world size in studs vs approximate real size, relative to the zone median
  CODEX-BRIEF.md                the procedure and rubric for the reviewer
Real sizes are approximate (real-sizes.json); everything else is measured from the game builder.
"""

import argparse
import csv
import json
import os
import random
import re
import statistics

from PIL import Image, ImageDraw, ImageFont

FONT = "C:/Windows/Fonts/segoeui.ttf"
FONT_B = "C:/Windows/Fonts/segoeuib.ttf"
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
VIEWS = [("left", "side"), ("front", "front"), ("q34f", "3/4")]
TILE = 512
BATCHES = 4
# R15 default body, feet to head top: FocusFrame BODY_LOW (3) + BODY_TOP (2.4)
PLAYER_H = 5.4
CLASS_TARGET = {"tiny": 1.6, "small": 2.4, "medium": 3.4, "large": 4.6, "huge": 6.0}


def font(path, size):
    return ImageFont.truetype(path, size)


def zone_names(path):
    txt = open(path, encoding="utf-8").read()
    out = {}
    for m in re.finditer(r'id = "(\w+)",\s*index = (\d+),\s*name = "([^"]+)"', txt):
        out[m.group(1)] = (int(m.group(2)), m.group(3))
    return out


def blind_sheet(out, sid, code):
    W = 16 * 2 + 3 * TILE + 2 * 10
    H = 16 + 44 + TILE + 10 + TILE + 16
    im = Image.new("RGB", (W, H), (255, 255, 255))
    dr = ImageDraw.Draw(im)
    dr.text((16, 10), code, fill=(20, 20, 20), font=font(FONT_B, 26))
    for i, (view, label) in enumerate(VIEWS):
        x = 16 + i * (TILE + 10)
        dr.text((x + TILE // 2, 34), label, fill=(70, 70, 70), font=font(FONT, 18), anchor="mm")
        beauty = Image.open(os.path.join(out, "renders", sid, view + ".png")).convert("RGB").resize((TILE, TILE))
        sil = Image.open(os.path.join(out, "renders", sid, "sil", view + ".png")).convert("RGB").resize((TILE, TILE))
        y0 = 16 + 44
        y1 = y0 + TILE + 10
        im.paste(beauty, (x, y0))
        im.paste(sil, (x, y1))
        dr.rectangle((x - 1, y1 - 1, x + TILE, y1 + TILE), outline=(150, 156, 163))
    path = os.path.join(out, "blind", code + ".png")
    im.save(path, optimize=True)
    return path


def assign(entries, seed):
    rng = random.Random(seed)
    ids = [e["id"] for e in entries]
    order = ids[:]
    rng.shuffle(order)
    codes = {sid: f"L{i:03d}" for i, sid in enumerate(order, start=1)}
    zones = []
    by_zone = {}
    for e in entries:
        z = e["variants"]["normal"]["biome"]
        if z not in by_zone:
            zones.append(z)
            by_zone[z] = []
        by_zone[z].append(e["id"])
    batches = [[] for _ in range(BATCHES)]
    for zi, z in enumerate(zones):
        pool = by_zone[z][:]
        rng.shuffle(pool)
        # 15 per zone over 4 batches: 4, 4, 4, 3 rotated so every batch ends with 30
        for b in range(BATCHES):
            n = 3 if (b - zi) % BATCHES == BATCHES - 1 else 4
            n = min(n, len(pool))
            batches[b].extend(pool[:n])
            pool = pool[n:]
        if pool:  # zones with more than 15 species: spread the rest
            for k, sid in enumerate(pool):
                batches[k % BATCHES].append(sid)
    for b in batches:
        b.sort(key=lambda sid: codes[sid])
    return codes, batches


def mid(r):
    return (float(r[0]) + float(r[1])) / 2 if r else None


def fmt_range(r):
    if not r:
        return ""
    a, b = r
    f = lambda v: f"{v:g}"  # noqa: E731
    return f"~{f(a)}-{f(b)}"


def lineup_image(out, biome, zone_index, zone_name, meta):
    ppx = meta["ppx"]
    raw = Image.open(os.path.join(out, "lineup", "raw", biome + ".png")).convert("RGBA")
    left = int(3.2 * ppx)
    right = int(0.6 * ppx)
    header = 64
    label_h = 92
    sky = max(raw.height - (raw.height - meta["groundY"]), (PLAYER_H + 0.6) * ppx)
    ground_y = header + int(sky)
    W = left + raw.width + right
    H = ground_y + label_h
    im = Image.new("RGBA", (W, H), (250, 251, 252, 255))
    dr = ImageDraw.Draw(im)
    # 1-stud grid (darker every 5 studs) from the ground up and over the full width
    n_up = int(sky // ppx) + 1
    for k in range(n_up + 1):
        y = ground_y - k * ppx
        if y < header:
            break
        dr.line((0, y, W, y), fill=(196, 202, 210) if k % 5 == 0 else (226, 230, 235), width=1)
    x0 = left
    k = 0
    while x0 + k * ppx <= W:
        x = x0 + k * ppx
        dr.line((x, header, x, ground_y), fill=(196, 202, 210) if k % 5 == 0 else (226, 230, 235), width=1)
        k += 1
    k = 1
    while x0 - k * ppx >= 0:
        x = x0 - k * ppx
        dr.line((x, header, x, ground_y), fill=(226, 230, 235), width=1)
        k += 1
    # stud scale on the left edge
    small = font(FONT, 12)
    for k in range(0, n_up + 1):
        y = ground_y - k * ppx
        if y < header + 6:
            break
        dr.text((4, y), str(k), fill=(110, 116, 124), font=small, anchor="lm")
    # R15 player height bar
    bx0 = int(1.2 * ppx)
    bx1 = int(2.2 * ppx)
    top = ground_y - PLAYER_H * ppx
    dr.rectangle((bx0, top, bx1, ground_y), fill=(91, 141, 239, 255))
    dr.text(((bx0 + bx1) / 2, top - 4), f"R15 player\n{PLAYER_H:g} studs", fill=(40, 70, 160), font=font(FONT_B, 12), anchor="md", align="center")
    # pets: the render's ground row sits on the ground line
    im.alpha_composite(raw, (left, int(ground_y - meta["groundY"])))
    dr = ImageDraw.Draw(im)
    dr.line((0, ground_y, W, ground_y), fill=(60, 60, 60), width=3)
    name_f = font(FONT_B, 13)
    info_f = font(FONT, 12)
    for s in meta["slots"]:
        a, b = s["slot"]
        cx = left + (a + b) / 2 * ppx
        maxw = (b - a) * ppx + 0.5 * ppx
        words = s["name"].split()
        lines = []
        cur = ""
        for w in words:
            t = (cur + " " + w).strip()
            if dr.textlength(t, font=name_f) <= maxw or not cur:
                cur = t
            else:
                lines.append(cur)
                cur = w
        lines.append(cur)
        y = ground_y + 8
        for ln in lines[:3]:
            dr.text((cx, y), ln, fill=(20, 20, 20), font=name_f, anchor="ma")
            y += 16
        at = s["attr"]
        dr.text((cx, y + 2), s["sizeClass"], fill=(90, 96, 104), font=info_f, anchor="ma")
        dr.text((cx, y + 17), f"H {at['Height']:.1f}  L {at['Length']:.1f}", fill=(90, 96, 104), font=info_f, anchor="ma")
        # tick at the pet's top
        ty = ground_y - s["height"] * ppx
        x1, x2 = left + s["x"][0] * ppx, left + s["x"][1] * ppx
        dr.line((x1, ty, x2, ty), fill=(214, 96, 77), width=1)
    title = f"Zone {zone_index}: {zone_name}. {len(meta['slots'])} species at in-game world size (rolled size 1.0), side view, head to the left, ordered by size class."
    dr.text((left, 10), title, fill=(20, 20, 20), font=font(FONT_B, 18))
    dr.text((left, 36), "Grid: 1 stud (bold every 5). Black line: ground (feet). Red tick: top of each pet. Blue bar: default R15 player, feet to head top. Labels: H = height, L = length (studs).", fill=(70, 70, 70), font=font(FONT, 13))
    path = os.path.join(out, "lineup", f"Z{zone_index}_{biome}.png")
    im.convert("RGB").save(path, optimize=True)
    return path


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dump", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--seed", type=int, default=20261204)
    ap.add_argument("--real", default=os.path.join(HERE, "real-sizes.json"))
    ap.add_argument("--biomes", default=os.path.join(ROOT, "src", "shared", "Config", "Biomes.luau"))
    args = ap.parse_args()
    out = os.path.abspath(args.out).replace("\\", "/")
    dump = json.load(open(args.dump, encoding="utf-8"))
    entries = dump["species"]
    real = json.load(open(args.real, encoding="utf-8"))["species"]
    zones = zone_names(args.biomes)
    missing = [e["id"] for e in entries if e["id"] not in real]
    if missing:
        raise SystemExit(f"real-sizes.json lacks {missing}")
    for d in ("blind", "_coordinator", "batches", "lineup"):
        os.makedirs(os.path.join(out, d), exist_ok=True)

    codes, batches = assign(entries, args.seed)
    by_id = {e["id"]: e["variants"]["normal"] for e in entries}
    batch_of = {sid: b + 1 for b, ids in enumerate(batches) for sid in ids}

    # 1. blind sheets + key
    sheet = {}
    for e in entries:
        sheet[e["id"]] = blind_sheet(out, e["id"], codes[e["id"]]).replace("\\", "/")
    key = {
        "seed": args.seed,
        "codes": {
            codes[sid]: {"species": sid, "name": by_id[sid]["name"], "zone": by_id[sid]["biome"], "batch": batch_of[sid]}
            for sid in sorted(codes, key=lambda s: codes[s])
        },
    }
    json.dump(key, open(os.path.join(out, "_coordinator", "key.json"), "w", encoding="utf-8"), indent=1)
    print(f"likeness: {len(sheet)} blind sheets -> {out}/blind")

    # 2. lineups
    lineup_paths = []
    metas = {}
    for biome in sorted({n["biome"] for n in by_id.values()}, key=lambda z: zones.get(z, (99, z))[0]):
        meta = json.load(open(os.path.join(out, "lineup", "raw", biome + ".json"), encoding="utf-8"))
        metas[biome] = meta
        zi, zn = zones.get(biome, (0, biome))
        lineup_paths.append(lineup_image(out, biome, zi, zn, meta).replace("\\", "/"))
    print(f"likeness: {len(lineup_paths)} lineups -> {out}/lineup")

    # 3. size CSV
    rows = []
    for biome, meta in metas.items():
        zi, zn = zones.get(biome, (0, biome))
        for s in meta["slots"]:
            r = real[s["species"]]
            at = s["attr"]
            fantasy = bool(r.get("fantasy"))
            lm, hm = mid(r.get("len")), mid(r.get("h"))
            upright = str(r.get("hBasis", "")).startswith(("sitting", "standing"))
            row = {
                "zone_index": zi,
                "zone": biome,
                "species_id": s["species"],
                "name": s["name"],
                "size_class": s["sizeClass"],
                "class_target_studs": CLASS_TARGET[s["sizeClass"]],
                "world_height_studs": round(at["Height"], 2),
                "world_length_studs": round(at["Length"], 2),
                "world_width_studs": round(at["Width"], 2),
                "real_animal": r["animal"] if not fantasy else f"{r['animal']} (ref: {r.get('ref', '')})",
                "real_body_length_cm_approx": fmt_range(r.get("len")),
                "length_basis": r.get("lenBasis", "head-body") if not fantasy else "",
                "real_height_cm_approx": fmt_range(r.get("h")),
                "height_basis": r.get("hBasis", ""),
                "fantasy": "yes" if fantasy else "",
                "game_len_studs_per_real_m": round(at["Length"] / (lm / 100), 2) if lm and not upright else "",
                "game_h_studs_per_real_m": round(at["Height"] / (hm / 100), 2) if hm else "",
            }
            rows.append(row)
    for biome in metas:
        zr = [r for r in rows if r["zone"] == biome]
        for col, rel in (("game_len_studs_per_real_m", "rel_len_vs_zone_median"), ("game_h_studs_per_real_m", "rel_h_vs_zone_median")):
            vals = [r[col] for r in zr if r[col] != ""]
            med = statistics.median(vals) if vals else None
            for r in zr:
                r[rel] = round(r[col] / med, 2) if med and r[col] != "" else ""
    rows.sort(key=lambda r: (r["zone_index"], list(CLASS_TARGET).index(r["size_class"]), r["name"]))
    csv_path = os.path.join(out, "lineup", "sizes.csv")
    cols = list(rows[0].keys())
    with open(csv_path, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=cols)
        w.writeheader()
        w.writerows(rows)
    print(f"likeness: {len(rows)} rows -> {csv_path}")

    # 4. batch files, names files and the brief
    write_docs(out, codes, batches, by_id, real, sheet, lineup_paths, csv_path.replace("\\", "/"))


HOW = """- Every image shows one pet species of the Roblox game "Thaw a Pet!" (a cute, blocky, low-detail pet game for children; models are made only of Roblox primitives: ellipsoids, cylinders, wedges and blocks). It is the real game builder output, rendered offline in Blender with the exact part sizes, positions and colours. It is not an engine screenshot.
- Each blind sheet `Lnnn.png` (1588 x 1110 px) has two rows of three views. Top row, in colour: side (orthographic, the pet's left side, head to the left), front (orthographic, the pet faces the camera), 3/4 (perspective, the in-game card camera). Bottom row: the same three views as pure black silhouettes on white. The code `Lnnn` is random and says nothing about the species, zone or rarity.
- Some species are fantasy creatures from myth and games; most are real animals, often drawn as babies with big heads. The style is stylised and chunky on purpose: judge whether the animal reads, not whether it is realistic."""


def write_docs(out, codes, batches, by_id, real, sheet, lineup_paths, csv_path):
    brief_path = f"{out}/CODEX-BRIEF.md"
    for b, ids in enumerate(batches, start=1):
        lines = [
            f"# Likeness review, batch {b} of {len(batches)}: blind step (a)",
            "",
            f"Procedure and rubric: `{brief_path}` (read it first). This file is self-contained for step (a).",
            "",
            "## How the images are made",
            "",
            HOW,
            "",
            "## Step (a), blind",
            "",
            "Open each sheet below and look only at its six images. Do not open any other file under the audit folder (`_coordinator/`, `lineup/`, `renders/`, `sheets/`, `dump.json`, `metrics.json` and the rest name the species); the lineups and the CSV come only in step (c), after all four batches.",
            "For each code give your top 3 guesses of the animal (or fantasy creature) with a confidence for the first guess (high / medium / low), and one line on what in the silhouette drove the guess.",
            "",
            "Answer format, one block per code:",
            "",
            "```",
            "Lnnn",
            "a) 1. <animal> (high|medium|low)  2. <animal>  3. <animal>",
            "   cue: <what in the silhouette made you say so>",
            "```",
            "",
            f"## Sheets ({len(ids)})",
            "",
            "| Code | Sheet |",
            "|---|---|",
        ]
        for sid in ids:
            lines.append(f"| {codes[sid]} | `{sheet[sid]}` |")
        lines += ["", "When step (a) is done for every code, stop and return the answers. The coordinator then hands over `batch{b}-names.md` for step (b).", ""]
        open(os.path.join(out, "batches", f"batch{b}.md"), "w", encoding="utf-8").write("\n".join(lines))

        names = [
            f"# Likeness review, batch {b}: intended species for step (b)",
            "",
            f"Hand this over only after the reviewer returned step (a) for batch {b}. Rubric: `{brief_path}`, step (b).",
            "",
            "Intended = the real animal the model is meant to be (for fantasy species: the creature and the real animal its silhouette borrows from). Feature = the one trait the game's album names for it.",
            "",
            "The owner's own examples (two data points across the whole review; give your own reading, not a confirmation): the Rollshell Armadillo does not read as an armadillo; the Dambuilder Beaver looks too big.",
            "",
            "| Code | Sheet | Game name | Intended animal | Feature |",
            "|---|---|---|---|---|",
        ]
        for sid in ids:
            n = by_id[sid]
            r = real[sid]
            intended = r["animal"] + (f"; silhouette ref: {r['ref']}" if r.get("fantasy") else "")
            names.append(f"| {codes[sid]} | `{sheet[sid]}` | {n['name']} | {intended} | {n['feature']} |")
        names += [
            "",
            "Answer format, one block per code:",
            "",
            "```",
            "Lnnn  <game name>",
            "b) likeness: <1-5>",
            "   key features of the real animal: <2-4 items>",
            "   missing or wrong on the model: <items, or none>",
            "   change: <concrete proportions or parts to add, remove, resize or move>",
            "```",
            "",
        ]
        open(os.path.join(out, "_coordinator", f"batch{b}-names.md"), "w", encoding="utf-8").write("\n".join(names))

    lineup_list = "\n".join(f"- `{p}`" for p in lineup_paths)
    batch_list = "\n".join(f"- Batch {b}: `{out}/batches/batch{b}.md` (names after step a: `{out}/_coordinator/batch{b}-names.md`)" for b in range(1, len(batches) + 1))
    brief = f"""# Codex brief: pet likeness and size review, "Thaw a Pet!"

The owner asked whether the pet models really resemble the real animals, at least by silhouette, and whether their sizes look right. This review answers that for every species. The owner's own examples are in the names files (step b), so that step (a) stays blind.

## How the images are made

{HOW}
- Lineups (step c) show every species of one zone at its true in-game world size at rolled size 1.0: each species belongs to a size class (tiny 1.6, small 2.4, medium 3.4, large 4.6, huge 6.0 studs) and the game scales the model so that the larger of its longest horizontal side and its height equals that target. Side view, head to the left, feet on one ground line, a 1-stud grid and a default R15 player (5.4 studs, feet to head top) for scale. In play a pet's rolled size goes from 0.8 to 2.6 times this.
- The class compression is intentional (a mouse and a whale differ by under 4x, not 1000x). Judge size within that design: is a species in the right class for the animal, and does its height-to-length (stance, posture) look right next to its neighbours and the player?

## Procedure

Work batch by batch. Four batches of 30 codes, each balanced across the eight zones:

{batch_list}

For each batch:

1. **(a) Blind.** Read `batches/batchN.md`. From the six images of each sheet only, name the animal: top 3 guesses, confidence of the first, the cue. Open nothing else under the audit folder (`_coordinator/`, `lineup/`, `renders/`, `sheets/`, `dump.json`, `metrics.json` and the rest name the species) except the names file the coordinator hands you after a batch's step (a). Open the lineups and the CSV only in step (c), after all four batches.
2. **(b) Likeness.** The coordinator then gives you `_coordinator/batchN-names.md` (intended species, game name, album feature per code). For each code:
   - likeness score by silhouette, 1-5: 5 = unmistakably that animal from the silhouette alone; 4 = clearly it once named, one weak cue; 3 = plausible but could be several animals; 2 = reads as a different animal or a generic creature; 1 = unrecognisable or reads as the wrong kind of thing (an object, a bird for a mammal);
   - the 2-4 key identifying features of the real animal (for fantasy: of the creature as commonly drawn);
   - which of them are missing or wrong on the model;
   - concretely what to change: proportions (e.g. "body 30 % longer and lower, legs half as long") and parts (add, remove, resize, move). Stay inside the style: chunky primitives, cute baby proportions, big eyes; never suggest realism for its own sake.
   - If your blind top-3 missed the intended animal, say what made it read as your guess.
3. **(c) Size.** After all four batches: look at the eight lineups and the CSV.

{lineup_list}
- CSV: `{csv_path}`. Columns: world height, length and width in studs; the real animal's typical body length and height (APPROXIMATE, from general knowledge, with what each measures in `length_basis` / `height_basis`; blank for fantasy); studs per real metre and that ratio relative to the zone median (1.0 = scaled like the zone's typical species; length ratio blank for upright poses where the model's length is not comparable). Ratios far from 1 are expected at the extremes because of the class compression; look for species out of line with animals of similar real size.

   Flag every species whose size or stance looks wrong relative to the real animal and to its neighbours in the lineup (or a species of similar real size in another zone, via the CSV): too big, too small, too tall for its length, too low, wrong posture (e.g. sitting upright where the animal walks on four legs). For each flag: species, what is wrong, the class or proportion you propose.

## Output

One Markdown report per batch (steps a and b, in the formats given in the batch and names files), then one report for step (c). Put the per-batch summary at the top: codes with likeness 1-2, codes whose blind guess missed the intended animal. Do not edit any file.
"""
    open(brief_path, "w", encoding="utf-8").write(brief)
    print(f"likeness: brief + {len(batches)} batches -> {brief_path}")


if __name__ == "__main__":
    main()
