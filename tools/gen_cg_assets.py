#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《甜梦》「风筝飞走」CG 占位素材生成器（零第三方依赖）。

只产出这一段 CG 自己的两张图，落在 assets/art/cg/：
    cg_sky.png    1920×1080  天空板 —— 比 1280×720 的视口大一圈，
                             镜头才有地方推近 / 拉远（拉远时不能看到板外）
    cg_kite.png    420×390  风筝特写 —— 纸面、竹骨、燕形墨画、两条飘带、
                             已经断掉的那截绳子（绳头只画一小节，其余由场景里
                             的 _draw 现画，才能被风吹得动）

为什么不用 s2_kite_flying.png 直接放大：
那张是 140×130 的远景贴图，推成特写会糊成一团。这里是同一只风筝的「近看」，
纸纹、骨节、断口都在这一张里，换正式美术时同名同画布尺寸覆盖即可。

用法：
    python3 tools/gen_cg_assets.py
"""

import math
import os
import random
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CG_DIR = os.path.join(ROOT, "assets", "art", "cg")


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
    """极简 float RGBA 画布（和 gen_stage2_assets.py 同一套，保持零依赖）。"""

    def __init__(self, w, h):
        self.w = w
        self.h = h
        self.px = [0.0] * (w * h * 4)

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

    def fill_rect(self, x0, y0, x1, y1, color, alpha=1.0):
        x0 = max(0, int(x0))
        y0 = max(0, int(y0))
        x1 = min(self.w, int(x1))
        y1 = min(self.h, int(y1))
        for y in range(y0, y1):
            for x in range(x0, x1):
                self.blend(x, y, color, alpha)

    def ellipse(self, cx, cy, rx, ry, color, alpha=1.0, feather=1.6):
        x0 = max(0, int(cx - rx - feather - 2))
        x1 = min(self.w, int(cx + rx + feather + 3))
        y0 = max(0, int(cy - ry - feather - 2))
        y1 = min(self.h, int(cy + ry + feather + 3))
        for y in range(y0, y1):
            dy = (y + 0.5 - cy) / max(ry, 1e-6)
            for x in range(x0, x1):
                dx = (x + 0.5 - cx) / max(rx, 1e-6)
                d = math.sqrt(dx * dx + dy * dy)
                edge = (1.0 - d) * min(rx, ry)
                cov = max(0.0, min(1.0, edge / feather + 0.5))
                if cov > 0.0:
                    self.blend(x, y, color, cov * alpha)

    def capsule(self, x0, y0, x1, y1, r, color, alpha=1.0, feather=1.0):
        d = math.hypot(x1 - x0, y1 - y0)
        steps = max(1, int(d / max(r * 0.6, 1.0)))
        for i in range(steps + 1):
            k = i / float(steps)
            self.ellipse(x0 + (x1 - x0) * k, y0 + (y1 - y0) * k,
                         r, r, color, alpha, feather)

    def poly(self, pts, color, alpha=1.0, feather=1.0, samples=2):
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

    def vignette(self, color, strength=0.35, power=2.4):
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

## 和 gen_stage2_assets.py 里那张公园天空同一组色，只是「抬头往上看」：
## 顶上更蓝一点，越往下越接近原来的地平线暖白 —— 剪到这一段时不会有色差。
SKY_TOP = (0.55, 0.75, 0.92)
SKY_LOW = (0.87, 0.92, 0.88)
WHITE = (1.0, 1.0, 1.0)
PAPER = (0.975, 0.955, 0.90)
PAPER_SHADE = (0.90, 0.87, 0.78)
BAMBOO = (0.80, 0.74, 0.55)
INK = (0.26, 0.23, 0.22)
RED = (0.86, 0.42, 0.34)
PINK = (0.94, 0.55, 0.50)
BLUE = (0.58, 0.72, 0.90)


# --------------------------------------------------------------------- 天空

def soft_cloud(c, cx, cy, rx, ry, alpha, seed):
    """一团很软的云：一块横着摊开的主体 + 顶上三小团。

    全部靠大 feather 的椭圆叠出来（没有高斯模糊可用），
    所以每一层都极淡，叠起来才是「化开的棉絮」而不是一块白斑。
    """
    rnd = random.Random(seed)
    c.ellipse(cx, cy, rx, ry * 0.78, WHITE, alpha * 0.42, ry * 0.95)
    puffs = ((-0.46, -0.18, 0.40, 0.62), (0.02, -0.46, 0.36, 0.70),
             (0.46, -0.12, 0.42, 0.58))
    for ox, oy, pr, ph in puffs:
        c.ellipse(cx + rx * ox + rnd.uniform(-6.0, 6.0),
                  cy + ry * oy + rnd.uniform(-4.0, 4.0),
                  rx * pr, ry * ph, WHITE, alpha * 0.30, ry * 0.85)
    # 底下压一层暖灰，云才有厚度（不然像是贴在屏幕上的白纸）
    c.ellipse(cx, cy + ry * 0.30, rx * 0.86, ry * 0.36,
              (0.86, 0.90, 0.94), alpha * 0.16, ry * 0.8)


def make_cg_sky():
    """风筝飞走时那一片天。

    上深下浅、右上一团暖光（太阳不画实心圆盘：这么高的天上它只是「更亮的
    一片」）、几团很淡的云。板子比视口大，镜头推近拉远都不会露出板边。
    """
    w, h = 1920, 1080
    c = Canvas(w, h)
    for y in range(h):
        k = (y / float(h)) ** 0.86
        col = tuple(SKY_TOP[i] + (SKY_LOW[i] - SKY_TOP[i]) * k for i in range(3))
        c.fill_rect(0, y, w, y + 1, col)

    # 太阳：右上角那一团暖白。
    # 每一层都必须给足 feather —— 默认的 1.6 px 会在浅蓝天上留下一圈看得见的硬边，
    # 那就不像光了，像一块贴在屏幕上的圆斑。
    sun = (1830.0, 172.0)
    for i in range(10):
        k = i / 9.0
        r = 520.0 - 400.0 * k
        c.ellipse(sun[0], sun[1], r, r * 0.92,
                  (1.0, 0.965, 0.86), 0.026 + 0.008 * k, r * 0.62)
    c.ellipse(sun[0], sun[1], 78.0, 76.0, (1.0, 0.985, 0.93), 0.34, 46.0)

    # 云：远的三团淡、近的一团稍实，位置错开，不挡风筝的航线
    soft_cloud(c, 360.0, 300.0, 300.0, 96.0, 0.36, 4101)
    soft_cloud(c, 1080.0, 720.0, 360.0, 110.0, 0.28, 4102)
    soft_cloud(c, 1680.0, 830.0, 280.0, 88.0, 0.24, 4103)
    soft_cloud(c, 700.0, 960.0, 420.0, 104.0, 0.18, 4104)
    soft_cloud(c, 1500.0, 560.0, 260.0, 70.0, 0.15, 4105)

    # 越靠近画面下缘越暖一点：和亭子那张天空的下半段接得上
    for y in range(h - 260, h):
        k = (y - (h - 260)) / 260.0
        c.fill_rect(0, y, w, y + 1, (1.0, 0.97, 0.90), 0.05 * k)

    c.vignette((0.30, 0.36, 0.44), 0.10, 2.6)
    return c


# --------------------------------------------------------------------- 风筝

def make_cg_kite():
    """风筝的近看：白纸、竹骨、墨燕、两条飘带，和一根已经断掉的绳头。

    和 s2_kite_painted / s2_kite_flying 是同一只风筝（同样的菱形轮廓、
    同样的后掠双翼与分叉尾），只是放大到能看清纸纹与断口。
    """
    w, h = 420, 390
    c = Canvas(w, h)
    cx, cy = 210.0, 168.0
    rx, ry = 152.0, 116.0
    outline = [(cx, cy - ry), (cx + rx, cy), (cx, cy + ry), (cx - rx, cy)]

    # 燕尾（两片细长三角，从底尖垂下去）
    tails = [
        [(cx - 5.0, cy + ry * 0.72), (cx - rx * 0.30, cy + ry * 0.90),
         (cx - rx * 0.10, cy + ry * 1.12)],
        [(cx + 5.0, cy + ry * 0.72), (cx + rx * 0.30, cy + ry * 0.90),
         (cx + rx * 0.10, cy + ry * 1.12)],
    ]
    for tail in tails:
        c.poly(tail, (0.955, 0.93, 0.86), 0.92, 1.4)

    # 纸面：中间亮、边缘略沉，像被太阳从后面照透
    c.poly(outline, PAPER, 0.975, 1.6)
    c.poly([(cx, cy - ry * 0.72), (cx + rx * 0.62, cy - ry * 0.05),
            (cx, cy + ry * 0.55), (cx - rx * 0.62, cy - ry * 0.05)],
           (1.0, 0.985, 0.95), 0.30)
    # 四边压一点纸的暗，风一吹才有「薄」
    for i in range(len(outline)):
        a = outline[i]
        b = outline[(i + 1) % len(outline)]
        c.capsule(a[0], a[1], b[0], b[1], 3.0, PAPER_SHADE, 0.55, 3.4)

    # 竹骨：一竖一横，透过纸看得见（很淡，不能抢墨燕）
    c.capsule(cx, cy - ry + 4.0, cx, cy + ry - 2.0, 2.6, BAMBOO, 0.24, 2.6)
    c.capsule(cx - rx + 6.0, cy, cx + rx - 6.0, cy, 2.4, BAMBOO, 0.22, 2.6)
    # 折痕：两道很浅的对角
    c.capsule(cx, cy - ry, cx + rx, cy, 1.2, PAPER_SHADE, 0.16, 1.6)
    c.capsule(cx, cy - ry, cx - rx, cy, 1.2, PAPER_SHADE, 0.16, 1.6)

    # 墨燕：后掠的双翼。
    # 远景那张（s2_kite_flying）的翅尖是伸出纸边的，缩到 140 px 看不出来；
    # 特写里那两只「飞出去的翅膀」就成了错，所以这一张的翅尖压在菱形边上：
    # (0.70 rx, -0.26 ry) 处菱形边界正好是 0.74 rx，收得住。
    c.poly([(cx, cy - ry * 0.10), (cx - rx * 0.70, cy - ry * 0.26),
            (cx - rx * 0.30, cy + ry * 0.14)], INK, 0.86, 1.6)
    c.poly([(cx, cy - ry * 0.10), (cx + rx * 0.70, cy - ry * 0.26),
            (cx + rx * 0.30, cy + ry * 0.14)], INK, 0.86, 1.6)
    # 身体与头
    c.ellipse(cx, cy + ry * 0.04, rx * 0.11, ry * 0.34, INK, 0.92, 1.8)
    c.ellipse(cx, cy - ry * 0.34, rx * 0.10, ry * 0.11, INK, 0.92, 1.6)
    # 分叉的尾
    c.poly([(cx, cy + ry * 0.30), (cx - rx * 0.20, cy + ry * 0.66),
            (cx, cy + ry * 0.54)], INK, 0.80, 1.4)
    c.poly([(cx, cy + ry * 0.30), (cx + rx * 0.20, cy + ry * 0.66),
            (cx, cy + ry * 0.54)], INK, 0.80, 1.4)
    # 眼睛与胸前那一点红
    c.ellipse(cx - rx * 0.045, cy - ry * 0.35, 3.4, 3.4, (0.97, 0.95, 0.88), 0.95, 1.0)
    c.ellipse(cx + rx * 0.045, cy - ry * 0.35, 3.4, 3.4, (0.97, 0.95, 0.88), 0.95, 1.0)
    c.capsule(cx, cy + ry * 0.12, cx, cy + ry * 0.34, 3.0, RED, 0.42, 1.6)

    # 两条飘带：从尾尖垂下去，一条粉一条蓝，末端卷一点
    for side, col in ((-1.0, PINK), (1.0, BLUE)):
        x0 = cx + rx * 0.10 * side
        c.capsule(x0, cy + ry * 0.74, x0 + 16.0 * side, cy + ry * 1.20,
                  3.0, col, 0.90, 1.6)
        c.capsule(x0 + 16.0 * side, cy + ry * 1.20,
                  x0 + 4.0 * side, cy + ry * 1.42, 2.4, col, 0.80, 1.4)

    # 断掉的绳头：只有很短的一截（再往下的那一段由场景每帧现画，才飘得起来）
    knot = (cx + 2.0, cy + ry * 1.02)
    c.ellipse(knot[0], knot[1], 4.6, 4.6, (0.86, 0.82, 0.72), 0.85, 2.0)
    c.capsule(knot[0], knot[1], knot[0] - 10.0, knot[1] + 26.0,
              1.7, (0.88, 0.84, 0.74), 0.80, 1.2)
    # 三根毛边：断口不是剪齐的
    for dx, dy, a in ((-16.0, 34.0, 0.62), (-6.0, 38.0, 0.50), (2.0, 32.0, 0.42)):
        c.capsule(knot[0] - 10.0, knot[1] + 26.0,
                  knot[0] + dx, knot[1] + dy, 0.9, (0.88, 0.84, 0.74), a, 1.0)
    return c


# --------------------------------------------------------------------- main

ART = [
    ("cg_sky", make_cg_sky),
    ("cg_kite", make_cg_kite),
]


def main():
    print("生成风筝飞走 CG 占位素材（零第三方依赖）…")
    for name, fn in ART:
        canvas = fn()
        write_png(os.path.join(CG_DIR, name + ".png"),
                  canvas.w, canvas.h, canvas.to_bytes())
    print("完成：%d 张图" % len(ART))


if __name__ == "__main__":
    main()
