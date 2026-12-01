#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""一周目第二关「书桌做风筝」切割垫 + 燕子放大前后对照图。

源图：改前那份要事先留档（探针会覆盖同名文件）——
    godot --path . --resolution 1280x720 res://tools/desk_probe.tscn -- --shots --lang=zh
    cp docs/shots/desk_06_kite.png .tmp_analysis/desk_before/     # 改代码之前做
    （改完之后再跑一次探针，出改后的同名图）

产出 docs/shots/desk_scale_before_after.png：
    上排 = 成品落台（无对话框）改前 / 改后
    下排 = 拖到一半有台词时 改前 / 改后
用法：py tools/gen_desk_scale_compare.py
"""

import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHOTS = os.path.join(ROOT, "docs", "shots")
BEFORE = os.path.join(ROOT, ".tmp_analysis", "desk_before")
OUT = os.path.join(SHOTS, "desk_scale_before_after.png")

INK = (28, 28, 30)
PAPER = (246, 246, 244)
GREY = (120, 120, 122)
ACCENT = (36, 92, 138)

CARD_W, CARD_H = 640, 360          # 1280×720 缩一半
TITLE_H, NOTE_H, PAD = 34, 46, 12
COLS = 2
CELL_H = TITLE_H + CARD_H + NOTE_H
SHEET_W = COLS * CARD_W + (COLS + 1) * PAD
SHEET_H = 2 * CELL_H + 2 * PAD + 44


def font(size):
    for path in ("C:/Windows/Fonts/msyh.ttc", "C:/Windows/Fonts/simhei.ttf",
                 "C:/Windows/Fonts/msyhbd.ttc"):
        if os.path.exists(path):
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def cell(sheet, d, x, y, title, note, png):
    d.text((x, y + 4), title, font=font(20), fill=ACCENT)
    img = Image.open(png).convert("RGB").resize((CARD_W, CARD_H), Image.LANCZOS)
    sheet.paste(img, (x, y + TITLE_H))
    d.rectangle([x, y + TITLE_H, x + CARD_W - 1, y + TITLE_H + CARD_H - 1],
                outline=(210, 208, 202), width=1)
    ty = y + TITLE_H + CARD_H + 8
    for line in note:
        d.text((x, ty), line, font=font(15), fill=GREY)
        ty += 20


def main():
    sheet = Image.new("RGB", (SHEET_W, SHEET_H), PAPER)
    d = ImageDraw.Draw(sheet)
    d.text((PAD, 10), "一周目第二关「书桌做风筝」· 切割垫与燕子整体放大到原来的 1.44 倍",
           font=font(22), fill=INK)

    rows = [
        ("成品落台 · 改前（原尺寸）", "垫子 ×0.809 / 燕子 ×0.46", "desk_06_kite.png"),
        ("成品落台 · 改后（×1.44）", "垫子 ×1.165 / 燕子 ×0.6624", None),
    ]
    y = 44
    for title, note, before_png in rows:
        cell(sheet, d, PAD, y, title, [note],
             os.path.join(BEFORE, before_png) if before_png else os.path.join(SHOTS, "desk_06_kite.png"))
        cell(sheet, d, PAD * 2 + CARD_W, y,
             title.replace("成品落台", "有台词时").replace("改前（原尺寸）", "改前").replace("改后（×1.44）", "改后"),
             [note],
             os.path.join(BEFORE, "desk_04_os2.png") if before_png else os.path.join(SHOTS, "desk_04_os2.png"))
        y += CELL_H + PAD

    d.text((PAD, SHEET_H - 26),
           "坐标：垫心固定在 (640,441)；station 由 (0,6) 等比推到 (0,-21.72)，"
           "燕子始终落在垫子同一相对位置（水平居中、偏上）。",
           font=font(15), fill=GREY)
    sheet.save(OUT)
    print("wrote", OUT, sheet.size)


if __name__ == "__main__":
    main()
