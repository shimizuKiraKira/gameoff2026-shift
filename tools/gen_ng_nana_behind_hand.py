# -*- coding: utf-8 -*-
"""二周目第一关「手放下」段：奶奶俯身的两张整幅画稿原本整张叠在横幅上，
会把横幅里病人带血氧夹的手、条纹手臂、以及糖糖抬起的手臂一起盖住。

本脚本从 IMG_2670（手放下横幅）里抠出「人这边」的剪影，在奶奶的画稿上开
对应的镂空，让横幅里的手/手臂从洞里透出来（读作「奶奶在后面托着」）：

  - 病人的手 + 血氧夹 + 糖糖的手臂/手：封闭区域内部 + 向外一圈墨线
    （切口藏在剪影自己的黑轮廓线下，看不出接缝）；
  - 病人的条纹手臂：逐列找手臂上缘轮廓线（一条细墨线，y≈330..345，左段与
    黑色阴影楔形融合），从这条线往下开横带。线上方的床面折线（y≈296..299，
    贯穿全宽）、灰条、阴影楔形上部、导线粗段都留在洞外 —— 奶奶在床沿前面。

产出（同画布 1280x720，位置与原素材一一对应）：
  assets/art/n_office_stage1/交互4/IMG_2674_behind.PNG
  assets/art/n_office_stage1/交互4/IMG_2675_behind.PNG

  python tools/gen_ng_nana_behind_hand.py            # 烤两张 _behind.PNG
  python tools/gen_ng_nana_behind_hand.py --preview  # 另存合成预览到 .tmp_analysis
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, 'assets', 'art', 'n_office_stage1', u'交互4')

BANNER = os.path.join(ART, 'IMG_2670.PNG')      # 手放下横幅（病人手臂在这里面）
SRC_2674 = os.path.join(ART, 'IMG_2674.PNG')    # 奶奶的手（要开洞）
SRC_2675 = os.path.join(ART, 'IMG_2675.PNG')    # 奶奶的衣袖/身（要开洞）
OUT_2674 = os.path.join(ART, 'IMG_2674_behind.PNG')
OUT_2675 = os.path.join(ART, 'IMG_2675_behind.PNG')

INK_LUM = 200        # 亮度低于它算墨线（手臂上缘线较浅，取宽一点）
RING_DILATE = 10     # 手部剪影从封闭区域向外抓轮廓线的半径（px）
SCAN_Y0 = 318        # 手臂上缘扫描起点（跳过床沿折线 296..299 和高处的导线）
SCAN_Y1 = 470
THIN_RUN = 9         # 轮廓线算「细线」的最大厚度（px）；导线/阴影楔形更粗
WEDGE_X1 = 345       # 阴影楔形与袖子上缘融合段的右界：这段直接用粗块底端
ARM_BAND_X0 = 0      # 手臂横带的 x 范围（只在实际 alpha 处生效）
ARM_BAND_X1 = 1040   # 手指右缘之外是纯床面，不开横带
ARM_BAND_Y1 = 460    # 横带下界（衣袖只到 449；再往下由手部剪影接管）


def build_hole_mask():
    base = np.array(Image.open(BANNER).convert('RGB')).astype(np.float32)
    lum = base[:, :, 0] * 0.299 + base[:, :, 1] * 0.587 + base[:, :, 2] * 0.114
    ink = lum < INK_LUM

    # --- 1) 手部剪影：病人手+夹子、糖糖手臂/手的封闭区域 + 外圈墨线
    interior = ndimage.binary_fill_holes(ink) & ~ink
    labels, n = ndimage.label(interior)
    sel = np.zeros_like(interior)
    for i in range(1, n + 1):
        comp = labels == i
        cys, cxs = np.where(comp)
        if cxs.min() > 620 and cys.min() > 240:      # 病人手 + 糖糖手臂
            sel |= comp
        elif cxs.min() > 400 and cys.min() > 400:    # 糖糖的手
            sel |= comp
    hand_hole = sel | (ink & ndimage.binary_dilation(sel, iterations=RING_DILATE))

    # --- 2) 手臂横带：逐列从 SCAN_Y0 往下找手臂上缘轮廓线，从线往下开洞。
    #     轮廓线是「细」墨线；更粗的（导线、阴影楔形余部）跳过 —— 若粗块之后
    #     70px 内出现细线就取细线顶端，否则取粗块底端（阴影楔形与袖子上缘
    #     融合的那段）。找不到任何墨线的列（纯床面）不开洞。
    h, w = ink.shape

    def column_runs(x):
        out, s = [], None
        col = ink[SCAN_Y0:SCAN_Y1, x]
        for i, v in enumerate(col):
            if v and s is None:
                s = i
            elif not v and s is not None:
                out.append((SCAN_Y0 + s, SCAN_Y0 + i - 1))
                s = None
        if s is not None:
            out.append((SCAN_Y0 + s, SCAN_Y1 - 1))
        return out

    arm_top = np.full(w, SCAN_Y1, dtype=np.int32)   # 默认不开洞
    for x in range(w):
        runs = column_runs(x)
        if not runs:
            continue
        r0 = runs[0]
        if x <= WEDGE_X1:
            # 阴影楔形与袖子上缘融成一条粗墨块，它的底端就是袖子上缘
            arm_top[x] = r0[1] + 1
            continue
        if r0[1] - r0[0] + 1 <= THIN_RUN:
            arm_top[x] = r0[0]
            continue
        for r1 in runs[1:]:
            if r1[1] - r1[0] + 1 <= THIN_RUN and r1[0] - r0[1] <= 70:
                arm_top[x] = r1[0]
                break
        else:
            arm_top[x] = r0[1] + 1
    # 单列抖动抹平（袖口 795 处的真实台阶会被略微圆化，可接受）
    smooth = ndimage.median_filter(arm_top, size=15)
    arm_top = np.where(arm_top < SCAN_Y1, smooth, arm_top)

    ys = np.arange(h).reshape(h, 1)
    arm_band = (ys >= arm_top.reshape(1, w)) & (ys < ARM_BAND_Y1)
    arm_band[:, :ARM_BAND_X0] = False
    arm_band[:, ARM_BAND_X1:] = False

    return hand_hole | arm_band


def main():
    hole = build_hole_mask()
    print('hole px:', int(hole.sum()))
    for src_path, out_path in ((SRC_2674, OUT_2674), (SRC_2675, OUT_2675)):
        src = np.array(Image.open(src_path).convert('RGBA'))
        out = src.copy()
        out[:, :, 3] = np.where(hole, 0, src[:, :, 3])
        cut = int((hole & (src[:, :, 3] > 0)).sum())
        Image.fromarray(out).save(out_path)
        print('%s -> %s  (cut %d px)' % (os.path.basename(src_path),
                                         os.path.basename(out_path), cut))

    if '--preview' in sys.argv:
        base = Image.open(BANNER).convert('RGBA')
        comp = Image.alpha_composite(base, Image.open(OUT_2675))
        comp = Image.alpha_composite(comp, Image.open(OUT_2674))
        comp.convert('RGB').save(os.path.join(ROOT, '.tmp_analysis',
                                              'preview_nana_behind.png'))
        Image.fromarray((hole * 255).astype(np.uint8)).save(
            os.path.join(ROOT, '.tmp_analysis', 'preview_nana_hole.png'))
        print('preview saved')


if __name__ == '__main__':
    main()
