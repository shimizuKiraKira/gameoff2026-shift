"""把 ng_end_fade_probe 的 --legacy 帧与修复后帧拼成一张对照图。

用法：python tools/gen_ng_end_fade_compare.py
输入：docs/shots/ng_end_fade_flash_legacy.png / ng_end_fade_flash.png
输出：docs/shots/ng_end_fade_before_after.png
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SHOTS = ROOT / "docs" / "shots"

PANEL_W, PANEL_H = 960, 540
GAP = 20
TOP = 64
FONT_SIZE = 28

CAPTIONS = [
    ("ng_end_fade_flash_legacy.png", "修复前：白光吞掉背景与气泡，黑字还浮在上面"),
    ("ng_end_fade_flash.png", "修复后：字幕、气泡与背景一起被白光盖住"),
]


def main() -> None:
    font = ImageFont.truetype(str(ROOT / "assets" / "fonts" / "PFanHuTuTi.ttf"), FONT_SIZE)
    canvas = Image.new(
        "RGB",
        (PANEL_W * 2 + GAP * 3, TOP + PANEL_H + GAP),
        (255, 255, 255),
    )
    draw = ImageDraw.Draw(canvas)

    for index, (file_name, caption) in enumerate(CAPTIONS):
        panel = Image.open(SHOTS / file_name).convert("RGB").resize((PANEL_W, PANEL_H), Image.LANCZOS)
        x = GAP + index * (PANEL_W + GAP)
        canvas.paste(panel, (x, TOP))
        draw.rectangle([x, TOP, x + PANEL_W - 1, TOP + PANEL_H - 1], outline=(190, 190, 190), width=1)

        box = draw.textbbox((0, 0), caption, font=font)
        text_w = box[2] - box[0]
        draw.text(
            (x + (PANEL_W - text_w) / 2, 20),
            caption,
            fill=(23, 23, 23),
            font=font,
        )

    out = SHOTS / "ng_end_fade_before_after.png"
    canvas.save(out)
    print(f"saved {out}")


if __name__ == "__main__":
    main()
