"""生成 RingCosmo 标题界面背景（RimWorld 式全屏氛围图）。

深空渐变 + 星点 + 星云 + 环形空间站剪影 + 行星弧 + 暗角。
占位美术：只用 PIL 基础图形，不依赖外部素材。

用法：C:/Python314/python.exe tools/gen_title_bg.py
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

W, H = 1600, 900
OUT = Path(__file__).resolve().parents[1] / "assets" / "ui" / "title_bg.png"


def vertical_gradient() -> Image.Image:
    """上黑 → 下深蓝的垂直渐变。"""
    strip = Image.new("RGB", (1, H))
    top = (5, 7, 12)
    bottom = (17, 28, 46)
    for y in range(H):
        k = (y / max(1, H - 1)) ** 1.3
        strip.putpixel((0, y), tuple(int(top[i] + (bottom[i] - top[i]) * k) for i in range(3)))
    return strip.resize((W, H))


def add_nebula(base: Image.Image) -> None:
    """淡蓝星云，高斯模糊后叠加。"""
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    draw.ellipse((820, 120, 1600, 720), fill=(38, 72, 118, 46))
    draw.ellipse((980, 260, 1520, 640), fill=(62, 96, 150, 40))
    draw.ellipse((90, 520, 760, 980), fill=(28, 58, 92, 30))
    layer = layer.filter(ImageFilter.GaussianBlur(110))
    base.paste(Image.alpha_composite(base.convert("RGBA"), layer).convert("RGB"))


def add_stars(base: Image.Image) -> None:
    import random

    random.seed(20261128)
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    for _ in range(520):
        x = random.randrange(0, W)
        y = random.randrange(0, H)
        brightness = random.randint(90, 235)
        size = 1 if brightness < 190 else 2
        draw.ellipse((x, y, x + size, y + size), fill=(brightness, brightness + 8, min(255, brightness + 20), brightness))
    base.paste(Image.alpha_composite(base.convert("RGBA"), layer).convert("RGB"))


def add_station(base: Image.Image) -> None:
    """右侧环形空间站剪影：环 + 辐条 + 中心舱 + 冷色轮廓光。"""
    cx, cy = 1215, 430
    mask = Image.new("L", (W, H), 0)
    draw = ImageDraw.Draw(mask)
    draw.ellipse((cx - 278, cy - 214, cx + 278, cy + 214), fill=255)
    draw.ellipse((cx - 204, cy - 154, cx + 204, cy + 154), fill=0)
    for angle in range(0, 360, 45):
        import math

        rad = math.radians(angle)
        x1 = cx + int(196 * math.cos(rad))
        y1 = cy + int(148 * math.sin(rad))
        x2 = cx + int(270 * math.cos(rad))
        y2 = cy + int(206 * math.sin(rad))
        draw.line((x1, y1, x2, y2), fill=255, width=9)
    draw.ellipse((cx - 46, cy - 38, cx + 46, cy + 38), fill=255)
    draw.rectangle((cx - 10, cy - 300, cx + 10, cy - 206), fill=255)

    glow = mask.filter(ImageFilter.GaussianBlur(9))
    glow_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    glow_layer.paste((96, 156, 220, 82), (0, 0, W, H), glow)
    shell = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    shell.paste((23, 32, 48, 255), (0, 0, W, H), mask)

    compose = Image.alpha_composite(base.convert("RGBA"), glow_layer)
    compose = Image.alpha_composite(compose, shell)
    base.paste(compose.convert("RGB"))


def add_planet(base: Image.Image) -> None:
    """底部行星弧线。"""
    mask = Image.new("L", (W, H), 0)
    draw = ImageDraw.Draw(mask)
    draw.ellipse((610, 860, 1990, 1960), fill=255)
    glow = mask.filter(ImageFilter.GaussianBlur(12))
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    layer.paste((58, 96, 140, 46), (0, 0, W, H), glow)
    planet = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    planet.paste((9, 15, 25, 255), (0, 0, W, H), mask)
    compose = Image.alpha_composite(base.convert("RGBA"), layer)
    compose = Image.alpha_composite(compose, planet)
    base.paste(compose.convert("RGB"))


def add_vignette(base: Image.Image) -> None:
    """四角压暗，保证左侧菜单文字可读。"""
    mask = Image.new("L", (W, H), 0)
    draw = ImageDraw.Draw(mask)
    draw.ellipse((-220, -180, W + 220, H + 180), fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(180))
    inv = Image.eval(mask, lambda v: 255 - v)
    dark = Image.new("RGB", (W, H), (0, 0, 0))
    base.paste(dark, (0, 0), inv.point(lambda v: int(v * 0.78)))


def main() -> None:
    img = vertical_gradient()
    add_nebula(img)
    add_stars(img)
    add_station(img)
    add_planet(img)
    add_vignette(img)
    # 左侧渐变压暗，保证菜单文字可读且没有硬边
    ramp = Image.new("L", (W, 1), 0)
    for x in range(min(720, W)):
        ramp.putpixel((x, 0), int(76 * (1.0 - x / 720.0)))
    shade = ramp.resize((W, H))
    left = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    left.paste((0, 0, 0, 255), (0, 0, W, H), shade)
    img.paste(Image.alpha_composite(img.convert("RGBA"), left).convert("RGB"))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    img.save(OUT)
    print("title_bg:", OUT, img.size)


if __name__ == "__main__":
    main()
