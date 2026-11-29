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
import numpy as np
from mathutils import Vector
from PIL import Image, ImageFilter, ImageChops

FRAMES = {"human": (int(os.environ.get("HUMAN_W", "64")), 128, "tall"), "wolf": (96, 96, "standard"), "hawk": (96, 96, "standard")}   # w, h, footprint class (design doc 1b)
VF = 192              # virtual frame (px) used to measure every pose; the final crop is fitted to all poses
SS = 2                # render at 2x the virtual frame, then reduce with class voting
ELEV = math.radians(float(os.environ.get("ELEV", "30" if "human" in sys.argv else "45")))   # camera looks down at 45 degrees: faces, beaks and chins stay visible
FORMS = {
    # ppm: pixels per meter. ch: world height the camera centers on.
    "human": dict(blend="art/human/out/human.blend", ppm=50.0, ch=0.70),
    "wolf": dict(blend="art/wolf/out/wolf.blend", ppm=54.0, ch=0.30),
    "hawk": dict(blend="art/hawk/out/hawk.blend", ppm=104.0, ch=0.22),
}
# Palette slots: name -> sRGB hex. Slot 0 is transparent. 'outline' is slot 1.
PALETTES = {
    "wolf": {"outline": "#262030", "fur": "#99ADD9", "fur_shade": "#6477B0", "belly": "#F4F4FF", "eyes": "#F2B52E", "accent": "#F59CB0"},
    "hawk": {"outline": "#2A1E1A", "feather": "#D1752F", "feather_shade": "#9C4A22", "cream": "#FFECBC", "cream_shade": "#D9C08A", "gold": "#FFCC38", "dark": "#5C3826"},
    "human": {"outline": "#1E1828", "skin": "#FFC79E", "skin_shade": "#E0A07C", "tunic": "#4D5F94", "tunic_shade": "#333F68",
              "cape": "#E0354A", "cape_shade": "#A82336", "steel": "#C9D2E0", "steel_shade": "#8E9BB5", "dark": "#3B3350", "gold": "#FFD04A", "boots": "#7A5236"},
}
# Flat two-tone shading: a palette slot -> the slot used where the surface faces away from the light.
SHADE = {
    "wolf": {"fur": "fur_shade", "belly": "fur", "accent": "fur_shade"},
    "hawk": {"feather": "feather_shade", "cream": "cream_shade"},
    "human": {"skin": "skin_shade", "tunic": "tunic_shade", "cape": "cape_shade", "steel": "steel_shade", "gold": "skin_shade", "boots": "dark"},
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
FW, FH, FOOT = FRAMES[form]
ASP = FW / FH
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
sun.angle = math.radians(20)
so = bpy.data.objects.new("Sun", sun)
scene.collection.objects.link(so)
so.rotation_euler = (math.radians(40), math.radians(-25), math.radians(-20))   # light from upper left, front
w = bpy.data.worlds.new("W")
w.use_nodes = True
w.node_tree.nodes["Background"].inputs["Color"].default_value = (1, 1, 1, 1)
scene.world = w
scene.view_settings.view_transform = "Standard"
white = bpy.data.materials.new("ShadeWhite")
white.use_nodes = True
white.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.8, 0.8, 0.8, 1)
white.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0


def set_pass(kind):
    """albedo: even ambient light, real materials.  shade: white clay with the sun, for the two-tone split."""
    if kind == "albedo":
        sun.energy = 0.0
        w.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0
        bpy.context.view_layer.material_override = None
    else:
        sun.energy = 3.0
        w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.35
        bpy.context.view_layer.material_override = white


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


CLASS = list(names)                                    # classes found in the albedo pass; dark details (eyes, nose) use the outline slot
CCOL = np.array([hexrgb(slots[n]) for n in CLASS], dtype=np.float32)
SHADE_IDX = {CLASS.index(k): CLASS.index(v) for k, v in SHADE[form].items()}
# Small features (eyes, nose, beak tip) get extra weight in the vote so they do not vanish when the render shrinks to the art grid.
FEATURE = {"wolf": ["eyes", "outline"], "hawk": ["gold", "dark", "outline"], "human": ["outline", "gold", "skin_shade"]}
FEATW = 3.6
LUMW = np.array([0.30, 0.59, 0.11], dtype=np.float32)


def arr(path):
    return np.asarray(Image.open(path).convert("RGBA"), dtype=np.float32) / 255.0


def to_pixel(alb, shd, thr):
    """alb, shd: float RGBA arrays already cropped to the window (hi-res).  Returns a FW x FH indexed image.
    Every pixel gets one class by majority vote over the hi-res pixels under it, then one of two tones."""
    a = alb[..., 3]
    rgb = np.where(a[..., None] > 0.01, alb[..., :3] / np.maximum(a[..., None], 1e-3), 0) * 255
    d = ((rgb[:, :, None, :] - CCOL[None, None]) ** 2 * np.array([0.9, 1.0, 0.8])).sum(-1)
    cls = d.argmin(-1)
    lum = (shd[..., :3] * LUMW).sum(-1) / np.maximum(shd[..., 3], 1e-3)
    dark = lum < thr
    hi = alb.shape[0]
    def down(m):
        return np.asarray(Image.fromarray((m * 255).astype(np.uint8)).resize((FW, FH), Image.BOX), dtype=np.float32)
    cov = down(a > 0.5)
    votes = np.stack([down((cls == k) & (a > 0.5)) * (FEATW if CLASS[k] in FEATURE[form] else 1.0) for k in range(len(CLASS))])
    # inner contour lines: sharp light changes on the clay pass mark where one body part overlaps another
    gx = np.abs(np.diff(lum, axis=1, prepend=lum[:, :1]))
    gy = np.abs(np.diff(lum, axis=0, prepend=lum[:1]))
    edge = ((np.maximum(gx, gy) > 0.22 * thr / 0.72) & (a > 0.5))
    ed = down(edge) > 0.30
    lab = votes.argmax(0)
    dk = down(dark & (a > 0.5)) > 0.5 * np.maximum(cov, 1e-3)
    alpha = cov >= 128                                         # more than half of the pixel is covered
    labim = Image.fromarray(lab.astype(np.uint8)).filter(ImageFilter.ModeFilter(3))
    lab = np.asarray(labim)
    keep = (votes[CLASS.index("outline")] / FEATW > 0.30) & alpha & np.isin(lab, [CLASS.index(c) for c in CLASS if c.startswith("skin")])      # thin dark details on skin (mouth, pupils) must survive the smoothing
    dkim = Image.fromarray((dk * 255).astype(np.uint8)).filter(ImageFilter.ModeFilter(3))
    dk = np.asarray(dkim) > 127
    out = np.zeros((FH, FW), dtype=np.uint8)
    for y in range(FH):
        for x in range(FW):
            if not alpha[y, x]:
                continue
            k = int(lab[y, x])
            if keep[y, x]:
                k = CLASS.index("outline")
            if (dk[y, x] or ed[y, x]) and k in SHADE_IDX:
                k = SHADE_IDX[k]
            out[y, x] = names.index(CLASS[k]) + 1                  # PNG index = slot position + 1 (0 is transparent)
    mask = Image.fromarray((alpha * 255).astype(np.uint8))
    ring = np.asarray(ImageChops.subtract(mask.filter(ImageFilter.MaxFilter(3)), mask))
    out[ring > 0] = 1                                              # 1 px outline in the outline slot
    return Image.fromarray(out, "P")


actions = [n for n in CLIPS if n in bpy.data.actions]
frames_total = max(CLIPS[n][0] for n in actions)
rows = [(n, d) for n in actions for d in DIRS]
sheet = Image.new("P", (FW * frames_total, FH * len(rows)), 0)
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
            pair = []
            for kind in ("albedo", "shade"):
                set_pass(kind)
                scene.cycles.samples = SAMPLES if kind == "shade" else max(4, SAMPLES // 2)
                scene.render.filepath = tmp
                bpy.ops.render.render(write_still=True)
                pair.append(arr(tmp))
            rendered[(name, d, c)] = tuple(pair)
            if os.environ.get('DUMP') and name == 'idle' and d == 'down' and c == 0:
                Image.fromarray((pair[0] * 255).astype(np.uint8)).save('/tmp/claude-0/alb.png'); Image.fromarray((pair[1] * 255).astype(np.uint8)).save('/tmp/claude-0/shd.png')
    for d, src in MIRROR.items():
        for c in range(n):
            rendered[(name, d, c)] = tuple(x[:, ::-1].copy() for x in rendered[(name, src, c)])
    print("clip", name)
# one crop for every frame of the form, so nothing is cut off and nothing jitters
def fit_group(keys):
    """crop windows for a group of frames: ({direction: box}, window width, window height).
    Each direction is centered on its own body, so a pose that leans or reaches does not push the scale down for the others."""
    ext, ys0, ys1 = {}, VF, 0
    for k in keys:
        ys, xs = np.nonzero(rendered[k][0][..., 3] >= 0.5)
        if len(xs):
            lo, hi = ext.get(k[1], (VF, 0))
            ext[k[1]] = (min(lo, xs.min() / SS), max(hi, xs.max() / SS + 1))
            ys0, ys1 = min(ys0, ys.min() / SS), max(ys1, ys.max() / SS + 1)
    EH = max(max(hi - lo for lo, hi in ext.values()) / ASP + 8 / ASP, (ys1 - ys0) + 8)   # window height (virtual px)
    E = EH * ASP
    cy0 = (ys0 + ys1) / 2 - EH / 2
    boxes = {}
    for d, (lo, hi) in ext.items():
        cx0 = (lo + hi) / 2 - E / 2
        boxes[d] = (round(cx0), round(cy0), round(cx0 + E), round(cy0 + EH))
    return boxes, E, EH


# One crop (one scale) for every frame, so nothing is cut off and nothing jitters. A tall form's lying death pose is
# wider than the 64 px frame at the walking scale, so death gets its own, smaller scale.
GROUP = {k: ("death" if k[0] == "death" and FOOT == "tall" else "main") for k in rendered}
FITS = {g: fit_group([k for k in rendered if GROUP[k] == g]) for g in set(GROUP.values())}
box, E, EH = FITS["main"][0]["down"], FITS["main"][1], FITS["main"][2]
EFF_PPM = cfg["ppm"] * FH / EH
origin = (FW / 2, (vorigin[1] - box[1]) * FH / EH)   # the body is centered in the frame for every direction
print("fit", form, {g: round(cfg["ppm"] * FH / f[2], 1) for g, f in FITS.items()}, "ppm")
# the two-tone threshold: a surface is "in shade" when it is darker than 72% of the lit level, same for every frame
lits = np.concatenate([(sh[..., :3] * LUMW).sum(-1)[sh[..., 3] > 0.99][::37] for _, sh in rendered.values()])
THR = 0.72 * float(np.percentile(lits, 90))
PADN = VF * SS


def crop(a, box):
    a = np.pad(a, ((PADN, PADN), (PADN, PADN), (0, 0)))
    return a[PADN + box[1] * SS:PADN + box[3] * SS, PADN + box[0] * SS:PADN + box[2] * SS]


for key, (alb, shd) in list(rendered.items()):
    bx = FITS[GROUP[key]][0][key[1]]
    rendered[key] = to_pixel(crop(alb, bx), crop(shd, bx), THR)
for ri, (name, d) in enumerate(rows):
    for c in range(CLIPS[name][0]):
        sheet.paste(rendered[(name, d, c)], (c * FW, ri * FH))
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
        sub.append(f'[sub_resource type="AtlasTexture" id="{sid}"]\natlas = ExtResource("1")\nregion = Rect2({c * FW}, {ri * FH}, {FW}, {FH})\n')
        frs.append('{\n"duration": 1.0,\n"texture": SubResource("%s")\n}' % sid)
    anims.append('{\n"frames": [%s],\n"loop": %s,\n"name": &"%s_%s",\n"speed": %.1f\n}' % (",\n".join(frs), "true" if loop else "false", name, d, fps))
tres = (f'[gd_resource type="SpriteFrames" load_steps={2 + len(sub)} format=3]\n\n'
        f'[ext_resource type="Texture2D" path="res://sprites/{form}/{form}_sheet.png" id="1"]\n\n' + "\n".join(sub) +
        "\n[resource]\nanimations = [" + ", ".join(anims) + "]\n")
open(os.path.join(OUT, f"{form}_frames.tres"), "w").write(tres)
off = (FW / 2 - origin[0], FH / 2 - origin[1])
open(os.path.join(OUT, f"{form}.tscn"), "w").write(
    f'[gd_scene load_steps=2 format=3]\n\n[ext_resource type="SpriteFrames" path="res://sprites/{form}/{form}_frames.tres" id="1"]\n\n'
    f'[node name="{form.capitalize()}" type="AnimatedSprite2D"]\ntexture_filter = 1\nsprite_frames = ExtResource("1")\n'
    f'animation = &"idle_down"\nautoplay = "idle_down"\noffset = Vector2({off[0]:.1f}, {off[1]:.1f})\n')
json.dump({"form": form, "view": "top-down", "camera_elevation_deg": round(math.degrees(ELEV)), "footprint": FOOT, "frame_px": [FW, FH],
           "pixels_per_meter": EFF_PPM, "origin_px": list(origin), "directions": list(DIRS), "mirrored": MIRROR,
           "death_pixels_per_meter": cfg["ppm"] * FH / FITS["death"][2] if "death" in FITS else None, "colors": len(slots), "art_pixel_scale": 1, "style": "flat two-tone, 1 px outline", "clips": {n: {"frames": CLIPS[n][0], "fps": CLIPS[n][1], "loop": CLIPS[n][2]} for n in actions}},
          open(os.path.join(OUT, f"{form}_meta.json"), "w"), indent=2)
print("done", form, sheet.size)
