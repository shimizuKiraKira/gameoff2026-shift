"""生成《甜梦》第一关的占位美术资源（全部为独立 PNG 文件，后续可直接替换）。

用法：
    python tools/gen_art.py

输出到 assets/art/：
    背景 4 张（房间 / 厨房 / 院子 / 蓝天草地）
    道具 15 张（八音盒、舞者、竹篮、西瓜、作业本、老花镜、纸页、四件衣物、
               木夹子、手、凉席、乌云三变体、红太阳）
    特效 4 张（柔光、光射线、星屑、光环）

全部为占位级：构图、比例、热区对齐是准的，细节留给正式美术替换。
"""

from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "art"
OUT.mkdir(parents=True, exist_ok=True)

RNG = np.random.default_rng(20261025)


# --------------------------------------------------------------------- 基础工具


def grad_rows(h: int, stops) -> np.ndarray:
    """按纵向 0..1 位置插值出每行颜色，stops = [(pos, (r,g,b)), ...]。"""
    pos = np.linspace(0.0, 1.0, h)
    cols = np.zeros((h, 3), np.float32)
    xs = [s[0] for s in stops]
    for ch in range(3):
        vs = [s[1][ch] for s in stops]
        cols[:, ch] = np.interp(pos, xs, vs)
    return cols


def vgrad(h: int, w: int, stops) -> np.ndarray:
    return np.repeat(grad_rows(h, stops)[:, None, :], w, axis=1)


def hgrad(h: int, w: int, stops) -> np.ndarray:
    cols = np.zeros((w, 3), np.float32)
    pos = np.linspace(0.0, 1.0, w)
    xs = [s[0] for s in stops]
    for ch in range(3):
        vs = [s[1][ch] for s in stops]
        cols[:, ch] = np.interp(pos, xs, vs)
    return np.repeat(cols[None, :, :], h, axis=0)


def radial(h: int, w: int, cx: float, cy: float, rx: float, ry: float | None = None) -> np.ndarray:
    ry = rx if ry is None else ry
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    return np.sqrt(((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2)


def smoothstep(a, b, v: np.ndarray) -> np.ndarray:
    t = np.clip((v - a) / np.maximum(np.asarray(b, np.float32) - np.asarray(a, np.float32), 1e-6),
                0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def fbm(h: int, w: int, octaves: int = 5, base: int = 4, seed: int = 1) -> np.ndarray:
    rng = np.random.default_rng(seed)
    out = np.zeros((h, w), np.float32)
    amp, total = 1.0, 0.0
    for o in range(octaves):
        ch = max(2, base * (2 ** o))
        cw = max(2, int(ch * w / max(h, 1)))
        g = (rng.random((ch, cw)) * 255).astype(np.uint8)
        im = Image.fromarray(g).resize((w, h), Image.BICUBIC)
        out += np.asarray(im, np.float32) / 255.0 * amp
        total += amp
        amp *= 0.52
    return out / total


def over(base: np.ndarray, layer: np.ndarray, alpha: np.ndarray) -> np.ndarray:
    a = alpha[..., None]
    return base * (1.0 - a) + layer * a


def screen(base: np.ndarray, layer: np.ndarray) -> np.ndarray:
    return 255.0 - (255.0 - base) * (255.0 - layer) / 255.0


def to_img(arr: np.ndarray) -> Image.Image:
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8))


def bloom(arr: np.ndarray, radius: float, strength: float) -> np.ndarray:
    im = to_img(arr).filter(ImageFilter.GaussianBlur(radius))
    return np.clip(arr + (np.asarray(im, np.float32) - arr) * strength, 0, 255)


def vignette(arr: np.ndarray, strength: float = 0.22) -> np.ndarray:
    h, w = arr.shape[:2]
    d = radial(h, w, w * 0.5, h * 0.48, w * 0.72, h * 0.72)
    v = smoothstep(0.55, 1.15, d)[..., None]
    return arr * (1.0 - v * strength)


def save(img: Image.Image, name: str) -> None:
    path = OUT / name
    img.save(path, optimize=True)
    print(f"  {name:<26} {img.size[0]}x{img.size[1]}")


def save_rgba(img: Image.Image, name: str) -> None:
    save(img.convert("RGBA"), name)


# --------------------------------------------------------------------- 背景：蓝天草地


def cloud_field(H: int, W: int, specs, seed: int = 3) -> np.ndarray:
    """用一簇簇软圆堆出积云轮廓：没有 fbm 阈值那种横平竖直的硬边。"""
    rng = np.random.default_rng(seed)
    out = np.zeros((H, W), np.float32)
    yy = np.mgrid[0:H, 0:W][0].astype(np.float32)
    xx = np.mgrid[0:H, 0:W][1].astype(np.float32)
    for cx_t, cy_t, rx_t, ry_t, n, strength in specs:
        cx, cy = cx_t * W, cy_t * H
        rx, ry = rx_t * W, ry_t * H
        for _ in range(n):
            ox = rng.normal(0.0, 0.42) * rx
            oy = rng.normal(0.0, 0.26) * ry
            r = ry * rng.uniform(0.55, 1.05)
            x0 = max(0, int(cx + ox - r * 1.6))
            x1 = min(W, int(cx + ox + r * 1.6) + 1)
            y0 = max(0, int(cy + oy - r * 1.6))
            y1 = min(H, int(cy + oy + r * 1.6) + 1)
            if x1 <= x0 or y1 <= y0:
                continue
            dx = (xx[y0:y1, x0:x1] - (cx + ox)) / r
            dy = (yy[y0:y1, x0:x1] - (cy + oy)) / (r * 0.80)
            d = np.sqrt(dx * dx + dy * dy)
            blob = np.clip(1.0 - d, 0.0, 1.0) ** 0.55
            np.maximum(out[y0:y1, x0:x1], blob * strength, out=out[y0:y1, x0:x1])
    return out


def make_sky_grass(w: int = 1280, h: int = 720, seed: int = 7,
                   horizon_t: float = 0.555) -> Image.Image:
    """接近照片的蓝天草地：层积云 + 远树线 + 景深草场 + 逆光草尖。

    1280x720 的构图，先用 2 倍分辨率画再降采样，草叶边缘才不会发锯齿。
    """
    ss = 2
    W, H = w * ss, h * ss
    horizon = int(H * horizon_t)
    field_h = H - horizon
    rng = np.random.default_rng(seed)

    # ---------------- 天空
    sky = vgrad(H, W, [
        (0.00, (54, 122, 194)),
        (0.16, (74, 148, 214)),
        (0.34, (118, 182, 226)),
        (0.46, (176, 214, 236)),
        (0.555, (216, 234, 240)),
        (1.00, (216, 234, 240)),
    ])
    sx, sy = W * 0.755, H * 0.115
    d_sun = radial(H, W, sx, sy, W * 0.40, W * 0.40)
    glow = np.exp(-(d_sun * 1.5) ** 2) * 0.30 + np.exp(-(d_sun * 5.0) ** 2) * 0.55
    sky = sky + glow[..., None] * np.array([255, 244, 206], np.float32)

    # ---------------- 云：几团积云 + 远处薄云，靠上更稀疏
    cloud = np.zeros((H, W), np.float32)
    far_cloud = cloud_field(H, W, [
        (0.30, 0.10, 0.11, 0.030, 8, 0.35),
        (0.62, 0.07, 0.09, 0.024, 7, 0.30),
        (0.14, 0.16, 0.07, 0.020, 6, 0.28),
    ], seed + 5)
    cumulus = cloud_field(H, W, [
        (0.22, 0.20, 0.145, 0.075, 13, 0.95),
        (0.56, 0.145, 0.10, 0.052, 10, 0.80),
        (0.88, 0.235, 0.135, 0.062, 12, 0.85),
        (0.40, 0.075, 0.075, 0.030, 7, 0.45),
    ], seed + 9)
    cloud = np.maximum(far_cloud * 0.55, cumulus)
    cloud = np.asarray(to_img(cloud * 255).filter(ImageFilter.GaussianBlur(2.2 * ss)),
                       np.float32) / 255.0
    cloud = np.clip(cloud * 1.12, 0.0, 1.0)
    # 用「上移的自己」当受光参考：云顶亮、云底压成灰蓝，体积感才立得住
    lit = np.roll(cloud, -int(0.020 * H), axis=0)
    shade = (0.70 + 0.34 * smoothstep(0.10, 0.95, lit))[..., None]
    cool = np.array([230, 238, 248], np.float32)[None, None, :]
    warm_white = np.array([255, 253, 245], np.float32)[None, None, :]
    sun_side = np.exp(-(((np.mgrid[0:H, 0:W][1] - sx) / (W * 0.5)) ** 2))[..., None]
    cloud_rgb = (cool * (1.0 - sun_side * 0.7) + warm_white * sun_side * 0.7) * shade
    sky = over(sky, cloud_rgb, cloud * 0.96)

    # ---------------- 远树线（离地平线极近，虚化）
    yy = np.mgrid[0:H, 0:W][0].astype(np.float32)
    edge = horizon - 0.02 * H + (fbm(1, W, 5, 10, seed + 3)[0] - 0.5) * 0.055 * H
    tl = smoothstep(edge[None, :], edge[None, :] + 4.0 * ss, yy) * (yy < horizon + 2 * ss)
    tree_n = fbm(H, W, 5, 8, seed + 23)
    tree_col = np.array([88, 116, 84], np.float32) * (0.78 + 0.42 * tree_n)[..., None]
    tree_a = np.asarray(to_img((tl * (0.55 + 0.30 * tree_n)) * 255)
                    .filter(ImageFilter.GaussianBlur(2.0 * ss)), np.float32) / 255.0
    sky = over(sky, np.broadcast_to(tree_col, (H, W, 3)), tree_a)

    # ---------------- 草地底色
    field = vgrad(field_h, W, [
        (0.00, (158, 172, 116)),
        (0.05, (128, 154, 84)),
        (0.22, (104, 136, 62)),
        (0.55, (78, 112, 46)),
        (1.00, (44, 74, 28)),
    ])
    fy = np.mgrid[0:field_h, 0:W][0].astype(np.float32) / field_h
    mottle = fbm(field_h, W, 6, 4, seed + 5)
    field = field * (0.78 + 0.44 * mottle)[..., None]
    # 逆光的暖亮带（太阳那一侧）
    warm_x = np.exp(-(((np.mgrid[0:field_h, 0:W][1] - sx) / (W * 0.95)) ** 2))
    field = field + warm_x[..., None] * np.array([46, 30, -8], np.float32) * (1.0 - fy)[..., None] * 0.55
    # 横向明暗起伏，避免大面积平涂
    streak = fbm(1, W, 4, 5, seed + 41)[0] * 0.22 + 0.89
    field = field * streak[None, :, None]
    # 大片云影扫过草地，纵向拉长
    cloud_shadow = fbm(field_h, W, 3, 3, seed + 77)
    field = field * (0.88 + 0.16 * cloud_shadow)[..., None]

    canvas = sky.copy()
    canvas[horizon:, :, :] = field
    # 地平线两侧统一压一层薄雾，消掉那条硬亮的接缝
    seam = np.exp(-(((np.mgrid[0:H, 0:W][0] - horizon) / (0.045 * H)) ** 2))[..., None]
    canvas = over(canvas, np.array([222, 231, 221], np.float32), seam[..., 0] * 0.38)
    canvas_img = to_img(canvas).convert("RGBA")

    # ---------------- 远景草（短、灰、虚）
    def blade_layer(count, y_lo, y_hi, lmin, lmax, blur, width_scale, alpha_lo, alpha_hi,
                    pal, sun_boost, sd):
        r = np.random.default_rng(sd)
        layer = Image.new("RGBA", (W, field_h), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        for _ in range(count):
            bx = r.uniform(-0.02 * W, 1.02 * W)
            t_depth = r.random() ** 0.8
            by = field_h * (y_lo + (y_hi - y_lo) * t_depth)
            ln = (lmin + (lmax - lmin) * t_depth) * r.uniform(0.7, 1.3) * ss
            lean = r.uniform(-0.30, 0.30) * ln
            c = pal[r.integers(0, len(pal))]
            lit = (0.70 + 0.62 * (bx / W) * sun_boost) * r.uniform(0.86, 1.14)
            col = tuple(min(255, int(v * lit)) for v in c) + (int(r.uniform(alpha_lo, alpha_hi)),)
            pts = [(bx + lean * ((s / 4) ** 1.8), by - ln * (s / 4)) for s in range(5)]
            d.line(pts, fill=col, width=max(1, int(width_scale * ss)))
        return layer.filter(ImageFilter.GaussianBlur(blur * ss))

    far_pal = [(128, 156, 96), (104, 136, 76), (146, 170, 104), (92, 124, 66), (112, 148, 84)]
    canvas_img.alpha_composite(
        blade_layer(int(4200 * (W / 1280.0)), 0.00, 0.40, 5, 16, 1.6, 1,
                    70, 140, far_pal, 0.8, seed + 51), (0, horizon))

    # ---------------- 中近景草（长、饱和、锐）
    near_pal = [(64, 106, 42), (78, 122, 48), (96, 138, 54), (54, 92, 36),
                (110, 148, 60), (42, 78, 30), (86, 128, 50)]
    canvas_img.alpha_composite(
        blade_layer(int(3600 * (W / 1280.0)), 0.28, 1.02, 22, 78, 0.5, 2,
                    120, 225, near_pal, 1.0, seed + 61), (0, horizon))

    # ---------------- 地平线附近的大气雾化
    haze = np.exp(-(fy / 0.085) ** 2) * 0.45
    field_arr = np.asarray(canvas_img.crop((0, horizon, W, horizon + field_h)).convert("RGB"),
                           np.float32)
    field_arr = over(field_arr, np.array([214, 226, 212], np.float32), haze)
    canvas_img.paste(to_img(field_arr).convert("RGB"), (0, horizon))

    # ---------------- 近处虚化的草（只压在画面最下沿，形成景深）
    fg = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    fgd = ImageDraw.Draw(fg)
    for _ in range(int(70 * (W / 1280.0))):
        bx = rng.uniform(-0.05 * W, 1.05 * W)
        by = H + rng.uniform(-0.02 * H, 0.06 * H)
        ln = rng.uniform(0.10, 0.24) * H
        lean = rng.uniform(-0.06, 0.06) * W
        c = (int(40 + rng.uniform(0, 24)), int(66 + rng.uniform(0, 28)), int(26 + rng.uniform(0, 20)))
        fgd.line([(bx, by), (bx + lean * 0.45, by - ln * 0.55), (bx + lean, by - ln)],
                 fill=c + (int(rng.uniform(90, 150)),), width=int(rng.uniform(6, 15) * ss))
    fg = fg.filter(ImageFilter.GaussianBlur(8 * ss))
    canvas_img.alpha_composite(fg)

    # ---------------- 小花与光点
    arr = np.asarray(canvas_img.convert("RGB"), np.float32)
    spark = np.zeros((H, W), np.float32)
    for _ in range(int(420 * (W / 1280.0))):
        px = int(rng.uniform(0, W))
        py = int(horizon + rng.uniform(0.02, 0.9) * field_h)
        if py < H:
            spark[py, px] = rng.uniform(0.35, 1.0)
    spark = np.asarray(to_img(spark * 255).filter(
        ImageFilter.GaussianBlur(1.1 * ss)), np.float32) / 255.0
    arr = arr + spark[..., None] * np.array([250, 244, 196], np.float32) * 0.85

    # ---------------- 后处理
    arr = bloom(arr, 22 * ss, 0.26)
    arr = bloom(arr, 4 * ss, 0.12)
    arr = arr * np.array([1.05, 1.01, 0.955], np.float32) + np.array([2, 1, -2], np.float32)
    arr = vignette(arr, 0.26)
    arr = arr + (rng.random((H, W, 1)).astype(np.float32) - 0.5) * 3.2

    out = to_img(arr).resize((w, h), Image.LANCZOS)
    return out


# --------------------------------------------------------------------- 背景：室内 / 院子


def make_room(w: int = 1280, h: int = 720) -> Image.Image:
    arr = vgrad(h, w, [
        (0.00, (253, 243, 226)),
        (0.50, (247, 233, 211)),
        (0.65, (246, 231, 208)),
        (1.00, (246, 231, 208)),
    ])
    # 地板
    floor_top = 470
    fy, fx = np.mgrid[0:h, 0:w].astype(np.float32)
    wood = vgrad(h - floor_top, w, [(0.0, (227, 189, 148)), (1.0, (186, 144, 102))])
    planks = ((fy[floor_top:] - floor_top) // 34).astype(np.int32)
    shade = 0.94 + 0.06 * np.sin(planks * 1.7)
    wood = wood * shade[..., None]
    for i in range(7):
        y = floor_top + 16 + i * 34
        if y < h:
            wood[max(0, y - floor_top), :, :] *= 0.86
    arr[floor_top:] = wood

    img = to_img(arr).convert("RGBA")
    d = ImageDraw.Draw(img)

    # 踢脚线
    d.rectangle([0, 458, w, 472], fill=(210, 186, 156, 255))
    d.line([(0, 458), (w, 458)], fill=(255, 246, 228, 200), width=3)

    # 窗与窗外绿意
    wx, wy, ww, wh = 112, 86, 330, 286
    win = Image.new("RGBA", (ww, wh), (0, 0, 0, 0))
    wd = ImageDraw.Draw(win)
    wd.rectangle([0, 0, ww, wh], fill=(255, 250, 232, 255))
    for i, (cx, cy, r, col) in enumerate([
        (80, 90, 96, (176, 204, 146)), (200, 120, 84, (196, 216, 158)),
        (280, 190, 110, (214, 224, 176)), (110, 230, 120, (188, 210, 154)),
    ]):
        wd.ellipse([cx - r, cy - r, cx + r, cy + r], fill=col + (255,))
    win = win.filter(ImageFilter.GaussianBlur(9))
    img.alpha_composite(win, (wx, wy))

    d = ImageDraw.Draw(img)
    frame = (128, 96, 68, 210)
    d.rectangle([wx, wy, wx + ww, wy + wh], outline=frame, width=8)
    d.line([(wx + ww // 2, wy), (wx + ww // 2, wy + wh)], fill=frame, width=6)
    d.line([(wx, wy + int(wh * 0.52)), (wx + ww, wy + int(wh * 0.52))], fill=frame, width=6)

    # 窗光落在地上
    light = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ld = ImageDraw.Draw(light)
    ld.polygon([(520, 470), (940, 470), (1090, 720), (610, 720)], fill=(255, 240, 196, 66))
    ld.polygon([(596, 470), (872, 470), (1010, 720), (690, 720)], fill=(255, 246, 210, 52))
    light = light.filter(ImageFilter.GaussianBlur(14))
    img.alpha_composite(light)

    # 墙上一张旧照片
    ph = Image.new("RGBA", (120, 150), (0, 0, 0, 0))
    pd = ImageDraw.Draw(ph)
    pd.rectangle([6, 6, 114, 144], fill=(226, 210, 182, 255))
    pd.rectangle([14, 14, 106, 136], fill=(252, 246, 232, 255))
    pd.ellipse([36, 42, 58, 64], fill=(186, 164, 136, 210))
    pd.polygon([(24, 118), (72, 118), (66, 66), (30, 66)], fill=(186, 164, 136, 210))
    pd.ellipse([70, 66, 88, 84], fill=(186, 164, 136, 180))
    pd.polygon([(60, 122), (96, 122), (92, 86), (64, 86)], fill=(186, 164, 136, 180))
    img.alpha_composite(ph, (950, 122))

    return img.convert("RGB").filter(ImageFilter.GaussianBlur(0.6))


def make_kitchen(w: int = 1280, h: int = 720) -> Image.Image:
    arr = vgrad(h, w, [
        (0.00, (253, 240, 220)),
        (0.62, (243, 224, 199)),
        (1.00, (243, 224, 199)),
    ])
    img = to_img(arr).convert("RGBA")
    d = ImageDraw.Draw(img)

    # 墙上瓷砖暗示
    for x in range(0, w, 96):
        d.line([(x, 0), (x, 588)], fill=(226, 206, 182, 40), width=2)
    for y in range(0, 590, 96):
        d.line([(0, y), (w, y)], fill=(226, 206, 182, 34), width=2)

    # 窗
    wx, wy, ww, wh = 884, 60, 300, 240
    win = Image.new("RGBA", (ww, wh), (0, 0, 0, 0))
    wd = ImageDraw.Draw(win)
    wd.rectangle([0, 0, ww, wh], fill=(255, 250, 232, 255))
    for cx, cy, r, col in [(70, 90, 84, (180, 206, 150)), (180, 130, 96, (200, 219, 164)), (260, 200, 90, (216, 228, 180))]:
        wd.ellipse([cx - r, cy - r, cx + r, cy + r], fill=col + (255,))
    win = win.filter(ImageFilter.GaussianBlur(10))
    img.alpha_composite(win, (wx, wy))
    d = ImageDraw.Draw(img)
    d.rectangle([wx, wy, wx + ww, wy + wh], outline=(126, 94, 66, 200), width=7)
    d.line([(wx + ww // 2, wy), (wx + ww // 2, wy + wh)], fill=(126, 94, 66, 200), width=5)

    # 台面
    d.rectangle([0, 588, w, 720], fill=(206, 168, 122, 255))
    d.rectangle([0, 588, w, 600], fill=(255, 242, 216, 210))
    d.rectangle([0, 600, w, 720], fill=(212, 170, 120, 255))
    for i in range(10):
        x = 30 + i * 138
        d.line([(x, 604), (x - 44, 720)], fill=(150, 110, 74, 34), width=2)

    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([wx - 220, wy - 180, wx + ww + 220, wy + wh + 200], fill=(255, 236, 178, 60))
    glow = glow.filter(ImageFilter.GaussianBlur(70))
    img.alpha_composite(glow)

    return img.convert("RGB").filter(ImageFilter.GaussianBlur(0.6))


def make_yard(w: int = 1280, h: int = 720) -> Image.Image:
    arr = vgrad(h, w, [
        (0.00, (150, 199, 232)),
        (0.28, (206, 231, 242)),
        (0.30, (250, 242, 226)),
        (0.74, (240, 231, 212)),
        (0.74, (212, 208, 184)),
        (1.00, (186, 182, 156)),
    ])
    img = to_img(arr).convert("RGB")

    # 远处树冠在墙头上方
    trees = Image.new("RGBA", (w, 300), (0, 0, 0, 0))
    d = ImageDraw.Draw(trees)
    for _ in range(46):
        cx = RNG.uniform(-40, w + 40)
        cy = RNG.uniform(120, 230)
        r = RNG.uniform(40, 110)
        d.ellipse([cx - r, cy - r * 0.8, cx + r, cy + r * 0.8],
                  fill=(int(110 + RNG.uniform(-20, 30)), int(146 + RNG.uniform(-20, 30)),
                        int(96 + RNG.uniform(-20, 20)), 200))
    trees = trees.filter(ImageFilter.GaussianBlur(6))
    img = img.convert("RGBA")
    img.alpha_composite(trees, (0, 0))

    d = ImageDraw.Draw(img)
    # 墙头压顶
    d.rectangle([0, 196, w, 212], fill=(232, 226, 206, 255))
    # 晾衣竹杆
    d.line([(50, 140), (56, 316)], fill=(196, 170, 124, 255), width=11)
    d.line([(1230, 136), (1224, 310)], fill=(196, 170, 124, 255), width=11)
    # 草地缝
    d.rectangle([0, 528, w, 544], fill=(150, 150, 118, 120))
    for i in range(120):
        bx = RNG.uniform(0, w)
        hh = RNG.uniform(8, 26)
        d.line([(bx, 540), (bx + RNG.uniform(-6, 8), 540 - hh)],
               fill=(110, 138, 82, int(RNG.uniform(120, 210))), width=2)

    return img.convert("RGB").filter(ImageFilter.GaussianBlur(0.7))


# --------------------------------------------------------------------- 道具


def rounded(size, radius, fill, outline=None, width=0):
    im = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, size[0] - 1, size[1] - 1], radius=radius, fill=fill,
                        outline=outline, width=width)
    return im


def drop_shadow(im: Image.Image, blur=8, alpha=70, offset=(4, 8)) -> Image.Image:
    """占位素材不烘焙投影：素材尺寸 = 内容尺寸，投影在引擎里用柔光贴图另画，
    这样替换正式美术时尺寸与热区一一对应，不会因为投影内边距错位。"""
    return im


def make_music_box_body() -> Image.Image:
    im = Image.new("RGBA", (200, 150), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, 199, 149], radius=9, fill=(184, 132, 90, 255))
    d.rounded_rectangle([0, 92, 199, 149], radius=7, fill=(148, 100, 66, 255))
    d.rounded_rectangle([20, 26, 148, 74], radius=5, fill=(222, 176, 112, 245))
    d.line([(32, 40), (136, 40)], fill=(110, 76, 48, 190), width=2)
    d.line([(32, 60), (136, 60)], fill=(110, 76, 48, 150), width=2)
    d.ellipse([138, 56, 148, 66], fill=(78, 50, 32, 235))
    # 侧面发条
    d.ellipse([166, 54, 188, 76], fill=(238, 204, 132, 255))
    d.ellipse([172, 60, 182, 70], fill=(120, 80, 52, 255))
    d.line([(177, 76), (177, 100)], fill=(238, 204, 132, 255), width=3)
    d.ellipse([172, 96, 182, 106], fill=(238, 204, 132, 255))
    # 顶部内阴影
    d.rectangle([0, 0, 199, 14], fill=(96, 62, 40, 120))
    return drop_shadow(im, 10, 80, (5, 9))


def make_music_box_lid() -> Image.Image:
    im = Image.new("RGBA", (200, 34), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, 199, 33], radius=6, fill=(206, 148, 100, 255))
    d.rounded_rectangle([14, 7, 186, 18], radius=4, fill=(242, 210, 140, 255))
    d.line([(0, 27), (199, 27)], fill=(122, 78, 48, 200), width=3)
    return im


def make_dancer() -> Image.Image:
    im = Image.new("RGBA", (56, 120), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    skin = (252, 224, 204, 255)
    dress = (255, 222, 228, 255)
    hair = (120, 86, 64, 255)
    d.line([(25, 86), (21, 104)], fill=skin, width=3)
    d.line([(31, 86), (35, 104)], fill=skin, width=3)
    d.polygon([(17, 90), (39, 90), (32, 58), (24, 58)], fill=dress)
    d.line([(24, 64), (12, 48)], fill=skin, width=3)
    d.line([(32, 64), (44, 48)], fill=skin, width=3)
    d.ellipse([22, 40, 34, 54], fill=skin)
    d.ellipse([21, 36, 35, 48], fill=hair)
    d.ellipse([23, 42, 33, 52], fill=skin)
    d.ellipse([25, 30, 31, 36], fill=hair)
    return im.filter(ImageFilter.GaussianBlur(0.4))


def make_basket() -> Image.Image:
    im = Image.new("RGBA", (620, 230), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse([0, 10, 619, 210], fill=(212, 168, 108, 255))
    d.ellipse([26, 34, 593, 190], fill=(238, 208, 152, 255))
    d.ellipse([52, 46, 567, 178], fill=(247, 232, 196, 255))
    for i in range(9):
        y = 60 + i * 15
        d.arc([40, y - 40, 580, y + 40], 200, 340, fill=(186, 142, 88, 60), width=2)
    for i in range(16):
        x = 60 + i * 33
        d.line([(x, 50), (x + 6, 176)], fill=(186, 142, 88, 42), width=2)
    d.ellipse([0, 10, 619, 210], outline=(180, 136, 84, 160), width=3)
    return drop_shadow(im, 12, 46, (0, 12))


def make_watermelon() -> Image.Image:
    im = Image.new("RGBA", (160, 108), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx, cy, r = 80, 96, 66
    d.pieslice([cx - r, cy - r, cx + r, cy + r], 180, 360, fill=(96, 148, 84, 255))
    d.pieslice([cx - r + 7, cy - r + 7, cx + r - 7, cy + r - 7], 180, 360, fill=(248, 250, 232, 255))
    d.pieslice([cx - r + 16, cy - r + 16, cx + r - 16, cy + r - 16], 180, 360, fill=(238, 88, 82, 255))
    for sx, sy in [(-22, -18), (2, -30), (24, -14), (-6, -2), (16, 6)]:
        d.ellipse([cx + sx - 3, cy + sy - 5, cx + sx + 3, cy + sy + 5], fill=(46, 30, 28, 255))
    d.arc([cx - r + 10, cy - r + 10, cx + r - 10, cy + r - 10], 200, 340,
          fill=(255, 170, 160, 120), width=3)
    return drop_shadow(im, 8, 55, (2, 6))


def make_notebook() -> Image.Image:
    im = Image.new("RGBA", (128, 158), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([2, 2, 125, 155], radius=6, fill=(253, 253, 250, 255))
    d.rectangle([2, 2, 20, 155], fill=(214, 226, 238, 255))
    d.rectangle([26, 18, 112, 66], fill=(206, 222, 240, 255))
    for i in range(3):
        d.line([(32, 30 + i * 12), (100, 30 + i * 12)], fill=(120, 140, 164, 120), width=2)
    for i in range(6):
        d.line([(30, 88 + i * 10), (110, 88 + i * 10)], fill=(196, 200, 206, 120), width=1)
    d.rounded_rectangle([26, 70, 96, 82], radius=3, fill=(232, 214, 176, 255))
    return drop_shadow(im, 8, 60, (3, 7))


def make_glasses() -> Image.Image:
    im = Image.new("RGBA", (220, 100), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    rim = (198, 162, 92, 255)
    for cx in (66, 154):
        d.ellipse([cx - 34, 22, cx + 34, 90], fill=(226, 240, 248, 130))
        d.ellipse([cx - 34, 22, cx + 34, 90], outline=rim, width=4)
        d.arc([cx - 30, 26, cx + 30, 86], 200, 300, fill=(255, 255, 255, 150), width=3)
    d.line([(100, 52), (120, 52)], fill=rim, width=4)
    d.line([(32, 50), (2, 36)], fill=rim, width=3)
    d.line([(188, 50), (218, 36)], fill=rim, width=3)
    d.polygon([(140, 30), (156, 30), (140, 60), (130, 60)], fill=(246, 252, 255, 130))
    return drop_shadow(im, 7, 50, (2, 6))


def make_paper() -> Image.Image:
    """一整页横格纸：只留干净的手写纸面，折叠痕交给引擎的光影。"""
    w, h = 920, 500
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([2, 2, w - 3, h - 3], radius=10, fill=(255, 252, 244, 255))
    d.rounded_rectangle([2, 2, w - 3, h - 3], radius=10, outline=(222, 208, 184, 255), width=3)

    for i in range(7):
        y = 104 + i * 58
        d.line([(44, y), (w - 40, y)], fill=(186, 204, 220, 78), width=2)

    d.line([(96, 30), (96, h - 30)], fill=(230, 164, 156, 58), width=3)

    # 纸纹：极淡的纤维点，避免大面积纯色
    rng = np.random.default_rng(12)
    for _ in range(5200):
        x = rng.uniform(8, w - 8)
        y = rng.uniform(8, h - 8)
        a = rng.uniform(0.012, 0.045)
        d.point((x, y), fill=(150, 132, 104, int(a * 255)))
    # 边缘一点压暗，纸才不像贴纸
    edge = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ed = ImageDraw.Draw(edge)
    ed.rectangle([2, 2, w - 3, h - 3], outline=(120, 100, 78, 26), width=8)
    edge = edge.filter(ImageFilter.GaussianBlur(6))
    im.alpha_composite(edge)
    return im


def garment_sock() -> Image.Image:
    im = Image.new("RGBA", (72, 84), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    pts = [(14, 0), (58, 0), (60, 34), (66, 46), (66, 70), (44, 80), (18, 70), (14, 32)]
    d.polygon(pts, fill=(242, 176, 186, 255))
    d.line(pts + [pts[0]], fill=(212, 140, 152, 255), width=3)
    d.line([(14, 8), (58, 8)], fill=(255, 255, 255, 190), width=6)
    d.line([(20, 62), (60, 68)], fill=(255, 255, 255, 170), width=6)
    return drop_shadow(im, 6, 45, (3, 6))


def garment_towel() -> Image.Image:
    """毛巾：四件里最短最窄的一条，边上一排细穗。"""
    w, h = 128, 160
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle([6, 0, w - 11, 132], fill=(214, 226, 166, 255))
    # 搭在绳上的折边（上半截比下摆亮一点）
    d.rectangle([6, 0, w - 11, 20], fill=(236, 242, 198, 255))
    d.line([(6, 20), (w - 11, 20)], fill=(190, 204, 142, 190), width=2)
    # 下摆横纹
    d.rectangle([6, 112, w - 11, 132], fill=(196, 210, 146, 255))
    for i in range(3):
        y = 116 + i * 5
        d.line([(10, y), (w - 15, y)], fill=(255, 255, 255, 90), width=2)
    # 竖着的两道褶
    d.line([(34, 26), (34, 108)], fill=(255, 255, 255, 110), width=3)
    d.line([(92, 26), (92, 108)], fill=(190, 204, 142, 90), width=3)
    # 穗子
    for i in range(9):
        x = 12 + i * 12
        d.line([(x, 132), (x, 148)], fill=(188, 202, 140, 235), width=3)
    d.line([(6, 0), (6, 132)], fill=(184, 198, 134, 255), width=3)
    d.line([(w - 11, 0), (w - 11, 132)], fill=(184, 198, 134, 255), width=3)
    return drop_shadow(im, 6, 45, (3, 6))


def garment_shirt() -> Image.Image:
    """T 恤：短袖、方身。比毛巾大一整圈，但明显短于裙子。"""
    w, h = 210, 230
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    pts = [(84, 26), (126, 26), (154, 34), (w - 3, 78), (w - 14, 126),
           (148, 102), (146, h - 12), (62, h - 12), (60, 102),
           (14, 126), (3, 78), (56, 34)]
    d.polygon(pts, fill=(150, 194, 224, 255))
    d.line(pts + [pts[0]], fill=(120, 166, 200, 255), width=3)
    # 领口
    d.arc([84, 6, 126, 56], 0, 180, fill=(255, 255, 255, 210), width=6)
    d.arc([90, 12, 120, 48], 0, 180, fill=(120, 166, 200, 120), width=2)
    # 袖口
    d.line([(11, 122), (58, 100)], fill=(255, 255, 255, 150), width=4)
    d.line([(w - 12, 122), (152, 100)], fill=(255, 255, 255, 150), width=4)
    # 胸口小口袋 + 侧缝
    d.rectangle([96, 60, 118, 86], fill=(255, 255, 255, 120))
    d.line([(104, 60), (104, 86)], fill=(120, 166, 200, 90), width=2)
    d.line([(104, 40), (104, h - 24)], fill=(255, 255, 255, 90), width=2)
    return drop_shadow(im, 7, 45, (4, 7))


def garment_skirt() -> Image.Image:
    """夏天的吊带裙：上身收着、下摆张开，长度到膝盖以下。"""
    w, h = 172, 300
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # 肩带
    d.polygon([(60, 2), (70, 2), (68, 48), (58, 48)], fill=(242, 176, 186, 255))
    d.polygon([(102, 2), (112, 2), (114, 48), (104, 48)], fill=(242, 176, 186, 255))
    # 上身
    d.polygon([(52, 44), (120, 44), (126, 122), (46, 122)],
              fill=(246, 188, 197, 255))
    # 裙摆
    body = [(46, 118), (126, 118), (166, 278), (154, 288), (18, 288), (6, 278)]
    d.polygon(body, fill=(242, 176, 186, 255))
    d.line(body + [body[0]], fill=(212, 140, 152, 255), width=3)
    # 腰线
    d.line([(44, 120), (128, 120)], fill=(214, 142, 154, 220), width=4)
    # 裙摆的褶
    for i in range(4):
        x0 = 58 + i * 20
        d.line([(x0, 126), (x0 - 12 + i * 8, 284)], fill=(255, 255, 255, 110),
               width=3)
    # 下摆亮边
    d.line([(14, 274), (158, 274)], fill=(255, 255, 255, 170), width=4)
    # 领口
    d.arc([64, 34, 108, 74], 0, 180, fill=(255, 255, 255, 200), width=5)
    return drop_shadow(im, 8, 45, (5, 8))


def garment_dress() -> Image.Image:
    """长裙：四件里最长、最宽的一件，下摆几乎垂到画面底边。"""
    w, h = 246, 380
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    pts = [(96, 24), (150, 24), (176, 34), (214, 62), (222, 140),
           (236, 300), (228, 366), (16, 366), (8, 300), (24, 140),
           (32, 62), (70, 34)]
    d.polygon(pts, fill=(206, 201, 232, 255))
    d.line(pts + [pts[0]], fill=(176, 170, 206, 255), width=3)
    # 领口
    d.arc([96, 4, 150, 60], 0, 180, fill=(255, 255, 255, 210), width=7)
    d.arc([104, 12, 142, 52], 0, 180, fill=(176, 170, 206, 110), width=2)
    # 腰带
    d.rectangle([42, 142, 204, 164], fill=(222, 217, 242, 255))
    d.line([(42, 164), (204, 164)], fill=(176, 170, 206, 150), width=2)
    d.ellipse([116, 146, 130, 160], fill=(255, 255, 255, 150))
    # 裙身的褶
    for i in range(3):
        x0 = 66 + i * 44
        d.line([(x0, 172), (x0 - 20, 360)], fill=(255, 255, 255, 90), width=3)
    d.line([(123, 172), (123, 360)], fill=(255, 255, 255, 110), width=3)
    # 下摆
    d.line([(24, 348), (222, 348)], fill=(255, 255, 255, 150), width=5)
    return drop_shadow(im, 9, 45, (6, 10))


def garment_sheet() -> Image.Image:
    w, h = 224, 210
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle([4, 4, w - 6, h - 6], fill=(253, 250, 242, 255))
    d.rectangle([4, 4, w - 6, 24], fill=(255, 255, 255, 210))
    for i in range(4):
        x = 20 + i * 52
        d.line([(x, 26), (x + 10, h - 20)], fill=(226, 222, 210, 120), width=4)
    for i in range(9):
        x = 6 + i * 24
        d.line([(x, h - 12), (x, h - 2)], fill=(230, 226, 214, 200), width=3)
    d.rectangle([4, h - 12, w - 6, h - 6], fill=(238, 234, 224, 255))
    d.rectangle([4, 4, w - 6, h - 6], outline=(226, 222, 212, 255), width=3)
    return drop_shadow(im, 9, 40, (5, 9))


def make_clothespin() -> Image.Image:
    """木夹子：两片木头 + 中间一圈弹簧。
    指尖上那一下全靠它 —— 贴图里就得有边线，否则放在浅色衣物上会糊成一片。"""
    w, h = 40, 92
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    edge = (172, 146, 110, 255)
    wood = (245, 226, 188, 255)
    wood_dark = (226, 203, 162, 255)

    d.rounded_rectangle([5, 1, 34, 56], radius=7, fill=wood, outline=edge, width=2)
    d.rounded_rectangle([5, 32, 34, 90], radius=7, fill=wood_dark, outline=edge, width=2)
    # 两片木头中间的缝
    d.line([(20, 6), (20, 44)], fill=(196, 170, 130, 255), width=2)
    d.line([(9, 60), (30, 60)], fill=(196, 170, 130, 150), width=2)
    # 弹簧
    d.ellipse([12, 30, 28, 48], fill=(142, 122, 96, 255))
    d.ellipse([16, 34, 24, 44], fill=(250, 246, 234, 255))
    # 夹口的一线暗色，让上下两片分得开
    d.line([(7, 56), (32, 56)], fill=(150, 126, 94, 210), width=2)
    return drop_shadow(im, 5, 50, (2, 6))


def make_hand() -> Image.Image:
    """伸向镜头的右手：食指竖起（指尖就是血氧夹要夹的位置），其余手指半握。"""
    im = Image.new("RGBA", (270, 320), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    skin = (247, 213, 189, 255)
    skin_d = (238, 198, 172, 255)
    sleeve = (240, 230, 212, 255)

    # 袖口
    d.polygon([(16, 320), (254, 320), (224, 236), (46, 236)], fill=sleeve)
    d.line([(46, 240), (224, 240)], fill=(216, 206, 188, 255), width=7)

    # 手掌
    d.rounded_rectangle([74, 128, 202, 262], radius=34, fill=skin)
    # 半握的三根手指（右侧一排小圆鼓）
    for i in range(3):
        d.rounded_rectangle([150, 146 + i * 32, 204, 182 + i * 32], radius=17, fill=skin_d)
    # 拇指
    d.ellipse([52, 150, 100, 232], fill=skin)
    # 食指
    d.rounded_rectangle([104, 12, 152, 168], radius=24, fill=skin)
    d.ellipse([103, 8, 153, 44], fill=(250, 220, 198, 255))
    # 指缝阴影
    d.line([(128, 60), (128, 140)], fill=(232, 190, 164, 90), width=3)
    d.line([(104, 140), (152, 140)], fill=(226, 182, 156, 70), width=2)
    return im.filter(ImageFilter.GaussianBlur(0.6))


def make_mat() -> Image.Image:
    """凉席：细密竹篾 + 前后卷边。占位但要经得住铺满整个下屏。"""
    w, h = 1280, 240
    xs = np.arange(w)[None, :].astype(np.float32)
    ys = np.arange(h)[:, None].astype(np.float32)

    # 竹篾：竖向细条，粗细与明暗都轻微起伏
    strip = 0.94 + 0.06 * np.sin(xs * 1.15) + 0.03 * np.sin(xs * 0.23)
    # 横向编绳
    weft = 0.96 + 0.04 * np.sin(ys * 2.9)
    base = np.array([223, 193, 141], np.float32)
    arr = base[None, None, :] * (strip * weft)[..., None]

    # 纵向竹篾之间的缝
    seam = (((xs + 3.0) % 7.0) < 1.0).astype(np.float32)
    arr = arr * (1.0 - 0.10 * seam)[..., None]
    # 横向细线
    line = ((ys % 11.0) < 1.0).astype(np.float32)
    arr = arr * (1.0 - 0.06 * line)[..., None]

    # 前低后亮的明暗：远处（上）稍暗，近处亮
    depth = (ys / h)
    arr = arr * (0.90 + 0.16 * depth)[..., None]

    rng = np.random.default_rng(8)
    arr = arr + (rng.random((h, w, 1)).astype(np.float32) - 0.5) * 5.0

    img = to_img(arr).convert("RGBA")
    d = ImageDraw.Draw(img)

    # 后侧卷边（顶部）：一道更暗的卷轴 + 亮高光
    d.rectangle([0, 0, w, 16], fill=(196, 164, 116, 255))
    d.line([(0, 15), (w, 15)], fill=(255, 244, 214, 130), width=2)
    d.line([(0, 1), (w, 1)], fill=(146, 118, 82, 120), width=2)

    # 前侧卷边（底部）：更厚，带阴影
    d.rectangle([0, h - 26, w, h], fill=(206, 174, 124, 255))
    d.line([(0, h - 26), (w, h - 26)], fill=(150, 122, 84, 90), width=3)
    d.line([(0, h - 12), (w, h - 12)], fill=(255, 246, 216, 90), width=2)

    # 竹篾接头的小结点
    for y in range(24, h - 26, 22):
        for x in range(0, w, 46):
            d.point((x + (y % 13), y), fill=(140, 112, 76, 60))
    return img


def make_cloud(scale: float, seed: int) -> Image.Image:
    w, h = int(360 * scale), int(180 * scale)
    rng = np.random.default_rng(seed)
    im = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(im)
    n = 16
    for i in range(n):
        cx = w * (0.18 + 0.64 * rng.random())
        cy = h * (0.42 + 0.30 * rng.random())
        r = w * rng.uniform(0.10, 0.20)
        d.ellipse([cx - r, cy - r * 0.85, cx + r, cy + r * 0.85], fill=255)
    im = im.filter(ImageFilter.GaussianBlur(w * 0.035))
    arr = np.asarray(im, np.float32) / 255.0
    arr = np.clip(arr * 1.5, 0, 1) ** 0.9
    shade = 1.0 - 0.22 * np.clip((np.mgrid[0:h, 0:w][0] / h - 0.35), 0, 1)
    # 边缘处把 RGB 拉回纯白，避免线性过滤时透出灰边
    keep = np.clip(arr * 1.6, 0, 1)[..., None]
    tint = np.array([255, 253, 250], np.float32) * shade[..., None]
    rgb = tint * keep + 255.0 * (1.0 - keep)
    out = np.dstack([np.clip(rgb, 0, 255), arr * 255]).astype(np.uint8)
    # 顶部轻微暖光
    return Image.fromarray(out, "RGBA")


def make_sun(core=(255, 118, 86), edge=(232, 64, 56), rim=(26, 6, 0)) -> Image.Image:
    """一轮柔边的太阳。只换 core / edge / rim 三色就能得到「彩蛋太阳」，
    几何、边缘虚化、径向渐变完全一致，所以绿色太阳和红太阳是同一个光感。"""
    size = 320
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    r = np.sqrt((x - size / 2) ** 2 + (y - size / 2) ** 2) / (size / 2)
    disc = np.clip((1.0 - r) * 26.0, 0.0, 1.0)
    rim_m = np.clip((r - 0.72) / 0.10, 0, 1) * np.clip((1.0 - r) / 0.06, 0, 1)
    c = np.array(core, np.float32)
    e = np.array(edge, np.float32)
    rgb = c[None, None, :] * (1 - r[..., None] * 0.35) + e[None, None, :] * (r[..., None] * 0.35)
    rgb = rgb + rim_m[..., None] * np.array(rim, np.float32)
    alpha = np.clip((1.0 - r) / 0.05, 0, 1) * np.clip(disc, 0, 1) * 255
    out = np.dstack([np.clip(rgb, 0, 255), alpha]).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def make_glow(size: int = 256, power: float = 2.4) -> Image.Image:
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    r = np.sqrt((x - size / 2) ** 2 + (y - size / 2) ** 2) / (size / 2)
    a = np.clip(1.0 - r, 0, 1) ** power
    out = np.dstack([np.full_like(a, 255), np.full_like(a, 255), np.full_like(a, 255), a * 255])
    return Image.fromarray(out.astype(np.uint8), "RGBA")


def make_rays(size: int = 512, seed: int = 3) -> Image.Image:
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    dx = (x - size / 2) / (size / 2)
    dy = (y - size / 2) / (size / 2)
    ang = np.arctan2(dy, dx)
    r = np.sqrt(dx ** 2 + dy ** 2)
    rng = np.random.default_rng(seed)
    phase = rng.uniform(0, math.tau, 12)
    shafts = np.zeros_like(ang)
    for i, p in enumerate(phase):
        width = 0.11 + 0.06 * rng.random()
        shafts += np.exp(-((np.angle(np.exp(1j * (ang * (5 + i % 4) + p)))) / width) ** 2)
    shafts = np.clip(shafts, 0, 1)
    falloff = np.clip(1.0 - r, 0, 1) ** 1.35
    a = np.clip(shafts * falloff * 2.1, 0, 1) ** 0.85
    a = np.asarray(to_img(a * 255).filter(ImageFilter.GaussianBlur(2.5)), np.float32) / 255.0
    out = np.dstack([np.full_like(a, 255), np.full_like(a, 246), np.full_like(a, 220), a * 255])
    return Image.fromarray(out.astype(np.uint8), "RGBA")


def make_spark(size: int = 64) -> Image.Image:
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    cx = cy = size / 2
    dx, dy = (x - cx) / cx, (y - cy) / cy
    r = np.sqrt(dx ** 2 + dy ** 2)
    core = np.clip(1 - r * 3.2, 0, 1) ** 2
    cross = np.clip(1 - np.abs(dx) * 22, 0, 1) * np.clip(1 - np.abs(dy), 0, 1) ** 2
    cross += np.clip(1 - np.abs(dy) * 22, 0, 1) * np.clip(1 - np.abs(dx), 0, 1) ** 2
    a = np.clip(core + cross * 0.7, 0, 1)
    out = np.dstack([np.full_like(a, 255), np.full_like(a, 250), np.full_like(a, 236), a * 255])
    return Image.fromarray(out.astype(np.uint8), "RGBA")


# --------------------------------------------------------------------- 主流程


def main() -> None:
    print("生成占位美术 →", OUT)

    save(make_sky_grass(), "bg_sky_grass.png")
    save(make_room(), "bg_room.png")
    save(make_kitchen(), "bg_kitchen.png")
    save(make_yard(), "bg_yard.png")

    save_rgba(make_music_box_body(), "prop_music_box_body.png")
    save_rgba(make_music_box_lid(), "prop_music_box_lid.png")
    save_rgba(make_dancer(), "prop_dancer.png")
    save_rgba(make_basket(), "prop_basket.png")
    save_rgba(make_watermelon(), "prop_watermelon.png")
    save_rgba(make_notebook(), "prop_notebook.png")
    save_rgba(make_glasses(), "prop_glasses.png")
    save_rgba(make_paper(), "prop_paper.png")
    save_rgba(garment_sock(), "prop_sock.png")
    save_rgba(garment_towel(), "prop_towel.png")
    save_rgba(garment_shirt(), "prop_shirt.png")
    save_rgba(garment_skirt(), "prop_skirt.png")
    save_rgba(garment_dress(), "prop_dress.png")
    save_rgba(garment_sheet(), "prop_sheet.png")
    save_rgba(make_clothespin(), "prop_clothespin.png")
    save_rgba(make_hand(), "prop_hand.png")
    save_rgba(make_mat(), "prop_mat.png")
    for i, sc in enumerate([1.0, 0.8, 1.15]):
        save_rgba(make_cloud(sc, 40 + i * 7), f"prop_cloud_{i + 1}.png")
    save_rgba(make_sun(), "prop_sun_red.png")
    save_rgba(make_sun((158, 238, 132), (66, 184, 92), (2, 24, 4)), "prop_sun_green.png")

    save_rgba(make_glow(), "fx_glow_soft.png")
    save_rgba(make_rays(), "fx_rays.png")
    save_rgba(make_spark(), "fx_spark.png")
    print("完成。")


if __name__ == "__main__":
    main()
