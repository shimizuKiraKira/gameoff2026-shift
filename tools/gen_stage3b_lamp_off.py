"""把美术给的「关灯后」两张稿，规范化成 3.7 现用两张贴图的 1:1 替身。

用法： python tools/gen_stage3b_lamp_off.py

为什么需要这一步：「关灯后.png」是 644x720（原左格 647x720，右侧少 3 列羽化边），
「关灯后灯.png」是 646x720（原右格 644x720，左侧多 2 列纯背景边，最左一列还是
半透明 alpha=90）。直接把这两张塞进场景，Godot 会按贴图尺寸重新居中/对齐，
画面就会偏 1~3px，或者右边露出一条没画完的纸白 —— 也就是「偏移、裁切」。

这里只做画布对齐，不做任何缩放 / 重采样 / 内容裁切：
  · 左格：新稿的 644 列原样落在原画布 x=0..643，缺的 x=644..646 三列是原图本来就
    在渐隐的羽化边，按原图那三列的衰减比例把新稿最后一列续出去；alpha 直接用原图。
  · 右格：新稿 x=2..645 正好逐列对应原稿 x=0..643（用梯度互相关确认过，dx=-2）。
    新稿多出的 x=0,1 是常量背景色（其中 x=0 的 alpha 还是异常的 90），不属于画面
    主体，画布按原稿的 644 列收口；alpha 直接用原稿（全不透明）。
于是三张产物与开灯版**尺寸、alpha、坐标逐像素一致**，只有 RGB 里的光被拿掉了。

拉绳另出一张 s3b_pull_switch_off.png：RGB 取自关灯后的右格同一裁片
（CORD_CROP = 112,159,156,253），alpha 直接复用开灯版那张的绳体蒙版。
这样关灯后盖在画面上的那根绳，和底图里那根绳还是同一套像素、同一个蒙版。

源图（用户给的原始文件，未改动）备份在 .workbuddy/tmp_s3/lamp_off_src/。
"""

import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DST = os.path.join(ROOT, "assets", "art", "stage3b")
SRC = os.path.join(ROOT, ".workbuddy", "tmp_s3", "lamp_off_src")

CORD_CROP = (112, 159, 156, 253)  # 与 tools/import_stage3_art.py 保持一致


def rgba(path: str) -> np.ndarray:
    return np.array(Image.open(path).convert("RGBA"))


def save(path: str, a: np.ndarray) -> None:
    Image.fromarray(a.astype(np.uint8), "RGBA").save(path)


def gradient_corr(a: np.ndarray, b: np.ndarray) -> float:
    """亮度梯度场的相关：对「只改亮度」不敏感，用来确认结构没被挪动/改画。"""
    def g(x):
        lum = x[..., :3].astype(float) @ np.array([0.299, 0.587, 0.114])
        gx = np.diff(lum, axis=1, prepend=lum[:, :1])
        gy = np.diff(lum, axis=0, prepend=lum[:1, :])
        m = np.hypot(gx, gy)
        return (m - m.mean()) / (m.std() + 1e-9)
    ga, gb = g(a), g(b)
    return float(np.mean(ga * gb))


def build_left() -> None:
    old = rgba(os.path.join(DST, "s3b_left_bear.png"))
    new = rgba(os.path.join(SRC, "left_off_src.png"))
    h, w = old.shape[:2]
    assert new.shape == (h, 644, 4), new.shape

    out = old.copy()
    out[:, :644, :3] = new[:, :, :3]
    # 原稿右侧 3 列是渐隐羽化边：颜色按原稿相对第 643 列的衰减续出去，
    # alpha 保持原稿（下面统一覆盖），所以边缘形状与开灯版完全相同。
    last = new[:, 643, :3].astype(float)
    ref = old[:, 643, :3].astype(float)
    for x in range(644, w):
        ratio = old[:, x, :3].astype(float) / np.maximum(ref, 1.0)
        out[:, x, :3] = np.clip(last * ratio, 0, 255)
    out[..., 3] = old[..., 3]

    path = os.path.join(DST, "s3b_left_bear_off.png")
    save(path, out)
    print("left  %-28s %s  alpha==orig:%s  grad_corr=%.4f" % (
        os.path.basename(path), out.shape,
        np.array_equal(out[..., 3], old[..., 3]),
        gradient_corr(old[:, :644], new)))


def build_right() -> None:
    old = rgba(os.path.join(DST, "s3b_right_night.png"))
    new = rgba(os.path.join(SRC, "right_off_src.png"))
    h, w = old.shape[:2]
    assert new.shape == (h, 646, 4), new.shape

    aligned = new[:, 2:646]  # 逐列对应 old[:, 0:644]
    out = old.copy()
    out[..., :3] = aligned[..., :3]
    out[..., 3] = old[..., 3]

    path = os.path.join(DST, "s3b_right_night_off.png")
    save(path, out)
    print("right %-28s %s  alpha==orig:%s  grad_corr=%.4f" % (
        os.path.basename(path), out.shape,
        np.array_equal(out[..., 3], old[..., 3]),
        gradient_corr(old, aligned)))


def build_cord() -> None:
    on = rgba(os.path.join(DST, "s3b_pull_switch.png"))
    off_night = rgba(os.path.join(DST, "s3b_right_night_off.png"))
    x0, y0, x1, y1 = CORD_CROP
    crop = off_night[y0:y1, x0:x1, :3]
    assert crop.shape[:2] == on.shape[:2], (crop.shape, on.shape)
    out = np.dstack([crop, on[..., 3]])
    path = os.path.join(DST, "s3b_pull_switch_off.png")
    save(path, out)
    print("cord  %-28s %s  mask==on:%s" % (
        os.path.basename(path), out.shape,
        np.array_equal(out[..., 3], on[..., 3])))


def main() -> int:
    for f in ("left_off_src.png", "right_off_src.png"):
        if not os.path.exists(os.path.join(SRC, f)):
            print("缺源图：", os.path.join(SRC, f))
            return 1
    build_left()
    build_right()
    build_cord()
    # 最终验收：三张产物与开灯版尺寸/alpha 完全一致，场景里一个数值都不用改
    for base, off in (("s3b_left_bear.png", "s3b_left_bear_off.png"),
                      ("s3b_right_night.png", "s3b_right_night_off.png"),
                      ("s3b_pull_switch.png", "s3b_pull_switch_off.png")):
        a, b = rgba(os.path.join(DST, base)), rgba(os.path.join(DST, off))
        ok = a.shape == b.shape and np.array_equal(a[..., 3], b[..., 3])
        print("check %-28s same_canvas=%s  rgb_mean %s -> %s" % (
            off, ok, a[..., :3].mean((0, 1)).round(1),
            b[..., :3].mean((0, 1)).round(1)))
        if not ok:
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
