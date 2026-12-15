"""Offline preview of the Aurora Night sky (WTH-01) in Blender, from the same layout data the game uses.

The aurora pillars are drawn as the game draws them: the two side faces that face the player and the
bottom face of near pillars, additive light with the colour and opacity ramp up each pillar and each
pillar's flicker at one moment. The clouds are the night slabs (the dim slate colour seen on screen), and
a top-down map shows the lines and clouds on the grid. Nothing here ships with the game.

Usage, from the repository root:
  lune run tools/sim/aurora_stats.luau --json build/aurora_layout.json
  "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup -t 4 \
      --python tools/aurora_preview.py -- build/aurora_layout.json <out_dir> [prefix] [low]
"""

import json
import math
import os
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1 :]
layout_path, out_dir = argv[0], argv[1]
prefix = argv[2] if len(argv) > 2 else "preview"
low = len(argv) > 3 and argv[3] == "low"
L = json.load(open(layout_path, encoding="utf-8"))
os.makedirs(out_dir, exist_ok=True)

SNAPSHOT = 3.0  # seconds: the flicker moment shown
NIGHT_CLOUDS = 0.65  # Aurora Night's cloud share (WeatherData)
CLOUD_TOP = "3F4253"  # night clouds as seen on screen (docs/notes/AURORA.md)
CLOUD_UNDER = "2B2F3B"
SKY = "10162E"
GROUND = "17213A"


def rb(x, y, z):
    """Roblox (X east, Y up, Z south) to Blender (X east, Y north, Z up)."""
    return Vector((x, -z, y))


def lin(hex_):
    out = []
    for i in (0, 2, 4):
        c = int(hex_[i : i + 2], 16) / 255
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (*out, 1.0)


bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
for engine in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
    try:
        scene.render.engine = engine
        break
    except TypeError:
        pass
scene.render.resolution_x, scene.render.resolution_y = 1280, 720
scene.view_settings.view_transform = "Standard"
scene.render.image_settings.file_format = "PNG"

world = bpy.data.worlds.new("Night")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = lin(SKY)


def blended(mat):
    for attr, val in (("surface_render_method", "BLENDED"), ("blend_method", "BLEND")):
        if hasattr(mat, attr):
            try:
                setattr(mat, attr, val)
            except TypeError:
                pass
    mat.use_backface_culling = False


def flat_material(name, hex_):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = lin(hex_)
    nt.links.new(em.outputs[0], out.inputs[0])
    return mat


def glow_material(name, ramp):
    """Additive light: colour from the ramp at the generated height t, strength opacity x flicker."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    add = nt.nodes.new("ShaderNodeAddShader")
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    em = nt.nodes.new("ShaderNodeEmission")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    attr = nt.nodes.new("ShaderNodeAttribute")
    attr.attribute_type = "OBJECT"
    attr.attribute_name = "flick"
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    t = sep.outputs["Z"]
    if ramp:
        cr = nt.nodes.new("ShaderNodeValToRGB")
        els = cr.color_ramp.elements
        for i, k in enumerate(L["colors"]):
            e = els[i] if i < len(els) else els.new(k["t"])
            e.position = k["t"]
            e.color = lin(k["hex"])
        nt.links.new(t, cr.inputs[0])
        nt.links.new(cr.outputs[0], em.inputs["Color"])
        # opacity = 1 - transparency, piecewise linear over the alpha keys
        ar = nt.nodes.new("ShaderNodeValToRGB")
        aels = ar.color_ramp.elements
        for i, k in enumerate(L["alpha"]):
            e = aels[i] if i < len(aels) else aels.new(k["t"])
            e.position = k["t"]
            o = 1 - k["a"]
            e.color = (o, o, o, 1)
        nt.links.new(t, ar.inputs[0])
        strength_in = ar.outputs[0]
    else:
        em.inputs["Color"].default_value = lin(L["colors"][0]["hex"])
        val = nt.nodes.new("ShaderNodeValue")
        val.outputs[0].default_value = 1 - L["bottomFaceAlpha"]
        strength_in = val.outputs[0]
    mul = nt.nodes.new("ShaderNodeMath")
    mul.operation = "MULTIPLY"
    nt.links.new(strength_in, mul.inputs[0])
    nt.links.new(attr.outputs["Fac"], mul.inputs[1])
    nt.links.new(mul.outputs[0], em.inputs["Strength"])
    nt.links.new(tr.outputs[0], add.inputs[0])
    nt.links.new(em.outputs[0], add.inputs[1])
    nt.links.new(add.outputs[0], out.inputs[0])
    blended(mat)
    return mat


side_mat = glow_material("PillarSide", True)
bottom_mat = glow_material("PillarBottom", False)
cloud_top = flat_material("CloudTop", CLOUD_TOP)
cloud_under = flat_material("CloudUnder", CLOUD_UNDER)
marker_mat = flat_material("Marker", L["colors"][0]["hex"])

pillars_coll = bpy.data.collections.new("Pillars")
map_coll = bpy.data.collections.new("Map")
scene.collection.children.link(pillars_coll)
scene.collection.children.link(map_coll)

f1, f2 = L["flicker"]
half = L["cell"] / 2
for i, p in enumerate(L["pillars"]):
    if low and not L["lowSet"].get(str(p["line"])):
        continue
    bx, by, bz, h = p["x"], p["y"], p["z"], p["h"]
    fx, fz = p["fx"], p["fz"]
    xf = bx + fx * half
    zf = bz + fz * half
    verts = [
        rb(xf, by, bz - half), rb(xf, by, bz + half), rb(xf, by + h, bz + half), rb(xf, by + h, bz - half),
        rb(bx - half, by, zf), rb(bx + half, by, zf), rb(bx + half, by + h, zf), rb(bx - half, by + h, zf),
    ]
    faces = [(0, 1, 2, 3), (4, 5, 6, 7)]
    mats = [0, 0]
    if p["bottom"]:
        verts += [rb(bx - half, by, bz - half), rb(bx + half, by, bz - half), rb(bx + half, by, bz + half), rb(bx - half, by, bz + half)]
        faces.append((8, 9, 10, 11))
        mats.append(1)
    mesh = bpy.data.meshes.new(f"P{i}")
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    mesh.materials.append(side_mat)
    mesh.materials.append(bottom_mat)
    for poly, m in zip(mesh.polygons, mats):
        poly.material_index = m
    obj = bpy.data.objects.new(f"P{i}", mesh)
    s = 0.5 + 0.5 * math.sin(2 * math.pi * SNAPSHOT / p["period"] + p["phase"])
    obj["flick"] = L["exposure"] * (f1 + (f2 - f1) * s * s)
    pillars_coll.objects.link(obj)
    # top-down marker
    mm = bpy.data.meshes.new(f"M{i}")
    mm.from_pydata(
        [tuple(rb(bx - half, by, bz - half)), tuple(rb(bx + half, by, bz - half)), tuple(rb(bx + half, by, bz + half)), tuple(rb(bx - half, by, bz + half))],
        [],
        [(0, 1, 2, 3)],
    )
    mm.materials.append(marker_mat)
    mo = bpy.data.objects.new(f"M{i}", mm)
    map_coll.objects.link(mo)

clouds_coll = bpy.data.collections.new("Clouds")
scene.collection.children.link(clouds_coll)
for ci, c in enumerate(L["clouds"]):
    if c["rank"] >= NIGHT_CLOUDS:
        continue
    for bi, b in enumerate(c["blocks"]):
        mesh = bpy.data.meshes.new(f"C{ci}_{bi}")
        hx, hy, hz = b["sx"] / 2, b["sy"] / 2, b["sz"] / 2
        cx, cy, cz = b["x"], b["y"], b["z"]
        corners = [rb(cx + sx * hx, cy + sy * hy, cz + sz * hz) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
        faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
        mesh.from_pydata([tuple(v) for v in corners], [], faces)
        mesh.materials.append(cloud_under if b["under"] else cloud_top)
        obj = bpy.data.objects.new(f"C{ci}_{bi}", mesh)
        clouds_coll.objects.link(obj)

ground = bpy.data.meshes.new("Ground")
g = 9000
ground.from_pydata([(-g, -g, 0), (g, -g, 0), (g, g, 0), (-g, g, 0)], [], [(0, 1, 2, 3)])
ground.materials.append(flat_material("Ground", GROUND))
scene.collection.objects.link(bpy.data.objects.new("Ground", ground))

cam_data = bpy.data.cameras.new("Cam")
cam_data.sensor_fit = "VERTICAL"
cam_data.angle_y = math.radians(70)
cam_data.clip_end = 20000
cam = bpy.data.objects.new("Cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam

EYE = 8.5  # character root (3.5) + the shot offset
VIEWS = {
    "lowangle": ((0, EYE, 13), (0, 65.5, -90)),
    "horizon": ((0, EYE, 13), (0, 12.5, -200)),
    "up": ((0, EYE, 0), (0, 400, -40)),
    "north": ((0, EYE + 1, 0), (0, 50.5, -100)),
    "east": ((0, EYE + 1, 0), (100, 50.5, 0)),
    "south": ((0, EYE + 1, 0), (0, 50.5, 100)),
    "west": ((0, EYE + 1, 0), (-100, 50.5, 0)),
}
map_coll.hide_render = True
for name, (eye, target) in VIEWS.items():
    cam_data.type = "PERSP"
    cam.location = rb(*eye)
    d = rb(*target) - rb(*eye)
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(out_dir, f"{prefix}_{name}.png")
    bpy.ops.render.render(write_still=True)

# top-down map of the layer: pillar cells (emerald) over the clouds, the whole layer across
pillars_coll.hide_render = True
map_coll.hide_render = False
cam_data.type = "ORTHO"
cam_data.ortho_scale = 2.1 * max(math.hypot(p["x"], p["z"]) for p in L["pillars"])
cam.location = Vector((0, 0, 3000))
cam.rotation_euler = (0, 0, 0)
scene.render.resolution_x = scene.render.resolution_y = 1080
scene.render.filepath = os.path.join(out_dir, f"{prefix}_map.png")
bpy.ops.render.render(write_still=True)
print("rendered", len(VIEWS) + 1, "views to", out_dir)
