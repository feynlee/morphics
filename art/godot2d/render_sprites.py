"""Render 2D side-view sprite sheets for Godot from the built 3D rigs.

Run from the repo root:  python3 -I art/godot2d/render_sprites.py human|wolf|hawk [--out DIR]
Reads art/<form>/out/<form>.blend (made by the 3D build scripts). Writes, to art/godot2d/<form>/:
  <form>_sheet.png   one row per clip, one column per frame, transparent, dark outline
  <form>_frames.tres Godot 4 SpriteFrames
  <form>.tscn        AnimatedSprite2D scene, origin at the creature's feet
  <form>_meta.json   frame size, fps, pixels per meter, origin
Creatures face RIGHT. Use flip_h for left.
"""
import json
import math
import os
import sys

import bpy
from mathutils import Vector
from PIL import Image, ImageFilter, ImageChops

FORMS = {
    # blend, armature, frame px (w, h), meters per frame width, camera world center (y, z), clips
    "human": dict(blend="art/human/out/human.blend", frame=(512, 384), width_m=3.2, cy=-0.5, floor=0.10),
    "wolf": dict(blend="art/wolf/out/wolf.blend", frame=(384, 320), width_m=2.4, cy=0.15, floor=0.12),
    "hawk": dict(blend="art/hawk/out/hawk.blend", frame=(384, 384), width_m=2.0, cy=0.0, floor=0.08),
}
# clip: (frames in sprite sheet, fps, loop)
CLIPS = {
    "idle": (12, 4, True), "walk": (12, 10, True), "run": (8, 12, True), "fly": (8, 12, True), "glide": (8, 4, True),
    "jump": (12, 10, False), "attack_basic": (9, 12, False), "hit": (6, 10, False), "death": (14, 9, False),
}
OUTLINE = (38, 28, 48, 255)
SAMPLES = int(os.environ.get("SAMPLES", "24"))

form = sys.argv[sys.argv.index("--form") + 1] if "--form" in sys.argv else next(a for a in sys.argv[1:] if a in FORMS)
cfg = FORMS[form]
OUT = os.path.join("art", "godot2d", form)
for i, a in enumerate(sys.argv):
    if a == "--out":
        OUT = sys.argv[i + 1]
os.makedirs(OUT, exist_ok=True)

bpy.ops.wm.open_mainfile(filepath=cfg["blend"])
scene = bpy.context.scene
for o in list(bpy.data.objects):
    if o.type in ("LIGHT", "CAMERA") or o.name.startswith("Plane"):
        bpy.data.objects.remove(o, do_unlink=True)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")

# light from the camera side, soft sky fill
sun = bpy.data.lights.new("Sun", "SUN")
sun.energy = 3.6
sun.color = (1.0, 0.96, 0.88)
sun.angle = math.radians(25)
so = bpy.data.objects.new("Sun", sun)
scene.collection.objects.link(so)
so.rotation_euler = (math.radians(8), math.radians(52), 0)
w = bpy.data.worlds.new("W")
w.use_nodes = True
w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.75, 0.85, 1.0, 1)
w.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0
scene.world = w
scene.view_settings.view_transform = "Standard"

fw, fh = cfg["frame"]
width_m = cfg["width_m"]
height_m = width_m * fh / fw
cam = bpy.data.cameras.new("Side")
cam.type = "ORTHO"
cam.ortho_scale = width_m
co = bpy.data.objects.new("Side", cam)
scene.collection.objects.link(co)
zc = height_m / 2 - cfg["floor"]   # feet sit `floor` meters above the frame bottom
co.location = (10.0, cfg["cy"], zc)
co.rotation_euler = (math.radians(90), 0, math.radians(90))
scene.camera = co
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.render.film_transparent = True
scene.render.resolution_x, scene.render.resolution_y = fw, fh
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
ppm = fw / width_m
origin = (fw / 2 - cfg["cy"] * ppm, fh / 2 + (zc - 0.0) * ppm)   # pixel of world (y=0, z=0) in a frame


def outline(im):
    a = im.split()[3]
    grown = a.filter(ImageFilter.MaxFilter(7))
    ring = ImageChops.subtract(grown, a)
    base = Image.new("RGBA", im.size, OUTLINE)
    base.putalpha(ring)
    return Image.alpha_composite(base, im)


actions = [n for n in CLIPS if n in bpy.data.actions]
cols = max(CLIPS[n][0] for n in actions)
sheet = Image.new("RGBA", (fw * cols, fh * len(actions)), (0, 0, 0, 0))
tmp = os.path.join("/tmp", f"sprites_{form}.png")
for r, name in enumerate(actions):
    act = bpy.data.actions[name]
    f0, f1 = act.frame_range
    n, fps, loop = CLIPS[name]
    arm.animation_data.action = act
    for pb in arm.pose.bones:   # channels a clip does not key must start from rest
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = (0, 0, 0)
        pb.location = (0, 0, 0)
    for c in range(n):
        u = c / n if loop else c / (n - 1)
        scene.frame_set(int(round(f0 + (f1 - f0) * u)))
        scene.render.filepath = tmp
        bpy.ops.render.render(write_still=True)
        im = outline(Image.open(tmp).convert("RGBA"))
        sheet.paste(im, (c * fw, r * fh))
    print("clip", name, n)
sheet.save(os.path.join(OUT, f"{form}_sheet.png"))

# ---- Godot resources
lines = []
ids = []
sub = []
for r, name in enumerate(actions):
    n = CLIPS[name][0]
    for c in range(n):
        sid = f"A_{name}_{c}"
        sub.append(f'[sub_resource type="AtlasTexture" id="{sid}"]\natlas = ExtResource("1")\nregion = Rect2({c * fw}, {r * fh}, {fw}, {fh})\n')
anims = []
for name in actions:
    n, fps, loop = CLIPS[name]
    frs = ",\n".join('{\n"duration": 1.0,\n"texture": SubResource("A_%s_%d")\n}' % (name, c) for c in range(n))
    anims.append('{\n"frames": [%s],\n"loop": %s,\n"name": &"%s",\n"speed": %.1f\n}' % (frs, "true" if loop else "false", name, fps))
tres = (f'[gd_resource type="SpriteFrames" load_steps={2 + len(sub)} format=3]\n\n'
        f'[ext_resource type="Texture2D" path="res://sprites/{form}/{form}_sheet.png" id="1"]\n\n' + "\n".join(sub) +
        "\n[resource]\nanimations = [" + ", ".join(anims) + "]\n")
open(os.path.join(OUT, f"{form}_frames.tres"), "w").write(tres)
off = (fw / 2 - origin[0], fh / 2 - origin[1])
tscn = (f'[gd_scene load_steps=2 format=3]\n\n[ext_resource type="SpriteFrames" path="res://sprites/{form}/{form}_frames.tres" id="1"]\n\n'
        f'[node name="{form.capitalize()}" type="AnimatedSprite2D"]\nsprite_frames = ExtResource("1")\nanimation = &"idle"\n'
        f'autoplay = "idle"\noffset = Vector2({off[0]:.1f}, {off[1]:.1f})\n')
open(os.path.join(OUT, f"{form}.tscn"), "w").write(tscn)
json.dump({"form": form, "frame_px": [fw, fh], "pixels_per_meter": ppm, "origin_px": list(origin), "facing": "right",
           "clips": {n: {"frames": CLIPS[n][0], "fps": CLIPS[n][1], "loop": CLIPS[n][2]} for n in actions}},
          open(os.path.join(OUT, f"{form}_meta.json"), "w"), indent=2)
print("done", form, sheet.size)
