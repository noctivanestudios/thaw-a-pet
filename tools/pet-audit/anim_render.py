"""Pet animation frames for the contact sheets (Blender 5.x, headless).

  blender -b -t 4 -P tools/pet-audit/anim_render.py -- --dump dump.json --poses poses-<tag>.json \
      --out OUTDIR --tag <tag> [--ids a,b] [--states idle,walk,run,celebrate] [--res 220]

Reads the export dump (export.luau: every part's look) and the pose dump (anim_audit.luau: each part's
CFrame in the pet's pivot space for POSE_FRAMES frames across the cycle of the main states) and writes
OUTDIR/frames/<tag>/<id>/<state>_<frame>_<view>.png for the views side (the pet's left, head to the
left), front, top and q34 (the in-game card's three-quarter view). One fixed camera per species and view over
every state and frame, so motion between frames is real motion. Workbench (studio light, a ground
shadow and outlines): fast enough for every species, exact geometry from geom.py.
"""

import json
import math
import os
import sys
import time

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import geom  # noqa: E402
import render as R  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
opt = {"--ids": "", "--states": "idle,walk,run,celebrate", "--res": "220", "--tag": "now"}
for k, v in zip(argv[::2], argv[1::2]):
    opt[k] = v
DUMP = opt["--dump"]
POSES = opt["--poses"]
OUT = opt["--out"]
TAG = opt["--tag"]
RES = int(opt["--res"])
IDS = [x for x in opt["--ids"].split(",") if x]
STATES = [x for x in opt["--states"].split(",") if x]

C4 = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def setup_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "MATERIAL"
    sh.show_shadows = True
    sh.shadow_intensity = 0.45
    sh.show_cavity = False
    sh.show_object_outline = True
    sh.object_outline_color = (0.12, 0.12, 0.16)
    sh.show_specular_highlight = False
    sc.display.light_direction = (0.35, -0.45, 0.82)
    sc.display.render_aa = "8"
    sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGB"
    world = bpy.data.worlds.new("W")
    sc.world = world
    world.color = tuple(R.hex_lin(R.BG))
    cam_data = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam
    gm = bpy.data.meshes.new("Ground")
    gm.from_pydata([(-200, -200, 0), (200, -200, 0), (200, 200, 0), (-200, 200, 0)], [], [(0, 1, 2, 3)])
    ground = bpy.data.objects.new("Ground", gm)
    mat = bpy.data.materials.new("GroundMat")
    mat.diffuse_color = (*R.hex_lin(R.GROUND), 1)
    gm.materials.append(mat)
    sc.collection.objects.link(ground)
    return sc, cam, ground


def build(sc, parts):
    """one object per part, its mesh in the part's own frame (Roblox axes); the pose sets matrix_world"""
    objs = {}
    for p in parts:
        kind = geom.kind_of(p)
        _, _, h, off = geom.frame(p)
        v, f, smooth = geom.local_mesh(kind, h)
        v = v + off
        me = bpy.data.meshes.new(p["name"])
        me.from_pydata([tuple(x) for x in v], [], f)
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        me.polygons.foreach_set("use_smooth", smooth)
        me.update()
        ob = bpy.data.objects.new(p["name"], me)
        mat = R.make_material(p)
        me.materials.append(mat)
        sc.collection.objects.link(ob)
        objs[p["name"]] = (ob, np.array(p["size"], dtype=float))
    return objs


def pose_matrix(comps, scale):
    x, y, z = comps[:3]
    r = comps[3:]
    m = Matrix(
        (
            (r[0] * scale[0], r[1] * scale[1], r[2] * scale[2], x),
            (r[3] * scale[0], r[4] * scale[1], r[5] * scale[2], y),
            (r[6] * scale[0], r[7] * scale[1], r[8] * scale[2], z),
            (0, 0, 0, 1),
        )
    )
    return C4 @ m


def apply(objs, names, cfs, sizes):
    for name, comps, size in zip(names, cfs, sizes):
        ob, rest = objs[name]
        s = np.array(size, dtype=float) / np.maximum(rest, 1e-6)
        ob.matrix_world = pose_matrix(comps, s)


def bounds_of(names, frames_by_state, parts_by_name):
    """Roblox-space box over every posed part corner of every frame"""
    lo = np.full(3, math.inf)
    hi = -lo
    for st in frames_by_state.values():
        for cfs, sizes in zip(st["cf"], st["size"]):
            for name, comps, size in zip(names, cfs, sizes):
                pos = np.array(comps[:3])
                rot = np.array(comps[3:]).reshape(3, 3)
                h = np.array(size) / 2
                ext = np.abs(rot) @ h
                lo = np.minimum(lo, pos - ext)
                hi = np.maximum(hi, pos + ext)
    return lo, hi


def views(lo, hi):
    c = (lo + hi) / 2
    dims = hi - lo
    span = float(max(dims)) * 1.22
    cb = Vector(R.r2b(c))
    out = {}
    # Blender axes: the pet faces +Y (Roblox -Z), its left is -X
    for name, d, up in (
        ("side", (-1, 0, 0), (0, 0, 1)),
        ("front", (0, 1, 0), (0, 0, 1)),
        ("top", (0, 0, 1), (0, 1, 0)),
    ):
        dv = Vector(d)
        out[name] = ("ORTHO", cb + dv * (span * 3 + 10), R.look_rot(-dv, up), span)
    # the card's three-quarter view (PetModel.viewport direction), perspective FOV 40
    d = np.array(R.PERSP_VIEWS["q34f"])
    dist = R.card_distance(dims, d)
    dv = Vector(R.r2b(d / np.linalg.norm(d)))
    out["q34"] = ("PERSP", cb + dv * dist, R.look_rot(-dv, (0, 0, 1)), R.FOV)
    return out


def main():
    t0 = time.time()
    with open(DUMP, encoding="utf-8") as f:
        dump = json.load(f)
    with open(POSES, encoding="utf-8") as f:
        poses = json.load(f)
    looks = {e["id"]: e["variants"]["normal"]["parts"] for e in dump["species"]}
    ids = IDS or sorted(poses["species"].keys())
    sc, cam, ground = setup_scene()
    for n, sid in enumerate(ids, start=1):
        entry = poses["species"].get(sid)
        if not entry or sid not in looks:
            print(f"[anim-render] skip {sid}", flush=True)
            continue
        parts = looks[sid]
        names = entry["parts"]
        objs = build(sc, parts)
        states = {k: v for k, v in entry["states"].items() if k in STATES}
        lo, hi = bounds_of(names, states, None)
        lo[1] = min(lo[1], 0.0)
        cams = views(lo, hi)
        d = os.path.join(OUT, "frames", TAG, sid)
        os.makedirs(d, exist_ok=True)
        for st, fr in states.items():
            for k, (cfs, sizes) in enumerate(zip(fr["cf"], fr["size"])):
                apply(objs, names, cfs, sizes)
                bpy.context.view_layer.update()
                for vname, setup in cams.items():
                    R.place_camera(cam, setup)
                    ground.hide_render = vname == "top" and False
                    R.render_to(sc, os.path.join(d, f"{st}_{k}_{vname}.png"), RES)
        R.clear([o for o, _ in objs.values()])
        print(f"[anim-render] {n}/{len(ids)} {sid} {time.time() - t0:.1f}s", flush=True)


if __name__ == "__main__":
    main()
