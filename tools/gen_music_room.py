#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《甜梦》第一关「八音盒」的房间占位美术（零第三方依赖）。

这一关按参考图重做：空房间 + 一张横贯画面的桌子，八音盒摆在桌子正中；
整个画幅外面再套一圈手绘感的边框。
桌子只有几何与明暗，不画木纹 —— 参考图上也只是几条线，正式美术来了直接
同名同尺寸覆盖 PNG 即可，场景坐标不用动。

产出：
    assets/art/bg_music_room.png     1280×720 房间 + 桌子（不透明）
    assets/art/ui_picture_frame.png  1280×720 画幅边框（透明，压在最上层）

用法：
    python3 tools/gen_music_room.py
"""

import math
import os
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "assets", "art")

W, H = 1280, 720

# 参考图换算到 1280×720 的关键水平线
TABLE_EDGE = 402.0       # 桌面那条上沿
TABLE_BOTTOM = 446.0     # 桌面前沿
APRON_BOTTOM = 512.0     # 桌裙下沿（腿从这里开始）

BG_TOP = (252, 249, 243)
BG_BOTTOM = (246, 240, 229)
TOP_FACE = (238, 226, 207)
TOP_EDGE = (168, 145, 118)
APRON = (226, 211, 189)
APRON_DARK = (196, 178, 153)
LEG_FRONT = (231, 217, 196)
LEG_BACK = (210, 194, 171)
LEG_EDGE = (176, 158, 134)

FRAME_INSET = 20.0
FRAME_INK = (58, 58, 58)
MATTE = (152, 152, 152)      # 画框：中性灰，和画面内的暖白一眼分得开
FRAME_WIDTH = 3.2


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


def _smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def _mix(a, b, k):
    return (a[0] + (b[0] - a[0]) * k,
            a[1] + (b[1] - a[1]) * k,
            a[2] + (b[2] - a[2]) * k)


# ------------------------------------------------------------------ 房间 + 桌子

def _leg_span(cx, top_w, bottom_w, y, y0, y1):
    """一条腿在某个 y 上的左右边界（自上而下略微收细）。"""
    k = (y - y0) / max(1e-6, (y1 - y0))
    half = (top_w * (1.0 - k) + bottom_w * k) * 0.5
    return cx - half, cx + half


LEGS = [
    # (中心 x, 顶宽, 底宽, 颜色, 是否在前排)
    (110.0, 44.0, 34.0, LEG_FRONT, True),
    (1170.0, 44.0, 34.0, LEG_FRONT, True),
    (254.0, 36.0, 28.0, LEG_BACK, False),
    (1026.0, 36.0, 28.0, LEG_BACK, False),
]


def build_room():
    buf = bytearray(W * H * 4)
    for y in range(H):
        base = _mix(BG_TOP, BG_BOTTOM, y / float(H - 1))
        for x in range(W):
            i = (y * W + x) * 4
            buf[i] = int(base[0])
            buf[i + 1] = int(base[1])
            buf[i + 2] = int(base[2])
            buf[i + 3] = 255

    def put(x, y, c, a=1.0):
        if 0 <= x < W and 0 <= y < H and a > 0.0:
            i = (y * W + x) * 4
            buf[i] = int(buf[i] * (1 - a) + c[0] * a)
            buf[i + 1] = int(buf[i + 1] * (1 - a) + c[1] * a)
            buf[i + 2] = int(buf[i + 2] * (1 - a) + c[2] * a)

    # 腿（后排先画，前排压上去）
    for cx, tw, bw, color, front in sorted(LEGS, key=lambda l: not l[4]):
        for y in range(int(APRON_BOTTOM), H):
            x0, x1 = _leg_span(cx, tw, bw, y, APRON_BOTTOM, float(H))
            for x in range(int(math.floor(x0)), int(math.ceil(x1))):
                cov = min(1.0, x1 - x) * min(1.0, x - x0 + 1.0)
                if cov <= 0.0:
                    continue
                k = (x - x0) / max(1e-6, (x1 - x0))
                c = _mix(color, LEG_EDGE, _smooth(max(0.0, (k - 0.72) / 0.28)) * 0.85)
                put(x, y, c, cov)
            # 腿内侧的一点暗边，避免两条腿糊成一块
            if front and y > APRON_BOTTOM + 2:
                put(int(x0) - 1, y, LEG_EDGE, 0.18)

    # 桌裙（前沿）
    for y in range(int(TABLE_BOTTOM), int(APRON_BOTTOM)):
        k = (y - TABLE_BOTTOM) / (APRON_BOTTOM - TABLE_BOTTOM)
        c = _mix(APRON, APRON_DARK, _smooth(k) * 0.55)
        if y < TABLE_BOTTOM + 5:                       # 桌面投在桌裙上的窄影
            c = _mix(c, APRON_DARK, 0.55 - 0.09 * (y - TABLE_BOTTOM))
        for x in range(W):
            put(x, y, c)

    # 桌面
    for y in range(int(TABLE_EDGE), int(TABLE_BOTTOM)):
        k = (y - TABLE_EDGE) / (TABLE_BOTTOM - TABLE_EDGE)
        c = _mix(TOP_FACE, APRON, _smooth(k) * 0.5)
        for x in range(W):
            put(x, y, c)

    # 桌面上沿那条深一点的线（参考图里最重的一笔）
    for y in range(int(TABLE_EDGE) - 2, int(TABLE_EDGE) + 1):
        a = 0.85 if y >= int(TABLE_EDGE) else 0.35
        for x in range(W):
            put(x, y, TOP_EDGE, a)

    return buf


# ------------------------------------------------------------------ 画框

def build_frame():
    """装裱边：框外是不透明的灰色，框内透明。

    不透明是有意的 —— 八音盒开盖时盖子会甩出画面，超出内框的部分要真的被
    「画幅」切掉，而不是浮在边框外面。
    """
    buf = bytearray(W * H * 4)
    x0, y0 = FRAME_INSET, FRAME_INSET
    x1, y1 = W - FRAME_INSET, H - FRAME_INSET

    # 先铺满不透明纸色，再把内框挖空（留 1px 羽化，避免硬锯齿）
    for y in range(H):
        for x in range(W):
            dx = max(x0 - x, x - x1)
            dy = max(y0 - y, y - y1)
            outside = max(dx, dy) + 0.5          # >0 表示落在内框之外
            a = _smooth(outside / 1.4 + 0.5)
            if a <= 0.0:
                continue
            i = (y * W + x) * 4
            buf[i] = MATTE[0]
            buf[i + 1] = MATTE[1]
            buf[i + 2] = MATTE[2]
            buf[i + 3] = int(255 * a)

    def dot(cx, cy):
        r = FRAME_WIDTH * 0.5
        for y in range(int(cy - r - 1), int(cy + r + 2)):
            for x in range(int(cx - r - 1), int(cx + r + 2)):
                d = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
                a = _smooth((r + 0.6 - d) / 1.1)
                if a <= 0.0 or not (0 <= x < W and 0 <= y < H):
                    continue
                a *= 0.86
                i = (y * W + x) * 4
                old = buf[i + 3] / 255.0
                na = a + old * (1 - a)
                if na <= 0.0:
                    continue
                buf[i] = int((FRAME_INK[0] * a + buf[i] * old * (1 - a)) / na)
                buf[i + 1] = int((FRAME_INK[1] * a + buf[i + 1] * old * (1 - a)) / na)
                buf[i + 2] = int((FRAME_INK[2] * a + buf[i + 2] * old * (1 - a)) / na)
                buf[i + 3] = int(na * 255)

    def wire(ax, ay, bx, by, wobble_axis, amp, phase):
        steps = int(max(abs(bx - ax), abs(by - ay)) * 1.6)
        for s in range(steps + 1):
            t = s / float(max(1, steps))
            x = ax + (bx - ax) * t
            y = ay + (by - ay) * t
            off = math.sin(t * math.pi * 2.6 + phase) * amp \
                + math.sin(t * math.pi * 7.0 + phase * 1.7) * amp * 0.35
            if wobble_axis == "h":
                y += off
            else:
                x += off
            dot(x, y)

    wire(x0, y0, x1, y0, "h", 1.1, 0.3)
    wire(x1, y1, x0, y1, "h", 1.1, 1.9)
    wire(x0, y1, x0, y0, "v", 1.1, 3.1)
    wire(x1, y0, x1, y1, "v", 1.1, 4.4)
    return buf


def main():
    os.makedirs(ART, exist_ok=True)
    write_png(os.path.join(ART, "bg_music_room.png"), W, H, build_room())
    write_png(os.path.join(ART, "ui_picture_frame.png"), W, H, build_frame())


if __name__ == "__main__":
    main()
