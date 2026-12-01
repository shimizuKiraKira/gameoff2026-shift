#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""「躺下看云」关（一周目 memory_05）的漫画分镜占位美术（零第三方依赖）。

按分镜草图画：整幅画被一条手绘竖笔切成两格，左边宽（天空 + 两朵线稿云），
右边窄（竖着的凉席）；点凉席之后右格换成俯视躺着的女主，左格浮出奶奶的话框，
最后白云从画面下沿一路放大盖满，直接转成白屏。

产出（assets/art/）：
    ui_comic_split_left_wide.png   1280×720 分格白沟 + 两条竖笔（在 x≈806，左宽右窄）
    bg_sky_rest.png                1280×720 纸白天空 + 两朵线稿云 + 底部地平线
    prop_mat_panel.png             420×660  右侧竖凉席（草编横纹 + 上下卷边）
    prop_girl_lying.png            460×660  俯视躺姿女主占位（脸在上、灰裙向下铺开）
    prop_cloud_veil_a.png          640×360  柔边白云（透明底，下沿带灰蓝阴影）
    prop_cloud_veil_b.png          560×320  同上，另一副轮廓

用法：
    python3 tools/gen_sky_rest.py

分镜白沟刻意复用 tools/gen_sun_scene.py 的纸色 / 墨色 / 钢笔抖动公式：
这张图要压在全局速写画框上面，白沟必须和框外的纸接得上看不出接缝。
只保证位置、形状、大小，不追求具体美术；换正式素材时同名同尺寸覆盖即可。
"""

import math
import os

from gen_sun_scene import (
    ART, FRAME_INK, FRAME_PAPER, INK, PAPER, PENCIL, Sheet,
    _pen_radius, _smooth01, _split_left, _split_right, _stamp, write_png,
)

TAU = math.pi * 2.0

MAT_PAPER = (238, 230, 207)
MAT_THREAD = (176, 162, 130)
DRESS = (216, 216, 216)
HAIR = (246, 244, 239)


# ---------------------------------------------------------------- 通用绘制

def fill_poly(cv, pts, col, alpha=1.0):
    """扫描线填充一个多边形（Sheet 只提供描边，没有填充）。"""
    edges = list(zip(pts, pts[1:] + pts[:1]))
    y0 = max(0, int(min(p[1] for p in pts)))
    y1 = min(cv.h - 1, int(max(p[1] for p in pts)) + 1)
    for y in range(y0, y1 + 1):
        fy = y + 0.5
        xs = []
        for (ax, ay), (bx, by) in edges:
            if (ay <= fy < by) or (by <= fy < ay):
                xs.append(ax + (fy - ay) * (bx - ax) / (by - ay))
        xs.sort()
        for i in range(0, len(xs) - 1, 2):
            for x in range(int(xs[i]), int(xs[i + 1]) + 1):
                cv.put(x, y, col, alpha)


def bead(cv, segments, width=5.0, col=INK):
    """一串二次贝塞尔段拼成的一条自由曲线（手绘云 / 衣褶都用它）。"""
    pts = []
    for p0, c, p1 in segments:
        pts += cv.bezier(p0, c, p1, 22)[:-1]
    pts.append(segments[-1][2])
    cv.poly(pts, width, col)


def hatch(cv, a, b, count, width, col=INK, alpha=0.55):
    """两点之间铺一组平行细线（排线阴影）。"""
    for i in range(count):
        k = (i + 0.5) / float(count)
        x0 = a[0] + (b[0] - a[0]) * k
        y0 = a[1] + (b[1] - a[1]) * k
        cv.line((x0, y0), (x0 + 22.0, y0 + 34.0), width, col)
    # alpha 由 Sheet.line 自己算覆盖，这里只是保留接口方便以后改色


# ---------------------------------------------------------------- 分镜：左宽右窄

def build_split_left_wide():
    """和「给太阳选词」同款白沟，只是竖笔挪到 x≈806（左格占 63%）。"""
    w, h = 1280, 720
    cv = Sheet(w, h)
    x0, x1 = 790.0, 822.0
    top, bottom = 8, h - 8

    # 1) 白沟：逐行按两条中心线铺纸，带和画框一样的颗粒
    for row in range(h):
        y = row + 0.5
        xl, xr = x0 + _split_left(y), x1 + _split_right(y)
        for x in range(int(xl) - 1, int(xr) + 2):
            grain = ((x * 73 + row * 151 + (x * row) % 19) % 7) - 3
            a = max(0.0, min(1.0, min(x + 0.5 - xl, xr - (x + 0.5)) + 0.5))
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
            tip = _smooth01(min(u, 1.0 - u) / 0.018)
            _stamp(cv, base + fn(y), y, FRAME_INK,
                   max(0.45, r * (0.28 + 0.72 * tip)), 0.97)

    # 3) 白沟里几道铅笔起稿线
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
            ang = math.pi - 0.9 if jx > 806.0 else 0.9
            for s in range(7):
                k = s / 6.0
                _stamp(cv, jx + math.cos(ang) * 9.0 * k,
                       jy + math.sin(ang) * 5.0 * k,
                       FRAME_INK, 0.7, 0.30 * math.sin(math.pi * k))
    return cv


# ---------------------------------------------------------------- 天空格底图

def build_sky_backdrop():
    """纸白天空 + 左上大云、中下小云（都是未上色的线稿）+ 底部一条地平线。"""
    cv = Sheet(1280, 720)
    for y in range(720):
        for x in range(1280):
            grain = ((x * 31 + y * 17 + (x * y) % 13) % 5) - 2
            cv.put(x, y, (PAPER[0] + grain, PAPER[1] + grain, PAPER[2] + grain), 1.0)

    # 左上那朵大云：一个宽松的鼓包，右侧甩出一枚小尖角
    bead(cv, [
        ((30, 250), (26, 128), (186, 100)),
        ((186, 100), (322, 78), (352, 172)),
        ((352, 172), (372, 188), (410, 208)),
        ((410, 208), (378, 224), (338, 226)),
        ((338, 226), (336, 306), (212, 330)),
        ((212, 330), (92, 352), (30, 250)),
    ], 5.2)
    # 大云左上方两道起稿弧（草图里那两撇）
    bead(cv, [
        ((74, 176), (96, 128), (142, 122)),
    ], 3.6)
    # 中下那朵小云：横向长条，右端一个小圈，左下甩一截尾巴
    bead(cv, [
        ((206, 470), (206, 366), (356, 348)),
        ((356, 348), (512, 330), (596, 398)),
        ((596, 398), (632, 424), (620, 462)),
        ((620, 462), (610, 500), (556, 508)),
        ((556, 508), (526, 558), (404, 552)),
        ((404, 552), (296, 548), (278, 512)),
        ((278, 512), (262, 486), (206, 470)),
    ], 5.0)
    bead(cv, [
        ((206, 470), (180, 500), (196, 528)),
        ((196, 528), (210, 542), (240, 536)),
    ], 3.6)
    # 云上那枚小圈（草图里像个小揪）
    bead(cv, [
        ((418, 352), (400, 336), (416, 330)),
        ((416, 330), (432, 324), (438, 344)),
    ], 3.0)

    # 底部地平线：一条几乎水平的缓弧，两端微微下坠
    bead(cv, [
        ((16, 662), (360, 628), (660, 630)),
        ((660, 630), (980, 632), (1268, 654)),
    ], 4.2)
    return cv


# ---------------------------------------------------------------- 右格凉席

def build_mat_panel():
    """竖着的凉席：草编横纹 + 上下卷边，四边手绘墨线。占位，不写「凉席」二字。"""
    w, h = 420, 660
    cv = Sheet(w, h)
    box = [(14, 10), (406, 10), (406, 650), (14, 650)]
    fill_poly(cv, box, MAT_PAPER, 1.0)

    # 草编横纹：每 13px 一道，带一点起伏，别画成印刷格子
    for i in range(48):
        y = 18 + i * 13
        if y > 642:
            break
        pts = []
        for x in range(20, 402, 12):
            pts.append((x, y + 1.6 * math.sin(x * 0.035 + i * 0.7)))
        cv.poly(pts, 1.6, MAT_THREAD)
    # 几根经线，压得很淡
    for x in range(54, 400, 46):
        cv.line((x, 16), (x + 3, 644), 1.3, (205, 194, 166))

    # 外框：四条手绘竖/横边（略微抖动）
    cv.line((14, 10), (406, 10), 5.0, INK)
    cv.line((14, 650), (406, 650), 5.0, INK)
    for row in range(10, 651, 3):
        cv.put(int(14 + 1.4 * math.sin(row * 0.045)), row, INK, 0.9)
        cv.put(int(406 + 1.4 * math.sin(row * 0.051 + 1.2)), row, INK, 0.9)

    # 上卷边：三条平行横线（草图右格顶部那几道）
    for dy, wd in ((36, 3.4), (52, 2.6), (66, 1.8)):
        bead(cv, [((16, dy), (210, dy - 5), (404, dy))], wd)
    # 下卷边
    for dy, wd in ((596, 1.8), (612, 2.6), (630, 3.4)):
        bead(cv, [((16, dy), (210, dy + 5), (404, dy))], wd)
    return cv


# ---------------------------------------------------------------- 俯视躺姿女主

def build_girl_lying():
    """占位立绘：从上往下看的躺姿 —— 脸在上方，两臂弯举，灰裙向下铺满右格。"""
    w, h = 460, 660
    cv = Sheet(w, h)

    # 1) 连衣裙：肩窄、下摆宽的一块梯形，先铺灰再描边
    dress = [(146, 150), (314, 150), (424, 632), (36, 632)]
    fill_poly(cv, dress, DRESS, 1.0)
    cv.poly(dress + [dress[0]], 5.2, INK)
    # 下摆略微起拱，别是条死直线
    bead(cv, [((36, 632), (230, 650), (424, 632))], 4.4)

    # 2) 两条弯举的手臂：从肩头往左右撑开，再向下收进裙子
    left_arm = [(152, 138), (86, 118), (32, 152), (24, 236), (60, 262), (128, 214)]
    right_arm = [(308, 138), (374, 118), (428, 152), (436, 236), (400, 262), (332, 214)]
    fill_poly(cv, left_arm, PAPER, 1.0)
    fill_poly(cv, right_arm, PAPER, 1.0)
    cv.poly(left_arm, 5.0, INK)
    cv.poly(right_arm, 5.0, INK)
    # 腋下几道排线（草图里那几撇）
    for i in range(4):
        x = 132 + i * 11
        cv.line((x, 196), (x + 16, 232), 3.0, INK)
        cv.line((328 - i * 11, 196), (312 - i * 11, 232), 3.0, INK)

    # 3) 头：发帽盖到眉线以上，露出一张微笑的脸
    head = [(150, 18), (310, 18), (322, 62), (300, 118), (230, 138),
            (160, 118), (138, 62)]
    fill_poly(cv, head, HAIR, 1.0)
    cv.poly(head + [head[0]], 5.2, INK)
    # 脸的下半圈（下巴）
    bead(cv, [
        ((158, 62), (166, 126), (230, 140)),
        ((230, 140), (294, 126), (302, 62)),
    ], 4.6)
    # 眉线 / 发帽下沿 + 一排斜刘海
    bead(cv, [((150, 56), (230, 44), (310, 56))], 4.6)
    for i in range(9):
        x = 164 + i * 16
        cv.line((x, 22), (x + 10, 48), 2.6, INK)
    # 两只耳朵边的细缕 + 右上小发髻
    bead(cv, [((146, 60), (132, 96), (152, 118))], 3.6)
    bead(cv, [((314, 60), (328, 96), (308, 118))], 3.6)
    cv.ring(322, 26, 26, 22, 4.4, INK)
    # 微笑
    bead(cv, [((204, 92), (230, 110), (256, 92))], 3.8)

    # 4) 船形领口 + 领口下的排线
    bead(cv, [
        ((160, 118), (186, 166), (230, 168)),
        ((230, 168), (274, 166), (300, 118)),
    ], 5.0)
    for i in range(10):
        x = 168 + i * 13
        cv.line((x, 130), (x + 8, 158), 2.4, INK)
    return cv


# ---------------------------------------------------------------- 收尾的云

def build_cloud_veil(w, h, blobs, seed):
    """透明底 + 柔边白云：几个椭圆并起来当轮廓，下沿压一点灰蓝体积阴影。

    旧的 prop_cloud_*.png 是一整块白矩形，一放大就会在画面上切出笔直的硬边；
    这一张外部全透明，放到多大都还是云的形状。
    """
    cv = Sheet(w, h)
    shade = (214, 225, 236)
    for y in range(h):
        for x in range(w):
            px, py = x + 0.5, y + 0.5
            d = 1e9
            for cx, cy, rx, ry in blobs:
                q = math.hypot((px - cx) / rx, (py - cy) / ry)
                d = min(d, (q - 1.0) * min(rx, ry))
            d += 7.0 * math.sin(px * 0.019 + seed) * math.sin(py * 0.023 + seed * 1.7)
            a = 0.5 - d / 26.0
            if a <= 0.0:
                continue
            # 越靠云的下沿越冷一点，白纸上才看得出云的体量
            k = max(0.0, min(1.0, (py - h * 0.48) / (h * 0.52)))
            col = tuple(int(253 + (shade[i] - 253) * k * 0.62) for i in range(3))
            cv.put(x, y, col, min(1.0, a))
    return cv


def main():
    os.makedirs(ART, exist_ok=True)
    write_png(os.path.join(ART, "ui_comic_split_left_wide.png"), build_split_left_wide())
    write_png(os.path.join(ART, "bg_sky_rest.png"), build_sky_backdrop())
    write_png(os.path.join(ART, "prop_mat_panel.png"), build_mat_panel())
    write_png(os.path.join(ART, "prop_girl_lying.png"), build_girl_lying())
    write_png(os.path.join(ART, "prop_cloud_veil_a.png"),
              build_cloud_veil(640, 360, [
                  (170, 220, 150, 112), (300, 168, 178, 132),
                  (462, 208, 156, 116), (330, 250, 230, 96),
              ], 0.7))
    write_png(os.path.join(ART, "prop_cloud_veil_b.png"),
              build_cloud_veil(560, 320, [
                  (140, 198, 126, 96), (268, 150, 150, 112),
                  (410, 190, 132, 100), (280, 226, 196, 82),
              ], 2.3))


if __name__ == "__main__":
    main()
