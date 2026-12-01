#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《甜梦》第三关 · 甜甜圈占位素材生成器（零第三方依赖）。

产出：
    assets/art/prop_donut.png   320×320

为什么单独一个脚本：tools/gen_art.py 依赖 numpy + pillow，这里只用标准库
（math / random / struct / zlib），和 gen_stage_assets.py 一个路子 ——
在没有第三方包的环境里也能重跑。

画布与 prop_sun_red / prop_sun_green 保持一致（320×320、原点居中、
1.5px 柔边），所以它能直接顶到太阳那个位置上，不用调场景坐标。

用法：
    python3 tools/gen_donut_art.py

换正式美术时同名同画布尺寸覆盖即可，场景与脚本都不需要动。
"""

import math
import os
import random
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART_DIR = os.path.join(ROOT, "assets", "art")

W = H = 320
CX = CY = 160.0
R_OUT = 136.0
R_HOLE = 45.0

# 光从左上来：外圈朝左上的一段更亮，右下压暗，甜甜圈才有厚度
LX, LY = -0.62, -0.70
_N = math.hypot(LX, LY)
LX, LY = LX / _N, LY / _N

DOUGH_DARK = (0.82, 0.62, 0.39)
DOUGH = (0.95, 0.79, 0.55)
ICING_DARK = (0.93, 0.57, 0.63)
ICING = (0.99, 0.75, 0.78)
ICING_LIT = (1.00, 0.90, 0.90)
RIM = (1.00, 0.95, 0.93)

SPRINKLES = [
    (1.00, 0.97, 0.90),   # 奶油白
    (1.00, 0.84, 0.48),   # 蜜黄
    (0.97, 0.58, 0.58),   # 珊瑚红
    (0.82, 0.90, 0.72),   # 淡青
]


def clamp(v, lo=0.0, hi=1.0):
    return lo if v < lo else (hi if v > hi else v)


def lerp3(a, b, t):
    return (a[0] + (b[0] - a[0]) * t,
            a[1] + (b[1] - a[1]) * t,
            a[2] + (b[2] - a[2]) * t)


def icing_cut(theta):
    """糖霜下沿的基准线：几段低次正弦叠起来，落成几团自然下垂的圆角。

    只用 3 次 / 5 次谐波 —— 试过 6 次，孔口那边一个周期压得太窄，
    边界会甩出一条尖舌头，看着像被人咬了一口。
    """
    return 26.0 + 20.0 * math.sin(3.0 * theta + 1.55) + 6.0 * math.sin(5.0 * theta + 0.6)


def write_png(path, w, h, buf):
    """buf: bytearray，长度 w*h*4，RGBA8。"""
    stride = w * 4
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        raw += buf[y * stride:(y + 1) * stride]

    def chunk(tag, data):
        return (struct.pack(">I", len(data)) + tag + data
                + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    png = (b"\x89PNG\r\n\x1a\n"
           + chunk(b"IHDR", ihdr)
           + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
           + chunk(b"IEND", b""))
    with open(path, "wb") as f:
        f.write(png)
    print("  art  ->", os.path.relpath(path, ROOT))


def icing_edge(theta, d):
    """糖霜下沿的实际位置：基准线再往孔那边收一点，
    让糖霜看起来是『盖在面圈上、被孔捅穿』，而不是被一刀横切。"""
    return icing_cut(theta) - 15.0 * math.exp(-max(0.0, d - R_HOLE) / 30.0)


def build_body():
    """圆环本体：面圈 + 糖霜 + 明暗。返回 float RGBA 列表。"""
    px = [0.0] * (W * H * 4)

    for y in range(H):
        dy = y + 0.5 - CY
        for x in range(W):
            dx = x + 0.5 - CX
            d = math.hypot(dx, dy)
            # 柔边：外沿和中心孔各切一刀，重叠处就是圆环的覆盖率
            cover = (clamp((R_OUT - d) / 1.4 + 0.5)
                     * clamp((d - R_HOLE) / 1.4 + 0.5))
            if cover <= 0.0:
                continue

            nx, ny = (dx / d, dy / d) if d > 1e-6 else (0.0, 0.0)
            lam = clamp(0.5 + 0.5 * (nx * LX + ny * LY))

            band = (d - R_HOLE) / (R_OUT - R_HOLE)          # 0 内沿 → 1 外沿
            # 截面是圆的：中段最亮，两条边压暗，看着才鼓起来
            round_k = 1.0 - 0.42 * ((abs(band - 0.42) / 0.58) ** 2.0)

            dough = lerp3(DOUGH_DARK, DOUGH,
                          clamp(0.16 + 0.60 * round_k * lam + 0.26 * round_k))

            theta = math.atan2(dy, dx)
            cut = icing_edge(theta, d)
            ic = clamp((cut - dy) / 1.8 + 0.5)

            col = dough
            if ic > 0.0:
                icing = lerp3(ICING_DARK, ICING, clamp(lam * 1.15))
                icing = lerp3(icing, ICING_LIT, clamp((lam - 0.62) * 1.8))
                # 糖霜下沿挂着一道亮边（光打在糖霜的圆口上）。
                # 贴到孔边就收掉 —— 那一段的边界本来就被孔洞切断，
                # 再叠一条亮边会在孔口堆出一小团，看着像缺口。
                away = clamp((d - R_HOLE - 9.0) / 7.0)
                lip = clamp(1.0 - max(0.0, cut - dy) / 1.8) if dy <= cut else 0.0
                icing = lerp3(icing, RIM, 0.34 * lip * away)
                col = lerp3(dough, icing, ic)
            # 糖霜压出来的投影，落在下面的面圈上（同样避开孔口）
            if dy > cut:
                col = tuple(c * (1.0 - 0.20 * clamp(1.0 - (dy - cut) / 5.0)
                                 * clamp((d - R_HOLE - 6.0) / 7.0)) for c in col)

            # 孔洞内沿的环境遮蔽
            col = tuple(c * (0.87 + 0.13 * clamp((d - R_HOLE) / 7.0)) for c in col)

            i = (y * W + x) * 4
            px[i], px[i + 1], px[i + 2], px[i + 3] = col[0], col[1], col[2], cover

    return px


def seg_dist(px_, py_, ax, ay, bx, by):
    vx, vy = bx - ax, by - ay
    wx, wy = px_ - ax, py_ - ay
    l2 = vx * vx + vy * vy
    t = 0.0 if l2 <= 1e-9 else clamp((wx * vx + wy * vy) / l2)
    return math.hypot(wx - t * vx, wy - t * vy)


def add_sprinkles(px, count=18, seed=20261028):
    """撒糖针：短圆头线段，只落在糖霜带里。"""
    rng = random.Random(seed)
    placed = 0
    guard = 0
    while placed < count and guard < count * 40:
        guard += 1
        a = rng.uniform(0.0, math.tau)
        r = rng.uniform(R_HOLE + 32.0, R_OUT - 28.0)
        cxp = CX + math.cos(a) * r
        cyp = CY + math.sin(a) * r
        # 只撒在糖霜上，别贴到孔或者外沿
        if cyp - CY > icing_edge(a, r) - 9.0:
            continue
        ang = rng.uniform(0.0, math.pi)
        half = rng.uniform(5.5, 8.5)
        ax, ay = cxp - math.cos(ang) * half, cyp - math.sin(ang) * half
        bx, by = cxp + math.cos(ang) * half, cyp + math.sin(ang) * half
        thick = rng.uniform(1.7, 2.2)
        col = SPRINKLES[rng.randrange(len(SPRINKLES))]

        x0 = max(0, int(min(ax, bx) - 4))
        x1 = min(W, int(max(ax, bx) + 4) + 1)
        y0 = max(0, int(min(ay, by) - 4))
        y1 = min(H, int(max(ay, by) + 4) + 1)
        # 2×2 超采样，边缘不会有锯齿
        offs = ((0.25, 0.25), (0.75, 0.25), (0.25, 0.75), (0.75, 0.75))
        for y in range(y0, y1):
            for x in range(x0, x1):
                cov = 0.0
                for ox, oy in offs:
                    dd = seg_dist(x + ox, y + oy, ax, ay, bx, by)
                    cov += clamp((thick - dd) / 0.9 + 0.5)
                cov /= 4.0
                if cov <= 0.01:
                    continue
                i = (y * W + x) * 4
                da = px[i + 3]
                if da <= 0.01:
                    continue
                a_out = cov * da
                oa = a_out + da * (1.0 - a_out)
                for k in range(3):
                    px[i + k] = (col[k] * a_out + px[i + k] * da * (1.0 - a_out)) / oa
                px[i + 3] = oa
        placed += 1
    return placed


def to_bytes(px):
    out = bytearray(W * H * 4)
    for i in range(W * H):
        j = i * 4
        out[j] = max(0, min(255, int(px[j] * 255.0 + 0.5)))
        out[j + 1] = max(0, min(255, int(px[j + 1] * 255.0 + 0.5)))
        out[j + 2] = max(0, min(255, int(px[j + 2] * 255.0 + 0.5)))
        out[j + 3] = max(0, min(255, int(px[j + 3] * 255.0 + 0.5)))
    return out


def main():
    print("[gen_donut_art] 生成甜甜圈占位素材")
    px = build_body()
    n = add_sprinkles(px)
    print("  糖针 ", n, " 颗")
    os.makedirs(ART_DIR, exist_ok=True)
    write_png(os.path.join(ART_DIR, "prop_donut.png"), W, H, to_bytes(px))


if __name__ == "__main__":
    main()
