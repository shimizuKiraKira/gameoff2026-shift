#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""二周目第一关「毛巾实化尺寸」改前 / 改后对照图。

源图由专用探针出（必须非 headless，且不能跳八音盒）：
    godot --path . --resolution 1280x720 res://tools/ng_towel_scale_probe.tscn -- --tag=before
    godot --path . --resolution 1280x720 res://tools/ng_towel_scale_probe.tscn -- --tag=after

产出 docs/shots/ng_towel_scale_before_after.png：
    第一行 = 参照（点击前的搭沿毛巾）/ 改前折叠态 / 改后折叠态
    第二行 = 数值说明 / 改前拖动中 / 改后拖动中
每张只取画面上半格（原图 y 0..300，水盆与毛巾都在这一带）。
"""

import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHOTS = os.path.join(ROOT, "docs", "shots")
OUT = os.path.join(SHOTS, "ng_towel_scale_before_after.png")

INK = (28, 28, 30)
PAPER = (246, 246, 244)
GREY = (120, 120, 122)
ACCENT = (36, 92, 138)

CARD_W, CARD_H = 640, 150          # 1280×720 缩一半后裁上半格
TITLE_H, NOTE_H, PAD = 48, 62, 12
COLS = 3
CELL_H = TITLE_H + CARD_H + NOTE_H
SHEET_W = COLS * CARD_W + (COLS + 1) * PAD
SHEET_H = 2 * CELL_H + 3 * PAD + 34


def font(size):
    for path in ("C:/Windows/Fonts/msyh.ttc", "C:/Windows/Fonts/simhei.ttf",
                 "C:/Windows/Fonts/msyhbd.ttc"):
        if os.path.exists(path):
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


F_TITLE = font(22)
F_NOTE = font(17)
F_SMALL = font(16)
F_HEAD = font(24)


def strip(name):
    """整幅缩到 640×360，再取上半格 y 0..150。"""
    im = Image.open(os.path.join(SHOTS, name)).convert("RGB")
    im = im.resize((640, 360), Image.LANCZOS)
    return im.crop((0, 0, CARD_W, CARD_H))


def card(sheet, col, row, title, note, pic, accent=False):
    x = PAD + col * (CARD_W + PAD)
    y = 34 + PAD + row * (CELL_H + PAD)
    d = ImageDraw.Draw(sheet)
    d.rectangle((x, y, x + CARD_W, y + CELL_H), fill=(255, 255, 255),
                outline=(214, 214, 212), width=1)
    bar = (222, 235, 245) if accent else (238, 238, 236)
    d.rectangle((x, y, x + CARD_W, y + TITLE_H), fill=bar)
    d.text((x + 14, y + 11), title, fill=ACCENT if accent else INK, font=F_TITLE)
    if pic is not None:
        sheet.paste(pic, (x, y + TITLE_H))
    d.rectangle((x, y + TITLE_H + CARD_H, x + CARD_W, y + CELL_H),
                fill=(250, 250, 249))
    d.text((x + 14, y + TITLE_H + CARD_H + 12), note, fill=GREY, font=F_NOTE)


def main():
    sheet = Image.new("RGB", (SHEET_W, SHEET_H), PAPER)
    d = ImageDraw.Draw(sheet)
    d.text((PAD + 4, 6), "二周目第一关 · 毛巾「点击后实化」尺寸对照",
           fill=INK, font=F_HEAD)

    card(sheet, 0, 0, "参照｜点击前：搭在盆沿的毛巾（与背景融为一体）",
         "IMG_2661 内容 420×311 × 0.52 → 画面 218×162",
         strip("towel_scale_before_0_draped.png"))
    card(sheet, 1, 0, "改前｜点击后：可拖动的折叠毛巾",
         "IMG_2660 内容 196×204 × 0.52 → 画面 102×106（缩水一半）",
         strip("towel_scale_before_1_folded.png"))
    card(sheet, 2, 0, "改后｜点击后：可拖动的折叠毛巾",
         "IMG_2660 × 0.92 → 画面 180×188（与参照体量相当）",
         strip("towel_scale_after_1_folded.png"), accent=True)

    card(sheet, 0, 1, "换算｜为什么取 0.92",
         "搭沿态保持 0.52 不动，只改折叠态", None)
    # 这一格没有图：说明文字排在原本放图的那块空白里，别压到底部注释上
    x = PAD
    y = 34 + PAD + (CELL_H + PAD) + TITLE_H + 16
    for i, line in enumerate((
            "折叠态 scale 0.52 → 0.92（放大 1.77×）",
            "搭沿 35.3k px² ≒ 折叠 33.9k px²",
            "cloth.position.y = 41 − 104 + 121×scale",
            "            = 48.32（顶边钉在框内沿）",
            "抓取框 body_hit (56,58) → (100,128)",
    )):
        d.text((x + 14, y + i * 26), line, fill=INK, font=F_NOTE)

    card(sheet, 1, 1, "改前｜拖动中（按住不放）",
         "拖动全过程尺寸不变，只是明显偏小",
         strip("towel_scale_before_2_dragging.png"))
    card(sheet, 2, 1, "改后｜拖动中（按住不放）",
         "抓取点跟随方块中心，拖动时不跳位",
         strip("towel_scale_after_2_dragging.png"), accent=True)

    sheet.save(OUT)
    print("->", OUT, sheet.size)


if __name__ == "__main__":
    main()
