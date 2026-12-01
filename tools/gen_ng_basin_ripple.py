#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""二周目第一关 · 水盆「蘸水涟漪」透明叠加层。

旧版 Acts/Basin/Ripple 直接挂 IMG_2658 —— 那是**含搭沿毛巾的原图**。
毛巾被拿走之后蘸一下水，那条毛巾会在盆沿闪回来约 0.9 秒，正是
「上一交互的东西没消失干净」的一种。这里改成只画水面的几道淡弧：
透明底 + 贴着盆内壁的三道弧，尺寸与 IMG_2659 一致（838×299），
场景里同样摆在 (40,-68)、centered=false，改贴图即可对齐。

用法： python tools/gen_ng_basin_ripple.py
之后： godot --headless --path . --import
"""

import os

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "art", "n_office_stage1", "交互2",
                   "IMG_2659_ripple.PNG")

W, H = 838, 299
CX, CY = 430.0, -40.0     # 盆内壁那道弧的圆心（在画布上方，画布里只露下半个椭圆）

img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(img)
# 由外到内三道：最外那道贴着盆壁，往里两道越淡 —— 一点水纹，不是三个同心圆
for rx, ry, alpha in [(300, 226, 96), (268, 204, 74), (236, 182, 52)]:
    box = (CX - rx, CY - ry, CX + rx, CY + ry)
    d.arc(box, 12, 168, fill=(146, 146, 146, alpha), width=3)
img.save(OUT)
print("ripple ->", os.path.relpath(OUT, ROOT), img.size)
