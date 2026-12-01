# -*- coding: utf-8 -*-
## 盆图切换对齐（第九轮）改前/改后对照
## 上排：改前 —— 点击毛巾切到 2659 时，盆整体向右跳 8px（红线处盆沿错位）。
## 下排：改后 —— 2659 显示时原点左移 8px 补回，切前切后盆纹丝不动。
## 裁盆沿左缘区域并放大 2 倍，竖参考线是同一截图坐标，便于逐像素对看。
from PIL import Image, ImageDraw, ImageFont

SHOTS = "docs/shots/"
OUT = "docs/shots/ng_basin_align_before_after.png"

CROP = (360, 20, 680, 270)   # 盆沿左缘区域（截图坐标）
ZOOM = 2
GUIDE_X = 480                # 竖参考线（截图坐标，落在盆沿斜坡上）

ROWS = [
    ("改前：点击毛巾切图，盆沿在红线处右跳 8px",
     ["towel_scale_after_0_draped.png", "towel_scale_after_1_folded.png"]),
    ("改后：补回 8px，盆的位置 / 大小完全不变",
     ["towel_scale_fix_0_draped.png", "towel_scale_fix_1_folded.png"]),
]

cw, ch = (CROP[2] - CROP[0]) * ZOOM, (CROP[3] - CROP[1]) * ZOOM
COL_W, COL_H = cw, ch
PAD, GAP, TITLE_H = 16, 18, 52
W = PAD * 2 + COL_W * 2 + GAP
H = TITLE_H + (TITLE_H + COL_H) * len(ROWS) + PAD

img = Image.new("RGB", (W, H), (250, 247, 240))
d = ImageDraw.Draw(img)
try:
    font_b = ImageFont.truetype("C:/Windows/Fonts/msyh.ttc", 22)
    font_s = ImageFont.truetype("C:/Windows/Fonts/msyh.ttc", 16)
except OSError:
    font_b = font_s = ImageFont.load_default()

d.text((PAD, 10), "盆图切换对齐：IMG_2658（有毛巾）→ IMG_2659（无毛巾），2 倍放大，红线为同一截图坐标",
       fill=(60, 45, 35), font=font_b)

for r, (title, files) in enumerate(ROWS):
    y0 = TITLE_H + r * (TITLE_H + COL_H)
    d.text((PAD, y0 + 2), title, fill=(150, 40, 40) if r == 0 else (30, 110, 50), font=font_b)
    for c, f in enumerate(files):
        x0 = PAD + c * (COL_W + GAP)
        crop = Image.open(SHOTS + f).convert("RGB").crop(CROP)
        crop = crop.resize((cw, ch), Image.NEAREST)
        d.rectangle([x0 - 2, y0 + TITLE_H - 2, x0 + COL_W + 1, y0 + TITLE_H + COL_H + 1],
                    outline=(180, 170, 155), width=2)
        img.paste(crop, (x0, y0 + TITLE_H))
        gx = (GUIDE_X - CROP[0]) * ZOOM
        d.line([(x0 + gx, y0 + TITLE_H), (x0 + gx, y0 + TITLE_H + COL_H)],
               fill=(230, 70, 70), width=2)
        d.text((x0 + 8, y0 + TITLE_H + 6),
               "点击前（盆沿搭毛巾）" if c == 0 else "点击后（毛巾已拿走）",
               fill=(255, 255, 255), font=font_s, stroke_width=2, stroke_fill=(60, 45, 35))

img.save(OUT)
print("saved", OUT, img.size)
