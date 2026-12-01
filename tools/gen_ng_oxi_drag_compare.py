#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""二周目第一关「血氧夹一次拖到指尖」改前 / 改后对照图。

源图由专用探针出（必须非 headless）：
    godot --path . --resolution 1280x720 res://tools/ng_oxi_drag_probe.tscn -- --tag=before
    godot --path . --resolution 1280x720 res://tools/ng_oxi_drag_probe.tscn -- --tag=after

产出 docs/shots/ng_oxi_drag_before_after.png：
    第一行 = 改前：引导 / 一次拖拽后 / 4 秒后
    第二行 = 改后：引导 / 一次拖拽后 / 4 秒后
探针只做「按住夹子 → 拖到红圈心 → 松手」这一个手势，不先点夹口。
"""

import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHOTS = os.path.join(ROOT, "docs", "shots")
OUT = os.path.join(SHOTS, "ng_oxi_drag_before_after.png")

PAPER = (246, 246, 244)
INK = (28, 28, 30)
GREY = (120, 120, 122)
BAD = (178, 48, 48)
GOOD = (32, 112, 74)

CARD_W, CARD_H = 640, 360      # 1280×720 缩一半
TITLE_H, NOTE_H, PAD = 46, 62, 12
COLS, ROWS = 3, 2
CELL_H = TITLE_H + CARD_H + NOTE_H
SHEET_W = COLS * CARD_W + (COLS + 1) * PAD
SHEET_H = ROWS * CELL_H + (ROWS + 1) * PAD + 40


def font(size):
    for path in ("C:/Windows/Fonts/msyh.ttc", "C:/Windows/Fonts/simhei.ttf",
                 "C:/Windows/Fonts/msyhbd.ttc"):
        if os.path.exists(path):
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


F_HEAD = font(24)
F_TITLE = font(21)
F_NOTE = font(16)


def strip(name):
    im = Image.open(os.path.join(SHOTS, name)).convert("RGB")
    return im.resize((CARD_W, CARD_H), Image.LANCZOS)


def card(sheet, col, row, title, note, pic, tone):
    x = PAD + col * (CARD_W + PAD)
    y = 40 + PAD + row * (CELL_H + PAD)
    d = ImageDraw.Draw(sheet)
    d.rectangle((x, y, x + CARD_W, y + CELL_H), fill=(255, 255, 255),
                outline=(220, 220, 218), width=1)
    d.rectangle((x, y, x + CARD_W, y + TITLE_H), fill=(238, 240, 242))
    d.text((x + 14, y + 10), title, font=F_TITLE, fill=tone)
    sheet.paste(pic, (x, y + TITLE_H))
    d.rectangle((x, y + TITLE_H + CARD_H, x + CARD_W, y + CELL_H),
                fill=(250, 250, 248))
    d.text((x + 14, y + TITLE_H + CARD_H + 10), note, font=F_NOTE, fill=INK)


def main():
    cells = [
        ("改前 · 引导", "红圈+箭头在指尖，夹子在右下 (1062,548)",
         "oxi_drag_before_0_guide.png", INK),
        ("改前 · 一次拖到圈心松手", "step=1 / solved=false；夹子纹丝不动",
         "oxi_drag_before_1_after.png", BAD),
        ("改前 · 4 秒后", "仍卡在同一步，红圈还在，无法继续",
         "oxi_drag_before_2_later.png", BAD),
        ("改后 · 引导", "同样的红圈+箭头，交互已收成一步拖拽",
         "oxi_drag_after_0_guide.png", INK),
        ("改后 · 一次拖到圈心松手", "step=1 / solved=true；红圈即收、已进入收尾",
         "oxi_drag_after_1_after.png", GOOD),
        ("改后 · 4 秒后", "已进入「手放下」格，红圈/气泡/旧夹子全无残留",
         "oxi_drag_after_2_later.png", GOOD),
    ]
    sheet = Image.new("RGB", (SHEET_W, SHEET_H), PAPER)
    d = ImageDraw.Draw(sheet)
    d.text((PAD + 4, 8), "血氧夹：拖到指尖就该成功，然后继续", font=F_HEAD, fill=INK)
    for i, (title, note, name, tone) in enumerate(cells):
        row, col = divmod(i, COLS)
        card(sheet, col, row, title, note, strip(name), tone)
    sheet.save(OUT)
    print("saved", OUT, sheet.size)


if __name__ == "__main__":
    main()
