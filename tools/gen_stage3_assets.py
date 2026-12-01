#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《甜梦》第三大关「睡吧」占位素材生成器（零第三方依赖）。

产出统一落在 assets/art/stage3/（前缀 s3_），由 scripts/art/Stage3Assets.gd 登记；
代码与场景只认 id、不认像素，换正式美术时同名同画布尺寸覆盖即可。

音频产出到 assets/audio/：
    bgm_lullaby.wav   本关专属八音盒摇篮曲（A 小调，3/4，可无缝循环）
    amb_bedroom.wav   冬夜卧室环境声（房间底噪 + 钟表滴答 + 慢呼吸）
    sfx_rattle / cap / swallow / wrapper / windkey / switch / sob / breath / cool

**不复用任何前两关的音乐**：bgm_lullaby.wav 是独立写的另一条旋律。

用法：
    python3 tools/gen_stage3_assets.py
"""

import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

# 画布 / PNG / WAV 写入沿用第二关那套（同一套占位风格，避免两套笔触）
from gen_stage2_assets import Canvas, write_png, write_wav  # noqa: E402
# 音色合成沿用第一关的八音盒基音与滤波器（旋律本身是新的）
from gen_audio import biquad_bandpass, biquad_lowpass, musicbox_bell, save as save_wav  # noqa: E402

ROOT = os.path.dirname(HERE)
OUT_DIR = os.path.join(ROOT, "assets", "art", "stage3")

SR = 44100
TAU = math.pi * 2.0

# --------------------------------------------------------------------- 调色

CEIL = (0.94, 0.87, 0.75)
CEIL_LOW = (0.89, 0.80, 0.66)
WALL = (0.85, 0.75, 0.61)
WALL_DARK = (0.72, 0.62, 0.49)
WOOD = (0.56, 0.40, 0.27)
WOOD_LIGHT = (0.71, 0.55, 0.39)
WOOD_DARK = (0.40, 0.28, 0.18)
NIGHT = (0.10, 0.15, 0.26)
NIGHT_LOW = (0.17, 0.24, 0.37)
LINEN = (0.96, 0.94, 0.89)
LINEN_DIM = (0.86, 0.84, 0.80)
SKIN = (0.95, 0.83, 0.74)
SKIN_SHADE = (0.86, 0.71, 0.62)
PINK = (0.88, 0.55, 0.58)
GLASS = (0.72, 0.55, 0.34)
WHITE = (1.0, 1.0, 1.0)


def mix(a, b, k):
    return tuple(a[i] + (b[i] - a[i]) * k for i in range(3))


# --------------------------------------------------------------------- 背景

def make_bg_bedroom(white=False):
    """第一人称仰卧视角的冬夜儿童卧室。

    画面上半是天花板与墙，右侧一扇深蓝的窗，右边靠床一只床头柜；
    被褥由 s3_quilt 单独一张叠在最前面（要视差，不能烤死在背景里）。
    """
    w, h = 1280, 720
    c = Canvas(w, h)
    ceil_col = (0.965, 0.955, 0.935) if white else CEIL
    wall_col = (0.955, 0.945, 0.925) if white else WALL
    crown = 238   # 天花板与墙的交界

    # 天花板：靠墙那条边略暗，靠镜头这一侧最亮（仰卧视角）
    for y in range(0, crown):
        k = y / float(crown)
        c.fill_rect(0, y, w, y + 1, mix(mix(ceil_col, (1.0, 1.0, 1.0), 0.35),
                                        mix(ceil_col, CEIL_LOW, 0.8), k))

    # 墙
    for y in range(crown, 566):
        k = (y - crown) / 328.0
        c.fill_rect(0, y, w, y + 1, mix(wall_col, mix(wall_col, WALL_DARK, 0.4), k))

    # 顶角线：两道细线（上亮下暗），一眼能看出「这里是墙和天花板的折角」
    c.band(0, crown - 12, w, crown - 2, (1.0, 0.99, 0.96), 0.55 if not white else 0.30, 2.0)
    c.band(0, crown - 2, w, crown + 8, (0.50, 0.40, 0.30), 0.28 if not white else 0.10, 2.4)

    # 窗：右侧，深蓝的夜（整扇都落在墙上）
    wx0, wy0, wx1, wy1 = 112, 252, 452, 512
    c.rrect(wx0 - 20, wy0 - 14, wx1 + 20, wy1 + 14, 8.0,
            (0.60, 0.46, 0.33), 0.62 if not white else 0.22, 2.0)
    if white:
        c.rrect(wx0, wy0, wx1, wy1, 3.0, (0.90, 0.91, 0.93), 0.95, 1.0)
    else:
        for y in range(wy0, wy1):
            k = (y - wy0) / float(wy1 - wy0)
            c.fill_rect(wx0, y, wx1, y + 1, mix(NIGHT, NIGHT_LOW, k * 0.9))
        # 窗外的雪光：靠下更亮（雪地反光）
        for i in range(6):
            c.ellipse(wx1 - 80, wy1 - 30, 250 - i * 26, 110 - i * 12,
                      (0.66, 0.76, 0.90), 0.055)
        # 远处几粒雪
        rnd = random.Random(914)
        for _ in range(30):
            c.ellipse(rnd.uniform(wx0 + 18, wx1 - 18), rnd.uniform(wy0 + 16, wy1 - 40),
                      rnd.uniform(0.8, 2.0), rnd.uniform(0.8, 2.0),
                      (0.88, 0.93, 1.0), 0.5)
        # 窗框：细十字
        c.band(wx0 + (wx1 - wx0) * 0.5 - 3.5, wy0, wx0 + (wx1 - wx0) * 0.5 + 3.5, wy1,
               (0.56, 0.43, 0.31), 0.68, 1.4)
        c.band(wx0, wy0 + (wy1 - wy0) * 0.44 - 3.5, wx1, wy0 + (wy1 - wy0) * 0.44 + 3.5,
               (0.56, 0.43, 0.31), 0.68, 1.4)

    # 窗帘：两侧垂下来的暖布，内侧边缘是软的波浪，不是直筒
    if not white:
        for side in (0, 1):
            x_out = wx0 - 86 if side == 0 else wx1 + 86
            x_in = wx0 - 6 if side == 0 else wx1 + 6
            pts = [(x_out, wy0 - 26), (x_in, wy0 - 26)]
            steps = 9
            for i in range(steps + 1):
                k = i / float(steps)
                xx = x_in - math.sin(k * math.pi * 2.0) * 10.0
                pts.append((xx, wy0 - 26 + (wy1 + 30 - wy0) * k))
            pts.append((x_out, wy1 + 30))
            c.poly(pts, (0.76, 0.62, 0.47), 0.88, 4.0)
            for i in range(3):
                xx = (x_out + x_in) * 0.5 + (i - 1) * 22.0
                c.band(xx, wy0 - 20, xx + 7, wy1 + 24, (0.62, 0.48, 0.34), 0.14, 5.0)
    # 窗台
    c.band(wx0 - 30, wy1 + 10, wx1 + 30, wy1 + 24, (0.86, 0.78, 0.66), 0.72, 2.0)
    c.band(wx0 - 26, wy1 + 24, wx1 + 26, wy1 + 30, (0.52, 0.40, 0.29), 0.26, 2.0)

    # 左墙：一幅小孩的画（相框）
    c.rrect(566, 300, 716, 414, 6.0, (0.60, 0.46, 0.33), 0.62, 1.6)
    c.rrect(576, 310, 706, 404, 4.0, (0.99, 0.97, 0.90), 0.86, 1.2)
    if not white:
        c.ellipse(616, 352, 18, 18, (0.95, 0.78, 0.42), 0.85)          # 画里的太阳
        c.capsule(644, 386, 686, 344, 2.6, (0.55, 0.70, 0.55), 0.75)   # 画里的草
        c.capsule(656, 390, 670, 332, 2.2, (0.55, 0.70, 0.55), 0.65)

    # 踢脚线 + 地板的暗部（被子会盖住大半，这里只留一条缝）
    c.band(0, 558, w, 578, (0.90, 0.84, 0.72), 0.80, 1.6)
    c.band(0, 576, w, 584, (0.44, 0.34, 0.24), 0.30, 3.0)
    for y in range(584, h):
        k = (y - 584) / 136.0
        c.fill_rect(0, y, w, y + 1, mix((0.42, 0.31, 0.22), (0.26, 0.19, 0.13), k))

    # 右墙的一点点暗角：让柜子与母亲那边沉下去，左边留给窗
    c.band(1180, 238, 1280, 584, (0.44, 0.33, 0.24), 0.10, 12.0)

    # 台灯落在墙上的暖光（右侧一团）
    for i in range(7):
        k = i / 6.0
        c.ellipse(1030, 300, 430 * (1.0 - 0.09 * k), 330 * (1.0 - 0.09 * k),
                  (1.0, 0.90, 0.68), 0.045 if not white else 0.012)

    # 白化版：整体再压一层奶白，只留一点点结构
    if white:
        c.fill_rect(0, 0, w, h, (1.0, 1.0, 1.0), 0.52)

    c.vignette((0.26, 0.18, 0.12), 0.34 if not white else 0.14, 2.5)
    return c


def make_quilt():
    """被子：占画面下方，上缘是被卷起来的一条边；布面有绗缝格与几道深折。"""
    w, h = 1280, 430
    c = Canvas(w, h)
    top = 92

    def edge_y(i):
        x = w * i / 16.0
        return top + 26 + math.sin(i * 0.9) * 15.0 + math.sin(i * 2.3) * 6.0

    # 主体
    pts = [(0, h), (0, edge_y(0))]
    for i in range(1, 17):
        pts.append((w * i / 16.0, edge_y(i)))
    pts.append((w, h))
    c.poly(pts, (0.84, 0.78, 0.70), 1.0, 2.2)

    # 布面的冷暖分区：右上靠近台灯更暖，左下更暗
    for i in range(6):
        c.ellipse(980, 150, 420 - i * 40, 300 - i * 30, (1.0, 0.90, 0.72), 0.035)
    for i in range(4):
        c.ellipse(180, 380, 380 - i * 40, 220 - i * 22, (0.55, 0.50, 0.46), 0.05)

    # 被卷起来的上缘：亮面 + 下面的暗缝
    hem = [(0, edge_y(0))]
    for i in range(1, 17):
        hem.append((w * i / 16.0, edge_y(i)))
    for i in range(len(hem) - 1):
        c.capsule(hem[i][0], hem[i][1] + 3, hem[i + 1][0], hem[i + 1][1] + 3,
                  10.0, (0.97, 0.93, 0.86), 0.70, 5.0)
        c.capsule(hem[i][0], hem[i][1] + 17, hem[i + 1][0], hem[i + 1][1] + 17,
                  6.0, (0.58, 0.50, 0.42), 0.28, 6.0)

    # 绗缝格：斜着的一层很淡的线，被子的「布」感主要靠它
    for k in range(-3, 14):
        x0 = k * 118.0
        c.capsule(x0, top + 40, x0 + 210, h, 1.6, (0.70, 0.63, 0.55), 0.16, 2.0)
        c.capsule(x0 + 210, top + 40, x0, h, 1.6, (0.70, 0.63, 0.55), 0.10, 2.0)

    # 深折：三道宽的软阴影，把被子压出体积
    for x, wid, alpha in ((258, 46, 0.20), (620, 62, 0.23), (980, 50, 0.18)):
        c.capsule(x, top + 52, x + 34, h - 10, wid, (0.56, 0.49, 0.42), alpha, 14.0)
        c.capsule(x + wid * 1.5, top + 56, x + 34 + wid * 1.4, h - 16, wid * 0.6,
                  (0.99, 0.96, 0.90), alpha * 0.5, 12.0)

    # 底部压暗
    for y in range(h - 170, h):
        k = (y - (h - 170)) / 170.0
        c.band(0, y, w, y + 1, (0.30, 0.23, 0.17), 0.04 + 0.32 * k, 1.0)
    return c


def make_cabinet():
    """床头柜：木色，两抽屉，铜把手。"""
    w, h = 420, 500
    c = Canvas(w, h)
    c.rrect(18, 34, w - 18, h - 6, 12.0, WOOD, 1.0, 2.0)
    c.rrect(16, 20, w - 16, 46, 8.0, WOOD_LIGHT, 1.0, 1.6)      # 台面
    # 抽屉
    for i in range(2):
        y0 = 76 + i * 176
        c.rrect(44, y0, w - 44, y0 + 140, 8.0, (0.63, 0.46, 0.32), 0.92, 1.6)
        c.rrect(52, y0 + 8, w - 52, y0 + 132, 6.0, (0.69, 0.52, 0.37), 0.55, 2.2)
        c.ellipse(w * 0.5, y0 + 72, 13, 8, (0.82, 0.70, 0.44), 0.92)   # 把手
    # 木纹
    rnd = random.Random(313)
    for i in range(9):
        y = rnd.uniform(40, h - 20)
        c.band(26, y, w - 26, y + rnd.uniform(1.5, 4.0), WOOD_DARK, 0.06, 2.0)
    # 右侧暗部
    c.band(w - 54, 30, w - 16, h - 8, (0.34, 0.23, 0.15), 0.18, 10.0)
    return c


def make_lamp():
    """台灯：布灯罩 + 灯柱 + 底座，罩子里是暖光。"""
    w, h = 260, 340
    c = Canvas(w, h)
    cx = w * 0.5
    # 底座
    c.ellipse(cx, h - 26, 62, 20, (0.66, 0.52, 0.38), 0.95)
    c.rrect(cx - 10, h - 150, cx + 10, h - 30, 6.0, (0.72, 0.60, 0.44), 0.95, 1.4)
    # 灯罩：上窄下宽的梯形
    c.poly([(cx - 40, 26), (cx + 40, 26), (cx + 86, 150), (cx - 86, 150)],
           (0.98, 0.90, 0.70), 0.96, 1.6)
    # 罩内的暖光（下缘最亮）
    for i in range(5):
        c.ellipse(cx, 148, 92 - i * 12, 20 - i * 2, (1.0, 0.93, 0.72), 0.20)
    # 罩上的褶皱
    for i in range(5):
        x = cx - 60 + i * 30
        c.capsule(x, 34, x + (x - cx) * 0.28, 146, 1.6, (0.80, 0.68, 0.48), 0.20, 1.4)
    return c


def make_mother():
    """母亲：坐在床边的模糊身影。只到肩与大臂，看不清脸。"""
    w, h = 640, 680
    c = Canvas(w, h)
    cx = w * 0.52
    body = (0.34, 0.24, 0.20)
    # 躯干
    c.poly([(cx - 190, h), (cx - 160, 380), (cx - 96, 300), (cx + 96, 300),
            (cx + 172, 384), (cx + 206, h)], body, 0.93, 7.0)
    # 肩
    c.ellipse(cx, 316, 168, 72, body, 0.93, 8.0)
    # 脖子
    c.rrect(cx - 34, 236, cx + 34, 316, 26.0, mix(SKIN, body, 0.45), 0.9, 6.0)
    # 头发：一整块，盖住后脑（她微微低着头，朝画面左下看）
    c.ellipse(cx - 6, 166, 96, 102, (0.25, 0.18, 0.15), 0.95, 7.0)
    # 脸：偏左下方一点，从头发前面露出来
    c.ellipse(cx - 34, 202, 62, 68, mix(SKIN, body, 0.30), 0.92, 8.0)
    # 前额的头发压下来一道
    c.ellipse(cx - 10, 156, 88, 52, (0.25, 0.18, 0.15), 0.92, 8.0)
    # 贴着台灯那一侧的轮廓光（右），一眼能看出「有人坐在那儿」
    c.ellipse(cx + 62, 178, 16, 62, (1.0, 0.88, 0.68), 0.12, 10.0)
    c.ellipse(cx + 96, 372, 20, 90, (1.0, 0.88, 0.68), 0.09, 12.0)
    # 手臂：向画面左下伸出去（拿毛巾的那只由 s3_hand_mother 单独一张）
    c.capsule(cx + 96, 396, cx + 158, 620, 46.0, body, 0.92, 7.0)
    # 整体再柔一层：让边缘化成一片暖影，不像剪影那么硬
    c.ellipse(cx, 430, 240, 250, body, 0.06, 30.0)
    return c


def make_hand_mother():
    """母亲的手：从小臂到掌心，托着一条毛巾（毛巾另画一张）。"""
    w, h = 460, 320
    c = Canvas(w, h)
    # 小臂：从右侧进来
    c.capsule(w - 10, 96, 250, 176, 46.0, SKIN, 0.96, 3.0)
    c.capsule(w - 10, 110, 258, 182, 32.0, SKIN_SHADE, 0.20, 6.0)
    # 掌心（朝上，托着东西）
    c.ellipse(196, 178, 84, 62, SKIN, 0.97, 3.0)
    c.ellipse(196, 168, 62, 40, (1.0, 0.93, 0.86), 0.20, 6.0)
    # 四指：向左侧收拢
    for i in range(4):
        y = 140 + i * 26
        c.capsule(190, y, 96 + i * 4, y + 8 - i * 3, 15.0, SKIN, 0.96, 3.0)
    # 拇指
    c.capsule(232, 214, 150, 232, 17.0, SKIN, 0.95, 3.0)
    # 指缝
    for i in range(3):
        c.capsule(150, 156 + i * 26, 112, 160 + i * 26, 2.0, SKIN_SHADE, 0.35, 2.0)
    return c


def make_towel():
    """毛巾：叠好的一块，冷白偏蓝（和暖房间形成对比）。"""
    w, h = 220, 130
    c = Canvas(w, h)
    c.rrect(14, 22, w - 14, h - 18, 12.0, (0.86, 0.90, 0.93), 0.98, 2.0)
    c.rrect(20, 28, w - 20, h - 26, 10.0, (0.94, 0.97, 0.99), 0.85, 2.4)
    # 折叠线
    c.band(16, 54, w - 16, 60, (0.72, 0.79, 0.86), 0.35, 2.0)
    c.band(16, 92, w - 16, 97, (0.72, 0.79, 0.86), 0.28, 2.0)
    # 毛圈质感：几粒亮点
    rnd = random.Random(451)
    for _ in range(60):
        c.ellipse(rnd.uniform(24, w - 24), rnd.uniform(30, h - 28),
                  rnd.uniform(1.0, 2.4), rnd.uniform(1.0, 2.2),
                  (1.0, 1.0, 1.0), rnd.uniform(0.05, 0.16))
    return c


def make_hand_open():
    """自己的手：掌心朝上摊开（接药片、接糖）。手腕从画面下方伸进来。"""
    w, h = 460, 340
    c = Canvas(w, h)
    cx = 226.0

    # 手腕
    c.capsule(cx, h + 30, cx, 244, 56.0, SKIN, 0.97, 3.0)
    # 掌：一个椭圆团 + 下端与手腕的重叠，边缘不会出现直角
    c.ellipse(cx, 198, 88, 70, SKIN, 0.98, 4.0)
    c.capsule(cx - 30, 236, cx + 30, 236, 32.0, SKIN, 0.98, 4.0)

    # 四指：从掌里长出来，指尖略向外张
    fingers = [(-78, 96, 15.0), (-30, 62, 16.0), (22, 58, 16.5), (70, 80, 14.0)]
    for i, (dx, dy, rad) in enumerate(fingers):
        bx = cx + dx * 0.55
        by = 168 - i * 3
        tx = cx + dx * 1.16
        ty = dy
        c.capsule(bx, by, tx, ty, rad, SKIN, 0.98, 3.0)
        c.capsule(bx, by, tx, ty, rad * 0.45, (1.0, 0.94, 0.89), 0.18, 6.0)
    # 拇指：右下，往外张开
    c.capsule(cx + 54, 222, cx + 130, 170, 21.0, SKIN, 0.97, 3.0)

    # 指缝：细的暗线，手指才不会粘成一团
    for dx in (-54, -4, 44):
        c.capsule(cx + dx * 0.72, 168, cx + dx * 1.10, 80, 2.0, SKIN_SHADE, 0.40, 2.0)
    c.capsule(cx + 36, 228, cx + 96, 186, 2.2, SKIN_SHADE, 0.28, 3.0)

    # 掌心浅浅的窝
    c.ellipse(cx - 6, 196, 46, 34, SKIN_SHADE, 0.16, 12.0)
    c.ellipse(cx - 6, 190, 30, 22, (1.0, 0.95, 0.90), 0.12, 10.0)
    return c


def make_bottle():
    """药瓶：棕色玻璃，白标签；瓶盖另画一张（要能拧下来）。"""
    w, h = 130, 220
    c = Canvas(w, h)
    cx = w * 0.5
    c.rrect(18, 62, w - 18, h - 10, 16.0, GLASS, 0.95, 2.0)
    # 玻璃高光
    c.band(28, 74, 40, h - 24, (1.0, 0.92, 0.76), 0.24, 5.0)
    c.band(w - 42, 80, w - 30, h - 34, (0.42, 0.28, 0.14), 0.20, 5.0)
    # 瓶颈
    c.rrect(cx - 26, 34, cx + 26, 68, 6.0, (0.66, 0.50, 0.30), 0.96, 1.6)
    # 标签
    c.rrect(24, 100, w - 24, 176, 5.0, (0.97, 0.96, 0.92), 0.94, 1.2)
    for i in range(4):
        y = 116 + i * 14
        c.band(34, y, w - 34 - (10 if i == 3 else 0), y + 4, (0.42, 0.36, 0.30), 0.55, 1.0)
    # 标签上的十字（药）
    c.band(cx - 3, 150, cx + 3, 170, (0.72, 0.32, 0.28), 0.55, 1.0)
    c.band(cx - 10, 157, cx + 10, 163, (0.72, 0.32, 0.28), 0.55, 1.0)
    return c


def make_cap():
    """瓶盖：带防滑竖纹的塑料盖。"""
    w, h = 120, 60
    c = Canvas(w, h)
    c.rrect(10, 12, w - 10, h - 8, 10.0, (0.90, 0.90, 0.88), 0.98, 1.4)
    c.rrect(14, 16, w - 14, h - 20, 8.0, (0.97, 0.97, 0.95), 0.55, 3.0)
    for i in range(11):
        x = 16 + i * 9
        c.band(x, 16, x + 2.4, h - 12, (0.68, 0.68, 0.66), 0.42, 1.0)
    return c


def make_pill():
    """药片：白色椭圆，中间一道刻痕。"""
    w, h = 64, 40
    c = Canvas(w, h)
    c.ellipse(w * 0.5, h * 0.5, 26, 15, (0.99, 0.99, 0.97), 1.0, 1.2)
    c.ellipse(w * 0.5, h * 0.5 - 3, 18, 8, (1.0, 1.0, 1.0), 0.5, 4.0)
    c.band(w * 0.5 - 1, 8, w * 0.5 + 1, h - 8, (0.82, 0.82, 0.80), 0.65, 1.0)
    return c


def make_candy():
    """糖：粉色糖球 + 两侧扭起来的糖纸。"""
    w, h = 84, 84
    c = Canvas(w, h)
    cx, cy = w * 0.5, h * 0.5
    # 糖纸两翼
    c.poly([(6, cy - 12), (24, cy - 6), (24, cy + 6), (6, cy + 12)], (0.94, 0.80, 0.84), 0.9, 1.6)
    c.poly([(w - 6, cy - 12), (w - 24, cy - 6), (w - 24, cy + 6), (w - 6, cy + 12)],
           (0.94, 0.80, 0.84), 0.9, 1.6)
    # 糖体
    c.ellipse(cx, cy, 22, 22, PINK, 1.0, 1.4)
    c.ellipse(cx - 6, cy - 7, 9, 7, (1.0, 0.88, 0.90), 0.75, 3.0)
    # 糖纸的折光
    c.band(26, cy - 2, 58, cy + 2, (1.0, 0.92, 0.94), 0.35, 1.6)
    return c


def make_musicbox():
    """八音盒：深胡桃木盒 + 朝向玩家的发条钥匙（钥匙是子节点，要单独转）。

    盒身比床头柜深一档（柜面是 WOOD），否则摆上去会和柜子糊成同一块棕色。
    底下垫一道接触影，左上角提一道暖边光，盒子才像「放在柜面上」而不是画上去的。
    """
    w, h = 320, 250
    c = Canvas(w, h)
    body = (0.40, 0.26, 0.17)
    body_lit = (0.47, 0.32, 0.21)
    lid = (0.52, 0.35, 0.23)
    lid_lit = (0.63, 0.45, 0.30)
    # 落在柜面上的接触影
    c.ellipse(w * 0.5, h - 10, 132, 18, (0.24, 0.15, 0.09), 0.32, 14.0)
    # 盒身
    c.rrect(28, 86, w - 28, h - 16, 14.0, body, 0.99, 2.0)
    c.rrect(36, 98, w - 36, h - 26, 10.0, body_lit, 0.50, 6.0)
    # 盖（上沿比柜面亮，轮廓才浮得出来）
    c.rrect(24, 54, w - 24, 100, 12.0, lid, 1.0, 1.8)
    c.rrect(32, 60, w - 32, 90, 9.0, lid_lit, 0.55, 3.0)
    c.band(28, 52, w - 28, 55, (0.78, 0.60, 0.39), 0.55, 2.0)
    # 铜锁扣
    c.rrect(w * 0.5 - 14, 96, w * 0.5 + 14, 118, 4.0, (0.88, 0.74, 0.45), 0.94, 1.2)
    # 木纹
    rnd = random.Random(64)
    for i in range(6):
        y = rnd.uniform(102, h - 28)
        c.band(34, y, w - 34, y + 2.0, (0.24, 0.15, 0.09), 0.12, 2.0)
    return c


def make_wind_key():
    """发条钥匙：一根轴 + 蝴蝶形的把手，绕轴心转。"""
    w, h = 120, 120
    c = Canvas(w, h)
    cx, cy = w * 0.5, h * 0.5
    c.capsule(cx, cy, cx, cy + 30, 6.0, (0.80, 0.66, 0.40), 0.98, 1.2)
    for ang in (0.0, math.pi):
        c.capsule(cx, cy, cx + math.cos(ang) * 34, cy + math.sin(ang) * 20,
                  5.0, (0.86, 0.73, 0.46), 0.98, 1.2)
        c.ellipse(cx + math.cos(ang) * 40, cy + math.sin(ang) * 24, 10, 10,
                  (0.90, 0.78, 0.50), 0.95, 2.0)
    c.ellipse(cx, cy, 9, 9, (0.72, 0.58, 0.36), 0.98, 2.0)
    return c


def make_bear():
    """小熊玩偶：坐姿，圆耳朵，缝线的嘴。"""
    w, h = 300, 320
    c = Canvas(w, h)
    cx = w * 0.5
    fur = (0.78, 0.62, 0.44)
    fur_light = (0.88, 0.76, 0.60)
    # 腿
    c.ellipse(cx - 62, h - 46, 52, 40, fur, 0.98, 3.0)
    c.ellipse(cx + 62, h - 46, 52, 40, fur, 0.98, 3.0)
    # 身体
    c.ellipse(cx, h - 92, 88, 92, fur, 0.99, 3.0)
    c.ellipse(cx, h - 86, 58, 64, fur_light, 0.35, 8.0)
    # 手
    c.ellipse(cx - 96, h - 130, 34, 46, fur, 0.97, 3.0)
    c.ellipse(cx + 96, h - 130, 34, 46, fur, 0.97, 3.0)
    # 头
    c.ellipse(cx, 96, 86, 78, fur, 0.99, 3.0)
    # 耳
    c.ellipse(cx - 72, 40, 30, 28, fur, 0.98, 3.0)
    c.ellipse(cx + 72, 40, 30, 28, fur, 0.98, 3.0)
    c.ellipse(cx - 72, 40, 16, 15, fur_light, 0.55, 5.0)
    c.ellipse(cx + 72, 40, 16, 15, fur_light, 0.55, 5.0)
    # 脸
    c.ellipse(cx, 116, 46, 36, fur_light, 0.72, 5.0)
    c.ellipse(cx - 30, 88, 8, 9, (0.24, 0.17, 0.13), 0.92, 2.0)
    c.ellipse(cx + 30, 88, 8, 9, (0.24, 0.17, 0.13), 0.92, 2.0)
    c.ellipse(cx, 112, 12, 9, (0.32, 0.22, 0.18), 0.85, 2.0)
    c.capsule(cx, 120, cx, 132, 1.8, (0.42, 0.30, 0.24), 0.65, 1.0)
    c.capsule(cx, 132, cx - 12, 140, 1.8, (0.42, 0.30, 0.24), 0.55, 1.0)
    c.capsule(cx, 132, cx + 12, 140, 1.8, (0.42, 0.30, 0.24), 0.55, 1.0)
    # 胸口的旧补丁
    c.rrect(cx - 18, h - 120, cx + 18, h - 92, 4.0, (0.72, 0.54, 0.42), 0.55, 1.6)
    return c


def make_bedrail_shadow():
    """床栏投在墙上的平行影：五根栏杆 + 上下两道横梁，柔边、低对比。"""
    w, h = 940, 540
    c = Canvas(w, h)
    bar = (0.24, 0.16, 0.11)
    for i in range(5):
        x = 90 + i * 170
        c.rrect(x, 40, x + 46, h - 40, 16.0, bar, 0.20, 16.0)
    c.rrect(40, 44, w - 40, 92, 18.0, bar, 0.18, 16.0)
    c.rrect(40, h - 96, w - 40, h - 44, 18.0, bar, 0.14, 18.0)
    return c


def make_sheet_corner():
    """被子的一角掀开成白色被单：一块搭过来的白布。

    上沿和左沿必须是布料的软边（起伏 + 大圆角），右边和下边直接出画 ——
    四条边都压在画布边上的话，铺到场景里就成了一张白纸。
    """
    w, h = 660, 460
    c = Canvas(w, h)
    top = [(88, 330), (78, 246), (116, 182), (196, 134), (296, 104),
           (404, 92), (514, 104), (600, 134), (w, 178)]
    pts = top + [(w, h), (104, h)]
    c.poly(pts, (0.96, 0.965, 0.955), 0.97, 16.0)
    # 靠上那一折的受光面
    c.poly([(150, 214), (238, 162), (338, 132), (438, 122), (546, 136), (w, 194),
            (w, 268), (528, 186), (410, 166), (306, 178), (214, 214), (160, 264)],
           (1.0, 1.0, 1.0), 0.40, 18.0)
    # 被单的折痕
    rnd = random.Random(880)
    for i in range(5):
        x = 196 + i * 108
        c.capsule(x, 178 + rnd.uniform(0, 40), x + rnd.uniform(-36, 36), h - 24,
                  10.0, (0.78, 0.81, 0.84), 0.20, 12.0)
    return c


def make_icu_light():
    """ICU 顶灯：横向一条冷白的长光，边缘化开。

    它只是「现实透进梦里」的一层叠加光，不能有硬边 —— 早期版本里画了一条圆角矩形，
    叠在场景上就成了一条横贯天花板的亮条，像 UI 故障。
    """
    w, h = 780, 540
    c = Canvas(w, h)
    for i in range(9):
        k = i / 8.0
        c.ellipse(w * 0.5, h * 0.42, 330 * (1.0 - 0.09 * k), 120 * (1.0 - 0.08 * k),
                  (0.92, 0.96, 1.0), 0.018)
    # 灯管本身：一串重叠的椭圆，两端自然收细
    for i in range(13):
        t = i / 12.0
        x = 176 + 428 * t
        shrink = 1.0 - abs(t - 0.5) * 0.55
        c.ellipse(x, h * 0.42, 46 * shrink, 15 * shrink, (0.99, 1.0, 1.0), 0.060, 30.0)
    return c


def make_switch():
    """台灯开关：床头柜侧面的小面板 + 上翘的拨杆。"""
    w, h = 110, 140
    c = Canvas(w, h)
    c.rrect(16, 16, w - 16, h - 16, 10.0, (0.93, 0.91, 0.86), 0.96, 1.4)
    c.rrect(22, 22, w - 22, h - 22, 8.0, (0.86, 0.84, 0.79), 0.55, 3.0)
    c.rrect(w * 0.5 - 16, 46, w * 0.5 + 16, h - 40, 8.0, (0.76, 0.74, 0.70), 0.95, 1.2)
    c.rrect(w * 0.5 - 13, 50, w * 0.5 + 13, 82, 6.0, (0.97, 0.96, 0.92), 0.95, 1.2)
    c.band(w * 0.5 - 20, 92, w * 0.5 + 20, 96, (0.62, 0.60, 0.56), 0.30, 1.2)
    return c


def make_hospital_bed():
    """黑白现实：ICU 病房，病床，被子已经盖过脸；旁边一臺监护仪与输液架。"""
    w, h = 1280, 720
    c = Canvas(w, h)

    # 房间：冷灰，窗在左侧透进一点白
    for y in range(h):
        k = y / float(h)
        c.fill_rect(0, y, w, y + 1, mix((0.22, 0.23, 0.25), (0.14, 0.15, 0.16), k))

    # 左侧窗
    c.rrect(60, 96, 400, 420, 6.0, (0.10, 0.11, 0.12), 0.9, 3.0)
    for y in range(104, 414):
        k = (y - 104) / 310.0
        c.fill_rect(68, y, 392, y + 1, mix((0.62, 0.65, 0.68), (0.42, 0.45, 0.48), k))
    c.band(228, 96, 236, 420, (0.16, 0.17, 0.18), 0.8, 2.0)
    c.band(60, 250, 400, 258, (0.16, 0.17, 0.18), 0.8, 2.0)
    # 窗帘
    c.rrect(24, 74, 96, 470, 12.0, (0.30, 0.31, 0.33), 0.85, 6.0)

    # 地面反光
    c.fill_rect(0, 560, w, h, (0.18, 0.19, 0.20))
    for i in range(4):
        c.ellipse(420 + i * 210, 620, 240, 40, (0.34, 0.35, 0.37), 0.06)

    # 病床：床架
    c.rrect(300, 402, 1040, 620, 16.0, (0.30, 0.31, 0.33), 0.95, 2.0)
    c.rrect(316, 418, 1024, 596, 12.0, (0.40, 0.41, 0.43), 0.55, 6.0)
    # 床头挡板（右侧，靠近镜头）
    c.rrect(1006, 356, 1050, 620, 10.0, (0.26, 0.27, 0.29), 0.95, 2.0)
    # 床尾挡板
    c.rrect(292, 372, 336, 620, 10.0, (0.26, 0.27, 0.29), 0.95, 2.0)

    # 枕头（在被单下面，只露出一点边）
    c.ellipse(886, 436, 128, 30, (0.60, 0.61, 0.63), 0.85, 4.0)

    # 被子盖过脸：一块隆起的白布，从头到脚一个缓慢的弧
    body = []
    body.append((330, 470))
    for i in range(1, 21):
        k = i / 20.0
        x = 330 + k * 690
        y = 452 - math.sin(k * math.pi) * 92
        body.append((x, y))
    body.append((1020, 470))
    body.append((1020, 560))
    body.append((330, 560))
    c.poly(body, (0.86, 0.87, 0.88), 0.97, 2.6)
    # 布褶
    rnd = random.Random(1201)
    for i in range(9):
        x = 380 + i * 74
        c.capsule(x, 470 + rnd.uniform(-6, 8), x + rnd.uniform(-26, 26), 556,
                  rnd.uniform(6, 13), (0.68, 0.69, 0.71), rnd.uniform(0.10, 0.20), 6.0)
    # 头部的轮廓：被子下面是有一个人的（枕头上一个缓和的隆起）
    c.ellipse(878, 416, 78, 44, (0.80, 0.81, 0.83), 0.55, 9.0)
    c.ellipse(878, 410, 52, 26, (0.88, 0.89, 0.91), 0.28, 9.0)

    # 输液架
    c.capsule(1120, 150, 1120, 620, 3.0, (0.62, 0.63, 0.65), 0.75, 1.4)
    c.capsule(1120, 152, 1058, 152, 3.0, (0.62, 0.63, 0.65), 0.75, 1.4)
    c.rrect(1100, 76, 1140, 152, 8.0, (0.80, 0.82, 0.84), 0.55, 3.0)

    # 监护仪（远处，暗）
    c.rrect(150, 470, 292, 590, 8.0, (0.20, 0.21, 0.23), 0.95, 2.0)
    c.rrect(162, 482, 280, 560, 4.0, (0.10, 0.11, 0.12), 0.95, 1.0)
    # 一条已经拉平的线（不画成波形：那是一条还在跳的线）
    c.capsule(166, 520, 278, 520, 1.3, (0.74, 0.76, 0.78), 0.80, 1.0)

    c.vignette((0.05, 0.05, 0.06), 0.55, 2.0)
    return c


# --------------------------------------------------------------------- 音频

LULL = {
    "A3": 220.00, "C4": 261.63, "D4": 293.66, "E4": 329.63, "F4": 349.23,
    "G3": 196.00, "E3": 164.81, "F3": 174.61, "G4": 392.00, "A4": 440.00,
    "B4": 493.88, "C5": 523.25, "D5": 587.33, "E5": 659.25, "F5": 698.46,
    "G5": 783.99, "A5": 880.00,
}

# (起始拍, 音名, 衰减)：A 小调摇篮曲，3/4，与第一关那条 C 大调旋律完全不同
MELODY3 = [
    (0, "A4", 2.2), (1, "C5", 2.0), (2, "E5", 1.7),
    (3, "D5", 1.2), (4, "D5", 2.0), (5, "C5", 1.8),
    (6, "B4", 1.1), (7, "C5", 1.4), (8, "A4", 2.4),
    (9, "A4", 3.0),
    (12, "E5", 1.3), (13, "D5", 1.6), (14, "C5", 1.8),
    (15, "D5", 1.2), (16, "E5", 1.5), (17, "G5", 1.4),
    (18, "F5", 1.6), (19, "F5", 1.8), (20, "E5", 1.6),
    (21, "D5", 1.9), (22, "C5", 2.0), (23, "A4", 2.6),
]
BASS3 = [(0, "A3"), (3, "F3"), (6, "G3"), (9, "A3"),
         (12, "C4"), (15, "G3"), (18, "F3"), (21, "E3")]


def make_bgm_lullaby():
    """本关专属八音盒摇篮曲：比第一关更慢、更暗，尾音回卷成无缝循环。"""
    beat = 0.78
    bars = 24
    total = int(bars * beat * SR)
    buf = [0.0] * total

    voices = []
    for b, name, dec in MELODY3:
        voices.append((int(b * beat * SR), LULL[name], 0.26, dec))
    for b, name in BASS3:
        voices.append((int(b * beat * SR), LULL[name], 0.11, 3.8))

    for start, f, amp, dec in voices:
        n = int(SR * 2.6)
        for i in range(n):
            t = i / float(SR)
            v = musicbox_bell(t, f, amp, dec)
            # 一点点失谐的第二片簧片：旧八音盒的「走音」
            v += 0.42 * musicbox_bell(t, f * 1.0026, amp, dec * 1.15)
            if abs(v) < 1e-5 and t > 0.05:
                break
            buf[(start + i) % total] += v

    # 很低的哼唱垫：两个相差 0.3Hz 的正弦，慢慢起伏（像有人在床边呼吸）
    hum_f = LULL["A3"] * 0.5
    for i in range(total):
        t = i / float(SR)
        hum = (math.sin(TAU * hum_f * t) + math.sin(TAU * (hum_f + 0.3) * t)) * 0.5
        buf[i] += hum * 0.032 * (0.6 + 0.4 * math.sin(TAU * t / 9.0))

    # 房间底噪
    rnd = random.Random(19)
    for i in range(total):
        buf[i] += (rnd.random() - 0.5) * 0.0012
    return buf


def make_amb_bedroom():
    """冬夜卧室环境声（12s 循环）：房间底噪 + 钟表滴答 + 一次慢呼吸。"""
    dur = 12.0
    n = int(dur * SR)
    rnd = random.Random(733)
    noise = [rnd.random() * 2.0 - 1.0 for _ in range(n)]
    room = biquad_lowpass(noise, 420.0, 0.6)

    buf = [v * 0.11 for v in room]

    # 钟表：每 3 秒两下（滴-答）
    for beat in range(4):
        for k, (off, amp, fc) in enumerate(((0.0, 0.55, 2600.0), (0.18, 0.36, 2100.0))):
            start = int((beat * 3.0 + off) * SR)
            click = [0.0] * 900
            for i in range(len(click)):
                t = i / float(SR)
                click[i] = math.exp(-t * 210.0) * math.sin(TAU * fc * t)
            click = biquad_bandpass(click, 2400.0, 2.2)
            for i, v in enumerate(click):
                if start + i < n:
                    buf[start + i] += v * 0.055 * amp

    # 一次很慢的呼吸：6s 处吸气、8s 处呼气
    for center, amp in ((5.6, 0.05), (8.0, 0.075)):
        start = int((center - 1.0) * SR)
        length = int(2.6 * SR)
        seg = [rnd.random() * 2.0 - 1.0 for _ in range(length)]
        seg = biquad_bandpass(seg, 620.0, 0.9)
        for i in range(length):
            k = i / float(length)
            env = math.sin(math.pi * k) ** 1.6
            if start + i < n:
                buf[start + i] += seg[i] * env * amp

    # 窗外很远的风：极低的一层
    for i in range(n):
        t = i / float(SR)
        buf[i] += math.sin(TAU * 63.0 * t) * 0.006 * (0.5 + 0.5 * math.sin(TAU * t / 12.0))
    return buf


def _env_adsr(n, att=0.004, dec=0.25, sustain=0.0):
    out = [0.0] * n
    a = max(1, int(att * SR))
    d = max(1, int(dec * SR))
    for i in range(n):
        if i < a:
            e = i / float(a)
        elif i < a + d:
            e = 1.0 - (1.0 - sustain) * ((i - a) / float(d))
        else:
            e = sustain
        out[i] = e
    return out


def make_sfx_rattle():
    """药瓶碰撞 + 药片在瓶里晃：几粒短促的玻璃/塑料撞击。"""
    n = int(0.62 * SR)
    buf = [0.0] * n
    rnd = random.Random(21)
    hits = [(0.00, 1.0, 1800.0), (0.09, 0.6, 2400.0), (0.17, 0.45, 2100.0),
            (0.29, 0.32, 2600.0), (0.41, 0.22, 2000.0)]
    for pos, amp, fc in hits:
        start = int(pos * SR)
        length = int(0.16 * SR)
        seg = [0.0] * length
        for i in range(length):
            t = i / float(SR)
            seg[i] = math.exp(-t * 48.0) * (math.sin(TAU * fc * t) * 0.5
                                            + (rnd.random() * 2.0 - 1.0) * 0.5)
        seg = biquad_bandpass(seg, fc, 3.4)
        for i in range(length):
            if start + i < n:
                buf[start + i] += seg[i] * amp * 0.5
    return buf


def make_sfx_cap():
    """拧开瓶盖：三段塑料摩擦（音高上行）+ 最后一声脱扣。"""
    n = int(0.7 * SR)
    buf = [0.0] * n
    rnd = random.Random(5)
    for k in range(3):
        start = int((0.02 + k * 0.19) * SR)
        length = int(0.16 * SR)
        seg = [rnd.random() * 2.0 - 1.0 for _ in range(length)]
        seg = biquad_bandpass(seg, 900.0 + k * 520.0, 5.0)
        for i in range(length):
            kk = i / float(length)
            env = math.sin(math.pi * kk) ** 0.7
            if start + i < n:
                buf[start + i] += seg[i] * env * 0.32
    # 脱扣
    start = int(0.58 * SR)
    for i in range(int(0.10 * SR)):
        t = i / float(SR)
        if start + i < n:
            buf[start + i] += math.exp(-t * 130.0) * math.sin(TAU * 1600.0 * t) * 0.34
    return buf


def make_sfx_swallow():
    """吞咽：一声很闷的低频滑动 + 一点气。"""
    n = int(0.55 * SR)
    buf = [0.0] * n
    rnd = random.Random(9)
    for i in range(n):
        t = i / float(SR)
        f = 210.0 * math.exp(-t * 3.0) + 90.0
        env = math.exp(-t * 6.5) * (1.0 - math.exp(-t * 120.0))
        buf[i] = math.sin(TAU * f * t) * env * 0.55
        buf[i] += (rnd.random() - 0.5) * env * 0.06
    return biquad_lowpass(buf, 1200.0, 0.7)


def make_sfx_wrapper():
    """糖纸：几簇高频碎响，不规则。"""
    n = int(0.75 * SR)
    buf = [0.0] * n
    rnd = random.Random(31)
    for k in range(9):
        start = int(rnd.uniform(0.0, 0.62) * SR)
        length = int(rnd.uniform(0.03, 0.09) * SR)
        seg = [rnd.random() * 2.0 - 1.0 for _ in range(length)]
        seg = biquad_bandpass(seg, rnd.uniform(3800, 7200), 2.0)
        for i in range(length):
            kk = i / float(length)
            env = math.sin(math.pi * kk)
            if start + i < n:
                buf[start + i] += seg[i] * env * 0.3
    return buf


def make_sfx_windkey():
    """上发条：四记棘轮，带一点金属余韵。"""
    n = int(0.5 * SR)
    buf = [0.0] * n
    for k in range(4):
        start = int((0.01 + k * 0.075) * SR)
        length = int(0.10 * SR)
        for i in range(length):
            t = i / float(SR)
            v = math.exp(-t * 90.0) * (math.sin(TAU * 1900.0 * t) * 0.55
                                       + math.sin(TAU * 3200.0 * t) * 0.25)
            if start + i < n:
                buf[start + i] += v * 0.42
    return buf


def make_sfx_switch():
    """开关：一声很小的塑料咔哒。"""
    n = int(0.22 * SR)
    buf = [0.0] * n
    for i in range(n):
        t = i / float(SR)
        buf[i] = (math.exp(-t * 240.0) * math.sin(TAU * 2600.0 * t) * 0.5
                  + math.exp(-t * 90.0) * math.sin(TAU * 900.0 * t) * 0.22)
    return buf


def make_sfx_sob():
    """妈妈的哭声（占位）：三下闷在被子里的呜咽，全部低通，不刺耳。"""
    dur = 3.6
    n = int(dur * SR)
    buf = [0.0] * n
    rnd = random.Random(441)
    sobs = [(0.10, 0.95, 340.0), (1.25, 0.75, 300.0), (2.35, 0.55, 270.0)]
    for pos, amp, fc in sobs:
        start = int(pos * SR)
        length = int(1.05 * SR)
        seg = [rnd.random() * 2.0 - 1.0 for _ in range(length)]
        seg = biquad_bandpass(seg, fc, 1.1)
        for i in range(length):
            k = i / float(length)
            env = math.sin(math.pi * k) ** 1.4
            # 抽气：包络里再叠一层快颤
            env *= 0.65 + 0.35 * math.sin(TAU * 5.2 * k)
            if start + i < n:
                buf[start + i] += seg[i] * env * 0.5 * amp
    return biquad_lowpass(buf, 760.0, 0.8)


def make_sfx_breath():
    """「醒来」那张卡飘走后留下的气音：极轻的一口气。"""
    n = int(1.1 * SR)
    rnd = random.Random(88)
    seg = [rnd.random() * 2.0 - 1.0 for _ in range(n)]
    seg = biquad_bandpass(seg, 1500.0, 0.8)
    buf = [0.0] * n
    for i in range(n):
        k = i / float(n)
        buf[i] = seg[i] * (math.sin(math.pi * k) ** 2.2) * 0.28
    return buf


def make_sfx_cool():
    """毛巾贴上额头那一下的凉意：一声很软的高频滑落 + 一点水气。"""
    n = int(0.9 * SR)
    buf = [0.0] * n
    rnd = random.Random(12)
    for i in range(n):
        t = i / float(SR)
        f = 2400.0 * math.exp(-t * 2.2) + 900.0
        env = math.exp(-t * 3.4) * (1.0 - math.exp(-t * 40.0))
        buf[i] = math.sin(TAU * f * t) * env * 0.16
        buf[i] += (rnd.random() - 0.5) * env * 0.05
    return buf


def make_sfx_impact():
    """黑屏转结局那一下：全片唯一一次「砸下来」。

    三段叠在一起：
      0.00-0.09  吸气：一段极轻的上行噪声，把耳朵「拉」起来，撞击才有落点
      0.09-1.00  撞击：低频从 70Hz 滑到 34Hz（下潜才有重量）+ 低通噪声的箱体
                 + 高通噪声的「啪」，三层的衰减速度不同，听起来才是一件事
      0.90-2.40  尾巴：一层几乎听不见的低频轰鸣 + 一条 7.4k 的耳鸣慢慢散掉
    结束要留得住：它后面是五秒的黑与静，不能一锤下去就没了。
    """
    n = int(2.4 * SR)
    rnd = random.Random(2027)
    buf = [0.0] * n
    hit = 0.09

    # 1) 吸气：越接近撞击越亮，最后一帧被撞断
    pre = int(hit * SR)
    for i in range(pre):
        k = i / float(max(pre, 1))
        buf[i] += (rnd.random() - 0.5) * (k ** 3.2) * 0.12

    # 2) 低频下潜：相位自己累加，滑音才不会断
    ph = 0.0
    for i in range(n):
        t = i / float(SR)
        d = t - hit
        if d < 0.0:
            continue
        f = 66.0 * math.exp(-d * 0.75) + 33.0
        ph += TAU * f / SR
        env = math.exp(-d * 1.9) * (1.0 - math.exp(-d * 120.0))
        buf[i] += math.sin(ph) * env * 0.95
        buf[i] += math.sin(ph * 2.0) * env * 0.22    # 二次谐波给它一点「箱体」
        buf[i] += math.sin(ph * 3.0) * env * 0.08

    # 3) 撞击本体：一段宽带噪声，分成「低频箱体」与「高频啪」两路
    body = [0.0] * n
    for i in range(n):
        d = i / float(SR) - hit
        if d < 0.0:
            continue
        body[i] = (rnd.random() - 0.5) * math.exp(-d * 34.0)
    air = biquad_lowpass(body, 320.0, 0.707)
    crack = biquad_bandpass(body, 2600.0, 0.7)
    for i in range(n):
        buf[i] += air[i] * 0.85 + crack[i] * 0.55

    # 4) 尾巴：极轻的轰鸣 + 耳鸣。耳鸣只留 7.4k 一条，别做成一串泛音（像游戏音效）
    for i in range(n):
        t = i / float(SR)
        d = t - hit
        if d < 0.0:
            continue        # 撞击之前这两层必须是 0，否则「吸气」那 90ms 里就在嗡嗡响
        buf[i] += math.sin(TAU * 41.0 * t) * math.exp(-d * 1.2) * 0.10
        buf[i] += math.sin(TAU * 7400.0 * t) * math.exp(-d * 2.6) * 0.045

    # 收尾别一刀切：最后 0.5s 拉一个很短的淡出，免得播放结束有「咔」
    tail = int(0.5 * SR)
    for i in range(max(0, n - tail), n):
        k = (n - i) / float(tail)
        buf[i] *= k * k
    return buf


# --------------------------------------------------------------------- 入口

ART = [
    ("s3_bg_bedroom", lambda: make_bg_bedroom(False)),
    ("s3_bg_white", lambda: make_bg_bedroom(True)),
    ("s3_quilt", make_quilt),
    ("s3_cabinet", make_cabinet),
    ("s3_lamp", make_lamp),
    ("s3_mother", make_mother),
    ("s3_hand_mother", make_hand_mother),
    ("s3_towel", make_towel),
    ("s3_hand_open", make_hand_open),
    ("s3_bottle", make_bottle),
    ("s3_cap", make_cap),
    ("s3_pill", make_pill),
    ("s3_candy", make_candy),
    ("s3_musicbox", make_musicbox),
    ("s3_wind_key", make_wind_key),
    ("s3_bear", make_bear),
    ("s3_bedrail_shadow", make_bedrail_shadow),
    ("s3_sheet_corner", make_sheet_corner),
    ("s3_icu_light", make_icu_light),
    ("s3_switch", make_switch),
    ("s3_hospital_bed", make_hospital_bed),
]

AUDIO = [
    ("bgm_lullaby.wav", make_bgm_lullaby, 0.86),
    ("amb_bedroom.wav", make_amb_bedroom, 0.55),
    ("sfx_rattle.wav", make_sfx_rattle, 0.72),
    ("sfx_cap.wav", make_sfx_cap, 0.68),
    ("sfx_swallow.wav", make_sfx_swallow, 0.70),
    ("sfx_wrapper.wav", make_sfx_wrapper, 0.64),
    ("sfx_windkey.wav", make_sfx_windkey, 0.66),
    ("sfx_switch.wav", make_sfx_switch, 0.66),
    ("sfx_sob.wav", make_sfx_sob, 0.72),
    ("sfx_breath.wav", make_sfx_breath, 0.55),
    ("sfx_cool.wav", make_sfx_cool, 0.60),
    ("sfx_impact.wav", make_sfx_impact, 0.88),
]


def main(argv):
    # 不带参数 = 全部重生成；带名字（可省扩展名）= 只生成这几项。
    # 改一张图 / 一段音频时用它，免得把整套素材都碰一遍（也让 Godot 少重导入一轮）。
    want = {a.rsplit(".", 1)[0] for a in argv}

    def pick(name):
        return not want or name.rsplit(".", 1)[0] in want

    print("生成第三关「睡吧」占位素材（零第三方依赖）…")
    art_n = 0
    for name, fn in ART:
        if not pick(name + ".png"):
            continue
        canvas = fn()
        write_png(os.path.join(OUT_DIR, name + ".png"),
                  canvas.w, canvas.h, canvas.to_bytes())
        art_n += 1
    aud_n = 0
    for name, fn, peak in AUDIO:
        if not pick(name):
            continue
        save_wav(name, fn(), peak)
        aud_n += 1
    print("完成：%d 张图 / %d 段音频" % (art_n, aud_n))


if __name__ == "__main__":
    main(sys.argv[1:])
