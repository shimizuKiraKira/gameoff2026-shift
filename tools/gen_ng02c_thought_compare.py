#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""二周目第二关收尾 · 缴费室爸爸台词「脑内浮字」改前 / 改后对照图。

源图（都在 docs/shots/，改前是 12-01 19:25 的散字定稿样张，改后由
`ng02c_nurse_probe.tscn -- --tag=after` 出）：
    n2g_why_zh_ss3.png  改前：「为什么」拆成三单字、乱序、三档字号
    n2_why_after.png    改后：整句一起出现，字号减半，随机位置
    n3_dad_fix.png      改前：六句走爸爸那只无勾气泡
    n3_dad_after.png    改后：六句也是脑内浮字，无对话框

产出 docs/shots/ng02c_thought_before_after.png。
"""

import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHOTS = os.path.join(ROOT, "docs", "shots")
OUT = os.path.join(SHOTS, "ng02c_thought_before_after.png")

PAPER = (246, 246, 244)
INK = (28, 28, 30)
BAD = (178, 48, 48)
GOOD = (32, 112, 74)

CARD_W, CARD_H = 640, 360      # 1280×720 缩到 640×360
TITLE_H, NOTE_H, PAD = 44, 64, 12
COLS, ROWS = 2, 2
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
    for j, w in enumerate(note.split("|")[:2]):
        d.text((x + 10, y + TITLE_H + CARD_H + 9 + j * 21),
               w, font=F_NOTE, fill=INK)


def main():
    sheet = Image.new("RGB", (SHEET_W, SHEET_H), PAPER)
    d = ImageDraw.Draw(sheet)
    d.text((PAD, 9), "NG2 缴费室 · 爸爸台词改前 / 改后对照（2026-12-01）",
           font=F_HEAD, fill=INK)

    card(sheet, 0, 0, "改前①：「为什么」拆单字",
         "为 / 什 / 么 乱序浮出，三档字号 96/64/48|散在固定三区，仍是「演出字」不是心声",
         strip("n2g_why_zh_ss3.png"), BAD)
    card(sheet, 1, 0, "改后①：整句一起出现",
         "「为什么……」整句一次浮现，字号 74→37→30|全屏随机落位、连续上浮漂移、自己淡掉，无对话框",
         strip("n2_why_after.png"), GOOD)

    card(sheet, 0, 1, "改前②：六句走爸爸气泡",
         "我的乖宝… / 爸爸挣钱… 等六句逐句点过去|无勾对话框，是「说出来的话」",
         strip("n3_dad_fix.png"), BAD)
    card(sheet, 1, 1, "改后②：六句也是脑内浮字",
         "七句全屏撒开、互不重叠、此起彼伏、自己消失|气泡全程 idle，模拟脑中所想（护士那句仍保留气泡）",
         strip("n3_dad_after.png"), GOOD)

    sheet.save(OUT)
    print("saved:", OUT, sheet.size)


if __name__ == "__main__":
    main()
