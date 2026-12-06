"""生成 door.png（64x64 占位门）。

约束：门板必须落在 x10..53 / y18..45 这个子区内，`view/ship_view.gd` 的 DOOR_SRC
按这个矩形取样拉伸。改bbox会直接改变门在世界里的厚度。

回退：重跑本脚本即恢复；旧颜色为平涂浅蓝，见 git 历史。

设计：与墙同一套分色（顶面深、前面浅、近黑描边），中间竖缝读作双扇对开，
两端深色端头读作门扇收边。竖直门时整张图旋转 90°，分色方向随之转到侧面。
"""
import os

from PIL import Image, ImageDraw

SS = 4                 # 超采样倍数，缩回 64 才有抗锯齿
W = H = 64 * SS
OUT = "art/placeholders/door.png"

SLAB = (12, 20, 51, 43)         # 门板在 64 图里的位置（含端点）
COLOR_OUTLINE = (18, 18, 22, 255)
COLOR_TOP = (74, 82, 94, 255)       # 上半：门顶面
COLOR_FRONT = (112, 122, 136, 255)  # 下半：门前面（亮）
COLOR_CAP = (48, 54, 64, 255)       # 两端端头
COLOR_SEAM = (26, 30, 36, 255)      # 中缝


def build() -> Image.Image:
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    x0, y0, x1, y1 = [v * SS for v in SLAB]
    line = max(1, round(1.6 * SS))
    mid = (y0 + y1) // 2
    cap = round(5.0 * SS)

    # 门板本体：上半顶面 + 下半前面
    d.rectangle([x0, y0, x1, mid], fill=COLOR_TOP)
    d.rectangle([x0, mid + 1, x1, y1], fill=COLOR_FRONT)
    # 两端端头
    d.rectangle([x0, y0, x0 + cap, y1], fill=COLOR_CAP)
    d.rectangle([x1 - cap, y0, x1, y1], fill=COLOR_CAP)
    # 中缝：双扇对开
    cx = (x0 + x1) // 2
    d.rectangle([cx - line // 2, y0, cx + line // 2, y1], fill=COLOR_SEAM)
    # 顶面/前面分层线
    d.rectangle([x0, mid - line // 2, x1, mid + line // 2], fill=COLOR_SEAM)
    # 外描边
    d.rectangle([x0, y0, x1, y1], outline=COLOR_OUTLINE, width=line)

    return img.resize((64, 64), Image.LANCZOS)


def main() -> None:
    tile = build()
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    tile.save(OUT)
    print("wrote %s (%dx%d)" % (OUT, tile.width, tile.height))


if __name__ == "__main__":
    main()
