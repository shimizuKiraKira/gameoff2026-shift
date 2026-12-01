# -*- coding: utf-8 -*-
"""第二关「放风筝」交互2/3/4 正式美术 → assets/art/kc_*.png

来源：assets/art/office_stage2/交互{2,3,4}/
规则：只做格式统一（JPG→PNG、统一 sRGB），不改画布尺寸、不裁切、不重绘。
      half_sky 的镜像留给场景 flip_h，源文件保持厂商原样。
"""
import os
import shutil

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "art", "office_stage2")
DST = os.path.join(ROOT, "assets", "art")

# (源相对路径, 目标文件名)
MAP = [
    ("交互2/kc_sky.JPG", "kc_sky.png"),
    ("交互2/kc_cloud.PNG", "kc_cloud.png"),
    ("交互2/kc_kite_a.PNG", "kc_kite_a.png"),
    ("交互2/kc_kite_b.PNG", "kc_kite_b.png"),
    ("交互3/half_sky.JPG", "kc_half_sky.png"),
    ("交互3/kc_hand_kite.PNG", "kc_hand_kite.png"),
    # kc_panel 不在这里直接拷：厂商给的是 1280×720 整幅画布，内容只画在右沿那 520px
    # 竖条里，要裁成 523×720 才能当格子贴图 —— 走 tools/make_kc_panel.py。
    ("交互3/kc_split.png", "kc_split.png"),
    ("交互3/滞留针.PNG", "kc_needle.png"),
    ("交互3/风筝线.PNG", "kc_string_hold.png"),
    ("交互3/ui_sketch_frame_3.PNG", "ui_sketch_frame_kite.png"),
    ("交互4/My_skite.PNG", "kc_my_kite.png"),
    ("交互4/hand.PNG", "kc_fly_hand.png"),
    ("交互4/reel.PNG", "kc_fly_reel.png"),
    ("交互4/string.PNG", "kc_fly_string.png"),
    # 天气差分（选词那一拍的「雾 / 暗」两个彩蛋分支）：
    # 两张差分天和 kc_sky 是同构图、同画布的调色版（实测相关系数 0.996 / 0.999），
    # 所以按整幅 1280×720 叠在天空上直接交叉淡化就是「变天」，不会跳构图。
    ("交互4/cloudyday.PNG", "kc_sky_fog.png"),
    ("交互4/night.JPG", "kc_sky_night.png"),
    ("交互4/黑夜星星.PNG", "kc_night_stars.png"),
    # 两朵乌云：乌云2 是完整一朵（从画面左侧滑入），
    # 乌云1 的右沿被裁掉了半幅（只能从画面右侧往左移入，裁口始终贴在画面外）。
    ("交互4/乌云2.PNG", "kc_dark_cloud_left.png"),
    ("交互4/乌云1.PNG", "kc_dark_cloud_right.png"),
]


def main() -> None:
    for rel, name in MAP:
        src = os.path.join(SRC, rel.replace("/", os.sep))
        dst = os.path.join(DST, name)
        im = Image.open(src)
        if src.lower().endswith((".jpg", ".jpeg")):
            im = im.convert("RGB")
        else:
            im = im.convert("RGBA")
        im.save(dst, "PNG")
        print(f"{rel:28s} -> {name:26s} {im.size} {im.mode}")


if __name__ == "__main__":
    main()
