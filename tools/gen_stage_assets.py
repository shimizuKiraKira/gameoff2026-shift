#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《甜梦》第一关 · 策划书对齐新增素材生成器（零第三方依赖）。

为什么单独一个脚本：tools/gen_art.py / gen_audio.py 依赖 numpy + pillow，
在没装这两个包的环境里跑不起来。这里只用标准库（zlib / struct / wave / math /
random）产出这一轮新加的四件占位素材，风格与既有占位保持一致（柔边、低饱和）。

产出：
    assets/art/prop_nana.png    坐在院子里摇扇子的奶奶（占位级）
    assets/art/prop_fan.png     蒲扇（给奶奶摇的那把）
    assets/audio/sfx_beep.wav   监护仪的轻「滴」声
    assets/audio/sfx_cloth.wav  布料摩擦声

用法：
    python3 tools/gen_stage_assets.py

换正式美术时同名同画布尺寸覆盖即可，代码与场景不需要动。
"""

import math
import os
import random
import struct
import wave
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART_DIR = os.path.join(ROOT, "assets", "art")
AUDIO_DIR = os.path.join(ROOT, "assets", "audio")

SR = 44100


# --------------------------------------------------------------------- PNG

def write_png(path, w, h, buf):
    """buf: bytearray，长度 w*h*4，RGBA8。"""
    stride = w * 4
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        raw += buf[y * stride:(y + 1) * stride]

    def chunk(tag, data):
        out = struct.pack(">I", len(data)) + tag + data
        return out + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    png = (b"\x89PNG\r\n\x1a\n"
           + chunk(b"IHDR", ihdr)
           + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
           + chunk(b"IEND", b""))
    with open(path, "wb") as f:
        f.write(png)
    print("  art  ->", os.path.relpath(path, ROOT))


class Canvas:
    """极简 float RGBA 画布：只支持叠加填充的椭圆 / 矩形 / 圆角矩形。"""

    def __init__(self, w, h):
        self.w = w
        self.h = h
        self.px = [0.0] * (w * h * 4)

    def _blend(self, i, r, g, b, a):
        if a <= 0.0:
            return
        p = self.px
        da = p[i + 3]
        oa = a + da * (1.0 - a)
        if oa <= 0.0:
            return
        for k, v in enumerate((r, g, b)):
            p[i + k] = (v * a + p[i + k] * da * (1.0 - a)) / oa
        p[i + 3] = oa

    def ellipse(self, cx, cy, rx, ry, color, alpha=1.0, feather=1.6):
        r, g, b = color
        x0 = max(0, int(cx - rx - 2))
        x1 = min(self.w, int(cx + rx + 3))
        y0 = max(0, int(cy - ry - 2))
        y1 = min(self.h, int(cy + ry + 3))
        for y in range(y0, y1):
            dy = (y + 0.5 - cy) / max(ry, 1e-6)
            for x in range(x0, x1):
                dx = (x + 0.5 - cx) / max(rx, 1e-6)
                d = math.sqrt(dx * dx + dy * dy)
                # 用「到边缘的像素距离」做柔边，接近真实抗锯齿
                edge = (1.0 - d) * min(rx, ry)
                cov = max(0.0, min(1.0, edge / feather + 0.5))
                if cov > 0.0:
                    self._blend((y * self.w + x) * 4, r, g, b, cov * alpha)

    def rect(self, x0, y0, x1, y1, color, alpha=1.0, feather=1.0):
        self.ellipse((x0 + x1) * 0.5, (y0 + y1) * 0.5,
                     (x1 - x0) * 0.5, (y1 - y0) * 0.5, color, alpha, feather)

    def to_bytes(self):
        out = bytearray(self.w * self.h * 4)
        for i in range(self.w * self.h):
            j = i * 4
            out[j] = max(0, min(255, int(self.px[j] * 255.0 + 0.5)))
            out[j + 1] = max(0, min(255, int(self.px[j + 1] * 255.0 + 0.5)))
            out[j + 2] = max(0, min(255, int(self.px[j + 2] * 255.0 + 0.5)))
            out[j + 3] = max(0, min(255, int(self.px[j + 3] * 255.0 + 0.5)))
        return out


NA = (0.0, 0.0, 0.0)


def make_nana():
    """坐在小凳上的奶奶，微微侧向左（朝矮桌）。柔边、低对比，和现有占位一个调子。"""
    c = Canvas(240, 400)

    skin = (0.96, 0.86, 0.77)
    skin_lit = (1.0, 0.92, 0.84)
    shirt = (0.72, 0.79, 0.86)
    shirt_dark = (0.60, 0.68, 0.77)
    skirt = (0.46, 0.51, 0.63)
    skirt_dark = (0.38, 0.43, 0.55)
    hair = (0.88, 0.88, 0.90)
    hair_dark = (0.78, 0.79, 0.82)
    shoe = (0.36, 0.30, 0.27)

    # 凳子（先画，压在身子后面）
    c.rect(150, 318, 226, 330, (0.55, 0.44, 0.33), 0.95)
    c.rect(160, 328, 172, 384, (0.48, 0.38, 0.29), 0.9)
    c.rect(206, 328, 218, 384, (0.48, 0.38, 0.29), 0.9)

    # 腿 / 裙摆
    c.ellipse(132, 330, 92, 62, skirt, 1.0)
    c.ellipse(120, 356, 84, 40, skirt_dark, 0.85)
    # 脚
    c.ellipse(74, 382, 30, 13, shoe, 0.95)
    c.ellipse(150, 386, 26, 11, shoe, 0.8)

    # 上身
    c.ellipse(122, 232, 74, 92, shirt, 1.0)
    c.ellipse(104, 250, 58, 70, shirt_dark, 0.35)
    # 领口
    c.ellipse(122, 176, 26, 16, (0.86, 0.89, 0.93), 0.9)

    # 手臂（左臂伸出去递东西）
    c.ellipse(62, 250, 24, 58, shirt, 1.0)
    c.ellipse(52, 292, 20, 20, skin, 1.0)
    c.ellipse(46, 288, 15, 14, skin_lit, 0.7)
    c.ellipse(186, 246, 22, 54, shirt_dark, 0.95)
    c.ellipse(190, 288, 18, 17, skin, 1.0)

    # 脖子
    c.rect(110, 150, 136, 178, skin, 1.0)
    # 头
    c.ellipse(122, 112, 44, 48, skin, 1.0)
    c.ellipse(110, 100, 30, 30, skin_lit, 0.45)
    # 白发（先帽后髻）
    c.ellipse(122, 84, 50, 40, hair, 1.0)
    c.ellipse(150, 62, 22, 20, hair_dark, 0.9)
    c.ellipse(94, 74, 26, 22, hair, 0.85)
    # 眉眼（极简两点，不画嘴避免「假表情」）
    c.ellipse(106, 112, 4.0, 3.0, (0.42, 0.36, 0.32), 0.75, 0.9)
    c.ellipse(136, 112, 4.0, 3.0, (0.42, 0.36, 0.32), 0.75, 0.9)
    # 笑起来的腮红
    c.ellipse(100, 128, 11, 7, (0.98, 0.74, 0.68), 0.30, 3.0)
    c.ellipse(142, 128, 11, 7, (0.98, 0.74, 0.68), 0.30, 3.0)

    return c


def make_nana_face():
    """奶奶的半身像（对话框左边那一格）：同一套配色、同一种柔边，
    只取头肩、放大到 256×256 —— 直接 draw 进方形画框即可，不用再裁。"""
    c = Canvas(256, 256)

    paper = (0.99, 0.97, 0.92)
    skin = (0.96, 0.86, 0.77)
    skin_lit = (1.0, 0.92, 0.84)
    shirt = (0.72, 0.79, 0.86)
    shirt_dark = (0.62, 0.70, 0.79)
    hair = (0.90, 0.90, 0.92)
    hair_dark = (0.79, 0.80, 0.83)
    ink = (0.40, 0.34, 0.30)

    # 底：一格温纸色，四角稍微压一点，画框边才不空
    c.rect(0, 0, 256, 256, paper, 1.0)
    c.ellipse(128, 300, 150, 110, (0.95, 0.92, 0.85), 0.55, 24.0)

    # 肩与领口
    c.ellipse(128, 296, 122, 92, shirt, 1.0, 2.2)
    c.ellipse(128, 272, 66, 34, shirt_dark, 0.5, 3.0)
    c.ellipse(128, 224, 40, 17, (0.93, 0.94, 0.95), 0.95, 2.0)
    # 脖子
    c.rect(110, 168, 146, 210, skin, 1.0, 2.0)
    c.ellipse(128, 190, 22, 16, (0.91, 0.79, 0.70), 0.45, 4.0)

    # 头
    c.ellipse(128, 134, 70, 76, skin, 1.0, 2.0)
    c.ellipse(108, 122, 44, 44, skin_lit, 0.35, 6.0)
    # 白发：一顶盖到眉线以上的发帽，耳侧两缕，右上一个髻
    c.ellipse(128, 68, 76, 42, hair, 1.0, 2.2)
    c.ellipse(62, 142, 13, 28, hair, 0.9, 2.2)
    c.ellipse(194, 142, 13, 28, hair_dark, 0.85, 2.2)
    c.ellipse(186, 40, 26, 23, hair_dark, 0.95, 2.2)
    c.ellipse(180, 34, 15, 11, hair, 0.55, 4.0)
    # 额前几缕（压到眉线为止）
    c.ellipse(106, 96, 28, 8, hair, 0.8, 5.0)
    c.ellipse(152, 94, 24, 7, hair, 0.65, 5.0)

    # 眉与闭着的笑眼
    c.ellipse(100, 120, 16, 2.4, hair_dark, 0.8, 1.4)
    c.ellipse(156, 120, 16, 2.4, hair_dark, 0.8, 1.4)
    c.ellipse(100, 142, 14, 3.2, ink, 0.62, 1.2)
    c.ellipse(156, 142, 14, 3.2, ink, 0.62, 1.2)
    # 鼻尖一点
    c.ellipse(128, 158, 5, 4, (0.90, 0.77, 0.68), 0.5, 2.0)
    # 笑（一条很细的弧）
    c.ellipse(128, 177, 10, 2.6, (0.74, 0.52, 0.47), 0.5, 1.2)
    # 腮红
    c.ellipse(86, 158, 17, 9, (0.98, 0.74, 0.68), 0.30, 6.0)
    c.ellipse(170, 158, 17, 9, (0.98, 0.74, 0.68), 0.30, 6.0)

    return c


def make_fan():
    """蒲扇：扁圆扇面 + 木柄。原点中心 = 扇面中心，方便绕手腕做「摇」。"""
    c = Canvas(110, 130)
    stalk = (0.48, 0.34, 0.21)
    straw = (0.90, 0.80, 0.57)
    straw_lit = (0.96, 0.88, 0.68)
    straw_dark = (0.76, 0.63, 0.41)

    # 柄（先画，被扇面压住一截）
    c.rect(51, 66, 59, 126, stalk, 0.98)
    c.rect(48, 120, 62, 127, stalk, 0.9)
    # 扇面：扁圆，比正圆更像蒲扇
    c.ellipse(55, 42, 49, 38, straw, 1.0)
    c.ellipse(44, 26, 27, 19, straw_lit, 0.55)
    c.ellipse(56, 62, 40, 15, straw_dark, 0.30)
    # 扇骨：几道很淡的竖纹
    for i in range(5):
        c.ellipse(55.0 + (i - 2) * 17.0, 44, 1.3, 33, straw_dark, 0.13, 0.8)
    # 扇面外缘一圈包边
    c.ellipse(55, 42, 49, 38, straw_dark, 0.16, 5.0)

    return c


# --------------------------------------------------------------------- WAV

def write_wav(path, samples):
    peak = max(1e-9, max(abs(s) for s in samples))
    scale = 0.82 / peak
    frames = bytearray()
    for s in samples:
        v = int(max(-1.0, min(1.0, s * scale)) * 32767)
        frames += struct.pack("<h", v)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(bytes(frames))
    print("  audio->", os.path.relpath(path, ROOT))


def make_beep():
    """监护仪的「滴」：很短的纯音，起音极快、尾巴干净，音量交给 AudioDirector 管。"""
    dur = 0.11
    n = int(SR * dur)
    f = 1046.5  # C6
    out = []
    for i in range(n):
        t = i / SR
        att = min(1.0, t / 0.004)
        dec = math.exp(-t * 34.0)
        env = att * dec
        s = math.sin(2 * math.pi * f * t) * 0.82
        s += math.sin(2 * math.pi * f * 2.0 * t) * 0.10
        s += math.sin(2 * math.pi * f * 3.0 * t) * 0.03
        out.append(s * env)
    # 末尾 4ms 淡出，避免爆音
    tail = int(SR * 0.004)
    for i in range(tail):
        out[-1 - i] *= i / tail
    return out


def make_cloth():
    """布料摩擦：带通噪声 + 一点低频手感，0.3 秒。"""
    dur = 0.32
    n = int(SR * dur)
    rnd = random.Random(20261025)

    # 一阶高通 → 一阶低通，粗带通到 ~450–4800Hz
    hp_a = math.exp(-2.0 * math.pi * 450.0 / SR)
    lp_a = math.exp(-2.0 * math.pi * 4800.0 / SR)
    hp_prev_x = 0.0
    hp_prev_y = 0.0
    lp_y = 0.0
    body = 0.0

    out = []
    for i in range(n):
        t = i / SR
        x = rnd.uniform(-1.0, 1.0)
        # high-pass
        y = hp_a * (hp_prev_y + x - hp_prev_x)
        hp_prev_x = x
        hp_prev_y = y
        # low-pass
        lp_y = lp_a * lp_y + (1.0 - lp_a) * y
        # 手感低频
        body = 0.94 * body + 0.06 * x
        s = lp_y * 1.0 + body * 0.35

        att = min(1.0, t / 0.012)
        dec = math.exp(-t * 9.0)
        swish = 0.75 + 0.25 * math.sin(2 * math.pi * 7.0 * t)
        out.append(s * att * dec * swish)

    tail = int(SR * 0.006)
    for i in range(tail):
        out[-1 - i] *= i / tail
    return out


# --------------------------------------------------------------------- main

def main():
    print("生成占位素材（零第三方依赖）…")
    write_png(os.path.join(ART_DIR, "prop_nana.png"), 240, 400,
              make_nana().to_bytes())
    write_png(os.path.join(ART_DIR, "ui_nana_face.png"), 256, 256,
              make_nana_face().to_bytes())
    write_png(os.path.join(ART_DIR, "prop_fan.png"), 110, 130,
              make_fan().to_bytes())
    write_wav(os.path.join(AUDIO_DIR, "sfx_beep.wav"), make_beep())
    write_wav(os.path.join(AUDIO_DIR, "sfx_cloth.wav"), make_cloth())
    print("完成。记得让 Godot 导入一次：--headless --import")


if __name__ == "__main__":
    main()
