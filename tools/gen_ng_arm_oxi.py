# -*- coding: utf-8 -*-
"""生成「已戴好血氧仪」的手臂幕背景（第十一轮，改用美术提供的画稿）。

做法：用户画稿（clip_user_src.png，1280x720，夹子已画在手指上）与 IMG_2663
手部逐像素对齐，但床栏以上背景被画成白色。这里只搬「新图比旧图暗」的像素
（= 画上去的夹子、牙齿、导线），背景全部保留 2663 原样，换图前后除夹子外
零差异。

2026-11-08 起三幕垫 2640 墙背景：**必须保留 IMG_2663 的 alpha**（顶部透空区
透出墙+插座）。旧版 convert("RGB") 丢 alpha → 产物整幅不透明黑底，夹好之后
顶部黑带把墙盖死。搬运到的夹子像素强制 alpha=255，夹子压在透空区边缘的
那一圈不会被 2663 的透空切掉。

用法：
    python tools/gen_ng_arm_oxi.py            # 生成 + 打印差异统计
    python tools/gen_ng_arm_oxi.py --preview  # 额外导出局部放大预览
"""
import sys
from PIL import Image
import numpy as np

BASE = "assets/art/n_office_stage1/交互3/IMG_2663.PNG"
USER = "assets/art/n_office_stage1/交互3/clip_user_src.png"
OUT = "assets/art/n_office_stage1/交互3/IMG_2663_OXI.PNG"
DIFF_T = 25   # 新图比旧图暗超过该值 → 认为是画上去的夹子/导线
GROW = 3      # 暗像素膨胀半径，把夹子轮廓/高光一并搬过去，防破洞

base_im = Image.open(BASE).convert("RGBA")
base_alpha = np.array(base_im)[..., 3].copy()
a = np.array(base_im.convert("RGB")).astype(np.int32)
b = np.array(Image.open(USER).convert("RGB")).astype(np.int32)
assert a.shape == b.shape

dark_new = (b.mean(axis=2) - a.mean(axis=2)) < -DIFF_T
# 区域护栏：只搬夹子/导线所在的竖条（x 600..1000），画稿其余地方的
# JPG 噪点一律不搬（会在浅色床面上留下暗色尘点）。
guard = np.zeros_like(dark_new)
guard[100:720, 600:1000] = True
dark_new &= guard
out = a.copy()
out[dark_new] = b[dark_new]
moved = dark_new.copy()

# 简易膨胀（不依赖 scipy）：暗像素 3px 邻域内一并取新图
if GROW > 0:
    grown = dark_new.copy()
    for _ in range(GROW):
        grown[1:, :] |= grown[:-1, :]
        grown[:-1, :] |= grown[1:, :]
        grown[:, 1:] |= grown[:, :-1]
        grown[:, :-1] |= grown[:, 1:]
    # 膨胀区只搬「新图不是纯白背景」的像素，防止把白背景糊进来
    not_bg = b.mean(axis=2) < 215
    sel = grown & not_bg
    out[sel] = b[sel]
    moved |= sel

# 夹子是实物，压在 2663 透空区边缘也要完整：搬运像素一律不透明
alpha = base_alpha.copy()
alpha[moved] = 255
Image.fromarray(np.dstack([out.astype(np.uint8), alpha.astype(np.uint8)])).save(OUT)

d = np.abs(a - out).mean(axis=2)
m = d > 2
ys, xs = np.where(m)
print("与 IMG_2663 差异: %.2f%%  bbox x %d..%d y %d..%d"
      % (100 * m.sum() / m.size, xs.min(), xs.max(), ys.min(), ys.max()))
same_alpha = 100 * (alpha == base_alpha).mean()
print("alpha 与 2663 一致: %.2f%%（不一致=搬运的夹子像素）" % same_alpha)

if "--preview" in sys.argv:
    im = Image.open(OUT).convert("RGB")
    im.crop((640, 80, 960, 360)).resize((960, 840), Image.LANCZOS).save(
        "docs/shots/arm_oxi_preview.png")
    im.crop((600, 100, 980, 720)).save("docs/shots/arm_oxi_1to1.png")
    print("preview saved")
