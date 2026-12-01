#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《甜梦》第二小关「西瓜的凉」近景占位美术（零第三方依赖）。

按分镜草图重画这一关的两个近景元素：

    prop_basket_hands.png  1280×420  竹盆下半个碗 + 奶奶扣在盆沿的手指（一份素材）
    prop_child_hands.png    720×340  糖糖伸上来的双手

草图里盆口的上半截在画幅之外，只露出向下弯的那半个碗；奶奶只在左右两端
露出几根从画幅上沿垂下来的手指，**不画胳膊**。孩子的两只手从画面下方伸上来。
这里只保证大小与位置对得上，具体样式是占位（几段椭圆和胶囊拼的）。

用法：
    python3 tools/gen_basket_scene.py

正式美术来了同名同尺寸覆盖即可，场景坐标不用动。
"""

import math
import os
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "assets", "art")

RIM = (212, 168, 108)
RIM_DARK = (188, 146, 90)
INSIDE = (247, 232, 196)
WEAVE = (240, 214, 166)
SKIN = (252, 224, 204)
SKIN_BACK = (238, 205, 182)

BW, BH = 1280, 420      # 盆 + 奶奶的手
CW, CH = 720, 340       # 糖糖的手


# ------------------------------------------------------------------ 形状

def ellipse_sdf(px, py, cx, cy, rx, ry):
    dx = (px - cx) / rx
    dy = (py - cy) / ry
    k = math.hypot(dx, dy)
    return (k - 1.0) * min(rx, ry)


def capsule_sdf(px, py, ax, ay, bx, by, r):
    vx, vy = bx - ax, by - ay
    wx, wy = px - ax, py - ay
    L = vx * vx + vy * vy
    t = 0.0 if L <= 1e-9 else max(0.0, min(1.0, (wx * vx + wy * vy) / L))
    return math.hypot(px - (ax + vx * t), py - (ay + vy * t)) - r


class Canvas:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.buf = bytearray(w * h * 4)

    def paint(self, sdf, color, bbox, alpha=1.0):
        x0, y0, x1, y1 = bbox
        x0 = max(0, int(x0) - 2)
        y0 = max(0, int(y0) - 2)
        x1 = min(self.w - 1, int(x1) + 2)
        y1 = min(self.h - 1, int(y1) + 2)
        for y in range(y0, y1 + 1):
            base = y * self.w
            for x in range(x0, x1 + 1):
                d = sdf(x + 0.5, y + 0.5)
                a = 0.5 - d
                if a <= 0.0:
                    continue
                a = min(1.0, a) * alpha
                i = (base + x) * 4
                old = self.buf[i + 3] / 255.0
                na = a + old * (1.0 - a)
                if na <= 0.0:
                    continue
                for c in range(3):
                    self.buf[i + c] = int((color[c] * a + self.buf[i + c] * old * (1 - a)) / na)
                self.buf[i + 3] = int(na * 255 + 0.5)

    def ellipse(self, cx, cy, rx, ry, color, alpha=1.0):
        self.paint(lambda x, y: ellipse_sdf(x, y, cx, cy, rx, ry), color,
                   (cx - rx, cy - ry, cx + rx, cy + ry), alpha)

    def capsule(self, ax, ay, bx, by, r, color, alpha=1.0):
        self.paint(lambda x, y: capsule_sdf(x, y, ax, ay, bx, by, r), color,
                   (min(ax, bx) - r, min(ay, by) - r, max(ax, bx) + r, max(ay, by) + r), alpha)


# ------------------------------------------------------------------ 手

def hand(cv, tx, ty, angle, mirror, color, scale=1.0):
    """一只张开的手：掌心 + 四根手指 + 拇指。本地坐标「手指朝上」。"""
    ca, sa = math.cos(angle), math.sin(angle)

    def P(x, y):
        x, y = x * scale, y * scale
        if mirror:
            x = -x
        return tx + x * ca - y * sa, ty + x * sa + y * ca

    cv.ellipse(*P(0, 0), 58 * scale, 62 * scale, color)
    cv.capsule(*P(0, 40), *P(0, 150), 46 * scale, color)          # 手腕（往画面外延伸）
    lengths = [0.86, 1.0, 0.96, 0.78]
    for i, k in enumerate(lengths):
        bx = -39 + i * 26
        tx2 = bx * 1.34
        cv.capsule(*P(bx, -44), *P(tx2, -44 - 92 * k), 16 * scale, color)
    cv.capsule(*P(-46, -8), *P(-96, -54), 18 * scale, color)      # 拇指


# ------------------------------------------------------------------ 奶奶的手指

def finger(cv, ax, ay, bx, by, cx, cy, r):
    """一根带深色细描边的手指：两段胶囊，末端往盆心扣一下。"""
    cv.capsule(ax, ay, bx, by, r + 3.0, SKIN_BACK)
    cv.capsule(bx, by, cx, cy, r * 0.9 + 3.0, SKIN_BACK)
    cv.capsule(ax, ay, bx, by, r, SKIN)
    cv.capsule(bx, by, cx, cy, r * 0.9, SKIN)


def grip_fingers(cv, left: bool):
    """草图里奶奶只「露手」：从画幅上沿垂下几根手指，扣在盆沿左右两端。

    掌心、手腕、胳膊一律不画 —— 那截在画外。四根手指长短递减，
    最长的一根越过盆沿垂到碗底下，看起来才像真的抓着边。
    """
    # (起点 x, 拐点 x, 终点 y, 半径)；贴图内坐标，起点在 y=-40（画幅外）
    spec = [
        (56.0, 104.0, 250.0, 17.0),
        (106.0, 156.0, 182.0, 16.0),
        (154.0, 198.0, 152.0, 15.0),
        (202.0, 232.0, 122.0, 14.0),
    ]
    for ax, bx, by, r in spec:
        if left:
            x0, x1, x2 = ax, bx, bx + 12.0
        else:
            x0, x1, x2 = BW - ax, BW - bx, BW - bx - 12.0
        finger(cv, x0, -40.0, x1, by - 36.0, x2, by, r)


# ------------------------------------------------------------------ 盆

def build_basin():
    """只画「半个碗」：椭圆中心挪到贴图上方之外，盆口上沿落在画幅外。

    贴图 1280×420 摆在场景 (640,200) 且居中 → 贴图内 (x,y) 对应世界 (x, y-10)。
    内椭圆中心 (640,-251)、rx 720、ry 601：
      最低点贴图 y=350 → 世界 340（草图碗底 ≈360）
      左右两端 (x≈72) 贴图 y≈118 → 世界 108（草图 ≈110）
    rx 取 720 是为了让椭圆在贴图顶边 (y=0) 处的半宽 ≈654 > 640，
    连外圈深色边也完全出画，不会在画框内沿留一小截「盆口上沿」的斜线。
    """
    cv = Canvas(BW, BH)
    cx, cy, rx, ry = 640.0, -251.0, 720.0, 601.0

    # 顶层先补满盆内色：椭圆在贴图顶边只盖住 x≈4..1276，
    # 两侧补上，免得画框内沿露出后面厨房的瓷砖
    cv.paint(lambda x, y: -1.0, INSIDE, (0, 0, BW, 26))

    # 三层同心椭圆 = 外深边 / 竹沿 / 内壁。上沿在画幅外，只看到下半圈
    cv.ellipse(cx, cy, rx + 26.0, ry + 26.0, RIM_DARK)
    cv.ellipse(cx, cy, rx + 12.0, ry + 12.0, RIM)
    cv.ellipse(cx, cy, rx, ry, INSIDE)

    # 竹编：沿内壁下缘几道极淡的弧线，权当占位纹理
    for inset, a in [(54.0, 0.42), (104.0, 0.34), (158.0, 0.26)]:
        cv.paint(
            lambda x, y, rr=rx - inset, ry2=ry - inset:
                abs(ellipse_sdf(x, y, cx, cy, rr, ry2)) - 2.4,
            WEAVE, (cx - rx, 0, cx + rx, BH), a)

    # 手指后画，压在盆沿前面（草图里它们就是扣在沿外的）
    grip_fingers(cv, True)
    grip_fingers(cv, False)
    return cv


def build_child_hands():
    cv = Canvas(CW, CH)
    hand(cv, 196, 196, -0.20, False, SKIN, 0.96)
    hand(cv, CW - 196, 196, 0.20, True, SKIN, 0.96)
    return cv


# ------------------------------------------------------------------ PNG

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
    print("  art  ->", os.path.relpath(path, ROOT))


def main():
    os.makedirs(ART, exist_ok=True)
    b = build_basin()
    write_png(os.path.join(ART, "prop_basket_hands.png"), BW, BH, b.buf)
    c = build_child_hands()
    write_png(os.path.join(ART, "prop_child_hands.png"), CW, CH, c.buf)


if __name__ == "__main__":
    main()
