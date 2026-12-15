"""Offline look at the Heartwood (SCAR-05) from the six fixed cameras, Blender 5.x headless. Not Roblox's
renderer: every part is its box (a wedge its wedge; balls and cylinders of other zones are drawn as
boxes), Neon is emissive, ice is see-through, and a distance haze stands in for the Atmosphere (about
half faded at 1,000 studs). The colours, sizes and placements are the build's.

  lune run tools/sim/heartwood_probe.luau --dump OUT/hw.json
  blender -b -t 4 -P tools/sim/heartwood_render.py -- --dump OUT/hw.json --out OUT

Writes OUT/<camera>.png (1280 x 720, vertical field of view 70 degrees, the Roblox default). `--only <camera>`
renders one view; `--sun cam` lights each view from over the camera's shoulder instead of the fixed sun
(for reading shapes in the shade of the crown and the trunk); `--sun dump` lights it from the dump's `sun`
(the build's sun direction, Roblox axes, towards the sun). Parts marked `crown` are hidden in a camera whose
`crown` is false; the dump's `shafts` (the light Beams) are drawn as see-through quads facing the camera.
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
SUN_CAM = opt.get("--sun") == "cam"  # light each view from over the camera's shoulder (shape reviews)
SUN_DUMP = opt.get("--sun") == "dump"  # light each view from the build's sun direction
data = json.load(open(DUMP, encoding="utf-8"))

SKY = (0.62, 0.78, 0.93)
HAZE = (0.86, 0.88, 0.92)
HAZE_DIST = 1800.0  # studs: fog = 1 - exp(-d / HAZE_DIST)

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


# corners of a unit box, and of a Roblox wedge (full bottom and back (+Z) faces, the slope from the top
# back edge down to the bottom front (-Z) edge)
BOX_V = [(a, b, c) for a in (-1, 1) for b in (-1, 1) for c in (-1, 1)]
BOX_F = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
WEDGE_V = [(-1, -1, -1), (1, -1, -1), (-1, -1, 1), (1, -1, 1), (-1, 1, 1), (1, 1, 1)]
WEDGE_F = [(0, 1, 3, 2), (2, 3, 5, 4), (0, 2, 4), (1, 5, 3), (0, 4, 5, 1)]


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
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.7
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 2.2
    sun.rotation_euler = (math.radians(42), 0, math.radians(28))  # from the gate's side (Roblox +Z), high
    sc.collection.objects.link(sun)
    # one mesh per kind (opaque, neon, see-through) with the part colours as a corner colour attribute
    groups = {}
    for p in data["parts"]:
        kind = "neon" if p["material"] == "Neon" else ("clear" if p["transparency"] > 0.05 else "solid")
        key = kind + ("_crown" if p.get("crown") else "")
        verts, faces, cols = groups.setdefault(key, ([], [], []))
        sx, sy, sz = p["size"][0] / 2, p["size"][1] / 2, p["size"][2] / 2
        m = frame(p["cframe"])
        vs, fs = (WEDGE_V, WEDGE_F) if p["shape"] == "wedge" else (BOX_V, BOX_F)
        base = len(verts)
        for a, b, c in vs:
            verts.append(m @ (C @ Vector((a * sx, b * sy, c * sz))))
        col = (*lin(p["color"]), 1.0 - p["transparency"])
        for f in fs:
            faces.append(tuple(base + i for i in f))
            cols.append(col)
    for kind, (verts, faces, cols) in groups.items():
        if not faces:
            continue
        me = bpy.data.meshes.new(kind)
        me.from_pydata([tuple(v) for v in verts], [], faces)
        attr = me.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="CORNER")
        i = 0
        for fi, poly in enumerate(me.polygons):
            for _ in poly.loop_indices:
                attr.data[i].color = cols[fi]
                i += 1
        me.materials.append(material(kind.split("_")[0]))
        ob = bpy.data.objects.new(kind, me)
        sc.collection.objects.link(ob)
    mat = material("shaft")
    for k, sh in enumerate(data.get("shafts", [])):
        me = bpy.data.meshes.new(f"shaft{k}")
        me.from_pydata([(0, 0, 0)] * 4, [], [(0, 1, 2, 3)])
        me.materials.append(mat)
        ob = bpy.data.objects.new(f"shaft{k}", me)
        sc.collection.objects.link(ob)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    return sc, cam


def material(kind):
    mat = bpy.data.materials.new(kind)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    out = nt.nodes["Material Output"]
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    nt.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.7
    if kind == "neon":
        nt.links.new(vc.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 2.0
    if kind == "shaft":
        for ln in list(bsdf.inputs["Base Color"].links):
            nt.links.remove(ln)
        bsdf.inputs["Base Color"].default_value = (*lin((1.0, 0.9, 0.66)), 1)
        bsdf.inputs["Emission Color"].default_value = (*lin((1.0, 0.9, 0.66)), 1)
        bsdf.inputs["Emission Strength"].default_value = 1.0
        bsdf.inputs["Alpha"].default_value = 0.3
        try:
            mat.surface_render_method = "BLENDED"
        except AttributeError:
            mat.blend_method = "BLEND"
    if kind == "clear":
        nt.links.new(vc.outputs["Alpha"], bsdf.inputs["Alpha"])
        try:
            mat.surface_render_method = "BLENDED"
        except AttributeError:
            mat.blend_method = "BLEND"
    # distance haze: mix towards the haze colour by 1 - exp(-depth / HAZE_DIST)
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
cam.data.angle_y = math.radians(70)
cam.data.clip_start = 0.5
cam.data.clip_end = 6000
sc.render.resolution_x, sc.render.resolution_y = 1280, 720
sc.render.resolution_percentage = 100
for c in data["cameras"]:
    if ONLY and c["name"] != ONLY:
        continue
    x, y, z, *r = c["cframe"]
    m = (C @ Matrix((r[0:3], r[3:6], r[6:9]))).to_4x4()
    m.translation = C @ Vector((x, y, z))
    cam.matrix_world = m
    show_crown = c.get("crown", True) is not False
    for ob in bpy.data.objects:
        if ob.name.endswith("_crown"):
            ob.hide_render = not show_crown
    eye = C @ Vector((x, y, z))
    for k, sh in enumerate(data.get("shafts", [])):
        ob = bpy.data.objects[f"shaft{k}"]
        ob.hide_render = not show_crown
        a, b = C @ Vector(sh["a"]), C @ Vector(sh["b"])
        ax = (b - a).normalized()
        mid = (a + b) / 2
        side = ax.cross(eye - mid)
        side = side.normalized() if side.length > 1e-6 else Vector((1, 0, 0))
        w0, w1 = sh["w0"] / 2, sh["w1"] / 2
        ob.data.vertices[0].co = a - side * w0
        ob.data.vertices[1].co = a + side * w0
        ob.data.vertices[2].co = b + side * w1
        ob.data.vertices[3].co = b - side * w1
        ob.data.update()
    if SUN_DUMP and data.get("sun"):
        d = Vector(data["sun"]).normalized()
        sun = bpy.data.objects["Sun"]
        sun.rotation_mode = "QUATERNION"
        sun.rotation_quaternion = (C @ -d).to_track_quat("-Z", "Y")
    if SUN_CAM:
        look = Vector((-r[2], -r[5], -r[8]))
        h = Vector((look.x, 0, look.z))
        h = h.normalized() if h.length > 1e-3 else Vector((0, 0, -1))
        side = Vector((-h.z, 0, h.x))
        a, e = math.radians(35), math.radians(48)
        d = (h * math.cos(a) + side * math.sin(a)) * math.cos(e) + Vector((0, -math.sin(e), 0))
        sun = bpy.data.objects["Sun"]
        sun.rotation_mode = "QUATERNION"
        sun.rotation_quaternion = (C @ d).to_track_quat("-Z", "Y")
    sc.render.filepath = os.path.join(OUT, f"{c['name']}.png")
    bpy.ops.render.render(write_still=True)
    print("[heartwood-render] wrote", sc.render.filepath)
