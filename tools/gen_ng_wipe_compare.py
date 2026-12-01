#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""二周目第一关「擦毛巾」这一组改动的改前 / 改后对照图。

源图由两个探针出（都必须非 headless，且必须走完整八音盒）：
    godot --path . --resolution 1280x720 res://tools/ng_towel_scale_probe.tscn -- --tag=before|after
    godot --path . --resolution 1280x720 res://tools/ng_wipe_probe.tscn -- --tag=before|after

产出 docs/shots/ng_wipe_before_after.png：
    第一行 = 改前：半透明初始毛巾 / 箭头偏上 / 回位偏 / 丑中间幕 / 下一格带残留
    第二行 = 改后：原图不透明 / 箭头居中 / 回位在胳膊中间 / 纯黑直切 / 下一格干净
"""

import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHOTS = os.path.join(ROOT, "docs", "shots")
OUT = os.path.join(SHOTS, "ng_wipe_before_after.png")

PAPER = (246, 246, 244)
INK = (28, 28, 30)
BAD = (178, 48, 48)
GOOD = (32, 112, 74)

CARD_W, CARD_H = 480, 270      # 1280×720 缩到 480×270
TITLE_H, NOTE_H, PAD = 44, 64, 12
COLS, ROWS = 5, 2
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
F_TITLE = font(18)
F_NOTE = font(15)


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
    d.text((x + 10, y + 11), title, font=F_TITLE, fill=tone)
    sheet.paste(pic, (x, y + TITLE_H))
    d.rectangle((x, y + TITLE_H + CARD_H, x + CARD_W, y + CELL_H),
                fill=(250, 250, 248))
    # 说明文字按宽度折两行
    words = note.split("|")
    for j, w in enumerate(words[:2]):
        d.text((x + 10, y + TITLE_H + CARD_H + 9 + j * 21),
               w, font=F_NOTE, fill=INK)


def main():
    cells = [
        ("改前 · 初始水盆", "IMG_2661 半透明|盆沿深灰线透出来",
         "towel_scale_before_0_draped.png", BAD),
        ("改前 · 擦拭静置", "箭头偏上，穿过毛巾上半部",
         "wipe_before_a_rest.png", BAD),
        ("改前 · 擦完第 1 下", "回位记到半路坐标|每擦一次往上飘",
         "wipe_before_b_after1.png", BAD),
        ("改前 · 转场 0.9s", "2674+2675 抬手素材|灰色大布半透明叠上去",
         "wipe_before_c_t0p9.png", BAD),
        ("改前 · 切到血氧夹 2.4s", "旧版先演 1.7s 抬手幕|2.4s 还压在黑场里",
         "wipe_before_c_t2p4.png", BAD),

        ("改后 · 初始水盆", "直接用 IMG_2658 原图|毛巾不透明",
         "towel_scale_after_0_draped.png", GOOD),
        ("改后 · 擦拭静置", "箭头下移到毛巾 / 前臂中线",
         "wipe_after_a_rest.png", GOOD),
        ("改后 · 擦完第 1 下", "_advance(home) 认终点|三次都回 (500,384)",
         "wipe_after_b_after1.png", GOOD),
        ("改后 · 转场 0.9s", "抬手幕整段删掉|纯黑直切下一格",
         "wipe_after_c_t0p9.png", GOOD),
        ("改后 · 切到血氧夹 2.4s", "上一幕物件当场收掉|下一格已干净露出",
         "wipe_after_c_t2p4.png", GOOD),
    ]
    sheet = Image.new("RGB", (SHEET_W, SHEET_H), PAPER)
    d = ImageDraw.Draw(sheet)
    d.text((PAD + 4, 8), "擦毛巾这一组：半透明 / 回位 / 箭头 / 抬手幕 / 转场残留",
           font=F_HEAD, fill=INK)
    for i, (title, note, name, tone) in enumerate(cells):
        row, col = divmod(i, COLS)
        card(sheet, col, row, title, note, strip(name), tone)
    sheet.save(OUT)
    print("saved", OUT, sheet.size)


if __name__ == "__main__":
    main()
