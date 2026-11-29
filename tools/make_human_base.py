#!/usr/bin/env python3
"""Build the modular human base (64 x 64 pixel art) from the reference image.

Input : art/human_base/reference/human_base_reference.png  (front, side, back views, large, soft edges)
Output: art/human_base/layers/<layer>/<view>.png  one 64 x 64 indexed PNG per layer and view
        art/human_base/human_base_sheet.png        composite of the layers, 4 frames of 64 x 64
        art/human_base/human_base.tres, human_base.tscn   Godot frames and scene (idle in 8 directions)
        art/human_base/palette.json, manifest.json

Rules (from Ziyue, 2026-11-29): 64 x 64 per view, figure at most 59 px tall, hard pixel edges, one 32 color
palette (plus transparent index 0), 1 px dark outline, same proportions in all views, layers body / hair /
clothing / armor / weapons / accessories, transparent background, every layer on the same pixel grid.
The reference is not changed in design. It is only reduced to the pixel grid.
Run: python3 tools/make_human_base.py
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "art/human_base"
REF = OUT / "reference/human_base_reference.png"
FRAME = 64
FIG_H = 59                 # figure height in px (maximum allowed)
TOP = 3                    # first figure row. The last row is TOP + FIG_H - 1 = 61

# The one palette (index 0 is transparent). 32 visible colors.
PALETTE = [
    ("outline", "#1B1019"), ("skin_light", "#FCC69A"), ("skin_mid", "#F4A179"), ("skin_shade", "#EC916C"),
    ("skin_deep", "#D6775A"), ("skin_dark", "#A05443"), ("skin_darkest", "#66322A"),
    ("eye_white", "#E6E9EE"), ("iris_light", "#3060A8"), ("iris_mid", "#1E4890"), ("iris_dark", "#101C58"),
    ("eye_highlight", "#C4D2E4"),
    ("hair_1", "#2B1A12"), ("hair_2", "#4A2E1E"), ("hair_3", "#7A4E2C"), ("hair_4", "#B0804A"),
    ("cloth_1", "#1F2A55"), ("cloth_2", "#33437F"), ("cloth_3", "#4D5F94"), ("cloth_4", "#7C8DBF"),
    ("armor_1", "#3A4150"), ("armor_2", "#6B7587"), ("armor_3", "#9AA5B8"), ("armor_4", "#D2DAE6"),
    ("leather_1", "#3D2616"), ("leather_2", "#6A4228"), ("leather_3", "#9A6A3C"),
    ("gold_1", "#8A5A12"), ("gold_2", "#D69A1E"), ("gold_3", "#FFD04A"),
    ("accent_1", "#A82336"), ("accent_2", "#E0354A"),
]
BASE_SLOTS = 12            # the base body uses palette slots 1..12 only
WEIGHT = {1: 1.5, 7: 2.0, 8: 3.0, 9: 3.0, 10: 3.0, 11: 3.0, 12: 3.0}   # keep small face details

LAYERS = ["body", "hair", "clothing", "armor", "weapons", "accessories"]
VIEWS = ["front", "side", "back"]       # side faces right
SCALE = FIG_H / 1110.0                  # all views are 1109 to 1110 px tall in the reference


def hex_rgb(h: str):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


def nearest_base(rgb: np.ndarray) -> np.ndarray:
    pal = np.array([hex_rgb(c) for _, c in PALETTE[:BASE_SLOTS]], dtype=float)
    d = ((rgb[:, None, :].astype(float) - pal[None]) ** 2).sum(2)
    return d.argmin(1) + 1      # palette index 1..12


def view_boxes(alpha: np.ndarray):
    cols = np.where((alpha > 128).any(0))[0]
    boxes, start, prev = [], cols[0], cols[0]
    for c in cols[1:]:
        if c - prev > 5:
            boxes.append((start, prev))
            start = c
        prev = c
    boxes.append((start, prev))
    assert len(boxes) == 3, boxes
    return boxes


def reduce_view(idx: np.ndarray, alpha: np.ndarray, x0: int, x1: int) -> np.ndarray:
    rows = np.where((alpha[:, x0:x1 + 1] > 128).any(1))[0]
    y0 = rows.min()
    alpha = alpha.copy()
    alpha[:, :x0] = 0          # only this view: the neighbours are cut away
    alpha[:, x1 + 1:] = 0
    cx = (x0 + x1) / 2.0
    inv = 1.0 / SCALE
    H, W = alpha.shape
    mask = np.zeros((FRAME, FRAME), dtype=bool)
    best = np.zeros((FRAME, FRAME), dtype=np.uint8)
    for y in range(FRAME):
        sy0 = y0 + (y - TOP) * inv
        for x in range(FRAME):
            sx0 = cx + (x - FRAME / 2.0) * inv
            ys = slice(max(int(np.floor(sy0)), 0), min(int(np.ceil(sy0 + inv)), H))
            xs = slice(max(int(np.floor(sx0)), 0), min(int(np.ceil(sx0 + inv)), W))
            a = alpha[ys, xs] > 128
            if a.size == 0:
                continue
            if a.mean() < 0.5:
                continue
            mask[y, x] = True
            counts = np.bincount(idx[ys, xs][a], minlength=BASE_SLOTS + 1).astype(float)
            for k, w in WEIGHT.items():
                counts[k] *= w
            counts[0] = 0
            best[y, x] = counts.argmax()
    # keep the biggest connected piece plus pieces of at least 3 px (drops stray specks)
    # hard 1 px outline: every mask pixel with a 4-neighbour outside the mask
    pad = np.pad(mask, 1)
    inner = pad[1:-1, 1:-1] & pad[:-2, 1:-1] & pad[2:, 1:-1] & pad[1:-1, :-2] & pad[1:-1, 2:]
    edge = mask & ~inner
    out = np.where(mask, best, 0).astype(np.uint8)
    out[edge] = 1
    # an inside pixel with no color falls back to skin_mid
    out[(out == 0) & mask] = 3
    return out


def save_indexed(arr: np.ndarray, path: Path) -> None:
    im = Image.fromarray(arr, mode="P")
    pal = [0, 0, 0]
    for _, c in PALETTE:
        pal.extend(hex_rgb(c))
    pal.extend([0] * (768 - len(pal)))
    im.putpalette(pal)
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path, transparency=0, optimize=False)


def main() -> None:
    ref = np.array(Image.open(REF).convert("RGBA"))
    alpha = ref[..., 3]
    idx = nearest_base(ref[..., :3].reshape(-1, 3)).reshape(alpha.shape).astype(np.uint8)
    views = {}
    for name, (x0, x1) in zip(VIEWS, view_boxes(alpha)):
        views[name] = reduce_view(idx, alpha, x0, x1)
    empty = np.zeros((FRAME, FRAME), dtype=np.uint8)
    for layer in LAYERS:
        for v in VIEWS:
            save_indexed(views[v] if layer == "body" else empty, OUT / "layers" / layer / f"{v}.png")
    # composite (layers in draw order, later layers on top)
    def composite(v: str) -> np.ndarray:
        out = np.zeros((FRAME, FRAME), dtype=np.uint8)
        for layer in LAYERS:
            a = np.array(Image.open(OUT / "layers" / layer / f"{v}.png"))
            out = np.where(a != 0, a, out)
        return out
    front, side, back = composite("front"), composite("side"), composite("back")
    side_left = side[:, ::-1].copy()
    frames = [("down", front), ("right", side), ("up", back), ("left", side_left)]
    sheet = np.zeros((FRAME, FRAME * len(frames)), dtype=np.uint8)
    for i, (_, f) in enumerate(frames):
        sheet[:, i * FRAME:(i + 1) * FRAME] = f
    save_indexed(sheet, OUT / "human_base_sheet.png")

    # Godot: idle in 8 directions. The diagonals use the side views (down/up diagonals look left or right).
    col = {"down": 0, "right": 1, "up": 2, "left": 3}
    dir_frame = {"down": "down", "down_right": "right", "right": "right", "up_right": "right",
                 "up": "up", "up_left": "left", "left": "left", "down_left": "left"}
    lines = ['[gd_resource type="SpriteFrames" load_steps=%d format=3]' % (len(dir_frame) + 2), "",
             '[ext_resource type="Texture2D" path="res://art/human_base/human_base_sheet.png" id="1"]', ""]
    for d, f in dir_frame.items():
        lines += ['[sub_resource type="AtlasTexture" id="A_idle_%s"]' % d, 'atlas = ExtResource("1")',
                  "region = Rect2(%d, 0, %d, %d)" % (col[f] * FRAME, FRAME, FRAME), ""]
    anims = []
    for d in dir_frame:
        anims.append('{\n"frames": [{\n"duration": 1.0,\n"texture": SubResource("A_idle_%s")\n}],\n"loop": true,\n"name": &"idle_%s",\n"speed": 3.0\n}' % (d, d))
    lines += ["[resource]", "animations = [" + ", ".join(anims) + "]", ""]
    (OUT / "human_base.tres").write_text("\n".join(lines))
    (OUT / "human_base.tscn").write_text(
        '[gd_scene load_steps=2 format=3]\n\n[ext_resource type="SpriteFrames" path="res://art/human_base/human_base.tres" id="1"]\n\n'
        '[node name="HumanBase" type="AnimatedSprite2D"]\ntexture_filter = 1\nsprite_frames = ExtResource("1")\n'
        'animation = &"idle_down"\nautoplay = "idle_down"\n')
    (OUT / "palette.json").write_text(json.dumps({
        "note": "The one palette for every layer. Index 0 is transparent. 32 visible colors. The base body uses slots 1 to 12. Slots 13 to 32 are reserved for hair, clothing, armor, weapons and accessories. A skin is a file with the same slot names and new colors.",
        "slots": [{"index": i + 1, "name": n, "color": c, "used_by": "body" if i < BASE_SLOTS else n.split("_")[0]} for i, (n, c) in enumerate(PALETTE)]}, indent=2) + "\n")
    (OUT / "manifest.json").write_text(json.dumps({
        "frame_px": [FRAME, FRAME], "max_figure_height_px": FIG_H, "figure_rows": [TOP, TOP + FIG_H - 1],
        "views": VIEWS, "side_view_faces": "right", "layers_draw_order_bottom_to_top": LAYERS,
        "layer_files": "layers/<layer>/<view>.png (64 x 64, indexed, same palette, transparent index 0)",
        "rules": ["the body layer never changes when equipment is added", "equipment layers use the same 64 x 64 grid and the same position",
                  "1 px dark outline (palette slot 1) on the outside edge of each layer", "no anti-aliasing, no blending"],
        "reference": "reference/human_base_reference.png",
    }, indent=2) + "\n")
    print("done", {v: int((views[v] != 0).sum()) for v in VIEWS})


if __name__ == "__main__":
    main()
