#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""「给太阳选词」关卡的漫画分镜占位美术（零第三方依赖）。

按 1280×720 分镜草图画：左格糖糖捧着 1/4 西瓜，右格天空里一枚还没上色的太阳，
中下部是云朵状的「心里在想」气泡，选完之后天空浮出一块粗黑边的话框。

产出（assets/art/）：
    prop_tangtang_watermelon.png   420×480  糖糖半身 + 三角形西瓜（线稿，透明底）
    prop_sun_outline.png           320×320  无颜色太阳：只有圆环与光芒弧
    ui_comic_split.png            1280×720 分格白沟 + 两条竖笔（盖在全局画框上，把画幅切成两格）
    ui_thought_bubble.png          720×280  云朵思考气泡 + 左侧三个小圆点
    ui_sky_speech.png              700×250  粗黑边天空话框（右下带小尾巴）

用法：
    python3 tools/gen_sun_scene.py

只保证位置、形状、大小，不追求具体美术；换正式素材时同名同尺寸覆盖即可。
"""

import math
import os
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "assets", "art")

INK = (38, 36, 33)
PAPER = (253, 252, 249)


def _clamp(v):
    return 0.0 if v < 0.0 else (1.0 if v > 1.0 else v)


class Sheet:
    """一块 RGBA 画布。所有绘制都是 alpha 合成，线宽用『到路径的距离』算，
    边缘留 1px 羽化，所以不需要超采样也不会有锯齿台阶。"""

    def __init__(self, w, h):
        self.w, self.h = w, h
        self.buf = bytearray(w * h * 4)

    def put(self, x, y, col, a):
        a = _clamp(a)
        if a <= 0.0 or x < 0 or y < 0 or x >= self.w or y >= self.h:
            return
        i = (y * self.w + x) * 4
        old = self.buf[i + 3] / 255.0
        na = a + old * (1.0 - a)
        if na <= 0.0:
            return
        for k in range(3):
            self.buf[i + k] = int((col[k] * a + self.buf[i + k] * old * (1.0 - a)) / na)
        self.buf[i + 3] = int(na * 255)

    def line(self, a, b, width, col=INK):
        ax, ay = a
        bx, by = b
        x0 = max(0, int(min(ax, bx) - width - 2))
        x1 = min(self.w - 1, int(max(ax, bx) + width + 2))
        y0 = max(0, int(min(ay, by) - width - 2))
        y1 = min(self.h - 1, int(max(ay, by) + width + 2))
        vx, vy = bx - ax, by - ay
        den = vx * vx + vy * vy
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                px, py = x + 0.5, y + 0.5
                wx, wy = px - ax, py - ay
                t = 0.0 if den <= 0 else _clamp((wx * vx + wy * vy) / den)
                d = math.hypot(px - (ax + t * vx), py - (ay + t * vy))
                self.put(x, y, col, 0.5 + (width * 0.5 - d) / 1.2)

    def poly(self, pts, width, col=INK):
        for a, b in zip(pts, pts[1:]):
            self.line(a, b, width, col)

    def ring(self, cx, cy, rx, ry, width, col=INK, a0=None, a1=None, steps=96):
        """椭圆环；给角度就只画一段弧（屏幕坐标，0=右，pi/2=下）。"""
        if a0 is not None:
            pts = []
            for i in range(steps + 1):
                a = a0 + (a1 - a0) * i / float(steps)
                pts.append((cx + rx * math.cos(a), cy + ry * math.sin(a)))
            self.poly(pts, width, col)
            return
        x0 = max(0, int(cx - rx - width - 2))
        x1 = min(self.w - 1, int(cx + rx + width + 2))
        y0 = max(0, int(cy - ry - width - 2))
        y1 = min(self.h - 1, int(cy + ry + width + 2))
        m = min(rx, ry)
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                px, py = x + 0.5 - cx, y + 0.5 - cy
                q = math.hypot(px / rx, py / ry)
                d = abs(q - 1.0) * m
                self.put(x, y, col, 0.5 + (width * 0.5 - d) / 1.2)

    def bezier(self, p0, p1, p2, n=40):
        out = []
        for i in range(n + 1):
            t = i / float(n)
            u = 1.0 - t
            out.append((u * u * p0[0] + 2 * u * t * p1[0] + t * t * p2[0],
                        u * u * p0[1] + 2 * u * t * p1[1] + t * t * p2[1]))
        return out

    def curve(self, p0, p1, p2, width, col=INK):
        self.poly(self.bezier(p0, p1, p2), width, col)

    def sdf_shape(self, sdf, fill, stroke, width, col=INK):
        """按有符号距离场铺纸面 + 描边。描边跨在轮廓上（一半里一半外）。"""
        for y in range(self.h):
            for x in range(self.w):
                d = sdf(x + 0.5, y + 0.5)
                a_fill = _clamp(0.5 - d)
                a_line = _clamp(0.5 + (width * 0.5 - abs(d)) / 1.2)
                a = max(a_fill, a_line)
                if a <= 0.0:
                    continue
                c = tuple(int(PAPER[k] * (1 - a_line) + col[k] * a_line)
                          for k in range(3))
                self.put(x, y, c, a)

    def dot(self, cx, cy, r, col=INK, width=3.0):
        self.ring(cx, cy, r, r, width, col)


def write_png(path, sheet):
    w, h, buf = sheet.w, sheet.h, sheet.buf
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


# ---------------------------------------------------------------- 分格白沟

## 和全局速写框（tools/gen_sketch_frame.py）同一套纸色 / 墨色 / 颗粒公式：
## 这张图是垫在画框上面的，白沟必须和框外的纸接得上看不出接缝。
FRAME_PAPER = (250, 249, 245)
FRAME_INK = (23, 22, 21)
PENCIL = (118, 115, 109)


def _smooth01(t):
    t = 0.0 if t < 0.0 else (1.0 if t > 1.0 else t)
    return t * t * (3.0 - 2.0 * t)


def _stamp(cv, cx, cy, col, r, a=1.0):
    """一枚带 1px 羽化的圆点；连续盖点 = 一条有压感变化的钢笔线。"""
    lo_x, hi_x = int(cx - r - 1.5), int(cx + r + 1.5)
    lo_y, hi_y = int(cy - r - 1.5), int(cy + r + 1.5)
    for y in range(lo_y, hi_y + 1):
        for x in range(lo_x, hi_x + 1):
            d = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
            cov = _smooth01(r + 0.65 - d)
            if cov > 0.0:
                cv.put(x, y, col, cov * a)


def _pen_radius(u, seed):
    """线宽忽粗忽细；起笔收笔压得重一点。参数与 gen_sketch_frame 一致。"""
    r = (3.30
         + 1.40 * math.sin(TAU * 2.3 * u + seed)
         + 0.65 * math.sin(TAU * 7.9 * u + seed * 1.4)
         + 0.35 * math.sin(TAU * 17.0 * u + seed * 2.2))
    r += 1.10 * math.exp(-((u / 0.035) ** 2))
    r += 0.85 * math.exp(-(((1.0 - u) / 0.04) ** 2))
    thin = _smooth01((math.sin(TAU * 4.1 * u + seed * 2.3) - 0.55) / 0.40)
    r *= 1.0 - 0.38 * thin
    return max(1.7, min(5.5, r))


def _split_left(y):
    return 2.0 * math.sin(y * 0.013 + 0.6) + 0.9 * math.sin(y * 0.041 + 2.1) \
        + 0.45 * math.sin(y * 0.093 + 1.3)


def _split_right(y):
    return 2.1 * math.sin(y * 0.011 + 3.4) + 0.8 * math.sin(y * 0.047 + 1.2) \
        + 0.45 * math.sin(y * 0.089 + 0.5)


def build_comic_split():
    """把整幅画切成「左人像格 / 右天空格」的白沟，压在全局速写框上面。

    只做三件事（其余像素全透明）：
      1. 两条竖笔之间铺纸白 —— 白沟一路顶到画面上下边，把全局画框的上、下两道横笔切断，
         于是左右各自成一格完整的框，而不是「一张大框中间贴了根白条」；
      2. 沿白沟两侧各画一条手绘竖笔（和画框同款抖动、粗细变化）；
      3. 上下四个交接处留几粒墨点 / 回收的小尾巴，像画框四角那样。
    纸白只在两条竖笔的中心线之间，竖笔自己压住边界 —— 不会出现一道笔直的纸边。
    """
    w, h = 1280, 720
    cv = Sheet(w, h)
    x0, x1 = 438.0, 470.0      # 两条竖笔的中心线（原来那张 48px 分格线就落在这里）
    top, bottom = 8, h - 8     # 竖笔上下各冲出横框十几像素

    # 1) 白沟：逐行按两条中心线铺纸，带和画框一样的颗粒
    for row in range(h):
        y = row + 0.5
        xl, xr = x0 + _split_left(y), x1 + _split_right(y)
        for x in range(int(xl) - 1, int(xr) + 2):
            grain = ((x * 73 + row * 151 + (x * row) % 19) % 7) - 3
            a = _clamp(min(x + 0.5 - xl, xr - (x + 0.5)) + 0.5)
            if a > 0.0:
                cv.put(x, row, (FRAME_PAPER[0] + grain,
                                FRAME_PAPER[1] + grain,
                                FRAME_PAPER[2] + grain), a)

    # 2) 两条竖笔
    span = float(bottom - top)
    for base, fn, seed in ((x0, _split_left, 0.73), (x1, _split_right, 2.13)):
        for row in range(top, bottom):
            y = row + 0.5
            u = (y - top) / span
            r = _pen_radius(u, seed)
            # 上下两端收笔：不收的话竖笔在画幅边上是被剪断的方口
            tip = _smooth01(min(u, 1.0 - u) / 0.018)
            _stamp(cv, base + fn(y), y, FRAME_INK,
                   max(0.45, r * (0.28 + 0.72 * tip)), 0.97)

    # 3) 白沟里几道铅笔起稿线（贴着竖笔内侧，短短一段就淡掉）
    for fn, sign in ((_split_left, 1.0), (_split_right, -1.0)):
        for a0, ln in ((0.06, 0.10), (0.42, 0.08), (0.74, 0.12)):
            steps = 26
            for s in range(steps + 1):
                u = a0 + ln * s / float(steps)
                y = top + (bottom - top) * u
                x = (x0 if sign > 0 else x1) + fn(y) + sign * (5.4 + 0.5 * math.sin(s * 0.6))
                fade = _smooth01(s / 3.0) * _smooth01((steps - s) / 3.0)
                _stamp(cv, x, y, PENCIL, 0.9, 0.34 * fade)

    # 4) 横竖四个交接点：几粒墨 + 一笔回收的小尾巴
    for jx in (x0, x1):
        for jy in (26.0, 694.0):
            for i in range(4):
                _stamp(cv, jx + math.sin(i * 2.7) * 6.0,
                       jy + math.cos(i * 1.9) * 6.0,
                       FRAME_INK, 0.55 + 0.35 * (i % 2), 0.34)
            ang = 0.9 if jx < 640 else math.pi - 0.9
            for s in range(7):
                k = s / 6.0
                _stamp(cv, jx + math.cos(ang) * 9.0 * k,
                       jy + math.sin(ang) * 5.0 * k,
                       FRAME_INK, 0.7, 0.30 * math.sin(math.pi * k))
    return cv


# ---------------------------------------------------------------- 无颜色太阳

def build_sun_outline():
    """「还没上色」的太阳：白心 + 一圈圆环 + 八道外弧光芒。

    背景 bg_sky_grass.png 自带一枚亮白的太阳（中心约 960,100），若不铺白心，
    开局看起来就已经是个有颜色的太阳了。白心同时把背景那枚盖掉，
    选词后彩色太阳（比白心略大）再盖上来，就成草图 2 那块涂红的样子。
    """
    cv = Sheet(320, 320)
    cx, cy = 160.0, 160.0
    for y in range(320):
        for x in range(320):
            d = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
            cv.put(x, y, PAPER, 0.5 + (99.0 - d) / 1.2)
    cv.ring(cx, cy, 100.0, 100.0, 6.0)
    for i in range(8):
        a = TAU * i / 8.0 + 0.14
        cv.ring(cx, cy, 128.0, 128.0, 5.0,
                a0=a - 0.20, a1=a + 0.20, steps=14)
    # 草图上方那两道大括弧，补一点手绘味
    cv.ring(cx, cy, 150.0, 150.0, 4.5,
            a0=math.pi * 1.18, a1=math.pi * 1.42, steps=20)
    cv.ring(cx, cy, 150.0, 150.0, 4.5,
            a0=math.pi * 1.78, a1=math.pi * 1.96, steps=20)
    return cv


TAU = math.pi * 2.0


# ---------------------------------------------------------------- 糖糖捧西瓜

def build_tangtang():
    """左格半身像：短发、闭眼微笑、双手捧一块 1/4 西瓜。纯线稿占位。"""
    cv = Sheet(420, 480)
    # 头发外轮廓：从左侧经头顶绕到右侧
    cv.ring(210.0, 220.0, 140.0, 168.0, 5.0,
            a0=math.pi * 1.02, a1=math.pi * 1.98, steps=80)
    # 发丝：一缕斜刘海 + 两道内弧
    cv.curve((252.0, 62.0), (214.0, 96.0), (176.0, 176.0), 3.6)
    cv.ring(206.0, 218.0, 108.0, 140.0, 3.2,
            a0=math.pi * 1.18, a1=math.pi * 1.56, steps=36)
    cv.ring(216.0, 222.0, 92.0, 126.0, 3.0,
            a0=math.pi * 1.64, a1=math.pi * 1.88, steps=32)
    # 脸：下半圈 + 两侧
    cv.ring(210.0, 205.0, 92.0, 102.0, 4.6,
            a0=0.0, a1=math.pi, steps=80)
    cv.line((118.0, 205.0), (110.0, 240.0), 4.4)
    cv.line((302.0, 205.0), (310.0, 240.0), 4.4)
    # 闭着的眼 + 笑
    cv.curve((142.0, 212.0), (166.0, 198.0), (190.0, 214.0), 4.2)
    cv.curve((232.0, 212.0), (256.0, 198.0), (278.0, 210.0), 4.2)
    cv.curve((184.0, 262.0), (210.0, 280.0), (238.0, 260.0), 4.0)
    # 脖子
    cv.line((192.0, 304.0), (192.0, 328.0), 4.2)
    cv.line((228.0, 304.0), (228.0, 328.0), 4.2)
    # 肩膀与身体：从脖子往两侧铺开，到画幅下沿
    cv.curve((192.0, 328.0), (108.0, 326.0), (54.0, 462.0), 5.0)
    cv.curve((228.0, 328.0), (312.0, 326.0), (366.0, 462.0), 5.0)
    cv.line((54.0, 462.0), (54.0, 478.0), 4.4)
    cv.line((366.0, 462.0), (366.0, 478.0), 4.4)
    # 手臂：从两侧往中间捧（走西瓜外侧，别穿过瓜）
    cv.curve((86.0, 372.0), (92.0, 424.0), (132.0, 442.0), 4.6)
    cv.curve((334.0, 372.0), (328.0, 424.0), (288.0, 442.0), 4.6)
    # 1/4 西瓜：尖朝上（在下巴之下）、弧皮在下的三角楔块
    cv.poly([(210.0, 352.0), (132.0, 458.0)], 5.0)
    cv.poly([(210.0, 352.0), (288.0, 458.0)], 5.0)
    cv.curve((132.0, 458.0), (210.0, 482.0), (288.0, 458.0), 5.0)
    cv.curve((144.0, 446.0), (210.0, 468.0), (276.0, 446.0), 3.0)
    # 籽
    for sx, sy in [(204.0, 392.0), (224.0, 408.0), (196.0, 424.0), (236.0, 432.0)]:
        cv.dot(sx, sy, 3.6, width=2.0)
    # 手指：搭在瓜两侧
    for k in range(3):
        cv.curve((138.0 + k * 11.0, 436.0), (146.0 + k * 11.0, 452.0),
                 (156.0 + k * 11.0, 446.0), 3.4)
        cv.curve((282.0 - k * 11.0, 436.0), (274.0 - k * 11.0, 452.0),
                 (264.0 - k * 11.0, 446.0), 3.4)
    return cv


# ---------------------------------------------------------------- 思考气泡

def _wobble_rect(cx, cy, hx, hy, r, wob):
    def sdf(x, y):
        # 上下边加一点低频起伏，左右边也来一点 —— 像手画的云朵
        hy2 = hy + wob * (0.55 * math.sin(x * 0.029 + 1.1)
                          + 0.30 * math.sin(x * 0.071 + 0.3))
        hx2 = hx + wob * (0.45 * math.sin(y * 0.043 + 2.0)
                          + 0.22 * math.sin(y * 0.095 + 0.7))
        qx = abs(x - cx) - (hx2 - r)
        qy = abs(y - cy) - (hy2 - r)
        ox, oy = max(qx, 0.0), max(qy, 0.0)
        return math.hypot(ox, oy) + min(max(qx, qy), 0.0) - r
    return sdf


def build_thought_bubble():
    """主气泡 + 左侧由小到大的三个思考圆点。作为填词交互的 paper_texture。"""
    cv = Sheet(720, 280)
    # 右边留 20px 余量，波浪起伏不会把描边顶到画布外被裁掉
    cv.sdf_shape(_wobble_rect(396.0, 140.0, 296.0, 124.0, 52.0, 9.0),
                 PAPER, INK, 6.0)
    # 三个圆点：从人物那边飘过来
    cv.dot(20.0, 128.0, 7.0, width=3.6)
    cv.dot(48.0, 152.0, 10.0, width=4.0)
    cv.dot(78.0, 176.0, 13.0, width=4.4)
    return cv


# ---------------------------------------------------------------- 天空话框

def build_sky_speech():
    """图 3 顶部那块粗黑边的话框，右下角带一小截往下弯的尾巴。"""
    cv = Sheet(700, 250)
    cv.sdf_shape(_wobble_rect(350.0, 112.0, 328.0, 94.0, 44.0, 5.0),
                 PAPER, INK, 10.0)
    # 尾巴：从右下框边弯出去再回勾
    cv.curve((628.0, 194.0), (674.0, 206.0), (686.0, 238.0), 9.0)
    cv.curve((686.0, 238.0), (652.0, 228.0), (612.0, 202.0), 8.0)
    return cv


def main():
    os.makedirs(ART, exist_ok=True)
    write_png(os.path.join(ART, "ui_comic_split.png"), build_comic_split())
    write_png(os.path.join(ART, "prop_sun_outline.png"), build_sun_outline())
    write_png(os.path.join(ART, "prop_tangtang_watermelon.png"), build_tangtang())
    write_png(os.path.join(ART, "ui_thought_bubble.png"), build_thought_bubble())
    write_png(os.path.join(ART, "ui_sky_speech.png"), build_sky_speech())


if __name__ == "__main__":
    main()
