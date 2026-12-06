#!/usr/bin/env python3
"""
Ring Cosmo 自动选块（auto-tile）逻辑原型（纯逻辑，不依赖 Godot / PIL）。

输入某格 8 邻域（4 正交 + 4 对角）是否也是同类格，输出该贴哪张 tile。
对接两套现有资产：
  - 基架 31 种：art/frame_edges/*.png
  - 管线 5 形态：art/structures/pipe/<介质>/{straight,corner,tee,cross,end}.png

方向约定：N=上 E=右 S=下 W=左；对角 NE/SE/SW/NW。
关键语义（来自 gen_frame_edges.py）：tile 的“开口边/封边方向 sides”= 该方向
【没有】相邻基架格（即船体外壳边界）。反过来，连通方向 = 有相邻基架格的方向。

管线语义（来自 gen_structures.py）：形态按“有管线流过的方向集合”选，
基准形态开口：straight=WE / corner=SE / tee=SWE(缺N) / cross=NSWE / end=E，
靠顺时针旋转 rotation_degrees 适配任意方向。

用法：
  python3 tools/autotile.py --selftest      # 自检：组合覆盖 + 磁盘文件名一致
  python3 tools/autotile.py --demo          # 打印一个示例网格的选块结果
  python3 tools/autotile.py                 # 默认 = selftest + demo
"""

import argparse
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FRAME_DIR = os.path.join(ROOT, "art", "frame_edges")
PIPE_DIR = os.path.join(ROOT, "art", "structures", "pipe")

ORTHO = ("N", "E", "S", "W")          # 顺时针规范顺序
DIAG = ("NE", "SE", "SW", "NW")       # 顺时针规范顺序（与 inner 文件名一致）
CW_ORDER = ("N", "E", "S", "W")       # 顺时针旋转序
# 相邻两封边方向 → 角名（与 corner_ne/se/sw/nw 文件名一致，按对角名读）
CORNER_OF = {
    frozenset({"N", "E"}): "ne",
    frozenset({"S", "E"}): "se",
    frozenset({"S", "W"}): "sw",
    frozenset({"N", "W"}): "nw",
}

# 管线基准形态的开口方向集合
PIPE_BASE = {
    "straight": frozenset({"E", "W"}),
    "corner": frozenset({"S", "E"}),
    "tee": frozenset({"S", "W", "E"}),
    "cross": frozenset({"N", "E", "S", "W"}),
    "end": frozenset({"E"}),
}


# ---------- 方向工具 ----------

def rot_dir(d, k):
    """方向 d 顺时针旋转 k*90° 后的方向（k 可为负）。"""
    i = CW_ORDER.index(d)
    return CW_ORDER[(i + k) % 4]


def rot_set(dirs, k):
    """方向集合整体顺时针旋转 k*90°。"""
    return frozenset(rot_dir(d, k) for d in dirs)


# ---------- 基架选块 ----------

def select_frame_tile(n, e, s, w, ne=None, se=None, sw=None, nw=None):
    """
    基架选块。四个正交参数：True=该方向有相邻基架格，False=无（要画封边）。
    四个对角参数：True=对角有基架格，False=对角空（内凹角）；None=未提供。
    返回 tile 名（不含 .png）。
    """
    ortho = {"N": n, "E": e, "S": s, "W": w}
    sealed = frozenset(d for d in ORTHO if not ortho[d])  # 无邻格的方向 = 封边

    # 只有四正交邻全在时，才谈得上内部斜角（inner/base）
    if len(sealed) == 0:
        diags = {"NE": ne, "SE": se, "SW": sw, "NW": nw}
        if all(v is None for v in diags.values()):
            return "base"
        missing = [d for d in DIAG if diags[d] is False]
        if not missing:
            return "base"
        return "inner_" + "_".join(missing)

    if len(sealed) == 4:
        return "isolated"
    if len(sealed) == 1:
        return "edge_" + next(iter(sealed)).lower()
    if len(sealed) == 2:
        if sealed == frozenset({"N", "S"}):
            return "corridor_h"
        if sealed == frozenset({"E", "W"}):
            return "corridor_v"
        return "corner_" + CORNER_OF[sealed]
    if len(sealed) == 3:
        conn = next(iter(frozenset(ORTHO) - sealed))  # 唯一还连通的方向
        return "tip_" + conn.lower()

    raise AssertionError("unreachable")


def solve_frame_grid(grid):
    """
    整块网格选块。grid: list[list[bool]]，True=该格是基架。
    网格外一律视为空（封边）。返回同尺寸 tile 名矩阵。
    """
    h = len(grid)
    if h == 0:
        return []
    w = len(grid[0])

    def has(x, y):
        return 0 <= x < w and 0 <= y < h and grid[y][x]

    out = []
    for y in range(h):
        row = []
        for x in range(w):
            row.append(select_frame_tile(
                n=has(x, y - 1), s=has(x, y + 1),
                e=has(x + 1, y), w=has(x - 1, y),
                ne=has(x + 1, y - 1), se=has(x + 1, y + 1),
                sw=has(x - 1, y + 1), nw=has(x - 1, y - 1),
            ))
        out.append(row)
    return out


# ---------- 管线选块 ----------

def select_pipe_tile(open_dirs):
    """
    管线选块。open_dirs: 有管线流过的方向集合（字符串集合或可迭代）。
    返回 (shape, rotation_degrees)：shape ∈ PIPE_BASE，rotation 为顺时针角度。
    无连接返回 None。无法匹配抛 ValueError。
    """
    target = frozenset(open_dirs)
    if not target:
        return None
    if target == frozenset(ORTHO):
        return ("cross", 0)
    count = len(target)
    if count == 2:
        # 两方向相对=直段，相邻=拐角
        is_opposite = (target == frozenset({"N", "S"}) or target == frozenset({"E", "W"}))
        shape = "straight" if is_opposite else "corner"
    else:
        shape = {1: "end", 3: "tee"}[count]
    for k in range(4):
        if rot_set(PIPE_BASE[shape], k) == target:
            return (shape, k * 90)
    raise ValueError(f"无法匹配管线形态: open_dirs={sorted(target)}")


def pipe_variants(shape):
    """列出某形态在 4 个旋转下的开口方向（供自检/文档）。"""
    return [
        (k * 90, sorted(rot_set(PIPE_BASE[shape], k)))
        for k in range(4)
    ]


# ---------- 自检 ----------

def selftest(verbose=True):
    failed = []

    # 1) 基架：磁盘 31 种文件覆盖
    disk = {f[:-4] for f in os.listdir(FRAME_DIR) if f.endswith(".png")} \
        if os.path.isdir(FRAME_DIR) else set()
    expected = {"base", "isolated", "corridor_h", "corridor_v"}
    for d in ORTHO:
        expected.add("edge_" + d.lower())
        expected.add("tip_" + d.lower())
    for cname in CORNER_OF.values():
        expected.add("corner_" + cname)
    # inner 15 组合
    for mask in range(1, 16):
        combo = [DIAG[i] for i in range(4) if mask & (1 << i)]
        expected.add("inner_" + "_".join(combo))
    if disk:
        missing = expected - disk
        extra = disk - expected
        if missing:
            failed.append(f"基架 tile 缺失 {len(missing)} 张: {sorted(missing)[:5]}")
        if extra:
            failed.append(f"基架 tile 多出 {len(extra)} 张: {sorted(extra)[:5]}")
        if verbose:
            print(f"  基架磁盘文件 {len(disk)} 张 / 期望 {len(expected)} 张"
                  f"  {'✓' if not missing and not extra else '✗'}")

    # 2) 基架：select_frame_tile 能产出所有期望名字
    produced = set()
    for obits in range(16):
        n, e, s, w = [bool(obits & (1 << i)) for i in range(4)]
        for dbits in range(16):
            ne, se, sw, nw = [bool(dbits & (1 << i)) for i in range(4)]
            produced.add(select_frame_tile(n, e, s, w, ne, se, sw, nw))
    if expected - produced:
        failed.append(f"选块逻辑无法产出: {sorted(expected - produced)[:5]}")
    if verbose:
        print(f"  基架选块逻辑覆盖 {len(produced)} / {len(expected)} 种  "
              f"{'✓' if not (expected - produced) else '✗'}")

    # 3) 管线：所有非空方向子集都能匹配，且旋转自洽
    pipe_count = 0
    for mask in range(1, 16):
        dirs = [ORTHO[i] for i in range(4) if mask & (1 << i)]
        try:
            shape, rot = select_pipe_tile(dirs)
            assert rot_set(PIPE_BASE[shape], rot // 90) == frozenset(dirs)
            pipe_count += 1
        except Exception as ex:
            failed.append(f"管线方向集 {dirs} 匹配失败: {ex}")
    if verbose:
        print(f"  管线 15 种非空方向集全部匹配自洽  {'✓' if pipe_count == 15 else '✗'}")

    if verbose:
        print(f"\n自检: {'通过 ✓' if not failed else '失败 ✗'}")
        for f in failed:
            print("  x " + f)
    return failed


def demo():
    print("=== 示例网格选块（4x5，1=基架 0=空）===")
    grid = [
        [0, 1, 1, 1, 0],
        [1, 1, 1, 1, 1],
        [1, 1, 0, 1, 1],
        [0, 1, 1, 1, 0],
    ]
    tiles = solve_frame_grid(grid)
    for row in grid:
        print("  " + " ".join(str(v) for v in row))
    print("--- 对应 tile ---")
    for row in tiles:
        print("  " + " | ".join(f"{t:>18}" for t in row))
    print("\n=== 管线方向 → 形态+旋转 ===")
    for dirs in (["E", "W"], ["N", "S"], ["N", "E"], ["S", "E", "W"], ["N"], []):
        r = select_pipe_tile(dirs)
        print(f"  {(','.join(sorted(dirs)) or '空'):<20} -> {r}")


def main():
    ap = argparse.ArgumentParser(description="Ring Cosmo 自动选块逻辑")
    ap.add_argument("--selftest", action="store_true", help="运行自检")
    ap.add_argument("--demo", action="store_true", help="打印示例网格选块")
    args = ap.parse_args()
    if not args.selftest and not args.demo:
        args.selftest = args.demo = True
    rc = 0
    if args.selftest:
        print("=== 自检 ===")
        if selftest():
            rc = 1
    if args.demo:
        print()
        demo()
    return rc


if __name__ == "__main__":
    sys.exit(main())
