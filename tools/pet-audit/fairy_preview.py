"""Render the three native fairy poses together using the project's Blender material setup."""
import json
import sys
from pathlib import Path
import bpy
from mathutils import Vector, Matrix

sys.path.insert(0, str(Path(__file__).parent))
out = Path(sys.argv[sys.argv.index("--")+1])
sys.argv = [sys.argv[0], "--", "--dump", str(out/"dump.json"), "--out", str(out), "--poses", str(out/"clip.json")]
import anim_render as ar

scene, camera, ground = ar.setup_scene()
scene.render.resolution_x = 1440
scene.render.resolution_y = 720
scene.render.resolution_percentage = 100
scene.display.render_aa = "16"
scene.view_settings.exposure = 1.75
scene.display.shading.shadow_intensity = 0.24
scene.display.shading.show_object_outline = False
items = json.loads((out/"dump.json").read_text(encoding="utf8"))["species"]
poses = json.loads((out/"clip.json").read_text(encoding="utf8"))
stage = []
for i, pet in enumerate(items):
    objs = ar.build(scene, pet["variants"]["normal"]["parts"])
    pos = Matrix.Translation(((1-i)*4.45,0,0))
    stage.append((objs, poses[pet["id"]], pos))
target = Vector((0,0,2.16))
view = Vector((0,1,0.18)).normalized()
ar.R.place_camera(camera, ("ORTHO",target+view*24,ar.R.look_rot(-view,(0,0,1)),13.9))
frames=out/"motion"
frames.mkdir(exist_ok=True)
for frame in range(150):
    for objs, pose, pos in stage:
        for name, cf in zip(pose["names"],pose["frames"][frame]):
            objs[name][0].matrix_world = pos @ ar.pose_matrix(cf,[1,1,1])
    bpy.context.view_layer.update()
    scene.render.filepath=str(frames/f"{frame:03}.png")
    bpy.ops.render.render(write_still=True)
