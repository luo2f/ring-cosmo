#!/usr/bin/env python3
"""
Ring Cosmo — 基架地板（低调金属底板）程序化贴图生成器 v2

设计原则（按用户反馈调整）：
  1) 存在感低：浅灰蓝底 + 低对比花纹，退到背景，不抢角色/舱室视觉
  2) 排布规整：完全对齐的网格，无交错、无角度翻转，统一方向
  3) 形状圆润：两端半圆的胶囊形，非尖角菱形
  4) 2D 卡通：平涂亮/暗两面 + 极淡描边，无渐变无 3D 光影
  5) 无缝：严格周期网格 + 扩展绘制，边界连续

产出：
  art/floor_frame_tile.png          256x256 无缝 tile
  art/floor_frame_tile_preview.png  768x768 的 3x3 平铺预览

用法：
  python3 tools/gen_floor_tile.py
"""

from PIL import Image, ImageDraw
import math
import os

# ---------- 可调参数 ----------
TILE = 256          # tile 边长（2 的幂）
CELL = 32           # 网格单元边长；TILE 必须是其整数倍（256/32=8）
STEPS = 8           # 半圆采样精度
HALF_LEN = 9.0      # 胶囊长半轴
RADIUS = 3.4        # 胶囊短半轴（圆角半径）
ANGLE_A = -45       # 交错方向 A（屏幕坐标 y 向下，-45 = ／ 朝右上）
ANGLE_B = 45        # 交错方向 B（+45 = ＼ 朝右下），棋盘格交替形成人字对
STROKE = 1          # 描边宽度（极细）

# 低对比浅灰蓝：底色与花纹差值控制在 10~18，远看几乎融入底色
COLOR_BG    = (204, 212, 218)   # 浅灰蓝底
COLOR_LIGHT = (215, 222, 227)   # 胶囊上半（略亮）
COLOR_DARK  = (192, 201, 208)   # 胶囊下半（略暗）
COLOR_EDGE  = (184, 194, 202)   # 极淡描边

out_dir = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")


def _rot(points, cx, cy, angle_deg):
    """把局部坐标点集旋转 angle 后平移到 (cx, cy)。"""
    th = math.radians(angle_deg)
    ca, sa = math.cos(th), math.sin(th)
    return [(cx + x * ca - y * sa, cy + x * sa + y * ca) for x, y in points]


def capsule_halves(cx, cy, angle_deg, half_len, radius, steps=STEPS):
    """返回胶囊的上半/下半多边形顶点（局部坐标已旋转平移到 cx,cy）。
    胶囊 = 长轴两端各一个半圆 + 中间直边，形状圆润无尖角。"""
    straight = half_len - radius  # 两个半圆圆心到原点的距离

    upper = []
    lower = []
    # 右半圆：t 从 0 到 -pi/2（上半）/ +pi/2（下半）
    for k in range(steps + 1):
        t = -math.pi / 2 * k / steps
        upper.append((straight + radius * math.cos(t), radius * math.sin(t)))
        t2 = math.pi / 2 * k / steps
        lower.append((straight + radius * math.cos(t2), radius * math.sin(t2)))
    # 左半圆：t 从 -pi/2 到 -pi（上半）/ +pi/2 到 +pi（下半）
    for k in range(1, steps + 1):
        t = -math.pi / 2 - math.pi / 2 * k / steps
        upper.append((-straight + radius * math.cos(t), radius * math.sin(t)))
        t2 = math.pi / 2 + math.pi / 2 * k / steps
        lower.append((-straight + radius * math.cos(t2), radius * math.sin(t2)))

    return _rot(upper, cx, cy, angle_deg), _rot(lower, cx, cy, angle_deg)


def capsule_outline(cx, cy, angle_deg, half_len, radius, steps=STEPS):
    """胶囊完整轮廓（用于描边）。"""
    straight = half_len - radius
    pts = []
    for k in range(steps + 1):  # 右半圆 -90° -> +90°
        t = -math.pi / 2 + math.pi * k / steps
        pts.append((straight + radius * math.cos(t), radius * math.sin(t)))
    for k in range(steps + 1):  # 左半圆 +90° -> +270°
        t = math.pi / 2 + math.pi * k / steps
        pts.append((-straight + radius * math.cos(t), radius * math.sin(t)))
    return _rot(pts, cx, cy, angle_deg)


def draw_capsule(d, cx, cy, angle):
    upper, lower = capsule_halves(cx, cy, angle, HALF_LEN, RADIUS)
    outline = capsule_outline(cx, cy, angle, HALF_LEN, RADIUS)
    d.polygon(lower, fill=COLOR_DARK)   # 下半（暗）
    d.polygon(upper, fill=COLOR_LIGHT)  # 上半（亮）
    d.line(outline + [outline[0]], fill=COLOR_EDGE, width=STROKE, joint="curve")


def make_tile():
    img = Image.new("RGB", (TILE, TILE), COLOR_BG)
    d = ImageDraw.Draw(img)

    n = TILE // CELL
    # 行列对齐的规整网格，但按棋盘格交替方向：(i+j) 偶数朝右上，奇数朝右下
    # → 相邻一条朝左一条朝右，形成规整的人字对；扩展一圈保证边界无缝
    for j in range(-1, n + 1):
        y = j * CELL + CELL / 2
        for i in range(-1, n + 1):
            x = i * CELL + CELL / 2
            angle = ANGLE_A if (i + j) % 2 == 0 else ANGLE_B
            draw_capsule(d, x, y, angle)

    return img


def make_preview(tile, times=3):
    canvas = Image.new("RGB", (TILE * times, TILE * times), COLOR_BG)
    for iy in range(times):
        for ix in range(times):
            canvas.paste(tile, (ix * TILE, iy * TILE))
    return canvas


def verify_seam(tile):
    import statistics
    w, h = tile.size
    px = tile.load()

    def col_diff(x0, x1):
        return statistics.mean(abs(px[x0, y][c] - px[x1, y][c])
                               for y in range(h) for c in range(3))

    def row_diff(y0, y1):
        return statistics.mean(abs(px[x, y0][c] - px[x, y1][c])
                               for x in range(w) for c in range(3))

    return (col_diff(w - 1, 0), row_diff(h - 1, 0),
            col_diff(w // 2, w // 2 + 1), row_diff(h // 2, h // 2 + 1))


if __name__ == "__main__":
    os.makedirs(out_dir, exist_ok=True)
    tile = make_tile()
    tile_path = os.path.join(out_dir, "floor_frame_tile.png")
    tile.save(tile_path)

    preview = make_preview(tile, 3)
    preview_path = os.path.join(out_dir, "floor_frame_tile_preview.png")
    preview.save(preview_path)

    sx, sy, ix, iy = verify_seam(tile)
    print(f"tile:      {tile_path}  ({tile.size[0]}x{tile.size[1]})")
    print(f"preview:   {preview_path}  ({preview.size[0]}x{preview.size[1]})")
    print(f"缝合色差 X: {sx:.2f} (内部对照 {ix:.2f})")
    print(f"缝合色差 Y: {sy:.2f} (内部对照 {iy:.2f})")
    print("判定: 无可见接缝" if max(sx, sy) <= max(ix, iy) * 3 + 6
          else "判定: 缝合色差偏大，需检查边界")
