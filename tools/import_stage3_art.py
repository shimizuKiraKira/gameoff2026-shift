#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把《office_stage3》美术包落进第三关（睡吧）的素材位。

用法（项目根目录）：
    python3 tools/import_stage3_art.py

设计原则
--------
1. **原尺寸**：除两张气泡按内容裁切外，一张都不缩放 —— 画面里怎么摆由场景决定，
   贴图本身保持美术给的像素。
2. **裁切**：气泡 / 深色压暗块这类「整幅画布只有中间一块是内容」的图，
   按 alpha 内容框裁掉四周留白，裁完的尺寸写进文档与场景坐标。
3. **改名落盘**：来源是相机原图（IMG_xxxx），落到 assets/art/stage3b/ 时
   改成 s3b_* 的语义名；旧版 stage3/ 那一套不动，旧卧室关仍然能跑。
4. 落盘后需要 `godot --headless --path . --import` 刷 .godot/imported。

来源 → 目标 的对应关系见 MAP；文档 docs/第一周目第三关_美术替换记录.md 与它一致。
"""

import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "art", "office_stage3")
DST = os.path.join(ROOT, "assets", "art", "stage3b")

# 来源相对路径 → (目标文件名, 裁切框 None = 原样, 附加处理)
MAP = [
    # ---- 3.1 开场黑场
    ("交互1/IMG_2613.JPG", "s3b_black.png", None, "opaque"),
    ("交互1/IMG_2611.PNG", "s3b_lamp_board.png", None, "opaque"),
    ("交互1/IMG_2612.PNG", "s3b_lamp_glow.png", None, "none"),
    # ---- 3.2 毛巾
    ("交互2/IMG_2633.PNG", "s3b_frame_split.png", None, "none"),
    ("交互2/IMG_2614.PNG", "s3b_left_girl.png", None, "opaque"),
    ("交互2/IMG_2619.PNG", "s3b_right_hand.png", None, "opaque"),
    ("交互2/IMG_2616.PNG", "s3b_towel.png", None, "opaque"),
    ("交互2/IMG_2617.PNG", "s3b_towel_face.png", None, "opaque"),
    ("交互2/IMG_2605.PNG", "s3b_right_drawers.png", None, "opaque"),
    # ---- 3.3 柜面浮现
    ("交互3/IMG_2620.PNG", "s3b_right_shelf.png", None, "opaque"),
    ("交互3/IMG_2621.PNG", "s3b_bottle.png", None, "opaque"),
    ("交互3/IMG_2622.PNG", "s3b_cap.png", None, "opaque"),
    ("交互3/IMG_2623.PNG", "s3b_candy.png", None, "opaque"),
    ("交互3/IMG_2624.PNG", "s3b_dim_block.png", (11, 8, 667, 358), "opaque"),
    ("交互3/IMG_2625.PNG", "s3b_bubble_33.png", (44, 42, 557, 313), "none"),
    # ---- 3.4 药
    ("交互4/IMG_2626.PNG", "s3b_left_palm.png", None, "opaque"),
    ("交互4/IMG_2627.PNG", "s3b_bubble_34.png", (25, 23, 538, 219), "solid_bubble"),
    # ---- 3.5 字块
    ("交互5/IMG_2602.PNG", "s3b_frame_tall.png", None, "none"),
    ("交互5/IMG_2629.PNG", "s3b_bubble_35.png", (5, 11, 588, 353), "none"),
    # 3.5 吃药之后的左格立绘（2026-11-07 补交）：落在 交互3/ 里，按原尺寸直接用。
    # 右侧 20px 是透明留白，场景里按 (-11, 3) 摆，人物正好居中在左格窗口里。
    ("交互3/吃药之后立绘.png", "s3b_left_girl_after.png", None, "opaque"),
    # ---- 3.6 台灯 / 拉绳
    ("交互6/IMG_2606.PNG", "s3b_lamp.png", None, "opaque"),
    # IMG_2607 是「细长杆 + 小椭圆坠」的独立拉绳稿，和 3.7 夜景里画的那根
    # 「短杆 + 大圆坠」不是同一支笔，等比缩放永远对不齐，画面会出现两个坠子。
    # 下面 _recut_pull_switch() 会把它替换成从夜景里逐像素裁出的同一根绳。
    ("交互6/IMG_2607.PNG", "s3b_pull_switch.png", None, "opaque"),
    # ---- 3.7 / 3.8
    ("交互7/IMG_2630.PNG", "s3b_left_bear.png", None, "opaque"),
    ("交互7/IMG_2631.PNG", "s3b_right_night.png", None, "opaque"),
    ("交互7/IMG_2634.PNG", "s3b_bubble_38.png", (338, 433, 962, 683), "none"),
]

# 3.4 的对话框原图里那层白只有 alpha 109（43%），压在床头柜上字会被木纹吃掉。
# 处理：亮部（亮度 > 150，也就是那层白）的 alpha 整体抬到不透明，描边（暗部）原样保留；
# 抬的时候按比例乘，边缘仍是软的。和第一关处理 dialog.PNG 是同一招。
BUBBLE_FILL = (250, 246, 236, 255)


def _solid_bubble(im: Image.Image) -> Image.Image:
    """把气泡内那层半透明白抬成不透明，墨线描边不动。"""
    import numpy as np

    a = np.array(im).astype(np.float32)
    rgb = a[..., :3]
    alpha = a[..., 3]
    bright = rgb.mean(axis=2) > 150.0
    # 内里的「白」是一个常数 alpha（这张是 109）；按它的中位数把整层白抬到 240，
    # 边缘那圈 0→109 的羽化会被同一个系数放大，边还是软的。
    solid = bright & (alpha > 40)
    if solid.any():
        level = float(np.median(alpha[solid]))
        scale = 240.0 / max(level, 1.0)
        alpha = np.where(bright, np.clip(alpha * scale, 0, 255), alpha)
        for i in range(3):
            rgb[..., i] = np.where(bright & (alpha > 0), BUBBLE_FILL[i], rgb[..., i])
    out = np.dstack([rgb, alpha]).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def convert(src_path: str, dstr: str, crop, mode: str) -> None:
    im = Image.open(src_path).convert("RGBA")
    if crop:
        im = im.crop(crop)
    if mode == "opaque":
        # 来源里本来是 JPG / 带灰底的图，alpha 统一拉满，避免半透明残留
        bg = Image.new("RGBA", im.size, (0, 0, 0, 0))
        bg.alpha_composite(im)
        im = bg
    if mode == "solid_bubble":
        im = _solid_bubble(im)
    os.makedirs(os.path.dirname(dstr), exist_ok=True)
    im.save(dstr)
    print("  %-34s %s" % (os.path.basename(dstr), "%dx%d" % im.size))


## 3.7 夜景里自带的那根台灯拉绳，局部范围（相对 s3b_right_night 左上角）：
## 杆 x≈129..140 / y≈176..212，圆坠 x≈120..148 / y≈212..236。
## 裁一塊 44×94、中心 (134,206) 的方图；夜景摆在屏幕 (640,20)，
## 所以这张图居中摆在 (774,226)、scale 1 时，每个像素都和背景那根完全重合。
CORD_CROP = (112, 159, 156, 253)


def _recut_pull_switch() -> None:
    import numpy as np
    import cv2

    night = os.path.join(DST, "s3b_right_night.png")
    out = os.path.join(DST, "s3b_pull_switch.png")
    rgb = np.array(Image.open(night).convert("RGB").crop(CORD_CROP))
    h, w = rgb.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w]
    # 裁图内相对坐标：杆 x15..30 / y14..56，圆坠中心 (22,65)、半径 16x15。
    # 只有绳体不透明，四周全透 —— 否则会挡住 z=6 的高亮柔光，出现方形暗斑。
    rod = ((xx >= 15) & (xx <= 30) & (yy >= 14) & (yy <= 56)).astype(np.float32)
    knob = ((((xx - 22) / 16.0) ** 2 + ((yy - 65) / 15.0) ** 2) <= 1.0).astype(np.float32)
    mask = np.maximum(rod, knob) * 255.0
    mask = np.clip(cv2.GaussianBlur(mask, (0, 0), 0.8), 0, 255).astype(np.uint8)
    Image.fromarray(np.dstack([rgb, mask]), "RGBA").save(out)
    print("  %-34s %s (从夜景自带拉绳重裁 + 绳体蒙版)" % (
        os.path.basename(out), "%dx%d" % (w, h)))


def main() -> int:
    if not os.path.isdir(SRC):
        print("找不到素材包：", SRC)
        return 1
    print("落盘到", DST)
    for rel, name, crop, mode in MAP:
        src = os.path.join(SRC, rel.replace("/", os.sep))
        if not os.path.exists(src):
            print("  缺文件:", rel)
            return 1
        convert(src, os.path.join(DST, name), crop, mode)
    # MAP 全部落盘完，才有夜景可裁
    _recut_pull_switch()
    print("完成：%d 张" % len(MAP))
    return 0


if __name__ == "__main__":
    sys.exit(main())
