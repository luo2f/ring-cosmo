#!/usr/bin/env python3
"""
Ring Cosmo — 船体结构资产生成器（管道 / 墙 / 门）

与 gen_floor_tile.py 同配色体系：浅灰蓝底、低对比、平涂、无渐变。
所有 tile 256x256，与基架 tile 网格对齐。

产出（art/structures/）：
  pipe/<介质>/<形态>.png   管道：5 介质 × 形态；全部对称设计
    - straight.png     对称直段（横），旋转 90° 即纵，靠朝向参数复用
    - corner.png       对称拐角（右上象限 L），旋转 0/90/180/270 得四向
    - tee.png          对称三通（T），旋转复用
    - cross.png        十字（四向全通，天然对称）
    - end.png          端头（单边出线），旋转复用
  wall.png             实心墙 tile
  door_double_half.png 双开门半边门板（游戏镜像成两侧、向两侧平移开门）
  door_single_closed.png  单扇门关闭态（门板填满门洞）
  door_single_open.png    单扇门打开态（合页在左、门板转 90° 伸入右邻格、占半格）

用法：
  python3 tools/gen_structures.py
"""

import os
import math
from PIL import Image, ImageDraw

TILE = 256
OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                       "art", "structures")

# ---- 与地板 tile 同色系 ----
COLOR_BG = (204, 212, 218)      # #CCD4DA 底板色
COLOR_LIGHT = (215, 222, 227)
COLOR_DARK = (192, 201, 208)
COLOR_EDGE = (184, 194, 202)
COLOR_GROUT = (198, 207, 214)   # 缝隙/底纹，比 BG 略暗

# 5 种介质：监狱建筑师(Prison Architect)风格——画在地板上的扁平饱和亮色细线
# 无描边、无高光、无立体管道感；拐角直角正交；颜色一眼可辨（电缆黄/水管蓝为 PA 原型）
MEDIA = {
    "PowerCable":      (245, 197, 45),   # 电缆 明黄（PA 电缆即黄色）
    "OxygenPipe":      (70, 190, 180),   # 氧气 青绿
    "WaterPipe":       (60, 145, 225),   # 水 天蓝（PA 水管即蓝色）
    "AmmoLine":        (235, 105, 75),   # 弹药 橙红
    "MaterialConveyor":(155, 145, 185),  # 物资 灰紫
}

# 管道几何（tile 局部坐标，中心 128,128）——直角正交细线
HALF = TILE // 2
PIPE_W = 17             # 线宽（奇数，保证以 128 为中心严格对称）
PIPE_HALF_W = PIPE_W // 2  # 兼容门板示意线使用
END_CAP = 24            # 端头接口方块边长


def blank():
    """带极淡底纹的底板 tile（与地板 base 同底，避免管道悬空）。"""
    im = Image.new("RGB", (TILE, TILE), COLOR_BG)
    d = ImageDraw.Draw(im)
    # 四角极淡的接缝标记，提示这是可拼接格
    d.line([(0, 0), (TILE - 1, 0)], fill=COLOR_GROUT, width=1)
    d.line([(0, 0), (0, TILE - 1)], fill=COLOR_GROUT, width=1)
    return im


def _pipe_body(d, x0, y0, x1, y1, color):
    """画一段正交管线：扁平纯色直角线，无描边、无高光、无立体感（PA 风格）。"""
    d.line([(x0, y0), (x1, y1)], fill=color, width=PIPE_W)


def _junction(d, cx, cy, color):
    """接头：一个小方块填实交点，避免直角处出现缺口；纯色无高光。"""
    r = PIPE_HALF_W
    d.rectangle([cx - r, cy - r, cx + r, cy + r], fill=color)


def pipe_straight(media):
    """对称直段：中心到上下左右? 不——直段只沿一个轴（这里水平），旋转 90° 复用为竖直。
    为对称：两端都到 tile 边，中心带一个接腔。"""
    im = blank()
    d = ImageDraw.Draw(im)
    c = MEDIA[media]
    _pipe_body(d, 0, HALF, TILE - 1, HALF, c)
    return im


def pipe_corner(media):
    """对称拐角：从中心到右边 + 中心到下边（右下象限 L）。两条臂等长，整体沿对角线对称。
    旋转 90°×k 得四向拐角。"""
    im = blank()
    d = ImageDraw.Draw(im)
    c = MEDIA[media]
    _pipe_body(d, HALF, HALF, TILE - 1, HALF, c)
    _pipe_body(d, HALF, HALF, HALF, TILE - 1, c)
    _junction(d, HALF, HALF, c)
    return im


def pipe_tee(media):
    """对称三通：中心到左/右/下（T 形，沿竖直轴对称）。旋转复用。"""
    im = blank()
    d = ImageDraw.Draw(im)
    c = MEDIA[media]
    _pipe_body(d, 0, HALF, TILE - 1, HALF, c)
    _pipe_body(d, HALF, HALF, HALF, TILE - 1, c)
    _junction(d, HALF, HALF, c)
    return im


def pipe_cross(media):
    """十字：四向全通，天然对称。"""
    im = blank()
    d = ImageDraw.Draw(im)
    c = MEDIA[media]
    _pipe_body(d, 0, HALF, TILE - 1, HALF, c)
    _pipe_body(d, HALF, 0, HALF, TILE - 1, c)
    _junction(d, HALF, HALF, c)
    return im


def pipe_end(media):
    """端头：单边出线（这里从右边到中心），中心方形接口帽。旋转复用。"""
    im = blank()
    d = ImageDraw.Draw(im)
    c = MEDIA[media]
    _pipe_body(d, HALF, HALF, TILE - 1, HALF, c)
    r = END_CAP // 2
    d.rectangle([HALF - r, HALF - r, HALF + r, HALF + r], fill=c)
    return im


def make_wall():
    """实心墙：底色略暗 + 砖缝网格 + 高光顶边，平涂无渐变。"""
    im = Image.new("RGB", (TILE, TILE), COLOR_DARK)
    d = ImageDraw.Draw(im)
    # 砖缝：错缝排列，2 行
    grout = COLOR_EDGE
    d.line([(0, HALF), (TILE - 1, HALF)], fill=grout, width=3)
    for y in (0, HALF):
        off = 0 if y == 0 else TILE // 4
        for x in range(off, TILE, TILE // 2):
            d.line([(x, y + 2), (x, y + HALF - 2)], fill=grout, width=3)
    # 每块砖高光顶边
    for y in (4, HALF + 4):
        d.line([(6, y), (TILE - 7, y)], fill=COLOR_LIGHT, width=2)
    # 外框
    d.rectangle([0, 0, TILE - 1, TILE - 1], outline=COLOR_EDGE, width=2)
    return im


def make_door_double_half():
    """双开门半边门板：宽半格(128)、高一格(256)。游戏镜像成两侧，向两侧平移开。
    门板带竖向加强筋 + 观察窗，靠内侧(镜像轴)留拼接边。"""
    w, h = HALF, TILE
    im = Image.new("RGB", (w, h), COLOR_BG)
    d = ImageDraw.Draw(im)
    # 门芯
    pad = 8
    d.rectangle([pad, pad, w - pad - 1, h - pad - 1], fill=COLOR_DARK)
    d.rectangle([pad + 3, pad + 3, w - pad - 4, h - pad - 4], outline=COLOR_LIGHT, width=2)
    # 竖向两道加强筋
    for y in (h // 4, h // 2, 3 * h // 4):
        d.line([(pad + 6, y), (w - pad - 7, y)], fill=COLOR_EDGE, width=4)
    # 观察窗（长条）
    wx0, wx1 = pad + 18, w - pad - 19
    d.rectangle([wx0, h // 2 - 22, wx1, h // 2 + 22], fill=(150, 172, 184))
    d.rectangle([wx0, h // 2 - 22, wx1, h // 2 + 22], outline=COLOR_EDGE, width=2)
    # 靠镜像轴一侧的拼接边（x=w-1 侧）高亮，提示对接
    d.line([(w - 4, pad), (w - 4, h - pad)], fill=COLOR_LIGHT, width=2)
    return im


def make_door_single_closed():
    """单扇门关闭态：门板填满门洞（整格），合页在左侧。"""
    im = Image.new("RGB", (TILE, TILE), COLOR_BG)
    d = ImageDraw.Draw(im)
    pad = 6
    d.rectangle([pad, pad, TILE - pad - 1, TILE - pad - 1], fill=COLOR_DARK)
    d.rectangle([pad + 4, pad + 4, TILE - pad - 5, TILE - pad - 5], outline=COLOR_LIGHT, width=2)
    # 横向加强筋
    for y in range(pad + 30, TILE - pad - 20, 56):
        d.line([(pad + 8, y), (TILE - pad - 9, y)], fill=COLOR_EDGE, width=4)
    # 观察窗
    d.rectangle([TILE // 2 - 34, TILE // 2 - 20, TILE // 2 + 34, TILE // 2 + 20],
                fill=(150, 172, 184))
    d.rectangle([TILE // 2 - 34, TILE // 2 - 20, TILE // 2 + 34, TILE // 2 + 20],
                outline=COLOR_EDGE, width=2)
    # 门把手（右侧）
    d.ellipse([TILE - 34, TILE // 2 - 7, TILE - 22, TILE // 2 + 7], fill=COLOR_LIGHT)
    # 合页（左侧两个点）
    for y in (TILE // 4, 3 * TILE // 4):
        d.ellipse([pad - 2, y - 5, pad + 8, y + 5], fill=COLOR_EDGE)
    return im


def make_door_single_open():
    """单扇门打开态：合页固定在左侧(x=0)，门板顺时针转 90° 伸入右邻格。
    门板在右邻格最多占半格(128px)。本 tile 表示'门洞格 + 右邻格'两格范围(宽 2*TILE?)。
    为保持 256 网格，本图只画门洞格内可见部分：合页侧门板竖条 + 伸入方向的门板边缘。
    实际'占邻格半格'由游戏按本图后半段贴近邻格实现。"""
    im = Image.new("RGB", (TILE, TILE), COLOR_BG)
    d = ImageDraw.Draw(im)
    # 门洞保留空（浅底），只画合页侧残留的门板厚度条
    hinge_pad = 6
    d.rectangle([hinge_pad, hinge_pad, hinge_pad + 22, TILE - hinge_pad - 1], fill=COLOR_DARK)
    d.rectangle([hinge_pad, hinge_pad, hinge_pad + 22, TILE - hinge_pad - 1],
                outline=COLOR_LIGHT, width=2)
    # 合页点
    for y in (TILE // 4, 3 * TILE // 4):
        d.ellipse([hinge_pad - 2, y - 6, hinge_pad + 10, y + 6], fill=COLOR_EDGE)
    # 伸入邻格的门板：本 tile 右侧边缘画一段（最多半格=128px），表示门板前沿
    # 门板转到水平后，在邻格内占半格；这里用右半区一条宽带示意
    d.rectangle([HALF, TILE // 2 - PIPE_HALF_W, TILE - 1, TILE // 2 + PIPE_HALF_W],
                fill=COLOR_DARK)
    d.rectangle([HALF, TILE // 2 - PIPE_HALF_W, TILE - 1, TILE // 2 + PIPE_HALF_W],
                outline=COLOR_LIGHT, width=2)
    # 战术掩体提示：门板前沿一道高光
    d.line([(HALF + 6, TILE // 2 - PIPE_HALF_W + 3),
            (TILE - 7, TILE // 2 - PIPE_HALF_W + 3)], fill=COLOR_LIGHT, width=2)
    return im


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    pipe_dir = os.path.join(OUT_DIR, "pipe")
    shapes = {
        "straight": pipe_straight,
        "corner": pipe_corner,
        "tee": pipe_tee,
        "cross": pipe_cross,
        "end": pipe_end,
    }
    for media in MEDIA:
        mdir = os.path.join(pipe_dir, media)
        os.makedirs(mdir, exist_ok=True)
        for shape, fn in shapes.items():
            fn(media).save(os.path.join(mdir, f"{shape}.png"))

    make_wall().save(os.path.join(OUT_DIR, "wall.png"))
    make_door_double_half().save(os.path.join(OUT_DIR, "door_double_half.png"))
    make_door_single_closed().save(os.path.join(OUT_DIR, "door_single_closed.png"))
    make_door_single_open().save(os.path.join(OUT_DIR, "door_single_open.png"))

    total = len(MEDIA) * len(shapes) + 4
    print(f"已生成 {total} 张结构资产 → {OUT_DIR}")
    print(f"  管道: {len(MEDIA)} 介质 × {len(shapes)} 形态 = {len(MEDIA)*len(shapes)} 张")
    print("  墙: 1 张 | 门: 3 张(双开半边 / 单扇关 / 单扇开)")


if __name__ == "__main__":
    main()
