# -*- coding: utf-8 -*-
"""NG1 粗墨线纸白气泡贴图生成器。

从现有手绘气泡派生：描边加粗约 4~6px、填充改米白纸色，保留原轮廓与尾巴方向。
生成的 PNG 需要再跑 `godot --headless --path . --import` 才能让 Godot 识别。

    python tools/gen_ng1_bubble_ink.py
"""
import os
from PIL import Image, ImageFilter
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "assets", "art")


def ink(src_rel, out_rel, thicken=2, fill=(255, 253, 244), fill_alpha=255, body_thr=200):
    src_path = os.path.join(ART, src_rel)
    out_path = os.path.join(ART, out_rel)
    src = Image.open(src_path).convert("RGBA")
    arr = np.array(src).copy()
    a = arr[:, :, 3]
    lum = arr[:, :, :3].astype(np.float32).mean(axis=2)

    # 描边：原图暗像素 → 膨胀 thicken 像素（只在本体 alpha 内加粗，不溢出轮廓）
    stroke = ((lum < 140) & (a > 40)).astype(np.uint8) * 255
    mask = Image.fromarray(stroke).filter(ImageFilter.MaxFilter(thicken * 2 + 1))
    st = np.array(mask) > 0
    if fill is not None:
        body = (a > body_thr) & ~st
        arr[body, :3] = fill
        arr[body, 3] = fill_alpha
    ink_px = st & (a > 10)
    arr[ink_px, :3] = (28, 27, 25)
    arr[ink_px, 3] = 255

    Image.fromarray(arr, "RGBA").save(out_path)
    print("saved", out_rel, Image.open(out_path).size)


def main():
    # 大泡 / 小泡：不透明纸白填充，保留左下 / 右侧尾巴
    ink("n_office_stage1/交互6/IMG_2695.PNG", "n_office_stage1/交互6/IMG_2695_ink.png")
    ink("n_office_stage1/交互6/IMG_2693.PNG", "n_office_stage1/交互6/IMG_2693_ink.png")
    # 关底省略号：只加粗描边，不填米白（继续透出背景）
    ink("n_office_stage1/交互6/IMG_2693.PNG", "n_office_stage1/交互6/IMG_2693_ink_outline.png", fill=None)
    # 柜子格半透明长条：填充 alpha 保持 175（柜线要能透出来）
    ink("office_stage2/交互1/dialogueBox.PNG", "office_stage2/交互1/dialogueBox_ink.png",
        thicken=2, fill=(255, 253, 244), fill_alpha=175, body_thr=100)
    # 关底护士白框按用户 12-01 确认保持原样，不生成加粗版。


if __name__ == "__main__":
    main()
