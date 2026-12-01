# -*- coding: utf-8 -*-
"""睡吧关 3.1–3.8 的「实机对照图」。

输入只有两样：`docs/shots/v*.png`（tools/sleep_probe.gd 实跑拍的帧）和
`docs/shots/s3b_beats_sheet.png`（原来那张设计稿对照表）。
输出两张：

  docs/shots/s3b_beats_game.png     实机版对照表 —— 版式与设计稿那张一致，
                                    一拍照一张实机画面，左/右两格按相框内沿裁开
  docs/shots/s3b_beats_compare.png  设计稿 × 实机 并排，一眼看差在哪

用法：python tools/gen_sleep_beats_sheet.py
"""
from PIL import Image, ImageDraw, ImageFont
import datetime, os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHOTS = os.path.join(ROOT, "docs", "shots")
FONT = "C:/Windows/Fonts/msyh.ttc"
FONT_B = "C:/Windows/Fonts/msyhbd.ttc"

PAPER = (250, 248, 244)
INK = (26, 24, 22)
SUB = (128, 120, 110)
EDGE = (226, 219, 208)

# 相框内沿（v2_panels 实测）：左格 x 50–579、右格 x 666–1255，上下 y 23–696。
# 帧动过就要重新量，别让裁切把画面切歪。
BOX_L = (50, 23, 580, 697)
BOX_R = (666, 23, 1256, 697)

# 一拍照一帧。挑的是「这一拍演完、东西都在画面上」的那张，
# 不是转场半截 —— 转场图看着热闹，但对位没意义。
BEATS = [
    ("3.1", "黑场·天花板灯", "v1b_lamp_line1"),
    ("3.2", "妈妈的手·毛巾", "v2_panels"),
    ("3.3", "柜面浮现·右格压暗", "v3_cabinet_black"),
    ("3.4", "拧盖后·掌心", "v5_cap_off"),
    ("3.5", "变白·模糊·大对话框", "v7_words"),
    ("3.6", "台灯与八音盒", "v9a_key_face"),
    ("3.7", "夜色·抱熊", "v9_dim"),
    ("3.8", "白字·填词", "v10_words_float"),
]

H_FRAME = 352          # 每格统一高度，左右宽度按各自比例走
GAP_FRAME = 8
GAP_BEAT = 26
MARGIN = 34
LABEL_H = 22
LABEL_GAP = 7
ROW_GAP = 22
HEAD_H = 64
FOOT_H = 42


def font(size, bold=False):
    return ImageFont.truetype(FONT_B if bold else FONT, size)


def fit_height(im, h):
    w = round(im.width * h / im.height)
    return im.resize((w, h), Image.LANCZOS)


def framed(im):
    """给每格压一道极浅的边，免得画到纸色的地方看不出格子在哪。"""
    out = Image.new("RGB", (im.width + 2, im.height + 2), EDGE)
    out.paste(im, (1, 1))
    return out


def build_game_sheet(path_out):
    lw = round((BOX_L[2] - BOX_L[0]) * H_FRAME / (BOX_L[3] - BOX_L[1]))
    rw = round((BOX_R[2] - BOX_R[0]) * H_FRAME / (BOX_R[3] - BOX_R[1]))
    beat_w = lw + GAP_FRAME + rw + 2
    rows = (len(BEATS) + 1) // 2
    W = MARGIN * 2 + beat_w * 2 + GAP_BEAT
    H = HEAD_H + rows * (LABEL_H + LABEL_GAP + H_FRAME + 2 + ROW_GAP) + FOOT_H

    sheet = Image.new("RGB", (W, H), PAPER)
    d = ImageDraw.Draw(sheet)

    d.text((MARGIN, 22), "「睡吧」3.1–3.8 · 实机对照", font=font(26, True), fill=INK)
    stamp = datetime.datetime.now().strftime("%Y-%m-%d %H:%M")
    right = "1280×720 · tools/sleep_probe.gd 实跑 · 未修图 · " + stamp
    tw = d.textlength(right, font=font(13))
    d.text((W - MARGIN - tw, 32), right, font=font(13), fill=SUB)

    for i, (no, name, shot) in enumerate(BEATS):
        col, row = i % 2, i // 2
        x0 = MARGIN + col * (beat_w + GAP_BEAT)
        y0 = HEAD_H + row * (LABEL_H + LABEL_GAP + H_FRAME + 2 + ROW_GAP)

        d.text((x0, y0), f"{no} {name}", font=font(16, True), fill=INK)
        src = shot + ".png"
        sw = d.textlength(src, font=font(11))
        d.text((x0 + beat_w - sw, y0 + 5), src, font=font(11), fill=SUB)

        im = Image.open(os.path.join(SHOTS, shot + ".png")).convert("RGB")
        left = framed(fit_height(im.crop(BOX_L), H_FRAME))
        right_ = framed(fit_height(im.crop(BOX_R), H_FRAME))
        ty = y0 + LABEL_H + LABEL_GAP
        sheet.paste(left, (x0, ty))
        sheet.paste(right_, (x0 + left.width + GAP_FRAME, ty))

    note = ("每拍取一帧实机画面；左右两格按相框内沿裁切"
            f"（左 {BOX_L[0]}–{BOX_L[2]-1}、右 {BOX_R[0]}–{BOX_R[2]-1}，y {BOX_L[1]}–{BOX_L[3]-1}）。"
            "格子尺寸与设计稿那张 s3b_beats_sheet.png 同一套，可逐拍对看。")
    d.text((MARGIN, H - FOOT_H + 12), note, font=font(12), fill=SUB)
    sheet.save(path_out)
    return sheet


def build_compare(ref_path, game_sheet, path_out):
    """按「拍」逐行拼：同一拍的参考与实机必须在同一条水平线上，
    所以不能把两张整表缩放后直接并排 —— 两张表的行高不同，越往下错得越多。"""
    ref = Image.open(ref_path).convert("RGB")
    col_w = 700
    pad, gap, head, cap, row_gap = 20, 26, 58, 32, 14

    # 两张表各自的「行」起止（参考图 4 行 × 380 高、行距 394；实机表见上面的常量）
    ref_rows = [(13 + i * 394, 13 + i * 394 + 380) for i in range(4)]
    pitch = LABEL_H + LABEL_GAP + H_FRAME + 2 + ROW_GAP
    game_rows = [(HEAD_H + i * pitch, HEAD_H + i * pitch + pitch - 2) for i in range(4)]

    def scaled(im, y0, y1):
        strip = im.crop((0, y0, im.width, y1))
        return strip.resize((col_w, round(strip.height * col_w / strip.width)), Image.LANCZOS)

    strips = []
    for i in range(4):
        strips.append((scaled(ref, *ref_rows[i]), scaled(game_sheet, *game_rows[i])))

    H = head + cap + sum(max(a.height, b.height) + row_gap for a, b in strips) + 26
    W = pad * 2 + col_w * 2 + gap
    sheet = Image.new("RGB", (W, H), PAPER)
    d = ImageDraw.Draw(sheet)

    d.text((pad, 16), "睡吧 3.1–3.8 · 设计稿 × 实机", font=font(24, True), fill=INK)
    stamp = datetime.datetime.now().strftime("%Y-%m-%d %H:%M")
    tw = d.textlength(stamp, font=font(12))
    d.text((W - pad - tw, 26), stamp, font=font(12), fill=SUB)

    d.text((pad, head), "参考 · 设计稿（s3b_beats_sheet.png）", font=font(15, True), fill=INK)
    d.text((pad + col_w + gap, head), "实机 · 当前构建", font=font(15, True), fill=INK)

    y = head + cap
    for a, b in strips:
        sheet.paste(a, (pad, y))
        sheet.paste(b, (pad + col_w + gap, y))
        y += max(a.height, b.height) + row_gap
    sheet.save(path_out)
    return sheet


if __name__ == "__main__":
    game = build_game_sheet(os.path.join(SHOTS, "s3b_beats_game.png"))
    print("s3b_beats_game.png", game.size)
    comp = build_compare(os.path.join(SHOTS, "s3b_beats_sheet.png"), game,
                         os.path.join(SHOTS, "s3b_beats_compare.png"))
    print("s3b_beats_compare.png", comp.size)
