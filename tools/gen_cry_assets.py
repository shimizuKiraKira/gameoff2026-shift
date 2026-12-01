#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《甜梦》第二关「掉眼泪 / 掌心里的糖」两场的占位素材（零第三方依赖）。

产出落在 assets/art/stage2/，命名前缀 s2_，由 scripts/art/Stage2Assets.gd 登记：

    s2_hair_fringe.png   1280x320  低下头时挡在画面上沿的那片头帘（近黑墨色）
    s2_arm.png            480x560  第一视角里自己撑在身前的一条手臂（掌心朝内）

两张都只交代「位置 / 大小 / 大致轮廓」，不画细节 —— 换正式美术时同名同画布
尺寸覆盖即可，场景与脚本都不用动。

用法：
    python3 tools/gen_cry_assets.py
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from gen_stage2_assets import Canvas, STAGE2_DIR, write_png  # noqa: E402

HAIR_INK = (0.072, 0.066, 0.062)
HAIR_SOFT = (0.145, 0.133, 0.125)
SKIN = (0.955, 0.825, 0.730)
SKIN_EDGE = (0.880, 0.735, 0.640)
SKIN_LINE = (0.795, 0.640, 0.545)


def _strand(cv, x, y0, length, width, curve, color, alpha=1.0, n=16):
    """一根从额头往下垂的发束：一路宽着走，末端收圆 —— 是笔扫出来的绺，不是三角片。"""
    left = []
    right = []
    for i in range(n + 1):
        k = i / float(n)
        cx = x + curve * (k * k)
        cy = y0 + length * k
        w = width * (1.0 - 0.86 * pow(k, 1.35))
        left.append((cx - w, cy))
        right.append((cx + w, cy))
    cv.poly(left + right[::-1], color, alpha, 1.4, 3)
    # 圆头收尾
    cv.ellipse((left[-1][0] + right[-1][0]) * 0.5, left[-1][1] - width * 0.10,
               width * 0.16, width * 0.20, color, alpha, 1.4)


def make_hair_fringe():
    """头帘：一整片压在画面上方的黑发，下缘是圆钝的团块，几根长发丝垂下来。

    下缘一定不能是「一排尖」—— 那是锯齿，不是头发。
    所以边缘用一圈大小不一的椭圆互相咬合，落点高低不同，出来的就是圆钝的团。
    """
    cv = Canvas(1280, 320)
    rnd = random.Random(20261106)

    # ① 主体：一排大椭圆连成，下缘落在 110~170
    x = -120.0
    while x < 1400.0:
        rx = rnd.uniform(78.0, 122.0)
        ry = rnd.uniform(108.0, 152.0)
        cv.ellipse(x, rnd.uniform(-58.0, -22.0), rx, ry, HAIR_INK, 1.0, 2.6)
        x += rx * rnd.uniform(0.70, 1.00)

    # ② 下缘的团块：大小、深浅都不一样，彼此咬合
    for i in range(26):
        cx = -30.0 + 1340.0 * (float(i) + rnd.uniform(0.05, 0.95)) / 26.0
        rx = rnd.uniform(26.0, 58.0)
        ry = rnd.uniform(34.0, 82.0)
        cy = rnd.uniform(96.0, 150.0)
        cv.ellipse(cx, cy, rx, ry, HAIR_INK, 1.0, 2.4)

    # ③ 三束更长一点的发绺（还是圆的，只是垂得更低）
    for cx, cy, rx, ry in ((392.0, 138.0, 44.0, 96.0),
                           (648.0, 132.0, 50.0, 112.0),
                           (912.0, 142.0, 40.0, 88.0),
                           (172.0, 150.0, 34.0, 74.0),
                           (1082.0, 146.0, 32.0, 70.0)):
        cv.ellipse(cx, cy, rx, ry, HAIR_INK, 1.0, 2.4)

    # ④ 几根长发丝：数量少、够宽，才像头发；太细太密会变成一排线
    for cx, ln, wd, cv_off in ((186.0, 214.0, 15.0, -34.0),
                               (336.0, 252.0, 12.0, 22.0),
                               (548.0, 232.0, 17.0, 30.0),
                               (724.0, 268.0, 14.0, -26.0),
                               (866.0, 222.0, 12.0, 20.0),
                               (1046.0, 246.0, 16.0, 26.0),
                               (1168.0, 186.0, 11.0, -18.0)):
        _strand(cv, cx, 118.0, ln, wd, cv_off, HAIR_INK, 1.0, 22)
    return cv


def _limb(cv, pts, radii, color, alpha=1.0, feather=2.0, samples=48):
    """沿一条折线撒圆，半径在控制点之间平滑过渡 —— 轮廓不会出现一节一节的鼓包。"""
    n = len(pts) - 1
    for i in range(samples + 1):
        u = float(i) / float(samples) * n
        seg = min(int(u), n - 1)
        k = u - seg
        k = k * k * (3.0 - 2.0 * k)
        x = pts[seg][0] + (pts[seg + 1][0] - pts[seg][0]) * k
        y = pts[seg][1] + (pts[seg + 1][1] - pts[seg][1]) * k
        r = radii[seg] + (radii[seg + 1] - radii[seg]) * k
        cv.ellipse(x, y, r, r, color, alpha, feather)


def make_arm():
    """自己的一条手臂：从左下角伸进来，斜着往上，末端一只松开的拳头。

    右手臂在场景里把这张图水平翻过来用 —— 所以只画一条。
    """
    cv = Canvas(480, 560)

    path = [(-40.0, 620.0), (58.0, 528.0), (148.0, 460.0), (232.0, 408.0),
            (292.0, 378.0)]
    radii = [128.0, 118.0, 102.0, 90.0, 82.0]

    # 一圈略深的底，压出边（占位图不描线，靠这一点点色差站住）
    _limb(cv, path, [r + 4.0 for r in radii], SKIN_EDGE, 1.0, 2.4)
    cv.ellipse(352.0, 356.0, 92.0, 84.0, SKIN_EDGE, 1.0, 2.4)
    # 拇指那团
    cv.ellipse(300.0, 296.0, 46.0, 38.0, SKIN_EDGE, 1.0, 2.4)

    _limb(cv, path, radii, SKIN, 1.0, 2.0)
    # 拳头：比前臂略鼓一点
    cv.ellipse(352.0, 356.0, 86.0, 78.0, SKIN, 1.0, 2.0)
    cv.ellipse(300.0, 300.0, 42.0, 34.0, SKIN, 1.0, 2.0)

    # 指节的几道暗线（只有三笔，够读出「这是一只手」）
    for i in range(3):
        y = 320.0 + 24.0 * float(i)
        cv.capsule(318.0 + 7.0 * float(i), y, 398.0 - 5.0 * float(i), y - 8.0,
                   3.2, SKIN_LINE, 0.55, 1.4)
    # 指缝：从拳头前沿往里收的两道
    cv.capsule(352.0, 372.0, 352.0, 416.0, 2.6, SKIN_LINE, 0.40, 1.4)
    cv.capsule(390.0, 344.0, 404.0, 384.0, 2.6, SKIN_LINE, 0.40, 1.4)
    return cv


ART = [
    ("s2_hair_fringe", make_hair_fringe),
    ("s2_arm", make_arm),
]


def main():
    print("生成「掉眼泪 / 掌心里的糖」占位素材（零第三方依赖）…")
    for name, fn in ART:
        canvas = fn()
        write_png(os.path.join(STAGE2_DIR, name + ".png"),
                  canvas.w, canvas.h, canvas.to_bytes())
    print("完成：%d 张图" % len(ART))


if __name__ == "__main__":
    main()
