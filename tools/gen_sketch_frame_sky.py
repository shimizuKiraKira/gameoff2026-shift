#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把棕色速写画框重上色成第二关用的天蓝版（要 PIL，一次即可）。

11/6 美术替换进来的 `ui_sketch_frame.png` 是整张贴图：框外不透明、
框线与纸纹都是棕色系（色相 ≈ 25°）。这一脚本逐像素把色相搬到天蓝
（≈ 203°）、饱和度压回 0.58 以内，明度与纸纹颗粒原样保留 ——
所以抖动的笔触、起稿线、墨点全都还在，只是换了支蓝笔。

产出：
    assets/art/ui_sketch_frame_sky.png  1280×720 天蓝速写框（框内透明）

棕色原版继续给第一大关与「睡吧」用，本脚本不改动它。
运行后需要 `godot --headless --path . --import` 重新导入。

用法：
    python3 tools/gen_sketch_frame_sky.py
"""

import colorsys
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "art", "ui_sketch_frame.png")
DST = os.path.join(ROOT, "assets", "art", "ui_sketch_frame_sky.png")

## 天蓝的目标色相（87CEEB ≈ 197°，这里稍偏蓝一点，跟画面里的天空不撞色）
HUE = 203.0 / 360.0
## 棕色原稿饱和度 ≈ 0.8，直接搬过去会变成很冲的钴蓝；压到这个值以内才是「天蓝」
SAT_MAX = 0.58
## 低于这个饱和度的像素（纸纹颗粒、近白的灰）保持原色不动
SAT_SKIP = 0.06


def recolor() -> None:
    im = Image.open(SRC).convert("RGBA")
    px = im.load()
    w, h = im.size
    changed = 0
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            hh, ss, vv = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
            if ss < SAT_SKIP:
                continue
            nr, ng, nb = colorsys.hsv_to_rgb(HUE, min(ss, SAT_MAX), vv)
            px[x, y] = (int(nr * 255.0), int(ng * 255.0), int(nb * 255.0), a)
            changed += 1
    im.save(DST)
    print("  art  ->", os.path.relpath(DST, ROOT),
          "(%d/%d px 重上色)" % (changed, w * h))


def main() -> None:
    recolor()


if __name__ == "__main__":
    main()
