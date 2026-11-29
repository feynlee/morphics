#!/usr/bin/env python3
"""Remake the human sheet for a 1x1 tile (64 x 64 frames).

Input:  sprites/human/human_sheet_tall.png  (the old 64 x 128 frames, 12 color palette, kept as the source)
Output: sprites/human/human_sheet.png       (64 x 64 frames, same grid, same palette)
        sprites/human/human_frames.tres     (regions rewritten for 64 x 64 frames)

The figure is scaled down about its feet with a palette-safe filter. No color is blended: every output
pixel takes one color index of the 12 slot palette (docs/DESIGN.md palette rule). The outline index is
weighted up so the 1 px outline stays. The feet land near the bottom of the tile.
Run: python3 tools/make_human_1x1.py
"""
import re
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "sprites/human/human_sheet_tall.png"
DST = ROOT / "sprites/human/human_sheet.png"
TRES = ROOT / "sprites/human/human_frames.tres"
SRC_W, SRC_H = 64, 128
DST_W, DST_H = 64, 64
SCALE = 0.68            # source px -> output px. The figure (about 87 px tall) becomes about 59 px
SRC_FEET = (32.0, 104.0)  # feet point in the source frame (x, y)
DST_FEET = (32.0, 61.0)   # feet point in the output frame
OUTLINE_INDEX = 1
OUTLINE_WEIGHT = 1.8
MIN_OPAQUE = 0.42


def remake_frame(src: np.ndarray) -> np.ndarray:
    out = np.zeros((DST_H, DST_W), dtype=np.uint8)
    inv = 1.0 / SCALE
    for y in range(DST_H):
        sy0 = SRC_FEET[1] + (y - DST_FEET[1]) * inv
        sy1 = sy0 + inv
        for x in range(DST_W):
            sx0 = SRC_FEET[0] + (x - DST_FEET[0]) * inv
            sx1 = sx0 + inv
            counts = {}
            total = 0.0
            opaque = 0.0
            for sy in range(int(np.floor(sy0)), int(np.ceil(sy1))):
                if sy < 0 or sy >= SRC_H:
                    total += 0
                    continue
                wy = min(sy + 1, sy1) - max(sy, sy0)
                for sx in range(int(np.floor(sx0)), int(np.ceil(sx1))):
                    if sx < 0 or sx >= SRC_W:
                        continue
                    wx = min(sx + 1, sx1) - max(sx, sx0)
                    w = wx * wy
                    total += w
                    idx = int(src[sy, sx])
                    if idx != 0:
                        opaque += w
                        counts[idx] = counts.get(idx, 0.0) + w * (OUTLINE_WEIGHT if idx == OUTLINE_INDEX else 1.0)
            if total > 0 and opaque / total >= MIN_OPAQUE and counts:
                out[y, x] = max(counts, key=counts.get)
    return out


def main() -> None:
    im = Image.open(SRC)
    assert im.mode == "P", "the source sheet must be an indexed (palette) PNG"
    a = np.array(im)
    rows = a.shape[0] // SRC_H
    cols = a.shape[1] // SRC_W
    out = np.zeros((rows * DST_H, cols * DST_W), dtype=np.uint8)
    for r in range(rows):
        for c in range(cols):
            blk = a[r * SRC_H:(r + 1) * SRC_H, c * SRC_W:(c + 1) * SRC_W]
            if blk.any():
                out[r * DST_H:(r + 1) * DST_H, c * DST_W:(c + 1) * DST_W] = remake_frame(blk)
    res = Image.fromarray(out, mode="P")
    res.putpalette(im.getpalette())
    res.info["transparency"] = 0
    res.save(DST, optimize=True, transparency=0)

    text = TRES.read_text()
    def fix(m: re.Match) -> str:
        x, y = int(float(m.group(1))), int(float(m.group(2)))
        return f"region = Rect2({x}, {y // 2}, {DST_W}, {DST_H})"
    text = re.sub(r"region = Rect2\(([\d.]+), ([\d.]+), 64, 128\)", fix, text)
    TRES.write_text(text)
    print("sheet", res.size, "frames", rows * cols)


if __name__ == "__main__":
    main()
