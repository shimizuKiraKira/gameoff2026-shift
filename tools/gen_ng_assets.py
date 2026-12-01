#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《甜梦》第二周目 · 第一关「病房里的手」占位素材生成器（零第三方依赖）。

产出：
    assets/art/ng/     ng_ 前缀的黑白手绘占位图（1280×720 画布坐标系）
    assets/audio/      bgm_ng_hands / amb_ng_picu / amb_ng_monitor / sfx_ng_*

**全篇黑白**：所有颜色都是等值灰（r=g=b），靠明度分层，不靠色相。
**不复用任何一周目的曲子**：bgm_ng_hands 是另写的一条 A 小调八音盒。

用法：
    python3 tools/gen_ng_assets.py
"""

import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

from gen_stage2_assets import Canvas, write_png, write_wav  # noqa: E402
from gen_audio import biquad_bandpass, biquad_lowpass, musicbox_bell  # noqa: E402

ROOT = os.path.dirname(HERE)
ART_DIR = os.path.join(ROOT, "assets", "art", "ng")
AUDIO_DIR = os.path.join(ROOT, "assets", "audio")

SR = 44100
TAU = math.pi * 2.0

# ---------------------------------------------------------------- 等值灰

PAPER = (0.93, 0.93, 0.92)
WALL_HI = (0.815, 0.815, 0.81)
WALL_LO = (0.735, 0.735, 0.73)
FLOOR = (0.695, 0.695, 0.69)
FLOOR_LINE = (0.61, 0.61, 0.605)
CLOTH = (0.96, 0.96, 0.955)
CLOTH_SH = (0.86, 0.86, 0.855)
SKIN = (0.885, 0.885, 0.88)
SKIN_SH = (0.79, 0.79, 0.785)
# 第二关的手：直接躺在被单（0.96）上，用第一关那一档会糊成一片。
# 单独一档更暗的皮肤，专门给"压在白被单上的手"用。
SKIN2 = (0.845, 0.845, 0.84)
SKIN2_SH = (0.705, 0.705, 0.70)
INK = (0.17, 0.17, 0.175)
INK_SOFT = (0.34, 0.34, 0.345)
GREY = (0.62, 0.62, 0.615)
METAL = (0.55, 0.55, 0.545)
GLASS = (0.88, 0.88, 0.885)


# ---------------------------------------------------------------- 画笔

def ink(c, pts, r=2.0, alpha=0.55, color=INK, jitter=0.0, seed=1):
    """手绘线：沿折线撒圆点，可选极轻的抖动（抖动的线才不像 CAD 图）。"""
    rnd = random.Random(seed)
    for i in range(len(pts) - 1):
        x0, y0 = pts[i]
        x1, y1 = pts[i + 1]
        d = math.hypot(x1 - x0, y1 - y0)
        steps = max(1, int(d / max(r * 0.55, 1.0)))
        for k in range(steps + 1):
            t = k / float(steps)
            jx = (rnd.random() - 0.5) * jitter
            jy = (rnd.random() - 0.5) * jitter
            c.ellipse(x0 + (x1 - x0) * t + jx, y0 + (y1 - y0) * t + jy,
                      r, r, color, alpha, 1.3)


def outline(c, pts, r=2.0, alpha=0.5, seed=3):
    ink(c, pts + [pts[0]], r, alpha, INK, 0.8, seed)


def wash(c, cx, cy, rx, ry, alpha=0.10, color=INK):
    """一层很薄的墨：用来压体积，不用渐变。"""
    c.ellipse(cx, cy, rx, ry, color, alpha, max(rx, ry) * 0.28)


def grain(c, amount=0.012, seed=7, size=1):
    """纸颗粒：整张撒极淡的墨点。"""
    rnd = random.Random(seed)
    n = int(c.w * c.h * amount * 0.02)
    for _ in range(n):
        x = rnd.randrange(0, c.w)
        y = rnd.randrange(0, c.h)
        c.ellipse(x, y, size, size, INK, rnd.uniform(0.03, 0.10), 1.0)


def save_png(name, canvas):
    os.makedirs(ART_DIR, exist_ok=True)
    path = os.path.join(ART_DIR, name + ".png")
    write_png(path, canvas.w, canvas.h, canvas.to_bytes())
    print("  art  ->", os.path.relpath(path, ROOT))


# ---------------------------------------------------------------- 背景


def fade_top(c, y1):
    """把画布顶端 [0, y1) 的 alpha 乘上 0→1 的 smoothstep 坡。"""
    w, h = c.w, c.h
    for y in range(0, min(int(y1), h)):
        k = y / float(max(1.0, y1))
        k = k * k * (3.0 - 2.0 * k)
        for x in range(w):
            c.px[(y * w + x) * 4 + 3] *= k


def fade_bottom(c, y0):
    """把画布底端 [y0, h) 的 alpha 乘上 1→0 的 smoothstep 坡。

    前臂、肩胸这类"本来就该出画"的东西，末端不能是一条硬切的直线 ——
    贴到浅色纸上就是一块亮矩形。这里直接 alpha 坡掉。
    """
    w, h = c.w, c.h
    for y in range(max(0, int(y0)), h):
        k = (h - 1 - y) / float(max(1.0, h - y0))
        k = k * k * (3.0 - 2.0 * k)
        for x in range(w):
            c.px[(y * w + x) * 4 + 3] *= k


def fade_left(c, x1):
    """把画布左侧 [0, x1) 的 alpha 乘上 0→1 的 smoothstep 坡。

    手臂的肘端、被子的侧边不能是一条硬切的直线 —— 它们要么该"藏进"
    身体/床沿里，要么该自然淡出。在 PNG 里直接把 alpha 坡掉是最稳的一层。
    """
    w, h = c.w, c.h
    for y in range(h):
        row = y * w
        for x in range(0, min(int(x1), w)):
            k = x / float(max(1.0, x1))
            k = k * k * (3.0 - 2.0 * k)
            c.px[(row + x) * 4 + 3] *= k


def fade_right(c, x0):
    """把画布右侧 [x0, w) 的 alpha 乘上 1→0 的 smoothstep 坡。"""
    w, h = c.w, c.h
    for y in range(h):
        row = y * w
        for x in range(max(0, int(x0)), w):
            k = (w - 1 - x) / float(max(1.0, w - x0))
            k = k * k * (3.0 - 2.0 * k)
            c.px[(row + x) * 4 + 3] *= k


def make_bg_ward():
    """PICU 单间：左边留给床，右边是窗 / 监护仪 / 输液架 / 床旁柜。

    床、被、手臂都是独立贴图 —— 它们要动（被子往上拖、手臂要擦），
    烤进背景就动不了了。
    """
    w, h = 1280, 720
    c = Canvas(w, h)
    c.fill_rect(0, 0, w, h, PAPER)

    # 墙：上浅下深，只用明度
    for y in range(0, 474):
        k = y / 474.0
        g = WALL_HI[0] + (WALL_LO[0] - WALL_HI[0]) * (k ** 0.85)
        c.fill_rect(0, y, w, y + 1, (g, g, g))
    # 墙裙 / 地脚线
    c.fill_rect(0, 466, w, 476, (0.60, 0.60, 0.595))
    ink(c, [(0, 466), (w, 466)], 1.6, 0.35)
    ink(c, [(0, 476), (w, 476)], 1.6, 0.30)

    # 地面
    for y in range(476, h):
        k = (y - 476) / float(h - 476)
        g = FLOOR[0] + (0.63 - FLOOR[0]) * k
        c.fill_rect(0, y, w, y + 1, (g, g, g))
    for i in range(5):
        y = 510 + i * 48
        ink(c, [(0, y), (w, y)], 1.0, 0.10, FLOOR_LINE)

    # 窗：外面是灰白的天，没有太阳
    wx0, wy0, wx1, wy1 = 806, 78, 1122, 338
    c.rect(wx0 - 10, wy0 - 10, wx1 + 10, wy1 + 10, (0.66, 0.66, 0.655), 0.55, 3.0)
    c.fill_rect(wx0, wy0, wx1, wy1, GLASS)
    c.fill_rect(wx0, wy0, wx1, wy0 + 96, (0.905, 0.905, 0.90))
    ink(c, [(wx0, wy0 + 96), (wx1, wy0 + 96)], 1.2, 0.22)
    # 窗棂
    ink(c, [(wx0, wy0), (wx1, wy0)], 2.4, 0.55)
    ink(c, [(wx0, wy1), (wx1, wy1)], 2.4, 0.55)
    ink(c, [(wx0, wy0), (wx0, wy1)], 2.4, 0.55)
    ink(c, [(wx1, wy0), (wx1, wy1)], 2.4, 0.55)
    ink(c, [((wx0 + wx1) * 0.5, wy0), ((wx0 + wx1) * 0.5, wy1)], 3.0, 0.45)
    # 玻璃上两片极淡的反光
    c.poly([(wx0 + 18, wy1 - 20), (wx0 + 86, wy0 + 14), (wx0 + 132, wy0 + 14),
            (wx0 + 64, wy1 - 20)], (1.0, 1.0, 1.0), 0.22)

    # 输液架：在画面最右侧边缘，先画，让柜子挡住下半截
    px = 1244.0
    ink(c, [(px, 196), (px, 716)], 2.2, 0.55)
    ink(c, [(px - 34, 716), (px + 34, 716)], 1.8, 0.40)
    ink(c, [(px - 26, 716), (px - 26, 700)], 1.4, 0.30)
    ink(c, [(px + 26, 716), (px + 26, 700)], 1.4, 0.30)
    ink(c, [(px - 18, 196), (px + 18, 196)], 2.0, 0.50)
    # 输液袋：只给袋子、标签、滴斗，不写任何药名
    c.rrect(px - 26, 202, px + 26, 292, 9.0, (0.90, 0.90, 0.895), 0.75, 1.6)
    outline(c, [(px - 26, 210), (px - 26, 284), (px + 26, 284), (px + 26, 210)], 1.2, 0.40)
    c.rect(px - 20, 226, px + 20, 250, (0.99, 0.99, 0.985), 0.85, 1.2)
    ink(c, [(px - 14, 234), (px + 8, 234)], 1.2, 0.30)
    ink(c, [(px - 14, 242), (px + 2, 242)], 1.2, 0.22)
    # 滴斗
    c.ellipse(px, 312, 11, 20, (0.86, 0.86, 0.855), 0.8)
    c.ellipse(px, 318, 4, 5, (0.35, 0.35, 0.35), 0.55)
    # 管路：从滴斗垂下去，绕过柜子边
    ink(c, [(px, 332), (px - 6, 360), (px - 22, 392), (px - 40, 424), (px - 62, 452)],
        1.5, 0.40, INK_SOFT)

    # 监护仪：只露屏幕的一角和几根导线（不展示完整面板）
    mx0, my0, mx1, my1 = 1148, 26, 1292, 176
    c.rrect(mx0, my0, mx1, my1, 8.0, (0.40, 0.40, 0.395), 0.72, 1.4)
    c.rrect(mx0 + 10, my0 + 10, mx1 - 6, my1 - 34, 4.0, (0.13, 0.13, 0.135), 0.85, 1.2)
    # 屏幕里一条平直的节律线 + 两处无法辨认的读数（只给"有读数"，不给内容）
    pts = []
    for i in range(0, 116, 2):
        y = my0 + 46 + math.sin(i * 0.06) * 1.6
        if 44 < i < 52:
            y -= 13
        elif 52 <= i < 58:
            y += 6
        pts.append((mx0 + 18 + i, y))
    ink(c, pts, 1.3, 0.80, (0.90, 0.90, 0.895))
    ink(c, [(mx0 + 20, my0 + 96), (mx0 + 46, my0 + 96)], 2.6, 0.55, (0.86, 0.86, 0.855))
    ink(c, [(mx0 + 20, my0 + 108), (mx0 + 38, my0 + 108)], 2.2, 0.40, (0.80, 0.80, 0.795))
    # 导线：从机器下缘垂到床边
    ink(c, [(mx0 + 22, my1 - 26), (mx0 + 6, 214), (mx0 - 26, 258), (mx0 - 70, 300)],
        1.4, 0.32, INK_SOFT)

    # 床旁柜：从画面右侧一直到地，台面 y=430（物件都摆在 430 这条线上）
    cx0, cx1 = 900, 1290
    c.rect(cx0, 430, cx1, 720, (0.76, 0.76, 0.755), 0.80, 2.0)
    c.fill_rect(cx0, 430, cx1, 446, (0.60, 0.60, 0.595))
    ink(c, [(cx0, 430), (cx1, 430)], 2.6, 0.62)
    ink(c, [(cx0, 446), (cx1, 446)], 2.0, 0.45)
    ink(c, [(cx0, 430), (cx0, 720)], 2.0, 0.40)
    ink(c, [(cx1, 430), (cx1, 720)], 2.0, 0.40)
    ink(c, [(cx0, 560), (cx1, 560)], 1.6, 0.28)
    for yy in (487, 620):
        c.rrect((cx0 + cx1) * 0.5 - 30, yy, (cx0 + cx1) * 0.5 + 30, yy + 8, 3.0,
                (0.54, 0.54, 0.535), 0.50, 1.0)
    # 柜子的影子
    wash(c, (cx0 + cx1) * 0.5, 470, (cx1 - cx0) * 0.5, 26, 0.10)

    # 窗光落在地上：一团很淡的亮
    c.ellipse(880, 600, 330, 120, (1.0, 1.0, 1.0), 0.10)

    c.vignette(INK, 0.26, 2.2)
    grain(c, 0.9, 11)
    return c


# ---------------------------------------------------------------- 床与孩子

def make_bed():
    """床 + 枕头 + 糖糖的头和上半身（侧脸、闭眼）。

    画布 960×320，放在场景 (0, 400) —— 所以贴图里的 (0,0) 对应世界 (0,400)。
    贴图必须比背景「亮一档、描一道边」，否则在浅灰的墙上完全读不出形状。
    """
    w, h = 960, 320
    c = Canvas(w, h)

    # 床垫（整块最亮的东西）
    c.rrect(8, 118, 952, 318, 26.0, (0.975, 0.975, 0.97), 1.0, 1.4)
    outline(c, [(34, 122), (930, 122), (948, 150), (948, 300), (930, 314),
                (30, 314), (12, 300), (12, 150)], 2.6, 0.55)
    # 床沿的厚度
    c.fill_rect(12, 300, 948, 318, (0.80, 0.80, 0.795))
    ink(c, [(12, 300), (948, 300)], 2.0, 0.45)
    # 床单的褶
    for i in range(4):
        y = 168 + i * 36
        ink(c, [(110 + i * 20, y), (880 - i * 16, y - 7)], 1.4, 0.14, CLOTH_SH)

    # 枕头
    c.rrect(28, 18, 270, 138, 38.0, (0.995, 0.995, 0.99), 1.0, 1.4)
    outline(c, [(56, 22), (244, 22), (266, 46), (266, 112), (244, 134),
                (56, 134), (34, 112), (34, 46)], 2.4, 0.45)
    ink(c, [(60, 104), (124, 120), (210, 112)], 1.6, 0.20, CLOTH_SH)

    # 头（侧脸朝上，闭着眼）
    c.ellipse(236, 96, 74, 66, SKIN, 1.0, 2.0)
    # 头发：一大片暗，压住上半个头
    c.poly([(164, 100), (166, 58), (196, 28), (240, 18), (282, 28), (300, 54),
            (302, 80), (284, 56), (244, 42), (204, 50), (178, 74)],
           (0.34, 0.34, 0.345), 0.88)
    c.ellipse(216, 62, 48, 30, (0.34, 0.34, 0.345), 0.80)
    ink(c, [(170, 98), (170, 60), (198, 30), (240, 20), (280, 30), (298, 56)],
        2.2, 0.55)
    # 闭着的眼：一条轻弧 + 一点睫毛
    ink(c, [(256, 94), (270, 99), (284, 94)], 1.8, 0.62)
    ink(c, [(284, 94), (291, 99)], 1.2, 0.40)
    # 鼻 / 嘴 / 耳
    ink(c, [(296, 108), (303, 118), (293, 122)], 1.5, 0.44)
    ink(c, [(272, 134), (290, 135)], 1.5, 0.42)
    ink(c, [(206, 104), (199, 118), (208, 130)], 1.6, 0.38)
    # 脖子与肩
    c.poly([(276, 140), (322, 132), (366, 156), (352, 198), (282, 192)],
           SKIN, 0.98)
    ink(c, [(280, 148), (322, 144), (352, 164)], 1.4, 0.28)

    # 上半身（在被子下面，只留一点体积）
    c.poly([(330, 140), (450, 166), (580, 206), (710, 246), (750, 300),
            (330, 300)], (0.90, 0.90, 0.895), 0.75)
    ink(c, [(350, 160), (580, 216), (730, 262)], 1.2, 0.12, CLOTH_SH)

    # 床沿的暗
    wash(c, 480, 320, 470, 22, 0.16)
    grain(c, 0.4, 23)
    return c


def make_arm():
    """糖糖的右手前臂与手（没有留置针）。画布 380×140，放在场景 (380, 480)。"""
    w, h = 380, 140
    c = Canvas(w, h)
    # 前臂
    ink(c, [(14, 86), (120, 76), (216, 68), (280, 64)], 23.0, 0.94, SKIN)
    # 下缘的暗（体积）
    ink(c, [(14, 100), (120, 90), (216, 82), (280, 78)], 6.0, 0.45, SKIN_SH)
    # 上缘的线
    ink(c, [(14, 72), (120, 62), (216, 54), (280, 50)], 1.8, 0.42)
    ink(c, [(14, 100), (122, 90), (218, 82), (282, 78)], 1.4, 0.26)
    # 手腕 / 手背
    c.ellipse(306, 62, 44, 29, SKIN, 1.0, 1.6)
    ink(c, [(284, 40), (308, 34), (334, 44)], 1.6, 0.34)
    # 四根手指（微微蜷着）
    for i in range(4):
        y = 46 + i * 11
        ink(c, [(330, y), (366, y + 5)], 5.6, 0.96, SKIN)
        ink(c, [(330, y - 5), (366, y)], 1.1, 0.26)
    # 拇指
    ink(c, [(296, 46), (310, 28), (332, 24)], 6.6, 0.96, SKIN)
    ink(c, [(296, 40), (312, 22), (332, 18)], 1.0, 0.24)
    # 手背上一根极淡的血管
    ink(c, [(288, 70), (308, 66), (326, 70)], 1.0, 0.12, INK_SOFT)
    grain(c, 0.3, 31)
    # 肘端淡出：手臂从身体/被沿里"长出来"，而不是一块悬空的圆头
    fade_left(c, 185)
    return c


def column_fill(c, x0, x1, top_fn, y_bottom, color, alpha=1.0):
    """按列填充：每一列的顶边由 top_fn(x) 给出。

    用它代替「上缘是波浪」的多边形 —— Canvas.poly 是 2x2 采样 + 逐边求交，
    顶点一多（70 个）就要跑几千万次循环，几十秒出不来。
    """
    for x in range(max(0, x0), min(c.w, x1)):
        top = max(0, int(top_fn(x + 0.5)))
        for y in range(top, min(c.h, y_bottom)):
            c.blend(x, y, color, alpha)


def make_sheet():
    """被子：画布 700×200，放在场景 (220, 545)。上缘是被掀开的状态（腰侧）。"""
    w, h = 700, 200
    c = Canvas(w, h)

    def top_at(x):
        return 26.0 + math.sin(x * 0.017) * 7.0 + math.sin(x * 0.05) * 2.0

    column_fill(c, 0, w, top_at, h, (0.885, 0.885, 0.88), 0.99)
    top = [(x, top_at(x)) for x in range(0, w + 1, 8)]
    # 上缘的厚度与阴影
    ink(c, top, 2.8, 0.62)
    ink(c, [(x, y + 10) for x, y in top], 2.0, 0.20, CLOTH_SH)
    # 褶：几条顺着拉拽方向的长线
    for i in range(5):
        x = 40 + i * 140
        ink(c, [(x, 44 + i * 4), (x + 12, 110), (x - 4, 190)], 1.2, 0.12, CLOTH_SH)
    for i in range(3):
        y = 70 + i * 40
        ink(c, [(20, y), (w - 30, y - 8)], 1.0, 0.08, CLOTH_SH)
    grain(c, 0.35, 41)
    # 左右两条边淡出：被子铺在床上，没有"一块布的边界"
    fade_left(c, 80)
    fade_right(c, w - 80)
    return c


# ---------------------------------------------------------------- 物件

def make_musicbox_body():
    w, h = 160, 110
    c = Canvas(w, h)
    c.rrect(6, 26, 154, 104, 10.0, (0.55, 0.55, 0.545), 1.0, 1.6)
    c.fill_rect(10, 30, 150, 100, (0.63, 0.63, 0.625))
    # 木纹
    for i in range(4):
        ink(c, [(14, 46 + i * 15), (146, 44 + i * 15)], 1.0, 0.16, (0.28, 0.28, 0.285))
    outline(c, [(6, 104), (6, 30), (154, 30), (154, 104)], 2.2, 0.75)
    # 正面的小铜牌（旧物）
    c.rrect(62, 72, 98, 92, 3.0, (0.86, 0.86, 0.855), 0.85, 1.0)
    ink(c, [(68, 80), (92, 80)], 1.0, 0.30)
    ink(c, [(68, 86), (86, 86)], 1.0, 0.22)
    grain(c, 0.3, 51)
    return c


def make_musicbox_lid():
    w, h = 160, 60
    c = Canvas(w, h)
    c.rrect(4, 6, 156, 54, 8.0, (0.60, 0.60, 0.595), 1.0, 1.6)
    c.fill_rect(8, 10, 152, 50, (0.72, 0.72, 0.715))
    outline(c, [(4, 52), (4, 12), (156, 12), (156, 52)], 2.2, 0.72)
    # 那道浅色划痕（策划书 2.4 明确要求盒盖上有）
    ink(c, [(42, 22), (96, 34)], 1.4, 0.55, (0.99, 0.99, 0.985))
    ink(c, [(44, 24), (94, 35)], 1.0, 0.28, INK_SOFT)
    grain(c, 0.3, 53)
    return c


def make_musicbox_key():
    w, h = 70, 70
    c = Canvas(w, h)
    c.ellipse(35, 34, 24, 24, (0.52, 0.52, 0.515), 0.95)
    c.ellipse(35, 34, 17, 17, (0.40, 0.40, 0.395), 0.95)
    c.ellipse(35, 34, 8, 8, (0.16, 0.16, 0.165), 0.95)
    ink(c, [(35, 10), (35, 16)], 2.0, 0.35)
    ink(c, [(35, 52), (35, 58)], 2.0, 0.35)
    ink(c, [(10, 34), (16, 34)], 2.0, 0.35)
    ink(c, [(54, 34), (60, 34)], 2.0, 0.35)
    grain(c, 0.3, 57)
    return c


def make_towel():
    """叠着的凉毛巾：一条垂下的一角，让它在盆沿上读得出来。"""
    w, h = 170, 110
    c = Canvas(w, h)
    # 主体
    c.poly([(12, 26), (140, 14), (158, 58), (150, 92), (22, 100)],
           (0.975, 0.975, 0.97), 0.99)
    # 垂下来的一角
    c.poly([(150, 60), (166, 96), (134, 104), (128, 74)], (0.945, 0.945, 0.94), 0.98)
    outline(c, [(12, 26), (140, 14), (158, 58), (150, 92), (22, 100)], 2.4, 0.60)
    ink(c, [(150, 60), (166, 96), (134, 104)], 1.6, 0.35)
    # 折叠的两道
    ink(c, [(30, 34), (44, 94)], 1.6, 0.28, CLOTH_SH)
    ink(c, [(88, 22), (100, 90)], 1.6, 0.26, CLOTH_SH)
    ink(c, [(18, 46), (146, 34)], 1.2, 0.16, CLOTH_SH)
    # 边缘的暗
    ink(c, [(22, 100), (150, 92)], 1.4, 0.25)
    grain(c, 0.3, 59)
    return c


def make_basin():
    w, h = 200, 120
    c = Canvas(w, h)
    # 盆
    c.ellipse(100, 72, 92, 42, (0.86, 0.86, 0.855), 0.95)
    c.ellipse(100, 68, 84, 36, (0.93, 0.93, 0.925), 0.95)
    # 水面
    c.ellipse(100, 70, 76, 30, (0.99, 0.99, 0.985), 0.92)
    # 水纹
    for i in range(3):
        c.ellipse(100, 70, 26 + i * 20, 9 + i * 7, (0.90, 0.90, 0.895), 0.35)
    ink(c, [(16, 62), (40, 40), (160, 40), (184, 62)], 1.6, 0.40)
    # 盆沿的厚度
    ink(c, [(8, 72), (24, 100), (176, 100), (192, 72)], 1.4, 0.30)
    grain(c, 0.3, 61)
    return c


def make_oximeter():
    """指夹式血氧仪 —— 下颚（本体）+ 铰链 + 导线。

    上颚单独一张（`ng_oximeter_jaw`），预制体里挂在一个铰链节点下：
    「单击夹口张开」就是让那张上颚绕左端（画布 14,45）转 -14°。
    """
    w, h = 120, 90
    c = Canvas(w, h)
    c.rrect(14, 48, 106, 74, 10.0, (0.72, 0.72, 0.715), 1.0, 1.2)
    # 铰链
    ink(c, [(60, 42), (60, 48)], 3.0, 0.45)
    # 导线
    ink(c, [(106, 30), (118, 24)], 1.2, 0.30, INK_SOFT)
    outline(c, [(14, 74), (14, 50), (106, 50), (106, 74)], 1.2, 0.35)
    grain(c, 0.3, 67)
    return c


def make_oximeter_jaw():
    """血氧仪的上颚：带一小块黑屏。画布与本体同尺寸同原点，绕 (14,45) 开合。"""
    w, h = 120, 90
    c = Canvas(w, h)
    c.rrect(14, 16, 106, 42, 10.0, (0.80, 0.80, 0.795), 1.0, 1.2)
    c.rrect(30, 24, 76, 36, 4.0, (0.16, 0.16, 0.165), 0.9, 1.0)
    ink(c, [(36, 30), (54, 30)], 1.2, 0.55, (0.90, 0.90, 0.895))
    outline(c, [(14, 42), (14, 18), (106, 18), (106, 42)], 1.2, 0.42)
    grain(c, 0.3, 71)
    return c


def make_hand_nana():
    """奶奶的手：从画面下缘伸进来，覆在糖糖手背上。画布 400×280。

    只有手背、指节与袖口，不给脸 —— 全篇成人视角都是「手」，不是「人」。
    """
    w, h = 400, 280
    c = Canvas(w, h)
    # 袖口
    c.rrect(126, 214, 310, 280, 10.0, (0.66, 0.66, 0.655), 0.98, 1.4)
    ink(c, [(126, 224), (310, 224)], 2.0, 0.45)
    # 手背
    c.ellipse(214, 152, 92, 62, (0.905, 0.905, 0.90), 1.0, 1.8)
    # 手背上的筋（三条很轻的线）
    for i in range(3):
        ink(c, [(168 + i * 34, 120), (186 + i * 30, 160)], 1.2, 0.13, INK_SOFT)
    # 四指：朝画面左侧伸出去
    for i in range(4):
        y = 100 + i * 26
        ink(c, [(160, y + 10), (72, y - 4)], 14.0, 0.965, (0.905, 0.905, 0.90))
        ink(c, [(160, y + 10), (72, y - 4)], 1.6, 0.30)
        c.ellipse(72, y - 4, 14, 13, (0.905, 0.905, 0.90), 0.98, 1.2)
        ink(c, [(74, y - 17), (70, y + 8)], 1.2, 0.10)
    # 拇指：从手背右侧向上收
    ink(c, [(276, 140), (330, 108), (346, 122)], 16.0, 0.965, (0.905, 0.905, 0.90))
    ink(c, [(276, 140), (330, 108), (346, 122)], 1.6, 0.30)
    # 手背与指根之间的褶
    ink(c, [(150, 128), (196, 120), (246, 126)], 1.4, 0.18)
    ink(c, [(150, 176), (200, 186), (252, 178)], 1.4, 0.16)
    grain(c, 0.35, 71)
    return c


# ---------------------------------------------------------------- 音频

def _loop_norm(buf):
    """把尾音卷回开头，做成无缝循环（最后 0.4s 交叉淡进开头）。"""
    n = len(buf)
    fade = int(0.4 * SR)
    if n <= fade * 2:
        return buf
    for i in range(fade):
        k = i / float(fade)
        buf[i] = buf[i] * k + buf[n - fade + i] * (1.0 - k)
    return buf[:n - fade]


def _save_audio(name, buf, peak=0.86):
    os.makedirs(AUDIO_DIR, exist_ok=True)
    write_wav(os.path.join(AUDIO_DIR, name), buf, peak)


NOTE = {
    "A2": 110.00, "C3": 130.81, "D3": 146.83, "E3": 164.81, "F3": 174.61,
    "G3": 196.00, "A3": 220.00, "B3": 246.94,
    "C4": 261.63, "D4": 293.66, "E4": 329.63, "F4": 349.23, "G4": 392.00,
    "A4": 440.00, "B4": 493.88,
    "C5": 523.25, "D5": 587.33, "E5": 659.25, "F5": 698.46, "G5": 783.99,
    "A5": 880.00,
}

# A 小调，60 BPM，写着写着会往下沉的那一条
MELODY_NG = [
    (0, "A4", 2.6), (1, "C5", 2.4), (2, "E5", 1.8), (3, "D5", 2.4),
    (4, "C5", 2.8), (6, "B4", 2.2), (7, "A4", 2.8),
    (8, "E4", 3.0), (9, "A4", 2.2), (10, "C5", 1.9), (11, "B4", 2.6),
    (12, "A4", 2.6), (14, "G4", 3.0),
    (16, "F4", 2.8), (17, "A4", 2.2), (18, "C5", 1.8), (19, "E5", 1.8),
    (20, "D5", 2.4), (22, "C5", 2.8),
    (24, "B4", 2.4), (25, "G4", 2.6), (26, "E4", 3.0), (27, "A4", 1.6),
]
BASS_NG = [(0, "A2"), (4, "F3"), (8, "C3"), (12, "G3"),
           (16, "F3"), (20, "C3"), (24, "E3"), (26, "A2")]


def make_bgm_hands():
    """第一关：八音盒 + 一层几乎听不见的低音垫。60 BPM，32 拍循环。"""
    beat = 1.0
    bars = 32
    total = int(bars * beat * SR)
    buf = [0.0] * total

    for b, name, dec in MELODY_NG:
        start = int(b * beat * SR)
        n = int(SR * 3.4)
        for i in range(n):
            t = i / float(SR)
            v = musicbox_bell(t, NOTE[name], 0.30, dec)
            v += 0.34 * musicbox_bell(t, NOTE[name] * 1.0022, 0.24, dec * 1.2)
            if abs(v) < 1e-5 and t > 0.06:
                break
            buf[(start + i) % total] += v

    for b, name in BASS_NG:
        start = int(b * beat * SR)
        n = int(SR * 4.0)
        for i in range(n):
            t = i / float(SR)
            env = math.exp(-t * 0.9) * (1.0 - math.exp(-t * 300.0))
            v = math.sin(TAU * NOTE[name] * t) * 0.09 + \
                math.sin(TAU * NOTE[name] * 2.0 * t) * 0.03
            buf[(start + i) % total] += v * env

    # 房间底噪：很轻的一层，让循环点不容易被听出来
    rnd = random.Random(101)
    for i in range(total):
        buf[i] += (rnd.random() - 0.5) * 0.0016

    # 音符已经按 % total 卷回开头了，这里不能再做交叉淡入（会把头一拍吃掉）
    _save_audio("bgm_ng_hands.wav", buf, 0.72)


def make_amb_picu():
    """PICU 环境声（24 s 循环）：空调低鸣 + 呼吸机低频送气 + 很远的一次脚步与门。"""
    dur = 24.0
    n = int(dur * SR)
    rnd = random.Random(211)
    noise = [rnd.random() * 2.0 - 1.0 for _ in range(n)]
    room = biquad_lowpass(noise, 380.0, 0.6)
    buf = [v * 0.10 for v in room]

    # 空调：60Hz 附近的一层嗡鸣
    for i in range(n):
        t = i / float(SR)
        buf[i] += math.sin(TAU * 58.0 * t) * 0.010 * (0.7 + 0.3 * math.sin(TAU * t / 7.0))

    # 呼吸机：每 4.2 秒一次送气（低频气流 + 轻微的高频嘶声）
    period = 4.2
    k = 0
    while k * period < dur - 1.0:
        start = int(k * period * SR)
        length = int(1.9 * SR)
        seg = [rnd.random() * 2.0 - 1.0 for _ in range(length)]
        seg = biquad_bandpass(seg, 520.0, 0.8)
        for i in range(length):
            t = i / float(length)
            env = math.sin(math.pi * t) ** 1.4
            if start + i < n:
                buf[start + i] += seg[i] * env * 0.055
                buf[start + i] += math.sin(TAU * 74.0 * i / SR) * env * 0.020
        k += 1

    # 远处一次脚步（不可辨人，只是"外面有人走过"）
    for center in (7.4, 15.8):
        start = int(center * SR)
        for j in range(2):
            s = start + int(j * 0.34 * SR)
            ln = int(0.16 * SR)
            seg = [rnd.random() * 2.0 - 1.0 for _ in range(ln)]
            seg = biquad_bandpass(seg, 900.0, 1.4)
            for i in range(ln):
                env = math.exp(-(i / float(SR)) * 34.0)
                if s + i < n:
                    buf[s + i] += seg[i] * env * 0.020

    # 一次门轴
    start = int(18.6 * SR)
    ln = int(0.55 * SR)
    seg = [rnd.random() * 2.0 - 1.0 for _ in range(ln)]
    seg = biquad_bandpass(seg, 1500.0, 3.0)
    for i in range(ln):
        t = i / float(ln)
        env = math.sin(math.pi * t) ** 2.0
        if start + i < n:
            buf[start + i] += seg[i] * env * 0.018

    buf = _loop_norm(buf)
    _save_audio("amb_ng_picu.wav", buf, 0.55)


def make_amb_monitor():
    """二周目的监护仪：比一周目更低、更慢、更"在远处"。8 s 循环，两拍。"""
    dur = 8.0
    n = int(dur * SR)
    buf = [0.0] * n
    for beat in (0.0, 4.0):
        start = int(beat * SR)
        ln = int(0.14 * SR)
        for i in range(ln):
            t = i / float(SR)
            env = math.exp(-t * 26.0)
            buf[start + i] += math.sin(TAU * 1046.5 * t) * env * 0.30
            buf[start + i] += math.sin(TAU * 2093.0 * t) * env * 0.06
    # 底噪
    rnd = random.Random(307)
    for i in range(n):
        buf[i] += (rnd.random() - 0.5) * 0.0022
    _save_audio("amb_ng_monitor.wav", buf, 0.36)


def make_sfx_lid():
    n = int(0.42 * SR)
    buf = [0.0] * n
    rnd = random.Random(401)
    for i in range(n):
        t = i / float(SR)
        # 木头盖打开：一下轻撞 + 一段木头共鸣
        v = math.sin(TAU * 220.0 * t) * math.exp(-t * 18.0) * 0.5
        v += math.sin(TAU * 331.0 * t) * math.exp(-t * 22.0) * 0.25
        buf[i] = v
    for i in range(int(0.05 * SR)):
        buf[i] += (rnd.random() - 0.5) * 0.12 * (1.0 - i / (0.05 * SR))
    _save_audio("sfx_ng_lid.wav", buf, 0.55)


def make_sfx_windkey():
    """上发条：一串细密的棘轮齿声。"""
    n = int(0.9 * SR)
    buf = [0.0] * n
    rnd = random.Random(409)
    clicks = 22
    for k in range(clicks):
        start = int((0.04 + k * 0.038) * SR)
        ln = int(0.02 * SR)
        seg = [rnd.random() * 2.0 - 1.0 for _ in range(ln)]
        seg = biquad_bandpass(seg, 2600.0, 2.4)
        for i in range(ln):
            env = math.exp(-(i / float(SR)) * 260.0)
            if start + i < n:
                buf[start + i] += seg[i] * env * 0.16
    _save_audio("sfx_ng_windkey.wav", buf, 0.5)


def make_sfx_water():
    n = int(1.0 * SR)
    buf = [0.0] * n
    rnd = random.Random(419)
    seg = [rnd.random() * 2.0 - 1.0 for _ in range(n)]
    seg = biquad_bandpass(seg, 1800.0, 0.9)
    for i in range(n):
        t = i / float(n)
        env = math.sin(math.pi * t) ** 1.2
        buf[i] = seg[i] * env * 0.28
    # 几滴水
    for k in range(4):
        start = int((0.12 + k * 0.19) * SR)
        for i in range(int(0.09 * SR)):
            t = i / float(SR)
            if start + i < n:
                buf[start + i] += math.sin(TAU * (1200 - k * 90) * t) * \
                    math.exp(-t * 42.0) * 0.10
    _save_audio("sfx_ng_water.wav", buf, 0.55)


def make_sfx_wipe():
    """布料擦过皮肤：一段很短的带通噪声，两头都软。"""
    n = int(0.55 * SR)
    buf = [0.0] * n
    rnd = random.Random(421)
    seg = [rnd.random() * 2.0 - 1.0 for _ in range(n)]
    seg = biquad_bandpass(seg, 1100.0, 1.1)
    for i in range(n):
        t = i / float(n)
        env = math.sin(math.pi * t) ** 1.6
        buf[i] = seg[i] * env * 0.30
    _save_audio("sfx_ng_wipe.wav", buf, 0.42)


def make_sfx_clip():
    n = int(0.18 * SR)
    buf = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        buf[i] = math.sin(TAU * 1800.0 * t) * math.exp(-t * 120.0) * 0.5 + \
            math.sin(TAU * 900.0 * t) * math.exp(-t * 80.0) * 0.3
    _save_audio("sfx_ng_clip.wav", buf, 0.42)


def make_sfx_clip_close():
    n = int(0.24 * SR)
    buf = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        buf[i] = math.sin(TAU * 640.0 * t) * math.exp(-t * 60.0) * 0.55 + \
            math.sin(TAU * 1280.0 * t) * math.exp(-t * 90.0) * 0.20
    _save_audio("sfx_ng_clip_close.wav", buf, 0.45)


def make_sfx_sheet():
    """被子展开：一段更闷、更长的布料声。"""
    n = int(1.1 * SR)
    buf = [0.0] * n
    rnd = random.Random(431)
    seg = [rnd.random() * 2.0 - 1.0 for _ in range(n)]
    seg = biquad_lowpass(seg, 700.0, 0.7)
    for i in range(n):
        t = i / float(n)
        env = math.sin(math.pi * t) ** 1.1
        buf[i] = seg[i] * env * 0.42
    _save_audio("sfx_ng_sheet.wav", buf, 0.40)


def make_sfx_breath():
    """奶奶发抖的一口气：吸气 0.7s + 很轻的呼。"""
    n = int(1.5 * SR)
    buf = [0.0] * n
    rnd = random.Random(433)
    seg = [rnd.random() * 2.0 - 1.0 for _ in range(n)]
    seg = biquad_bandpass(seg, 760.0, 0.9)
    for i in range(n):
        t = i / float(n)
        env = math.sin(math.pi * t) ** 2.4
        buf[i] = seg[i] * env * 0.22
    _save_audio("sfx_ng_breath.wav", buf, 0.30)


def make_sfx_pick():
    """拿起一件东西：很轻的一下木头/布料摩擦。"""
    n = int(0.30 * SR)
    buf = [0.0] * n
    rnd = random.Random(441)
    seg = [rnd.random() * 2.0 - 1.0 for _ in range(n)]
    seg = biquad_bandpass(seg, 640.0, 1.2)
    for i in range(n):
        t = i / float(n)
        env = math.sin(math.pi * t) ** 1.4
        buf[i] = seg[i] * env * 0.22
    _save_audio("sfx_ng_pick.wav", buf, 0.30)


def make_sfx_snap():
    """吸附到位：一声很短的"哒"。"""
    n = int(0.16 * SR)
    buf = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        buf[i] = math.sin(TAU * 520.0 * t) * math.exp(-t * 90.0) * 0.5 + \
            math.sin(TAU * 1040.0 * t) * math.exp(-t * 140.0) * 0.2
    _save_audio("sfx_ng_snap.wav", buf, 0.38)


def make_sfx_miss():
    """放歪了：一声闷闷的、很轻的落空（不是错误提示音，只是"东西放回去了"）。"""
    n = int(0.34 * SR)
    buf = [0.0] * n
    rnd = random.Random(517)
    noise = biquad_lowpass([rnd.random() * 2.0 - 1.0 for _ in range(n)], 420.0, 0.8)
    for i in range(n):
        t = i / float(SR)
        env = math.exp(-t * 11.0) * (1.0 - math.exp(-t * 120.0))
        buf[i] = noise[i] * env * 0.55 + \
            math.sin(TAU * 96.0 * t) * math.exp(-t * 22.0) * 0.25
    _save_audio("sfx_ng_miss.wav", buf, 0.30)


def make_sfx_tick():
    """擦完一次：一声很轻的木质"嗒"，只负责计数，不带情绪。"""
    n = int(0.14 * SR)
    buf = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        env = math.exp(-t * 46.0) * (1.0 - math.exp(-t * 900.0))
        buf[i] = (math.sin(TAU * 1180.0 * t) * 0.55 +
                  math.sin(TAU * 2360.0 * t) * 0.22) * env
    _save_audio("sfx_ng_tick.wav", buf, 0.42)


# ---------------------------------------------------------------- main

# ================================================================ 第二关：病房里的秋天
# 同一间 PICU，第二天的光更冷、更平。全部是等值灰。

def make_window():
    """开场镜头：贴着 PICU 的窗玻璃往外看。1280×720。

    策划书 3.2：镜头固定在窗外 5 秒，不出现爸爸正脸；风筝始终在玻璃外，
    不穿入病房。所以这张图里没有人物、没有病床，只有天、楼和窗。
    """
    w, h = 1280, 720
    c = Canvas(w, h)

    # 天空：秋天的天是"死的白"，越靠下越亮一点，没有蓝
    for y in range(h):
        k = y / float(h)
        g = 0.858 + 0.070 * k
        c.fill_rect(0, y, w, y + 1, (g, g, g))

    # 云：三团很平的层云，不用渐变，靠叠椭圆压出来
    for (cx, cy, rx, ry, a) in [(300, 150, 300, 34, 0.26),
                                (760, 96, 380, 28, 0.20),
                                (1080, 210, 260, 30, 0.22)]:
        c.ellipse(cx, cy, rx, ry, (0.965, 0.965, 0.962), a, 26.0)
        c.ellipse(cx + 40, cy - 16, rx * 0.62, ry * 0.7, (0.975, 0.975, 0.972), a, 18.0)

    # 远处楼群：宽度、高度、退台都不一样 —— 等宽等高会变成一排城垛
    horizon = 556
    rnd_b = random.Random(917)
    x = -30
    while x < w:
        bw = rnd_b.uniform(58, 132)
        ty = rnd_b.uniform(424, 512)
        c.fill_rect(x, ty, x + bw, horizon, (0.752, 0.752, 0.748))
        # 楼顶的一线暗（厚度）+ 女儿墙
        c.fill_rect(x, ty, x + bw, ty + 5, (0.688, 0.688, 0.684))
        ink(c, [(x, ty), (x + bw, ty)], 1.4, 0.34)
        ink(c, [(x, ty), (x, horizon)], 1.2, 0.22)
        # 有的楼有一个小小的屋顶机房，打破平顶
        if rnd_b.random() < 0.4:
            mx = x + bw * rnd_b.uniform(0.2, 0.6)
            c.fill_rect(mx, ty - 16, mx + rnd_b.uniform(18, 34), ty, (0.742, 0.742, 0.738))
            ink(c, [(mx, ty - 16), (mx + 30, ty - 16)], 1.2, 0.26)
        # 窗：竖条状，明暗交替，不构成可读内容
        cols = int(bw / 17)
        rows = int((horizon - ty - 12) / 18)
        for ci in range(cols):
            for ri in range(rows):
                if rnd_b.random() < 0.42:
                    continue
                wx = x + 9 + ci * 17
                wy = ty + 14 + ri * 18
                g = 0.66 if rnd_b.random() < 0.7 else 0.80
                c.fill_rect(wx, wy, wx + 7, wy + 10, (g, g, g - 0.004), 0.60)
        x += bw + rnd_b.uniform(2, 10)

    # 医院外墙（近处，只占底边一条）：比楼群更暗，砖缝是横线
    c.fill_rect(0, horizon, w, h, (0.702, 0.702, 0.698))
    for i in range(6):
        y = horizon + 22 + i * 26
        ink(c, [(0, y), (w, y)], 1.4, 0.16, (0.46, 0.46, 0.456))
    ink(c, [(0, horizon), (w, horizon)], 2.6, 0.38)

    # 玻璃反光：一道从左上方斜下来的很淡的宽光带
    c.poly([(150, 0), (330, 0), (60, 720), (-40, 720)], (1.0, 1.0, 1.0), 0.055)
    c.poly([(390, 0), (430, 0), (170, 720), (120, 720)], (1.0, 1.0, 1.0), 0.035)

    # 窗棂：只留上方一横、右侧一竖 —— 让观众知道这是"隔着玻璃看出去"
    FW = 0.235
    c.fill_rect(0, 0, w, 40, (FW, FW, FW))
    c.fill_rect(1238, 0, w, h, (FW, FW, FW))
    ink(c, [(0, 40), (w, 40)], 1.8, 0.55, (0.10, 0.10, 0.10))
    ink(c, [(1238, 0), (1238, h)], 1.8, 0.55, (0.10, 0.10, 0.10))
    # 窗棂内侧的一线高光（金属窗框的边缘）
    ink(c, [(0, 43), (w, 43)], 1.2, 0.35, (0.96, 0.96, 0.958))
    ink(c, [(1235, 0), (1235, h)], 1.2, 0.35, (0.96, 0.96, 0.958))

    # 玻璃上的几粒灰：不擦玻璃的病房窗户
    rnd = random.Random(4242)
    for _ in range(70):
        x = rnd.uniform(10, 1220)
        y = rnd.uniform(50, 700)
        c.ellipse(x, y, rnd.uniform(0.8, 2.2), rnd.uniform(0.8, 2.0),
                  (0.55, 0.55, 0.546), rnd.uniform(0.05, 0.14), 1.0)

    grain(c, 0.5, 33)
    return c


def make_kite():
    """燕子风筝。220×170，画布中心留给线。

    形制取"菱形身 + 两侧小尖翅 + 两条飘带"：缩到 200px、还在飘着动的时候，
    这个组合是唯一还认得出是风筝的。不加眼睛 —— 加了就变成蝴蝶。
    """
    w, h = 220, 170
    c = Canvas(w, h)
    PAPER_K = (0.905, 0.905, 0.90)
    BONE = (0.44, 0.44, 0.436)
    EDGE = (0.19, 0.19, 0.195)

    # 两条飘带（先画，压在身子下面）
    t1 = [(104, 120), (92, 142), (80, 162), (90, 168), (102, 148), (110, 128)]
    t2 = [(118, 120), (134, 140), (150, 158), (140, 166), (126, 146), (112, 128)]
    c.poly(t1, PAPER_K, 0.94)
    c.poly(t2, PAPER_K, 0.94)
    outline(c, t1, 1.2, 0.50)
    outline(c, t2, 1.2, 0.50)

    # 两侧小尖翅：向后掠，不是横着的三角
    wing_l = [(56, 70), (12, 42), (26, 92), (86, 96)]
    wing_r = [(164, 70), (208, 42), (194, 92), (134, 96)]
    c.poly(wing_l, PAPER_K, 0.96)
    c.poly(wing_r, PAPER_K, 0.96)
    outline(c, wing_l, 1.4, 0.60)
    outline(c, wing_r, 1.4, 0.60)

    # 身子：菱形，宽扁
    body = [(110, 14), (168, 64), (110, 124), (52, 64)]
    c.poly(body, (0.935, 0.935, 0.93), 0.98)
    outline(c, body, 1.7, 0.72)

    # 竹骨：一竖一横
    ink(c, [(110, 14), (110, 124)], 1.5, 0.32, BONE)
    ink(c, [(54, 64), (166, 64)], 1.5, 0.32, BONE)
    ink(c, [(56, 70), (12, 42)], 1.2, 0.26, BONE)
    ink(c, [(164, 70), (208, 42)], 1.2, 0.26, BONE)

    # 纸面的两处折痕
    ink(c, [(76, 62), (100, 108)], 1.0, 0.13, (0.52, 0.52, 0.516))
    ink(c, [(144, 62), (120, 108)], 1.0, 0.13, (0.52, 0.52, 0.516))

    # 菱形四个角上的墨点（扎线的地方）
    for (px, py) in [(110, 16), (166, 64), (110, 122), (54, 64)]:
        c.ellipse(px, py, 2.2, 2.2, EDGE, 0.55)

    grain(c, 0.4, 77)
    return c


def finger(c, x_root, y_root, x_tip, y_tip, th, color, edge=0.40,
           root_trim=0.26):
    """一根手指：圆头粗线 + 下缘一条暗带 + 上缘一线亮。

    只有一条线不行 —— 并排的四根手指会变成"四条平行线画在一团灰上"。
    手指要立起来，靠的是下缘那道 4–8px 的暗（圆柱的背光面）和上缘的一线亮。

    `root_trim`：所有线条都不画到指根，从 26% 处才开始。
    画到根就会在手掌上留下一圈胶囊形的端头，手指像粘上去的。
    """
    rx = x_root + (x_tip - x_root) * root_trim
    ry = y_root + (y_tip - y_root) * root_trim
    ink(c, [(x_root, y_root), (x_tip, y_tip)], th * 0.5, 1.0, color)
    ink(c, [(rx, ry + th * 0.30), (x_tip, y_tip + th * 0.30)],
        max(th * 0.28, 2.4), 0.30, (0.62, 0.62, 0.615))
    ink(c, [(rx, ry - th * 0.40), (x_tip, y_tip - th * 0.40)],
        1.4, 0.30, (0.94, 0.94, 0.936))
    ink(c, [(rx, ry + th * 0.48), (x_tip, y_tip + th * 0.48)],
        1.4, edge)
    ink(c, [(x_tip - th * 0.10, y_tip - th * 0.44),
            (x_tip + th * 0.16, y_tip),
            (x_tip - th * 0.10, y_tip + th * 0.44)], 1.3, edge * 0.75)


def make_iv_tube():
    """输液管：从左画格右上方**贴着画格边**入画，一路垂到左手手背上。

    画布 200×520（2026-11-01 分镜改版加长）：管顶要从画格的上边框里进来，
    不能悬空 —— 上一版顶部离画格边 40px，看起来像一根凭空吊着的管子。
    滴斗挂在入画处附近（液袋与输液架在画外，策划书只写「输液管从右上方
    进入画面」）；末端接口插进手背贴膜上的留置针座。
    """
    w, h = 200, 520
    c = Canvas(w, h)
    TUBE = (0.52, 0.52, 0.516)
    TUBE_HI = (0.99, 0.99, 0.988)

    spine = [(177, -14), (175, 30), (168, 120), (156, 190), (142, 270),
             (128, 360), (116, 460), (112, 520)]
    ink(c, spine, 4.2, 0.13, (0.95, 0.95, 0.946))
    ink(c, spine, 1.1, 0.32, TUBE)
    ink(c, [(x + 2.8, y) for x, y in spine], 1.0, 0.26, TUBE)
    ink(c, [(x - 1.2, y) for x, y in spine[:6]], 0.9, 0.42, TUBE_HI)

    # 滴斗：挂在入画处下方一点（袋子和架子都在画外）
    c.ellipse(160, 168, 20, 34, (0.94, 0.94, 0.936), 0.20, 2.0)
    outline(c, [(160, 134), (172, 144), (180, 168), (172, 192), (160, 202),
                (148, 192), (140, 168), (148, 144)], 1.2, 0.34)
    ink(c, [(144, 176), (176, 176)], 1.0, 0.24, TUBE)
    c.fill_rect(144, 177, 176, 200, (0.86, 0.86, 0.856))
    c.ellipse(160, 188, 3.4, 4.6, (0.34, 0.34, 0.336), 0.55, 1.0)
    ink(c, [(152, 202), (160, 209), (168, 202)], 1.0, 0.30, TUBE)

    # 末端接口
    c.rrect(100, 484, 126, 514, 4.0, (0.74, 0.74, 0.735), 0.90, 1.2)
    outline(c, [(100, 508), (100, 490), (126, 490), (126, 508)], 1.0, 0.32)

    grain(c, 0.22, 111)
    return c


def make_bell():
    """床栏上的呼叫铃。130×140。

    一块按板 + 一个圆按钮 + 一根下垂的线，底下夹在床栏上。
    形态要"一眼能认出是按的"，因为全篇没有文字。
    """
    w, h = 130, 140
    c = Canvas(w, h)

    # 夹住床栏的底座
    c.rrect(28, 104, 104, 126, 6.0, (0.62, 0.62, 0.615), 0.95, 1.2)
    ink(c, [(28, 110), (104, 110)], 1.2, 0.35)
    ink(c, [(34, 126), (98, 126)], 1.6, 0.40)

    # 按板（斜靠在床栏上，给一点厚度）
    c.rrect(8, 10, 122, 96, 12.0, (0.855, 0.855, 0.85), 0.98, 1.6)
    c.rrect(12, 14, 118, 92, 10.0, (0.90, 0.90, 0.895), 1.0, 1.0)
    outline(c, [(8, 96), (8, 22), (20, 10), (110, 10), (122, 22), (122, 96),
                (110, 96), (20, 96)], 1.6, 0.58)

    # 圆按钮：外圈一道暗环、里面凹下去一点（椭圆没有描边，靠"大暗 + 小亮"叠出环）
    c.ellipse(65, 48, 32, 26, (0.52, 0.52, 0.515), 0.55, 3.4)
    c.ellipse(65, 48, 30, 24, (0.945, 0.945, 0.94), 1.0, 2.0)
    c.ellipse(65, 48, 24, 19, (0.885, 0.885, 0.88), 0.9, 4.0)
    c.ellipse(65, 48, 12, 9, (0.80, 0.80, 0.796), 0.85, 3.0)
    # 按钮左上的一点高光（按钮是凸的）
    c.ellipse(54, 38, 9, 6, (0.99, 0.99, 0.988), 0.45, 4.0)
    # 指示灯
    c.ellipse(30, 26, 4.6, 4.6, (0.34, 0.34, 0.336), 0.75)

    # 下垂的线：两段很松的弧
    ink(c, [(112, 96), (120, 108), (116, 122), (108, 132)], 2.2, 0.34, (0.38, 0.38, 0.376))

    grain(c, 0.35, 133)
    return c


def make_candy():
    """一颗没拆封的硬糖。100×72。

    两侧是拧起来的糖纸，中间是糖体。糖纸上有几道斜折 —— 唯一能让人
    认出"这是糖"的细节，因为没有颜色。
    """
    w, h = 100, 72
    c = Canvas(w, h)
    PAPER_C = (0.925, 0.925, 0.92)
    EDGE = (0.20, 0.20, 0.205)

    c.poly([(28, 36), (6, 18), (14, 36), (6, 54)], PAPER_C, 0.96)
    outline(c, [(28, 36), (6, 18), (14, 36), (6, 54)], 1.2, 0.55)
    c.poly([(72, 36), (94, 18), (86, 36), (94, 54)], PAPER_C, 0.96)
    outline(c, [(72, 36), (94, 18), (86, 36), (94, 54)], 1.2, 0.55)

    c.ellipse(50, 36, 26, 19, (0.90, 0.90, 0.895), 1.0, 2.0)
    outline(c, [(50, 17), (70, 23), (76, 36), (70, 49), (50, 55),
                (30, 49), (24, 36), (30, 23)], 1.4, 0.60)

    ink(c, [(36, 22), (44, 50)], 1.0, 0.20, (0.44, 0.44, 0.436))
    ink(c, [(50, 18), (56, 54)], 1.0, 0.16, (0.44, 0.44, 0.436))
    ink(c, [(64, 22), (58, 50)], 1.0, 0.20, (0.44, 0.44, 0.436))
    ink(c, [(12, 24), (18, 46)], 0.9, 0.18, EDGE)
    ink(c, [(88, 24), (82, 46)], 0.9, 0.18, EDGE)
    c.ellipse(42, 28, 10, 5, (1.0, 1.0, 1.0), 0.45, 3.0)

    grain(c, 0.35, 157)
    return c


def make_pouch():
    """挂在床旁柜侧的透明物品袋。260×300。

    半透明的袋身 + 一条拉链 + 里面隐约的一张糖纸。
    拉链的齿是可以一根根合起来的 —— 关卡里「拉链自动合上」就是把它合满。
    """
    w, h = 260, 300
    c = Canvas(w, h)

    # 挂钩：一个 S 形，从袋口往上挂在柜侧的钩子上
    ink(c, [(130, 46), (130, 26), (118, 18), (118, 8)], 2.6, 0.46, (0.36, 0.36, 0.356))
    ink(c, [(136, 46), (136, 26), (124, 18), (124, 8)], 2.2, 0.34, (0.50, 0.50, 0.496))

    # 袋身：一层很淡的乳白，边缘清楚
    c.rrect(26, 40, 234, 288, 14.0, (0.96, 0.96, 0.956), 0.30, 2.0)
    outline(c, [(26, 276), (26, 54), (40, 40), (220, 40), (234, 54), (234, 276),
                (220, 288), (40, 288)], 1.5, 0.50)

    # 里面的糖纸（要能看见，否则"把糖放进袋子"就没有落点）
    c.ellipse(120, 208, 34, 22, (0.90, 0.90, 0.895), 0.55, 13.0)
    c.ellipse(148, 202, 26, 18, (0.895, 0.895, 0.89), 0.45, 11.0)
    ink(c, [(94, 202), (108, 212), (124, 204)], 1.1, 0.20, (0.44, 0.44, 0.436))
    ink(c, [(134, 198), (148, 208), (164, 200)], 1.1, 0.17, (0.44, 0.44, 0.436))

    # 封口带
    c.rect(26, 40, 234, 68, (0.855, 0.855, 0.85), 0.62, 1.0)
    ink(c, [(26, 68), (234, 68)], 1.5, 0.42)
    ink(c, [(26, 40), (234, 40)], 1.5, 0.45)

    # 拉链齿：一排实心小方块（关合时由中间往两边变实）
    for i in range(20):
        x = 42 + i * 8.4
        c.fill_rect(x, 48, x + 4.4, 60, (0.32, 0.32, 0.316))
    # 拉链头
    c.rrect(120, 44, 142, 64, 3.0, (0.30, 0.30, 0.296), 0.75, 1.2)
    ink(c, [(131, 64), (131, 74)], 1.6, 0.45)

    # 袋身上的两处折光
    ink(c, [(48, 80), (48, 262)], 1.4, 0.16, (1.0, 1.0, 1.0))
    ink(c, [(214, 80), (214, 262)], 1.2, 0.12, (1.0, 1.0, 1.0))

    grain(c, 0.28, 173)
    return c


def make_hand_left():
    """糖糖的左手手背（有留置针）。340×190。

    与第一关的右手不同：这一只**有针**。手背一块贴膜，贴膜中间是留置针的接口。
    策划书 3.2 要求"手背留置针胶布清楚可见"，所以它是这一关最重要的一小块。

    2026-11-01 二次修订（用户实报「手和胳膊太大了」）：
      前臂从 46px 收到 32px 并做了**锥度**（肩端粗、腕端细），左端补一道肩头的弧，
      手从 96px 宽收到 72px 宽，贴膜跟着收到 42×36。
      原来是一条等粗的管子 + 一块过大的贴膜，读起来像"玻璃窗上插着一根胳膊"。
    """
    w, h = 340, 190
    c = Canvas(w, h)
    SK = (0.845, 0.845, 0.84)
    SH = (0.705, 0.705, 0.70)

    # 前臂：肩端粗、腕端细（锥度是「连着身体」的一半，另一半是那道肩头的弧）
    arm_top = [(0, 86), (56, 90), (128, 96), (196, 98)]
    arm_bot = [(0, 134), (56, 130), (128, 126), (196, 128)]
    c.poly(arm_top + arm_bot[::-1], SK, 1.0, 1.4)
    c.poly([(0, 116), (56, 114), (128, 114), (196, 114),
            (196, 128), (128, 126), (56, 130), (0, 134)], SH, 0.55, 1.6)
    ink(c, arm_top, 1.8, 0.40)
    ink(c, arm_bot, 1.4, 0.26)
    # 肩头：一条从身体拐下来的弧（画在胳膊里面，不越出上下缘）——
    # 手臂不该是一条垂直切边插在肩膀上
    ink(c, [(0, 96), (34, 104), (62, 116)], 1.5, 0.18, INK_SOFT)

    # 手腕 / 手背（比原先小一档，与细下来的前臂才接得上）
    c.ellipse(216, 112, 26, 25, SK, 1.0, 2.0)
    c.ellipse(250, 106, 37, 29, SK, 1.0, 2.4)
    wash(c, 250, 132, 34, 10, 0.11)
    ink(c, [(220, 130), (250, 138), (282, 128)], 1.4, 0.26)

    # 四指：并排、微微蜷（每根只画下缘）
    for i in range(4):
        y = 86 + i * 14
        finger(c, 276, y, 310, y + 5, 12.0 - i * 0.5, SK, 0.42)
    # 拇指：朝上，贴着手背的左侧
    finger(c, 234, 88, 246, 56, 14.0, SK, 0.42)

    # 手背一根浅血管
    ink(c, [(224, 104), (238, 96), (252, 98), (264, 104)], 1.0, 0.12, INK_SOFT)

    # 留置针贴膜：圆角矩形 + 四条短边（不用 outline，六边形不像贴膜）
    c.rrect(228, 88, 272, 124, 9.0, (0.975, 0.975, 0.972), 0.55, 1.4)
    ink(c, [(232, 94), (232, 118)], 1.3, 0.40)
    ink(c, [(268, 94), (268, 118)], 1.3, 0.40)
    ink(c, [(236, 88), (264, 88)], 1.3, 0.40)
    ink(c, [(236, 124), (264, 124)], 1.3, 0.40)
    for (cx, cy) in [(232, 92), (268, 92), (232, 120), (268, 120)]:
        ink(c, [(cx, cy), (cx + 3, cy)], 2.0, 0.20, (0.99, 0.99, 0.988))

    # 贴膜下面的留置针接口：一个透明小座 + 一小截管（管往上出画，接输液管）
    c.rrect(242, 96, 262, 116, 5.0, (0.905, 0.905, 0.90), 0.78, 1.6)
    ink(c, [(242, 101), (242, 111)], 1.0, 0.38)
    ink(c, [(262, 101), (262, 111)], 1.0, 0.38)
    c.ellipse(252, 106, 6, 5, (0.78, 0.78, 0.776), 0.55, 1.6)
    ink(c, [(252, 96), (252, 80), (258, 72)], 3.2, 0.30, (0.42, 0.42, 0.416))
    ink(c, [(251, 96), (251, 80), (257, 72)], 1.0, 0.60, (0.92, 0.92, 0.916))

    grain(c, 0.35, 91)
    # 前臂的左端淡出：它应该看起来是从被沿下面（身体那边）伸出来的
    fade_left(c, 96)
    return c


def make_hand_dad():
    """爸爸的手：从画面下缘伸进来，掌心朝上托住糖糖的掌侧。560×360。

    只画手，不画袖口 —— 袖口在画面之外。与奶奶那只的区别是更大、指节更粗。
    着色比第一关的手暗一档：它压在白被单（0.96）上，用浅的那一档会糊掉。

    2026-11-01 二次修订（用户实报「缩小一点，并且重新画的像手一些」）：
      掌心从正圆改成**掌根窄、指根宽**的七边形，四指收到掌缘上、指间留缝，
      补了虎口（拇指根的那块肉）和一条指根弧 —— 原来四根胶囊平铺在一团圆上，
      读起来是一只连指手套。
    """
    w, h = 560, 360
    c = Canvas(w, h)
    SK = (0.845, 0.845, 0.84)
    SH = (0.705, 0.705, 0.70)

    # ---- 画序很重要：手腕 → 四指 → 掌（掌盖住指根）→ 虎口与拇指 → 细节
    # 手腕：往画面下缘出画（袖口在画面外）
    c.poly([(268, 292), (416, 292), (430, 360), (252, 360)], SK, 1.0, 1.8)

    # 四指：指根**埋进掌里**，掌最后盖上去，指根就不会留下胶囊形的端头
    specs = [(330, 176, 168, 150, 29), (332, 216, 174, 194, 30),
             (334, 256, 182, 234, 29), (336, 296, 200, 274, 26)]
    for i in range(4):
        rx, ry, tx, ty, tk = specs[i]
        finger(c, rx, ry, tx, ty, tk, SK, 0.44, 0.10)

    # 掌：上缘圆、下缘平（正圆是"连指手套"的来源）
    palm = []
    for a in range(0, 360, 9):
        px = 352 + math.cos(math.radians(a)) * 92.0
        py = 246 + math.sin(math.radians(a)) * 78.0
        palm.append((px, min(py, 300.0)))
    c.poly(palm, SK, 1.0, 2.2)
    edge = [(352 + math.cos(math.radians(a)) * 92.0,
             246 + math.sin(math.radians(a)) * 78.0) for a in range(0, 360, 14)]
    ink(c, [p for p in edge if p[1] < 298.0], 1.8, 0.38, INK, 1.2, 77)

    # 指间缝：只画在**掌缘之外**的那一小段 —— 画进掌里就变成三道划痕
    for i in range(3):
        gy = 196 + i * 40
        ink(c, [(276, gy + 8), (236, gy - 10)], 1.5, 0.28)
    # 指根弧
    ink(c, [(270, 262), (310, 232), (372, 226), (420, 246)], 1.4, 0.12, SH)

    # 虎口：拇指根那块肉，比手指粗一档
    c.ellipse(398, 226, 42, 32, SK, 1.0, 2.4)
    ink(c, [(370, 208), (398, 196), (424, 204)], 1.4, 0.16, SH)
    # 拇指：从虎口横着伸出去
    finger(c, 412, 200, 492, 144, 34.0, SK, 0.44, 0.08)

    # 手背的浅血管
    ink(c, [(292, 250), (322, 240), (354, 238), (384, 246)], 1.0, 0.12, INK_SOFT)
    ink(c, [(304, 276), (338, 270), (370, 272)], 0.9, 0.08, INK_SOFT)
    # 掌根压暗：手背朝上时掌根那块肉是暗的
    wash(c, 340, 292, 96, 26, 0.13)

    grain(c, 0.35, 197)
    return c



# ---------------------------------------------------------------- 第一关 · 分镜构图
#
# 2026-10-31 深夜改版：整屏不再是「一间病房」，而是**两个画格**——
#   左画格：糖糖躺着的正脸特写（头 + 身体 + 手臂垂到画格底部）
#   右画格：监护仪 + 输液架 + 床旁柜（盆、毛巾、八音盒、血氧夹都在这格）
# 中间一道黑。构图取自用户手绘草图。

def make_bg_panels():
    """1280×720：整屏黑底 + 左右两块手绘边框的画格。"""
    w, h = 1280, 720
    c = Canvas(w, h)
    c.fill_rect(0, 0, w, h, (0.05, 0.05, 0.052))
    PAPER = (0.965, 0.965, 0.96)
    INKP = (0.06, 0.06, 0.062)
    quads = [
        [(44, 36), (586, 28), (580, 686), (38, 680)],    # 左画格
        [(630, 26), (1242, 36), (1238, 682), (626, 672)],  # 右画格
    ]
    for qi, quad in enumerate(quads):
        c.poly(quad, PAPER, 1.0, 1.6)
        # 手绘边框：两道粗细不同的墨线，带抖动
        for k in range(4):
            a = quad[k]
            b = quad[(k + 1) % 4]
            ink(c, [a, b], 5.5, 0.92, INKP, 2.4, 40 + qi * 7 + k)
            ink(c, [a, b], 2.2, 0.55, INKP, 3.0, 80 + qi * 7 + k)
    grain(c, 0.5, 5)
    return c


def make_panel_child():
    """左画格内容：糖糖躺着的正脸特写。画布 532×650，放在世界 (46,34)。

    头在左上、正脸闭眼；两条床沿横线从身体后面穿过（草图里的那两道）；
    **手臂不在这里** —— 它单独一张（ng01_arm_closeup），擦 towel 时要整条压暗。
    """
    w, h = 532, 650
    c = Canvas(w, h)
    # 枕头
    c.ellipse(160, 118, 205, 88, (0.99, 0.99, 0.988), 1.0, 2.0)
    ink(c, [(0, 96), (60, 62), (170, 44), (290, 54), (372, 92)], 2.0, 0.30)
    ink(c, [(10, 160), (340, 150)], 1.2, 0.12, CLOTH_SH)
    # 两条床沿线（从身体后面穿过）
    ink(c, [(0, 308), (532, 300)], 3.0, 0.5)
    ink(c, [(0, 362), (532, 356)], 2.2, 0.32)
    # 头（正脸，闭眼）
    c.ellipse(185, 165, 96, 94, SKIN, 1.0, 2.2)
    # 头发：盖住上半，中分向两边
    c.poly([(92, 150), (96, 104), (122, 70), (162, 52), (212, 50), (256, 68),
            (278, 104), (282, 150), (262, 118), (230, 94), (186, 86),
            (140, 96), (108, 122)], (0.33, 0.33, 0.335), 0.9)
    ink(c, [(92, 150), (96, 104), (122, 70), (162, 52), (212, 50), (256, 68),
            (278, 104), (282, 150)], 2.2, 0.5)
    # 闭眼：两条轻弧 + 睫毛
    ink(c, [(140, 182), (162, 188)], 2.4, 0.6)
    ink(c, [(162, 188), (168, 184)], 1.4, 0.4)
    ink(c, [(208, 188), (230, 182)], 2.4, 0.6)
    ink(c, [(202, 184), (208, 188)], 1.4, 0.4)
    # 眉（很淡）
    ink(c, [(136, 158), (164, 152)], 1.6, 0.22)
    ink(c, [(206, 152), (234, 158)], 1.6, 0.22)
    # 鼻 / 嘴 / 耳
    ink(c, [(186, 200), (192, 214), (183, 220)], 1.6, 0.4)
    ink(c, [(172, 244), (198, 245)], 1.8, 0.42)
    ink(c, [(88, 172), (82, 186), (90, 200)], 1.6, 0.32)
    ink(c, [(282, 172), (288, 186), (280, 200)], 1.6, 0.32)
    # 身体（病号服，下半铺到画格底）
    c.poly([(30, 650), (44, 344), (140, 302), (244, 308), (360, 332),
            (452, 372), (500, 650)], (0.925, 0.925, 0.92), 0.96, 1.6)
    ink(c, [(44, 344), (140, 302), (244, 308), (360, 332), (452, 372)],
        2.0, 0.3)
    for i in range(3):
        ink(c, [(80 + i * 30, 420 + i * 30), (150 + i * 40, 560 + i * 20)],
            1.2, 0.10, CLOTH_SH)
    grain(c, 0.35, 211)
    return c


def make_arm_closeup():
    """左画格的手臂（单独一张，便于擦拭时整条压暗）。画布 200×420，世界 (400,250)。

    从右肩垂下来，到手在画格底部（掌心朝观众、指尖朝下）——草图的构图。
    手背上一小块胶布：留置针贴膜的提示，血氧夹就夹在这只手上。
    """
    w, h = 200, 420
    c = Canvas(w, h)
    # 上臂 → 前臂
    ink(c, [(44, 66), (92, 200), (120, 318)], 28.0, 0.97, SKIN)
    ink(c, [(52, 78), (100, 206), (126, 316)], 9.0, 0.4, SKIN_SH)
    ink(c, [(36, 56), (84, 192), (112, 312)], 1.8, 0.34)
    ink(c, [(58, 80), (104, 212), (130, 322)], 1.4, 0.22)
    # 手掌（掌心朝观众）
    c.ellipse(128, 352, 31, 37, SKIN, 1.0, 2.0)
    # 四指（指尖朝下，微微张开）
    for i in range(4):
        x = 110 + i * 12
        ink(c, [(x, 378), (x - 3, 406)], 9.0, 0.97, SKIN)
        ink(c, [(x + 4, 378), (x + 1, 406)], 1.2, 0.26)
    # 拇指（朝左下）
    ink(c, [(104, 344), (90, 372)], 10.0, 0.97, SKIN)
    ink(c, [(97, 340), (84, 370)], 1.2, 0.26)
    # 手背的胶布（两道交叉）
    ink(c, [(118, 340), (142, 350)], 2.6, 0.5, (0.985, 0.985, 0.982))
    ink(c, [(136, 336), (124, 356)], 2.2, 0.42, (0.985, 0.985, 0.982))
    # 肩端淡出：手臂从身体里"长出来"
    fade_top(c, 70)
    grain(c, 0.32, 223)
    return c


def make_panel_room():
    """右画格内容：监护仪 + 输液架 + 床旁柜。画布 616×666，放在世界 (626,22)。

    监护仪在顶部（屏幕黑的一块留给 NgMonitor 画波形），输液架贴着左缘
    垂到底，滴斗的管子朝右出画（去往左画格孩子的手）；床旁柜占下半，
    盆 / 八音盒 / 毛巾 / 血氧夹都摆在台面上（那些是场景与交互，不在这里）。
    """
    w, h = 616, 666
    c = Canvas(w, h)
    # 监护仪（顶部，壁挂支架）
    ink(c, [(460, 44), (460, 6)], 6.0, 0.8)
    c.ellipse(460, 40, 9, 9, (0.22, 0.22, 0.224), 0.9)
    c.rrect(318, 44, 602, 226, 10.0, (0.30, 0.30, 0.304), 1.0, 2.0)
    c.rrect(330, 56, 590, 214, 6.0, (0.16, 0.16, 0.165), 1.0, 1.6)
    # 屏幕（黑的，NgMonitor 在这里画波形）——世界 (966,88)-(1206,226)
    c.fill_rect(340, 66, 580, 204, (0.075, 0.075, 0.078))
    outline(c, [(340, 66), (340, 204), (580, 204), (580, 66)], 1.6, 0.5)
    # 输液架
    ink(c, [(122, 18), (122, 618)], 4.5, 0.85)
    ink(c, [(136, 18), (136, 618)], 4.5, 0.85)
    ink(c, [(122, 22), (100, 22)], 3.0, 0.7)
    c.fill_rect(84, 612, 180, 632, (0.42, 0.42, 0.416))
    ink(c, [(84, 612), (180, 612)], 1.6, 0.5)
    # 滴斗 + 一滴
    c.ellipse(129, 140, 17, 36, (0.93, 0.93, 0.926), 0.5, 2.0)
    outline(c, [(129, 104), (142, 114), (146, 140), (142, 166), (129, 176),
                (116, 166), (112, 140), (116, 114)], 1.6, 0.55)
    c.poly([(114, 152), (144, 152), (144, 170), (114, 170)],
           (0.82, 0.82, 0.816), 0.4, 1.0)
    c.ellipse(129, 176, 3.4, 4.6, (0.20, 0.20, 0.205), 0.6, 1.0)
    # 管子：朝右出画（接左画格孩子的手背）
    ink(c, [(140, 186), (240, 250), (400, 330), (616, 392)], 2.2, 0.28)
    # 床旁柜（注意 Canvas.rect 画的是椭圆，柜体必须用 poly）
    c.poly([(150, 470), (610, 470), (610, 652), (150, 652)],
           (0.72, 0.72, 0.715), 0.98, 1.6)
    c.fill_rect(150, 470, 610, 488, (0.60, 0.60, 0.596))
    ink(c, [(150, 470), (610, 470)], 2.6, 0.6)
    ink(c, [(150, 470), (150, 652)], 2.0, 0.5)
    ink(c, [(610, 470), (610, 652)], 2.0, 0.5)
    ink(c, [(150, 560), (610, 560)], 1.6, 0.32)
    ink(c, [(150, 606), (610, 606)], 1.6, 0.28)
    c.rrect(360, 516, 424, 530, 3.0, (0.52, 0.52, 0.516), 0.7, 1.2)
    c.rrect(360, 574, 424, 588, 3.0, (0.52, 0.52, 0.516), 0.7, 1.2)
    # 柜子的影子
    wash(c, 380, 662, 220, 14, 0.10)
    grain(c, 0.32, 227)
    return c


# ---------------------------------------------------------------- 第二关 · 分镜构图
#
# 2026-11-01 改版：与第一关同一套「黑底 + 左右两个手绘画格」的语言，但机位
# 是爸爸的（策划书 3.2 病房镜头）：**比奶奶略高一档** —— 更俯，被单盖住的
# 身体占上半格、糖糖的侧脸沉到画格下部、脸从正脸换成侧脸朝右。
#   左画格：侧脸（下）+ 左手（手背留置针胶布清楚可见，单独一张是交互本体）
#           + 输液管从右上方进入画面（带滴斗），垂到左手背上 + 床栏（前景，
#           床铃夹在上面）
#   右画格：窗（右上，灰白的天、远处极淡的风筝）+ 呼吸机挂架（屏幕外壳与
#           波形由交互自己画）+ 床旁柜（八音盒、物品袋、糖都在这格）
# 立杆式输液架没有了：策划书这一关只写「输液管从右上方进入画面」。

def make_ng02_panel_child():
    """第二关左画格：糖糖侧脸特写（爸爸的机位，比奶奶略高）。

    画布 532×650，放在世界 (46,34)。与第一关同一套图形语言，但三处不同：
    机位高一档 → 更俯：被单盖住的身体占上半格，头沉到画格下部；
    脸是侧脸朝右（第一关是正脸）；床栏（前景横杆）上夹着床铃，
    所以头要给床铃让出左下角。
    左手（含留置针贴膜）单独一张是交互本体（ng02_hand_left，摆在
    世界 (400,515)）；这里画一段肩-臂衔接，让它看起来从肩上长出来。
    """
    w, h = 532, 650
    c = Canvas(w, h)

    # 被单盖住的身体：铺满上半格，近侧边缘在画格中部
    c.poly([(0, 336), (120, 330), (250, 348), (380, 300), (532, 318),
            (532, 56), (0, 64)], (0.945, 0.945, 0.94), 0.97, 1.6)
    # 床的远沿：画格顶两道线（机位高 → 远沿更靠上、更扁）
    ink(c, [(0, 64), (532, 56)], 2.4, 0.42)
    ink(c, [(0, 78), (532, 70)], 1.6, 0.24)
    # 被单近侧边缘 + 边缘下的软影
    ink(c, [(0, 336), (120, 330), (250, 348), (380, 300), (532, 318)], 2.2, 0.35)
    ink(c, [(6, 346), (122, 340), (252, 358), (382, 310), (532, 328)], 4.0, 0.08, CLOTH_SH)
    # 被单的褶：顺着身体往远处去
    ink(c, [(90, 130), (250, 104), (430, 92)], 1.6, 0.13, CLOTH_SH)
    ink(c, [(60, 200), (230, 172), (420, 156)], 1.4, 0.11, CLOTH_SH)
    ink(c, [(150, 260), (320, 230), (470, 214)], 1.4, 0.10, CLOTH_SH)

    # 枕头：垫在头底下（画在手臂衔接之前，让手臂压着枕头边）
    c.ellipse(225, 495, 195, 72, (0.985, 0.985, 0.982), 1.0, 2.2)
    ink(c, [(30, 466), (110, 436), (230, 428), (360, 442), (418, 476)], 2.0, 0.28)
    ink(c, [(40, 516), (380, 508)], 1.2, 0.12, CLOTH_SH)

    # 肩-臂衔接：从颈后（藏在头后面）伸向右手边那件左手交互的本体。
    # 与 ng02_hand_left 同一档皮肤（SKIN2），接缝处本体自带淡入，看不出缝。
    ink(c, [(262, 468), (298, 502), (338, 524), (378, 534)], 56.0, 0.97, SKIN2)
    ink(c, [(266, 486), (300, 516), (340, 536), (378, 546)], 16.0, 0.35, SKIN2_SH)
    ink(c, [(262, 442), (298, 476), (338, 498), (378, 508)], 1.8, 0.30)
    ink(c, [(266, 494), (300, 528), (340, 550), (378, 560)], 1.4, 0.20)

    # 头：侧脸朝右，闭眼（中心 ≈ 世界 (251,459)，画格下部偏左）
    c.ellipse(205, 425, 74, 72, SKIN, 1.0, 2.2)
    # 头发：盖住后脑与头顶
    c.poly([(139, 431), (133, 385), (153, 347), (189, 329), (231, 333),
            (265, 357), (277, 389), (273, 413), (257, 381), (231, 357),
            (197, 349), (165, 361), (145, 389)], (0.33, 0.33, 0.335), 0.92)
    ink(c, [(139, 431), (133, 385), (153, 347), (189, 329), (231, 333),
            (265, 357), (277, 389), (273, 413)], 2.2, 0.5)
    ink(c, [(173, 361), (189, 381), (185, 405)], 1.2, 0.20, (0.22, 0.22, 0.225))
    ink(c, [(221, 345), (231, 371), (225, 397)], 1.2, 0.18, (0.22, 0.22, 0.225))
    # 侧脸轮廓：额 → 眉弓 → 鼻 → 唇 → 颏 → 颌
    ink(c, [(271, 385), (277, 409), (273, 423), (277, 431), (289, 441),
            (278, 447), (285, 455), (276, 459), (282, 466), (271, 480),
            (249, 492), (221, 497)], 1.8, 0.5)
    # 闭眼（一条轻弧 + 睫毛）
    ink(c, [(237, 419), (257, 423)], 2.2, 0.55)
    ink(c, [(257, 423), (262, 420)], 1.3, 0.4)
    # 眉（很淡）
    ink(c, [(233, 401), (265, 403)], 1.5, 0.22)
    # 耳
    ink(c, [(177, 421), (168, 437), (178, 451)], 1.6, 0.32)
    ink(c, [(175, 429), (173, 441)], 1.0, 0.20)
    # 鼻孔一小点 + 脸颊的软影
    c.ellipse(280, 442, 1.8, 1.3, INK, 0.30, 1.0)
    wash(c, 229, 461, 42, 20, 0.05)

    # 床栏（前景横杆）：床铃夹在上面。画布 y≈556..580 → 世界 590..614
    c.fill_rect(0, 556, 532, 580, (0.905, 0.905, 0.90))
    ink(c, [(0, 556), (532, 556)], 2.6, 0.50)
    ink(c, [(0, 580), (532, 580)], 2.0, 0.40)
    # 两根立柱（朝画格底伸出，被画格边裁掉）
    ink(c, [(34, 580), (34, 648)], 4.5, 0.40)
    ink(c, [(498, 580), (498, 648)], 4.5, 0.40)

    grain(c, 0.35, 233)
    return c


def make_ng02_panel_room():
    """第二关右画格：窗 + 呼吸机挂架 + 床旁柜。画布 616×666，世界 (626,22)。

    呼吸机只显示屏幕边缘：外壳、波形和消音区由 InteractNg_Vent 自己画
    （挂在世界 (790,150)），这里只画从画格顶垂下来的挂架短线。
    柜面在世界 y≈492：八音盒、物品袋、糖都摆在这条线上（那些是场景节点）。
    """
    w, h = 616, 666
    c = Canvas(w, h)

    # 窗（右上）：外面是灰白的天，没有太阳（远处风筝单独一张，可淡出）
    wx0, wy0, wx1, wy1 = 324, 38, 574, 258
    # 窗框（fill_rect —— Canvas.rect 是椭圆，不能用）
    c.fill_rect(wx0 - 10, wy0 - 10, wx1 + 10, wy1 + 10, (0.80, 0.80, 0.795))
    c.fill_rect(wx0, wy0, wx1, wy1, GLASS)
    c.fill_rect(wx0, wy0, wx1, wy0 + 88, (0.905, 0.905, 0.90))
    ink(c, [(wx0, wy0 + 88), (wx1, wy0 + 88)], 1.2, 0.20)
    # 窗棂：一竖一横
    ink(c, [(wx0, wy0), (wx0, wy1)], 2.4, 0.55)
    ink(c, [(wx1, wy0), (wx1, wy1)], 2.4, 0.55)
    ink(c, [(wx0, wy0), (wx1, wy0)], 2.4, 0.55)
    ink(c, [(wx0, wy1), (wx1, wy1)], 2.4, 0.55)
    ink(c, [((wx0 + wx1) * 0.5, wy0), ((wx0 + wx1) * 0.5, wy1)], 3.0, 0.45)
    ink(c, [(wx0, (wy0 + wy1) * 0.52), (wx1, (wy0 + wy1) * 0.52)], 2.0, 0.35)
    # 玻璃上两片极淡的反光
    c.poly([(wx0 + 18, wy1 - 18), (wx0 + 74, wy0 + 12), (wx0 + 116, wy0 + 12),
            (wx0 + 60, wy1 - 18)], (1.0, 1.0, 1.0), 0.20)

    # 呼吸机挂架：从画格顶垂到屏幕外壳上缘（外壳由交互画，世界 y≈77）
    # 线要够粗够深 —— 太细太淡的话那块屏看起来像悬空挂着的
    ink(c, [(164, 20), (164, 60)], 6.5, 0.75)
    c.ellipse(164, 30, 8, 8, (0.26, 0.26, 0.264), 0.85)
    c.fill_rect(156, 52, 172, 62, (0.42, 0.42, 0.416))

    # 床旁柜（poly —— rect 是椭圆）：台面在世界 y≈492，柜体到画格底
    c.poly([(140, 470), (600, 470), (600, 652), (140, 652)],
           (0.72, 0.72, 0.715), 0.98, 1.6)
    c.fill_rect(140, 470, 600, 488, (0.60, 0.60, 0.596))
    ink(c, [(140, 470), (600, 470)], 2.6, 0.6)
    ink(c, [(140, 470), (140, 652)], 2.0, 0.5)
    ink(c, [(600, 470), (600, 652)], 2.0, 0.5)
    ink(c, [(140, 556), (600, 556)], 1.6, 0.32)
    ink(c, [(140, 600), (600, 600)], 1.6, 0.28)
    c.rrect(350, 512, 414, 526, 3.0, (0.52, 0.52, 0.516), 0.7, 1.2)
    c.rrect(350, 568, 414, 582, 3.0, (0.52, 0.52, 0.516), 0.7, 1.2)
    # 柜子的影子
    wash(c, 370, 662, 220, 14, 0.10)

    grain(c, 0.32, 239)
    return c


def make_ng02_far_kites():
    """窗里远处一两只风筝：极淡的墨，只够看出「天上有东西在飞」。

    收尾时这一整张淡出（策划书：窗外风筝已看不见，只剩一块空白天）。
    画布 110×105，放进窗**左上那一格玻璃**里（世界 ≈ (1012,112)）——
    必须整格装下：风筝贴图压在窗棂上会变成「风筝在玻璃前面」。
    """
    w, h = 110, 105
    c = Canvas(w, h)

    # 近处那只（大一点、稍微清楚一点）
    kx, ky, s = 38, 44, 13.0
    outline(c, [(kx, ky - s * 1.25), (kx + s * 0.8, ky), (kx, ky + s * 1.4),
                (kx - s * 0.8, ky)], 1.5, 0.26, 61)
    ink(c, [(kx, ky - s * 1.25), (kx, ky + s * 1.4)], 0.9, 0.16, INK, 0.8, 62)
    ink(c, [(kx - s * 0.8, ky), (kx + s * 0.8, ky)], 0.9, 0.16, INK, 0.8, 63)
    # 尾巴：两段很松的波
    ink(c, [(kx - 3, ky + s * 1.4), (kx - 11, ky + s * 1.4 + 10),
            (kx - 5, ky + s * 1.4 + 19)], 1.1, 0.13, INK, 1.6, 64)

    # 更远处那只（更小、更淡）
    kx2, ky2, s2 = 76, 22, 9.0
    outline(c, [(kx2, ky2 - s2 * 1.25), (kx2 + s2 * 0.8, ky2),
                (kx2, ky2 + s2 * 1.4), (kx2 - s2 * 0.8, ky2)], 1.2, 0.17, 65)
    ink(c, [(kx2 - 3, ky2 + s2 * 1.4), (kx2 - 9, ky2 + s2 * 1.4 + 9)],
        1.0, 0.10, INK, 1.4, 66)

    grain(c, 0.10, 241)
    return c


# ---------------------------------------------------------------- 第二关的声音
#
# 与第一关的分工：第一关的主声部是八音盒（一条能听出旋律的曲子）；
# 第二关的主声部是呼吸机（周期送气），旋律退到很远处、只剩几个单音。
# 策划书 3.4 里"呼吸机送气与呼气声第一次成为主声部"，说的就是这个。

def piano_note(t, f, amp=0.5, dec=1.9):
    """钢琴的一记单音：基频 + 一根轻微失谐的弦 + 三次泛音。

    与八音盒的区别：起振更硬、泛音掉得更快、没有金属那一层"叮"。
    第二关的曲子是**弹**出来的，不是拧出来的。
    """
    if t <= 0.0:
        return 0.0
    env = math.exp(-t * dec) * (1.0 - math.exp(-t * 420.0))
    v = math.sin(TAU * f * t)
    v += 0.15 * math.sin(TAU * f * 1.0007 * t)
    v += 0.40 * math.sin(TAU * f * 2.0 * t) * math.exp(-t * dec * 1.6)
    v += 0.16 * math.sin(TAU * f * 3.01 * t) * math.exp(-t * dec * 2.8)
    v += 0.07 * math.sin(TAU * f * 4.02 * t) * math.exp(-t * dec * 4.2)
    return v * env * amp


# D 多利亚，56 BPM，24 拍。音符之间留很多空 —— 这一关的"伴奏"是呼吸机。
MELODY_FALL = [
    (0.0, "D4", 2.0), (2.0, "F4", 1.7), (3.5, "A4", 1.4),
    (6.0, "G4", 1.8), (8.0, "F4", 1.6), (9.5, "E4", 1.3),
    (12.0, "D4", 2.0), (14.0, "C4", 1.6), (15.5, "A3", 1.4),
    (18.0, "D4", 1.8), (19.5, "E4", 1.3), (21.0, "F4", 1.5),
    (22.5, "D4", 2.2),
]
BASS_FALL = [(0.0, 73.42), (12.0, 110.00)]


def make_bgm_fall():
    """第二关的主旋律：稀疏的钢琴 + 一层很长很低的垫 + 窗外的风。

    32 秒一个循环。没有一句"乐句"是完整的 —— 爸爸在想事情，
    想到一半就被呼吸机打断，所以旋律总是两三个音就停。
    """
    beat = 60.0 / 56.0
    total = int(24 * beat * SR)
    buf = [0.0] * total

    for (b, name, dec) in MELODY_FALL:
        start = int(b * beat * SR)
        n = int(SR * 4.6)
        for i in range(n):
            t = i / float(SR)
            v = piano_note(t, NOTE[name], 0.30, dec)
            if abs(v) < 1e-5 and t > 0.08:
                break
            buf[(start + i) % total] += v

    for (b, f) in BASS_FALL:
        start = int(b * beat * SR)
        n = int(SR * 8.0)
        for i in range(n):
            t = i / float(SR)
            env = (1.0 - math.exp(-t * 1.1)) * math.exp(-t * 0.20)
            v = math.sin(TAU * f * t) * 0.075 + math.sin(TAU * f * 2.0 * t) * 0.020
            buf[(start + i) % total] += v * env

    # 窗外的风：两个周期不同的起伏叠在一起，听不出循环点
    rnd = random.Random(2027)
    wind = biquad_bandpass([rnd.random() * 2.0 - 1.0 for _ in range(total)],
                           720.0, 0.55)
    for i in range(total):
        t = i / float(SR)
        k = 0.5 + 0.5 * math.sin(TAU * t / 11.3) * math.sin(TAU * t / 23.1 + 0.7)
        buf[i] += wind[i] * 0.013 * k

    _save_audio("bgm_ng_fall.wav", buf, 0.70)


def make_amb_vent():
    """第二关的环境层：呼吸机的周期送气 + 空调低鸣 + 一次输液泵、一次远处脚步。

    这是这一关的"节拍器"：4 秒一次，比第一关的 PICU 底噪近得多、清楚得多。
    """
    dur = 24.0
    n = int(dur * SR)
    buf = [0.0] * n

    # 空调低鸣
    for i in range(n):
        t = i / float(SR)
        buf[i] += math.sin(TAU * 58.0 * t) * 0.018 + math.sin(TAU * 116.0 * t) * 0.007

    # 房间底噪
    rnd = random.Random(331)
    hiss = biquad_lowpass([rnd.random() * 2.0 - 1.0 for _ in range(n)], 900.0)
    for i in range(n):
        buf[i] += hiss[i] * 0.009

    # 送气：每 4 秒一次，1.45 秒，起 0.32 / 平 0.35 / 收 0.78
    rnd2 = random.Random(332)
    flow = biquad_bandpass([rnd2.random() * 2.0 - 1.0 for _ in range(int(SR * 1.6))],
                           460.0, 0.8)
    for k in range(6):
        start = int((k * 4.0 + 0.15) * SR)
        ln = int(1.45 * SR)
        for i in range(ln):
            if start + i >= n:
                break
            t = i / float(SR)
            if t < 0.32:
                env = t / 0.32
            elif t < 0.67:
                env = 1.0
            else:
                env = max(0.0, 1.0 - (t - 0.67) / 0.78)
            env = env * env * (3.0 - 2.0 * env)
            buf[start + i] += flow[i % len(flow)] * env * 0.050
            buf[start + i] += math.sin(TAU * 92.0 * t) * env * 0.014

    # 输液泵：8 秒时一声很轻的"嗒"
    i0 = int(8.0 * SR)
    for i in range(int(0.4 * SR)):
        if i0 + i >= n:
            break
        t = i / float(SR)
        buf[i0 + i] += math.sin(TAU * 420.0 * t) * math.exp(-t * 60.0) * 0.055

    # 走廊上很远的脚步（18 秒）
    rnd3 = random.Random(333)
    for k in range(3):
        i0 = int((18.0 + k * 0.55) * SR)
        for i in range(int(0.2 * SR)):
            if i0 + i >= n:
                break
            t = i / float(SR)
            v = math.sin(TAU * 104.0 * t) * math.exp(-t * 36.0) * 0.05
            v += (rnd3.random() * 2.0 - 1.0) * math.exp(-t * 90.0) * 0.03
            buf[i0 + i] += v

    buf = _loop_norm(buf)
    _save_audio("amb_ng_vent.wav", buf, 0.62)


def make_sfx_wind_out():
    """窗外的秋风：3.6 秒，一阵一阵（开场镜头那 5 秒用）。"""
    n = int(3.6 * SR)
    rnd = random.Random(511)
    w = biquad_bandpass([rnd.random() * 2.0 - 1.0 for _ in range(n)], 680.0, 0.5)
    buf = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        env = math.sin(math.pi * min(1.0, t / 3.6)) ** 1.6
        env *= 0.70 + 0.30 * math.sin(TAU * t / 1.7)
        buf[i] = w[i] * env * 0.30
    _save_audio("sfx_ng_wind_out.wav", buf, 0.52)


def make_sfx_kid_call():
    """远处一个孩子喊了一声。

    合成人声很容易变成怪声，所以这里只做"远处传来的一个元音"：
    300Hz 基频 + 两个共振峰 + 一句喊人的语调（先上滑、再落下），
    过一层低通去掉齿音，再加两条延迟当作走廊。听不清内容是对的 —— 它在画面外。
    """
    n = int(1.05 * SR)
    buf = [0.0] * n
    f0 = 300.0
    for i in range(n):
        t = i / float(SR)
        if t < 0.18:
            f = f0 * (1.0 + 0.12 * t / 0.18)
        else:
            f = f0 * 1.12 * math.exp(-(t - 0.18) * 2.2)
        ph = TAU * f * t
        v = math.sin(ph) * 0.50
        v += 0.30 * math.sin(ph * 2.33) * (0.6 + 0.4 * math.sin(TAU * 4.0 * t))
        v += 0.16 * math.sin(ph * 4.00) * (0.5 + 0.5 * math.sin(TAU * 5.0 * t))
        env = math.sin(math.pi * min(1.0, t / 1.05)) ** 1.2
        buf[i] = v * env
    buf = biquad_lowpass(buf, 1700.0)
    d = int(0.09 * SR)
    out = [0.0] * n
    for i in range(n):
        out[i] = buf[i]
        if i >= d:
            out[i] += buf[i - d] * 0.34
        if i >= 2 * d:
            out[i] += buf[i - 2 * d] * 0.16
    _save_audio("sfx_ng_kid_call.wav", out, 0.40)


def make_sfx_reel():
    """线轴空转：一连串越来越慢的咔哒，最后停住（风筝断线之后那一下）。"""
    dur = 1.7
    n = int(dur * SR)
    buf = [0.0] * n
    rnd = random.Random(601)
    t = 0.0
    gap = 0.045
    while t < dur - 0.1:
        i0 = int(t * SR)
        amp = 0.85 * (1.0 - t / dur) + 0.15
        for i in range(int(0.035 * SR)):
            if i0 + i >= n:
                break
            tt = i / float(SR)
            buf[i0 + i] += (math.sin(TAU * 900.0 * tt) * 0.45 +
                            (rnd.random() * 2.0 - 1.0) * 0.35) * \
                math.exp(-tt * 120.0) * amp * 0.32
        t += gap
        gap *= 1.10
    _save_audio("sfx_ng_reel.wav", buf, 0.36)


def make_sfx_lock():
    """门锁：一声金属的"咔"，尾巴带一点弹簧。"""
    n = int(0.34 * SR)
    buf = [0.0] * n
    rnd = random.Random(701)
    for i in range(n):
        t = i / float(SR)
        v = math.sin(TAU * 1750.0 * t) * math.exp(-t * 70.0) * 0.5
        v += math.sin(TAU * 980.0 * t) * math.exp(-t * 42.0) * 0.35
        v += (rnd.random() * 2.0 - 1.0) * math.exp(-t * 160.0) * 0.32
        buf[i] = v
    _save_audio("sfx_ng_lock.wav", buf, 0.42)


def make_sfx_sanitizer():
    """洗手液：两下按压。"""
    dur = 0.95
    n = int(dur * SR)
    buf = [0.0] * n
    for (start, amp) in [(0.0, 1.0), (0.34, 0.8)]:
        i0 = int(start * SR)
        for i in range(int(0.16 * SR)):
            if i0 + i >= n:
                break
            t = i / float(SR)
            buf[i0 + i] += math.sin(TAU * 240.0 * t) * math.exp(-t * 55.0) * amp * 0.5
            buf[i0 + i] += math.sin(TAU * 640.0 * t) * math.exp(-t * 90.0) * amp * 0.2
    _save_audio("sfx_ng_sanitizer.wav", buf, 0.40)


def make_sfx_alarm():
    """呼吸机的短促报警：三声一样高的短音。

    不带音乐性 —— 它必须听起来像"东西坏了"，而不是像一句旋律。
    策划书 3.4：这声响起来之后，床铃才亮。
    """
    dur = 0.95
    n = int(dur * SR)
    buf = [0.0] * n
    for k in range(3):
        i0 = int((k * 0.28) * SR)
        for i in range(int(0.13 * SR)):
            if i0 + i >= n:
                break
            t = i / float(SR)
            env = min(1.0, t / 0.006) * math.exp(-t * 3.0)
            env *= max(0.0, min(1.0, (0.13 - t) / 0.02))
            buf[i0 + i] += (math.sin(TAU * 1120.0 * t) * 0.55 +
                            math.sin(TAU * 2240.0 * t) * 0.16) * env
    _save_audio("sfx_ng_alarm.wav", buf, 0.46)


def make_sfx_steps():
    """走廊里的脚步：四下，由远及近。"""
    dur = 2.4
    n = int(dur * SR)
    buf = [0.0] * n
    rnd = random.Random(811)
    for k in range(4):
        i0 = int((0.15 + k * 0.52) * SR)
        amp = 0.25 + 0.25 * k
        for i in range(int(0.20 * SR)):
            if i0 + i >= n:
                break
            t = i / float(SR)
            v = math.sin(TAU * (110.0 - k * 6.0) * t) * math.exp(-t * 34.0) * 0.5
            v += (rnd.random() * 2.0 - 1.0) * math.exp(-t * 90.0) * 0.28
            buf[i0 + i] += v * amp
    buf = biquad_lowpass(buf, 1400.0)
    _save_audio("sfx_ng_steps.wav", buf, 0.34)


def make_sfx_pump():
    """输液泵：一声很轻的电机"嗒"。"""
    n = int(0.42 * SR)
    buf = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        buf[i] = (math.sin(TAU * 420.0 * t) * math.exp(-t * 60.0) * 0.35 +
                  math.sin(TAU * 1260.0 * t) * math.exp(-t * 120.0) * 0.12)
    _save_audio("sfx_ng_pump.wav", buf, 0.34)


def make_sfx_candy():
    """糖纸：塑料薄膜被捏响，三四下碎响。"""
    dur = 0.55
    n = int(dur * SR)
    rnd = random.Random(907)
    raw = biquad_bandpass([rnd.random() * 2.0 - 1.0 for _ in range(n)], 3200.0, 1.1)
    buf = [0.0] * n
    for k in range(6):
        i0 = int((0.02 + k * 0.075) * SR)
        amp = 0.55 + 0.45 * rnd.random()
        for i in range(int(0.055 * SR)):
            if i0 + i >= n:
                break
            t = i / float(SR)
            buf[i0 + i] += raw[i0 + i] * math.exp(-t * 55.0) * amp * 0.55
    _save_audio("sfx_ng_candy.wav", buf, 0.44)


def make_sfx_zip():
    """拉链合上：一串很密的细齿声，从头到尾。"""
    dur = 0.72
    n = int(dur * SR)
    rnd = random.Random(1009)
    raw = biquad_bandpass([rnd.random() * 2.0 - 1.0 for _ in range(n)], 2600.0, 1.4)
    buf = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        gate = 0.5 + 0.5 * math.sin(TAU * (90.0 * t + 40.0 * t * t))
        env = math.sin(math.pi * min(1.0, t / dur)) ** 0.8
        buf[i] = raw[i] * gate * env * 0.55
    _save_audio("sfx_ng_zip.wav", buf, 0.40)


def make_sfx_chair():
    """椅子挪动：一声木头刮地。"""
    dur = 0.85
    n = int(dur * SR)
    rnd = random.Random(1103)
    raw = biquad_bandpass([rnd.random() * 2.0 - 1.0 for _ in range(n)], 900.0, 0.9)
    buf = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        env = math.sin(math.pi * min(1.0, t / dur)) ** 1.4
        buf[i] = raw[i] * env * 0.40 + math.sin(TAU * 140.0 * t) * env * 0.10
    _save_audio("sfx_ng_chair.wav", buf, 0.34)


def make_sfx_door():
    """病房门：把手转动 + 门轴一声长音 + 合上的闷响。"""
    dur = 1.4
    n = int(dur * SR)
    buf = [0.0] * n
    rnd = random.Random(1201)
    for i in range(int(0.12 * SR)):
        t = i / float(SR)
        buf[i] += math.sin(TAU * 1500.0 * t) * math.exp(-t * 80.0) * 0.30
    hinge = biquad_bandpass([rnd.random() * 2.0 - 1.0 for _ in range(n)], 520.0, 3.0)
    for i in range(int(0.25 * SR), int(0.95 * SR)):
        t = (i - 0.25 * SR) / float(SR)
        env = math.sin(math.pi * min(1.0, t / 0.7)) ** 1.2
        buf[i] += hinge[i] * env * 0.32 + math.sin(TAU * 320.0 * t) * env * 0.07
    i0 = int(1.0 * SR)
    for i in range(int(0.25 * SR)):
        if i0 + i >= n:
            break
        t = i / float(SR)
        buf[i0 + i] += math.sin(TAU * 96.0 * t) * math.exp(-t * 26.0) * 0.5
    _save_audio("sfx_ng_door.wav", buf, 0.46)


def make_sfx_flow():
    """气流：只读面板里按住 1.2 秒时放大出来的那一段送气。"""
    dur = 1.6
    n = int(dur * SR)
    rnd = random.Random(1301)
    raw = biquad_bandpass([rnd.random() * 2.0 - 1.0 for _ in range(n)], 480.0, 0.7)
    buf = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        env = max(0.0, min(1.0, t / 0.18) * min(1.0, (dur - t) / 0.30))
        buf[i] = raw[i] * env * 0.50 + math.sin(TAU * 88.0 * t) * env * 0.11
    _save_audio("sfx_ng_flow.wav", buf, 0.50)


def make_sfx_cloth():
    """布料摩擦。

    第一关的握手演出一直在播 `ng_cloth`，但这条音效从来没被生成过 ——
    `play_sfx` 找不到就静默返回，所以那一声一直是空的。这里补上。
    """
    dur = 0.62
    n = int(dur * SR)
    rnd = random.Random(1409)
    raw = biquad_bandpass([rnd.random() * 2.0 - 1.0 for _ in range(n)], 1600.0, 0.8)
    buf = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        env = math.sin(math.pi * min(1.0, t / dur)) ** 1.6
        buf[i] = raw[i] * env * 0.35
    _save_audio("sfx_ng_cloth.wav", buf, 0.30)


def make_sfx_drip():
    """输液滴斗：一滴。很小 —— 第二关的收尾要靠它数拍子。"""
    n = int(0.22 * SR)
    buf = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        buf[i] = (math.sin(TAU * 1500.0 * t) * math.exp(-t * 70.0) * 0.35 +
                  math.sin(TAU * 2600.0 * t) * math.exp(-t * 120.0) * 0.12)
    _save_audio("sfx_ng_drip.wav", buf, 0.32)


# ---------------------------------------------------------------- 第三关 · 分镜构图
#
# 2026-11-01：第三大关拆成三关（护士关 / 沟通关 / 告别关），但**只有一套构图语言**：
# 黑底 + 左右两块手绘画格，与第一、二关同一副骨架（直接复用 ng01_bg_panels）。
#
#   护士关   左＝床与糖糖（护士站得最高，最俯）＋床铃＋她手背的静脉接口
#            右＝输液架与透明袋、监护仪、抢救车（从右缘进来）、医生的手套、记录板、矮柜
#   玻璃后   左＝隔着玻璃看见的床（虚影）   右＝妈妈的侧影与按在玻璃上的手
#   床帘外   左＝半开的床帘与走廊的光       右＝医生的肩、爸爸的背影
#   告别     左＝白被下的糖糖（低机位）     右＝妈妈的手、矮柜与八音盒、设备
#
# 尺寸与前两关一致：左画格 532×650 @(46,34)，右画格 616×666 @(626,22)。


# ---------------------------------------------------------------- 第三关共用的小部件

def veil(c, color, alpha):
    """把整张画布朝某个颜色压一层（"隔着一层玻璃"的用法）。

    只改 RGB、不改 alpha：玻璃后面的东西还是原样，只是全部退后一档。
    """
    for i in range(c.w * c.h):
        o = i * 4
        if c.px[o + 3] <= 0.001:
            continue
        for k in range(3):
            c.px[o + k] = c.px[o + k] * (1.0 - alpha) + color[k] * alpha


def hair_cap(c, cx, cy, rx, ry, color=(0.33, 0.33, 0.335), alpha=0.93,
             edge=0.5, sweep=1.03, low=0.26):
    """盖在头顶的一片头发：椭圆的上半 + 一条扫过额头的发际线。

    以前这里是手写的一串点，画出来是个多边形的"皇冠"——头发必须严格贴着头，
    所以干脆按角度在上半圆上取点，再沿水平线收口。
    `low` 是收口线离头心的距离（ry 的比例）：负值 = 收在眼睛上方，
    正值 = 盖到颧骨。侧脸要露出额头和眼，孩子那张必须是负的。
    """
    pts = []
    for a in range(180, 361, 10):
        r = math.radians(a)
        pts.append((cx + rx * sweep * math.cos(r),
                    cy + ry * sweep * math.sin(r)))
    pts.append((cx + rx * sweep * 0.94, cy + ry * low))
    pts.append((cx - rx * sweep * 0.94, cy + ry * low))
    c.poly(pts, color, alpha, 1.6)
    ink(c, pts[:-2], 2.0, edge, INK, 1.0, 41)


def torso(cx, y_base, half_w, height):
    """上身剪影的轮廓点（闭合）：肩是两个圆，中间收成脖子，双臂垂到 y_base。

    `height` 是**从画框底到头心**的高度：肩线、颈口都由它推出来，
    这样换一个人只需要换三个数，头和肩永远不会脱节（以前是各画各的，
    爸爸的脑袋飘在肩膀上面七十像素）。
    """
    hr = height * 0.115
    neck = y_base - height + hr * 1.80
    sh = neck + hr * 0.30
    sw = half_w * 0.34
    pts = [(cx - half_w, y_base), (cx - half_w * 0.99, sh + sw * 0.55)]
    for a in range(180, 292, 14):
        r = math.radians(a)
        pts.append((cx - half_w * 0.66 + sw * math.cos(r),
                    sh + sw * math.sin(r) * 0.88))
    pts.append((cx - hr * 0.44, neck))
    pts.append((cx + hr * 0.44, neck))
    for a in range(268, 380, 14):
        r = math.radians(a)
        pts.append((cx + half_w * 0.66 + sw * math.cos(r),
                    sh + sw * math.sin(r) * 0.88))
    pts.append((cx + half_w * 0.99, sh + sw * 0.55))
    pts.append((cx + half_w, y_base))
    return pts, hr, (cx, y_base - height + hr)


def figure(c, cx, y_base, half_w, height, color, alpha=0.95,
           hair_color=None, edge=0.24, hair_alpha=0.95):
    """画一个"人"：上身剪影 + 头（可选头发）。返回头心坐标。

    剪影的用处是"这是个人、但看不清是谁" —— 所以不画五官，只给轮廓、
    头发，和一条比轮廓更深的边缘。妈妈、爸爸、奶奶都用它，只有大小和
    颜色不同。
    """
    pts, hr, head = torso(cx, y_base, half_w, height)
    c.poly(pts, color, alpha, 2.0)
    ink(c, pts[:-1], 1.6, edge)
    c.ellipse(head[0], head[1], hr * 0.94, hr, color, alpha, 2.4)
    if hair_color is not None:
        hair_cap(c, head[0], head[1], hr * 0.94, hr, hair_color, hair_alpha,
                 edge * 1.4, 1.03)
    return head


def person(c, cx, y_base, half_w, head_cy, head_r, color, alpha=0.95,
           hair_color=None, edge=0.24, hair_alpha=0.95, low=0.26):
    """斜肩剪影：一个头 + 一块上窄下宽的肩胸。返回头心坐标。

    和 `figure()` 的唯一区别在**肩**：figure 用两个圆当肩，圆一大就比头还高，
    远看是"三个头"（告别段那组人正是这样，读成了四个脑袋）。
    这里肩是从颈根向外的一条缓坡，所以两三个人并排贴着也不会混。
    参数顺序与 `figure()` 一致（color, alpha, hair_color, edge, hair_alpha）。
    """
    top = head_cy + head_r * 0.55
    drop = y_base - top
    pts = [(cx - half_w, y_base),
           (cx - half_w * 0.88, top + drop * 0.20),
           (cx - half_w * 0.36, top + drop * 0.03),
           (cx, top),
           (cx + half_w * 0.36, top + drop * 0.03),
           (cx + half_w * 0.88, top + drop * 0.20),
           (cx + half_w, y_base)]
    c.poly(pts, color, alpha, 2.0)
    ink(c, pts[:-1], 1.5, edge)
    c.ellipse(cx, head_cy, head_r * 0.94, head_r, color, alpha, 2.2)
    if hair_color is not None:
        hair_cap(c, cx, head_cy, head_r * 0.94, head_r, hair_color,
                 hair_alpha, edge * 1.5, 1.03, low)
    return (cx, head_cy)


def make_ng03_panel_bed():
    """护士关左画格：糖糖的床（护士的第一人称，比爸爸还高一档）。

    三个与前两关不同的地方：
      · 更俯 —— 被单盖住的身体占满上半格，头更小、更靠上；
      · 床栏在最下方（护士的手要越过它去碰她），床铃夹在床栏左端；
      · 她右手的手背朝上摊在床沿，**静脉接口**就画在这里 ——
        第二、三轮把注射器拖过来，落点就是这个小方块（世界 ≈ (426,500)）。
    """
    w, h = 532, 650
    c = Canvas(w, h)
    # 先铺满一张纸：画格是不透明的，下面的黑底不该从缝里透出来
    c.fill_rect(0, 0, w, h, (0.968, 0.968, 0.963), 1.0)

    # 被单（盖住的身体）：铺满上半格，近侧边缘是一条很缓的线（不能像山脊）
    sheet_edge = [(0, 306), (110, 296), (240, 306), (370, 292), (532, 300)]
    c.poly(sheet_edge + [(532, 52), (0, 60)], (0.928, 0.928, 0.923), 1.0, 1.6)
    ink(c, [(0, 60), (532, 52)], 2.6, 0.42)
    ink(c, [(0, 74), (532, 66)], 1.6, 0.20)
    ink(c, sheet_edge, 2.4, 0.40)
    wash(c, 266, 314, 260, 14, 0.10)
    ink(c, [(70, 130), (240, 104), (430, 92)], 1.6, 0.13, CLOTH_SH)
    ink(c, [(46, 196), (220, 168), (410, 152)], 1.4, 0.11, CLOTH_SH)
    ink(c, [(120, 252), (300, 226), (460, 210)], 1.4, 0.10, CLOTH_SH)
    # 被单下面身体的轮廓（两道很轻的起伏，说明"被子下面是有人 的"）
    ink(c, [(0, 168), (120, 152), (260, 158), (400, 142), (532, 150)], 1.2, 0.07,
        CLOTH_SH)

    # 枕头
    c.ellipse(206, 468, 196, 64, (0.985, 0.985, 0.982), 1.0, 2.2)
    ink(c, [(24, 444), (100, 418), (216, 410), (340, 422), (396, 452)], 2.0, 0.26)
    ink(c, [(36, 498), (346, 490)], 1.2, 0.10, CLOTH_SH)

    # 肩 → 右前臂 → 手背（朝上，摊在床沿）。压在被单上的那一侧加一道软影。
    arm = [(246, 466), (296, 494), (344, 508), (378, 512)]
    ink(c, [(x, y + 22) for (x, y) in arm], 30.0, 0.10, CLOTH_SH)
    ink(c, arm, 50.0, 0.97, SKIN2)
    ink(c, [(246, 484), (298, 508), (346, 520), (378, 524)], 14.0, 0.30, SKIN2_SH)
    ink(c, [(246, 442), (296, 470), (344, 484), (378, 488)], 1.8, 0.26)
    ink(c, [(250, 490), (300, 514), (346, 528), (378, 532)], 1.4, 0.16)

    # 手：手背朝上，四指朝右（指尖被画格边缘裁掉一点，像伸出了画面）
    c.ellipse(398, 512, 32, 27, SKIN2, 1.0, 2.0)
    edge = [(398 + 31.0 * math.cos(math.radians(a)),
             512 + 26.0 * math.sin(math.radians(a))) for a in range(-70, 111, 12)]
    ink(c, edge, 1.6, 0.30, INK, 1.0, 43)
    for i in range(4):
        y = 498 + i * 10
        finger(c, 424, y + 3, 452 - i * 2, y, 9.0, SKIN2, 0.34, 0.20)
    # 静脉接口：手背（手腕一侧）一小块贴膜 + 一个方接口 + 一根细管（朝画格外去）
    c.rrect(374, 498, 402, 526, 5.0, (0.985, 0.985, 0.982), 0.85, 1.4)
    ink(c, [(374, 498), (402, 498), (402, 526), (374, 526)], 1.2, 0.26)
    c.rrect(381, 505, 397, 519, 3.0, (0.795, 0.795, 0.79), 0.98, 1.2)
    ink(c, [(381, 505), (397, 505), (397, 519), (381, 519)], 1.5, 0.55)
    ink(c, [(397, 512), (452, 502), (524, 486)], 2.0, 0.26)

    # 头：侧脸朝右，闭眼（把第二关那张按 0.84 缩到画格上部）
    c.ellipse(196, 396, 62, 60, SKIN, 1.0, 2.2)
    hair_cap(c, 196, 396, 62, 60, (0.33, 0.33, 0.335), 0.92, 0.5, 1.02, -0.18)
    ink(c, [(170, 344), (182, 360), (178, 382)], 1.2, 0.18, (0.22, 0.22, 0.225))
    ink(c, [(214, 336), (223, 356), (218, 378)], 1.2, 0.16, (0.22, 0.22, 0.225))
    # 侧脸轮廓：额 → 眉弓 → 鼻 → 唇 → 颏 → 颌（点要疏，密了就成锯齿）
    ink(c, [(252, 362), (259, 390), (253, 402), (264, 416), (253, 428),
            (259, 440), (244, 454), (216, 462)], 1.8, 0.46)
    ink(c, [(224, 392), (243, 396)], 2.2, 0.52)
    ink(c, [(243, 396), (248, 393)], 1.3, 0.38)
    ink(c, [(220, 376), (247, 378)], 1.5, 0.20)
    ink(c, [(172, 393), (163, 409), (172, 423)], 1.6, 0.30)
    ink(c, [(170, 401), (168, 413)], 1.0, 0.18)
    c.ellipse(261, 413, 1.8, 1.3, INK, 0.28, 1.0)
    wash(c, 216, 434, 38, 17, 0.05)

    # 床栏（前景横杆）：比前两关更靠上一点（机位高 → 栏板压得低）
    c.fill_rect(0, 556, 532, 582, (0.905, 0.905, 0.90))
    ink(c, [(0, 556), (532, 556)], 2.6, 0.50)
    ink(c, [(0, 582), (532, 582)], 2.0, 0.40)
    ink(c, [(34, 582), (34, 648)], 4.5, 0.40)
    ink(c, [(498, 582), (498, 648)], 4.5, 0.40)
    ink(c, [(0, 600), (532, 600)], 1.4, 0.16)
    ink(c, [(0, 624), (532, 624)], 1.4, 0.12)

    grain(c, 0.35, 311)
    return c


def make_ng03_panel_nurse():
    """护士关右画格：输液架、监护仪、床尾、矮柜，以及抢救车进场的那条走廊。

    抢救车、医生的手套、记录板、输液袋、八音盒、物品袋都是**场景节点**，
    不画在这张纸上（它们要动、要点、要让位给设备退场）。
    这里只画不动的东西：架子、床头屏、床尾立柱、地板线、矮柜台面。

    注意：这张画布的坐标是**画格本地坐标**（画格摆在世界的 (626,22)）——
    监护仪外壳世界 (962,22)-(1168,172)，写在这里就是 (336,0)-(542,150)。
    """
    w, h = 616, 666
    c = Canvas(w, h)

    # 墙面与地面的分界（很淡的一道），给"抢救车站在地上"一个落脚处
    ink(c, [(0, 470), (616, 466)], 1.6, 0.10)
    wash(c, 300, 668, 300, 26, 0.08)

    # 输液架：立杆 + 顶上的横臂 + 底座。透明袋挂在横臂末端（交互本体）。
    ink(c, [(44, 4), (44, 626)], 4.6, 0.82)
    ink(c, [(56, 4), (56, 626)], 4.0, 0.60)
    ink(c, [(44, 6), (132, 6)], 3.2, 0.72)
    ink(c, [(48, 16), (126, 16)], 2.2, 0.36)
    ink(c, [(86, 6), (86, 22)], 2.6, 0.55)
    c.fill_rect(18, 620, 86, 638, (0.42, 0.42, 0.416))
    ink(c, [(18, 620), (86, 620)], 1.6, 0.5)
    # 挂在杆上的输液泵（只给一个方盒与一条细管，不给读数和按钮）
    c.rrect(60, 246, 122, 322, 7.0, (0.80, 0.80, 0.795), 0.98, 1.6)
    ink(c, [(60, 246), (122, 246), (122, 322), (60, 322)], 1.6, 0.42)
    c.fill_rect(68, 256, 114, 286, (0.30, 0.30, 0.305))
    ink(c, [(76, 268), (106, 268)], 1.4, 0.32, (0.90, 0.90, 0.895))
    ink(c, [(76, 278), (98, 278)], 1.2, 0.20, (0.90, 0.90, 0.895))
    ink(c, [(84, 292), (84, 316)], 1.2, 0.28)
    ink(c, [(96, 250), (104, 210), (108, 186)], 1.6, 0.22)

    # 监护仪：壁挂外壳（屏幕世界 (1002..1128,40..152) → 本地 (376..502,18..130)）
    ink(c, [(514, 74), (538, 74)], 5.0, 0.7)
    c.rrect(336, 0, 542, 150, 8.0, (0.62, 0.62, 0.615), 0.98, 1.6)
    c.rrect(346, 10, 532, 140, 5.0, (0.40, 0.40, 0.396), 1.0, 1.2)
    c.fill_rect(350, 18, 502, 130, (0.075, 0.075, 0.078))
    outline(c, [(350, 18), (350, 130), (502, 130), (502, 18)], 1.4, 0.42)
    # 导线：两根从机器底部垂下去
    ink(c, [(378, 150), (366, 240), (380, 330)], 1.6, 0.22)
    ink(c, [(426, 150), (440, 226), (432, 292)], 1.6, 0.18)

    # 床尾：画格最左边的一块床尾板（抢救车要停在这条线外侧）。
    # 不能画成"立柱 + 横杆"——那会读成一把梯子，而且和输液架挤在一起。
    c.poly([(0, 384), (34, 380), (40, 660), (0, 660)],
           (0.905, 0.905, 0.90), 0.95, 2.0)
    ink(c, [(0, 384), (34, 380)], 2.4, 0.42)
    ink(c, [(34, 380), (40, 660)], 2.0, 0.34)
    ink(c, [(0, 436), (36, 434)], 1.4, 0.18)
    ink(c, [(0, 520), (38, 518)], 1.4, 0.14)
    wash(c, 12, 600, 26, 54, 0.06)

    # 矮柜（画格底的一条）：台面在本地 y≈590（世界 612）
    c.poly([(14, 590), (610, 586), (610, 656), (14, 660)],
           (0.72, 0.72, 0.715), 0.98, 1.6)
    c.fill_rect(14, 590, 610, 604, (0.60, 0.60, 0.596))
    ink(c, [(14, 590), (610, 586)], 2.4, 0.55)
    ink(c, [(14, 604), (610, 600)], 1.2, 0.26)
    ink(c, [(192, 604), (190, 660)], 1.4, 0.22)
    ink(c, [(400, 603), (398, 659)], 1.4, 0.20)
    ink(c, [(14, 630), (610, 626)], 1.2, 0.14)
    wash(c, 320, 664, 300, 10, 0.10)

    grain(c, 0.32, 313)
    return c


def make_ng03_iv_bag():
    """透明输液袋（交互本体，居中精灵 120×184）。

    策划书 4.2：输液只显示**透明袋、标签、滴斗和黑色液滴**。
    所以这里没有药名、没有剂量、没有刻度数字：标签上只有三道认不出内容的墨线，
    滴斗里只有一滴黑。袋子顶端留一个挂孔（它挂在输液架横臂末端）。
    """
    w, h = 120, 184
    c = Canvas(w, h)
    # 挂孔与上沿
    c.rrect(18, 12, 102, 118, 12.0, (0.955, 0.955, 0.95), 0.62, 1.6)
    ink(c, [(18, 24), (18, 106), (30, 118), (90, 118), (102, 106), (102, 24)],
        1.6, 0.45)
    c.ellipse(60, 18, 6, 4, (0.55, 0.55, 0.545), 0.5)
    # 里面剩的一点液体（很低的一条水平线）
    c.poly([(22, 86), (98, 86), (96, 114), (24, 114)], (0.845, 0.845, 0.84), 0.55)
    ink(c, [(22, 86), (98, 86)], 1.4, 0.30)
    # 标签：白纸 + 三道墨线（不写任何字）
    c.rrect(30, 44, 90, 78, 4.0, (0.995, 0.995, 0.992), 0.95, 1.6)
    ink(c, [(30, 44), (90, 44), (90, 78), (30, 78)], 1.2, 0.30)
    ink(c, [(38, 54), (76, 54)], 2.0, 0.40)
    ink(c, [(38, 62), (68, 62)], 1.4, 0.26)
    ink(c, [(38, 70), (58, 70)], 1.2, 0.20)
    # 滴斗：一段细管 + 一个胶囊 + 一滴黑
    ink(c, [(60, 118), (60, 130)], 2.2, 0.42)
    c.rrect(50, 130, 70, 164, 9.0, (0.955, 0.955, 0.95), 0.55, 1.6)
    ink(c, [(50, 140), (50, 154), (55, 164), (65, 164), (70, 154), (70, 140)],
        1.4, 0.45)
    c.ellipse(60, 156, 3.0, 4.4, (0.16, 0.16, 0.165), 0.75, 1.0)
    ink(c, [(60, 164), (60, 182)], 2.0, 0.35)
    grain(c, 0.18, 317)
    return c


def make_ng03_cart():
    """抢救车（交互本体，居中精灵 260×320）：只有车身、台面、三层抽屉线与两个轮子。

    红线：不画药名、不画剂量、不画除颤器面板。车上的东西一律"看不见"，
    玩家能看见的只有抽屉开合与那支预充注射器。
    """
    w, h = 260, 320
    c = Canvas(w, h)
    # 影子
    wash(c, 130, 306, 104, 12, 0.12)
    # 台面
    c.rrect(8, 8, 252, 34, 6.0, (0.80, 0.80, 0.795), 1.0, 1.6)
    ink(c, [(8, 8), (252, 8), (252, 34), (8, 34)], 1.8, 0.5)
    # 车身
    c.poly([(16, 34), (244, 34), (244, 296), (16, 296)],
           (0.755, 0.755, 0.75), 0.98, 1.4)
    ink(c, [(16, 34), (16, 296)], 2.2, 0.50)
    ink(c, [(244, 34), (244, 296)], 2.2, 0.50)
    ink(c, [(16, 296), (244, 296)], 2.0, 0.44)
    # 最上层抽屉的凹槽（抽屉本身是单独的精灵，会抽出来）
    c.fill_rect(30, 42, 230, 92, (0.665, 0.665, 0.66))
    ink(c, [(30, 42), (230, 42), (230, 92), (30, 92)], 1.6, 0.40)
    # 下面两层（不参与交互，只给"这车还有别的东西"）
    ink(c, [(30, 116), (230, 116)], 1.6, 0.34)
    ink(c, [(30, 186), (230, 186)], 1.6, 0.34)
    ink(c, [(30, 256), (230, 256)], 1.4, 0.26)
    c.rrect(108, 136, 152, 146, 3.0, (0.60, 0.60, 0.596), 0.8, 1.2)
    c.rrect(108, 206, 152, 216, 3.0, (0.60, 0.60, 0.596), 0.8, 1.2)
    # 侧面的一道暗（体积）
    wash(c, 220, 180, 30, 108, 0.07)
    # 轮子
    for cx in (56, 204):
        c.ellipse(cx, 302, 14, 14, (0.44, 0.44, 0.436), 1.0, 1.6)
        c.ellipse(cx, 302, 5, 5, (0.66, 0.66, 0.655), 0.9)
    grain(c, 0.22, 319)
    return c


def make_ng03_cart_drawer():
    """最上层抽屉（200×56，挂在车上，做完"单击抽屉"这一步就抽开）。

    抽开用的是 InteractNgProp 的铰链语义：抬起一点 + 纵向压扁 ——
    正交视角里"拉开抽屉"就是面板朝观众翻下来、只剩一条边。
    """
    w, h = 200, 56
    c = Canvas(w, h)
    c.rrect(4, 4, 196, 52, 5.0, (0.715, 0.715, 0.71), 1.0, 1.6)
    ink(c, [(4, 4), (196, 4), (196, 52), (4, 52)], 1.8, 0.52)
    ink(c, [(12, 12), (188, 12)], 1.2, 0.22)
    # 拉手
    c.rrect(76, 20, 124, 34, 4.0, (0.56, 0.56, 0.555), 0.9, 1.2)
    ink(c, [(76, 20), (124, 20), (124, 34), (76, 34)], 1.3, 0.45)
    grain(c, 0.18, 323)
    return c


def make_ng03_syringe():
    """预充注射器（92×36，居中精灵）。

    红线：**不画针头**。只画筒、推杆、前端一个接口锥 —— 它接的是静脉接口，
    不是扎进皮肤。推注那一步靠"按住 1 秒"表示，不靠画面上的液体。
    """
    w, h = 92, 36
    c = Canvas(w, h)
    # 筒
    c.rrect(18, 10, 72, 26, 3.0, (0.955, 0.955, 0.95), 0.92, 1.4)
    ink(c, [(18, 10), (72, 10), (72, 26), (18, 26)], 1.5, 0.50)
    # 筒里的液（很淡的一格）
    c.fill_rect(20, 12, 52, 24, (0.80, 0.80, 0.795), 0.55)
    # 刻度线（认不出单位的三道）
    for i in range(3):
        ink(c, [(26 + i * 12, 12), (26 + i * 12, 17)], 1.0, 0.22)
    # 推杆
    ink(c, [(4, 18), (18, 18)], 3.0, 0.55)
    c.fill_rect(0, 12, 5, 24, (0.86, 0.86, 0.855))
    ink(c, [(0, 12), (5, 12), (5, 24), (0, 24)], 1.1, 0.36)
    # 前端接口锥 + 一段软管
    c.poly([(72, 13), (82, 16), (82, 20), (72, 23)], (0.90, 0.90, 0.895), 0.95, 1.2)
    ink(c, [(72, 13), (82, 16), (82, 20), (72, 23)], 1.2, 0.45)
    ink(c, [(82, 18), (91, 18)], 1.6, 0.30)
    return c


def make_ng03_glove():
    """医生的手（戴手套，掌心朝上，200×240）：第一轮把注射器拖到这里。

    策划书 4.2：医生与第二名护士**只作为手部和肩部剪影**出现。
    所以这里只有一只前臂 + 一只手，从画格右缘伸进来，右端淡出。
    """
    w, h = 240, 200
    c = Canvas(w, h)
    # 前臂：从右缘伸进来（右端淡出）
    ink(c, [(236, 96), (176, 112), (140, 124)], 54.0, 0.97, (0.90, 0.90, 0.895))
    ink(c, [(236, 120), (180, 132), (144, 140)], 16.0, 0.30, (0.78, 0.78, 0.775))
    ink(c, [(232, 72), (176, 88), (140, 102)], 1.8, 0.30)
    ink(c, [(232, 146), (180, 154), (146, 158)], 1.6, 0.24)
    # 手掌（掌心朝上：一个略扁的椭圆）
    c.ellipse(112, 128, 40, 34, (0.905, 0.905, 0.90), 1.0, 2.0)
    # 四指朝左，微微收拢
    for i in range(4):
        y = 104 + i * 15
        ink(c, [(96, y), (62 - i * 2, y + 3)], 10.0, 0.95, (0.905, 0.905, 0.90))
        ink(c, [(94, y + 5), (64 - i * 2, y + 8)], 1.2, 0.20)
    # 拇指朝下
    ink(c, [(94, 146), (74, 168)], 11.0, 0.95, (0.905, 0.905, 0.90))
    ink(c, [(92, 150), (76, 170)], 1.2, 0.20)
    # 手套的折痕
    ink(c, [(104, 116), (118, 130), (108, 144)], 1.3, 0.26)
    ink(c, [(128, 108), (134, 128), (128, 150)], 1.1, 0.20)
    fade_right(c, 190)
    grain(c, 0.16, 331)
    return c


def make_ng03_board():
    """记录板（150×190）：夹板 + 一张纸 + 几道横线 + 笔夹。

    盖章那一步会在这张纸上留下一个方章（由交互自己画），所以纸上要留白。
    """
    w, h = 150, 190
    c = Canvas(w, h)
    # 板
    c.rrect(8, 14, 142, 186, 6.0, (0.70, 0.70, 0.695), 1.0, 1.6)
    ink(c, [(8, 14), (142, 14), (142, 186), (8, 186)], 1.6, 0.48)
    # 纸
    c.poly([(18, 30), (132, 26), (134, 176), (20, 180)],
           (0.985, 0.985, 0.98), 0.98, 1.4)
    ink(c, [(18, 30), (132, 26), (134, 176), (20, 180)], 1.2, 0.30)
    # 横线（七道，认不出内容）
    for i in range(7):
        y = 52 + i * 17
        ink(c, [(30, y), (118 - (i % 3) * 12, y + 0.6)], 1.1, 0.18)
    # 夹子
    c.rrect(52, 4, 98, 30, 4.0, (0.50, 0.50, 0.496), 0.95, 1.2)
    ink(c, [(52, 4), (98, 4), (98, 30), (52, 30)], 1.4, 0.5)
    c.fill_rect(66, 10, 84, 15, (0.72, 0.72, 0.715))
    grain(c, 0.2, 337)
    return c


def make_ng03_panel_glass_l():
    """玻璃后 · 左画格：还是那张床，只是隔着一层玻璃。

    妈妈站在 PICU 门外往里面看。所以这一格**直接用护士关那张床**，
    整体朝灰白压一档（`veil`），再盖上玻璃框、两块反光和两面水汽 ——
    玩家一眼能认出"还是刚才那张床"，但同时知道"她在外面"。
    """
    c = make_ng03_panel_bed()
    veil(c, (0.90, 0.90, 0.895), 0.52)
    w, h = c.w, c.h
    # 玻璃框：上下横档 + 一道竖框（这一格是两块玻璃拼起来的）
    c.fill_rect(0, 0, w, 18, (0.60, 0.60, 0.595), 0.85)
    c.fill_rect(0, 632, w, 650, (0.60, 0.60, 0.595), 0.85)
    c.fill_rect(352, 18, 368, 632, (0.64, 0.64, 0.635), 0.75)
    ink(c, [(0, 18), (w, 18)], 1.8, 0.30)
    ink(c, [(0, 632), (w, 632)], 1.8, 0.26)
    # 反光：两道斜的亮带（玻璃上最认得出"这是玻璃"的东西）
    c.poly([(46, 650), (176, 0), (232, 0), (102, 650)], (1.0, 1.0, 1.0), 0.30)
    c.poly([(300, 650), (430, 0), (456, 0), (326, 650)], (1.0, 1.0, 1.0), 0.18)
    # 玻璃上的水汽（两团很淡）
    wash(c, 300, 470, 66, 44, 0.04)
    wash(c, 120, 540, 50, 30, 0.03)
    grain(c, 0.3, 341)
    return c


def make_ng03_panel_glass_r():
    """玻璃后 · 右画格：妈妈的侧影，一只手按在玻璃上。

    机位在她侧后方（低机位）：只到肩，头是暗的轮廓，不画五官。
    走廊的灯带在画格上缘 —— 那是这一格里唯一比人亮的东西。
    """
    w, h = 616, 666
    c = Canvas(w, h)
    # 走廊灯带
    c.fill_rect(0, 0, w, 96, (0.878, 0.878, 0.873), 0.92)
    ink(c, [(0, 96), (w, 96)], 2.0, 0.24)
    c.poly([(40, 0), (150, 0), (128, 96), (18, 96)], (1.0, 1.0, 1.0), 0.18)
    # 门框（右边一道竖的）
    c.fill_rect(524, 0, 542, 666, (0.62, 0.62, 0.615), 0.85)
    ink(c, [(524, 0), (524, 666)], 1.6, 0.34)

    # 妈妈：一个上身剪影（与医生、爸爸同一个 figure 形状），头朝左看玻璃
    head = figure(c, 300, 666, 168, 430, (0.315, 0.315, 0.32), 0.97,
                  (0.225, 0.225, 0.23), 0.26)
    # 侧脸轮廓（只有一条线，没有五官）
    ink(c, [(head[0] - 74, head[1] - 4), (head[0] - 70, head[1] + 20),
            (head[0] - 76, head[1] + 34), (head[0] - 68, head[1] + 44),
            (head[0] - 74, head[1] + 58), (head[0] - 64, head[1] + 72),
            (head[0] - 42, head[1] + 84)], 1.8, 0.24)
    # 按在玻璃上的手：手臂从肩伸向画格左缘（整条都是剪影，只有手掌是亮的 ——
    # 手掌贴着玻璃，是这一格里唯一被走廊光打到的地方）
    ink(c, [(268, 470), (204, 436), (150, 410)], 40.0, 0.97, (0.315, 0.315, 0.32))
    ink(c, [(268, 446), (206, 414), (152, 388)], 1.4, 0.20)
    # 掌（按在玻璃上，手心朝外）
    c.ellipse(122, 392, 32, 34, (0.875, 0.875, 0.87), 1.0, 2.0)
    edge = [(122 + 31.0 * math.cos(math.radians(a)),
             392 + 33.0 * math.sin(math.radians(a))) for a in range(-90, 271, 14)]
    ink(c, edge, 1.4, 0.24, INK, 1.0, 45)
    for i in range(4):
        y = 356 + i * 14
        finger(c, 96, y, 52 - i * 2, y - 4, 11.0, (0.875, 0.875, 0.87), 0.30, 0.24)
    finger(c, 130, 418, 106, 448, 12.0, (0.875, 0.875, 0.87), 0.30, 0.24)
    grain(c, 0.28, 347)
    return c


def make_ng03_panel_talk_l():
    """床帘外 · 左画格：半开的床帘，帘缝里是走廊的地面与光。

    这一格没有人物。床帘只拉开一半 —— 里面发生的事，玩家看不见。
    """
    w, h = 532, 650
    c = Canvas(w, h)
    # 帘外的走廊：地面比墙亮一点，一条地平线
    c.fill_rect(0, 0, w, h, (0.845, 0.845, 0.84), 0.6)
    ink(c, [(0, 436), (w, 430)], 1.8, 0.16)
    c.poly([(0, 650), (0, 436), (w, 430), (w, 650)], (0.815, 0.815, 0.81), 0.35)
    # 帘杆
    c.fill_rect(0, 24, w, 40, (0.55, 0.55, 0.545), 0.9)
    ink(c, [(0, 40), (w, 40)], 1.8, 0.36)
    # 床帘（右 2/3，垂褶）
    c.poly([(170, 40), (532, 40), (532, 650), (146, 650)],
           (0.735, 0.735, 0.73), 0.97, 1.6)
    for i in range(9):
        x = 176 + i * 40
        ink(c, [(x, 44), (x - 6 + (i % 3) * 4, 648)], 7.0, 0.08, CLOTH_SH)
        ink(c, [(x + 14, 44), (x + 8 + (i % 3) * 4, 648)], 1.4, 0.18)
        ink(c, [(x + 4, 44), (x - 2 + (i % 3) * 4, 648)], 1.2, 0.10)
    # 帘的左缘（硬一点：那是"半开"的边界）
    ink(c, [(170, 40), (146, 650)], 2.6, 0.44)
    ink(c, [(176, 40), (152, 650)], 1.2, 0.18)
    # 帘环
    for i in range(8):
        c.ellipse(186 + i * 48, 34, 6, 7, (0.48, 0.48, 0.476), 0.85)
    grain(c, 0.3, 349)
    return c


def make_ng03_panel_talk_r():
    """床帘外 · 右画格：医生的肩 + 爸爸的背影，两个都是剪影。

    策划书 4.2：医生只作为**手部和肩部剪影**出现。剪影就该是暗的 ——
    之前这里把他画成一件 0.94 的白大褂，结果整格变成一块读不出来的白矩形。
    改成"逆光的走廊 + 两个暗剪影"之后：近处那个很大、头被上缘裁掉，
    远处那个小一圈、更暗 —— 不用画脸也知道谁在前谁在后。
    """
    w, h = 616, 666
    c = Canvas(w, h)
    # 走廊：墙亮、地面暗一档（剪影要亮底才成立）
    c.fill_rect(0, 0, w, h, (0.905, 0.905, 0.90), 0.7)
    ink(c, [(0, 452), (w, 448)], 1.8, 0.16)
    c.poly([(0, 666), (0, 452), (w, 448), (w, 666)], (0.845, 0.845, 0.84), 0.45)

    # 爸爸的背影（远处，偏右，更暗、更小）。y_base 必须落在画布底
    # （700），否则他的身体会在画格中间被切出一条硬边 —— 只有"出画"才不显边。
    person(c, 476, 700, 74, 306, 34, (0.335, 0.335, 0.34), 0.95,
           (0.245, 0.245, 0.25), 0.22)

    # 医生：站在很近的地方，头和肩都在画格里，只是略微擦到上缘。
    # 之前的写法把 height 推到 866，头心落在 y = -66 —— 整个头在画布外，
    # 剩下的肩胸是一块读不出人的灰板（那个"V"领就悬在半空）。
    person(c, 154, 700, 168, 92, 78, (0.395, 0.395, 0.40), 0.96,
           (0.30, 0.30, 0.305), 0.20)
    # 白大褂的门襟与领口：在暗剪影上用"更暗的一条缝"读出来，不用亮线
    ink(c, [(154, 228), (152, 666)], 2.0, 0.34, (0.26, 0.26, 0.265))
    ink(c, [(96, 196), (154, 262), (212, 196)], 2.2, 0.30, (0.26, 0.26, 0.265))
    # 胸前口袋（只一条边，不写字）
    ink(c, [(200, 384), (272, 382)], 1.6, 0.26, (0.27, 0.27, 0.275))
    # 垂着的手：剪影里单靠轮廓读不出来，所以给袖口下缘一道极淡的亮边。
    # 位置必须贴着躯干的右缘（x ≈ 306 @ y=400），否则那条窄袖会浮在身体外面。
    ink(c, [(304, 396), (310, 596)], 34.0, 0.9, (0.455, 0.455, 0.46))
    c.ellipse(312, 624, 23, 25, (0.455, 0.455, 0.46), 0.95, 1.8)
    for i in range(4):
        ink(c, [(306 - i * 8, 618), (300 - i * 8, 652)], 1.4, 0.22,
            (0.30, 0.30, 0.305))
    grain(c, 0.28, 353)
    return c


def make_ng03_panel_goodbye_l():
    """告别 · 左画格：白被下的糖糖（妈妈坐下来的低机位）。

    低机位意味着：床沿更低、被单几乎占满整格、没有脸。
    这一格的全部内容就是"一床被子"和一处很轻的起伏 —— 不能再多画任何东西。
    但"全白"不成立：被面必须有一条压住的近侧边缘和两道褶，否则画面是空的。
    """
    w, h = 532, 650
    c = Canvas(w, h)
    # 底：病房的纸白
    c.fill_rect(0, 0, w, h, (0.965, 0.965, 0.960), 1.0)
    # 被单：一整片。明度差必须够大 —— 0.968 / 0.936 只差 3%，
    # 出来是"一张空纸"；这里是 0.885，一眼就能看见"床上有东西"。
    c.poly([(0, 52), (532, 44), (532, 600), (0, 606)],
           (0.885, 0.885, 0.880), 1.0, 1.8)
    ink(c, [(0, 52), (532, 44)], 2.6, 0.34)
    # 远侧（画格上缘）的一道褶，把"这是一张铺开的被"说出来
    ink(c, [(0, 120), (170, 108), (350, 116), (532, 106)], 1.6, 0.12, CLOTH_SH)
    # 枕头在被单**下面**：只露出一处隆起和两道很轻的边。
    # 以前给它描了完整的一圈边（0.30 的墨），在浅纸上读成一个悬空的五边形 ——
    # 被子下面的东西没有轮廓，只有起伏。
    c.ellipse(118, 156, 118, 62, INK, 0.05, 52.0)
    ink(c, [(0, 96), (120, 76), (236, 104)], 1.6, 0.10, CLOTH_SH)
    ink(c, [(0, 216), (112, 206), (224, 218)], 1.4, 0.08, CLOTH_SH)
    # 头的隆起：被单下面那一处最高的地方。
    # 被子下面的东西**没有轮廓** —— 以前这里给它描了一圈 0.38 的墨，
    # 结果是一枚压在白纸上、上面还搭着一根棍的亮鸡蛋。现在只留：
    # 一处稍亮的面 + 下缘一道影 + 一条很轻的褶（褶用布料色，不用墨）。
    # "面"必须用 wash 而不是 ellipse：ellipse 的柔边只有 3.6 px，
    # 一圈完整的边又把它变回一颗蛋；wash 的柔边是 max(rx,ry)*0.28 ≈ 33 px。
    # 亮度差控制在 5/255 以内：这张纸的风格是"靠近看才看得见"，
    # 差 13/255 就会变成一块贴上去的白斑。
    c.ellipse(206, 170, 112, 56, (0.968, 0.968, 0.962), 0.26, 40.0)
    c.ellipse(208, 220, 84, 26, INK, 0.055, 30.0)
    ink(c, [(106, 150), (152, 128), (206, 122), (260, 132), (298, 152)],
         1.8, 0.18, CLOTH_SH)
    # 身体的隆起：只用两道很轻的横向起伏说"下面躺着一个人"，不再画第二个多边形
    c.ellipse(268, 360, 158, 58, INK, 0.035, 56.0)
    c.ellipse(268, 472, 162, 54, INK, 0.030, 54.0)
    ink(c, [(30, 300), (200, 288), (400, 296), (508, 290)], 1.4, 0.09, CLOTH_SH)
    # 被面的褶：三道
    ink(c, [(38, 392), (240, 366), (474, 388)], 2.4, 0.22, CLOTH_SH)
    ink(c, [(48, 458), (250, 434), (490, 456)], 2.2, 0.19, CLOTH_SH)
    ink(c, [(56, 524), (258, 502), (500, 522)], 2.0, 0.16, CLOTH_SH)
    # 近侧被沿：一条压下去的边（这一条决定了"这是被子不是纸"）
    c.poly([(0, 566), (532, 560), (532, 604), (0, 610)],
           (0.832, 0.832, 0.828), 0.98, 2.2)
    ink(c, [(0, 566), (532, 560)], 3.0, 0.48)
    ink(c, [(0, 588), (532, 582)], 1.6, 0.20)
    # 床栏（低机位 → 栏板压在画格底部，只有一道）
    c.fill_rect(0, 606, w, 632, (0.800, 0.800, 0.796))
    ink(c, [(0, 606), (w, 606)], 2.8, 0.50)
    ink(c, [(0, 632), (w, 632)], 2.2, 0.38)
    grain(c, 0.32, 359)
    return c


def make_ng03_panel_goodbye_r():
    """告别 · 右画格：矮柜与八音盒、输液架的下半、设备落地的那一角。

    八音盒是场景节点（它要自己响）。这里只画柜面、架子、地脚线 ——
    "设备线条一条条退出"由告别段的脚本画（监护仪、呼吸机、输液管、泵）。
    """
    w, h = 616, 666
    c = Canvas(w, h)
    # 墙与地
    ink(c, [(0, 468), (w, 464)], 1.6, 0.12)
    c.poly([(0, 666), (0, 468), (w, 464), (w, 666)], (0.815, 0.815, 0.81), 0.30)
    # 输液架：只剩下半截（上半截在画面外，因为机位低）
    ink(c, [(70, 0), (70, 648)], 4.6, 0.80)
    ink(c, [(82, 0), (82, 648)], 4.0, 0.58)
    c.fill_rect(44, 642, 112, 660, (0.42, 0.42, 0.416))
    ink(c, [(44, 642), (112, 642)], 1.6, 0.5)
    # 输液泵（挂在杆上，等一下它会随设备线一起退出去）
    c.rrect(84, 250, 146, 326, 7.0, (0.79, 0.79, 0.785), 0.95, 1.6)
    ink(c, [(84, 250), (146, 250), (146, 326), (84, 326)], 1.6, 0.36)
    c.fill_rect(92, 260, 138, 290, (0.30, 0.30, 0.305))
    ink(c, [(100, 272), (128, 272)], 1.2, 0.28, (0.90, 0.90, 0.895))
    # 矮柜（八音盒摆在台面上，世界 (700,600) 附近 → 本地 (74,578)）
    c.poly([(180, 590), (610, 586), (610, 656), (180, 660)],
           (0.72, 0.72, 0.715), 0.98, 1.6)
    c.fill_rect(180, 590, 610, 604, (0.60, 0.60, 0.596))
    ink(c, [(180, 590), (610, 586)], 2.4, 0.55)
    ink(c, [(180, 604), (610, 600)], 1.2, 0.26)
    ink(c, [(392, 603), (390, 659)], 1.4, 0.20)
    wash(c, 400, 664, 300, 10, 0.10)
    grain(c, 0.3, 361)
    return c


def make_ng03_hand_mom():
    """妈妈的手（240×300，放在白被上，掌心向下，五指微微收拢）。"""
    w, h = 240, 300
    c = Canvas(w, h)
    SK = (0.885, 0.885, 0.88)
    SH = (0.79, 0.79, 0.785)
    # 手背（点在上）：一大片体积，往下接前臂、再出画
    c.ellipse(126, 168, 66, 60, SK, 1.0, 2.4)
    edge = [(126 + 65.0 * math.cos(math.radians(a)),
             168 + 59.0 * math.sin(math.radians(a))) for a in range(0, 360, 14)]
    ink(c, edge, 1.8, 0.32, INK, 1.0, 77)
    # 前臂：从手背往下略收，末端坡掉。
    # 以前是 [(62,214),(192,210),(204,300),(50,300)] 一直切到画布底 ——
    # 铺在浅色被单上就是一块亮矩形，比手本身还显眼。
    c.poly([(66, 212), (188, 208), (200, 300), (54, 300)], SK, 1.0, 2.0)
    ink(c, [(66, 212), (54, 300)], 1.4, 0.20)
    ink(c, [(188, 208), (200, 300)], 1.4, 0.20)
    wash(c, 128, 244, 62, 20, 0.10)
    fade_bottom(c, 224)
    # 四指：朝上，微微张开
    specs = [(74, 120, 26, 34), (104, 96, 20, 32), (138, 92, 16, 30), (170, 108, 14, 26)]
    for i in range(4):
        x, y, rise, th = specs[i]
        finger(c, 60 + i * 26, y + 46, x, y, th, SK, 0.36, 0.30)
        ink(c, [(x + 2, y + 22), (x + 2, y + 34)], 1.0, 0.08, SH)
    # 拇指：横在下侧
    finger(c, 96, 214, 40, 196, 26.0, SK, 0.36, 0.24)
    # 手背的骨线
    ink(c, [(92, 176), (120, 168), (150, 172)], 1.0, 0.12, INK_SOFT)
    fade_top(c, 34)
    grain(c, 0.26, 367)
    return c


def make_ng03_family():
    """奶奶与爸爸（340×300，两个人的肩与头靠在一起）。

    以前是两次 `figure()`：肩用两个圆，圆的半径跟头一样大、位置又跟头差不多高，
    叠在一起读出来是**四个脑袋**。这里换成斜肩的 `person()`，两个人并排贴住，
    底下用一道 alpha 坡收进地面 —— 一眼就是"两个人站在床边"。
    """
    w, h = 340, 300
    c = Canvas(w, h)
    # 爸爸在后、更暗更高；奶奶在前、矮一截
    person(c, 214, 300, 88, 58, 33, (0.30, 0.30, 0.305), 0.96,
           (0.235, 0.235, 0.24), 0.20)
    person(c, 96, 300, 74, 96, 28, (0.345, 0.345, 0.35), 0.95,
           (0.265, 0.265, 0.27), 0.24)
    # 相接处（一条很软的影，表示两个人靠在一起）
    wash(c, 158, 214, 22, 70, 0.12)
    fade_top(c, 24)
    fade_bottom(c, 184)
    grain(c, 0.24, 373)
    return c


def make_ng03_curtain():
    """床帘（460×680，挂在画格上缘，可以横向推开）。

    告别段开头"床帘半开"：帘从左往右移，露出床。帘本身是几道垂褶。
    """
    w, h = 460, 680
    c = Canvas(w, h)
    c.poly([(0, 8), (460, 0), (460, 680), (0, 680)],
           (0.745, 0.745, 0.74), 0.97, 1.6)
    for i in range(11):
        x = 18 + i * 40
        ink(c, [(x, 12), (x - 8 + (i % 3) * 5, 678)], 8.0, 0.07, CLOTH_SH)
        ink(c, [(x + 12, 10), (x + 6 + (i % 3) * 5, 678)], 1.4, 0.15)
    # 上端的帘环
    for i in range(9):
        c.ellipse(30 + i * 50, 6, 6, 7, (0.50, 0.50, 0.496), 0.75)
    ink(c, [(0, 14), (460, 8)], 2.0, 0.28)
    fade_right(c, 420)
    grain(c, 0.28, 379)
    return c


# ---------------------------------------------------------------- 第三关的声音

def make_bgm_winter():
    """第三关的主旋律：几乎没有旋律。

    一条极低的 drone（A1/A2 两个正弦，慢速互相拍打）+ 每 8 拍一个八音盒单音，
    一路往下沉。护士段听到的是它；抢救开始后它会被压低到几乎听不见，
    最后只剩两三个音（由 set_music_pitch 把速度拖慢）。
    """
    beat = 60.0 / 44.0
    bars = 44
    total = int(bars * beat * SR)
    buf = [0.0] * total

    # 低频垫：两个频率差 0.4Hz 的正弦，产生 0.4Hz 的呼吸
    for i in range(total):
        t = i / float(SR)
        env = 1.0 - math.exp(-t * 0.35)
        v = math.sin(TAU * 55.0 * t) * 0.055
        v += math.sin(TAU * 55.4 * t) * 0.045
        v += math.sin(TAU * 82.5 * t) * 0.022
        buf[i] += v * env

    # 八音盒单音：每 8 拍一个，从 A4 一路往下到 E4（越来越低、越来越稀）
    notes = ["A4", "G4", "E4", "D4", "C4", "A3", "G3", "E3"]
    for k, name in enumerate(notes):
        start = int((k * 5.0) * beat * SR)
        n = int(SR * 5.2)
        for i in range(n):
            t = i / float(SR)
            v = musicbox_bell(t, NOTE[name], 0.26, 2.6)
            if abs(v) < 1e-5 and t > 0.1:
                break
            buf[(start + i) % total] += v

    # 走廊深处的空调：一层很低的带通噪声
    rnd = random.Random(2029)
    air = biquad_bandpass([rnd.random() * 2.0 - 1.0 for _ in range(total)],
                          380.0, 0.7)
    for i in range(total):
        t = i / float(SR)
        k = 0.6 + 0.4 * math.sin(TAU * t / 17.0)
        buf[i] += air[i] * 0.010 * k

    _save_audio("bgm_ng_winter.wav", _loop_norm(buf), 0.68)


def make_sfx_label():
    """输液袋标签：手指捏住纸张的一下很轻的摩擦。"""
    dur = 0.26
    n = int(dur * SR)
    rnd = random.Random(1301)
    raw = biquad_bandpass([rnd.random() * 2.0 - 1.0 for _ in range(n)], 3400.0, 1.6)
    buf = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        env = math.sin(math.pi * min(1.0, t / dur)) ** 1.2
        buf[i] = raw[i] * env * 0.5
    _save_audio("sfx_ng_label.wav", buf, 0.26)


def make_sfx_drawer():
    """抽屉：金属滑轨一声，然后"咚"地到底。"""
    dur = 0.46
    n = int(dur * SR)
    rnd = random.Random(1307)
    raw = biquad_bandpass([rnd.random() * 2.0 - 1.0 for _ in range(n)], 1800.0, 1.1)
    buf = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        env = math.sin(math.pi * min(1.0, t / dur)) ** 1.5
        buf[i] = raw[i] * env * 0.30
        if t > 0.30:
            buf[i] += math.sin(TAU * 96.0 * (t - 0.30)) * \
                math.exp(-(t - 0.30) * 40.0) * 0.30
    _save_audio("sfx_ng_drawer.wav", buf, 0.34)


def make_sfx_cart():
    """抢救车被推动：一串低频滚动 + 一声金属碰响。"""
    dur = 0.9
    n = int(dur * SR)
    buf = [0.0] * n
    rnd = random.Random(1311)
    for i in range(n):
        t = i / float(SR)
        env = math.sin(math.pi * min(1.0, t / dur)) ** 0.7
        # 滚轮：80Hz 的抖动 + 一点噪声
        roll = math.sin(TAU * 74.0 * t) * 0.16
        roll *= 0.6 + 0.4 * math.sin(TAU * 9.0 * t)
        buf[i] = roll * env
    raw = biquad_bandpass([rnd.random() * 2.0 - 1.0 for _ in range(n)], 900.0, 0.8)
    for i in range(n):
        t = i / float(SR)
        env = math.sin(math.pi * min(1.0, t / dur)) ** 1.6
        buf[i] += raw[i] * env * 0.10
    # 停住时金属轻响
    i0 = int(0.72 * SR)
    for i in range(int(0.16 * SR)):
        if i0 + i >= n:
            break
        t = i / float(SR)
        buf[i0 + i] += (math.sin(TAU * 520.0 * t) * math.exp(-t * 60.0) * 0.16 +
                        math.sin(TAU * 890.0 * t) * math.exp(-t * 80.0) * 0.10)
    _save_audio("sfx_ng_cart.wav", buf, 0.36)


def make_sfx_syringe():
    """拿起预充注射器：一点塑料的"嗒"。"""
    dur = 0.20
    n = int(dur * SR)
    buf = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        buf[i] = (math.sin(TAU * 1350.0 * t) * math.exp(-t * 90.0) * 0.22 +
                  math.sin(TAU * 2400.0 * t) * math.exp(-t * 140.0) * 0.10)
    _save_audio("sfx_ng_syringe.wav", buf, 0.26)


def make_sfx_push():
    """推注：活塞推到底的一声闷响 + 很轻的液体。"""
    dur = 0.55
    n = int(dur * SR)
    buf = [0.0] * n
    rnd = random.Random(1319)
    raw = biquad_lowpass([rnd.random() * 2.0 - 1.0 for _ in range(n)], 700.0)
    for i in range(n):
        t = i / float(SR)
        env = math.sin(math.pi * min(1.0, t / dur)) ** 1.2
        buf[i] = math.sin(TAU * 120.0 * t) * env * 0.26 + raw[i] * env * 0.06
    _save_audio("sfx_ng_push.wav", buf, 0.30)


def make_sfx_stamp():
    """往记录板上盖章：短促的一下"啪"。"""
    dur = 0.24
    n = int(dur * SR)
    rnd = random.Random(1321)
    buf = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        buf[i] = (math.sin(TAU * 180.0 * t) * math.exp(-t * 45.0) * 0.42 +
                  (rnd.random() * 2.0 - 1.0) * math.exp(-t * 120.0) * 0.18)
    buf = biquad_lowpass(buf, 2600.0)
    _save_audio("sfx_ng_stamp.wav", buf, 0.38)


def make_sfx_curtain():
    """床帘沿轨道拉开：一串帘环滑动 + 布料摩擦。"""
    dur = 1.6
    n = int(dur * SR)
    buf = [0.0] * n
    rnd = random.Random(1327)
    for k in range(7):
        i0 = int((0.06 + k * 0.19) * SR)
        for i in range(int(0.12 * SR)):
            if i0 + i >= n:
                break
            t = i / float(SR)
            buf[i0 + i] += math.sin(TAU * 1600.0 * t) * math.exp(-t * 70.0) * 0.10
    raw = biquad_bandpass([rnd.random() * 2.0 - 1.0 for _ in range(n)], 2200.0, 0.9)
    for i in range(n):
        t = i / float(SR)
        env = math.sin(math.pi * min(1.0, t / dur)) ** 0.8
        buf[i] += raw[i] * env * 0.14
    _save_audio("sfx_ng_curtain.wav", buf, 0.30)


def main():
    print("[gen_ng_assets] art ->", os.path.relpath(ART_DIR, ROOT))
    save_png("ng_bg_ward", make_bg_ward())
    save_png("ng_bed", make_bed())
    save_png("ng_arm", make_arm())
    save_png("ng_sheet", make_sheet())
    save_png("ng_musicbox_body", make_musicbox_body())
    save_png("ng_musicbox_lid", make_musicbox_lid())
    save_png("ng_musicbox_key", make_musicbox_key())
    save_png("ng_towel", make_towel())
    save_png("ng_basin", make_basin())
    save_png("ng_oximeter", make_oximeter())
    save_png("ng_oximeter_jaw", make_oximeter_jaw())
    save_png("ng_hand_nana", make_hand_nana())

    print("[gen_ng_assets] art panels ->", os.path.relpath(ART_DIR, ROOT))
    save_png("ng01_bg_panels", make_bg_panels())
    save_png("ng01_panel_child", make_panel_child())
    save_png("ng01_arm_closeup", make_arm_closeup())
    save_png("ng01_panel_room", make_panel_room())

    print("[gen_ng_assets] art 2 ->", os.path.relpath(ART_DIR, ROOT))
    save_png("ng02_window", make_window())
    save_png("ng02_kite", make_kite())
    save_png("ng02_hand_left", make_hand_left())
    save_png("ng02_iv_tube", make_iv_tube())
    save_png("ng02_bell", make_bell())
    save_png("ng02_candy", make_candy())
    save_png("ng02_pouch", make_pouch())
    save_png("ng02_hand_dad", make_hand_dad())

    print("[gen_ng_assets] art 2 panels ->", os.path.relpath(ART_DIR, ROOT))
    save_png("ng02_panel_child", make_ng02_panel_child())
    save_png("ng02_panel_room", make_ng02_panel_room())
    save_png("ng02_far_kites", make_ng02_far_kites())

    print("[gen_ng_assets] art 3 ->", os.path.relpath(ART_DIR, ROOT))
    save_png("ng03_panel_bed", make_ng03_panel_bed())
    save_png("ng03_panel_nurse", make_ng03_panel_nurse())
    save_png("ng03_iv_bag", make_ng03_iv_bag())
    save_png("ng03_cart", make_ng03_cart())
    save_png("ng03_cart_drawer", make_ng03_cart_drawer())
    save_png("ng03_syringe", make_ng03_syringe())
    save_png("ng03_glove", make_ng03_glove())
    save_png("ng03_board", make_ng03_board())

    print("[gen_ng_assets] art 3 views ->", os.path.relpath(ART_DIR, ROOT))
    save_png("ng03_panel_glass_l", make_ng03_panel_glass_l())
    save_png("ng03_panel_glass_r", make_ng03_panel_glass_r())
    save_png("ng03_panel_talk_l", make_ng03_panel_talk_l())
    save_png("ng03_panel_talk_r", make_ng03_panel_talk_r())
    save_png("ng03_panel_goodbye_l", make_ng03_panel_goodbye_l())
    save_png("ng03_panel_goodbye_r", make_ng03_panel_goodbye_r())
    save_png("ng03_hand_mom", make_ng03_hand_mom())
    save_png("ng03_family", make_ng03_family())
    save_png("ng03_curtain", make_ng03_curtain())

    print("[gen_ng_assets] audio ->", os.path.relpath(AUDIO_DIR, ROOT))
    make_bgm_hands()
    make_amb_picu()
    make_amb_monitor()
    make_sfx_lid()
    make_sfx_windkey()
    make_sfx_water()
    make_sfx_wipe()
    make_sfx_clip()
    make_sfx_clip_close()
    make_sfx_sheet()
    make_sfx_breath()
    make_sfx_pick()
    make_sfx_snap()
    make_sfx_miss()
    make_sfx_tick()

    print("[gen_ng_assets] audio 2 ->", os.path.relpath(AUDIO_DIR, ROOT))
    make_bgm_fall()
    make_amb_vent()
    make_sfx_wind_out()
    make_sfx_kid_call()
    make_sfx_reel()
    make_sfx_lock()
    make_sfx_sanitizer()
    make_sfx_alarm()
    make_sfx_steps()
    make_sfx_pump()
    make_sfx_candy()
    make_sfx_zip()
    make_sfx_chair()
    make_sfx_door()
    make_sfx_flow()
    make_sfx_cloth()
    make_sfx_drip()

    print("[gen_ng_assets] audio 3 ->", os.path.relpath(AUDIO_DIR, ROOT))
    make_bgm_winter()
    make_sfx_label()
    make_sfx_drawer()
    make_sfx_cart()
    make_sfx_syringe()
    make_sfx_push()
    make_sfx_stamp()
    make_sfx_curtain()
    print("[gen_ng_assets] done")


if __name__ == "__main__":
    main()
