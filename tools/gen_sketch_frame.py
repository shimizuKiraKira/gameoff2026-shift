#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《甜梦》前两关的「手绘速写漫画分镜框」占位贴图（零第三方依赖）。

对照参考草图：粗黑钢笔线、抖动不规则、四角出头交叉、线宽忽粗忽细，
旁边留几道断断续续的铅笔起稿线与零星墨点 —— 简笔黑白漫画的草稿质感。
框外是不透明纸白（和旧的灰框一样负责把甩出画幅的东西切掉），
但内沿不再是笔直的矩形，而是跟着钢笔线一起抖。

产出：
    assets/art/ui_sketch_frame.png        1280×720 速写分镜框（框内透明）
    docs/shots/frame_sketch_preview.png   叠在暖白纸上的预览，方便肉眼验收

用法：
    python3 tools/gen_sketch_frame.py
"""

import math
import os
import random
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "assets", "art")
SHOTS = os.path.join(ROOT, "docs", "shots")

W, H = 1280, 720
INSET = 26.0                 # 钢笔线离画幅边的距离
OVERSHOOT = 20.0             # 一笔在角上多冲出去的长度（四角交叉就靠它）

PAPER = (250, 249, 245)      # 纸白（不再是中性灰）
INK = (23, 22, 21)           # 钢笔黑，略带一点暖，不死板
PENCIL = (118, 115, 109)     # 起稿铅笔线
TAU = math.pi * 2.0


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
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(png)
    print("  art  ->", os.path.relpath(path, ROOT))


def _smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


class Canvas:
    """RGBA 直-alpha 画布，source-over 合成。"""

    def __init__(self, w, h):
        self.w, self.h = w, h
        self.buf = bytearray(w * h * 4)

    def plot(self, x, y, color, a):
        if a <= 0.0 or not (0 <= x < self.w and 0 <= y < self.h):
            return
        i = (y * self.w + x) * 4
        da = self.buf[i + 3] / 255.0
        na = a + da * (1.0 - a)
        if na <= 0.0:
            return
        for k in range(3):
            self.buf[i + k] = int((color[k] * a + self.buf[i + k] * da * (1.0 - a)) / na)
        self.buf[i + 3] = int(min(1.0, na) * 255)

    def stamp(self, cx, cy, color, r, a=1.0):
        """一枚带 1px 羽化的圆点；连续盖点 = 一条有压感变化的钢笔线。"""
        lo_x, hi_x = int(cx - r - 1.5), int(cx + r + 1.5)
        lo_y, hi_y = int(cy - r - 1.5), int(cy + r + 1.5)
        for y in range(lo_y, hi_y + 1):
            for x in range(lo_x, hi_x + 1):
                d = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
                cov = _smooth(r + 0.65 - d)
                if cov > 0.0:
                    self.plot(x, y, color, cov * a)


# --------------------------------------------------------------- 抖动的四条边

# 每条边：相位、抖幅、弓形、整条线的轻微歪斜、若干处「手腕一顿」的局部折点
EDGES = {
    "top": dict(seed=0.73, amp=4.6, bow=2.4, tilt=5.5,
                kinks=[(0.31, 3.6, 0.030), (0.79, -2.6, 0.045)]),
    "bottom": dict(seed=3.91, amp=5.2, bow=-2.6, tilt=-4.5,
                   kinks=[(0.22, -3.0, 0.040), (0.68, 3.4, 0.032)]),
    "left": dict(seed=5.27, amp=4.7, bow=2.0, tilt=4.0,
                 kinks=[(0.44, 3.2, 0.038)]),
    "right": dict(seed=2.13, amp=5.0, bow=-2.2, tilt=-4.8,
                  kinks=[(0.36, -3.4, 0.035), (0.83, 2.6, 0.042)]),
}


def wob(t, cfg):
    s = cfg["seed"]
    v = (cfg["amp"] * (0.50 * math.sin(TAU * 1.3 * t + s)
                       + 0.29 * math.sin(TAU * 3.7 * t + s * 1.9)
                       + 0.14 * math.sin(TAU * 9.1 * t + s * 2.7))
         + cfg["bow"] * math.sin(math.pi * max(0.0, min(1.0, t)))
         + cfg["tilt"] * (t - 0.5)
         + 0.90 * math.sin(TAU * 21.0 * t + s * 3.3))
    for k, mag, width in cfg["kinks"]:
        v += mag * math.exp(-(((t - k) / width) ** 2))
    return v


def top_y(x):
    return INSET + wob(x / float(W - 1), EDGES["top"])


def bottom_y(x):
    return H - INSET + wob(x / float(W - 1), EDGES["bottom"])


def left_x(y):
    return INSET + wob(y / float(H - 1), EDGES["left"])


def right_x(y):
    return W - INSET + wob(y / float(H - 1), EDGES["right"])


def point_on(edge, t):
    """t 允许 <0 / >1 —— 钢笔在角上冲出去那一截。"""
    if edge == "top":
        x = INSET + (W - 2 * INSET) * t
        return x, top_y(x)
    if edge == "bottom":
        x = INSET + (W - 2 * INSET) * t
        return x, bottom_y(x)
    if edge == "left":
        y = INSET + (H - 2 * INSET) * t
        return left_x(y), y
    y = INSET + (H - 2 * INSET) * t
    return right_x(y), y


def pen_radius(u, seed):
    """线宽忽粗忽细；起笔收笔压得重一点。"""
    r = (3.30
         + 1.40 * math.sin(TAU * 2.3 * u + seed)
         + 0.65 * math.sin(TAU * 7.9 * u + seed * 1.4)
         + 0.35 * math.sin(TAU * 17.0 * u + seed * 2.2))
    r += 1.10 * math.exp(-((u / 0.035) ** 2))
    r += 0.85 * math.exp(-(((1.0 - u) / 0.04) ** 2))
    # 偶尔提笔：短促地细一段，像钢笔快没墨时那一截
    thin = _smooth((math.sin(TAU * 4.1 * u + seed * 2.3) - 0.55) / 0.40)
    r *= 1.0 - 0.38 * thin
    return max(1.7, min(5.5, r))


def build_frame():
    c = Canvas(W, H)
    top = [top_y(x) for x in range(W)]
    bottom = [bottom_y(x) for x in range(W)]
    left = [left_x(y) for y in range(H)]
    right = [right_x(y) for y in range(H)]

    # 1) 纸白装裱边：内沿跟着钢笔线一起抖，不是笔直矩形。
    #    框外不透明 —— 八音盒开盖甩出画面的部分仍被真的切掉。
    for y in range(H):
        lx, rx = left[y], right[y]
        for x in range(W):
            d = min(y - top[x], bottom[x] - y, x - lx, rx - x)
            a = _smooth((0.7 - d) / 1.4)
            if a <= 0.0:
                continue
            grain = ((x * 73 + y * 151 + (x * y) % 19) % 7) - 3
            c.plot(x, y, (PAPER[0] + grain, PAPER[1] + grain, PAPER[2] + grain), a)

    # 2) 四条各自独立的粗黑钢笔线（不接成闭合矩形，四角互相压过去）
    for edge, cfg in EDGES.items():
        seed = cfg["seed"]
        horizontal = edge in ("top", "bottom")
        length = (W - 2 * INSET) if horizontal else (H - 2 * INSET)
        t0 = -OVERSHOOT / length
        t1 = 1.0 + OVERSHOOT / length
        steps = int(length * (t1 - t0) * 1.15)
        for s in range(steps + 1):
            u = s / float(steps)
            t = t0 + (t1 - t0) * u
            x, y = point_on(edge, t)
            c.stamp(x, y, INK, pen_radius(u, seed), 0.97)

    # 3) 草稿感：外侧几道断断续续的铅笔起稿线 + 少量回笔重描
    rng = random.Random(20261104)
    for edge, cfg in EDGES.items():
        horizontal = edge in ("top", "bottom")
        sign = -1.0 if edge in ("top", "left") else 1.0
        length = (W - 2 * INSET) if horizontal else (H - 2 * INSET)
        for _ in range(7):
            a0 = rng.uniform(0.02, 0.86)
            span = rng.uniform(0.06, 0.20)
            off = rng.uniform(5.0, 9.5) * sign
            steps = max(4, int(span * length))
            for s in range(steps + 1):
                u = a0 + span * s / float(steps)
                x, y = point_on(edge, u)
                if horizontal:
                    y += off
                else:
                    x += off
                # 铅笔线本身也在轻微发抖、末端渐隐
                jitter = 0.7 * math.sin(s * 0.7 + cfg["seed"])
                fade = _smooth(s / 3.0) * _smooth((steps - s) / 3.0)
                c.stamp(x + (jitter if not horizontal else 0.0),
                        y + (jitter if horizontal else 0.0),
                        PENCIL, rng.uniform(0.85, 1.35), 0.46 * fade)
        # 少量贴着主线的回笔（比主线细、更淡），像钢笔补过一刀
        for _ in range(3):
            a0 = rng.uniform(0.05, 0.82)
            span = rng.uniform(0.05, 0.13)
            off = rng.uniform(-3.4, -1.8) * sign
            steps = max(4, int(span * length))
            for s in range(steps + 1):
                u = a0 + span * s / float(steps)
                x, y = point_on(edge, u)
                if horizontal:
                    y += off
                else:
                    x += off
                fade = _smooth(s / 3.0) * _smooth((steps - s) / 3.0)
                c.stamp(x, y, INK, rng.uniform(0.7, 1.0), 0.30 * fade)

    # 4) 角上几粒墨点 / 收笔的小墨疙瘩
    for (cx, cy) in [(INSET, INSET), (W - INSET, INSET),
                     (INSET, H - INSET), (W - INSET, H - INSET)]:
        for _ in range(6):
            x = cx + rng.uniform(-16.0, 16.0)
            y = cy + rng.uniform(-16.0, 16.0)
            c.stamp(x, y, INK, rng.uniform(0.55, 1.5), rng.uniform(0.35, 0.75))
        # 角上两笔随手划出去的小短线，涂鸦感就靠这个
        for _ in range(2):
            sx = cx + rng.uniform(-13.0, 13.0)
            sy = cy + rng.uniform(-13.0, 13.0)
            ang = rng.uniform(0.4, 1.2) * rng.choice([-1.0, 1.0])
            ln = rng.uniform(5.0, 11.0)
            for s in range(9):
                k = s / 8.0
                c.stamp(sx + math.cos(ang) * ln * k,
                        sy + math.sin(ang) * ln * k,
                        INK, 0.75, 0.42 * math.sin(math.pi * k))
    return c


def build_preview(frame):
    """把带透明区的框压在一张暖白纸上，模拟进关后的观感，方便肉眼验收。"""
    out = Canvas(W, H)
    for y in range(H):
        for x in range(W):
            k = y / float(H - 1)
            base = (249 - int(7 * k), 245 - int(9 * k), 236 - int(12 * k))
            out.plot(x, y, base, 1.0)
    f = frame.buf
    for y in range(H):
        for x in range(W):
            i = (y * W + x) * 4
            a = f[i + 3] / 255.0
            if a > 0.0:
                out.plot(x, y, (f[i], f[i + 1], f[i + 2]), a)
    return out


def main():
    frame = build_frame()
    write_png(os.path.join(ART, "ui_sketch_frame.png"), W, H, frame.buf)
    write_png(os.path.join(SHOTS, "frame_sketch_preview.png"), W, H,
              build_preview(frame).buf)


if __name__ == "__main__":
    main()
