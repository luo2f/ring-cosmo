#!/usr/bin/env python3
"""RingCosmo 占位贴图生成器（PIL）。

产出 art/placeholders/：
  wall/mask_<0..15>.png      RimWorld 式俯视墙：中心方块 + 按邻接方向伸出的臂
  door.png                   简单长方形门占位
  pipe/<medium>/mask_<0..15>.png  纯色细线管线，按连接方向画臂
  preview.png                16 种墙 + 门 + 各介质十字形的预览

方向位：N=1, E=2, S=4, W=8。透明背景。

用法：
  python tools/gen_placeholder_art.py
"""

import os
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "art", "placeholders")

TILE = 64
HALF = TILE // 2
ARM_W = 20
LO, HI = HALF - ARM_W // 2, HALF + ARM_W // 2

WALL_BODY = (74, 76, 84, 255)
WALL_EDGE = (104, 107, 118, 255)
DOOR_BODY = (150, 190, 210, 255)
DOOR_EDGE = (88, 112, 128, 255)

MEDIA = {
    "PowerCable": (245, 197, 45, 255),
    "OxygenPipe": (70, 190, 180, 255),
    "WaterPipe": (60, 145, 225, 255),
    "AmmoLine": (235, 105, 75, 255),
    "MaterialConveyor": (155, 145, 185, 255),
}


def arms(mask):
    return [name for bit, name in ((1, "N"), (2, "E"), (4, "S"), (8, "W")) if mask & bit]


def wall_tile(mask):
    im = Image.new("RGBA", (TILE, TILE), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for direction in arms(mask):
        if direction == "N":
            rect = [LO, 0, HI, HALF]
        elif direction == "E":
            rect = [HALF, LO, TILE - 1, HI]
        elif direction == "S":
            rect = [LO, HALF, HI, TILE - 1]
        else:
            rect = [0, LO, HALF, HI]
        d.rectangle(rect, fill=WALL_BODY)
    d.rectangle([LO, LO, HI, HI], fill=WALL_BODY, outline=WALL_EDGE, width=2)
    return im


def door_tile():
    im = Image.new("RGBA", (TILE, TILE), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle([10, 18, TILE - 11, TILE - 19], fill=DOOR_BODY, outline=DOOR_EDGE, width=3)
    return im


def pipe_tile(mask, color):
    im = Image.new("RGBA", (TILE, TILE), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    width = 6
    for direction in arms(mask):
        if direction == "N":
            line = [(HALF, 0), (HALF, HALF)]
        elif direction == "E":
            line = [(HALF, HALF), (TILE - 1, HALF)]
        elif direction == "S":
            line = [(HALF, HALF), (HALF, TILE - 1)]
        else:
            line = [(0, HALF), (HALF, HALF)]
        d.line(line, fill=color, width=width)
    r = width // 2
    d.rectangle([HALF - r, HALF - r, HALF + r, HALF + r], fill=color)
    return im


def preview(walls):
    cols, rows = 4, 4
    bottom_cols = 1 + len(MEDIA)
    gap = 8
    sheet = Image.new("RGBA",
                      (max(cols, bottom_cols) * (TILE + gap) + gap,
                       (rows + 2) * (TILE + gap) + gap),
                      (28, 28, 32, 255))
    for mask, im in enumerate(walls):
        x = gap + (mask % cols) * (TILE + gap)
        y = gap + (mask // cols) * (TILE + gap)
        sheet.alpha_composite(im, (x, y))
    x, y = gap, gap + 4 * (TILE + gap)
    sheet.alpha_composite(door_tile(), (x, y))
    for i, (name, color) in enumerate(MEDIA.items()):
        sheet.alpha_composite(pipe_tile(15, color), (x + (i + 1) * (TILE + gap), y))
    sheet.save(os.path.join(OUT, "preview.png"))


def main():
    wall_dir = os.path.join(OUT, "wall")
    os.makedirs(wall_dir, exist_ok=True)
    walls = []
    for mask in range(16):
        im = wall_tile(mask)
        im.save(os.path.join(wall_dir, f"mask_{mask}.png"))
        walls.append(im)
    door_tile().save(os.path.join(OUT, "door.png"))
    for name, color in MEDIA.items():
        pdir = os.path.join(OUT, "pipe", name)
        os.makedirs(pdir, exist_ok=True)
        for mask in range(16):
            pipe_tile(mask, color).save(os.path.join(pdir, f"mask_{mask}.png"))
    preview(walls)
    print(f"已生成占位贴图 → {OUT}")
    print("  墙 16 张 / 门 1 张 / 管线 %d 介质 × 16 = %d 张 / 预览 1 张" % (
        len(MEDIA), len(MEDIA) * 16))


if __name__ == "__main__":
    main()
