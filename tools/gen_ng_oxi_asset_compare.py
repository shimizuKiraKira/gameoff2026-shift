# -*- coding: utf-8 -*-
"""血氧夹换素材（第十轮）改前/改后对照。

上排：初始态 —— 旧素材 IMG_2668 vs 新素材 IMG_2667（左右+上下翻转，钳口朝手指）
下排：落位 —— 旧素材贴图 / 新素材贴图 / 松手后换成「夹子画进底图」的那一帧
"""
from PIL import Image, ImageDraw, ImageFont

SHOTS = "docs/shots/"
OUT = "docs/shots/ng_oxi_asset_before_after.png"

ROWS = [
    ("初始态（可拖动）：旧素材有误 → 换 IMG_2667，左右+上下翻转，开口朝糖糖的手",
     (940, 420, 1240, 700),
     [("旧 IMG_2668", "oxi_drag_before_0_guide.png"),
      ("新 IMG_2667（游戏内，落点=画稿位置）", "oxi_drag_art2_0_guide.png"),
      ("新素材原图（未翻转）", "RAW:assets/art/n_office_stage1/交互3/IMG_2667.PNG")]),
    ("落位：松手当帧贴图 → 下一帧换成「同一只手 + 夹子已画上」的底图（位置/尺寸一致）",
     (700, 140, 960, 340),
     [("旧素材落位", "oxi_drag_after_1_after.png"),
      ("新素材落位（贴图）", "oxi_drag_art2_1_inslot.png"),
      ("换底图后（夹子已画进手）", "oxi_drag_art2_2_settled.png")]),
]

CELL_W, CELL_H = 420, 300
PAD, GAP, TITLE_H, SUB_H = 18, 16, 40, 26
cols = 3
W = PAD * 2 + CELL_W * cols + GAP * (cols - 1)
H = PAD + sum(TITLE_H + SUB_H + CELL_H + GAP for _ in ROWS)

img = Image.new("RGB", (W, H), (250, 247, 240))
d = ImageDraw.Draw(img)
try:
    fb = ImageFont.truetype("C:/Windows/Fonts/msyh.ttc", 20)
    fs = ImageFont.truetype("C:/Windows/Fonts/msyh.ttc", 15)
except OSError:
    fb = fs = ImageFont.load_default()

y = PAD // 2
for title, box, cells in ROWS:
    d.text((PAD, y), title, fill=(60, 45, 35), font=fb)
    y += TITLE_H
    for i, cell in enumerate(cells):
        x = PAD + i * (CELL_W + GAP)
        if cell is None:
            continue
        label, fname = cell
        d.text((x, y), label, fill=(110, 90, 75), font=fs)
        if fname.startswith("RAW:"):
            raw = Image.open(fname[4:]).convert("RGBA")
            plate = Image.new("RGB", raw.size, (255, 255, 255))
            plate.paste(raw, (0, 0), raw)
            src = plate
        else:
            src = Image.open(SHOTS + fname).convert("RGB").crop(box)
        # 等比塞进格子，左上对齐，留 4px 边
        k = min((CELL_W - 8) / src.width, (CELL_H - 8) / src.height)
        tw, th = int(src.width * k), int(src.height * k)
        src = src.resize((tw, th), Image.LANCZOS)
        d.rectangle([x - 1, y + SUB_H - 1, x + CELL_W + 1, y + SUB_H + CELL_H + 1],
                    outline=(180, 170, 155), width=2)
        img.paste(src, (x + 4, y + SUB_H + 4))
    y += SUB_H + CELL_H + GAP

img.save(OUT)
print("saved", OUT, img.size)
