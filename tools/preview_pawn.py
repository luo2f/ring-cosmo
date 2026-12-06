"""拼装 G3 散部件图的预览（PIL）。

用途：为 Godot PawnView 的原生节点拼装确定锚点。
输出：
  art/placeholders/pawn_parts_sheet.png  部件检查图（放大 + 标签）
  art/placeholders/pawn_preview.png      拼装预览

用法：C:/Python314/python.exe tools/preview_pawn.py
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
PARTS = ROOT / "assets/runtime/characters/g3/g3_images"
OUT = ROOT / "art/placeholders"
OUT.mkdir(parents=True, exist_ok=True)

# 候选锚点：以画布中心为基准，层级从前到后由列表顺序决定
LAYOUT: list[tuple[str, int, int]] = [
    ("shadow", 90, 248),
    ("knapsack", 100, 130),
    ("lex3", 82, 35),
    ("lex2", 84, 40),
    ("Rleg2", 120, 185),
    ("Lleg2", 100, 185),
    ("Rleg1", 122, 175),
    ("Lleg1", 102, 175),
    ("body", 99, 128),
    ("Rhand1", 145, 145),
    ("Lhand1", 84, 145),
    ("head", 61, 25),
    ("face", 87, 55),
    ("Reye", 130, 75),
    ("Leye", 95, 75),
    ("mouth1", 114, 100),
    ("lex1", 85, 30),
]


def make_parts_sheet() -> None:
    names = sorted(p.stem for p in PARTS.glob("*.png"))
    scale = 3
    cell_w, cell_h = 150, 150
    cols = 6
    rows = (len(names) + cols - 1) // cols
    sheet = Image.new("RGBA", (cols * cell_w, rows * cell_h), (30, 32, 38, 255))
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.load_default()
    for i, name in enumerate(names):
        im = Image.open(PARTS / (name + ".png")).convert("RGBA")
        im = im.resize((im.width * scale, im.height * scale), Image.Resampling.NEAREST)
        x = (i % cols) * cell_w + 8
        y = (i // cols) * cell_h + 20
        sheet.alpha_composite(im, (x, y))
        draw.text((x, y - 14), name, fill=(220, 226, 235, 255), font=font)
    sheet.convert("RGB").save(OUT / "pawn_parts_sheet.png")


def make_preview() -> None:
    canvas = Image.new("RGBA", (240, 280), (38, 42, 50, 255))
    grid = ImageDraw.Draw(canvas)
    for x in range(0, 240, 20):
        grid.line((x, 0, x, 280), fill=(54, 58, 66, 255), width=1)
    for y in range(0, 280, 20):
        grid.line((0, y, 240, y), fill=(54, 58, 66, 255), width=1)
    for name, x, y in LAYOUT:
        path = PARTS / (name + ".png")
        if not path.exists():
            continue
        im = Image.open(path).convert("RGBA")
        canvas.alpha_composite(im, (x, y))
    canvas.convert("RGB").save(OUT / "pawn_preview.png")


if __name__ == "__main__":
    make_parts_sheet()
    make_preview()
    print("parts sheet:", OUT / "pawn_parts_sheet.png")
    print("preview:", OUT / "pawn_preview.png")
