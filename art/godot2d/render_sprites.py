"""Render top-down 2D hard-pixel sprite sets for Godot 4 from the built 3D rigs.

Run from the repo root:  python3 -I art/godot2d/render_sprites.py human|wolf|hawk [--out DIR]
Needs the 3D .blend files in art/<form>/out/. Rules come from docs/DESIGN.md section 1b (top-down, 64 px base,
hard pixel art, indexed color slots, footprint classes). All three forms are footprint `standard` (96 px frame).

Output in art/godot2d/<form>/:
  <form>_sheet.png      indexed PNG (index 0 = transparent). One row per clip+direction, one column per frame.
  <form>_palette.json   the color slots. A skin is a file that maps each slot name to a new color.
  <form>_frames.tres    Godot 4 SpriteFrames: animations named <clip>_<direction>.
  <form>.tscn           AnimatedSprite2D, nearest filter, offset so the node position is at the feet.
  <form>_meta.json      frame size, pixels per meter, clips, directions.
Directions: 8 (down, down_right, right, up_right, up, up_left, left, down_left). The 3 left-side ones are mirrors
of the right-side ones. 5 are rendered, 3 are mirrored.
"""
import json
import math
import os
import sys

import bpy
from mathutils import Vector
from PIL import Image, ImageFilter, ImageChops

FRAME = 96            # standard footprint frame (design doc: 64 to 96 px)
VF = 192              # virtual frame (px) used to measure every pose; the final crop is fitted to all poses
SS = 3                # render at 3x the virtual frame, then reduce
ELEV = math.radians(55)   # camera looks down at 55 degrees (top-down from above and in front)
FORMS = {
    # ppm: pixels per meter. ch: world height the camera centers on.
    "human": dict(blend="art/human/out/human.blend", ppm=50.0, ch=0.70),
    "wolf": dict(blend="art/wolf/out/wolf.blend", ppm=54.0, ch=0.30),
    "hawk": dict(blend="art/hawk/out/hawk.blend", ppm=104.0, ch=0.22),
}
# Palette slots: name -> sRGB hex. Slot 0 is transparent. 'outline' is slot 1.
PALETTES = {
    "wolf": {"outline": "#262030", "fur": "#99ADD9", "fur_shade": "#6477B0", "belly": "#F4F4FF", "eyes": "#F2B52E", "accent": "#F59CB0"},
    "hawk": {"outline": "#2A1E1A", "feather": "#D1752F", "feather_shade": "#9C4A22", "cream": "#FFECBC", "gold": "#FFCC38", "dark": "#5C3826"},
    "human": {"outline": "#1E1828", "skin": "#FFC79E", "skin_shade": "#E0A07C", "tunic": "#4D5F94", "tunic_shade": "#333F68",
              "cape": "#E0354A", "cape_shade": "#A82336", "steel": "#C9D2E0", "dark": "#3B3350", "gold": "#FFD04A"},
}
ALT = {  # a sample skin: same slots, new colors (proves the palette swap)
    "wolf": {"fur": "#E58A4A", "fur_shade": "#B25526", "belly": "#FFE6C4", "accent": "#7A3B2A"},
    "hawk": {"feather": "#7E8FB8", "feather_shade": "#566590", "dark": "#2C3558"},
    "human": {"tunic": "#4FB57A", "tunic_shade": "#348656", "cape": "#9A5AD6", "cape_shade": "#6E3AA0", "gold": "#FF9A3C"},
}
# clip: (frames, fps, loop)
CLIPS = {"idle": (4, 3, True), "walk": (6, 10, True), "run": (6, 12, True), "attack_basic": (6, 12, False),
         "hit": (3, 10, False), "death": (6, 8, False)}
# direction: (screen dx, dy, rendered?) ; mirror source for the left side
DIRS = {"down": (0, -1), "down_right": (1, -1), "right": (1, 0), "up_right": (1, 1), "up": (0, 1),
        "up_left": (-1, 1), "left": (-1, 0), "down_left": (-1, -1)}
MIRROR = {"up_left": "up_right", "left": "right", "down_left": "down_right"}
SAMPLES = int(os.environ.get("SAMPLES", "10"))

form = next(a for a in sys.argv[1:] if a in FORMS)
cfg = FORMS[form]
OUT = os.path.join("art", "godot2d", form)
for i, a in enumerate(sys.argv):
    if a == "--out":
        OUT = sys.argv[i + 1]
os.makedirs(OUT, exist_ok=True)


def hexrgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


slots = PALETTES[form]
names = list(slots)
cols = [hexrgb(slots[n]) for n in names]

bpy.ops.wm.open_mainfile(filepath=cfg["blend"])
scene = bpy.context.scene
for o in list(bpy.data.objects):
    if o.type in ("LIGHT", "CAMERA") or o.name.startswith("Plane"):
        bpy.data.objects.remove(o, do_unlink=True)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
parts = [arm] + [c for c in arm.children]

sun = bpy.data.lights.new("Sun", "SUN")
sun.energy = 1.25
sun.angle = math.radians(20)
so = bpy.data.objects.new("Sun", sun)
scene.collection.objects.link(so)
so.rotation_euler = (math.radians(40), math.radians(-25), math.radians(-20))   # light from upper left, front
w = bpy.data.worlds.new("W")
w.use_nodes = True
w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.8, 0.85, 1.0, 1)
w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.7
scene.world = w
scene.view_settings.view_transform = "Standard"

res = VF * SS
# pivot: the creature turns around the center of its rest footprint, so every direction stays centered
bb = [Vector(o.matrix_world @ Vector(c)) for o in arm.children if o.type == "MESH" for c in o.bound_box]
PIV = Vector(((min(v.x for v in bb) + max(v.x for v in bb)) / 2, (min(v.y for v in bb) + max(v.y for v in bb)) / 2, 0))
cam = bpy.data.cameras.new("TopDown")
cam.type = "ORTHO"
cam.ortho_scale = VF / cfg["ppm"]
co = bpy.data.objects.new("TopDown", cam)
scene.collection.objects.link(co)
tgt = Vector((PIV.x, PIV.y, cfg["ch"]))
fwd = Vector((0, math.cos(ELEV), -math.sin(ELEV)))      # camera looks north and down
co.location = tgt - fwd * 10
co.rotation_euler = fwd.to_track_quat("-Z", "Y").to_euler()
scene.camera = co
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = False
scene.render.film_transparent = True
scene.render.resolution_x = scene.render.resolution_y = res
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
# feet pixel: world origin projected on the frame (screen up = (0, sin e, cos e))
dot = -cfg["ch"] * math.cos(ELEV)
vorigin = (VF / 2, VF / 2 - dot * cfg["ppm"])      # feet pixel in the virtual frame


def to_pixel(im):
    """96 px RGBA crop -> hard edges, indexed to the palette, with a 1 px outline."""
    px = im.load()
    out = Image.new("P", (FRAME, FRAME), 0)
    op = out.load()
    mask = Image.new("L", (FRAME, FRAME), 0)
    mp = mask.load()
    for y in range(FRAME):
        for x in range(FRAME):
            r, g, b, a = px[x, y]
            if a < 128:
                continue
            r, g, b = (min(255, int(c * 255 / a)) for c in (r, g, b)) if a < 255 else (r, g, b)
            best, bi = 1e9, 1
            for i, (cr, cg, cb) in enumerate(cols):
                if i == 0:
                    continue                       # the outline slot is only used for the outline and dark detail
                d = (r - cr) ** 2 * 0.9 + (g - cg) ** 2 + (b - cb) ** 2 * 0.8
                if d < best:
                    best, bi = d, i
            op[x, y] = bi + 1   # PNG index = slot position + 1 (0 is transparent)
            mp[x, y] = 255
    grown = mask.filter(ImageFilter.MaxFilter(3))
    ring = ImageChops.subtract(grown, mask).load()
    for y in range(FRAME):
        for x in range(FRAME):
            if ring[x, y] > 0:
                op[x, y] = 1
    return out


actions = [n for n in CLIPS if n in bpy.data.actions]
frames_total = max(CLIPS[n][0] for n in actions)
rows = [(n, d) for n in actions for d in DIRS]
sheet = Image.new("P", (FRAME * frames_total, FRAME * len(rows)), 0)
pal = [0, 0, 0]
for (r, g, b) in cols:
    pal += [r, g, b]
sheet.putpalette(pal + [0] * (768 - len(pal)))
tmp = f"/tmp/sprites_td_{form}.png"
rendered = {}
for name in actions:
    act = bpy.data.actions[name]
    f0, f1 = act.frame_range
    n, fps, loop = CLIPS[name]
    arm.animation_data.action = act
    for pb in arm.pose.bones:
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = (0, 0, 0)
        pb.location = (0, 0, 0)
    for d, (dx, dy) in DIRS.items():
        if d in MIRROR:
            continue
        th = math.atan2(-dx, dy)
        arm.rotation_euler = (0, 0, th)
        c_, s_ = math.cos(th), math.sin(th)
        base_loc = Vector((PIV.x - (c_ * PIV.x - s_ * PIV.y), PIV.y - (s_ * PIV.x + c_ * PIV.y), 0))   # keep the pivot fixed
        for c in range(n):
            u = c / n if loop else c / (n - 1)
            scene.frame_set(int(round(f0 + (f1 - f0) * u)))
            # Sprites stay in place (the game moves the node): cancel the clip's root travel.
            arm.location = base_loc
            bpy.context.view_layer.update()
            if name == "death":
                # a falling body is re-centered on the footprint, so it stays inside the frame
                dg = bpy.context.evaluated_depsgraph_get()
                pts = []
                for o in arm.children:
                    if o.type == "MESH":
                        eo = o.evaluated_get(dg)
                        me = eo.to_mesh()
                        pts += [eo.matrix_world @ v.co for v in me.vertices]
                        eo.to_mesh_clear()
                cxy = Vector(((min(p.x for p in pts) + max(p.x for p in pts)) / 2, (min(p.y for p in pts) + max(p.y for p in pts)) / 2, 0))
                arm.location = base_loc - (cxy - PIV)
            else:
                rb = arm.pose.bones["root"]
                dl = rb.head - rb.bone.head_local
                wd = arm.matrix_world.to_3x3() @ dl
                arm.location = base_loc - Vector((wd.x, wd.y, 0))
            scene.render.filepath = tmp
            bpy.ops.render.render(write_still=True)
            rendered[(name, d, c)] = Image.open(tmp).convert("RGBA").resize((VF, VF), Image.BOX)
    for d, src in MIRROR.items():
        for c in range(n):
            rendered[(name, d, c)] = rendered[(name, src, c)].transpose(Image.FLIP_LEFT_RIGHT)
    print("clip", name)
# one crop for every frame of the form, so nothing is cut off and nothing jitters
xs0, xs1, ys0, ys1 = VF, 0, VF, 0
for im in rendered.values():
    bb_ = im.split()[3].point(lambda v: 255 if v >= 128 else 0).getbbox()
    if bb_:
        xs0, ys0, xs1, ys1 = min(xs0, bb_[0]), min(ys0, bb_[1]), max(xs1, bb_[2]), max(ys1, bb_[3])
half = max(vorigin[0] - xs0, xs1 - vorigin[0])
E = max(FRAME, 2 * half + 8, (ys1 - ys0) + 8)                  # window size in virtual pixels
cx0, cy0 = vorigin[0] - E / 2, (ys0 + ys1) / 2 - E / 2
box = (round(cx0), round(cy0), round(cx0 + E), round(cy0 + E))
EFF_PPM = cfg["ppm"] * FRAME / E
origin = ((vorigin[0] - box[0]) * FRAME / E, (vorigin[1] - box[1]) * FRAME / E)
print("fit", form, "window", E, "effective ppm", round(EFF_PPM, 1))
for (name, d, c), im in list(rendered.items()):
    rendered[(name, d, c)] = to_pixel(im.crop(box).resize((FRAME, FRAME), Image.BOX))
for ri, (name, d) in enumerate(rows):
    for c in range(CLIPS[name][0]):
        sheet.paste(rendered[(name, d, c)], (c * FRAME, ri * FRAME))
sheet.info["transparency"] = 0
sheet.save(os.path.join(OUT, f"{form}_sheet.png"), transparency=0)

# palette and Godot files
json.dump({"form": form, "slots": slots, "note": "A skin is a file with the same slot names and new colors. Slot order is the PNG palette order (index 0 is transparent).",
           "sample_skin": {"name": "alt", "slots": {**slots, **ALT[form]}}},
          open(os.path.join(OUT, f"{form}_palette.json"), "w"), indent=2)
sub, anims = [], []
for ri, (name, d) in enumerate(rows):
    n, fps, loop = CLIPS[name]
    frs = []
    for c in range(n):
        sid = f"A_{name}_{d}_{c}"
        sub.append(f'[sub_resource type="AtlasTexture" id="{sid}"]\natlas = ExtResource("1")\nregion = Rect2({c * FRAME}, {ri * FRAME}, {FRAME}, {FRAME})\n')
        frs.append('{\n"duration": 1.0,\n"texture": SubResource("%s")\n}' % sid)
    anims.append('{\n"frames": [%s],\n"loop": %s,\n"name": &"%s_%s",\n"speed": %.1f\n}' % (",\n".join(frs), "true" if loop else "false", name, d, fps))
tres = (f'[gd_resource type="SpriteFrames" load_steps={2 + len(sub)} format=3]\n\n'
        f'[ext_resource type="Texture2D" path="res://sprites/{form}/{form}_sheet.png" id="1"]\n\n' + "\n".join(sub) +
        "\n[resource]\nanimations = [" + ", ".join(anims) + "]\n")
open(os.path.join(OUT, f"{form}_frames.tres"), "w").write(tres)
off = (FRAME / 2 - origin[0], FRAME / 2 - origin[1])
open(os.path.join(OUT, f"{form}.tscn"), "w").write(
    f'[gd_scene load_steps=2 format=3]\n\n[ext_resource type="SpriteFrames" path="res://sprites/{form}/{form}_frames.tres" id="1"]\n\n'
    f'[node name="{form.capitalize()}" type="AnimatedSprite2D"]\ntexture_filter = 1\nsprite_frames = ExtResource("1")\n'
    f'animation = &"idle_down"\nautoplay = "idle_down"\noffset = Vector2({off[0]:.1f}, {off[1]:.1f})\n')
json.dump({"form": form, "view": "top-down", "camera_elevation_deg": 55, "footprint": "standard", "frame_px": [FRAME, FRAME],
           "pixels_per_meter": EFF_PPM, "origin_px": list(origin), "directions": list(DIRS), "mirrored": MIRROR,
           "colors": len(slots), "clips": {n: {"frames": CLIPS[n][0], "fps": CLIPS[n][1], "loop": CLIPS[n][2]} for n in actions}},
          open(os.path.join(OUT, f"{form}_meta.json"), "w"), indent=2)
print("done", form, sheet.size)
