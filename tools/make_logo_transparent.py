#!/usr/bin/env python3
"""把 RingCosmo 标题图的黑底（含 O/R 中空与暗角）转成透明。

用亮度做 alpha：近黑 → alpha 0，亮字 → alpha 255，中间值保留抗锯齿边缘。
输出会裁掉透明边距，避免标题场景里 logo 显得过小。

用法：
  python tools/make_logo_transparent.py --input <原图> --output <输出>
"""

import argparse
import os
from PIL import Image


def convert(input_path: str, output_path: str, lo: int, hi: int, cut: int, pad: int) -> dict:
    src = Image.open(input_path).convert("RGB")
    lum = src.convert("L")

    def to_alpha(v: int) -> int:
        if v <= lo:
            return 0
        if v >= hi:
            return 255
        return int((v - lo) * 255 / (hi - lo))

    alpha = lum.point(to_alpha)
    rgba = src.convert("RGBA")
    rgba.putalpha(alpha)

    bbox = alpha.point(lambda v: 255 if v > cut else 0).getbbox()
    if bbox is not None:
        x0, y0, x1, y1 = bbox
        x0 = max(0, x0 - pad)
        y0 = max(0, y0 - pad)
        x1 = min(rgba.width, x1 + pad)
        y1 = min(rgba.height, y1 + pad)
        rgba = rgba.crop((x0, y0, x1, y1))

    os.makedirs(os.path.dirname(output_path), exist_ok=True)
    rgba.save(output_path)
    hist = alpha.histogram()
    return {
        "size": rgba.size,
        "transparent": hist[0],
        "opaque": hist[255],
        "bbox": bbox,
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="RingCosmo 标题图去黑底")
    ap.add_argument("--input", required=True)
    ap.add_argument("--output", required=True)
    ap.add_argument("--lo", type=int, default=10, help="低于此亮度全透明")
    ap.add_argument("--hi", type=int, default=245, help="高于此亮度全不透明")
    ap.add_argument("--cut", type=int, default=6, help="裁剪用的 alpha 阈值")
    ap.add_argument("--pad", type=int, default=8, help="裁剪后保留的透明边距")
    args = ap.parse_args()
    info = convert(args.input, args.output, args.lo, args.hi, args.cut, args.pad)
    print("已生成透明 logo：%s" % args.output)
    print("  尺寸 %dx%d / 全透明像素 %d / 全不透明像素 %d / 原内容框 %s" % (
        info["size"][0], info["size"][1], info["transparent"], info["opaque"], info["bbox"]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
