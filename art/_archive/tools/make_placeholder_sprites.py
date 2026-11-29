#!/usr/bin/env python3
"""Draw placeholder sprite sheets for the M1 battle scene.

The real sheets (art/godot2d on PR #1) are Git LFS files. They cannot be fetched
in the build container. This script reads each form's `<form>_frames.tres`,
finds every frame region, and draws a simple hard-pixel figure there.
The frame layout stays the same, so the real sheets can replace these files.

The sheets go to sprites/_placeholder/. They are fallbacks. Copy one to
sprites/<form>/<form>_sheet.png only when the real sheet is missing.

Run from the repo root: python3 -I tools/make_placeholder_sprites.py
"""
import json
import math
import os
import re

from PIL import Image, ImageDraw

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
DIRS = {
    "down": (0, 1), "down_right": (1, 1), "right": (1, 0), "up_right": (1, -1),
    "up": (0, -1), "up_left": (-1, -1), "left": (-1, 0), "down_left": (-1, 1),
}
FRAMES = {"idle": 4, "walk": 6, "run": 6, "attack_basic": 6, "hit": 3, "death": 6}


def hexc(s):
    s = s.lstrip("#")
    return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


def unit(d):
    x, y = DIRS[d]
    n = math.hypot(x, y)
    return x / n, y / n


def ground(d, k):
    """Project a facing vector to screen space (top-down view, squashed in y)."""
    ux, uy = unit(d)
    return ux * k, uy * k * 0.6


def circle(dr, c, r, fill, line):
    dr.ellipse([c[0] - r, c[1] - r, c[0] + r, c[1] + r], fill=fill, outline=line)


def phase(clip, f):
    n = FRAMES[clip]
    return math.sin(2 * math.pi * f / n)


def draw_human(dr, feet, d, clip, f, pal):
    ol, skin, sh = pal["outline"], pal["skin"], pal["skin_shade"]
    tun, tsh, cape, steel = pal["tunic"], pal["tunic_shade"], pal["cape"], pal["steel"]
    fx, fy = feet
    ux, uy = unit(d)
    ph = phase(clip, f)
    bob = 1 if (clip == "idle" and f % 2) else 0
    lean = 0
    if clip == "hit":
        lean = -3 * (1 if f < 2 else 0)
    dr.ellipse([fx - 13, fy - 5, fx + 13, fy + 5], fill=(0, 0, 0, 90))
    if clip == "death":
        t = f / 5
        w = 8 + 22 * t
        h = 54 - 40 * t
        top = fy - h
        dr.rectangle([fx - w, top, fx + w, fy - 2], fill=tun, outline=ol)
        circle(dr, (fx + 14 * t * (1 if ux >= 0 else -1), top - 6 * (1 - t) + 4 * t), 8, skin, ol)
        return
    swing = ph * 5 if clip in ("walk", "run") else 0
    for s in (-1, 1):
        ly = fy - 24 + (swing * s)
        dr.rectangle([fx + s * 5 - 3, ly, fx + s * 5 + 3, fy - 1 + (swing * s) * 0.4], fill=pal["dark"], outline=ol)
    ty = fy - 56 + bob
    if uy < 0:
        dr.rectangle([fx - 12, ty, fx + 12, ty + 32], fill=cape, outline=ol)
    dr.rectangle([fx - 10 + lean, ty, fx + 10 + lean, ty + 30], fill=tun, outline=ol)
    dr.rectangle([fx - 10 + lean, ty + 22, fx + 10 + lean, ty + 26], fill=tsh)
    for s in (-1, 1):
        ax, ay = fx + s * 13 + lean, ty + 4
        hx, hy = ax, ay + 18 - (swing * s) * 0.5
        if clip == "attack_basic":
            k = 1 if 1 <= f <= 3 else 0.3
            hx, hy = ax + ux * 20 * k * (1 if s == 1 else 0.4), ay + 8 + uy * 10 * k
        dr.line([ax, ay, hx, hy], fill=skin, width=4)
        circle(dr, (hx, hy), 2, skin, ol)
    if clip == "attack_basic" and 1 <= f <= 3:
        sx = fx + 13 + ux * 18
        sy = ty + 12 + uy * 9
        dr.line([sx, sy, sx + ux * 14, sy + uy * 7 - 12], fill=steel, width=3)
    hy = ty - 10 + bob
    circle(dr, (fx + lean, hy), 9, skin, ol)
    if uy >= 0:
        for s in (-1, 1):
            dr.point((fx + lean + s * 3 + ux * 3, hy + 1), fill=pal["dark"])
            dr.point((fx + lean + s * 3 + ux * 3, hy), fill=pal["dark"])
    else:
        dr.pieslice([fx + lean - 9, hy - 9, fx + lean + 9, hy + 9], 180, 360, fill=pal["dark"], outline=ol)
    if clip == "hit" and f < 2:
        dr.rectangle([fx - 10, ty, fx + 10, ty + 30], fill=(255, 255, 255, 140))


def draw_beast(dr, feet, d, clip, f, pal, kind):
    ol = pal["outline"]
    main = pal["fur"] if kind == "wolf" else pal["feather"]
    shade = pal["fur_shade"] if kind == "wolf" else pal["feather_shade"]
    light = pal["belly"] if kind == "wolf" else pal["cream"]
    eye = pal["eyes"] if kind == "wolf" else pal["gold"]
    fx, fy = feet
    ux, uy = unit(d)
    ph = phase(clip, f)
    dr.ellipse([fx - 20, fy - 6, fx + 20, fy + 6], fill=(0, 0, 0, 90))
    if clip == "death":
        t = f / 5
        circle(dr, (fx - 8, fy - 6), 11, shade, ol)
        circle(dr, (fx + 8, fy - 6), 9, main, ol)
        circle(dr, (fx + 18, fy - 4 - 4 * (1 - t)), 6, main, ol)
        return
    lunge = 0
    if clip == "attack_basic":
        lunge = 8 if 1 <= f <= 3 else 0
    bob = 1 if (clip == "idle" and f % 2) else 0
    c = (fx + ux * lunge, fy - 16 + bob + uy * lunge * 0.6)
    gx, gy = ground(d, 11)
    swing = ph * 3 if clip in ("walk", "run") else 0
    legs = [(1, 1), (-1, 1), (1, -1), (-1, -1)]
    for i, (a, b) in enumerate(legs):
        sgn = 1 if i % 2 == 0 else -1
        lx = c[0] + gx * a * 0.9 + (-uy) * b * 6
        ly = c[1] + gy * a * 0.9 + (ux) * b * 3 + 9 + swing * sgn * 0.5
        dr.rectangle([lx - 2, ly - 4, lx + 2, ly + 5], fill=shade, outline=ol)
    hx, hy = ground(d, 12)
    rump = (c[0] - hx, c[1] - hy)
    chest = (c[0] + hx, c[1] + hy)
    tail_dir = (-hx * 0.8, -hy * 0.8 - 8 - (3 if clip == "idle" and f % 2 else 0))
    if kind == "wolf":
        dr.line([rump[0], rump[1], rump[0] + tail_dir[0], rump[1] + tail_dir[1]], fill=shade, width=4)
    circle(dr, rump, 9, shade, ol)
    circle(dr, chest, 10, main, ol)
    circle(dr, (c[0], c[1] + 3), 6, light, None)
    if kind == "hawk":
        wx, wy = -uy * 14, ux * 7
        flap = 4 if clip in ("walk", "run") and f % 2 else 0
        for s in (-1, 1):
            dr.polygon([(c[0], c[1] - 3), (c[0] + s * 16 + wx * s * 0.2, c[1] + 2 + wy * s * 0.2 - flap), (c[0] + s * 8, c[1] + 9)], fill=main, outline=ol)
    head = (chest[0] + ux * 8, chest[1] + uy * 5 - 6)
    circle(dr, head, 7, main, ol)
    sx, sy = head[0] + ux * 6, head[1] + uy * 3 + 1
    if kind == "wolf":
        circle(dr, (sx, sy), 3, light, ol)
        dr.polygon([(head[0] - 5, head[1] - 4), (head[0] - 3, head[1] - 11), (head[0] - 1, head[1] - 5)], fill=shade, outline=ol)
        dr.polygon([(head[0] + 5, head[1] - 4), (head[0] + 3, head[1] - 11), (head[0] + 1, head[1] - 5)], fill=shade, outline=ol)
    else:
        dr.polygon([(sx - 2, sy - 2), (sx + ux * 5, sy + uy * 3 + 2), (sx + 2, sy + 2)], fill=eye, outline=ol)
    if uy >= 0:
        dr.point((head[0] - 3 + ux * 2, head[1] - 1), fill=eye)
        dr.point((head[0] + 3 + ux * 2, head[1] - 1), fill=eye)
    if clip == "hit" and f < 2:
        circle(dr, chest, 10, (255, 255, 255, 150), None)


def build(form):
    base = os.path.join(ROOT, "sprites", form)
    tres = open(os.path.join(base, f"{form}_frames.tres")).read()
    tscn = open(os.path.join(base, f"{form}.tscn")).read()
    pal = {k: hexc(v) for k, v in json.load(open(os.path.join(base, f"{form}_palette.json")))["slots"].items()}
    ox, oy = map(float, re.search(r"offset = Vector2\(([-\d.]+), ([-\d.]+)\)", tscn).groups())
    regs = re.findall(r'id="A_(\w+?)_(\d+)"\]\natlas = ExtResource\("1"\)\nregion = Rect2\(([\d.]+), ([\d.]+), ([\d.]+), ([\d.]+)\)', tres)
    width = int(max(float(r[2]) + float(r[4]) for r in regs))
    height = int(max(float(r[3]) + float(r[5]) for r in regs))
    img = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    for name, idx, x, y, w, h in regs:
        clip = next(c for c in sorted(FRAMES, key=len, reverse=True) if name.startswith(c + "_"))
        d = name[len(clip) + 1:]
        x, y, w, h = int(float(x)), int(float(y)), int(float(w)), int(float(h))
        tile = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        dr = ImageDraw.Draw(tile)
        feet = (w / 2 - ox, h / 2 - oy)
        if form == "human":
            draw_human(dr, feet, d, clip, int(idx), pal)
        else:
            draw_beast(dr, feet, d, clip, int(idx), pal, form)
        img.paste(tile, (x, y))
    out_dir = os.path.join(ROOT, "sprites", "_placeholder")
    os.makedirs(out_dir, exist_ok=True)
    img.save(os.path.join(out_dir, f"{form}_sheet.png"))
    print(form, img.size, len(regs), "frames")


if __name__ == "__main__":
    for f in ("human", "wolf", "hawk"):
        build(f)
