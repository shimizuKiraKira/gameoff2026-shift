#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《甜梦》对话框（气泡）的占位美术（零第三方依赖）。

样式参照《纸房子》：白底、粗黑的手绘感边框、略微不规则的圆角。
形状与位置按分镜草图：竖长的一条，摆在画面右侧。

产出（assets/art/）：
    ui_dialogue_bubble.png   248×406  对话气泡底
    ui_dialogue_tag.png      104×46   说话人名牌底
    ui_dialogue_next.png      56×56   右下角「小勾」（人物对话框才有）

用法：
    python3 tools/gen_dialogue_ui.py

换正式美术时同名同尺寸覆盖即可，脚本 / 场景都不用动。
"""

import math
import os
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "assets", "art")

INK = (32, 30, 28)
PAPER = (253, 252, 249)


def sd_round_rect(px, py, hx, hy, r):
    qx = abs(px) - hx + r
    qy = abs(py) - hy + r
    return math.hypot(max(qx, 0.0), max(qy, 0.0)) + min(max(qx, qy), 0.0) - r


def build(w, h, thickness, radius, wobble, phase):
    buf = bytearray(w * h * 4)
    hx, hy = w * 0.5 - thickness - 1.0, h * 0.5 - thickness - 1.0
    cx, cy = w * 0.5, h * 0.5

    for y in range(h):
        for x in range(w):
            px, py = x + 0.5 - cx, y + 0.5 - cy
            d = sd_round_rect(px, py, hx, hy, radius)

            # 纸面
            a_fill = min(1.0, max(0.0, 0.5 - d))

            # 边框：沿轮廓的抖动，像手画的线。线跨在轮廓线上（一半在里一半在外），
            # 所以覆盖率取两者较大值，不能只画「线以内」那一半。
            ang = math.atan2(py, px)
            edge = thickness * 0.5 + math.sin(ang * 3.0 + phase) * wobble \
                + math.sin(ang * 7.0 + phase * 1.7) * wobble * 0.35
            a_line = min(1.0, max(0.0, 0.5 - (abs(d) - edge)))

            a = max(a_fill, a_line)
            if a <= 0.0:
                continue

            r = PAPER[0] * (1 - a_line) + INK[0] * a_line
            g = PAPER[1] * (1 - a_line) + INK[1] * a_line
            b = PAPER[2] * (1 - a_line) + INK[2] * a_line
            i = (y * w + x) * 4
            buf[i] = int(r)
            buf[i + 1] = int(g)
            buf[i + 2] = int(b)
            buf[i + 3] = int(255 * a)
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
    print("  art  ->", os.path.relpath(path, ROOT))


def _seg_dist(px, py, ax, ay, bx, by):
    vx, vy = bx - ax, by - ay
    wx, wy = px - ax, py - ay
    denom = vx * vx + vy * vy
    t = 0.0 if denom <= 0.0 else max(0.0, min(1.0, (wx * vx + wy * vy) / denom))
    return math.hypot(px - (ax + t * vx), py - (ay + t * vy))


def _bezier(p0, p1, p2, n=44):
    out = []
    for i in range(n + 1):
        t = i / float(n)
        u = 1.0 - t
        out.append((u * u * p0[0] + 2 * u * t * p1[0] + t * t * p2[0],
                    u * u * p0[1] + 2 * u * t * p1[1] + t * t * p2[1]))
    return out


def _sign(p, a, b):
    return (p[0] - b[0]) * (a[1] - b[1]) - (a[0] - b[0]) * (p[1] - b[1])


def _tri_has(px, py, a, b, c):
    p = (px, py)
    d1, d2, d3 = _sign(p, a, b), _sign(p, b, c), _sign(p, c, a)
    neg = d1 < 0 or d2 < 0 or d3 < 0
    pos = d1 > 0 or d2 > 0 or d3 > 0
    return not (neg and pos)


def build_next(w, h, stroke=5.2):
    """右下角那个小勾：从气泡右边框向右弯出一段弧，末端回勾成一个小尖。

    草图里它贴在框的右侧偏下、有一半伸到框外，像漫画对话框的「点这里继续」。
    单独一张图是为了不改动气泡九宫格贴图，也能单独换正式美术。
    """
    buf = bytearray(w * h * 4)
    path = _bezier((6.0, 7.0), (37.0, 1.0), (40.0, 28.0))
    path += _bezier((40.0, 28.0), (39.0, 40.0), (25.0, 33.0))[1:]
    tip = ((25.0, 30.0), (14.0, 38.0), (27.0, 43.0))   # 末端回勾的笔锋
    for y in range(h):
        for x in range(w):
            px, py = x + 0.5, y + 0.5
            d = min(_seg_dist(px, py, a[0], a[1], b[0], b[1])
                    for a, b in zip(path, path[1:]))
            a_line = min(1.0, max(0.0, 0.5 + (stroke * 0.5 - d) / 1.1))
            if _tri_has(px, py, *tip):
                a_line = 1.0
            if a_line <= 0.0:
                continue
            i = (y * w + x) * 4
            buf[i] = INK[0]
            buf[i + 1] = INK[1]
            buf[i + 2] = INK[2]
            buf[i + 3] = int(255 * a_line)
    return buf


def main():
    os.makedirs(ART, exist_ok=True)
    bw, bh = 248, 406
    write_png(os.path.join(ART, "ui_dialogue_bubble.png"), bw, bh,
              build(bw, bh, 7.0, 20.0, 1.25, 0.6))
    tw, th = 104, 46
    write_png(os.path.join(ART, "ui_dialogue_tag.png"), tw, th,
              build(tw, th, 5.0, 10.0, 0.7, 2.1))
    nw, nh = 56, 56
    write_png(os.path.join(ART, "ui_dialogue_next.png"), nw, nh,
              build_next(nw, nh))
    # 横版：给「糖糖」在人物头顶上方用 —— 那里只有一格宽、两三百像素高，
    # 竖版 248×406 放不下。描边、圆角、抖动手感与竖版同一套参数，只换比例。
    ww, wh = 320, 160
    write_png(os.path.join(ART, "ui_dialogue_bubble_wide.png"), ww, wh,
              build(ww, wh, 7.0, 20.0, 1.25, 1.9))
    # 立绘那一格（对话时摆在气泡左边）：白纸卡片 + 同一支笔描的粗边。
    # 半身像（ui_nana_face.png）叠在它上面，四周留出一圈白，像贴了张相片。
    pw, ph = 240, 240
    write_png(os.path.join(ART, "ui_dialogue_portrait.png"), pw, ph,
              build(pw, ph, 6.0, 16.0, 1.0, 3.3))


if __name__ == "__main__":
    main()
