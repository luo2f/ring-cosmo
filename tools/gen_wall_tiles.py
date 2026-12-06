#!/usr/bin/env python3
"""
Ring Cosmo · 墙占位贴图生成器 v3（每格独立方块 + 连接变体）

原则（用户指定）：
  1. **每格仍是一个独立方块**——保留方块自己的顶面与坡边，不做「合并成一整片」；
  2. 像 `frame_edges` 一样出**连接变体**：某方向有相邻墙时，该侧不再收边/描边，
     两个方块在这一侧直接对接，不会出现双线或缝；
  3. 前脸（朝下的亮梯形）只在该格**南侧暴露**时画；南侧有墙就不画，上下两格直接相接。

16 张 mask 位序与 `FrameGrid` 的 `_wall_mask` 一致：N=1 E=2 S=4 W=8（置位 = 该侧有相邻墙）。

几何与配色沿用用户给的 48x48 参考图实测比例：
  顶面 (50,50,50) 内缩 0.22 块宽、上沿 0.05；坡边 (78,78,78)；前脸 (97,97,97) 纵向 0.54~1.0
  下沿内缩 0.05、外扩成梯形；描边 (21,21,21) 1 像素（按 48px 基准折算）

用法：python3 tools/gen_wall_tiles.py
"""

import os

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "art", "placeholders", "wall")

TILE = 256
SS = 4

COLOR_TOP = (50, 50, 50, 255)
COLOR_SIDE = (78, 78, 78, 255)
COLOR_FRONT = (97, 97, 97, 255)
COLOR_OUTLINE = (21, 21, 21, 255)

INSET = 0.22        # 顶面左右内缩（相对格宽）
TOP_Y = 0.05        # 顶面上沿
FACE_TOP = 0.54     # 顶面下沿 = 前脸上边
BOTTOM_INSET = 0.05 # 前脸下沿内缩

N, E, S, W = 1, 2, 4, 8


def render(mask: int) -> Image.Image:
    s = TILE * SS
    line = max(1, round(s / 48.0))          # 参考图 1px @48 → 等比

    inset = round(INSET * s)
    top_y = round(TOP_Y * s)
    face_top = round(FACE_TOP * s)
    bot = round(BOTTOM_INSET * s)

    left = 0 if (mask & W) else inset       # 连接侧：顶面延伸到格边，不留坡边
    right = s if (mask & E) else s - inset
    top = 0 if (mask & N) else top_y
    has_front = not (mask & S)
    bottom = face_top if has_front else s   # 南侧有墙：顶面直接铺到底

    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    # 1) 整格先铺坡边中灰（暴露侧才会露出它）
    d.rectangle([0, 0, s, s], fill=COLOR_SIDE)

    # 2) 前脸梯形：只在南侧暴露时画，左右按该侧是否连接决定是否外扩
    if has_front:
        f_left = 0 if (mask & W) else bot
        f_right = s if (mask & E) else s - bot
        d.polygon([(left, face_top), (right, face_top), (f_right, s), (f_left, s)], fill=COLOR_FRONT)

    # 3) 顶面（方块本体）：连接侧贴到格边，暴露侧保持内缩
    d.rectangle([left, top, right - 1, bottom - 1], fill=COLOR_TOP)

    # 4) 只描暴露边
    if not (mask & N):
        d.rectangle([0, 0, s, line], fill=COLOR_OUTLINE)
    if not (mask & S):
        d.rectangle([0, s - line, s, s], fill=COLOR_OUTLINE)
    if not (mask & W):
        d.rectangle([0, 0, line, s], fill=COLOR_OUTLINE)
    if not (mask & E):
        d.rectangle([s - line, 0, s, s], fill=COLOR_OUTLINE)

    return im.resize((TILE, TILE), Image.LANCZOS)


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    tiles = {m: render(m) for m in range(16)}
    for m, img in tiles.items():
        img.save(os.path.join(OUT_DIR, "mask_%d.png" % m))
    print("已生成 16 张 %dx%d 墙 tile（独立方块 + 连接变体）-> %s"
          % (TILE, TILE, os.path.relpath(OUT_DIR, ROOT)))

    # 验收图：横墙 + 竖墙 + 拐角 + 孤块，检查对接处没有双线
    layout = [
        [0, 0, 1, 0, 0, 0],
        [1, 1, 1, 1, 1, 0],
        [0, 0, 1, 0, 1, 0],
        [0, 0, 1, 0, 1, 1],
        [0, 0, 0, 0, 1, 0],
    ]
    h, w = len(layout), len(layout[0])
    cell = TILE // 3
    sheet = Image.new("RGBA", (w * cell, h * cell), (204, 212, 218, 255))
    for y in range(h):
        for x in range(w):
            if not layout[y][x]:
                continue
            mask = 0
            if y > 0 and layout[y - 1][x]:
                mask |= N
            if x < w - 1 and layout[y][x + 1]:
                mask |= E
            if y < h - 1 and layout[y + 1][x]:
                mask |= S
            if x > 0 and layout[y][x - 1]:
                mask |= W
            sheet.alpha_composite(tiles[mask].resize((cell, cell), Image.LANCZOS),
                                  (x * cell, y * cell))
    sheet.save(os.path.join(ROOT, "_preview_wall_connect.png"))
    print("验收图：_preview_wall_connect.png（工程根，看完可删）")


if __name__ == "__main__":
    main()
