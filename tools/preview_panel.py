# -*- coding: utf-8 -*-
"""放风筝关左格拼合预览（开发用，不参与游戏）。

把 level_memory_07.tscn 里那几个人物的坐标复刻一遍，直接合成一张 1280×720 的预览图，
用来快速调「交互3 举着风筝」与「交互4 线轴 + 手 + 线」的摆位 —— 不用每次开引擎。

  python3 tools/preview_panel.py            # 出 图3(举着风筝) 与 图4(放线) 两张
"""
import math
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "assets", "art")
OUT = os.path.join(os.environ.get("TEMP", "."), "kite_preview")

W, H = 1280, 720
PANEL_W = 523

# ---------------------------------------------------------------- 摆位参数
# 图 3「举着风筝」：手 + 线轴（交互3）、风筝（交互4）、风筝线（交互3）
HOLD_HAND_POS = (-8.0, 350.0)
HOLD_HAND_SCALE = 0.95
HOLD_KITE_POS = (182.0, 192.0)
HOLD_KITE_SCALE = 0.78
HOLD_STRING_FROM = (367.0, 421.0)
NEEDLE_POS = (292.0, 540.0)
NEEDLE_SCALE = 0.38
NEEDLE_ROT = -0.18

# 图 4「正式放线」：线轴 + 手 + 线（交互4）
FLY_REEL_POS = (185.0, 570.0)
FLY_REEL_SCALE = 0.72
FLY_HAND_POS = (249.0, 610.0)
FLY_HAND_SCALE = 0.90
FLY_HAND_ROT = 0.0
STRING_FROM = (478.0, 516.0)
KITE_POS = (1000.0, 158.0)
KITE_SCALE = 0.62
KITE_TAIL = (66.0, 140.0)


def load(name):
    return Image.open(os.path.join(ART, name)).convert("RGBA")


def place(canvas, img, pos, scale=1.0, rot=0.0, center=True, flip_h=False):
    """按 Godot 的 Sprite2D 约定把贴图摆上去：
    pos 是原点（center=True 时贴图中心在 pos，否则贴图左上角在 pos）；
    rot 为弧度、正值 = 画面上的顺时针（y 轴向下）。"""
    im = img
    if flip_h:
        im = im.transpose(Image.FLIP_LEFT_RIGHT)
    # 局部像素 -> 屏幕的逆变换（PIL 的 AFFINE 是「输出反查输入」）
    ca, sa = math.cos(rot), math.sin(rot)
    sc = max(1e-6, scale)
    if center:
        # 贴图中心在 pos 上：先按缩放量把中心偏移转到位，再换算成左上角
        cx = im.width / 2.0 * sc
        cy = im.height / 2.0 * sc
        px = pos[0] - (cx * ca - cy * sa)
        py = pos[1] - (cx * sa + cy * ca)
    else:
        px, py = pos[0], pos[1]
    a = ca / sc
    b = sa / sc
    c = (-ca * px - sa * py) / sc
    d = -sa / sc
    e = ca / sc
    f = (sa * px - ca * py) / sc
    layer = im.transform((W, H), Image.AFFINE, (a, b, c, d, e, f), Image.BICUBIC)
    canvas.alpha_composite(layer)


def fit_line(a_local, b_local, a_pos, b_pos):
    """一根线的贴图要摆成正好连住两点：返回 (pos, scale, rot)。"""
    v = (b_local[0] - a_local[0], b_local[1] - a_local[1])
    w = (b_pos[0] - a_pos[0], b_pos[1] - a_pos[1])
    sc = math.hypot(*w) / max(1e-3, math.hypot(*v))
    ang = math.atan2(w[1], w[0]) - math.atan2(v[1], v[0])
    ca, sa = math.cos(ang), math.sin(ang)
    px = a_local[0] * sc
    py = a_local[1] * sc
    return (a_pos[0] - (px * ca - py * sa), a_pos[1] - (px * sa + py * ca)), sc, ang


def base_canvas():
    cv = Image.new("RGBA", (W, H), (255, 255, 255, 255))
    place(cv, load("kc_sky.png"), (0, 0), center=False)
    place(cv, load("kc_half_sky.png"), (0, 0), center=False, flip_h=True)
    place(cv, load("kc_panel.png"), (0, 0), center=False)
    place(cv, load("kc_split.png"), (468, 0), center=False)
    return cv


def draw_hold():
    cv = base_canvas()
    kite = load("kc_my_kite.png")
    place(cv, kite, HOLD_KITE_POS, HOLD_KITE_SCALE)
    line = load("kc_string_hold.png")
    w = line.width
    tail = (HOLD_KITE_POS[0] + KITE_TAIL[0] * HOLD_KITE_SCALE,
            HOLD_KITE_POS[1] + KITE_TAIL[1] * HOLD_KITE_SCALE)
    pos, sc, rot = fit_line((w - 14.0, 497.0), (w - 341.0, 0.0), HOLD_STRING_FROM, tail)
    place(cv, line, pos, sc, rot, center=False, flip_h=True)
    place(cv, load("kc_hand_kite.png"), HOLD_HAND_POS, HOLD_HAND_SCALE, center=False)
    place(cv, load("kc_needle.png"), NEEDLE_POS, NEEDLE_SCALE, NEEDLE_ROT)
    place(cv, load("ui_sketch_frame_kite.png"), (0, 0), center=False)
    return cv


def draw_fly():
    cv = base_canvas()
    place(cv, load("kc_fly_reel.png"), FLY_REEL_POS, FLY_REEL_SCALE)
    place(cv, load("kc_fly_hand.png"), FLY_HAND_POS, FLY_HAND_SCALE, FLY_HAND_ROT)
    place(cv, load("kc_my_kite.png"), KITE_POS, KITE_SCALE)
    tail = (KITE_POS[0] + KITE_TAIL[0] * KITE_SCALE, KITE_POS[1] + KITE_TAIL[1] * KITE_SCALE)
    line = load("kc_fly_string.png")
    pos, sc, rot = fit_line((0.0, 529.0), (454.0, 17.0), STRING_FROM, tail)
    place(cv, line, pos, sc, rot, center=False)
    place(cv, load("ui_sketch_frame_kite.png"), (0, 0), center=False)
    return cv


def main():
    os.makedirs(OUT, exist_ok=True)
    draw_hold().save(os.path.join(OUT, "hold.png"))
    draw_fly().save(os.path.join(OUT, "fly.png"))
    print("->", OUT)


if __name__ == "__main__":
    main()
