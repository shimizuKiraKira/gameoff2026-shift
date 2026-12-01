#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《甜梦》第二关（书桌做风筝 / 公园放风筝）占位素材生成器（零第三方依赖）。

产出统一落在 assets/art/stage2/ 一个目录里，命名前缀 s2_，由
scripts/art/Stage2Assets.gd 集中登记。代码与场景里只认 id、不认像素，
换正式美术时同名同画布尺寸覆盖即可（不需要改任何逻辑）。

产出：
    assets/art/stage2/*.png      背景 2 张 + 道具 22 张（占位级：柔边、低饱和）
    assets/audio/sfx_*.wav       做风筝与放线的 5 记音效

用法：
    python3 tools/gen_stage2_assets.py
"""

import math
import os
import random
import struct
import wave
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STAGE2_DIR = os.path.join(ROOT, "assets", "art", "stage2")
AUDIO_DIR = os.path.join(ROOT, "assets", "audio")

SR = 44100


# --------------------------------------------------------------------- PNG

def write_png(path, w, h, buf):
    """buf: bytearray，长度 w*h*4，RGBA8。"""
    stride = w * 4
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        raw += buf[y * stride:(y + 1) * stride]

    def chunk(tag, data):
        out = struct.pack(">I", len(data)) + tag + data
        return out + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    png = (b"\x89PNG\r\n\x1a\n"
           + chunk(b"IHDR", ihdr)
           + chunk(b"IDAT", zlib.compress(bytes(raw), 6))
           + chunk(b"IEND", b""))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(png)
    print("  art  ->", os.path.relpath(path, ROOT))


class Canvas:
    """极简 float RGBA 画布：椭圆 / 矩形 / 多边形 / 胶囊线段。"""

    def __init__(self, w, h):
        self.w = w
        self.h = h
        self.px = [0.0] * (w * h * 4)

    # -- 基础 ---------------------------------------------------------
    def blend(self, x, y, color, alpha):
        if alpha <= 0.0 or x < 0 or y < 0 or x >= self.w or y >= self.h:
            return
        i = (y * self.w + x) * 4
        p = self.px
        da = p[i + 3]
        oa = alpha + da * (1.0 - alpha)
        if oa <= 0.0:
            return
        for k in range(3):
            p[i + k] = (color[k] * alpha + p[i + k] * da * (1.0 - alpha)) / oa
        p[i + 3] = oa

    def ellipse(self, cx, cy, rx, ry, color, alpha=1.0, feather=1.6):
        x0 = max(0, int(cx - rx - 2))
        x1 = min(self.w, int(cx + rx + 3))
        y0 = max(0, int(cy - ry - 2))
        y1 = min(self.h, int(cy + ry + 3))
        for y in range(y0, y1):
            dy = (y + 0.5 - cy) / max(ry, 1e-6)
            for x in range(x0, x1):
                dx = (x + 0.5 - cx) / max(rx, 1e-6)
                d = math.sqrt(dx * dx + dy * dy)
                edge = (1.0 - d) * min(rx, ry)
                cov = max(0.0, min(1.0, edge / feather + 0.5))
                if cov > 0.0:
                    self.blend(x, y, color, cov * alpha)

    def rect(self, x0, y0, x1, y1, color, alpha=1.0, feather=1.0):
        self.ellipse((x0 + x1) * 0.5, (y0 + y1) * 0.5,
                     abs(x1 - x0) * 0.5, abs(y1 - y0) * 0.5, color, alpha, feather)

    def fill_rect(self, x0, y0, x1, y1, color, alpha=1.0):
        """实心矩形：逐像素铺，四边不留任何软边（背景底色必须用它）。"""
        x0 = max(0, int(x0))
        y0 = max(0, int(y0))
        x1 = min(self.w, int(x1))
        y1 = min(self.h, int(y1))
        for y in range(y0, y1):
            for x in range(x0, x1):
                self.blend(x, y, color, alpha)

    def vignette(self, color, strength=0.35, power=2.4):
        """四边压暗：按到最近边的归一化距离做 smoothstep，中间完全不动。"""
        w, h = self.w, self.h
        for y in range(h):
            dy = min(y, h - 1 - y) / (h * 0.5)
            for x in range(w):
                dx = min(x, w - 1 - x) / (w * 0.5)
                d = min(dx, dy)
                k = 1.0 - min(1.0, d / 0.62)
                a = (k ** power) * strength
                if a > 0.002:
                    self.blend(x, y, color, a)

    def band(self, x0, y0, x1, y1, color, alpha=1.0, feather=1.0):
        """轴对齐的柔边条带（不做旋转）：木纹、桌面拼板都用它。"""
        self.rect(min(x0, x1), min(y0, y1), max(x0, x1), max(y0, y1),
                  color, alpha, feather)

    def rrect(self, x0, y0, x1, y1, radius, color, alpha=1.0, feather=1.0):
        """圆角矩形（多边形容器，边缘自带抗锯齿）：纸张、书本、瓶身都用它。"""
        r = max(0.0, min(radius, min(abs(x1 - x0), abs(y1 - y0)) * 0.5))
        pts = []
        for cx, cy, a0 in ((x1 - r, y0 + r, -math.pi * 0.5),
                           (x1 - r, y1 - r, 0.0),
                           (x0 + r, y1 - r, math.pi * 0.5),
                           (x0 + r, y0 + r, math.pi)):
            for i in range(7):
                a = a0 + (math.pi * 0.5) * i / 6.0
                pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
        self.poly(pts, color, alpha, feather)

    def poly(self, pts, color, alpha=1.0, feather=1.0, samples=2):
        """填充多边形：bbox 内 2x2 子采样做抗锯齿，边线自然虚开。"""
        xs = [p[0] for p in pts]
        ys = [p[1] for p in pts]
        x0 = max(0, int(min(xs) - 2))
        x1 = min(self.w, int(max(xs) + 3))
        y0 = max(0, int(min(ys) - 2))
        y1 = min(self.h, int(max(ys) + 3))
        n = len(pts)
        step = 1.0 / samples
        offs = [(step * (i + 0.5), step * (j + 0.5))
                for i in range(samples) for j in range(samples)]
        for y in range(y0, y1):
            for x in range(x0, x1):
                hit = 0
                for ox, oy in offs:
                    if self._inside(pts, n, x + ox, y + oy):
                        hit += 1
                if hit == 0:
                    continue
                cov = hit / float(samples * samples)
                self.blend(x, y, color, cov * alpha)

    @staticmethod
    def _inside(pts, n, px, py):
        inside = False
        j = n - 1
        for i in range(n):
            xi, yi = pts[i]
            xj, yj = pts[j]
            if (yi > py) != (yj > py):
                xint = (xj - xi) * (py - yi) / (yj - yi + 1e-12) + xi
                if px < xint:
                    inside = not inside
            j = i
        return inside

    def capsule(self, x0, y0, x1, y1, r, color, alpha=1.0, feather=1.0):
        """圆头线段：沿着线撒圆点，粗细均匀。"""
        d = math.hypot(x1 - x0, y1 - y0)
        steps = max(1, int(d / max(r * 0.6, 1.0)))
        for i in range(steps + 1):
            k = i / float(steps)
            self.ellipse(x0 + (x1 - x0) * k, y0 + (y1 - y0) * k,
                         r, r, color, alpha, feather)

    def to_bytes(self):
        out = bytearray(self.w * self.h * 4)
        for i in range(self.w * self.h):
            j = i * 4
            out[j] = max(0, min(255, int(self.px[j] * 255.0 + 0.5)))
            out[j + 1] = max(0, min(255, int(self.px[j + 1] * 255.0 + 0.5)))
            out[j + 2] = max(0, min(255, int(self.px[j + 2] * 255.0 + 0.5)))
            out[j + 3] = max(0, min(255, int(self.px[j + 3] * 255.0 + 0.5)))
        return out


# --------------------------------------------------------------------- 调色

WOOD = (0.78, 0.65, 0.50)
WOOD_DARK = (0.60, 0.47, 0.34)
CREAM = (0.98, 0.95, 0.87)
INK = (0.32, 0.24, 0.18)
SKY = (0.63, 0.81, 0.93)
SKY_LOW = (0.87, 0.92, 0.88)
GRASS = (0.55, 0.67, 0.36)
GRASS_DARK = (0.42, 0.55, 0.28)
SKIN = (0.95, 0.82, 0.72)
BAMBOO = (0.86, 0.82, 0.58)
STEEL = (0.72, 0.75, 0.78)
RED = (0.86, 0.42, 0.34)
BLUE = (0.44, 0.56, 0.72)


# --------------------------------------------------------------------- 背景

def make_bg_desk():
    """俯视书桌：暖木色 + 横向木纹 + 中心一团台灯柔光 + 四角压暗。"""
    w, h = 1280, 720
    c = Canvas(w, h)
    c.fill_rect(0, 0, w, h, WOOD)
    rnd = random.Random(20261027)
    for i in range(26):
        y = rnd.uniform(0, h)
        c.band(0, y, w, y + rnd.uniform(2.0, 7.0), WOOD_DARK,
               rnd.uniform(0.05, 0.11), 2.4)
    # 中间那块垫布（做风筝的工作面）
    c.rrect(300, 130, 980, 640, 30.0, (0.93, 0.89, 0.80), 0.62, 2.0)
    c.rrect(316, 146, 964, 624, 24.0, (0.97, 0.94, 0.86), 0.46, 2.0)
    # 台灯光
    for i in range(6):
        k = i / 5.0
        c.ellipse(640, 360, 520 * (1.0 - 0.10 * k), 300 * (1.0 - 0.10 * k),
                  (1.0, 0.96, 0.86), 0.05)
    c.vignette((0.32, 0.22, 0.15), 0.30, 2.6)
    return c


def make_bg_park():
    """公园：上蓝天、下草地、远处一排树与小亭子。

    太阳不画在这里：它在 s2_sun.png 里单独一张，由 ParkStage 自己往下落 ——
    烤进背景的那轮太阳是动不了的，「先日落、再天黑」就演不出来。
    """
    w, h = 1280, 720
    c = Canvas(w, h)
    horizon = 430
    for y in range(horizon):
        k = y / float(horizon)
        col = tuple(SKY[i] + (SKY_LOW[i] - SKY[i]) * k for i in range(3))
        c.fill_rect(0, y, w, y + 1, col)
    c.fill_rect(0, horizon, w, h, GRASS)
    # 草坡起伏：几团很淡的亮/暗
    for i in range(3):
        c.ellipse(280 + i * 420, horizon + 120 + i * 30, 380, 120,
                  (0.62, 0.73, 0.42), 0.055)
    for i in range(3):
        c.ellipse(420 + i * 400, horizon + 210 + i * 24, 440, 130,
                  (0.44, 0.56, 0.30), 0.05)
    # 远处一排树：树冠彼此重叠，底部贴着地平线
    rnd = random.Random(771)
    x = 40.0
    while x < w + 60:
        r = rnd.uniform(46, 74)
        c.ellipse(x, horizon - r * 0.48, r, r * 0.62, (0.46, 0.60, 0.36), 0.62, 3.2)
        x += r * 0.92
    # 小亭子（策划书「草坪、蓝天、小亭子」）：放在左侧，避开右上的太阳
    kx = 300.0
    c.poly([(kx - 118, 344), (kx + 118, 344), (kx, 272)],
           (0.70, 0.44, 0.36), 0.95, 1.8)
    c.fill_rect(kx - 112, 348, kx + 112, 360, (0.78, 0.70, 0.58), 0.96)
    for px in (-96.0, 96.0):
        c.fill_rect(kx + px - 7, 360, kx + px + 7, 436, (0.86, 0.80, 0.70), 0.95)
    c.rect(kx - 96, 384, kx + 96, 436, (0.92, 0.86, 0.74), 0.22, 3.0)
    c.vignette((0.26, 0.30, 0.20), 0.16, 2.8)
    return c


def make_bg_pavilion():
    """亭子：镜头走到草坪后方的亭子跟前（断线之后，爸爸在这儿把糖递过来）。

    和 make_bg_park 是同一片公园、同一套色，只是「走近了看」：
    亭子占满画面中段，其余（天、远处那排树、草地）保持安静不动。
    手和糖不画在这里 —— 它们由 Interact_Take 预制体摆，和公园里是同一套。
    """
    w, h = 1280, 720
    c = Canvas(w, h)
    horizon = 468
    for y in range(horizon):
        k = y / float(horizon)
        col = tuple(SKY[i] + (SKY_LOW[i] - SKY[i]) * k for i in range(3))
        c.fill_rect(0, y, w, y + 1, col)
    c.fill_rect(0, horizon, w, h, GRASS)
    for i in range(3):
        c.ellipse(240 + i * 450, horizon + 110 + i * 26, 420, 130,
                  (0.62, 0.73, 0.42), 0.05)
    # 远处那排树退到最后面去，压住亭子的脚
    rnd = random.Random(771)
    x = 20.0
    while x < w + 80:
        r = rnd.uniform(54, 84)
        c.ellipse(x, horizon - r * 0.42, r, r * 0.60, (0.46, 0.60, 0.36), 0.55, 3.4)
        x += r * 0.90
    # 亭子：走近了，所以顶盖压低、柱子拉长
    c.poly([(286, 362), (994, 362), (640, 138)], (0.70, 0.44, 0.36), 0.97, 1.8)
    c.poly([(286, 362), (640, 362), (640, 138)], (0.66, 0.40, 0.33), 0.55, 2.2)
    c.capsule(640, 142, 940, 356, 3.0, (0.80, 0.52, 0.42), 0.45, 1.6)
    c.fill_rect(272, 358, 1008, 382, (0.79, 0.71, 0.59), 0.97)
    c.rect(300, 382, 980, 404, (0.52, 0.42, 0.33), 0.20, 3.0)
    # 地面：先铺一层木台，柱子才像立在上面（不然整座亭子是半透明的）
    c.fill_rect(340, 600, 940, 664, (0.76, 0.68, 0.55), 0.97)
    for py in (604, 626, 648):
        c.band(340, py, 940, py + 3, (0.64, 0.56, 0.45), 0.22, 1.4)
    c.rect(340, 600, 940, 640, (0.42, 0.34, 0.26), 0.12, 6.0)
    # 柱：外侧两根粗，里面两根细，撑起「有进深」的错觉
    for px, pw in ((356.0, 30.0), (894.0, 30.0), (466.0, 20.0), (794.0, 20.0)):
        c.fill_rect(px, 382, px + pw, 664, (0.87, 0.81, 0.71), 0.98)
        c.rect(px, 382, px + pw * 0.34, 664, (0.96, 0.92, 0.84), 0.30, 2.0)
    # 美人靠：两根柱子之间那一道横栏 + 栏下的长凳
    c.band(370, 486, 910, 508, (0.83, 0.76, 0.65), 0.94, 1.6)
    c.band(380, 508, 900, 516, (0.70, 0.60, 0.48), 0.24, 2.4)
    for bx in range(392, 900, 46):
        c.fill_rect(bx, 508, bx + 7, 536, (0.86, 0.80, 0.70), 0.85)
    c.rrect(452, 560, 828, 604, 10.0, (0.79, 0.67, 0.51), 0.97, 1.6)
    c.band(452, 560, 828, 570, (0.90, 0.82, 0.66), 0.35, 2.0)
    # 台基：两级石阶，压住画面底部
    c.rrect(392, 640, 888, 688, 6.0, (0.82, 0.78, 0.70), 0.98, 1.6)
    c.rrect(360, 688, 920, 720, 6.0, (0.76, 0.72, 0.64), 0.98, 1.6)
    # 亭子里那一团暖光（下午的太阳从前面照进来）
    for i in range(5):
        k = i / 4.0
        c.ellipse(640, 520, 300 - 40 * k, 130 - 18 * k, (1.0, 0.96, 0.86), 0.055)
    c.vignette((0.26, 0.30, 0.20), 0.20, 2.8)
    return c


def make_sun():
    """右上天边那轮太阳（只画自己，画布留足光晕）。

    公园入场时它就摆回背景里原来的位置，画面与「烤进背景」时一模一样；
    选床之后它才往下沉，末尾淡出，落在树冠上沿之前就看不见了。
    """
    w = h = 440
    c = Canvas(w, h)
    cx = cy = w * 0.5
    for i in range(5):
        k = i / 4.0
        c.ellipse(cx, cy, 210 - 30 * k, 210 - 30 * k, (1.0, 0.94, 0.72), 0.06)
    c.ellipse(cx, cy, 52, 52, (1.0, 0.92, 0.68), 0.65, 3.0)
    return c


def make_bed():
    """草坪上凭空出现的那张床：白被、浅蓝毯、木床脚，侧视。

    它是「梦里递过来的那张床」——不画医院味（栏杆 / 轮子），
    只留一个干净、软、有一点点不真实的轮廓。
    """
    w, h = 340, 230
    c = Canvas(w, h)
    # 落在草上的影子
    c.ellipse(178, 206, 142, 18, (0.24, 0.30, 0.20), 0.22, 3.0)
    # 床脚
    for px in (46, 288):
        c.rect(px, 150, px + 13, 206, (0.64, 0.51, 0.38), 0.92, 1.6)
    # 床头板
    c.rrect(34, 38, 78, 152, 18, (0.92, 0.87, 0.78), 0.97, 1.6)
    c.rrect(42, 48, 70, 142, 12, (0.96, 0.92, 0.84), 0.55, 2.2)
    # 床垫
    c.rrect(36, 96, 306, 158, 22, (0.98, 0.96, 0.92), 0.98, 1.6)
    c.rrect(42, 100, 300, 128, 16, (1.0, 0.99, 0.97), 0.40, 2.0)
    c.rect(38, 146, 304, 158, (0.72, 0.66, 0.58), 0.16, 2.6)
    # 枕头
    c.rrect(52, 76, 126, 130, 20, (0.99, 0.98, 0.95), 0.99, 1.6)
    c.rrect(62, 86, 116, 112, 12, (1.0, 1.0, 0.99), 0.40, 2.0)
    # 毯子（盖住右半边）
    c.rrect(132, 88, 300, 162, 18, (0.78, 0.85, 0.93), 0.92, 1.6)
    c.rect(132, 88, 300, 98, (0.86, 0.91, 0.97), 0.55, 2.0)
    c.rect(132, 150, 300, 162, (0.66, 0.74, 0.85), 0.22, 2.4)
    return c


# --------------------------------------------------------------------- 原料

def make_bamboo():
    w, h = 320, 30
    c = Canvas(w, h)
    c.capsule(18, 15, w - 18, 15, 9.0, BAMBOO, 1.0, 1.6)
    c.capsule(18, 11, w - 18, 11, 3.0, (0.95, 0.92, 0.74), 0.75, 1.2)
    for i in range(4):
        x = 70 + i * 62
        c.capsule(x, 4, x, 26, 4.0, (0.70, 0.66, 0.44), 0.65, 1.2)
    return c


def make_paper_sheet():
    w, h = 220, 160
    c = Canvas(w, h)
    c.rrect(10, 10, w - 10, h - 10, 6.0, (0.96, 0.94, 0.86), 0.98, 1.4)
    for i in range(3):
        c.band(10, 26 + i * 12, w - 10, 27 + i * 12, (0.86, 0.83, 0.74), 0.30, 1.0)
    for i in range(4):
        c.rect(14 + i * 5, 12 + i * 4, 16 + i * 5, h - 12 - i * 3,
               (0.88, 0.85, 0.76), 0.22, 1.0)
    return c


def make_paint():
    w, h = 130, 130
    c = Canvas(w, h)
    c.rrect(12, 12, w - 12, h - 12, 10.0, (0.42, 0.36, 0.32), 0.96, 1.6)
    c.rrect(18, 18, w - 18, h - 18, 8.0, (0.52, 0.45, 0.40), 0.9, 1.4)
    spots = [((0.80, 0.30, 0.26), 40, 40), ((0.90, 0.70, 0.28), 88, 42),
             ((0.36, 0.48, 0.68), 42, 88), ((0.44, 0.62, 0.38), 90, 90)]
    for col, x, y in spots:
        c.ellipse(x, y, 20, 20, col, 0.92, 1.6)
        c.ellipse(x - 4, y - 5, 10, 9, (1.0, 1.0, 1.0), 0.18, 2.0)
    return c


def make_scissors():
    w, h = 150, 76
    c = Canvas(w, h)
    c.capsule(16, 54, 104, 22, 5.0, STEEL, 0.95, 1.4)
    c.capsule(16, 22, 104, 54, 5.0, (0.62, 0.66, 0.70), 0.95, 1.4)
    c.capsule(104, 22, 138, 22, 4.0, (0.80, 0.82, 0.84), 0.9, 1.2)
    c.ellipse(24, 60, 17, 13, (0.42, 0.36, 0.34), 0.85, 1.6)
    c.ellipse(24, 16, 17, 13, (0.42, 0.36, 0.34), 0.85, 1.6)
    c.ellipse(24, 60, 10, 7, (0.96, 0.94, 0.88), 0.0, 1.0)
    return c


def make_glue():
    w, h = 84, 130
    c = Canvas(w, h)
    c.rrect(22, 30, w - 22, h - 14, 12.0, (0.94, 0.92, 0.85), 0.96, 1.4)
    c.rrect(30, 44, w - 30, h - 26, 8.0, (0.86, 0.90, 0.86), 0.55, 1.4)
    c.rrect(34, 8, w - 34, 34, 6.0, (0.86, 0.42, 0.34), 0.95, 1.4)
    c.poly([(38, 10), (46, 10), (42, 2)], (0.86, 0.42, 0.34), 0.95, 1.0)
    return c


def make_notebook():
    w, h = 170, 210
    c = Canvas(w, h)
    c.rrect(8, 8, w - 8, h - 8, 5.0, (0.88, 0.84, 0.70), 0.97, 1.4)
    c.fill_rect(8, 8, 24, h - 8, (0.74, 0.70, 0.56), 0.95)
    for i in range(7):
        y = 36 + i * 22
        c.band(34, y, w - 18, y + 2, (0.66, 0.64, 0.58), 0.35, 1.0)
    return c


def make_textbook():
    w, h = 176, 214
    c = Canvas(w, h)
    c.rrect(8, 8, w - 8, h - 8, 5.0, BLUE, 0.97, 1.4)
    c.fill_rect(8, 8, 22, h - 8, (0.34, 0.44, 0.58), 0.98)
    c.rrect(40, 44, w - 26, 86, 4.0, (0.94, 0.93, 0.88), 0.55, 1.6)
    c.band(46, 108, w - 34, 111, (0.92, 0.92, 0.88), 0.40, 1.2)
    c.band(46, 128, w - 46, 131, (0.92, 0.92, 0.88), 0.32, 1.2)
    return c


# --------------------------------------------------------------------- 风筝

def _kite_outline(cx, cy, rx, ry):
    """菱形风筝的身子（燕形风筝的基本形）。"""
    return [(cx, cy - ry), (cx + rx, cy), (cx, cy + ry), (cx - rx, cy)]


def _kite_tails(cx, cy, rx, ry, k=1.0):
    """两条燕尾：从底尖垂下去的两片细长三角。k 缩放尾的长度（剪过的尾巴更短）。"""
    def y(v):
        return cy + (v - cy) * k
    return [
        [(cx - 4.0, y(cy + ry * 0.72)), (cx - rx * 0.30, y(cy + ry * 0.88)),
         (cx - rx * 0.10, y(cy + ry * 1.10))],
        [(cx + 4.0, y(cy + ry * 0.72)), (cx + rx * 0.30, y(cy + ry * 0.88)),
         (cx + rx * 0.10, y(cy + ry * 1.10))],
    ]


def make_kite_frame():
    """骨架：菱形外框 + 十字撑条（簌簌响的那一步）。"""
    w, h = 280, 220
    c = Canvas(w, h)
    cx, cy, rx, ry = w * 0.5, h * 0.42, w * 0.40, h * 0.34
    outline = _kite_outline(cx, cy, rx, ry)
    for i in range(len(outline)):
        a = outline[i]
        b = outline[(i + 1) % len(outline)]
        c.capsule(a[0], a[1], b[0], b[1], 3.2, BAMBOO, 0.98, 1.2)
    c.capsule(cx, cy - ry, cx, cy + ry, 2.8, (0.80, 0.76, 0.52), 0.95, 1.2)
    c.capsule(cx - rx, cy, cx + rx, cy, 2.6, (0.80, 0.76, 0.52), 0.9, 1.2)
    for tail in _kite_tails(cx, cy, rx, ry):
        for i in range(len(tail)):
            a = tail[i]
            b = tail[(i + 1) % len(tail)]
            c.capsule(a[0], a[1], b[0], b[1], 2.0, BAMBOO, 0.85, 1.2)
    return c


def make_kite_skinned():
    """宣纸叠上去：白纸面 + 骨架透出的浅印。"""
    w, h = 280, 220
    c = Canvas(w, h)
    cx, cy, rx, ry = w * 0.5, h * 0.42, w * 0.40, h * 0.34
    outline = _kite_outline(cx, cy, rx, ry)
    c.poly(outline, (0.97, 0.95, 0.88), 0.97, 1.8)
    for tail in _kite_tails(cx, cy, rx, ry):
        c.poly(tail, (0.96, 0.93, 0.85), 0.90, 1.6)
    for i in range(len(outline)):
        a = outline[i]
        b = outline[(i + 1) % len(outline)]
        c.capsule(a[0], a[1], b[0], b[1], 2.0, (0.86, 0.82, 0.70), 0.55, 1.2)
    return c


## 三个「做完之后」的阶段共用同一张画：先画好燕子，再由各自的函数往上加细节。
## 之所以要分三张而不是一张：书桌那关是「一步一个新样子」，
## 五步都拿同一张图会把玩家看糊涂（也分不清自己点到第几步了）。
def _paint_kite(c, cx, cy, rx, ry, tail_k=1.0):
    outline = _kite_outline(cx, cy, rx, ry)
    c.poly(outline, (0.97, 0.95, 0.88), 0.97, 1.8)
    for tail in _kite_tails(cx, cy, rx, ry, tail_k):
        c.poly(tail, (0.96, 0.93, 0.85), 0.90, 1.6)
    ink = (0.26, 0.24, 0.24)
    # 后掠的双翼
    c.poly([(cx, cy - ry * 0.10), (cx - rx * 0.82, cy - ry * 0.62),
            (cx - rx * 0.34, cy + ry * 0.10)], ink, 0.86, 1.6)
    c.poly([(cx, cy - ry * 0.10), (cx + rx * 0.82, cy - ry * 0.62),
            (cx + rx * 0.34, cy + ry * 0.10)], ink, 0.86, 1.6)
    # 身体与头
    c.ellipse(cx, cy + ry * 0.04, rx * 0.11, ry * 0.34, ink, 0.92, 1.8)
    c.ellipse(cx, cy - ry * 0.34, rx * 0.10, ry * 0.11, ink, 0.92, 1.6)
    # 分叉的尾
    c.poly([(cx, cy + ry * 0.30), (cx - rx * 0.20, cy + ry * 0.66),
            (cx, cy + ry * 0.54)], ink, 0.80, 1.4)
    c.poly([(cx, cy + ry * 0.30), (cx + rx * 0.20, cy + ry * 0.66),
            (cx, cy + ry * 0.54)], ink, 0.80, 1.4)
    # 眼睛
    c.ellipse(cx - rx * 0.045, cy - ry * 0.35, 2.6, 2.6, (0.97, 0.94, 0.86), 0.95, 1.0)
    c.ellipse(cx + rx * 0.045, cy - ry * 0.35, 2.6, 2.6, (0.97, 0.94, 0.86), 0.95, 1.0)
    c.capsule(cx, cy + ry * 0.14, cx, cy + ry * 0.34, 2.4, RED, 0.45, 1.4)


def make_kite_painted():
    """画上燕子：白纸 + 墨色燕身 + 后掠的双翼 + 一点红。"""
    w, h = 280, 220
    c = Canvas(w, h)
    cx, cy, rx, ry = w * 0.5, h * 0.42, w * 0.40, h * 0.34
    _paint_kite(c, cx, cy, rx, ry)
    return c


def make_kite_trimmed():
    """剪刀：燕尾修短修齐、边角收干净 —— 差别只在底下，正像真剪过一刀。"""
    w, h = 280, 220
    c = Canvas(w, h)
    cx, cy, rx, ry = w * 0.5, h * 0.42, w * 0.40, h * 0.34
    _paint_kite(c, cx, cy, rx, ry, tail_k=0.52)
    # 剪口：两道很淡的白边，说明这一刀是新的
    c.capsule(cx - rx * 0.30, cy + ry * 0.62, cx - rx * 0.10, cy + ry * 0.74,
              1.4, (1.0, 0.99, 0.94), 0.55, 1.0)
    c.capsule(cx + rx * 0.30, cy + ry * 0.62, cx + rx * 0.10, cy + ry * 0.74,
              1.4, (1.0, 0.99, 0.94), 0.55, 1.0)
    return c


def make_kite_glued():
    """胶水：两条纸飘带粘在尾尖上 —— 做完这一下，风筝才真的能飞。"""
    w, h = 280, 220
    c = Canvas(w, h)
    cx, cy, rx, ry = w * 0.5, h * 0.42, w * 0.40, h * 0.34
    _paint_kite(c, cx, cy, rx, ry, tail_k=0.52)
    # 飘带：从尾尖往下垂的两条细长纸带，末端带一点卷
    for side, col in ((-1.0, (0.94, 0.55, 0.50)), (1.0, (0.58, 0.72, 0.90))):
        x0 = cx + rx * 0.10 * side
        c.capsule(x0, cy + ry * 0.72, x0 + 14.0 * side, cy + ry * 1.16,
                  2.6, col, 0.92, 1.4)
        c.capsule(x0 + 14.0 * side, cy + ry * 1.16, x0 + 6.0 * side, cy + ry * 1.34,
                  2.2, col, 0.84, 1.2)
    # 胶水干掉的亮痕
    c.capsule(cx, cy + ry * 0.30, cx, cy + ry * 0.66, 1.6,
              (1.0, 0.99, 0.94), 0.35, 1.0)
    return c


def make_kite_flying():
    w, h = 140, 130
    c = Canvas(w, h)
    cx, cy, rx, ry = w * 0.5, h * 0.40, w * 0.40, h * 0.32
    c.poly(_kite_outline(cx, cy, rx, ry), (0.96, 0.94, 0.86), 0.95, 1.4)
    for tail in _kite_tails(cx, cy, rx, ry):
        c.poly(tail, (0.95, 0.92, 0.84), 0.80, 1.2)
    c.ellipse(cx, cy + ry * 0.02, rx * 0.13, ry * 0.34, (0.30, 0.28, 0.28), 0.80, 1.6)
    c.capsule(cx, cy + ry * 0.75, cx + 8.0, h - 4.0, 1.4, (0.70, 0.66, 0.58), 0.55, 1.2)
    return c


# --------------------------------------------------------------------- 手与道具

def make_hand_top(down):
    """爸爸的手（down=True 时手指朝下，从画面上方垂下来）。"""
    w, h = 380, 230
    c = Canvas(w, h)
    palm_y = h * 0.62 if down else h * 0.38
    c.ellipse(w * 0.5, palm_y, 96, 74, SKIN, 0.97, 2.2)
    for i in range(4):
        x = w * 0.5 - 66 + i * 44
        tip = palm_y + (-1 if down else 1) * (74 + 26 - abs(i - 1.5) * 6)
        c.capsule(x, palm_y + (-1 if down else 1) * 40, x, tip, 17.0, SKIN, 0.97, 2.0)
    # 大拇指
    c.capsule(w * 0.5 + (72 if down else -72), palm_y - 6,
              w * 0.5 + (108 if down else -108), palm_y + (18 if down else -18),
              19.0, SKIN, 0.95, 2.0)
    # 袖口
    sleeve_y = 6 if down else h - 46
    c.rrect(w * 0.5 - 92, sleeve_y, w * 0.5 + 92, sleeve_y + 40, 12.0,
            (0.62, 0.68, 0.74), 0.95, 2.4)
    return c


def make_hand_bottom():
    """自己的手：从画面下方伸上来，掌心向上。"""
    w, h = 400, 260
    c = Canvas(w, h)
    c.ellipse(w * 0.5, h * 0.46, 104, 78, SKIN, 0.97, 2.2)
    for i in range(4):
        x = w * 0.5 - 70 + i * 46
        c.capsule(x, h * 0.40, x, h * 0.12 + abs(i - 1.5) * 5, 18.0, SKIN, 0.97, 2.0)
    c.capsule(w * 0.5 - 78, h * 0.52, w * 0.5 - 118, h * 0.34, 20.0, SKIN, 0.95, 2.0)
    c.rrect(w * 0.5 - 100, h - 44, w * 0.5 + 100, h, 14.0,
            (0.70, 0.74, 0.62), 0.95, 2.4)
    return c


def make_reel():
    """风筝轴：圆轮 + 十字支架 + 摇柄。"""
    w, h = 150, 150
    c = Canvas(w, h)
    c.ellipse(w * 0.5, h * 0.5, 52, 52, (0.72, 0.58, 0.42), 0.97, 2.0)
    c.ellipse(w * 0.5, h * 0.5, 40, 40, (0.84, 0.72, 0.54), 0.9, 2.0)
    c.capsule(w * 0.5 - 44, h * 0.5, w * 0.5 + 44, h * 0.5, 5.0,
              (0.60, 0.46, 0.32), 0.85, 1.4)
    c.capsule(w * 0.5, h * 0.5 - 44, w * 0.5, h * 0.5 + 44, 5.0,
              (0.60, 0.46, 0.32), 0.85, 1.4)
    c.ellipse(w * 0.5, h * 0.5, 8, 8, (0.48, 0.36, 0.26), 0.95, 1.4)
    c.capsule(w * 0.5 + 44, h * 0.5, w * 0.5 + 66, h * 0.5 - 12, 5.0,
              (0.58, 0.44, 0.30), 0.9, 1.4)
    return c


def make_string_coil():
    """一小团风筝线：爸爸递过来、落到自己手里的那一点东西。"""
    w, h = 116, 96
    c = Canvas(w, h)
    for i in range(3):
        r = 30.0 - i * 6.0
        prev = None
        for j in range(20):
            a = j * 0.34 + i * 0.9
            p = (w * 0.5 + math.cos(a) * r * 1.45, h * 0.55 + math.sin(a) * r * 0.92)
            if prev is not None:
                c.capsule(prev[0], prev[1], p[0], p[1], 2.2,
                          (0.96, 0.94, 0.86), 0.88, 1.2)
            prev = p
    c.capsule(w * 0.50, h * 0.55, w * 0.92, h * 0.24, 1.8,
              (0.94, 0.92, 0.84), 0.75, 1.2)
    return c


def make_candy():
    w, h = 84, 84
    c = Canvas(w, h)
    c.ellipse(w * 0.5, h * 0.5, 21, 17, (0.92, 0.52, 0.58), 0.97, 1.8)
    c.ellipse(w * 0.44, h * 0.44, 7, 5, (1.0, 0.88, 0.88), 0.30, 1.6)
    c.poly([(w * 0.30, h * 0.50), (w * 0.10, h * 0.34), (w * 0.12, h * 0.66)],
           (0.94, 0.86, 0.60), 0.92, 1.4)
    c.poly([(w * 0.70, h * 0.50), (w * 0.90, h * 0.34), (w * 0.88, h * 0.66)],
           (0.94, 0.86, 0.60), 0.92, 1.4)
    return c


def make_moon():
    w, h = 150, 150
    c = Canvas(w, h)
    for i in range(4):
        k = i / 3.0
        c.ellipse(w * 0.5, h * 0.5, 62 - 10 * k, 62 - 10 * k,
                  (0.96, 0.94, 0.82), 0.06)
    c.ellipse(w * 0.5, h * 0.5, 30, 30, (0.98, 0.96, 0.86), 0.95, 2.0)
    c.ellipse(w * 0.5 + 12, h * 0.5 - 10, 11, 11, (0.92, 0.90, 0.80), 0.22, 2.0)
    return c


def make_bandaid():
    w, h = 84, 36
    c = Canvas(w, h)
    c.rrect(6, 8, w - 6, h - 8, 9.0, (0.96, 0.88, 0.80), 0.95, 1.6)
    c.rrect(w * 0.5 - 12, 10, w * 0.5 + 12, h - 10, 5.0, (0.90, 0.82, 0.74), 0.9, 1.4)
    for i in range(4):
        c.ellipse(18 + i * 5, h * 0.5, 1.6, 1.6, (0.82, 0.74, 0.66), 0.6, 1.0)
    return c


# --------------------------------------------------------------------- WAV

def write_wav(path, samples, gain=0.82):
    peak = max(1e-9, max(abs(s) for s in samples))
    scale = gain / peak
    frames = bytearray()
    for s in samples:
        v = int(max(-1.0, min(1.0, s * scale)) * 32767)
        frames += struct.pack("<h", v)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(bytes(frames))
    print("  audio->", os.path.relpath(path, ROOT))


def _fade_tail(out, ms=6):
    n = int(SR * ms / 1000.0)
    for i in range(min(n, len(out))):
        out[-1 - i] *= i / n
    return out


def _bandpass_noise(seed, dur, hp_hz, lp_hz, att, dec, swish_hz=0.0, swish_amt=0.0):
    rnd = random.Random(seed)
    n = int(SR * dur)
    hp_a = math.exp(-2.0 * math.pi * hp_hz / SR)
    lp_a = math.exp(-2.0 * math.pi * lp_hz / SR)
    hx = hy = ly = body = 0.0
    out = []
    for i in range(n):
        t = i / SR
        x = rnd.uniform(-1.0, 1.0)
        y = hp_a * (hy + x - hx)
        hx, hy = x, y
        ly = lp_a * ly + (1.0 - lp_a) * y
        body = 0.94 * body + 0.06 * x
        s = ly + body * 0.32
        env = min(1.0, t / att) * math.exp(-t * dec)
        if swish_amt > 0.0:
            env *= 1.0 - swish_amt + swish_amt * (0.5 + 0.5 * math.sin(
                2 * math.pi * swish_hz * t))
        out.append(s * env)
    return out


def make_sfx_wood():
    """细竹条簌簌：短、干、带一点木头的中频。"""
    out = _bandpass_noise(1201, 0.26, 900.0, 6200.0, 0.006, 16.0, 11.0, 0.35)
    for i in range(len(out)):
        t = i / SR
        out[i] += math.sin(2 * math.pi * 320.0 * t) * 0.10 * math.exp(-t * 26.0)
    return _fade_tail(out)


def make_sfx_paint():
    """涂颜料：软一点的摩擦，带一记低频滑音。"""
    out = _bandpass_noise(1202, 0.42, 320.0, 2600.0, 0.05, 6.0, 3.6, 0.5)
    for i in range(len(out)):
        t = i / SR
        f = 180.0 - 40.0 * min(1.0, t / 0.4)
        out[i] += math.sin(2 * math.pi * f * t) * 0.06 * min(1.0, t / 0.06)
    return _fade_tail(out)


def make_sfx_snip():
    """剪刀：两记干脆的金属「嚓」。"""
    total = int(SR * 0.30)
    out = [0.0] * total
    for k, start in enumerate((0.0, 0.13)):
        s0 = int(SR * start)
        n = int(SR * 0.055)
        rnd = random.Random(1203 + k)
        for i in range(n):
            t = i / SR
            env = math.exp(-t * 90.0)
            out[s0 + i] += (rnd.uniform(-1.0, 1.0) * 0.55
                            + math.sin(2 * math.pi * 3100.0 * t) * 0.42
                            + math.sin(2 * math.pi * 4700.0 * t) * 0.18) * env
    return _fade_tail(out)


def make_sfx_glue():
    """胶水：黏、短、低频。"""
    out = _bandpass_noise(1204, 0.34, 120.0, 1400.0, 0.03, 9.0, 2.2, 0.4)
    for i in range(len(out)):
        t = i / SR
        out[i] += math.sin(2 * math.pi * 120.0 * t) * 0.12 * math.exp(-t * 14.0)
    return _fade_tail(out)


def make_sfx_snap():
    """线断：一记高频脆响 + 迅速散掉的尾巴。"""
    n = int(SR * 0.26)
    rnd = random.Random(1205)
    out = []
    for i in range(n):
        t = i / SR
        env = math.exp(-t * 40.0)
        s = rnd.uniform(-1.0, 1.0) * 0.5 * math.exp(-t * 90.0)
        s += math.sin(2 * math.pi * 2200.0 * t) * 0.35 * env
        s += math.sin(2 * math.pi * 640.0 * t) * 0.22 * math.exp(-t * 22.0)
        out.append(s)
    return _fade_tail(out)


# --------------------------------------------------------------------- main

ART = [
    ("s2_bg_desk", make_bg_desk),
    ("s2_bg_park", make_bg_park),
    ("s2_bg_pavilion", make_bg_pavilion),
    ("s2_bamboo", make_bamboo),
    ("s2_paper_sheet", make_paper_sheet),
    ("s2_paint", make_paint),
    ("s2_scissors", make_scissors),
    ("s2_glue", make_glue),
    ("s2_notebook", make_notebook),
    ("s2_textbook", make_textbook),
    ("s2_kite_frame", make_kite_frame),
    ("s2_kite_skinned", make_kite_skinned),
    ("s2_kite_painted", make_kite_painted),
    ("s2_kite_trimmed", make_kite_trimmed),
    ("s2_kite_glued", make_kite_glued),
    ("s2_kite_flying", make_kite_flying),
    ("s2_hand_top", lambda: make_hand_top(True)),
    ("s2_hand_bottom", make_hand_bottom),
    ("s2_reel", make_reel),
    ("s2_string_coil", make_string_coil),
    ("s2_candy", make_candy),
    ("s2_moon", make_moon),
    ("s2_sun", make_sun),
    ("s2_bed", make_bed),
    ("s2_bandaid", make_bandaid),
]

AUDIO = [
    ("sfx_wood.wav", make_sfx_wood),
    ("sfx_paint.wav", make_sfx_paint),
    ("sfx_snip.wav", make_sfx_snip),
    ("sfx_glue.wav", make_sfx_glue),
    ("sfx_snap.wav", make_sfx_snap),
]


def main():
    print("生成第二关占位素材（零第三方依赖）…")
    for name, fn in ART:
        canvas = fn()
        write_png(os.path.join(STAGE2_DIR, name + ".png"),
                  canvas.w, canvas.h, canvas.to_bytes())
    for name, fn in AUDIO:
        write_wav(os.path.join(AUDIO_DIR, name), fn(), 0.72)
    print("完成：%d 张图 / %d 段音效" % (len(ART), len(AUDIO)))


if __name__ == "__main__":
    main()
