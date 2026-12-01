#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把棕色速写画框（ui_sketch_frame.png）派生成一套「黑」版。

第三大关「睡吧」的双格版式是黑纸 + 暖白纸面，棕色框压在上面像另一种风格；
这里只换色不相（形状、粗细、位置全部沿用），由 LevelData.frame_style = 3 选用。

用法：
    python3 tools/gen_frame_ink.py
产出：
    assets/art/ui_sketch_frame_ink.png  1280×720 透明画框
"""

from __future__ import annotations

import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "assets", "art")

SRC = os.path.join(ART, "ui_sketch_frame.png")
DST = os.path.join(ART, "ui_sketch_frame_ink.png")

# 目标色：纯黑（留一点点冷调，不要死黑一片 —— 笔触的深浅靠这点差活着）。
# 原来的 0.46 是灰黑（RGB≈58,60,63），压到 0.13 之后落在 16 上下，屏幕上就是黑的。
LEVEL = 0.13
TINT = (1.0, 1.0, 1.06)


def main() -> None:
    src = Image.open(SRC).convert("RGBA")
    px = src.load()
    w, h = src.size
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    dst = out.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
            v = lum * LEVEL
            dst[x, y] = (
                max(0, min(255, int(v * 255 * TINT[0]))),
                max(0, min(255, int(v * 255 * TINT[1]))),
                max(0, min(255, int(v * 255 * TINT[2]))),
                a,
            )
    out.save(DST)
    print("->", os.path.relpath(DST, ROOT))


if __name__ == "__main__":
    main()
