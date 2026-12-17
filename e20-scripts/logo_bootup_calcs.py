#!/usr/bin/env python3
from pathlib import Path
from PIL import Image
import numpy as np

SCRIPT_DIR = Path(__file__).resolve().parent
prompt = "Enter the filename for an image in the same"
prompt += " directory as this script: "
path = input(prompt)
IMG_PATH = SCRIPT_DIR / path

TARGET_H = 40       # 5 tile rows * 8 px
START_CODE = 0x80   # First free extended slot in font_bitmaps.mem

im = Image.open(IMG_PATH)
if im.mode == "RGBA":
    bg = Image.new("RGBA", im.size, (0, 0, 0, 255))
    im = Image.alpha_composite(bg, im).convert("L")
else:
    im = im.convert("L")

arr = np.array(im)
ys, xs = np.where(arr > 64)
cropped = arr[ys.min():ys.max() + 1, xs.min():xs.max() + 1]

aspect = cropped.shape[1] / cropped.shape[0]
target_w_raw = round(TARGET_H * aspect)
w_tiles = int(np.ceil(target_w_raw / 8.0))
target_w = w_tiles * 8
h_tiles = TARGET_H // 8

resized = Image.fromarray(cropped).resize((target_w_raw, TARGET_H), Image.Resampling.LANCZOS)
canvas = Image.new("L", (target_w, TARGET_H), 0)
canvas.paste(resized, ((target_w - target_w_raw) // 2, 0))
bin_arr = (np.array(canvas) > 120).astype(np.uint8)

tiles = []
tile_map = {}

for r in range(h_tiles):
    for c in range(w_tiles):
        patch = bin_arr[r*8:(r+1)*8, c*8:(c+1)*8]
        if np.any(patch):
            key = tuple(patch.flatten())
            if key not in tile_map:
                code = START_CODE + len(tiles)
                tile_map[key] = code
                tiles.append((code, patch))

print(f"Custom NYU Tandon Tiles: {hex(START_CODE)} - {hex(START_CODE + len(tiles) - 1)} ({len(tiles)} unique tiles)\n")

for idx, (code, patch) in enumerate(tiles):
    print(f"Tile {idx:02d} -> Hex Code: {hex(code)} Decimal: {code}, Addr: {hex(8 * code)}")
    print(f"@{8 * code:04x}")
    for row in patch:
        print("".join(str(b) for b in row))
    print()