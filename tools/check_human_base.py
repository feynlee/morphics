#!/usr/bin/env python3
"""Check the human base art against the rules (Ziyue, 2026-11-29). Exit 1 on any failure.
Run: python3 tools/check_human_base.py
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parent.parent / "art/human_base"
errors = []
LAYERS = ["body", "hair", "clothing", "armor", "weapons", "accessories"]
VIEWS = ["front", "side", "back"]


def err(m):
    errors.append(m)


pal = json.loads((OUT / "palette.json").read_text())["slots"]
if len(pal) != 32:
    err(f"palette must have 32 visible colors, has {len(pal)}")
rgb = [tuple(int(s["color"][i:i + 2], 16) for i in (1, 3, 5)) for s in pal]
if len(set(rgb)) != 32:
    err("palette colors must all be different")
outline = rgb[0]

arrs = {}
for layer in LAYERS:
    for v in VIEWS:
        p = OUT / "layers" / layer / f"{v}.png"
        im = Image.open(p)
        if im.size != (64, 64):
            err(f"{p.name} ({layer}): size {im.size}, must be 64 x 64")
        if im.mode != "P":
            err(f"{layer}/{v}: must be an indexed PNG")
            continue
        flat = im.getpalette()[:3 * 33]
        file_pal = [tuple(flat[i:i + 3]) for i in range(3, 3 * 33, 3)]
        if file_pal != rgb:
            err(f"{layer}/{v}: the PNG palette is not the shared 32 color palette")
        a = np.array(im)
        arrs[(layer, v)] = a
        if a.max() > 32:
            err(f"{layer}/{v}: uses an index above 32")
        # a transparent background: no partial alpha exists in an indexed PNG with one transparent index
        if im.info.get("transparency") not in (0, b"\x00") and im.info.get("transparency") != 0:
            if not (isinstance(im.info.get("transparency"), bytes) and im.info["transparency"][0] == 0):
                err(f"{layer}/{v}: index 0 must be the transparent index")

heights = {}
for v in VIEWS:
    a = arrs[("body", v)]
    rows = np.where((a != 0).any(1))[0]
    h = rows.max() - rows.min() + 1
    heights[v] = int(h)
    if h > 59:
        err(f"body/{v}: figure is {h} px tall, maximum is 59")
    if rows.min() < 0 or rows.max() > 63:
        err(f"body/{v}: figure leaves the frame")
    body_idx = set(np.unique(a).tolist()) - {0}
    if max(body_idx) > 12:
        err(f"body/{v}: the base body must use palette slots 1 to 12 only")
    # 1 px outline: every opaque pixel that touches the outside (4 neighbours) is outline index 1
    m = a != 0
    pad = np.pad(m, 1)
    inner = pad[1:-1, 1:-1] & pad[:-2, 1:-1] & pad[2:, 1:-1] & pad[1:-1, :-2] & pad[1:-1, 2:]
    edge = m & ~inner
    if (a[edge] != 1).any():
        err(f"body/{v}: the outer edge must be a 1 px outline in palette slot 1")
if len(set(heights.values())) != 1:
    err(f"all views must have the same height, got {heights}")

# same feet row in every view
feet = {v: int(np.where((arrs[('body', v)] != 0).any(1))[0].max()) for v in VIEWS}
if len(set(feet.values())) != 1:
    err(f"feet rows differ between views: {feet}")

# equipment layers must not change the base: the body layer is the only one with the base slots
for layer in LAYERS[1:]:
    for v in VIEWS:
        a = arrs[(layer, v)]
        if ((a != 0) & (a <= 12)).any():
            err(f"{layer}/{v}: an equipment layer must not use the body slots 1 to 12")

# the sheet is the composite of the layers
sheet = np.array(Image.open(OUT / "human_base_sheet.png"))
order = ["front", "side", "back", "side"]
for i, v in enumerate(order):
    comp = np.zeros((64, 64), dtype=np.uint8)
    for layer in LAYERS:
        a = arrs[(layer, v)]
        comp = np.where(a != 0, a, comp)
    if i == 3:
        comp = comp[:, ::-1]
    if not np.array_equal(sheet[:, i * 64:(i + 1) * 64], comp):
        err(f"sheet frame {i} is not the composite of the layers")
    base = arrs[("body", v)] if i != 3 else arrs[("body", v)][:, ::-1]
    if not np.array_equal(sheet[:, i * 64:(i + 1) * 64] != 0, comp != 0):
        err(f"sheet frame {i} silhouette mismatch")
if errors:
    print("\n".join("FAIL  " + e for e in errors))
    sys.exit(1)
print("ok    human base: 64 x 64, heights", heights, ", 32 color shared palette, 1 px outline, 6 aligned layers")
