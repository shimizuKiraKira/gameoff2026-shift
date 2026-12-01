# -*- coding: utf-8 -*-
"""生成第一关「八音盒 · 五个八分音符」的占位贴图（独立 PNG，可同名替换）。

用法（需要 numpy + Pillow）：
    python tools/gen_note_art.py

只产出 assets/art/ui_note_eighth.png 一张，不动 gen_art.py 的其它素材 ——
正式美术进场时按同名覆盖即可，代码与热区都不用改。

造型：倾斜的实心符头 + 竖直符干 + 一个向右下弯的符尾（八分音符）。
配色：奶油色符身 + 暖金轮廓 + 一圈很淡的金色外发光，
      所以在浅米色墙面与棕色地板上都看得清。
"""

from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "art"

S = 4                      # 超采样倍数
W, H = 96, 120             # 最终尺寸

BODY = (1.000, 0.965, 0.874)      # 奶油色符身
EDGE = (0.722, 0.506, 0.259)      # 暖金轮廓
GLOW = (0.965, 0.760, 0.420)      # 外发光


def bezier(p0, p1, p2, p3, t: float):
    u = 1.0 - t
    return (u * u * u * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t * t * t * p3[0],
            u * u * u * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t * t * t * p3[1])


def build_mask() -> Image.Image:
    mask = Image.new("L", (W * S, H * S), 0)
    d = ImageDraw.Draw(mask)

    # ---- 符头：椭圆先转 -22°，再贴回左下
    pad = 44
    head = Image.new("L", (pad * 2 * S, pad * 2 * S), 0)
    hd = ImageDraw.Draw(head)
    hc = (pad * S, pad * S)
    hd.ellipse([hc[0] - 21 * S, hc[1] - 14.5 * S, hc[0] + 21 * S, hc[1] + 14.5 * S], fill=255)
    head = head.rotate(-22.0, resample=Image.BICUBIC, center=hc)
    mask.paste(head, (int(33 * S) - hc[0], int(92 * S) - hc[1]), head)

    # ---- 符干：从符头右缘竖到顶部
    d.rectangle([50.5 * S, 20.0 * S, 58.5 * S, 93.0 * S], fill=255)

    # ---- 符尾：一条由粗到细、向右下弯的钩
    p0, p1, p2, p3 = (57.0, 22.0), (74.0, 19.0), (91.0, 33.0), (85.0, 52.0)
    steps = 120
    for i in range(steps + 1):
        t = i / float(steps)
        x, y = bezier(p0, p1, p2, p3, t)
        r = (5.6 * (1.0 - t) ** 1.35 + 1.5) * S
        d.ellipse([x * S - r, y * S - r, x * S + r, y * S + r], fill=255)

    return mask


def compose(mask: Image.Image) -> Image.Image:
    m = np.asarray(mask, np.float32) / 255.0

    # 轮廓：原 mask 减去腐蚀后的 mask
    er = mask.filter(ImageFilter.MinFilter(13))
    edge = np.clip(m - np.asarray(er, np.float32) / 255.0, 0.0, 1.0)

    # 外发光：模糊后压弱
    blur = mask.filter(ImageFilter.GaussianBlur(5.5 * S))
    ga = np.asarray(blur, np.float32) / 255.0 * 0.62

    rgb = np.zeros((H * S, W * S, 3), np.float32)
    a = np.zeros((H * S, W * S), np.float32)

    def over(col, alpha):
        nonlocal rgb, a
        c = np.array(col, np.float32)[None, None, :]
        al = alpha[..., None]
        rgb = rgb * (1.0 - al) + c * al
        a = a * (1.0 - alpha) + alpha

    over(GLOW, ga)
    over(BODY, m)
    over(EDGE, edge)

    out = np.zeros((H * S, W * S, 4), np.uint8)
    out[..., :3] = np.clip(rgb * 255.0, 0, 255).astype(np.uint8)
    out[..., 3] = np.clip(a * 255.0, 0, 255).astype(np.uint8)
    img = Image.fromarray(out, "RGBA").resize((W, H), Image.LANCZOS)
    return img


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    img = compose(build_mask())
    path = OUT / "ui_note_eighth.png"
    img.save(path)
    print("  %-24s %dx%d" % (path.name, img.width, img.height))


if __name__ == "__main__":
    main()
