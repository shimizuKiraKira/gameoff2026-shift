#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《甜梦》第三大关「睡吧」双格版式的占位素材生成器。

按《第一周目第三关示意图提示词》重做：整屏被切成左右两格漫画，
左格是躺在床上的糖糖，右格是床头柜那一列；底色黑纸，格子是暖白纸面。

产出到 assets/art/stage3b/（前缀 s3b_），由 scripts/art/Stage3bAssets.gd 登记。
全部为占位级：构图、位置、大小、热区是准的，细节留给正式美术替换。

用法：
    python3 tools/gen_stage3b_assets.py
"""

from __future__ import annotations

import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "assets", "art", "stage3b")

SS = 2  # 超采样倍数：画完再缩小，线才不锯齿

PAPER = (247, 242, 232)
PAPER_DIM = (238, 231, 218)
INK = (43, 38, 34)
INK_SOFT = (74, 66, 58)
SKIN = (243, 218, 202)
SKIN_SHADE = (228, 197, 178)
HAIR = (104, 78, 58)
QUILT = (241, 232, 216)
WOOD = (176, 138, 99)
WOOD_LIGHT = (205, 174, 138)
WOOD_DARK = (128, 96, 66)

RNG = random.Random(20261106)


def new_canvas(w: int, h: int, bg=None) -> Image.Image:
    img = Image.new("RGBA", (w * SS, h * SS), bg if bg else (0, 0, 0, 0))
    return img


def save(img: Image.Image, name: str, w: int, h: int) -> None:
    img = img.resize((w, h), Image.LANCZOS)
    path = os.path.join(OUT_DIR, name + ".png")
    img.save(path)
    print("  ->", os.path.relpath(path, ROOT))


def wobble(points, amp=1.6, step=1):
    """给折线加一点点手抖，别让占位线看起来像 CAD。"""
    out = []
    for i, p in enumerate(points):
        if i % step == 0:
            out.append((p[0] + RNG.uniform(-amp, amp), p[1] + RNG.uniform(-amp, amp)))
        else:
            out.append(p)
    return out


def sketch_line(draw: ImageDraw.ImageDraw, points, color=INK, width=3, amp=1.4):
    pts = [(x * SS, y * SS) for x, y in wobble(points, amp)]
    draw.line(pts, fill=color + (255,), width=int(width * SS), joint="curve")


def sketch_ellipse(draw, cx, cy, rx, ry, fill=None, outline=INK, width=3, amp=1.0):
    pts = []
    n = 44
    for i in range(n + 1):
        a = i / n * math.tau
        k = 1.0 + RNG.uniform(-amp, amp) / max(rx, ry)
        pts.append(((cx + math.cos(a) * rx * k) * SS, (cy + math.sin(a) * ry * k) * SS))
    if fill:
        draw.polygon(pts, fill=fill + (255,))
    if outline:
        draw.line(pts, fill=outline + (255,), width=int(width * SS), joint="curve")


def irregular_rect(w, h, wob=0.022, n=128, pad=14):
    """不规则圆角矩形轮廓：超椭圆打底，再用几条低频正弦轻轻推拉半径。
    关键是「低频」—— 逐点随机会在拐角处抽出尖刺，看着像渲染错误而不是手画。"""
    phase = [RNG.uniform(0, math.tau) for _ in range(3)]
    pts = []
    for i in range(n):
        t = i / n * math.tau
        cx = math.copysign(abs(math.cos(t)) ** 0.55, math.cos(t))
        cy = math.copysign(abs(math.sin(t)) ** 0.55, math.sin(t))
        k = 1.0 + wob * math.sin(3 * t + phase[0]) \
                + wob * 0.6 * math.sin(5 * t + phase[1]) \
                + wob * 0.35 * math.sin(9 * t + phase[2])
        pts.append((pad + (cx * k * 0.5 + 0.5) * w, pad + (cy * k * 0.5 + 0.5) * h))
    return pts


def soft_shadow(img: Image.Image, blurbox, color=(0, 0, 0, 60), blur=12):
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    d.rectangle(blurbox, fill=color)
    layer = layer.filter(ImageFilter.GaussianBlur(blur * SS))
    img.alpha_composite(layer)


# --------------------------------------------------------------------- 左格：糖糖


def _draw_left_girl(img: Image.Image) -> None:
    w, h = 564, 652
    d = ImageDraw.Draw(img)

    # 枕头
    d.rectangle([(8 * SS, 26 * SS), ((w - 8) * SS, 250 * SS)], fill=PAPER_DIM + (255,))
    sketch_line(d, [(8, 250), (150, 262), (300, 254), (556, 262)], amp=2.0)
    sketch_line(d, [(10, 28), (150, 40), (300, 30), (554, 42)], amp=2.0)

    # 头发：一团铺在枕头上，不跟脸同心 —— 同心的两圈椭圆会变成一个「救生圈」
    sketch_ellipse(d, 262, 224, 188, 162, fill=HAIR, outline=INK, width=4)
    # 两侧垂下来的发绺，把头型拉成不规则的形状
    for sx, tipx, tipy in ((150, 96, 392), (382, 440, 384)):
        d.polygon([((sx - 34) * SS, 216 * SS), ((sx + 34) * SS, 216 * SS),
                   (tipx * SS, tipy * SS)], fill=HAIR + (255,))
    sketch_line(d, [(150, 226), (120, 320), (96, 392)], width=4, amp=1.6)
    sketch_line(d, [(382, 226), (412, 318), (440, 384)], width=4, amp=1.6)
    # 脸
    sketch_ellipse(d, 268, 250, 150, 138, fill=SKIN, outline=INK, width=3)
    # 刘海：额头上两道弧，压住发际线
    sketch_line(d, [(140, 196), (190, 158), (268, 148), (346, 160), (394, 200)], width=4, amp=1.2)
    sketch_line(d, [(150, 196), (152, 240)], width=3, amp=0.6)
    sketch_line(d, [(386, 198), (384, 242)], width=3, amp=0.6)
    d.polygon([(140 * SS, 200 * SS), (188 * SS, 158 * SS), (268 * SS, 148 * SS),
               (346 * SS, 160 * SS), (394 * SS, 202 * SS),
               (372 * SS, 214 * SS), (268 * SS, 186 * SS), (164 * SS, 216 * SS)],
              fill=HAIR + (255,))
    # 闭着的眼睛
    sketch_line(d, [(196, 264), (232, 276), (266, 264)], width=3, amp=0.5)
    sketch_line(d, [(300, 262), (336, 274), (368, 262)], width=3, amp=0.5)
    # 鼻 / 嘴
    sketch_line(d, [(274, 290), (280, 304), (270, 308)], width=2, amp=0.4)
    sketch_line(d, [(248, 332), (272, 338), (296, 330)], width=3, amp=0.4)
    # 腮红（占位：一块浅浅的暖色）
    blush = Image.new("RGBA", img.size, (0, 0, 0, 0))
    bd = ImageDraw.Draw(blush)
    bd.ellipse([(168 * SS, 298 * SS), (232 * SS, 332 * SS)], fill=(226, 160, 148, 90))
    bd.ellipse([(312 * SS, 296 * SS), (376 * SS, 330 * SS)], fill=(226, 160, 148, 90))
    blush = blush.filter(ImageFilter.GaussianBlur(6 * SS))
    img.alpha_composite(blush)

    # 发烧的红痕：示意图 3.2 / 3.3 左格里额头上的那几道红
    fever = Image.new("RGBA", img.size, (0, 0, 0, 0))
    fd = ImageDraw.Draw(fever)
    for x0, y0, x1, y1 in ((182, 226, 174, 252), (214, 222, 208, 250),
                           (330, 224, 338, 252), (356, 228, 366, 250)):
        fd.line([(x0 * SS, y0 * SS), (x1 * SS, y1 * SS)], fill=(198, 74, 62, 210),
                width=int(4 * SS))
    fever = fever.filter(ImageFilter.GaussianBlur(0.8 * SS))
    img.alpha_composite(fever)

    # 脖子 / 下巴以下的被子
    d.rectangle([(0, 452 * SS), (w * SS, h * SS)], fill=QUILT + (255,))
    sketch_line(d, [(0, 456), (120, 470), (280, 462), (430, 474), (564, 464)], width=4, amp=1.8)
    sketch_line(d, [(60, 540), (200, 552), (360, 542), (520, 556)], width=2, color=INK_SOFT, amp=1.6)
    # 双手放在被子上的轮廓
    sketch_ellipse(d, 150, 520, 62, 34, fill=SKIN, outline=INK, width=3)
    sketch_ellipse(d, 392, 524, 62, 34, fill=SKIN, outline=INK, width=3)

    # 四边压一点暗，让它像一张纸而不是一块色块
    edge = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ed = ImageDraw.Draw(edge)
    for i in range(18):
        a = int(26 * (1 - i / 18))
        ed.rectangle([(i * SS, i * SS), ((w - i) * SS, (h - i) * SS)], outline=(90, 78, 64, a),
                     width=1 * SS)
    img.alpha_composite(edge)


def make_left_girl():
    """3.2–3.6 的左格：糖糖躺在床上，额头上几道红。"""
    w, h = 564, 652
    img = new_canvas(w, h, PAPER + (255,))
    _draw_left_girl(img)
    save(img, "s3b_left_girl", w, h)


def make_left_bear():
    """3.7 的左格：换一张 —— 同一张床上，糖糖身边多了一只泰迪熊。

    提示词：「左侧变化…注意此时主角身边有个泰迪熊，不过你生成个占位图就行，
    也就是左边的就是个图片，和前面不是同一张图」。所以这是一张独立贴图，
    不是往场景里再摆一个精灵 —— 换图才能让它跟女孩一起被同一层滤镜压暗。
    """
    w, h = 564, 652
    img = new_canvas(w, h, PAPER + (255,))
    _draw_left_girl(img)
    d = ImageDraw.Draw(img)

    # 泰迪熊：坐在枕头右端，头露出被子，两只耳朵压在枕头上沿
    FUR = (170, 128, 92)
    FUR_L = (196, 158, 120)
    sketch_ellipse(d, 470, 96, 26, 24, fill=FUR, outline=INK, width=3)   # 左耳
    sketch_ellipse(d, 534, 100, 24, 22, fill=FUR, outline=INK, width=3)  # 右耳
    sketch_ellipse(d, 502, 150, 52, 48, fill=FUR_L, outline=INK, width=4)  # 头
    sketch_ellipse(d, 496, 186, 24, 16, fill=(238, 226, 210), outline=INK, width=2)  # 口鼻
    d.ellipse([(486 * SS, 140 * SS), (496 * SS, 150 * SS)], fill=INK + (255,))
    d.ellipse([(512 * SS, 140 * SS), (522 * SS, 150 * SS)], fill=INK + (255,))
    # 身体与两条腿（被被子截住）
    sketch_ellipse(d, 496, 272, 62, 60, fill=FUR, outline=INK, width=4)
    sketch_ellipse(d, 452, 316, 24, 20, fill=FUR, outline=INK, width=3)
    sketch_ellipse(d, 540, 316, 24, 20, fill=FUR, outline=INK, width=3)
    # 一只搭在被子上的手
    sketch_ellipse(d, 430, 268, 26, 18, fill=FUR_L, outline=INK, width=3)
    sketch_line(d, [(470, 230), (498, 226), (526, 232)], width=3, color=INK_SOFT, amp=1.0)

    save(img, "s3b_left_bear", w, h)


def _chaikin(pts, iters: int = 2):
    """闭合折线的圆角化：反复切角，手指尖、指缝自然变圆。
    直接手写一圈采样点更精确，但改一处就得重算整圈；切角法只要给关键点。"""
    for _ in range(iters):
        out = []
        n = len(pts)
        for i in range(n):
            x0, y0 = pts[i]
            x1, y1 = pts[(i + 1) % n]
            out.append((x0 * 0.75 + x1 * 0.25, y0 * 0.75 + y1 * 0.25))
            out.append((x0 * 0.25 + x1 * 0.75, y0 * 0.25 + y1 * 0.75))
        pts = out
    return pts


def make_left_palm():
    """3.4：左格换成摊开的掌心（视角贴得很近，掌根被裁掉一截）。"""
    w, h = 564, 652
    img = new_canvas(w, h, PAPER + (255,))
    d = ImageDraw.Draw(img)

    key = [
        (90, 660), (52, 556), (36, 468), (30, 420),       # 掌根左沿 + 拇指外鼓
        (60, 372), (104, 352),
        (118, 340), (118, 246), (152, 196), (186, 246),   # 食指
        (186, 340), (196, 352), (202, 352),
        (202, 206), (236, 156), (270, 206),               # 中指
        (270, 340), (280, 352), (286, 352),
        (286, 220), (320, 170), (354, 220),               # 无名指
        (354, 340), (364, 352), (370, 352),
        (370, 264), (402, 216), (434, 264),               # 小指
        (434, 340),
        (452, 344), (502, 392), (518, 470), (486, 566), (420, 646),
        (300, 690), (180, 682),
    ]
    pts = _chaikin(wobble(key, 1.1), 2)
    poly = [(x * SS, y * SS) for x, y in pts]
    d.polygon(poly, fill=SKIN + (255,))
    d.line(poly + [poly[0]], fill=INK + (255,), width=int(3.2 * SS), joint="curve")

    # 掌纹：两条浅浅的横弧（点的 y 先下降再回升，别做成 V 字，否则像箭头）
    sketch_line(d, [(196, 472), (242, 452), (288, 448), (334, 456), (374, 476)],
                width=3, color=SKIN_SHADE, amp=1.0)
    sketch_line(d, [(206, 524), (248, 508), (290, 506), (332, 514), (368, 532)],
                width=3, color=SKIN_SHADE, amp=1.0)

    save(img, "s3b_left_palm", w, h)


# --------------------------------------------------------------------- 右格：柜子


def make_right_hand():
    """3.2：右格上半 —— 妈妈的手攥着毛巾从床边伸进来。

    透明底：这只手要压在可拖的毛巾上面（z 比它高一层），带纸色底会把毛巾
    盖掉一块，看起来像布被裁了一刀。
    """
    w, h = 604, 300
    img = new_canvas(w, h, None)
    d = ImageDraw.Draw(img)

    # 手腕从右侧画面外伸进来
    sketch_line(d, [(604, 86), (470, 100), (368, 128)], width=26)
    sketch_ellipse(d, 392, 148, 96, 68, fill=SKIN, outline=INK, width=4)
    # 四指扣住毛巾的右上角。毛巾本身不画在这里 —— 它是可拖的交互件（s3b_towel），
    # 在场景里 z 比这只手低一层，画进贴图就变成两条毛巾了。
    # 手指要比毛巾右缘再往外探出去一点，否则整只手都藏在布后面，只剩一截手腕。
    for i in range(4):
        x = 318 + i * 42
        sketch_ellipse(d, x, 132, 24, 58, fill=SKIN, outline=INK, width=3)

    save(img, "s3b_right_hand", w, h)


def make_right_shelf():
    """右格：柜子台面（一条横贯的边 + 木纹）。透明底，叠在格子上。"""
    w, h = 604, 652
    img = new_canvas(w, h, None)
    d = ImageDraw.Draw(img)

    top = 300
    # 台面板
    d.rectangle([(0, top * SS), (w * SS, (top + 34) * SS)], fill=WOOD_LIGHT + (255,))
    d.rectangle([(0, (top + 34) * SS), (w * SS, (top + 52) * SS)], fill=WOOD_DARK + (255,))
    sketch_line(d, [(0, top), (160, top - 4), (330, top + 2), (470, top - 3), (604, top + 1)],
                width=4, amp=1.6)
    sketch_line(d, [(0, top + 52), (604, top + 52)], width=3, color=WOOD_DARK, amp=1.2)

    save(img, "s3b_right_shelf", w, h)


def make_right_drawers():
    """右格下半 —— 抽屉（三层，把手画成小弧）。"""
    w, h = 604, 400
    img = new_canvas(w, h, PAPER + (255,))
    d = ImageDraw.Draw(img)

    d.rectangle([(20 * SS, 0), ((w - 20) * SS, h * SS)], fill=WOOD_LIGHT + (255,))
    for i, y in enumerate((16, 146, 276)):
        sketch_line(d, [(24, y), (300, y - 3), (580, y + 2)], width=4, amp=1.6)
        sketch_ellipse(d, 302, y + 66, 26, 18, fill=None, outline=INK, width=3)
    sketch_line(d, [(24, 396), (580, 396)], width=4, amp=1.2)
    sketch_line(d, [(20, 0), (22, 400)], width=4, amp=1.2)
    sketch_line(d, [(584, 0), (582, 400)], width=4, amp=1.2)

    save(img, "s3b_right_drawers", w, h)


# --------------------------------------------------------------------- 3.2 / 3.4 两件道具
#
# 旧的 stage3/s3_towel.png 与 s3_pill.png 几乎是纯白、没有描边 —— 压在暖白纸面上
# 跟背景糊成一片。这两件在这一关是「要被看见、要被点」的东西，所以另出一版：
# 毛巾加一圈淡灰描边与一道折痕，药片按示意图 3.5 画成红色。


def make_towel():
    w, h = 232, 168
    img = new_canvas(w, h, None)
    d = ImageDraw.Draw(img)

    # 叠起来的布：超椭圆打底（跟气泡同一套轮廓），别用切角法 —— 四个点切完是个鹅卵石
    body = irregular_rect(w - 30, h - 26, wob=0.02)
    poly = [(x * SS, y * SS) for x, y in body]
    d.polygon(poly, fill=(253, 252, 249, 255))
    d.line(poly + [poly[0]], fill=(150, 152, 158, 255), width=int(3 * SS), joint="curve")
    # 折痕：两条淡线，让它像一块叠过的布而不是一张纸
    sketch_line(d, [(34, 66), (120, 58), (206, 68)], width=3, color=(178, 180, 186), amp=1.2)
    sketch_line(d, [(34, 104), (124, 98), (204, 108)], width=3, color=(198, 200, 206), amp=1.2)

    save(img, "s3b_towel", w, h)


def make_pill():
    w, h = 84, 50
    img = new_canvas(w, h, None)
    d = ImageDraw.Draw(img)

    # 红色胶囊（示意图 3.5：掌心里那粒红的）
    sketch_ellipse(d, 42, 25, 34, 17, fill=(198, 72, 60), outline=(126, 40, 34), width=3)
    sketch_line(d, [(42, 10), (42, 40)], width=3, color=(126, 40, 34), amp=0.5)
    # 一点高光
    hi = Image.new("RGBA", img.size, (0, 0, 0, 0))
    hd = ImageDraw.Draw(hi)
    hd.ellipse([(18 * SS, 14 * SS), (40 * SS, 24 * SS)], fill=(255, 214, 206, 120))
    hi = hi.filter(ImageFilter.GaussianBlur(2 * SS))
    img.alpha_composite(hi)

    save(img, "s3b_pill", w, h)


# --------------------------------------------------------------------- 3.1 灯斑


def make_lamp_glow():
    """3.1：黑屏左上角那块边缘波动的白亮矩形，中间是灯罩的仰视。"""
    w, h = 420, 340
    img = new_canvas(w, h, None)

    # 白亮矩形（边缘波动）
    mask = Image.new("L", (w * SS, h * SS), 0)
    md = ImageDraw.Draw(mask)
    pts = []
    n = 96
    for i in range(n):
        t = i / n * math.tau
        cx = math.copysign(abs(math.cos(t)) ** 0.35, math.cos(t))
        cy = math.copysign(abs(math.sin(t)) ** 0.35, math.sin(t))
        k = 1.0 + 0.016 * math.sin(t * 7.0) + RNG.uniform(-0.008, 0.008)
        pts.append((w * SS * 0.5 + cx * w * SS * 0.46 * k,
                    h * SS * 0.5 + cy * h * SS * 0.44 * k))
    md.polygon(pts, fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(3 * SS))

    white = Image.new("RGBA", (w * SS, h * SS), (255, 253, 246, 255))
    img.paste(white, (0, 0), mask)

    d = ImageDraw.Draw(img)
    # 灯罩口：一个偏心的黑圈 + 里面更亮的一圈
    cx, cy, r = w * 0.47, h * 0.52, 92
    sketch_ellipse(d, cx, cy, r, r * 0.94, fill=None, outline=(28, 26, 24), width=4, amp=0.6)
    sketch_ellipse(d, cx + 4, cy + 4, r * 0.72, r * 0.68, fill=None, outline=(28, 26, 24),
                   width=3, amp=0.8)

    # 外扩的柔光
    glow = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.rectangle([(w * 0.18 * SS, h * 0.16 * SS), (w * 0.82 * SS, h * 0.86 * SS)],
                 fill=(255, 250, 236, 120))
    glow = glow.filter(ImageFilter.GaussianBlur(26 * SS))
    out = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    out.alpha_composite(glow)
    out.alpha_composite(img)
    save(out, "s3b_lamp_glow", w, h)


# --------------------------------------------------------------------- 气泡


def make_bubble(name: str, w: int, h: int, filled: bool, stroke: int = 6):
    pad = 14
    W, H = w + pad * 2, h + pad * 2
    img = new_canvas(W, H, None)
    d = ImageDraw.Draw(img)

    pts = [(x * SS, y * SS) for x, y in irregular_rect(w, h, wob=0.018, n=128, pad=pad)]
    if filled:
        d.polygon(pts, fill=(253, 250, 242, 255))
        # 外沿一圈柔和的暗边，让白块在黑底上不飘
        edge = Image.new("RGBA", img.size, (0, 0, 0, 0))
        ed = ImageDraw.Draw(edge)
        ed.line(pts + [pts[0]], fill=(210, 200, 184, 120), width=int((stroke + 3) * SS),
                joint="curve")
        edge = edge.filter(ImageFilter.GaussianBlur(3 * SS))
        base = Image.new("RGBA", img.size, (0, 0, 0, 0))
        base.alpha_composite(edge)
        base.alpha_composite(img)
        img = base
        d = ImageDraw.Draw(img)
        d.polygon(pts, fill=(253, 250, 242, 255))
        d.line(pts + [pts[0]], fill=(38, 34, 30, 255), width=int(stroke * SS), joint="curve")
    else:
        # 只描边：黑底上的一道白线（气球内部还是黑的）
        d.line(pts + [pts[0]], fill=(255, 253, 246, 255), width=int(stroke * SS), joint="curve")
        inner = [(x, y) for x, y in pts]
        d.line(inner + [inner[0]], fill=(255, 253, 246, 210),
               width=int(max(1, stroke - 4) * SS), joint="curve")

    save(img, name, W, H)


def make_warm_glow():
    """3.7：台灯的暖光（加法混合用，黑底透明）。"""
    w, h = 520, 520
    img = new_canvas(w, h, None)
    d = ImageDraw.Draw(img)
    d.ellipse([(w * 0.1 * SS, h * 0.12 * SS), (w * 0.9 * SS, h * 0.88 * SS)],
              fill=(255, 226, 158, 210))
    img = img.filter(ImageFilter.GaussianBlur(30 * SS))
    save(img, "s3b_warm_glow", w, h)


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    print("生成第三关双格版式占位素材 ->", os.path.relpath(OUT_DIR, ROOT))
    make_left_girl()
    make_left_bear()
    make_left_palm()
    make_right_hand()
    make_right_shelf()
    make_right_drawers()
    make_towel()
    make_pill()
    make_lamp_glow()
    make_warm_glow()
    make_bubble("s3b_bubble_31", 430, 150, filled=True)
    make_bubble("s3b_bubble_33", 470, 160, filled=False)
    make_bubble("s3b_bubble_34", 330, 120, filled=True)
    make_bubble("s3b_bubble_35", 520, 210, filled=True)
    make_bubble("s3b_bubble_38", 560, 150, filled=True)
    print("完成。")


if __name__ == "__main__":
    main()
