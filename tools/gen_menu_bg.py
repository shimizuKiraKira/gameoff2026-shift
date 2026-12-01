#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《甜梦》主菜单占位背景生成器（零第三方依赖）。

为什么单独一个脚本：主菜单背景要求「纯白底 + 微弱虚化的云团底纹，低对比度」，
是一张完整图片而不是运行时渐变，这样换正式美术时同名覆盖即可。
与 tools/gen_stage_assets.py 一样只用标准库（zlib / struct / math）。

思路：先在 1/4 分辨率上网格算云团密度（椭圆软边叠加 + 边缘向白收），
再双线性放大到 1280×720 —— 放大本身就是那层「虚化」。

产出：
    assets/art/menu/bg_menu_clouds.png   主菜单背景占位图（1280×720）

用法：
    python3 tools/gen_menu_bg.py

换正式美术时保持文件名与画布尺寸覆盖即可，场景 / 数据 / 逻辑都不用动。
"""

import math
import os
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "assets", "art", "menu")
OUT_PATH = os.path.join(OUT_DIR, "bg_menu_clouds.png")

W, H = 1280, 720          # 成品画布（与基准分辨率一致）
GW, GH = 320, 180         # 云团密度网格（1/4 边长）

# 云团云影颜色：越密越往这里压。淡蓝灰、低对比（距纯白最远只有 ~7%）。
CLOUD = (236, 240, 246)
BASE = (255, 255, 255)

# 云团（低分辨率网格坐标）：cx, cy, rx, ry, strength
BLOBS = [
    (78, 58, 74, 20, 0.95),
    (168, 38, 92, 22, 0.80),
    (258, 66, 78, 20, 0.70),
    (56, 104, 96, 24, 0.90),
    (206, 118, 92, 24, 0.72),
    (300, 100, 64, 18, 0.78),
    (140, 152, 104, 26, 0.62),
    (28, 148, 58, 17, 0.66),
    (272, 162, 76, 20, 0.55),
    (120, 90, 46, 13, 0.45),
    (232, 44, 44, 12, 0.40),
]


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
           + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
           + chunk(b"IEND", b""))
    with open(path, "wb") as f:
        f.write(png)
    print("  art  ->", os.path.relpath(path, ROOT))


# ------------------------------------------------------------------ 云密度

def _smooth(t):
    """0..1 的平滑过渡（smoothstep），让云缘没有硬边。"""
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def density_at(x, y):
    """一团一团软椭圆叠加，越叠越浓但封顶；边缘整体向白收（画面往中间轻轻拢）。"""
    d = 0.0
    for cx, cy, rx, ry, s in BLOBS:
        dx = (x - cx) / rx
        dy = (y - cy) / ry
        r2 = dx * dx + dy * dy
        if r2 < 1.6:
            d += s * (1.0 - _smooth(math.sqrt(r2) * 0.85)) ** 1.5
    d = min(1.0, d)
    # 边缘留白：上下左右 ~18% 内把云影淡出去，保证四角是干净的白
    fx = _smooth(min(x, GW - x) / (GW * 0.18))
    fy = _smooth(min(y, GH - y) / (GH * 0.18))
    return d * fx * fy


def build():
    grid = [[density_at(x, y) for x in range(GW)] for y in range(GH)]

    buf = bytearray(W * H * 4)
    sx, sy = GW / W, GH / H
    for Y in range(H):
        gy = (Y + 0.5) * sy - 0.5
        y0 = max(0, min(GH - 1, int(math.floor(gy))))
        y1 = min(GH - 1, y0 + 1)
        fy = gy - y0
        row = Y * W * 4
        for X in range(W):
            gx = (X + 0.5) * sx - 0.5
            x0 = max(0, min(GW - 1, int(math.floor(gx))))
            x1 = min(GW - 1, x0 + 1)
            fx = gx - x0
            d = (grid[y0][x0] * (1 - fx) * (1 - fy)
                 + grid[y0][x1] * fx * (1 - fy)
                 + grid[y1][x0] * (1 - fx) * fy
                 + grid[y1][x1] * fx * fy)
            i = row + X * 4
            buf[i] = int(BASE[0] + (CLOUD[0] - BASE[0]) * d)
            buf[i + 1] = int(BASE[1] + (CLOUD[1] - BASE[1]) * d)
            buf[i + 2] = int(BASE[2] + (CLOUD[2] - BASE[2]) * d)
            buf[i + 3] = 255

    os.makedirs(OUT_DIR, exist_ok=True)
    write_png(OUT_PATH, W, H, buf)


if __name__ == "__main__":
    build()
