#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《甜梦》八音盒小人的占位美术（零第三方依赖）。

原来的小人只有 56×120，放大到画面上之后每个像素被拉成 2～3 个，
边缘全是锯齿。这里按「放到画面上之后的大小」重画：3 倍分辨率（168×360，
真正有内容的 111×231），运行时按 150 像素高显示，等于略微缩小，不会拉花。

造型照抄旧占位：棕发丸子头 + 圆脸 + 举起的双臂 + 粉色连衣裙 + 细腿。
正式美术来了直接同名同尺寸覆盖 PNG 即可，脚本 / 场景都不用动。

用法：
    python3 tools/gen_dancer_art.py
"""

import math
import os
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "assets", "art")

# 旧占位是 56×120，这里统一放大 3 倍
S = 3
W, H = 56 * S, 120 * S

HAIR = (120, 86, 64)
SKIN = (252, 224, 204)
LEG = (244, 214, 192)
DRESS = (255, 222, 228)

SS = 3            # 每像素 3×3 超采样，边缘自带抗锯齿


# --------------------------------------------------------------------- 形

class Circle:
    def __init__(self, cx, cy, r, color):
        self.cx, self.cy, self.r, self.c = cx * S, cy * S, r * S, color

    def has(self, x, y):
        dx, dy = x - self.cx, y - self.cy
        return dx * dx + dy * dy <= self.r * self.r


class Ellipse:
    def __init__(self, cx, cy, rx, ry, color):
        self.cx, self.cy = cx * S, cy * S
        self.rx, self.ry, self.c = rx * S, ry * S, color

    def has(self, x, y):
        dx = (x - self.cx) / self.rx
        dy = (y - self.cy) / self.ry
        return dx * dx + dy * dy <= 1.0


class Capsule:
    def __init__(self, ax, ay, bx, by, r, color):
        self.ax, self.ay = ax * S, ay * S
        self.bx, self.by = bx * S, by * S
        self.r, self.c = r * S, color

    def has(self, x, y):
        ax, ay, bx, by = self.ax, self.ay, self.bx, self.by
        vx, vy = bx - ax, by - ay
        wx, wy = x - ax, y - ay
        L = vx * vx + vy * vy
        t = 0.0 if L <= 1e-9 else max(0.0, min(1.0, (wx * vx + wy * vy) / L))
        dx, dy = x - (ax + vx * t), y - (ay + vy * t)
        return dx * dx + dy * dy <= self.r * self.r


class Poly:
    def __init__(self, pts, color):
        self.pts = [(px * S, py * S) for px, py in pts]
        self.c = color

    def has(self, x, y):
        inside = False
        pts = self.pts
        n = len(pts)
        j = n - 1
        for i in range(n):
            xi, yi = pts[i]
            xj, yj = pts[j]
            if (yi > y) != (yj > y):
                if x < (xj - xi) * (y - yi) / (yj - yi + 1e-12) + xi:
                    inside = not inside
            j = i
        return inside


def build_shapes():
    """从后往前铺：腿 → 手臂 → 裙子 → 脖子 → 头 → 头发 → 发髻。"""
    return [
        # 腿（略深的肤色）
        Capsule(24.6, 86.0, 23.7, 104.0, 1.5, LEG),
        Capsule(31.4, 86.0, 32.3, 104.0, 1.5, LEG),
        Ellipse(23.4, 105.0, 2.0, 1.6, LEG),
        Ellipse(32.6, 105.0, 2.0, 1.6, LEG),
        # 手臂：从肩膀斜举到头顶两侧
        Capsule(22.6, 59.0, 13.6, 47.6, 1.7, SKIN),
        Capsule(33.4, 59.0, 42.4, 47.6, 1.7, SKIN),
        # 裙子：上窄下宽的梯形 + 圆下摆
        Poly([(21.6, 56.5), (34.4, 56.5), (38.2, 87.0), (17.8, 87.0)], DRESS),
        Ellipse(28.0, 87.0, 10.2, 3.2, DRESS),
        # 脖子
        Capsule(28.0, 55.0, 28.0, 59.0, 2.0, SKIN),
        # 头发：只盖住额头以上的一顶「帽子」，比脸略窄；脸压在它下半截上
        Ellipse(28.0, 43.6, 7.5, 5.9, HAIR),
        Circle(28.0, 51.0, 7.7, SKIN),
        # 发髻：坐在头顶，和头发之间留一小段，才看得出是「扎起来的」
        Circle(28.0, 34.0, 4.7, HAIR),
        Capsule(28.0, 37.4, 28.0, 40.2, 2.4, HAIR),
    ]


def render(shapes):
    buf = bytearray(W * H * 4)
    inv = 1.0 / (SS * SS)
    step = 1.0 / SS
    for y in range(H):
        for x in range(W):
            ar = ag = ab = aa = 0.0
            for sy in range(SS):
                py = y + (sy + 0.5) * step
                for sx in range(SS):
                    px = x + (sx + 0.5) * step
                    col = None
                    for sh in shapes:
                        if sh.has(px, py):
                            col = sh.c
                    if col is not None:
                        ar += col[0]
                        ag += col[1]
                        ab += col[2]
                        aa += 1.0
            if aa <= 0.0:
                continue
            i = (y * W + x) * 4
            buf[i] = int(ar * inv + 0.5)
            buf[i + 1] = int(ag * inv + 0.5)
            buf[i + 2] = int(ab * inv + 0.5)
            buf[i + 3] = int(255 * aa * inv + 0.5)
    return buf


# --------------------------------------------------------------------- PNG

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
    write_png(os.path.join(ART, "prop_dancer.png"), W, H, render(build_shapes()))


if __name__ == "__main__":
    main()
