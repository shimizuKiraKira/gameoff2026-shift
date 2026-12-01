# -*- coding: utf-8 -*-
"""生成「过场云」—— 只给云转场用，不参与场景布景。

为什么不用素材包那张 kc_cloud：
  那张云已经被拿去当「天空里的布景云」了（图 1 的天、图 3 右侧那朵）。
  同一个形状再横穿一次屏幕，玩家看到的就是「刚才那朵云飘走了」，而不是「画面换了一张」。

做法：一堆椭圆叠成云团 → 高斯模糊成软边 → 上白下淡青的竖向渐变 → 四周再补一圈
半透明柔光，扫过纸白格时能把换图的缝糊住。
输出 1100×780 的直通 alpha PNG，场景里按需缩放。
"""
import os

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "art", "kc_cloud_soft.png")

W, H = 1100, 780

# (cx, cy, rx, ry)：从下往上堆，下面宽、上面鼓，才像一朵而不是一条棉花
PADS = [
    (120, 520, 110),
    (300, 520, 130),
    (480, 520, 140),
    (680, 520, 135),
    (830, 520, 120),
    (950, 540, 100),
    (200, 470, 150),
    (360, 430, 170),
    (540, 400, 195),
    (715, 425, 168),
    (875, 470, 145),
    (430, 350, 120),
    (620, 340, 128),
    (760, 375, 100),
]


def cloud_mask() -> Image.Image:
    m = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(m)
    for cx, cy, r in PADS:
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=255)
    m = m.filter(ImageFilter.GaussianBlur(16))
    # 软边保留，但中间要压实：不然扫过纸白格时只是「一层雾」，
    # 底下的手和线轴照样透出来，换图的缝就白遮了。
    lut = []
    for v in range(256):
        k = v / 255.0
        k = 0.0 if k < 0.06 else min(1.0, (k - 0.06) / 0.62) ** 0.85
        lut.append(int(round(k * 255)))
    return m.point(lut)


def main() -> None:
    mask = cloud_mask()
    # 竖向渐变：顶上纯白，底部带一点天空的淡青，云才有体积
    grad = Image.new("RGB", (1, H))
    px = grad.load()
    for y in range(H):
        k = y / float(H - 1)
        px[0, y] = (
            int(243 - 57 * k ** 0.8),
            int(252 - 38 * k ** 0.8),
            int(255 - 28 * k ** 0.8),
        )
    body = grad.resize((W, H)).convert("RGBA")
    body.putalpha(mask)

    # 外圈柔光：把云边再糊开一圈，扫过画面时不留硬边
    glow = mask.filter(ImageFilter.GaussianBlur(42))
    glow = glow.point(lambda v: int(v * 0.40))
    glow_img = Image.new("RGBA", (W, H), (236, 246, 251, 0))
    glow_img.putalpha(glow)

    out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    out.alpha_composite(glow_img)
    out.alpha_composite(body)
    out.save(OUT, "PNG")
    bbox = out.getchannel("A").getbbox()
    print("->", OUT, out.size, "alpha bbox", bbox)


if __name__ == "__main__":
    main()
