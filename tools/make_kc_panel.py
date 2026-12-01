# -*- coding: utf-8 -*-
"""把「交互3/kc_panel.PNG」的整幅导出裁成游戏里的纸白格贴图。

厂商给的是 1280×720 的整幅画布，内容只画在 x=760..1279 这一条 520px 宽的竖条里
（左边透明）—— 760 = 1280 − 520，也就是把这一格贴在画布右沿的位置。

游戏里这一格贴图是 523×720（老白纸：x0..2 透明、x3 是半透明描边、x4..522 白纸），
所以这里按同样的几何放：左侧留 3px 透明，内容 1:1 贴在 x=3..522，
正好 523 宽、右沿落在 522（被 523 处的分格竖笔压住），不缩放、不插值。
"""
import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "art", "office_stage2", "交互3", "kc_panel.PNG")
DST = os.path.join(ROOT, "assets", "art", "kc_panel.png")

PANEL_W = 523
PANEL_H = 720
GUTTER = 3          # 左侧透明留白（与老贴图一致）
CROP_X = 760        # 厂商画布上内容的左边界
PANEL_LEFT = 522    # 老贴图白纸的右沿，内容右沿必须落在这里


def main() -> None:
    src = Image.open(SRC).convert("RGBA")
    if src.size[0] - CROP_X != PANEL_LEFT - GUTTER + 1:
        print(f"源图内容宽度变了：{src.size[0] - CROP_X}（预期 {PANEL_LEFT - GUTTER + 1}）")
        sys.exit(1)
    out = Image.new("RGBA", (PANEL_W, PANEL_H), (0, 0, 0, 0))
    out.paste(src.crop((CROP_X, 0, src.size[0], PANEL_H)), (GUTTER, 0))
    # 厂商那条竖条的最左一列是半透明的软边（alpha≈101，导出时压出来的），
    # 直接贴进来会在格子左边留一道 1px 的浅痕 —— 拿右边一列填实，整格从 x=3 起满不透明。
    if out.getpixel((GUTTER, 0))[3] < 255:
        col = out.crop((GUTTER + 1, 0, GUTTER + 2, PANEL_H))
        out.paste(col, (GUTTER, 0))
    out.save(DST, "PNG")
    print(f"{SRC} {src.size} -> {DST} {out.size}")


if __name__ == "__main__":
    main()
