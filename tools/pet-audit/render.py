"""Pet audit renderer + geometry pass (Blender 5.x, headless).

  blender -b -t 4 -P tools/pet-audit/render.py -- --dump dump.json --out OUTDIR [--ids a,b] [--mode all|render|geom] [--views q34f]

Per species writes OUTDIR/renders/<id>/:
  beauty (Eevee, exact Roblox colours, Standard view transform, neutral studio light, soft ground shadow):
    front back left right top under (orthographic, one scale per species)  q34f q34b (perspective, FOV 40)
    q34f is the in-game card view (same direction and framing as src/client/UI/PetModel.viewport)
    var_frost var_golden var_crystal (card view)  phone64 (card view rendered at 64 px)
  id/<view>.png  flat object-index pass (Workbench, no AA) for pixel metrics, ids in parts.json
  geom.json      geometry facts from geom.analyse (normal variant)
Particles (variant sparkle) are not rendered offline.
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
from card_camera import FOV, card_distance  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
opt = {"--mode": "all", "--res": "512", "--idres": "256", "--ids": "", "--views": ""}
for k, v in zip(argv[::2], argv[1::2]):
    opt[k] = v
DUMP = opt.get("--dump")
OUT = opt.get("--out")
MODE = opt["--mode"]
RES = int(opt["--res"])
IDRES = int(opt["--idres"])
IDS = [x for x in opt["--ids"].split(",") if x]
# --views q34f: render only these beauty views (no variants, phone64 or id pass); the gallery uses q34f.
VIEWS = [x for x in opt["--views"].split(",") if x]

BG = "#BCC3CB"
GROUND = "#D9DDE2"
ORTHO_VIEWS = {
    # name: (camera direction from target, Blender coords; up hint)
    "front": ((0, 1, 0), (0, 0, 1)),
    "back": ((0, -1, 0), (0, 0, 1)),
    "left": ((-1, 0, 0), (0, 0, 1)),
    "right": ((1, 0, 0), (0, 0, 1)),
    "top": ((0, 0, 1), (0, 1, 0)),
    "under": ((0, 0, -1), (0, 1, 0)),
}
# Roblox directions (x right, y up, -z front) -> Blender (x, -z, y)
PERSP_VIEWS = {"q34f": (0.65, 0.45, -1.0), "q34b": (-0.65, 0.45, 1.0)}
C = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], dtype=float)


def r2b(v):
    return np.asarray(v, dtype=float) @ C.T


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_lin(h):
    h = h.lstrip("#")
    return tuple(srgb_to_linear(int(h[i : i + 2], 16) / 255) for i in (0, 2, 4))


def set_input(node, names, value):
    for n in names if isinstance(names, (list, tuple)) else [names]:
        if n in node.inputs:
            node.inputs[n].default_value = value
            return


def setup_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            sc.render.engine = eng
            break
        except TypeError:
            continue
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    sc.view_settings.exposure = 0
    sc.view_settings.gamma = 1
    sc.render.dither_intensity = 0
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGB"
    try:
        sc.eevee.taa_render_samples = 32
    except AttributeError:
        pass
    world = bpy.data.worlds.new("W")
    sc.world = world
    world.use_nodes = True
    # camera rays see the backdrop colour; everything else is lit by a dimmer copy of it
    nt = world.node_tree
    bgn = nt.nodes["Background"]
    bgn.inputs[0].default_value = (*hex_lin(BG), 1)
    bgn.inputs[1].default_value = 0.55
    cam_bg = nt.nodes.new("ShaderNodeBackground")
    cam_bg.inputs[0].default_value = (*hex_lin(BG), 1)
    cam_bg.inputs[1].default_value = 1.0
    path = nt.nodes.new("ShaderNodeLightPath")
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(path.outputs["Is Camera Ray"], mix.inputs[0])
    nt.links.new(bgn.outputs[0], mix.inputs[1])
    nt.links.new(cam_bg.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], nt.nodes["World Output"].inputs["Surface"])
    world.color = (0, 0, 0)
    cam_data = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam
    lights = {}
    for name, energy, angle in (("Key", 2.6, 12), ("Fill", 0.5, 30), ("Rim", 0.8, 10)):
        ld = bpy.data.lights.new(name, "SUN")
        ld.energy = energy
        ld.angle = math.radians(angle)
        if name != "Key":
            ld.use_shadow = False
        lo = bpy.data.objects.new(name, ld)
        sc.collection.objects.link(lo)
        lights[name] = lo
    gm = bpy.data.meshes.new("Ground")
    gm.from_pydata([(-200, -200, 0), (200, -200, 0), (200, 200, 0), (-200, 200, 0)], [], [(0, 1, 2, 3)])
    ground = bpy.data.objects.new("Ground", gm)
    mat = bpy.data.materials.new("GroundMat")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    set_input(bsdf, "Base Color", (*hex_lin(GROUND), 1))
    set_input(bsdf, "Roughness", 0.95)
    set_input(bsdf, ["Specular IOR Level", "Specular"], 0.1)
    gm.materials.append(mat)
    sc.collection.objects.link(ground)
    return sc, cam, lights, ground


def look_rot(fwd, up):
    f = Vector(fwd).normalized()
    u = Vector(up)
    x = f.cross(u)
    if x.length < 1e-6:
        x = f.cross(Vector((0, 1, 0)))
    x.normalize()
    y = x.cross(f).normalized()
    m = Matrix((x, y, -f)).transposed()
    return m


def aim_lights(lights, rot):
    def d(v):
        return rot @ Vector(v).normalized()

    for name, v in (("Key", (0.45, -0.6, -1.0)), ("Fill", (-0.7, 0.1, -1.0)), ("Rim", (-0.2, -0.5, 1.0))):
        lights[name].rotation_euler = look_rot(d(v), rot @ Vector((0, 1, 0))).to_euler()


def make_material(p):
    mat = bpy.data.materials.new("M_" + p["name"])
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    style_material(mat, bsdf, p)
    return mat


def style_material(mat, bsdf, p):
    col = (*hex_lin(p["color"]), 1)
    r = float(p.get("reflectance") or 0)
    t = float(p.get("transparency") or 0)
    set_input(bsdf, "Base Color", col)
    set_input(bsdf, "Roughness", max(0.15, 0.42 - r))
    set_input(bsdf, ["Specular IOR Level", "Specular"], 0.35)
    set_input(bsdf, "Coat Weight", min(1.0, r * 2.5))
    set_input(bsdf, "Coat Roughness", 0.08)
    if p.get("material") == "Neon":
        set_input(bsdf, ["Emission Color", "Emission"], col)
        set_input(bsdf, "Emission Strength", 1.6)
    else:
        set_input(bsdf, "Emission Strength", 0.0)
    set_input(bsdf, "Alpha", 1.0 - t)
    if hasattr(mat, "surface_render_method"):
        mat.surface_render_method = "BLENDED" if t > 0 else "DITHERED"
    elif hasattr(mat, "blend_method"):
        mat.blend_method = "BLEND" if t > 0 else "OPAQUE"
    mat.diffuse_color = col


def id_color(k):
    return ((k % 8) * 32 + 16, ((k // 8) % 8) * 32 + 16, ((k // 64) % 8) * 32 + 16)


def build(sc, parts):
    objs = []
    for k, p in enumerate(parts, start=1):
        verts, faces, smooth, kind = geom.world_mesh(p)
        me = bpy.data.meshes.new(p["name"])
        me.from_pydata([tuple(v) for v in r2b(verts)], [], faces)
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        me.polygons.foreach_set("use_smooth", smooth)
        me.update()
        ob = bpy.data.objects.new(p["name"], me)
        me.materials.append(make_material(p))
        ob["pet_id"] = k
        idc = id_color(k)
        ob.color = (*[srgb_to_linear(c / 255) for c in idc], 1)
        ob.visible_shadow = bool(p.get("castShadow", True))
        sc.collection.objects.link(ob)
        objs.append(ob)
    return objs


def clear(objs):
    for ob in objs:
        me = ob.data
        mats = list(me.materials)
        bpy.data.objects.remove(ob, do_unlink=True)
        bpy.data.meshes.remove(me)
        for m in mats:
            if m and m.users == 0:
                bpy.data.materials.remove(m)


def bounds(parts):
    lo = np.full(3, math.inf)
    hi = -lo
    blo = np.full(3, math.inf)
    bhi = -blo
    for p in parts:
        for ax in range(3):
            e = np.zeros(3)
            e[ax] = 1
            a, b = geom.extents(p, e)
            lo[ax] = min(lo[ax], a)
            hi[ax] = max(hi[ax], b)
        bc = geom.box_corners(p)
        blo = np.minimum(blo, bc.min(axis=0))
        bhi = np.maximum(bhi, bc.max(axis=0))
    return lo, hi, blo, bhi


def render_to(sc, path, res):
    sc.render.resolution_x = res
    sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def set_engine(sc, idpass):
    if idpass:
        sc.render.engine = "BLENDER_WORKBENCH"
        sh = sc.display.shading
        sh.light = "FLAT"
        sh.color_type = "OBJECT"
        sh.show_shadows = False
        sh.show_cavity = False
        sh.show_object_outline = False
        sh.show_specular_highlight = False
        sh.show_xray = False
        sc.display.render_aa = "OFF"
    else:
        for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
            try:
                sc.render.engine = eng
                break
            except TypeError:
                continue


def views_for(lo, hi, blo, bhi):
    """camera setups: name -> (type, location, rotation, scale_or_fov)"""
    out = {}
    centre_r = (lo + hi) / 2
    dims = hi - lo
    ortho = 1.18 * float(max(dims))
    c = Vector(r2b(centre_r))
    for name, (d, up) in ORTHO_VIEWS.items():
        dv = Vector(d)
        loc = c + dv * (float(max(dims)) * 3 + 10)
        out[name] = ("ORTHO", loc, look_rot(-dv, up), ortho)
    # Use the part boxes (GetBoundingBox), not the visible mesh bounds.
    bc = (blo + bhi) / 2
    cb = Vector(r2b(bc))
    for name, d in PERSP_VIEWS.items():
        dist = card_distance(bhi - blo, d)
        dv = Vector(r2b(np.array(d) / np.linalg.norm(d)))
        out[name] = ("PERSP", cb + dv * dist, look_rot(-dv, (0, 0, 1)), FOV)
    return out


def place_camera(cam, setup):
    typ, loc, rot, val = setup
    cam.location = loc
    cam.rotation_euler = rot.to_euler()
    cam.data.clip_start = 0.05
    cam.data.clip_end = 1000
    if typ == "ORTHO":
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = val
    else:
        cam.data.type = "PERSP"
        cam.data.sensor_fit = "VERTICAL"
        cam.data.angle_y = math.radians(val)


def main():
    t0 = time.time()
    with open(DUMP, encoding="utf-8") as f:
        dump = json.load(f)
    entries = [e for e in dump["species"] if not IDS or e["id"] in IDS]
    sc = cam = lights = ground = None
    if MODE in ("all", "render"):
        sc, cam, lights, ground = setup_scene()
    for n, e in enumerate(entries, start=1):
        sid = e["id"]
        d = os.path.join(OUT, "renders", sid)
        os.makedirs(os.path.join(d, "id"), exist_ok=True)
        normal = e["variants"]["normal"]
        parts = normal["parts"]
        lo, hi, blo, bhi = bounds(parts)
        meta = {
            "species": sid,
            "ids": {str(k): p["name"] for k, p in enumerate(parts, start=1)},
            "bounds_lo": lo.tolist(),
            "bounds_hi": hi.tolist(),
            "box_lo": blo.tolist(),
            "box_hi": bhi.tolist(),
        }
        if MODE in ("all", "render"):
            objs = build(sc, parts)
            views = views_for(lo, hi, blo, bhi)
            if VIEWS:
                views = {k: v for k, v in views.items() if k in VIEWS}
            set_engine(sc, False)
            for name, setup in views.items():
                place_camera(cam, setup)
                aim_lights(lights, setup[2])
                ground.hide_render = name == "under"
                render_to(sc, os.path.join(d, name + ".png"), RES)
            if VIEWS:
                clear(objs)
                with open(os.path.join(d, "parts.json"), "w", encoding="utf-8") as f:
                    json.dump(meta, f)
                print(f"[pet-audit] {n}/{len(entries)} {sid} {time.time() - t0:.1f}s", flush=True)
                continue
            place_camera(cam, views["q34f"])
            aim_lights(lights, views["q34f"][2])
            ground.hide_render = False
            render_to(sc, os.path.join(d, "phone64.png"), 64)
            for v in ("frost", "golden", "crystal"):
                vparts = e["variants"][v]["parts"]
                for ob, vp in zip(objs, vparts):
                    assert ob.name.split(".")[0] == vp["name"], (ob.name, vp["name"])
                    mat = ob.data.materials[0]
                    style_material(mat, mat.node_tree.nodes["Principled BSDF"], vp)
                render_to(sc, os.path.join(d, "var_" + v + ".png"), RES)
            for ob, p in zip(objs, parts):
                mat = ob.data.materials[0]
                style_material(mat, mat.node_tree.nodes["Principled BSDF"], p)
            # id pass
            set_engine(sc, True)
            ground.hide_render = True
            for name, setup in views.items():
                place_camera(cam, setup)
                render_to(sc, os.path.join(d, "id", name + ".png"), IDRES)
            place_camera(cam, views["q34f"])
            render_to(sc, os.path.join(d, "id", "phone64.png"), 64)
            ground.hide_render = False
            set_engine(sc, False)
            clear(objs)
        with open(os.path.join(d, "parts.json"), "w", encoding="utf-8") as f:
            json.dump(meta, f)
        if MODE in ("all", "geom"):
            g = geom.analyse(parts)
            with open(os.path.join(d, "geom.json"), "w", encoding="utf-8") as f:
                json.dump(g, f)
        print(f"[pet-audit] {n}/{len(entries)} {sid} {time.time() - t0:.1f}s", flush=True)


# Blender runs a -P script as __main__; likeness_render.py imports this module for its helpers.
if __name__ == "__main__":
    main()
