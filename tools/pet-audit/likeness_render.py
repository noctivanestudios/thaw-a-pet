"""Likeness renders for the blind silhouette test and the size lineup (Blender 5.x, headless).

  blender -b -t 4 -P tools/pet-audit/likeness_render.py -- --dump dump.json --out OUTDIR [--ids a,b] [--mode all|sil|lineup]

Reuses render.py (scene, materials, cameras); run render.py first, likeness.py composes afterwards.
  sil:    OUTDIR/renders/<id>/sil/{left,front,q34f}.png  pure black silhouette on white, same cameras
          as the beauty renders (Workbench, flat, anti-aliased)
  lineup: OUTDIR/lineup/raw/<biome>.png + <biome>.json  every species of a zone at its in-game world
          size at size 1 (PetLogic.worldScale: class target / max(Width, Length, Height)), side view
          (the beauty `left` camera: head to the left), feet on one ground line, transparent film
Sizes come from the dump (model attributes Width/Length/Height and sizeClass; export.luau).
"""

import json
import math
import os
import sys
import time

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import render as R  # noqa: E402  (guarded main; module-level option parsing only)

argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
opt = {"--mode": "all", "--res": "512", "--ids": "", "--ppx": "40", "--gap": "0.7", "--slot": "2.6"}
for k, v in zip(argv[::2], argv[1::2]):
    opt[k] = v
DUMP = opt["--dump"]
OUT = opt["--out"]
MODE = opt["--mode"]
RES = int(opt["--res"])
IDS = [x for x in opt["--ids"].split(",") if x]
PPX = float(opt["--ppx"])  # lineup pixels per stud
GAP = float(opt["--gap"])  # studs between lineup slots
SLOT = float(opt["--slot"])  # narrowest lineup slot in studs (room for the label)

# Spec rev 38 (GAME_SPEC §3 Size classes; Config/Pets SIZE_CLASSES)
CLASS_TARGET = {"tiny": 1.6, "small": 2.4, "medium": 3.4, "large": 4.6, "huge": 6.0}
SIL_VIEWS = ("left", "front", "q34f")
TOP_PAD = 0.5  # studs of sky above the tallest pet
LOW_PAD = 0.1  # studs below the ground line


def world_scale(normal):
    a = normal["attributes"]
    big = max(float(a["Width"]), float(a["Length"]), float(a["Height"]))
    return CLASS_TARGET[normal["sizeClass"]] / big


def silhouettes(sc, cam, ground, entries):
    sh = sc.display.shading
    world_col = tuple(sc.world.color)
    for n, e in enumerate(entries, start=1):
        sid = e["id"]
        parts = e["variants"]["normal"]["parts"]
        d = os.path.join(OUT, "renders", sid, "sil")
        os.makedirs(d, exist_ok=True)
        lo, hi, blo, bhi = R.bounds(parts)
        views = R.views_for(lo, hi, blo, bhi)
        objs = R.build(sc, parts)
        R.set_engine(sc, True)
        sh.color_type = "SINGLE"
        sh.single_color = (0, 0, 0)
        sc.display.render_aa = "8"
        sc.world.color = (1, 1, 1)
        ground.hide_render = True
        for name in SIL_VIEWS:
            R.place_camera(cam, views[name])
            R.render_to(sc, os.path.join(d, name + ".png"), RES)
        R.clear(objs)
        print(f"[pet-audit] sil {n}/{len(entries)} {sid}", flush=True)
    sc.world.color = world_col
    sh.color_type = "OBJECT"
    sc.display.render_aa = "OFF"
    ground.hide_render = False
    R.set_engine(sc, False)


def lineups(sc, cam, lights, ground, entries):
    by_biome = {}
    for e in entries:
        by_biome.setdefault(e["variants"]["normal"]["biome"], []).append(e)
    order = {"tiny": 0, "small": 1, "medium": 2, "large": 3, "huge": 4}
    raw = os.path.join(OUT, "lineup", "raw")
    os.makedirs(raw, exist_ok=True)
    R.set_engine(sc, False)
    sc.render.film_transparent = True
    sc.render.image_settings.color_mode = "RGBA"
    ground.hide_render = True
    for biome, group in by_biome.items():
        group.sort(key=lambda e: (order[e["variants"]["normal"]["sizeClass"]], e["variants"]["normal"]["number"]))
        x = GAP
        slots = []
        objs = []
        top = 0.0
        for e in group:
            normal = e["variants"]["normal"]
            parts = normal["parts"]
            s = world_scale(normal)
            lo, hi, _, _ = R.bounds(parts)
            length = float(hi[2] - lo[2]) * s
            height = float(hi[1] - lo[1]) * s
            width = float(hi[0] - lo[0]) * s
            slot = max(length, SLOT)
            # Roblox z maps to image x (the `left` camera: head toward -z on the left)
            z0 = x + (slot - length) / 2
            d_r = (-s * (lo[0] + hi[0]) / 2, -s * lo[1], z0 - s * lo[2])
            m = Matrix.Translation(Vector([float(v) for v in R.r2b(d_r)])) @ Matrix.Scale(s, 4)
            for ob in R.build(sc, parts):
                ob.matrix_world = m
                objs.append(ob)
            a = normal["attributes"]
            slots.append(
                {
                    "species": e["id"],
                    "name": normal["name"],
                    "sizeClass": normal["sizeClass"],
                    "number": normal["number"],
                    "scale": s,
                    "slot": [x, x + slot],
                    "x": [z0, z0 + length],
                    "height": height,
                    "length": length,
                    "width": width,
                    # model attributes at world size (PetBuilder's own box, same measure the game uses)
                    "attr": {k: float(a[k]) * s for k in ("Width", "Length", "Height")},
                }
            )
            top = max(top, height)
            x += slot + GAP
        total_w = x
        total_h = top + TOP_PAD + LOW_PAD
        res_x = int(math.ceil(total_w * PPX))
        res_y = int(math.ceil(total_h * PPX))
        cam.data.type = "ORTHO"
        cam.data.sensor_fit = "HORIZONTAL"
        cam.data.ortho_scale = res_x / PPX
        cam.data.shift_x = 0
        cam.data.shift_y = 0
        rot = R.look_rot(Vector((1, 0, 0)), (0, 0, 1))
        centre_img_x = res_x / PPX / 2
        centre_img_y = res_y / PPX / 2 - LOW_PAD
        cam.location = Vector([float(v) for v in R.r2b((-200.0, centre_img_y, centre_img_x))])
        cam.rotation_euler = rot.to_euler()
        cam.data.clip_start = 0.05
        cam.data.clip_end = 1000
        R.aim_lights(lights, rot)
        sc.render.resolution_x = res_x
        sc.render.resolution_y = res_y
        sc.render.resolution_percentage = 100
        sc.render.filepath = os.path.join(raw, biome + ".png")
        bpy.ops.render.render(write_still=True)
        R.clear(objs)
        meta = {"biome": biome, "ppx": PPX, "width": res_x, "height": res_y, "groundY": res_y - LOW_PAD * PPX, "slots": slots}
        with open(os.path.join(raw, biome + ".json"), "w", encoding="utf-8") as f:
            json.dump(meta, f, indent=1)
        print(f"[pet-audit] lineup {biome}: {len(group)} species, {res_x}x{res_y}", flush=True)
    sc.render.film_transparent = False
    sc.render.image_settings.color_mode = "RGB"
    ground.hide_render = False


def main():
    t0 = time.time()
    with open(DUMP, encoding="utf-8") as f:
        dump = json.load(f)
    entries = [e for e in dump["species"] if not IDS or e["id"] in IDS]
    sc, cam, lights, ground = R.setup_scene()
    if MODE in ("all", "sil"):
        silhouettes(sc, cam, ground, entries)
    if MODE in ("all", "lineup"):
        lineups(sc, cam, lights, ground, entries)
    print(f"[pet-audit] likeness renders done in {time.time() - t0:.1f}s", flush=True)


main()
