# -*- coding: utf-8 -*-
"""血氧夹落位换底图的「失焦过渡」对照条。

松手之后的时间线（探针 oxi_drag_probe 实拍）：
    0.00  松手，夹子落位补间开始
    0.20  画面开始失焦
    0.46  糊到峰值，同帧换底图 + 收夹子本体
    1.08  对焦完成，手上已经"长"出画好的夹子

用法:
    python tools/gen_ng_oxi_blur_compare.py
输出:
    docs/shots/ng_oxi_blur_seq.png
"""
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHOTS = os.path.join(ROOT, "docs", "shots")
OUT = os.path.join(SHOTS, "ng_oxi_blur_seq.png")

TAG = "blur1"
FRAMES = [
    ("oxi_drag_%s_1_inslot.png" % TAG, "t=0.00  松手落位（清晰）"),
    ("oxi_drag_%s_2_blur.png" % TAG, "t=0.34  失焦中"),
    ("oxi_drag_%s_2_swap.png" % TAG, "t=0.50  峰值·换底图"),
    ("oxi_drag_%s_2_settled.png" % TAG, "t=1.20  对焦完成"),
]

W, H = 1280, 720
COLS = 2
CELL_W, CELL_H = W // COLS, H // COLS
PAD = 8
BAR = 34
FONT = ImageFont.truetype("C:/Windows/Fonts/msyh.ttc", 18)


def main() -> None:
    canvas = Image.new("RGB", (W, H), (24, 24, 24))
    draw = ImageDraw.Draw(canvas)
    for i, (name, caption) in enumerate(FRAMES):
        path = os.path.join(SHOTS, name)
        if not os.path.exists(path):
            print("[miss]", name)
            continue
        im = Image.open(path).convert("RGB").resize((CELL_W, CELL_H), Image.LANCZOS)
        x = (i % COLS) * CELL_W
        y = (i // COLS) * CELL_H
        canvas.paste(im, (x, y))
        draw.rectangle([x, y + CELL_H - BAR, x + CELL_W, y + CELL_H], fill=(0, 0, 0))
        draw.text((x + PAD + 2, y + CELL_H - BAR + 6), caption,
                  fill=(255, 255, 255), font=FONT)
    canvas.save(OUT)
    print("saved ->", os.path.relpath(OUT, ROOT))


if __name__ == "__main__":
    main()
