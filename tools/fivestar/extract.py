# Blender side of the five-star import (tools/fivestar/build.py runs it; read-only on the .blend files).
#
#   blender -b --factory-startup --python tools/fivestar/extract.py -- <out.json> <file.blend> [...]
#
# Opens each scene and writes, per mesh object: its collection (motion group), world-space vertices
# and faces, material colour (viewport swatch, Principled base colour and emission) and the custom
# properties the transfer wrote on inherited parts. No geometry is changed and nothing is saved.
import bpy
import hashlib
import json
import sys


def plain(value):
    if isinstance(value, (str, int, float, bool)) or value is None:
        return value
    try:
        return [plain(v) for v in value]
    except TypeError:
        return str(value)


def props(idblock):
    return {k: plain(v) for k, v in idblock.items() if not k.startswith("_")}


def principled(mat):
    out = {}
    if not mat or not mat.node_tree:
        return out
    for node in mat.node_tree.nodes:
        if node.type == "BSDF_PRINCIPLED":
            for key, names in (
                ("base", ("Base Color",)),
                ("emission", ("Emission Color", "Emission")),
                ("strength", ("Emission Strength",)),
                ("alpha", ("Alpha",)),
                ("coat", ("Coat Weight",)),
            ):
                for n in names:
                    if n in node.inputs:
                        v = node.inputs[n].default_value
                        out[key] = plain(v) if not isinstance(v, float) else v
                        break
            break
    return out


def scene_record(path):
    bpy.ops.wm.open_mainfile(filepath=path, load_ui=False)
    sc = bpy.context.scene
    groups = []
    member = {}
    for top in sc.collection.children:
        for col in top.children:
            groups.append(
                {
                    "id": col.name,
                    "pivot": plain(col.get("pivot")),
                    "kind": col.get("kind"),
                    "parent": col.get("rig_parent") or "",
                    "species": top.name,
                }
            )
            for ob in col.all_objects:
                member.setdefault(ob.name, col.name)
    objects = []
    for ob in sc.objects:
        if ob.type != "MESH":
            objects.append({"name": ob.name, "type": ob.type})
            continue
        mw = ob.matrix_world
        me = ob.data
        mat = me.materials[0] if len(me.materials) else None
        objects.append(
            {
                "name": ob.name,
                "type": ob.type,
                "group": member.get(ob.name),
                "hidden": bool(ob.hide_render or ob.hide_get() or ob.hide_viewport),
                "shadow": bool(ob.visible_shadow),
                "matrix": [[round(c, 6) for c in row] for row in mw],
                "verts": [[round(c, 6) for c in (mw @ v.co)] for v in me.vertices],
                "faces": [list(p.vertices) for p in me.polygons],
                "material": mat.name if mat else None,
                "swatch": plain(mat.diffuse_color) if mat else None,
                "shader": principled(mat),
                "objectColor": plain(ob.color),
                "props": props(ob),
            }
        )
    with open(path, "rb") as fh:
        sha = hashlib.sha256(fh.read()).hexdigest()
    return {"path": path, "sha256": sha, "scene": sc.name, "props": props(sc), "groups": groups, "objects": objects}


def main():
    args = sys.argv[sys.argv.index("--") + 1 :]
    out, files = args[0], args[1:]
    records = [scene_record(p) for p in files]
    with open(out, "w", encoding="utf-8") as fh:
        json.dump(records, fh)
    print(f"[fivestar] extracted {len(records)} scenes -> {out}")


main()
