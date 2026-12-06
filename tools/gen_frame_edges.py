#!/usr/bin/env python3
"""
Ring Cosmo — 基架 tile 全集生成器（31 种）

构成：
  - 基础 tile 1 种（四面相连、四角完整）
  - 开口边变体 15 种：4 直边 + 4 外角 + 4 端头 + 2 对边通道 + 1 孤立块（大长边封边）
  - 内角拐点变体 15 种：四面相连，1~4 个斜角缺失 → 只在缺失的「那一个角」画拐点标记

内角拐点形态（已定稿 square，其余为弃用备选）：
  - square   无外边实心小方块：纯色块、不描边，贴在缺失角（游戏主集采用）
  - small_l  局部小 L 拐角（弃用）
  - dot      实心圆点连接节点（弃用）
  - chamfer  斜角倒角线（弃用）

产出：
  art/frame_edges/*.png                       基础 + 开口 + 当前内角(small_l) tile
  art/frame_edges/inner_<style>/*.png         三种形态各一套 15 个内角 tile
  art/frame_edges/inner_styles_compare.png    四形态横向对比（实际配色）
  art/frame_edges/inner_styles_compare_contrast.png  四形态对比（加深，看清结构）
  art/frame_edges/contact_sheet_all.png       31 种总览
  art/frame_edges/assembly_showcase.png       自然衔接大图

用法：
  python3 tools/gen_frame_edges.py
"""

import os
import sys
import itertools
import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_floor_tile import make_tile, TILE, COLOR_BG, COLOR_LIGHT, COLOR_DARK, COLOR_EDGE

# 封边粗度对齐花纹本身：胶囊短轴直径 2*RADIUS = 6.8 ≈ 7px
BORDER_W = 7          # 封边总宽度（大长边，与花纹等粗）
BAND_EDGE = 2         # 外沿 0~2
BAND_LIGHT = 5        # 亮折边 2~5，其余 5~7 为内阴影

# 封边/拐点配色：与花纹同色系、不加深
FORMAL_EDGE  = COLOR_EDGE   # (184,194,202)
FORMAL_LIGHT = COLOR_LIGHT  # (215,222,227)
FORMAL_DARK  = COLOR_DARK   # (192,201,208)

# (文件名, 开口边集合)  —— N=上 E=右 S=下 W=左
OPEN_VARIANTS = [
    ("edge_n",    "N"),
    ("edge_e",    "E"),
    ("edge_s",    "S"),
    ("edge_w",    "W"),
    ("corner_ne", "NE"),
    ("corner_se", "SE"),
    ("corner_sw", "SW"),
    ("corner_nw", "NW"),
    ("tip_n",     "ESW"),
    ("tip_e",     "NSW"),
    ("tip_s",     "NEW"),
    ("tip_w",     "NES"),
    ("corridor_h", "NS"),
    ("corridor_v", "EW"),
    ("isolated",   "NESW"),
]

INNER_CORNERS = ["NE", "SE", "SW", "NW"]
INNER_STYLES = ["square", "small_l", "dot", "chamfer"]
DEFAULT_INNER_STYLE = "square"   # 无外边实心小方块（用户定稿）

out_dir = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                       "art", "frame_edges")

# 展示增强配色：仅用于 *_contrast.png，游戏 tile 不用
SHOW_EDGE  = (104, 116, 126)
SHOW_LIGHT = (158, 170, 180)
SHOW_DARK  = (128, 140, 150)
SHOW_LINE_OUT = (92, 104, 114)
SHOW_LINE_MID = (110, 122, 132)
SHOW_LINE_IN  = (176, 188, 196)


def add_border(base, sides, edge=COLOR_EDGE, light=COLOR_LIGHT, dark=COLOR_DARK):
    """给开口边画凸封边（大长边），角部按最近距离斜接。"""
    arr = np.array(base).astype(np.uint8).copy()
    h, w = arr.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w]
    dist = np.full((h, w), 9999.0)

    if "N" in sides:
        dist = np.minimum(dist, yy.astype(float) + 1.0)
    if "S" in sides:
        dist = np.minimum(dist, (h - 1 - yy).astype(float) + 1.0)
    if "W" in sides:
        dist = np.minimum(dist, xx.astype(float) + 1.0)
    if "E" in sides:
        dist = np.minimum(dist, (w - 1 - xx).astype(float) + 1.0)

    inside = dist <= BORDER_W
    arr[inside & (dist <= BAND_EDGE)] = edge
    arr[inside & (dist > BAND_EDGE) & (dist <= BAND_LIGHT)] = light
    arr[inside & (dist > BAND_LIGHT)] = dark
    return Image.fromarray(arr)


def draw_inner_marker(d, w, h, corners, style, c_out, c_mid, c_in):
    """只在缺失的斜角处画一个拐点标记，不贯穿整条边。"""
    band = 4
    arm = 60          # 局部标记长度（约 1/4 格），远小于整格
    if style == "square":
        # 无外边小方块：贴在缺失角，是边线的衔接件
        #   - 朝向要连接其他边的那一面：不留边线（与邻边连成一体）
        #   - 朝向内的那一面：有边线（形成方块朝内的轮廓）
        s = BORDER_W                # 方块边长 = 大长边(封边)宽度，两者等粗
        m = 0                       # 贴角，方块与边缘连成一体
        rects = {
            "NE": (w - m - s, m, w - m, m + s),
            "SE": (w - m - s, h - m - s, w - m, h - m),
            "SW": (m, h - m - s, m + s, h - m),
            "NW": (m, m, m + s, m + s),
        }
        # 朝内面路径：NE→左下└  SE→左上┌  SW→右上┐  NW→右下┘
        inner_paths = {
            "NE": lambda x0, y0, x1, y1: [(x0, y0), (x0, y1), (x1, y1)],
            "SE": lambda x0, y0, x1, y1: [(x0, y1), (x0, y0), (x1, y0)],
            "SW": lambda x0, y0, x1, y1: [(x1, y1), (x1, y0), (x0, y0)],
            "NW": lambda x0, y0, x1, y1: [(x1, y0), (x1, y1), (x0, y1)],
        }
        for c in corners:
            x0, y0, x1, y1 = rects[c]
            d.rectangle((x0, y0, x1, y1), fill=c_out)   # 实心填充
            pts = inner_paths[c](x0, y0, x1, y1)         # 只画朝内两面
            d.line(pts, fill=c_mid, width=2, joint="curve")   # 朝内细线，与方块等比例收细
    elif style == "small_l":
        # 角落短 L：顶点贴角，两条臂各伸出 arm
        paths = {
            "NE": [(w - arm, band), (w - band, band), (w - band, arm)],
            "SE": [(w - arm, h - band), (w - band, h - band), (w - band, h - arm)],
            "SW": [(arm, h - band), (band, h - band), (band, h - arm)],
            "NW": [(arm, band), (band, band), (band, arm)],
        }
        for c in corners:
            pts = paths[c]
            d.line(pts, fill=c_out, width=8, joint="curve")
            d.line(pts, fill=c_mid, width=5, joint="curve")
            d.line(pts, fill=c_in, width=2, joint="curve")
    elif style == "dot":
        # 角落实心圆点连接节点
        m, r = 18, 9
        centers = {
            "NE": (w - m, m), "SE": (w - m, h - m),
            "SW": (m, h - m), "NW": (m, m),
        }
        for c in corners:
            cx, cy = centers[c]
            d.ellipse([cx - r - 2, cy - r - 2, cx + r + 2, cy + r + 2], fill=c_out)
            d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=c_mid)
            d.ellipse([cx - 3, cy - 3, cx + 3, cy + 3], fill=c_in)
    elif style == "chamfer":
        # 斜角倒角线：一条短斜线切掉角
        paths = {
            "NE": [(w - arm, band), (w - band, arm)],
            "SE": [(w - arm, h - band), (w - band, h - arm)],
            "SW": [(arm, h - band), (band, h - arm)],
            "NW": [(arm, band), (band, arm)],
        }
        for c in corners:
            pts = paths[c]
            d.line(pts, fill=c_out, width=8)
            d.line(pts, fill=c_mid, width=5)
            d.line(pts, fill=c_in, width=2)
    else:
        raise ValueError(f"未知内角形态: {style}")


def make_inner_tile(corners, style=DEFAULT_INNER_STYLE, showcase=False):
    im = make_tile().copy()
    d = ImageDraw.Draw(im)
    if showcase:
        draw_inner_marker(d, TILE, TILE, corners, style,
                          SHOW_LINE_OUT, SHOW_LINE_MID, SHOW_LINE_IN)
    else:
        draw_inner_marker(d, TILE, TILE, corners, style,
                          FORMAL_DARK, FORMAL_EDGE, FORMAL_LIGHT)
    return im


def all_inner_combos():
    for r in range(1, 5):
        for combo in itertools.combinations(INNER_CORNERS, r):
            yield "inner_" + "_".join(combo), combo


def make_contact_sheet(tiles, thumb=180, label_h=22, pad=6, cols=6):
    rows = (len(tiles) + cols - 1) // cols
    cw, ch = thumb + pad * 2, thumb + label_h + pad * 2
    sheet = Image.new("RGB", (cw * cols, ch * rows), (230, 234, 237))
    d = ImageDraw.Draw(sheet)
    for idx, (name, im) in enumerate(tiles):
        r, c = divmod(idx, cols)
        x, y = c * cw + pad, r * ch + pad
        sheet.paste(im.resize((thumb, thumb), Image.LANCZOS), (x, y))
        d.text((x + 2, y + thumb + 3), name, fill=(70, 80, 88))
    return sheet


def make_style_compare(style_imgs, showcase=False):
    """三形态横向对比：行=形态，列=3 个代表性组合。"""
    reps = [("inner_NE", "1 corner empty"), ("inner_NE_SE", "2 adj corners empty"), ("inner_NE_SE_SW_NW", "4 corners empty")]
    thumb, head, pad = 200, 34, 8
    cols = len(reps)
    cw = thumb + pad * 2
    ch = thumb + 26 + pad * 2
    W = cw * cols
    H = (head + ch) * len(style_imgs)
    sheet = Image.new("RGB", (W, H), (226, 231, 235))
    d = ImageDraw.Draw(sheet)
    for ri, style in enumerate(style_imgs):
        y0 = ri * (head + ch)
        d.text((pad, y0 + 10), f"{style}", fill=(40, 48, 56))
        for ci, (name, cap) in enumerate(reps):
            x = ci * cw + pad
            y = y0 + head + pad
            im = style_imgs[style][name]
            sheet.paste(im.resize((thumb, thumb), Image.LANCZOS), (x, y))
            d.text((x + 2, y + thumb + 4), f"{cap}  {name}", fill=(70, 80, 88))
    return sheet


def make_assembly(built):
    """自然衔接展示图：船体网格 + 外框 + 内角变体 + 下方备件排。"""
    n, m = 11, 9
    canvas = Image.new("RGB", (n * TILE, (m + 2) * TILE), (232, 236, 239))

    layout = [
        ["corner_nw"] + ["edge_n"] * 9 + ["corner_ne"],
        ["edge_w", "base", "base", "inner_NE", "base", "base",
         "inner_NW", "base", "base", "base", "edge_e"],
        ["edge_w", "base", "base", "base", "base", "base",
         "base", "base", "base", "base", "edge_e"],
        ["edge_w", "base", "inner_SE", "base", "base", "base",
         "base", "inner_NE_SE", "base", "base", "edge_e"],
        ["edge_w", "base", "base", "base", "base", "inner_NE_SE_SW_NW",
         "base", "base", "base", "base", "edge_e"],
        ["edge_w", "base", "base", "base", "base", "base",
         "base", "base", "base", "base", "edge_e"],
        ["edge_w", "base", "inner_SW", "base", "base", "base",
         "base", "inner_SE_SW", "base", "base", "edge_e"],
        ["edge_w", "base", "base", "base", "inner_SW_NW", "base",
         "base", "base", "base", "base", "edge_e"],
        ["corner_sw"] + ["edge_s"] * 9 + ["corner_se"],
    ]
    for r, row in enumerate(layout):
        for c, name in enumerate(row):
            canvas.paste(built[name], (c * TILE, r * TILE))

    extras = ["edge_n", "edge_e", "edge_s", "edge_w",
              "tip_n", "tip_e", "tip_s", "tip_w",
              "corridor_h", "corridor_v", "isolated"]
    y = m * TILE + 16
    for i, name in enumerate(extras):
        canvas.paste(built[name], (i * TILE, y))
    return canvas


def verify_seam(a, b, axis="x"):
    pa, pb = a.load(), b.load()
    w, h = a.size
    if axis == "x":
        diffs = [abs(pa[w - 1, y][c] - pb[0, y][c]) for y in range(h) for c in range(3)]
    else:
        diffs = [abs(pa[x, h - 1][c] - pb[x, 0][c]) for x in range(w) for c in range(3)]
    return sum(diffs) / len(diffs)


if __name__ == "__main__":
    os.makedirs(out_dir, exist_ok=True)
    base = make_tile()
    built = {"base": base}
    base.save(os.path.join(out_dir, "base.png"))

    # 开口边（大长边）只生成一次，与内角形态无关
    open_built = []
    for name, sides in OPEN_VARIANTS:
        im = add_border(base, sides, FORMAL_EDGE, FORMAL_LIGHT, FORMAL_DARK)
        built[name] = im
        im.save(os.path.join(out_dir, f"{name}.png"))
        open_built.append((name, im))

    # 三套内角形态各生成 15 个 tile + 各自总览
    style_imgs = {s: {} for s in INNER_STYLES}
    style_sheet_imgs = {s: [] for s in INNER_STYLES}
    for style in INNER_STYLES:
        sdir = os.path.join(out_dir, f"inner_{style}")
        os.makedirs(sdir, exist_ok=True)
        for name, combo in all_inner_combos():
            im = make_inner_tile(combo, style=style)
            im.save(os.path.join(sdir, f"{name}.png"))
            style_imgs[style][name] = im
            style_sheet_imgs[style].append((name, im))
        sheet_s = make_contact_sheet(style_sheet_imgs[style])
        sheet_s.save(os.path.join(sdir, "contact_sheet.png"))

    # 游戏主集采用默认形态（存一份到根目录，供引擎直接读取）
    inner_built = []
    for name, _ in all_inner_combos():
        im = style_imgs[DEFAULT_INNER_STYLE][name]
        im.save(os.path.join(out_dir, f"{name}.png"))
        built[name] = im
        inner_built.append((name, im))

    all_named = [("base", base)] + open_built + inner_built
    sheet = make_contact_sheet(all_named)
    sheet.save(os.path.join(out_dir, "contact_sheet_all.png"))
    assembly = make_assembly(built)
    assembly.save(os.path.join(out_dir, "assembly_showcase.png"))

    # 展示增强版：加深封边/拐点，用于看清拼接结构
    show_built = {"base": base}
    for name, sides in OPEN_VARIANTS:
        show_built[name] = add_border(base, sides, SHOW_EDGE, SHOW_LIGHT, SHOW_DARK)
    for name, combo in all_inner_combos():
        show_built[name] = make_inner_tile(combo, style=DEFAULT_INNER_STYLE, showcase=True)
    make_assembly(show_built).save(os.path.join(out_dir, "assembly_showcase_contrast.png"))

    # 三形态对比图：实际配色 + 加深配色
    make_style_compare(style_imgs).save(os.path.join(out_dir, "inner_styles_compare.png"))
    show_style_imgs = {
        s: {name: make_inner_tile(combo, style=s, showcase=True)
            for name, combo in all_inner_combos()}
        for s in INNER_STYLES
    }
    make_style_compare(show_style_imgs).save(
        os.path.join(out_dir, "inner_styles_compare_contrast.png"))

    print(f"共生成 {len(all_named)} 种 tile：1 基础 + {len(OPEN_VARIANTS)} 开口 + {len(inner_built)} 内角")
    print(f"内角四形态（各 15 个）→ inner_square/ inner_small_l/ inner_dot/ inner_chamfer/")
    print(f"四形态对比 → inner_styles_compare.png / inner_styles_compare_contrast.png")
    print(f"总览图 → contact_sheet_all.png  {sheet.size[0]}x{sheet.size[1]}")
    print(f"衔接展示 → assembly_showcase.png  {assembly.size[0]}x{assembly.size[1]}")
    print("拼接校验（双方非开口边相接，≈0 为连续）:")
    check = [
        ("edge_n 下(内部) ↔ base 上", "edge_n", "base", "y"),
        ("base 下 ↔ edge_s 上(内部)", "base", "edge_s", "y"),
        ("corner_ne 下 ↔ base 上", "corner_ne", "base", "y"),
        ("corridor_h 左 ↔ base 右", "corridor_h", "base", "x"),
        ("inner_NE 下 ↔ base 上", "inner_NE", "base", "y"),
    ]
    for label, a, b, ax in check:
        print(f"  {label}: {verify_seam(built[a], built[b], ax):.2f}")
