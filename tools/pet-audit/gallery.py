"""Pet gallery: one labelled render per species, sorted by rarity, numbered as in the Bestiary.

  python tools/pet-audit/gallery.py --dump DIR/dump.json --renders DIR/renders --out GALLERY [--view q34f]

Input: export.luau's dump.json (its `catalog` has the Bestiary number = index in Pets.NUMBERED, display
name, rarity and zone) and the render step's OUTDIR/renders/<id>/<view>.png (default view q34f, the in-game
card view: 3/4 front, one framing rule for every pet). Output (images stay outside git):

  GALLERY/<tier> <Rarity>/<NNN> <Display Name>.png   label strip: #NNN, name, rarity (rarity colour), zone
  GALLERY/_sheets/<tier> <Rarity>.png                contact sheet per rarity, Bestiary order
  GALLERY/index.html, GALLERY/index.md               every entry in Bestiary order with links

Rarity folders are numbered by tier (1 Common ... 9 Divine) so they sort correctly; the files in a folder
sort by Bestiary number. Pillow only. Normally run through `run.mjs --steps export,gallery`.
"""

import argparse
import html
import json
import os
import re
import shutil
import sys

from PIL import Image, ImageDraw, ImageFont

FONT = "C:/Windows/Fonts/segoeui.ttf"
FONT_B = "C:/Windows/Fonts/segoeuib.ttf"
STRIP_BG = (24, 27, 34)
TEXT = (240, 243, 247)
MUTED = (160, 168, 180)
SHEET_BG = (16, 18, 23)
SHEET_COLS = 6
THUMB_W = 320


def font(path, size):
    try:
        return ImageFont.truetype(path, size)
    except OSError:
        return ImageFont.load_default()


def hex_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i : i + 2], 16) for i in (0, 2, 4))


def safe(name):
    return re.sub(r'[<>:"/\\|?*]', "", name).strip()


def fit(draw, text, path, size, max_w):
    """largest font <= size whose text fits max_w"""
    while size > 10:
        f = font(path, size)
        if draw.textlength(text, font=f) <= max_w:
            return f
        size -= 2
    return font(path, size)


def label_image(img, e):
    w, h = img.size
    s = w / 768.0
    strip_h = round(132 * s)
    out = Image.new("RGB", (w, h + strip_h), STRIP_BG)
    out.paste(img.convert("RGB"), (0, 0))
    d = ImageDraw.Draw(out)
    rc = hex_rgb(e["rarityColor"])
    d.rectangle([0, h, w, h + round(6 * s)], fill=rc)
    pad = round(28 * s)
    num = "#%03d" % e["number"]
    f_num = font(FONT_B, round(64 * s))
    d.text((pad, h + round(20 * s)), num, font=f_num, fill=rc)
    nw = d.textlength(num, font=f_num)
    name_x = pad + nw + round(22 * s)
    f_name = fit(d, e["name"], FONT_B, round(50 * s), w - name_x - pad)
    d.text((name_x, h + round(24 * s)), e["name"], font=f_name, fill=TEXT)
    f_sub = font(FONT_B, round(30 * s))
    rar = e["rarityName"].upper()
    rw = d.textlength(rar, font=f_sub)
    zone_x = pad + rw + round(16 * s)
    f_zone = fit(d, "|  " + e["zone"], FONT, round(30 * s), w - zone_x - pad)
    y = h + round(92 * s)
    d.text((pad, y), rar, font=f_sub, fill=rc)
    d.text((zone_x, y), "|  " + e["zone"], font=f_zone, fill=MUTED)
    return out


def contact_sheet(items, title, color):
    thumbs = []
    for img in items:
        r = THUMB_W / img.width
        thumbs.append(img.resize((THUMB_W, round(img.height * r)), Image.LANCZOS))
    cell_h = max(t.height for t in thumbs)
    gap = 14
    cols = min(SHEET_COLS, len(thumbs))
    rows = (len(thumbs) + cols - 1) // cols
    head = 64
    W = gap + cols * (THUMB_W + gap)
    H = head + gap + rows * (cell_h + gap)
    sheet = Image.new("RGB", (W, H), SHEET_BG)
    d = ImageDraw.Draw(sheet)
    d.text((gap, 10), f"{title}  ({len(thumbs)})", font=font(FONT_B, 40), fill=color)
    for i, t in enumerate(thumbs):
        x = gap + (i % cols) * (THUMB_W + gap)
        y = head + gap + (i // cols) * (cell_h + gap)
        sheet.paste(t, (x, y))
    return sheet


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dump", required=True)
    ap.add_argument("--renders", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--view", default="q34f")
    a = ap.parse_args()

    with open(a.dump, encoding="utf-8") as f:
        catalog = json.load(f)["catalog"]
    catalog.sort(key=lambda e: e["number"])

    # clear only what this script writes (numbered rarity folders, _sheets, index files)
    os.makedirs(a.out, exist_ok=True)
    for entry in os.listdir(a.out):
        p = os.path.join(a.out, entry)
        if os.path.isdir(p) and (re.match(r"^\d+ ", entry) or entry == "_sheets"):
            shutil.rmtree(p)
        elif entry in ("index.html", "index.md"):
            os.remove(p)
    os.makedirs(os.path.join(a.out, "_sheets"))

    missing = []
    labelled = {}  # number -> (path relative to out, image)
    for e in catalog:
        src = os.path.join(a.renders, e["id"], a.view + ".png")
        if not os.path.isfile(src):
            missing.append(e["id"])
            continue
        folder = f"{e['rarityTier']} {e['rarityName']}"
        os.makedirs(os.path.join(a.out, folder), exist_ok=True)
        rel = f"{folder}/{'%03d' % e['number']} {safe(e['name'])}.png"
        img = label_image(Image.open(src), e)
        img.save(os.path.join(a.out, rel), optimize=True)
        labelled[e["number"]] = (rel, img)

    tiers = {}
    for e in catalog:
        tiers.setdefault((e["rarityTier"], e["rarityName"], e["rarityColor"]), []).append(e)
    counts = {}
    for (tier, rname, rcolor), es in sorted(tiers.items()):
        es = [e for e in es if e["number"] in labelled]
        counts[f"{tier} {rname}"] = len(es)
        if es:
            sheet = contact_sheet([labelled[e["number"]][1] for e in es], f"{tier} {rname}", hex_rgb(rcolor))
            sheet.save(os.path.join(a.out, "_sheets", f"{tier} {rname}.png"), optimize=True)

    rows_md = ["# Thaw a Pet! pet gallery (Bestiary order)", "", "| # | Pet | Rarity | Zone |", "|---|---|---|---|"]
    rows_html = []
    for e in catalog:
        if e["number"] not in labelled:
            continue
        rel = labelled[e["number"]][0]
        url = rel.replace(" ", "%20")
        rows_md.append(f"| {'%03d' % e['number']} | [{e['name']}](<{rel}>) | {e['rarityName']} | {e['zone']} |")
        rows_html.append(
            f"<tr><td>#{e['number']:03d}</td><td><a href=\"{url}\">{html.escape(e['name'])}</a></td>"
            f"<td style=\"color:{e['rarityColor']}\">{e['rarityName']}</td><td>{html.escape(e['zone'])}</td></tr>"
        )
    sheets = "".join(
        f"<li><a href=\"_sheets/{k.replace(' ', '%20')}.png\">{k}</a> ({n})</li>" for k, n in counts.items()
    )
    page = (
        "<!doctype html><meta charset=utf-8><title>Thaw a Pet! pet gallery</title>"
        "<style>body{background:#101217;color:#f0f3f7;font:15px Segoe UI,sans-serif;margin:24px}"
        "a{color:#8cc8ff}td,th{padding:4px 14px;text-align:left}</style>"
        "<h1>Thaw a Pet! pet gallery</h1><p>Contact sheets per rarity:</p><ul>" + sheets + "</ul>"
        "<p>All pets in Bestiary order:</p><table><tr><th>#<th>Pet<th>Rarity<th>Zone</tr>" + "".join(rows_html) + "</table>"
    )
    with open(os.path.join(a.out, "index.html"), "w", encoding="utf-8") as f:
        f.write(page)
    rows_md += ["", "Contact sheets: " + ", ".join(f"[{k}](<_sheets/{k}.png>)" for k in counts)]
    with open(os.path.join(a.out, "index.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(rows_md) + "\n")

    print(f"gallery: {len(labelled)}/{len(catalog)} images -> {a.out}")
    for k, n in counts.items():
        print(f"gallery: {k}: {n}")
    if missing:
        print("gallery: FAIL missing renders: " + ", ".join(missing))
        sys.exit(1)


if __name__ == "__main__":
    main()
