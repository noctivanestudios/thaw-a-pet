"""Offline look at the hub's walk surfaces (owner 2026-12-09, screenshot 35: seams where the cobblestone
path slabs overlap), Blender 5.x headless. Not Roblox's renderer: every part is its box (a wedge its
wedge), Neon is emissive, and the paving (Cobblestone) carries a tileable cobble image mapped per part and
per face like a material texture (1.5-stud tiles from the part's face centre), so slabs whose tiles do not
line up show a shifted pattern at the joint and aligned ones run on; a low sun casts the steps' shadows.
Colours, sizes and placements are the build's.

  lune run tools/sim/hub_ground_probe.luau --dump OUT/hub.json
  blender -b -t 4 -P tools/sim/hub_ground_render.py -- --dump OUT/hub.json --out OUT [--only NAME] [--prefix P]

Writes OUT/<prefix><camera>.png (1280 x 720, vertical field of view 70 degrees, the Roblox default; the
`plan` camera is orthographic over the lobby).
"""

import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
opt = dict(zip(argv[::2], argv[1::2]))
DUMP, OUT = opt["--dump"], opt["--out"]
ONLY = opt.get("--only")
PREFIX = opt.get("--prefix", "")
data = json.load(open(DUMP, encoding="utf-8"))

SKY = (0.62, 0.78, 0.93)
HAZE = (0.86, 0.88, 0.92)
HAZE_DIST = 1800.0
TILE = 1.5  # TP_Cobble StudsPerTile

# Roblox (x right, y up, -z forward) -> Blender (x, -z, y)
C = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))
CT = C.transposed()


def lin(c):
    return tuple((v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4) for v in c)


def frame(comp):
    x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = comp
    rot = Matrix(((r00, r01, r02), (r10, r11, r12), (r20, r21, r22)))
    m = (C @ rot @ CT).to_4x4()
    m.translation = C @ Vector((x, y, z))
    return m


BOX_V = [(a, b, c) for a in (-1, 1) for b in (-1, 1) for c in (-1, 1)]
BOX_F = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
WEDGE_V = [(-1, -1, -1), (1, -1, -1), (-1, -1, 1), (1, -1, 1), (-1, 1, 1), (1, 1, 1)]
WEDGE_F = [(0, 1, 3, 2), (2, 3, 5, 4), (0, 2, 4), (1, 5, 3), (0, 4, 5, 1)]


def face_uv(local, size, verts_idx, vs):
    """Per-face UVs in studs / TILE from the face centre, on the face's two in-plane local axes."""
    pts = [Vector(vs[i]) for i in verts_idx]
    n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
    axis = max(range(3), key=lambda k: abs(n[k]))
    u_ax, v_ax = [k for k in range(3) if k != axis]
    out = []
    for p in pts:
        out.append((p[u_ax] * size[u_ax] / 2 / TILE, p[v_ax] * size[v_ax] / 2 / TILE))
    return out


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            sc.render.engine = eng
            break
        except TypeError:
            continue
    sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format = "PNG"
    w = bpy.data.worlds.new("W")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (*lin(SKY), 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.75
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 2.4
    sun.data.angle = math.radians(0.5)
    sun.rotation_euler = (math.radians(62), 0, math.radians(35))  # lowish, so 0.04-stud steps shade
    sc.collection.objects.link(sun)
    groups = {k: ([], [], [], []) for k in ("solid", "neon", "clear", "cobble")}
    for p in data["parts"]:
        if p["material"] == "Neon":
            kind = "neon"
        elif p["transparency"] > 0.05:
            kind = "clear"
        elif p["material"] == "Cobblestone":
            kind = "cobble"
        else:
            kind = "solid"
        verts, faces, cols, uvs = groups[kind]
        size = p["size"]
        sx, sy, sz = size[0] / 2, size[1] / 2, size[2] / 2
        m = frame(p["cframe"])
        vs, fs = (WEDGE_V, WEDGE_F) if p["shape"] == "wedge" else (BOX_V, BOX_F)
        base = len(verts)
        for a, b, c in vs:
            verts.append(m @ (C @ Vector((a * sx, b * sy, c * sz))))
        col = (*lin(p["color"]), 1.0 - p["transparency"])
        for f in fs:
            faces.append(tuple(base + i for i in f))
            cols.append(col)
            uvs.append(face_uv(None, size, f, vs) if kind == "cobble" else [(0, 0)] * len(f))
    for kind, (verts, faces, cols, uvs) in groups.items():
        if not faces:
            continue
        me = bpy.data.meshes.new(kind)
        me.from_pydata([tuple(v) for v in verts], [], faces)
        attr = me.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="CORNER")
        uvl = me.uv_layers.new(name="UV")
        i = 0
        for fi, poly in enumerate(me.polygons):
            for k, _ in enumerate(poly.loop_indices):
                attr.data[i].color = cols[fi]
                uvl.data[i].uv = uvs[fi][k]
                i += 1
        me.materials.append(material(kind))
        ob = bpy.data.objects.new(kind, me)
        sc.collection.objects.link(ob)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    return sc, cam


def cobble_image(n=192, cells=10, seed=7):
    """A tileable cobble map (periodic Voronoi: mortar where the two nearest stones are about as near)."""
    import random

    import numpy as np

    rng = random.Random(seed)
    pts = np.array([(rng.random(), rng.random()) for _ in range(cells)])
    shade = np.array([0.85 + 0.15 * rng.random() for _ in range(cells)])
    ys, xs = np.mgrid[0:n, 0:n] / n
    d1 = np.full((n, n), 9.0)
    d2 = np.full((n, n), 9.0)
    near = np.zeros((n, n), dtype=int)
    for k, (px, py) in enumerate(pts):
        for ox in (-1, 0, 1):
            for oy in (-1, 0, 1):
                d = np.hypot(xs - (px + ox), ys - (py + oy))
                closer = d < d1
                d2 = np.where(closer, d1, np.minimum(d2, d))
                near = np.where(closer, k, near)
                d1 = np.where(closer, d, d1)
    edge = np.clip((d2 - d1) / 0.05, 0, 1)
    v = (0.35 + 0.65 * edge) * shade[near]
    img = bpy.data.images.new("cobble", n, n, alpha=False)
    rgba = np.stack([v, v, v, np.ones_like(v)], axis=-1).astype(np.float32)
    img.pixels.foreach_set(rgba.ravel())
    img.pack()
    return img


COBBLE = None


def material(kind):
    global COBBLE
    mat = bpy.data.materials.new(kind)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    out = nt.nodes["Material Output"]
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    bsdf.inputs["Roughness"].default_value = 0.8
    if kind == "cobble":
        # stones: a tileable cobble map on the face UVs (one tile = TILE studs), repeating like a material
        if COBBLE is None:
            COBBLE = cobble_image()
        uv = nt.nodes.new("ShaderNodeUVMap")
        uv.uv_map = "UV"
        ramp = nt.nodes.new("ShaderNodeTexImage")
        ramp.image = COBBLE
        ramp.interpolation = "Linear"
        ramp.extension = "REPEAT"
        nt.links.new(uv.outputs["UV"], ramp.inputs["Vector"])
        mul = nt.nodes.new("ShaderNodeMix")
        mul.data_type = "RGBA"
        mul.blend_type = "MULTIPLY"
        mul.inputs["Factor"].default_value = 1.0
        nt.links.new(vc.outputs["Color"], mul.inputs[6])
        nt.links.new(ramp.outputs["Color"], mul.inputs[7])
        nt.links.new(mul.outputs[2], bsdf.inputs["Base Color"])
    else:
        nt.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
    if kind == "neon":
        nt.links.new(vc.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 2.0
    if kind == "clear":
        nt.links.new(vc.outputs["Alpha"], bsdf.inputs["Alpha"])
        try:
            mat.surface_render_method = "BLENDED"
        except AttributeError:
            mat.blend_method = "BLEND"
    camd = nt.nodes.new("ShaderNodeCameraData")
    div = nt.nodes.new("ShaderNodeMath")
    div.operation = "DIVIDE"
    div.inputs[1].default_value = -HAZE_DIST
    nt.links.new(camd.outputs["View Z Depth"], div.inputs[0])
    ex = nt.nodes.new("ShaderNodeMath")
    ex.operation = "EXPONENT"
    nt.links.new(div.outputs[0], ex.inputs[0])
    inv = nt.nodes.new("ShaderNodeMath")
    inv.operation = "SUBTRACT"
    inv.inputs[0].default_value = 1.0
    nt.links.new(ex.outputs[0], inv.inputs[1])
    haze = nt.nodes.new("ShaderNodeEmission")
    haze.inputs["Color"].default_value = (*lin(HAZE), 1)
    haze.inputs["Strength"].default_value = 1.0
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(inv.outputs[0], mix.inputs[0])
    nt.links.new(bsdf.outputs[0], mix.inputs[1])
    nt.links.new(haze.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    return mat


sc, cam = build()
cam.data.sensor_fit = "VERTICAL"
cam.data.clip_start = 0.3
cam.data.clip_end = 6000
sc.render.resolution_x, sc.render.resolution_y = 1280, 720
sc.render.resolution_percentage = 100
for c in data["cameras"]:
    if ONLY and c["name"] not in ONLY.split(","):
        continue
    x, y, z, *r = c["cframe"]
    m = (C @ Matrix((r[0:3], r[3:6], r[6:9]))).to_4x4()
    m.translation = C @ Vector((x, y, z))
    cam.matrix_world = m
    if c["name"] == "plan":
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = 440
    else:
        cam.data.type = "PERSP"
        cam.data.angle_y = math.radians(70)
    sc.render.filepath = os.path.join(OUT, f"{PREFIX}{c['name']}.png")
    bpy.ops.render.render(write_still=True)
    print("[hub-render] wrote", sc.render.filepath)
