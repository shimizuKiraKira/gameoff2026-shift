#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《甜梦》主界面占位美术生成器（零第三方依赖）。

这一版主界面还没有正式美术，所以先用「纯白底 + 大号汉字数字」占位。
按需求，一二三必须是**三张独立存在的图片**，不能在引擎里用 Label 写字 ——
所以这里直接把「一 / 二 / 三」的横画画成图。三个字恰好都只由横画组成，
不需要字体文件，标准库就够（zlib / struct / math）。

产出（全部落在 assets/art/menu/）：
    bg_menu_run_1.png        初见（第一周目通关前）
    bg_menu_run_2.png        待入二周目
    bg_menu_run_3.png        二周目已结束
    ui_item_frame.png        菜单条目外框（2px，九宫格 12px 边距）
    ui_item_frame_primary.png 同上，3px —— 「开始」那一条用粗线

用法：
    python3 tools/gen_menu_ui.py

换正式美术时同名同尺寸覆盖即可，场景 / 数据 / 代码都不用动。
"""

import math
import os
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "assets", "art", "menu")

W, H = 1280, 720
BG = (255, 255, 255)
INK = (214, 210, 202)      # 数字：暖灰，像纸上的水印，不跟菜单字抢

# 每个数字由若干横画组成： (相对中心的 y 偏移, 笔长)
# 摆在左侧留白里（菜单列从 x=430 开始），所以写大一点也不会压到按钮。
STROKES = {
    1: [(0.0, 330.0)],
    2: [(-76.0, 300.0), (76.0, 340.0)],
    3: [(-82.0, 308.0), (0.0, 282.0), (82.0, 344.0)],
}
CENTER = (250.0, 420.0)
THICK = 54.0               # 笔粗
FEATHER = 1.6              # 边缘羽化（像素）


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


def _smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


# ------------------------------------------------------------------ 汉字数字

def _stroke_half_height(dx, length):
    """给定到笔画中心的横向距离，返回这一点的半高。

    用 6 次超椭圆收两端：中段几乎平直，靠近笔尖才迅速收圆，
    看起来像一笔压下去的横，而不是两头尖的菱形。
    """
    half = THICK * 0.5
    u = min(1.0, abs(dx) / (length * 0.5))
    k = (1.0 - u ** 6.0) ** (1.0 / 6.0)
    return half * k


def build_background(count):
    buf = bytearray(W * H * 4)
    for i in range(0, len(buf), 4):
        buf[i] = BG[0]
        buf[i + 1] = BG[1]
        buf[i + 2] = BG[2]
        buf[i + 3] = 255

    cx, cy = CENTER
    for dy, length in STROKES[count]:
        top = int(math.floor(cy + dy - THICK))
        bottom = int(math.ceil(cy + dy + THICK))
        left = int(math.floor(cx - length * 0.5 - 2))
        right = int(math.ceil(cx + length * 0.5 + 2))
        for y in range(max(0, top), min(H, bottom)):
            py = y + 0.5 - (cy + dy)
            for x in range(max(0, left), min(W, right)):
                px = x + 0.5 - cx
                half = _stroke_half_height(px, length)
                if half <= 0.0:
                    continue
                # 到笔画上下边缘的距离 -> 羽化
                a = _smooth((half - abs(py)) / FEATHER + 0.5)
                if a <= 0.0:
                    continue
                i = (y * W + x) * 4
                buf[i] = int(BG[0] + (INK[0] - BG[0]) * a)
                buf[i + 1] = int(BG[1] + (INK[1] - BG[1]) * a)
                buf[i + 2] = int(BG[2] + (INK[2] - BG[2]) * a)
    return buf


# ------------------------------------------------------------------ 九宫格框

FRAME = 64
FRAME_RADIUS = 6.0
FRAME_INSET = 3.0          # 描边有一半在外侧，留够才不会贴边被裁
FRAME_INK = (96, 90, 84)
FRAME_FILL_ALPHA = 0.88    # 框内的半透明白：把背后的数字压下去，字才读得清
FRAME_EDGE_ALPHA = 1.0


def _sd_round_rect(px, py, hx, hy, r):
    qx = abs(px) - (hx - r)
    qy = abs(py) - (hy - r)
    ox = max(qx, 0.0)
    oy = max(qy, 0.0)
    return math.hypot(ox, oy) + min(max(qx, qy), 0.0) - r


def build_frame(stroke):
    """圆角矩形：半透明白底 + 一圈描边。

    描边以路径为中轴，一半在路径外侧 —— 不能再用「在框内」去裁它，
    否则外半边会被吃掉，2px 的线看起来只剩 1px。
    """
    buf = bytearray(FRAME * FRAME * 4)
    half = FRAME * 0.5 - FRAME_INSET
    for y in range(FRAME):
        for x in range(FRAME):
            px = x + 0.5 - FRAME * 0.5
            py = y + 0.5 - FRAME * 0.5
            sd = _sd_round_rect(px, py, half, half, FRAME_RADIUS)
            fill = _smooth(-sd / 1.2 + 0.5) * FRAME_FILL_ALPHA
            edge = _smooth((stroke * 0.5 - abs(sd)) / 1.2 + 0.5)
            a = max(fill, edge * FRAME_EDGE_ALPHA)
            if a <= 0.0:
                continue
            col = tuple(int(255 * (1 - edge) + c * edge) for c in FRAME_INK)
            i = (y * FRAME + x) * 4
            buf[i] = col[0]
            buf[i + 1] = col[1]
            buf[i + 2] = col[2]
            buf[i + 3] = int(255 * a)
    return buf


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    for n in (1, 2, 3):
        write_png(os.path.join(OUT_DIR, "bg_menu_run_%d.png" % n),
                  W, H, build_background(n))
    write_png(os.path.join(OUT_DIR, "ui_item_frame.png"),
              FRAME, FRAME, build_frame(2.2))
    write_png(os.path.join(OUT_DIR, "ui_item_frame_primary.png"),
              FRAME, FRAME, build_frame(4.6))


if __name__ == "__main__":
    main()
