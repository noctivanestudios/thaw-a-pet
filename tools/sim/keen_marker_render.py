"""Offline look at the Keen nose marker (spec rev 89), Blender 5.x headless. Not Roblox's renderer:
Neon is an emissive Principled BSDF, SmoothPlastic a matte one; the colours are the game's.

  lune run tools/sim/keen_marker_probe.luau --dump OUT/marker.json
  blender -b -t 4 -P tools/sim/keen_marker_render.py -- --dump OUT/marker.json --out OUT

Writes OUT/front.png, OUT/three_quarter.png, OUT/side.png (the near size, 2.2 studs, over a 5-stud
ice block on Pine snow) and OUT/phone_<dist>_<ground>.png (667 x 375, the default follow camera, the
marker as keenMarkerFrame places it 90 and 150 studs away, on snow and on dark Forge ground).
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
data = json.load(open(DUMP, encoding="utf-8"))

SKY = "#96C8F5"
GROUNDS = {"snow": "#C6D6D0", "dark": "#2C2B33"}  # Pine FROZEN_GROUND, Forge palette.ground
ICE = "#A9D8F2"
PINK = "#FF00A0"
PLUM = "#4A0832"

# Roblox (x right, y up, -z forward) -> Blender (x, -z, y)
C = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))


def lin(h):
    h = h.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(h[i : i + 2], 16) / 255
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (*out, 1.0)


def to_blender(comp):
    x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = comp
    rot = Matrix(((r00, r01, r02), (r10, r11, r12), (r20, r21, r22)))
    m = (C @ rot @ C.transposed()).to_4x4()
    m.translation = C @ Vector((x, y, z))
    return m


def material(name, hexcol, emit):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    b = mat.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = lin(hexcol)
    b.inputs["Roughness"].default_value = 0.6
    if emit:
        b.inputs["Emission Color"].default_value = lin(hexcol)
        b.inputs["Emission Strength"].default_value = 1.0
    return mat


def box(name, size, mat, matrix):
    me = bpy.data.meshes.new(name)
    sx, sy, sz = size[0] / 2, size[2] / 2, size[1] / 2  # Roblox X, Z, Y -> Blender x, y, z extents
    v = [(sx * a, sy * b, sz * c) for a in (-1, 1) for b in (-1, 1) for c in (-1, 1)]
    f = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    me.from_pydata(v, [], f)
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    ob.matrix_world = matrix
    bpy.context.scene.collection.objects.link(ob)
    return ob


def scene(ground_hex):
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
    w.node_tree.nodes["Background"].inputs[0].default_value = lin(SKY)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(50), 0, math.radians(30))
    sc.collection.objects.link(sun)
    gm = bpy.data.meshes.new("G")
    gm.from_pydata([(-600, -600, 0), (600, -600, 0), (600, 600, 0), (-600, 600, 0)], [], [(0, 1, 2, 3)])
    gm.materials.append(material("Ground", ground_hex, False))
    sc.collection.objects.link(bpy.data.objects.new("Ground", gm))
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    mats = {True: material("Plum", PLUM, False), False: material("Pink", PINK, True)}
    return sc, cam, mats


def render(sc, path, w, h):
    sc.render.resolution_x, sc.render.resolution_y = w, h
    sc.render.resolution_percentage = 100
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("[keen-render] wrote", path)


def look_at(cam, eye, target):
    d = Vector(target) - Vector(eye)
    cam.location = eye
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


# Close views: the near-size marker 1 stud over a 5-stud ice block (Roblox block top at y = 5).
near = data["pieces"]
for name, yaw_deg, pitch_deg in (("front", 0, 8), ("three_quarter", 35, 20), ("side", 75, 10)):
    sc, cam, mats = scene(GROUNDS["snow"])
    ice = material("Ice", ICE, False)
    box("Block", (5, 5, 5), ice, to_blender((0, 2.5, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1)))
    base = Matrix.Translation(C @ Vector((0, 6.0, 0)))
    for p in near:
        box(p["name"], p["size"], mats[p["rim"]], base @ to_blender(p["cframe"]))
    target = C @ Vector((0, 6.0 + data["height"] / 2, 0))
    yaw, pitch = math.radians(yaw_deg), math.radians(pitch_deg)
    dist = 9.0
    # Roblox +Z faces the camera: the eye sits towards +Z (Blender -y), turned by yaw, raised by pitch
    eye_r = Vector((dist * math.sin(yaw) * math.cos(pitch), 6.0 + data["height"] / 2 + dist * math.sin(pitch),
                    dist * math.cos(yaw) * math.cos(pitch)))
    cam.data.lens = 50
    look_at(cam, C @ eye_r, target)
    render(sc, os.path.join(OUT, f"{name}.png"), 512, 512)

# Phone views: the default follow camera (FOV 70 vertical), the marker as the game places it.
for s in data["scenes"]:
    for gname in ("snow", "dark"):
        if gname == "dark" and s["dist"] != 150:
            continue
        sc, cam, mats = scene(GROUNDS[gname])
        box("Block", s["block"]["size"], material("Ice", ICE, False), to_blender(s["block"]["cframe"]))
        for i, p in enumerate(s["pieces"]):
            rim = data["pieces"][i]["rim"]
            box(f"P{i}", p["size"], mats[rim], to_blender(p["cframe"]))
        # a Roblox camera looks along its -Z with +Y up, as a Blender camera does: rotate, do not re-axis
        x, y, z, *r = s["camera"]
        m = (C @ Matrix((r[0:3], r[3:6], r[6:9]))).to_4x4()
        m.translation = C @ Vector((x, y, z))
        cam.matrix_world = m
        cam.data.sensor_fit = "VERTICAL"
        cam.data.angle_y = math.radians(70)
        cam.data.clip_end = 2000
        render(sc, os.path.join(OUT, f"phone_{s['dist']}_{gname}.png"), 667, 375)
