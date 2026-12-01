#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""「放风筝」关（一周目 memory_07）的漫画分镜占位美术（零第三方依赖）。

按用户给的五张分镜草图摆位置，只保证构图 / 大小 / 笔性，不追求正式美术：
    kc_sky.png          1280×720  纸白偏蓝的天空通底（不透明）
    kc_cloud_a/b.png    460×240   两朵透明底线稿云
    kc_kite_a/b.png     220×220   两只透明底线稿风筝（菱形 + 十字骨 + 短尾）
    kc_panel.png        560×720   可平移的纸白窄格（不透明，四边手绘墨线）
    kc_split.png         48×720   白沟 + 两条手绘竖笔（透明底外）
    kc_hand_kite.png    560×720   手举着风筝的特写（透明底，选词那一拍专用）
    kc_hand_reel.png    560×720   线轴 + 手 + 红色绕圈箭头（透明底，正式放线用）

⚠ kc_hand_kite / kc_hand_reel 是两张独立的画：按「第二关修改案」，右侧先开一格里
   手拿风筝的特写，保持两秒再划到左侧进选词；选词结束后左格才转成正式放线
   （手 + 线轴）。这两拍不许共用同一张贴图。

用法：
    python3 tools/gen_kite_comic.py

⚠ 这是专用脚本，必须在 gen_art.py / gen_stage2_assets.py 之后跑；
   新增 PNG 之后必须重跑 godot --import，否则 ResourceLoader.exists() 为假。
题干气泡复用 assets/art/ui_thought_bubble.png，不在这里生成。
"""

import math
import os

from gen_sun_scene import (
    ART, FRAME_INK, FRAME_PAPER, INK, PAPER, Sheet,
    _clamp, _smooth01, write_png,
)

TAU = math.pi * 2.0
RED = (176, 46, 42)
PAPER_WARM = (250, 249, 245)
SKY_TOP = (238, 246, 250)
CLOUD_FILL = (255, 255, 255)


# ---------------------------------------------------------------- 基础工具

def fill_rect(cv, x0, y0, x1, y1, col, alpha=1.0):
    """整块填色（直接切片，比逐点 put 快两个数量级）。"""
    x0, y0 = max(0, int(x0)), max(0, int(y0))
    x1, y1 = min(cv.w, int(x1)), min(cv.h, int(y1))
    if x1 <= x0 or y1 <= y0:
        return
    a = int(_clamp(alpha) * 255)
    row = bytes(tuple(col) + (a,)) * (x1 - x0)
    stride = cv.w * 4
    for y in range(y0, y1):
        s = y * stride + x0 * 4
        cv.buf[s:s + len(row)] = row


def fill_poly(cv, pts, col, alpha=1.0):
    """扫描线填充闭合多边形。"""
    edges = list(zip(pts, pts[1:] + pts[:1]))
    y0 = max(0, int(min(p[1] for p in pts)))
    y1 = min(cv.h - 1, int(max(p[1] for p in pts)) + 1)
    a = _clamp(alpha)
    stride = cv.w * 4
    pixel = bytes(tuple(col) + (int(a * 255),))
    for y in range(y0, y1 + 1):
        fy = y + 0.5
        xs = []
        for (ax, ay), (bx, by) in edges:
            if (ay <= fy < by) or (by <= fy < ay):
                xs.append(ax + (fy - ay) * (bx - ax) / (by - ay))
        xs.sort()
        for i in range(0, len(xs) - 1, 2):
            x0, x1 = max(0, int(xs[i])), min(cv.w, int(xs[i + 1]) + 1)
            if x1 <= x0:
                continue
            s = y * stride + x0 * 4
            cv.buf[s:s + (x1 - x0) * 4] = pixel * (x1 - x0)


def wobble_line(cv, a, b, width, col=INK, seed=1.7, wobble=2.1):
    """带压感抖动的一笔（和速写画框同一套脾气）。"""
    ax, ay = a
    bx, by = b
    n = max(6, int(math.hypot(bx - ax, by - ay) / 9.0))
    pts = []
    for i in range(n + 1):
        k = i / float(n)
        w = math.sin(k * TAU * 1.3 + seed) * wobble * math.sin(k * math.pi)
        r = 0.55 + 0.45 * math.sin(k * math.pi * 0.5 + seed)
        pts.append((ax + (bx - ax) * k + w, ay + (by - ay) * k + w * 0.35))
    for i, (p, q) in enumerate(zip(pts, pts[1:])):
        cv.line(p, q, width * (0.72 + 0.28 * math.sin(i / float(n) * math.pi)), col)


def arrow_head(cv, tip, angle, size=15.0, col=INK, width=3.6):
    for d in (-0.42, 0.42):
        a = angle + math.pi + d
        cv.line(tip, (tip[0] + math.cos(a) * size, tip[1] + math.sin(a) * size),
                width, col)


# ---------------------------------------------------------------- 天空通底

def build_sky():
    cv = Sheet(1280, 720)
    for y in range(720):
        k = _smooth01(y / 720.0)
        col = tuple(int(SKY_TOP[i] * (1 - k) + PAPER[i] * k) for i in range(3))
        fill_rect(cv, 0, y, 1280, y + 1, col)
    # 轻微纸纹颗粒：不铺满，只在稀疏点上留一点点冷暖差
    for y in range(0, 720, 3):
        for x in range(0, 1280, 3):
            g = ((x * 73 + y * 151 + (x * y) % 17) % 11) - 5
            if abs(g) > 3:
                cv.put(x, y, (245, 246, 244), 0.10)
    write_png(os.path.join(ART, "kc_sky.png"), cv)


# ---------------------------------------------------------------- 线稿云

def cloud_shape(cv, w, h, seed):
    """一串贝塞尔段拼成一朵手绘云，先填淡白再描边。"""
    cx, cy = w * 0.5, h * 0.56
    rx, ry = w * 0.44, h * 0.30
    pts = []
    bumps = 7
    for i in range(bumps + 1):
        a = math.pi + math.pi * i / float(bumps)
        px = cx + math.cos(a) * rx
        py = cy + math.sin(a) * ry * (0.72 + 0.30 * math.sin(seed + i * 1.9))
        pts.append((px, py))
    # 底边：左右各收一个小尾巴，像草图里那朵大云
    pts.append((cx + rx * 0.92, cy + ry * 0.36))
    pts.append((cx + rx * 0.42, cy + ry * 0.52))
    pts.append((cx - rx * 0.34, cy + ry * 0.44))
    pts.append((cx - rx * 0.90, cy + ry * 0.30))
    pts.append(pts[0])
    fill_poly(cv, pts, CLOUD_FILL, 0.58)
    for p, q in zip(pts, pts[1:]):
        wobble_line(cv, p, q, 3.4, INK, seed, 1.7)
    # 云里再补两笔短短的内部弧，别让它像个空泡泡
    cv.curve((cx - rx * 0.65, cy + ry * 0.05),
             (cx - rx * 0.30, cy - ry * 0.20),
             (cx - rx * 0.02, cy + ry * 0.02), 2.2, INK)
    cv.curve((cx + rx * 0.18, cy + ry * 0.20),
             (cx + rx * 0.48, cy - ry * 0.04),
             (cx + rx * 0.78, cy + ry * 0.12), 2.0, INK)


def build_cloud(name, w, h, seed):
    cv = Sheet(w, h)
    cloud_shape(cv, w, h, seed)
    write_png(os.path.join(ART, name), cv)


# ---------------------------------------------------------------- 线稿风筝

def build_kite(name, size, seed):
    cv = Sheet(size, size)
    c = size * 0.5
    rx, ry = size * 0.30, size * 0.34
    diamond = [(c, c - ry), (c + rx, c - ry * 0.10),
               (c + rx * 0.10, c + ry), (c - rx, c - ry * 0.04)]
    fill_poly(cv, diamond, (255, 255, 255), 0.42)
    closed = diamond + [diamond[0]]
    for p, q in zip(closed, closed[1:]):
        wobble_line(cv, p, q, 3.8, INK, seed, 1.9)
    # 十字竹骨
    wobble_line(cv, (c - rx * 0.92, c - ry * 0.02),
                (c + rx * 0.86, c + ry * 0.10), 2.5, INK, seed + 0.6, 1.2)
    wobble_line(cv, (c, c - ry * 0.94), (c, c + ry * 0.96), 2.5, INK, seed + 1.1, 1.2)
    # 草图里那道横贯的粗笔
    wobble_line(cv, (c - rx * 0.62, c - ry * 0.30),
                (c + rx * 0.58, c - ry * 0.14), 4.6, INK, seed + 2.0, 1.4)
    # 尾巴上的两片小三角
    for i, dy in enumerate((0.0, 0.22)):
        ty = c + ry + 8.0 + dy * size
        tri = [(c - 11.0, ty), (c + 11.0, ty + 4.0), (c, ty + 15.0)]
        cv.poly(tri + [tri[0]], 2.4, INK)
    write_png(os.path.join(ART, name), cv)


# ---------------------------------------------------------------- 纸白窄格

def build_panel():
    """560×720 不透明纸白格；四边各一条手绘墨线，平移时自己带框。"""
    w, h = 560, 720
    cv = Sheet(w, h)
    for y in range(h):
        g = ((y * 37) % 7) - 3
        fill_rect(cv, 0, y, w, y + 1,
                  (PAPER_WARM[0] + g, PAPER_WARM[1] + g, PAPER_WARM[2] + g))
    inset = 4.0
    wobble_line(cv, (inset, inset), (w - inset, inset), 3.2, INK, 0.4, 2.2)
    wobble_line(cv, (inset, h - inset), (w - inset, h - inset), 3.2, INK, 1.9, 2.2)
    wobble_line(cv, (inset, inset), (inset, h - inset), 3.2, INK, 2.7, 2.4)
    wobble_line(cv, (w - inset, inset), (w - inset, h - inset), 3.2, INK, 3.5, 2.4)
    write_png(os.path.join(ART, "kc_panel.png"), cv)


def build_split():
    """48×720 白沟：中间铺纸，两侧各一条手绘竖笔；其余透明。"""
    w, h = 48, 720
    cv = Sheet(w, h)
    for y in range(h):
        k = y / float(h)
        dl = 13.0 + math.sin(k * 12.0 + 0.7) * 2.1
        dr = 34.0 + math.sin(k * 10.0 + 2.3) * 2.1
        fill_rect(cv, 8, y, 40, y + 1, FRAME_PAPER)
        cv.line((dl + 1.2, y), (dl + 1.2, y + 1), 3.0, FRAME_INK)
        cv.line((dr - 1.2, y), (dr - 1.2, y + 1), 3.0, FRAME_INK)
    write_png(os.path.join(ART, "kc_split.png"), cv)


# ---------------------------------------------------------------- 手 + 风筝（选词那一拍）

def build_hand_kite():
    """560×720 透明底：右侧新开那格里的「手拿着风筝」特写。

    和 kc_hand_reel.png 完全独立：没有线轴、没有绕圈箭头，只有一只举着
    风筝的手和往上飘出去的线。选词结束后这张会被线轴那张替换掉。
    """
    w, h = 560, 720
    cv = Sheet(w, h)
    cx, cy = 286.0, 326.0
    rx, ry = 122.0, 148.0

    # 菱形纸面 + 十字竹骨 + 草图里那道横贯的粗笔
    diamond = [(cx, cy - ry), (cx + rx, cy - ry * 0.10),
               (cx + rx * 0.10, cy + ry), (cx - rx, cy - ry * 0.04)]
    fill_poly(cv, diamond, (255, 255, 255), 0.55)
    closed = diamond + [diamond[0]]
    for p, q in zip(closed, closed[1:]):
        wobble_line(cv, p, q, 4.2, INK, 5.1, 2.0)
    wobble_line(cv, (cx - rx * 0.92, cy - ry * 0.02),
                (cx + rx * 0.86, cy + ry * 0.10), 2.6, INK, 5.7, 1.2)
    wobble_line(cv, (cx, cy - ry * 0.94), (cx, cy + ry * 0.96), 2.6, INK, 6.2, 1.2)
    wobble_line(cv, (cx - rx * 0.62, cy - ry * 0.30),
                (cx + rx * 0.58, cy - ry * 0.14), 4.8, INK, 6.7, 1.4)

    # 尾巴上的两片小三角
    for i, dy in enumerate((0.0, 0.22)):
        ty = cy + ry + 10.0 + dy * 150.0
        tri = [(cx - 12.0, ty), (cx + 12.0, ty + 4.0), (cx, ty + 17.0)]
        cv.poly(tri + [tri[0]], 2.4, INK)

    # 手：右下伸进来捏住风筝下角，只描轮廓不填色（保持纸白格透出来）
    hand = [(470.0, 720.0), (438.0, 610.0), (392.0, 542.0),
            (352.0, 500.0), (312.0, 486.0), (286.0, 506.0),
            (302.0, 540.0), (348.0, 566.0), (392.0, 636.0),
            (420.0, 720.0)]
    cv.poly(hand + [hand[0]], 4.4, INK)
    for i in range(3):
        base = 352.0 - i * 22.0
        cv.curve((base, 506.0), (base - 28.0, 482.0 + i * 9.0),
                 (base - 44.0, 510.0 + i * 9.0), 3.0, INK)

    # 线从风筝尾角往右上飘出画面
    cv.curve((cx + 8.0, cy + ry + 30.0), (398.0, 400.0),
             (520.0, 120.0), 2.8, INK)
    cv.curve((520.0, 120.0), (546.0, 60.0), (566.0, 4.0), 2.8, INK)

    write_png(os.path.join(ART, "kc_hand_kite.png"), cv)


# ---------------------------------------------------------------- 手 + 线轴 + 绕圈箭头

def build_hand_reel():
    """560×720 透明底：左格 / 右格里那张「放绳子」的特写。"""
    w, h = 560, 720
    cv = Sheet(w, h)
    cx, cy = 268.0, 452.0
    r_out, r_in = 112.0, 43.0

    # 线轴外圈（两圈，像木轮），辐条四根
    cv.ring(cx, cy, r_out, r_out, 5.0, INK)
    cv.ring(cx, cy, r_out - 13.0, r_out - 13.0, 2.4, INK)
    cv.ring(cx, cy, r_in, r_in, 4.2, INK)
    cv.ring(cx, cy, 10.0, 10.0, 3.0, INK)
    for i in range(4):
        a = i * math.pi * 0.5 + 0.32
        cv.line((cx + math.cos(a) * r_in, cy + math.sin(a) * r_in),
                (cx + math.cos(a) * (r_out - 14.0), cy + math.sin(a) * (r_out - 14.0)),
                3.0, INK)
    # 绕在轴上的两圈线
    for rr in (r_out - 27.0, r_out - 34.0):
        cv.ring(cx, cy, rr, rr, 1.8, (120, 116, 108))

    # 从轴顶出线，往上甩出画面（草图里那根红线）
    cv.curve((cx + 6.0, cy - r_out), (cx + 26.0, cy - 250.0),
             (cx + 96.0, cy - 350.0), 2.6, INK)

    # 手：右下伸进来捏住轴，简笔轮廓 + 三根手指
    hand = [(430.0, 720.0), (398.0, 604.0), (352.0, 542.0),
            (318.0, 520.0), (284.0, 526.0), (262.0, 552.0),
            (286.0, 574.0), (336.0, 578.0), (382.0, 640.0),
            (412.0, 720.0)]
    cv.poly(hand + [hand[0]], 4.2, INK)
    for i in range(3):
        base = 318.0 - i * 20.0
        cv.curve((base, 536.0), (base - 26.0, 512.0 + i * 8.0),
                 (base - 42.0, 540.0 + i * 8.0), 3.0, INK)

    # 红色绕圈箭头：顺时针 3/4 弧 + 箭头尖，提示「按住转」
    a0, a1 = -2.35, 0.72
    arc = []
    for i in range(65):
        a = a0 + (a1 - a0) * i / 64.0
        arc.append((cx + math.cos(a) * (r_out + 40.0),
                    cy + math.sin(a) * (r_out + 40.0)))
    cv.poly(arc, 5.0, RED)
    tip = arc[-1]
    arrow_head(cv, tip, a1 + math.pi * 0.5, 18.0, RED, 5.0)

    # 三道小箭，和二周目引导层同一套语汇
    for i in range(3):
        a = -1.85 + i * 0.55
        p = (cx + math.cos(a) * (r_out + 40.0), cy + math.sin(a) * (r_out + 40.0))
        q = (p[0] + math.cos(a + math.pi * 0.5) * 15.0,
             p[1] + math.sin(a + math.pi * 0.5) * 15.0)
        cv.line(p, q, 3.0, RED)
        arrow_head(cv, q, a + math.pi * 0.5, 8.0, RED, 2.6)

    write_png(os.path.join(ART, "kc_hand_reel.png"), cv)


def main():
    os.makedirs(ART, exist_ok=True)
    build_sky()
    build_cloud("kc_cloud_a.png", 460, 240, 0.7)
    build_cloud("kc_cloud_b.png", 400, 210, 2.4)
    build_kite("kc_kite_a.png", 220, 1.1)
    build_kite("kc_kite_b.png", 176, 3.4)
    build_panel()
    build_split()
    build_hand_kite()
    build_hand_reel()
    print("[gen_kite_comic] 8 张占位图已写入", ART)


if __name__ == "__main__":
    main()
