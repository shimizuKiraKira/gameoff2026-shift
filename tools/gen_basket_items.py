#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《甜梦》第二小关「西瓜的凉」盆里三件东西的占位美术（零第三方依赖）。

旧的 prop_watermelon / prop_notebook / prop_glasses 只有 160×108 / 128×158 /
220×100，还要乘 0.95 / 0.8 / 0.62 —— 摆在 1280×720 的近景里小得不像话，
放大又会把像素拉花。这里按分镜草图里「放到画面上之后的大小」重画：

    prop_watermelon.png  230×230  1/4 个西瓜（90° 扁扇形，尖朝左，绿皮只在弧边）
    prop_notebook.png    260×280  竖排的笔记本（书脊 / 横线 / 便签）
    prop_glasses.png     280×170  圆框眼镜（镜片 / 鼻梁 / 上翘的镜腿）

草图里三件各占画幅宽约 1/5，中心间距 ≈290 —— 和场景里 ±280 一致，
所以只换贴图，不动位置。正式美术来了同名同尺寸覆盖即可。

用法：
    python3 tools/gen_basket_items.py
"""

import math
import os
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "assets", "art")

SS = 3                    # 每像素 3×3 超采样，边缘自带抗锯齿

# 配色沿用旧占位，只是把画布做大
RED = (244, 102, 110)
RIND_LIGHT = (240, 234, 198)
GREEN = (86, 146, 74)
SEED = (52, 44, 40)
PAPER = (252, 250, 245)
INK = (74, 66, 58)
SPINE = (226, 218, 205)
RULE = (186, 204, 220)
NOTE = (246, 222, 150)
GLASS = (238, 240, 236)
FRAME = (74, 66, 58)


# --------------------------------------------------------------------- 形

class Shape:
    def in_box(self, x, y):
        return self.x0 <= x <= self.x1 and self.y0 <= y <= self.y1


class Rect(Shape):
    def __init__(self, x, y, w, h, color):
        self.x0, self.y0, self.x1, self.y1 = x, y, x + w, y + h
        self.c = color

    def has(self, x, y):
        return self.in_box(x, y)


class RoundRect(Shape):
    def __init__(self, x, y, w, h, r, color):
        self.x0, self.y0, self.x1, self.y1 = x, y, x + w, y + h
        self.cx0, self.cy0 = x + r, y + r
        self.cx1, self.cy1 = x + w - r, y + h - r
        self.r, self.c = r, color

    def has(self, x, y):
        if not self.in_box(x, y):
            return False
        cx = min(max(x, self.cx0), self.cx1)
        cy = min(max(y, self.cy0), self.cy1)
        return (x - cx) ** 2 + (y - cy) ** 2 <= self.r ** 2


class Circle(Shape):
    def __init__(self, cx, cy, r, color):
        self.cx, self.cy, self.r, self.c = cx, cy, r, color
        self.x0, self.y0 = cx - r, cy - r
        self.x1, self.y1 = cx + r, cy + r

    def has(self, x, y):
        return self.in_box(x, y) and (x - self.cx) ** 2 + (y - self.cy) ** 2 <= self.r ** 2


class Ellipse(Shape):
    def __init__(self, cx, cy, rx, ry, color):
        self.cx, self.cy = cx, cy
        self.rx, self.ry, self.c = rx, ry, color
        self.x0, self.y0 = cx - rx, cy - ry
        self.x1, self.y1 = cx + rx, cy + ry

    def has(self, x, y):
        if not self.in_box(x, y):
            return False
        return ((x - self.cx) / self.rx) ** 2 + ((y - self.cy) / self.ry) ** 2 <= 1.0


class Capsule(Shape):
    def __init__(self, ax, ay, bx, by, r, color):
        self.ax, self.ay, self.bx, self.by, self.r, self.c = ax, ay, bx, by, r, color
        self.x0, self.y0 = min(ax, bx) - r, min(ay, by) - r
        self.x1, self.y1 = max(ax, bx) + r, max(ay, by) + r

    def has(self, x, y):
        if not self.in_box(x, y):
            return False
        vx, vy = self.bx - self.ax, self.by - self.ay
        wx, wy = x - self.ax, y - self.ay
        L = vx * vx + vy * vy
        t = 0.0 if L <= 1e-9 else max(0.0, min(1.0, (wx * vx + wy * vy) / L))
        dx, dy = x - (self.ax + vx * t), y - (self.ay + vy * t)
        return dx * dx + dy * dy <= self.r * self.r


class Sector(Shape):
    """扇形：圆心 (cx,cy)、半径 r、角度 a0..a1（弧度）。

    squash < 1 会把 y 方向压扁，让 -45°..45° 的 90° 扇形看起来像草图里
    「尖朝左、弧皮在右」的西瓜块（手绘稿本来就不是正圆）。
    """

    def __init__(self, cx, cy, r, a0, a1, color, squash=1.0):
        self.cx, self.cy, self.r = cx, cy, r
        self.a0, self.a1, self.c = a0, a1, color
        self.sq = squash
        self.x0, self.y0 = cx - r, cy - r * squash
        self.x1, self.y1 = cx + r, cy + r * squash

    def has(self, x, y):
        if not self.in_box(x, y):
            return False
        dx, dy = x - self.cx, (y - self.cy) / self.sq
        if dx * dx + dy * dy > self.r * self.r:
            return False
        return self.a0 <= math.atan2(dy, dx) <= self.a1


class ArcBand(Shape):
    """扇环：只有 r0..r1 那一圈，用来给西瓜的弧边画瓜皮（两条切面上不该有皮）。"""

    def __init__(self, cx, cy, r0, r1, a0, a1, color, squash=1.0):
        self.cx, self.cy, self.r0, self.r1 = cx, cy, r0, r1
        self.a0, self.a1, self.c = a0, a1, color
        self.sq = squash
        self.x0, self.y0 = cx - r1, cy - r1 * squash
        self.x1, self.y1 = cx + r1, cy + r1 * squash

    def has(self, x, y):
        if not self.in_box(x, y):
            return False
        dx, dy = x - self.cx, (y - self.cy) / self.sq
        d2 = dx * dx + dy * dy
        if not (self.r0 * self.r0 <= d2 <= self.r1 * self.r1):
            return False
        return self.a0 <= math.atan2(dy, dx) <= self.a1


# --------------------------------------------------------------------- 三件东西

def watermelon():
    """1/4 个西瓜：90° 扇形，尖角朝左、两条切面斜着张开、绿皮只沿右侧那段弧。

    角度取 -45°..45°（正好四分之一圆），再把 y 压到 0.78，
    得到约 190×209 的扁楔块 —— 和草图里那块西瓜的长宽比一致。
    """
    cx, cy, r = 18.0, 115.0, 190.0
    sq = 0.78
    a0, a1 = -math.pi * 0.25, math.pi * 0.25
    shapes = [
        Sector(cx, cy, r, a0, a1, RED, sq),                     # 瓤
        ArcBand(cx, cy, 170.0, r, a0, a1, RIND_LIGHT, sq),     # 白色内皮
        ArcBand(cx, cy, 180.0, r, a0, a1, GREEN, sq),          # 绿皮
    ]
    # 籽：(dx, dy) 是压扁前的相对坐标，|dy|<dx 才落在 90° 扇形里
    for dx, dy in [(70, -20), (110, 30), (90, -55), (140, -10), (55, 25)]:
        shapes.append(Ellipse(cx + dx, cy + dy * sq, 6.0, 4.0, SEED))
    return 230, 230, shapes


def notebook():
    """竖排笔记本：深色细边 + 书脊 + 淡蓝横线 + 右下角一张便签。"""
    return 260, 280, [
        RoundRect(10, 10, 240, 260, 11, INK),
        RoundRect(14, 14, 232, 252, 8, PAPER),
        Rect(14, 20, 30, 240, SPINE),
        Rect(43, 20, 2, 240, (206, 196, 182)),
        Rect(66, 62, 158, 4, RULE),
        Rect(66, 96, 158, 4, RULE),
        Rect(66, 130, 158, 4, RULE),
        Rect(66, 164, 158, 4, RULE),
        Rect(66, 198, 120, 4, RULE),
        RoundRect(168, 216, 64, 34, 3, NOTE),
    ]


def glasses():
    """圆框眼镜：镜片 + 鼻梁 + 两条往上翘的镜腿（草图里镜腿是翘起来的）。"""
    return 280, 170, [
        Capsule(34, 62, 10, 20, 5, FRAME),
        Capsule(10, 20, 22, 6, 4.5, FRAME),
        Capsule(246, 62, 270, 20, 5, FRAME),
        Capsule(270, 20, 258, 6, 4.5, FRAME),
        Capsule(126, 82, 154, 82, 5, FRAME),                 # 鼻梁
        Circle(76, 88, 52, FRAME),
        Circle(204, 88, 52, FRAME),
        Circle(76, 88, 40, GLASS),
        Circle(204, 88, 40, GLASS),
    ]


# --------------------------------------------------------------------- PNG

def render(w, h, shapes):
    buf = bytearray(w * h * 4)
    inv = 1.0 / (SS * SS)
    step = 1.0 / SS
    for y in range(h):
        for x in range(w):
            ar = ag = ab = aa = 0.0
            for sy in range(SS):
                py = y + (sy + 0.5) * step
                for sx in range(SS):
                    px = x + (sx + 0.5) * step
                    col = None
                    for sh in shapes:                        # 后画的盖住先画的
                        if sh.has(px, py):
                            col = sh.c
                    if col is not None:
                        ar += col[0]
                        ag += col[1]
                        ab += col[2]
                        aa += 1.0
            if aa <= 0.0:
                continue
            i = (y * w + x) * 4
            buf[i] = int(ar * inv + 0.5)
            buf[i + 1] = int(ag * inv + 0.5)
            buf[i + 2] = int(ab * inv + 0.5)
            buf[i + 3] = int(255 * aa * inv + 0.5)
    return buf


def write_png(path, w, h, buf):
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
           + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
           + chunk(b"IEND", b""))
    with open(path, "wb") as f:
        f.write(png)
    print("  art  ->", os.path.relpath(path, ROOT), f"({w}x{h})")


def main():
    os.makedirs(ART, exist_ok=True)
    for name, build in [("prop_watermelon.png", watermelon),
                        ("prop_notebook.png", notebook),
                        ("prop_glasses.png", glasses)]:
        w, h, shapes = build()
        write_png(os.path.join(ART, name), w, h, render(w, h, shapes))


if __name__ == "__main__":
    main()
