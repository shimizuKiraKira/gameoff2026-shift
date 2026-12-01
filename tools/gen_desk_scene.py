#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""「书桌做风筝」（一周目 memory_06 / 第二关第一小关）的占位美术。

按第二关草图的比例与位置重画俯拍桌面：左侧两本叠放的泛黄旧教材（书脊微翘），
中央留一大块空白（红色虚线框由 InteractCraft._draw() 运行时画，不烤进底图），
中上漂浮一支毛笔 + 一枚红色小印章，右侧散落几张摊开的宣纸（淡墨字），
左下两条台灯杆曲线，暖黄台灯光从右上方洒下。纸白留白多、速写线稿、轻漫画。

产出（assets/art/stage2/）：
    s2_bg_desk.png       1280×720 桌面底图（覆盖 gen_stage2_assets.py 的旧暖木桌）
    s2_old_book_a.png     200×260  旧教材 A（可点错项）
    s2_old_book_b.png     200×260  旧教材 B（可点错项）

只保证位置、形状、大小，不追求具体美术。
**本脚本要最后跑**：gen_stage2_assets.py 是总表，会重写 s2_bg_desk.png。

用法：python3 tools/gen_desk_scene.py
"""

import math
import os
import random

from gen_sun_scene import ART, INK, PAPER, PENCIL, Sheet, write_png

STAGE2 = os.path.join(ART, "stage2")
W, H = 1280, 720

PAPER_WARM = (253, 249, 238)
WOOD_LINE = (248, 243, 232)
BOOK_PAPER = (242, 228, 190)
BOOK_EDGE = (214, 192, 148)
RED = (206, 78, 62)
LIGHT = (252, 232, 184)


def fill_poly(cv, pts, col, alpha=1.0):
    """扫描线填充多边形（Sheet 只有描边）。"""
    edges = list(zip(pts, pts[1:] + pts[:1]))
    y0 = max(0, int(min(p[1] for p in pts)))
    y1 = min(cv.h - 1, int(max(p[1] for p in pts)) + 1)
    for y in range(y0, y1 + 1):
        fy = y + 0.5
        xs = []
        for (ax, ay), (bx, by) in edges:
            if (ay <= fy < by) or (by <= fy < ay):
                xs.append(ax + (fy - ay) * (bx - ax) / (by - ay))
        xs.sort()
        for i in range(0, len(xs) - 1, 2):
            for x in range(int(xs[i]), int(xs[i + 1]) + 1):
                cv.put(x, y, col, alpha)


def bead(cv, segments, width=4.0, col=INK):
    """一串二次贝塞尔段拼成的自由曲线。"""
    pts = []
    for p0, c, p1 in segments:
        pts += cv.bezier(p0, c, p1, 24)[:-1]
    pts.append(segments[-1][2])
    cv.poly(pts, width, col)


def warm_light(cv):
    """右上方一盏台灯：暖黄光晕 + 四角轻压暗，都直接叠在纸面上。"""
    for y in range(0, H, 2):
        for x in range(0, W, 2):
            d = math.hypot((x - 1090) * 0.92, (y - 40) * 1.18) / 980.0
            a = 0.30 * max(0.0, 1.0 - d) ** 2
            # 离灯越远，压一点暖褐，桌面才有「旧」的味道
            dark = 0.065 * max(0.0, d - 0.42)
            if a > 0.002 or dark > 0.002:
                for dy in (0, 1):
                    for dx in (0, 1):
                        if a > 0.002:
                            cv.put(x + dx, y + dy, LIGHT, a)
                        if dark > 0.002:
                            cv.put(x + dx, y + dy, (166, 142, 108), dark)


def wood_and_paper(cv):
    """极淡的横向木纹 + 纸面颗粒，留白仍然要干净。"""
    rnd = random.Random(20261105)
    for i in range(11):
        y = rnd.uniform(12, H - 12)
        cv.line((0, y), (W, y + rnd.uniform(-8, 8)),
                rnd.uniform(1.0, 2.0), WOOD_LINE)
    for _ in range(16000):
        x, y = rnd.randrange(W), rnd.randrange(H)
        cv.put(x, y, (238, 231, 218), rnd.uniform(0.08, 0.22))


def sheet_paper(cv, pts, seed):
    """一张斜摊的宣纸：淡黄纸面 + 手绘墨边 + 几处淡墨字。"""
    fill_poly(cv, pts, PAPER_WARM, 1.0)
    cv.poly(pts + [pts[0]], 3.6, INK)
    rnd = random.Random(seed)
    cx = sum(p[0] for p in pts) / len(pts)
    cy = sum(p[1] for p in pts) / len(pts)
    for _ in range(7):
        x = cx + rnd.uniform(-85, 85)
        y = cy + rnd.uniform(-52, 52)
        r = rnd.uniform(5, 13)
        cv.ring(x, y, r, r * 0.7, 2.0, (150, 146, 138))
    for i in range(3):
        y = cy - 34 + i * 25
        cv.line((cx - 72, y), (cx + 30 + rnd.uniform(-16, 16), y + 3),
                2.0, (150, 146, 138))


def brush_and_seal(cv):
    """中上一支毛笔（圈 + 杆 + 笔头）与一枚红色小印章。"""
    # 笔杆上端的双圈（草图里那两个圆圈）
    cv.ring(592, 132, 25, 33, 4.2, INK)
    cv.ring(626, 140, 17, 24, 3.4, INK)
    # 杆与笔头
    cv.line((600, 165), (596, 246), 5.0, INK)
    cv.poly([(588, 240), (604, 240), (600, 272)], 3.0, INK)
    # 红色小印章：一枚方印 + 三道落印的红痕
    fill_poly(cv, [(606, 252), (630, 250), (632, 274), (608, 276)], RED, 0.92)
    cv.line((612, 263), (626, 262), 2.4, PAPER_WARM)
    cv.line((619, 256), (619, 271), 2.4, PAPER_WARM)
    for i in range(3):
        cv.line((640 + i * 2, 268 + i * 14), (662 + i * 2, 266 + i * 14),
                3.4, RED)


def lamp_arm(cv):
    """左下两条交叉曲线：俯拍时台灯的支架压在桌角。"""
    bead(cv, [((96, 690), (188, 500), (286, 344)),
              ((286, 344), (304, 318), (318, 300))], 4.2)
    bead(cv, [((196, 690), (176, 520), (300, 344)),
              ((300, 344), (310, 330), (318, 300))], 3.6)
    cv.line((286, 344), (318, 300), 3.2, INK)


def build_desk():
    cv = Sheet(W, H)
    cv.buf[:] = bytes((PAPER[0], PAPER[1], PAPER[2], 255)) * (W * H)
    wood_and_paper(cv)
    warm_light(cv)

    # 右侧散落的宣纸（草图：一张压着一张，斜放，占右半边上沿）
    sheet_paper(cv, [(750, 96), (1006, 128), (974, 306), (716, 268)], 11)
    sheet_paper(cv, [(846, 246), (1148, 292), (1120, 540), (818, 486)], 23)

    brush_and_seal(cv)
    lamp_arm(cv)
    return cv


def build_old_book(seed, tilt):
    """一本泛黄旧教材：封面、翘起的书脊、露出的书页、几笔占位字。"""
    w, h = 200, 260
    cv = Sheet(w, h)
    rnd = random.Random(seed)
    k = tilt
    top = [(28 + k, 26), (176 + k, 18), (184 - k, 224), (36 - k, 236)]
    # 书页先垫在下面，边缘露出一道白
    pages = [(34 + k, 30), (184 + k, 22), (190 - k, 226), (42 - k, 238)]
    fill_poly(cv, pages, (250, 247, 238), 1.0)
    cv.poly(pages + [pages[0]], 3.0, INK)
    fill_poly(cv, top, BOOK_PAPER, 1.0)
    cv.poly(top + [top[0]], 4.0, INK)
    # 翘起的书脊：左缘两道弧
    bead(cv, [((28 + k, 26), (10 + k, 90), (20 + k, 150)),
              ((20 + k, 150), (14 + k, 200), (36 - k, 236))], 3.4, BOOK_EDGE)
    cv.line((40 + k, 30), (48 - k, 232), 2.4, BOOK_EDGE)
    # 封面上的占位字（不写具体字，几笔墨痕即可）
    for i in range(3):
        y = 74 + i * 40
        cv.line((78, y), (148 + rnd.uniform(-10, 10), y - 4), 3.6, INK)
    cv.ring(112, 196, 14, 14, 2.6, (170, 150, 116))
    # 泛黄斑
    for _ in range(900):
        x, y = rnd.randrange(36, 178), rnd.randrange(24, 230)
        cv.put(x, y, (206, 182, 138), rnd.uniform(0.05, 0.18))
    return cv


def main():
    os.makedirs(STAGE2, exist_ok=True)
    write_png(os.path.join(STAGE2, "s2_bg_desk.png"), build_desk())
    write_png(os.path.join(STAGE2, "s2_old_book_a.png"), build_old_book(7, 6))
    write_png(os.path.join(STAGE2, "s2_old_book_b.png"), build_old_book(19, -7))
    print("desk scene assets ->", STAGE2)


if __name__ == "__main__":
    main()
