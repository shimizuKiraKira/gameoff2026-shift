#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""生成《甜梦》第一周目·第三关「睡吧」美术素材替换对照表 docx。

范围（level_index.tres 第 10 关）：
    memory_08「Sleep Now」→ resources/level_data/memory_08b_sleep.tres
                          → scenes/levels/level_memory_08_sleep_v2.tscn
                          → 段落 3.1 → 3.8（六个手势）

只收录本关运行时确实被加载并显示的 PNG；图片全部按原始比例完整显示、不裁切。
换正式美术后重跑本脚本即可刷新这份对照表：
    python3 tools/gen_doc_art_replace_sleep.py

依赖：Pillow（读画布尺寸 / alpha）+ python-docx 1.2+。
"""

import os
import struct

from docx import Document
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml.ns import qn
from docx.shared import Inches, Pt, RGBColor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "assets", "art")
OUT = os.path.join(ROOT, "docs", "第一周目第三关_睡吧_美术替换对照表.docx")

FONT = "微软雅黑"
INK = RGBColor(0x22, 0x20, 0x1E)
GREY = RGBColor(0x66, 0x62, 0x5C)
ACCENT = RGBColor(0x8A, 0x3A, 0x2E)

S3B = "tools/gen_stage3b_assets.py"
S3 = "tools/gen_stage3_assets.py"
BOX = "第一关原画（office_stage1/1MusicBox，无生成器）"


# ---------------------------------------------------------------- 数据
# 编号 / 中文名 / 文件 / 段落 / 优先级 / 出现位置 / 屏幕占位 / 作用 / 显示尺寸 / 替换建议

G = [
    dict(id="G-01", name="黑色速写画框", file="ui_sketch_frame_ink.png",
         seg="通用", prio="P1", gen="tools/gen_sketch_frame.py → tools/gen_frame_ink.py",
         short="全屏 1280×720 · frame_style = 3",
         pos="全程 · 全局 GameFrame/SketchInk（CanvasLayer 5），1:1 铺满整屏。它在关卡场景（第 0 层）"
             "**之上** —— 气泡、字块、纸面全在它下面；因为框内是透明的、气泡也没压到边框上，"
             "画面上看不出这层先后。memory_08b_sleep.tres 里 frame_style = 3 才会选它 —— "
             "改成别的数字会换成棕色 / 天蓝 / 绿手绘的框。",
         rect="(0,0)–(1280,720) 全屏",
         role="整关就是「黑纸上的双格漫画」，这层框就是那张黑纸的边：四边手绘墨线、框外纯黑不透明，"
              "顺手切掉超出画幅的部分。",
         disp="1:1 全屏 1280×720",
         advice="必须 1280×720；画幅中央全透明，四边边框不透明（左 / 上约 25 px，右 / 下约 18 px），"
                "框外填**纯黑**（这一关是黑纸，不是棕框也不是灰框）。别在框上画页码、签名或 UI 元素。",
         content="内容满画布；中央透明区 x 25..1259 / y 25..702"),

    dict(id="G-02", name="交互呼吸高亮柔光", file="fx_glow_soft.png",
         seg="通用", prio="P2", gen="tools/gen_art.py",
         short="六件交互轮流挂 · 直径 312–676 px",
         pos="六件交互解锁时各挂一次，跟着当前可点的那件走：毛巾 210 → 药 190 → 字块 230 → 发条 160 → "
             "台灯开关 120 → 填词 260（单位是 hint_radius_px）。程序按 半径×2.6 放大，得到约 546 / 494 / "
             "598 / 416 / 312 / 676 px 的一团光，加法混合，永远在画面最上层。",
         rect="跟随目标，无固定矩形",
         role="一层没有形状的径向柔光：不指路、不描边，只让「这件现在可以点」亮一点点。",
         disp="被程序任意拉伸：scale = hint_radius_px × 2.6 ÷ 256，无定值",
         advice="中心暖白 → 边缘全透明，不能画硬边、物件、箭头或文字。本关纸面是很亮的暖白"
                "（0.969, 0.949, 0.91），柔光再亮就糊成一片，所以强度只有 0.20；换图别加大亮度。",
         content="内容 x 32..224 / y 32..224，四边渐隐"),
]

S31 = [
    dict(id="31-01", name="天花板灯（黑场里唯一亮的东西）", file="stage3b/s3b_lamp_glow.png",
         seg="3.1", prio="P0", gen=S3B,
         short="左上角 (26,16)–(446,356)",
         pos="3.1 全黑段 · Stage/LampGlow (236,186) 居中，z 61（在黑场 Black 之上），"
             "0.7 s 后淡入 1.4 s；黑场化开时跟着淡出。",
         rect="(26,16)–(446,356)　420×340",
         role="天花板那盏灯：边缘波动的手绘白矩形 + 两圈同心圆，黑场里唯一亮着的东西，"
              "也是「这是医院 / 卧室天花板」的第一条暗示。",
         disp="1:1 420×340，不缩放",
         advice="是「一块发光的白」而不是「一盏画出来的灯」：白得发亮、边缘要抖（手绘），中间那两圈是"
                "灯罩的内外沿。整块要能被黑场重新盖住，所以不要自带外溢到画布外的黑底。",
         content="内容 x 9..409 / y 11..331，四周约 10 px 透明边"),

    dict(id="31-02", name="内心话气泡（右下角白实心）", file="stage3b/s3b_bubble_31.png",
         seg="3.1", prio="P1", gen=S3B,
         short="右下 (563,459)–(1021,637)",
         pos="3.1 · Stage/Bubbles/Bubble31 (792,548) 居中，z 70，屏幕右下角；两句内心话先后淡入淡出"
             "（hold 2.4 s / 2.6 s），黑场散尽后它已经不在。",
         rect="(563,459)–(1021,637)　458×178",
         role="黑底上的第一只白气泡：不规则手绘圆角，中间一句「头好烫……身上好沉……」。",
         disp="1:1 458×178",
         advice="白实心（253,250,242）+ 手绘边，四角不方、边线粗细不匀；文字区由脚本按 padding 34×20 "
                "内缩后自动换行，最长那句约 300 px 宽 —— 内部留白别缩。这一关不用漫画式带尾巴的气泡。",
         content="满画布：白实心 + 手绘边，四角约 40 px 圆"),
]

S32 = [
    dict(id="32-01", name="左格：躺着的糖糖", file="stage3b/s3b_left_girl.png",
         seg="3.2", prio="P0", gen=S3B,
         short="左格整幅 (40,34)–(604,686)",
         pos="3.2 起 · Stage/Panels/LeftGirl (40,34) 左上对齐，1:1 铺满左格。3.4 换成摊开的掌心（隐藏），"
             "3.5 换回来并把 modulate 压到 (0.92, 0.9, 0.88)，3.7 再换成身边有泰迪熊那张。",
         rect="(40,34)–(604,686)　564×652",
         role="左格的全部内容：枕头、闭着眼的糖糖（额头两道淡红痕、脸颊腮红）、被子，以及搭在被子上的两只手。",
         disp="1:1 564×652，正好等于左格纸面",
         advice="564×652、满幅不透明（纸色已经烘进贴图），换图不能留透明边 —— 下面还有一层同色 ColorRect，"
                "露出来会看出色差。额头落点固定在屏幕 (322,246)，即贴图内 (282,212)：毛巾与药片的手势都按"
                "这一点判定，**脸不能挪**。",
         content="满画布不透明（纸色 + 枕头 + 人 + 被子）"),

    dict(id="32-02", name="右格上半：妈妈的手", file="stage3b/s3b_right_hand.png",
         seg="3.2", prio="P0", gen=S3B,
         short="右格上半 (636,34)–(1240,334)",
         pos="3.2 · Stage/Panels/RightHand (636,34) 左上对齐，z 14（压住毛巾与柜面），"
             "3.3 整块向上移 24 px、1.2 s 淡出。",
         rect="(636,34)–(1240,334)　604×300",
         role="妈妈的手从右边缘伸进右格，四指蜷着，攥住那块毛巾。",
         disp="1:1 604×300",
         advice="604×300，手必须从**右边缘**进画（现在内容只占 x 292..603），左侧一大片透明是留给柜面的；"
                "手臂别伸过 x < 200，会压到药瓶。张开的五指、掌心朝上都不对 —— 这是一只「攥着东西、正在放下」的手。",
         content="内容 x 292..603 / y 71..217（右侧 52% 宽，上下留透明）"),

    dict(id="32-03", name="凉毛巾（可拖）", file="stage3b/s3b_towel.png",
         seg="3.2", prio="P0", gen=S3B,
         short="手里 (828,122)–(1060,290) → 额头 (250,194)–(394,298)",
         pos="3.2 · 交互件 Interacts/Towel 里那块：起点屏幕 (944,206)、旋转 −0.22 rad；拖到额头后落到 "
             "(322,246) 并缩到 0.62。同一张图随后由 Stage/Items/TowelFace (322,246) ×0.62、z 14 接管，"
             "一直盖在额头上到 3.4 换掌心才收。",
         rect="手里 (828,122)–(1060,290)｜额头 (250,194)–(394,298)",
         role="那块可拖的凉毛巾：白布面 + 两道灰折痕。它是本关唯一「拿起来放下去」的道具。",
         disp="210×152（手里 1:1）→ 144×104（额头 ×0.62）",
         advice="232×168 透明底、四周留 8–12 px；布面必须浅色**带描边** —— 压在暖白纸上还得看得出轮廓"
                "（旧的 s3_towel 就是太素才被换掉）。吸附半径 150 px 按额头那一点判，图变大不影响判定，"
                "但画得太大盖住眼睛就不像「敷额头」了。",
         content="内容 x 8..215 / y 12..157"),

    dict(id="32-04", name="右格下半：三层抽屉", file="stage3b/s3b_right_drawers.png",
         seg="3.2", prio="P0", gen=S3B,
         short="右格下半 (636,334)–(1240,686)",
         pos="3.2 起 · Stage/Panels/RightDrawers (636,334)，scale (1, 0.88)，左上对齐，始终可见；"
             "3.3 那一段被右格下半的黑区（RightBlack 0.95）盖住，黑区退掉后重新露出来，3.5 之后右格只剩抽屉。",
         rect="(636,334)–(1240,686)　604×352（604×400 ×0.88 纵向压缩）",
         role="右格下半的三层抽屉：木色面板、三只圆环把手、墨线分缝。",
         disp="604×352（画布 604×400，纵向压到 88%）",
         advice="604×400 满幅不透明；三层是均分的，画完会被纵向压到 88%，把手别画得太扁否则压完更扁。"
                "抽屉顶边必须与柜面那条横带咬合（334），接缝别留白线。",
         content="满画布不透明"),
]

S33 = [
    dict(id="33-01", name="右格：柜面（一条横贯的桌沿）", file="stage3b/s3b_right_shelf.png",
         seg="3.3", prio="P0", gen=S3B,
         short="右格整幅画布 (636,34)–(1240,686)，只有 y 328–388 一条可见",
         pos="3.3 起 · Stage/Panels/RightShelf (636,34) 左上对齐，z 0（在抽屉与所有道具之下），"
             "0.5 s 后淡入；3.5 之后 visible = false。",
         rect="画布 (636,34)–(1240,686)　604×652｜可见带 y 328–388",
         role="右格的柜面：一条横贯的木色桌沿，把右格分成「上面摆东西 / 下面抽屉」。"
              "药瓶、糖、瓶盖、台灯、八音盒全都站在这一条线上。",
         disp="1:1 604×652（画布很大，只有中间一条带不透明）",
         advice="画布仍要 604×652，但只在画布 **y 294..354** 画这条桌沿，其余全部透明 —— 剩下的地方是留给"
                "妈妈的手、药瓶、台灯、八音盒的。桌沿上沿落在屏幕 y ≈ 334，道具的底边全按这条线对齐，"
                "**这条线的位置不能动**（要动就得同步改 5 个道具的 y）。",
         content="内容 y 294..354 一条带，其余透明"),

    dict(id="33-02", name="药瓶（柜面上）", file="stage3/s3_bottle.png",
         seg="3.3", prio="P0", gen=S3,
         short="柜面 (741,114)–(871,334)",
         pos="3.3 柜面浮现起 · Stage/Items/Bottle (806,224) 居中，z 0，与瓶盖、糖一起淡入；"
             "3.5 换场时淡出。3.4 全程它都在，是「拧开」这件事的发生地。",
         rect="(741,114)–(871,334)　130×220",
         role="琥珀色药瓶：瓶身贴标签、瓶口带螺纹，瓶盖是另一张（33-03）叠在瓶口上。",
         disp="1:1 130×220",
         advice="130×220 透明底，瓶底要压在贴图最下沿（内容 y 34..209）—— 这条底边就是它「站在柜面上」的"
                "依据。瓶口口径要和瓶盖（画布 120×60）对得上，两者都按屏幕 (806,124) 叠，"
                "偏一点就会看出「盖子和瓶口没对上」。",
         content="内容 x 18..111 / y 34..209"),

    dict(id="33-03", name="瓶盖（3.4 的第一个点击点）", file="stage3/s3_cap.png",
         seg="3.3", prio="P0", gen=S3,
         short="瓶口 (746,94)–(866,154)",
         pos="3.3 起 · Stage/Items/BottleCap (806,124) 居中，z 12（压在瓶身与手之上）。点它 → 进拧盖特写；"
             "特写里盖子脱扣那一刻（cap_off 信号）立刻收掉，不等特写退场。",
         rect="(746,94)–(866,154)　120×60",
         role="瓶盖：拧开前扣在瓶口上，是「药和糖」这一步的入口。",
         disp="1:1 120×60",
         advice="120×60，俯视略扁。这根盖子的**俯视形状**要与拧盖特写对上，否则点进去像换了个瓶子；"
                "命中半径 62 px 按 (806,124) 判，画得太大也别超过这个圈。",
         content="内容 x 10..109 / y 12..51"),

    dict(id="33-04", name="糖（3.4 的错项）", file="stage3/s3_candy.png",
         seg="3.3", prio="P0", gen=S3,
         short="柜面 (964,254)–(1048,338)",
         pos="3.3 起 · Stage/Items/Candy (1006,296) 居中，z 0；3.4 这件交互解锁时景里这颗立刻收掉，"
             "改由交互件自己的同名精灵接着（那颗才可以拖）。拖它到掌心 = 做错，只出一句台词，不惩罚。",
         rect="(964,254)–(1048,338)　84×84",
         role="柜面上那颗糖：妈妈答应「吃完药就给糖」的那颗。",
         disp="1:1 84×84",
         advice="84×84 透明底，糖纸要有明显颜色 —— 它和红药片同时摆在柜面上，两者不能同色系，"
                "否则玩家分不出「该拖哪个」。",
         content="内容 x 6..77 / y 19..64"),

    dict(id="33-05", name="黑区里的白描边气泡", file="stage3b/s3b_bubble_33.png",
         seg="3.3", prio="P1", gen=S3B,
         short="右格下半 (689,426)–(1187,614)",
         pos="3.3 · Stage/Bubbles/Bubble33 (938,520) 居中，z 70，压在右格下半那块黑里；light_text = true，"
             "字是白的。挂住不消失，3.4 换场前才退。",
         rect="(689,426)–(1187,614)　498×188",
         role="黑底上的白描边气泡：只有一圈白描边、内部**全透明**，黑区从中间透出来，所以白字读得清。",
         disp="1:1 498×188",
         advice="内部必须保持透明（现在中心 alpha = 0）。要是把里面填白，白字会变成「白底白字」，"
                "整句直接读不出来。描边手绘、粗细不匀；这是本关唯一一只「空心的」气泡。",
         content="满画布：只有描边环，内部全透明"),
]

S34 = [
    dict(id="34-01", name="左格：摊开的掌心", file="stage3b/s3b_left_palm.png",
         seg="3.4", prio="P0", gen=S3B,
         short="左格整幅 (40,34)–(604,686)",
         pos="3.4 · Stage/Panels/LeftPalm (40,34) 左上对齐，1:1 铺满左格；由 3.3 末尾那次「整屏变白」里换上"
             "（换图藏在全白里，不会看到两张图交叉），3.5 再换回躺着的人。",
         rect="(40,34)–(604,686)　564×652",
         role="贴得很近的摊开掌心：四指朝上、掌纹很淡、手腕被画幅裁掉。",
         disp="1:1 564×652",
         advice="564×652 满幅不透明。药片落点固定在屏幕 (362,524)，即贴图内 (322,490) —— "
                "掌心中央必须落在这一点，否则药会「放」在手指上。拖药的吸附半径 180 px。",
         content="满画布不透明"),

    dict(id="34-02", name="药片（拧开之后自己弹出来）", file="stage3b/s3b_pill.png",
         seg="3.4", prio="P0", gen=S3B,
         short="瓶口 (764,152) → 顶点 (814,96) → 落在 (850,275)–(934,325)",
         pos="3.4 · 拧盖特写退干净后由交互件现生成：从瓶口 (806,152) 冒出 → 抛到 (856,96) → 落到柜面 "
             "(892,300)；落定后可以拖到掌心，拖出去松手会滑回桌面。",
         rect="冒出 (764,127)–(848,177)｜落定 (850,275)–(934,325)",
         role="那粒红色药片（对应示意图 3.5 掌心里那一粒）。它出现的方式是「弹出 → 抛起 → 砸在桌面上 → 压扁回弹」。",
         disp="46×28（冒出）→ 72×43（空中）→ 84×50（落定），scale 0.55 → 1.0",
         advice="84×50 透明底、红色系（和糖必须一眼分开）。形状要简单、不要堆高光 —— 最小的时候只有 "
                "46 px 宽，细节全糊。它落地那一下会压成 1.16×0.84 再弹回来，所以画太薄会像片纸。",
         content="内容 x 5..78 / y 6..43"),

    dict(id="34-03", name="错拖提示气泡（柜子侧上方）", file="stage3b/s3b_bubble_34.png",
         seg="3.4", prio="P1", gen=S3B,
         short="柜子上方 (821,140)–(1179,288)",
         pos="3.4 · Stage/Bubbles/Bubble34 (1000,214) 居中，z 70，挂在柜子侧上方；只有把糖拖过去时冒一句"
             "（hold 2.8 s 后自己退），不走屏幕底部那套字幕。",
         rect="(821,140)–(1179,288)　358×148",
         role="小号白实心气泡：专门摆在柜子旁边，玩家一眼能把「这句话」和「柜面上的东西」连起来。",
         disp="1:1 358×148",
         advice="358×148，字号 22，最长那句（“Medicine first — then Mama can give you candy.”）在这块里会折"
                "三行 —— 内部留白别缩。形状要比 31 那只小一圈，别做成同一个模子缩放。",
         content="满画布：白实心 + 手绘边"),
]

S35 = [
    dict(id="35-01", name="大对话框（3.5 的主角）", file="stage3b/s3b_bubble_35.png",
         seg="3.5", prio="P1", gen=S3B,
         short="右上方 (656,77)–(1204,315)",
         pos="3.5 · Stage/Bubbles/Bubble35 (930,196) 居中，z 70，右上；模糊镜头推上去之后才淡入。"
             "三张字块点完后整句显在里面，3.6 开头 0.9 s 余量后再收。",
         rect="(656,77)–(1204,315)　548×238",
         role="本关最大的一只对话框：白实心、粗黑手绘边，要压住右格上半相当一块面积（提示词明确要求「大」）。",
         disp="1:1 548×238",
         advice="548×238，内部要留够一块字块的高度（每块 118×54 缩到 0.9 飞进来）；字号 34，最长那句一行约 "
                "470 px。形状要明显比 31 / 34 那两只大一圈，别只是等比放大同一个模子。",
         content="满画布：白实心 (253,250,242) + 黑边"),
]

S36 = [
    dict(id="36-01", name="台灯（3.7 之后唯一还亮的）", file="stage3/s3_lamp.png",
         seg="3.6", prio="P0", gen=S3,
         short="柜面 (660,−6)–(920,334)",
         pos="3.6 · Stage/Items/Lamp (790,164) 居中，z 0，与八音盒一起 1 s 淡入；3.7 压暗之后它是画面上"
             "唯一还亮着的东西（暖光由 37-02 叠上去）。",
         rect="(660,-6)–(920,334)　260×340",
         role="点亮的台灯：暖黄百褶灯罩 + 木杆 + 圆盘底座。",
         disp="1:1 260×340",
         advice="260×340 透明底；灯罩要亮（整段结尾只靠它），底座压在最下沿（334 那条柜面线）。"
                "**不要把灯泡的光晕画进贴图** —— 那团光是另一张 s3b_warm_glow，会做加法混合。",
         content="内容 x 36..223 / y 26..334"),

    dict(id="36-02", name="八音盒盒身（复用第一关）", file="office_stage1/1MusicBox/prop_music_box_body.PNG",
         seg="3.6", prio="P0", gen=BOX,
         short="柜面 (827,74)–(1115,389)，scale 1.26",
         pos="3.6 · Stage/Items/Musicbox (971,231) 居中，scale 1.26，z 0；3.6 淡入（比台灯晚 0.25 s）。"
             "盒子**复用第一关「The Room」那只**，不是第三关原来的 s3_musicbox。",
         rect="(827,74)–(1115,389)　289×315",
         role="八音盒盒身：白瓷 + 蓝色花纹面板 + 金色包角，正面朝玩家。",
         disp="289×315（229×250 × 1.26）",
         advice="229×250 透明底，画布中心就是盒身中心。它和盒盖（36-03）是两张，盖子在盒身之上 (0,−79)。"
                "**这是第一关与第三关共用的文件**，改这里会同时改掉第一关的八音盒关。",
         content="内容 x 25..202 / y 67..225"),

    dict(id="36-03", name="八音盒盒盖（复用第一关）", file="office_stage1/1MusicBox/prop_music_box_lid.PNG",
         seg="3.6", prio="P0", gen=BOX,
         short="盒顶 (831,92)–(1111,171)",
         pos="36-02 的子节点 (0,−79)，scale 0.97，随盒身再乘 1.26；屏幕约 x 831–1111 / y 92–171。"
             "本关不合盖，只是盖着。",
         rect="(831,92)–(1111,171)　280×79",
         role="盒盖：一块横向的盖子，右上角是掀开时会用的转轴。",
         disp="约 280×79",
         advice="229×65，横向一块；盖子宽度与盒身同为 229，换图时左右两端必须对齐盒身上沿的两个角。"
                "同样是与第一关共用的文件。",
         content="内容 x 44..183 / y 10..54"),

    dict(id="36-04", name="发条钥匙 · 状态 1（蝴蝶柄）", file="office_stage1/1MusicBox/Butterfly Winding Key.PNG",
         seg="3.6", prio="P0", gen=BOX,
         short="盒右侧 (1025,228)–(1216,351)，转轴 (1060.8,288.4)",
         pos="3.6 · 交互件 Interacts/Wind 里两层叠在同一转轴上：转轴 (1060.8, 288.4) = KEY_POS (1092,300) + "
             "杆端偏移 (−31.2,−11.6)，z 13。一上来就是这一态（蝴蝶正对镜头），点一下塌成直杆。",
         rect="(1025,228)–(1216,351)　191×123",
         role="发条钥匙的正面：两个圈 + 一根杆，杆往左插进盒身。点四下 = 转满一圈 = 1→2→1→2→1。",
         disp="191×123（239×154 × 0.8）",
         advice="两张钥匙**必须同一画布 239×154、杆在像素上完全重合**（现在杆在 x 45..159 / y 66..87）；"
                "杆的左端 (45,76) 是转轴，换图时这一点不能挪，否则圈会绕着错误的地方塌、不再像在拧。"
                "与第一关共用。",
         content="内容 x 44..166 / y 36..124"),

    dict(id="36-05", name="发条钥匙 · 状态 2（直杆）", file="office_stage1/1MusicBox/Straight Bar Winding Key.PNG",
         seg="3.6", prio="P0", gen=BOX,
         short="同 36-04 的矩形",
         pos="叠在蝴蝶柄**下面**的那一层，同一转轴、同一偏移、同一 scale；玩家点第二下 / 第四下时它露出来。",
         rect="(1025,228)–(1216,351)　191×123（与 36-04 完全重合）",
         role="钥匙侧过去 90° 的样子：圈只剩一条边，看起来像一根直杆。它和蝴蝶一压一露，就得到「圈塌下去」"
              "这个动作。",
         disp="191×123（与 36-04 同一套 position / offset / scale）",
         advice="它就是「同一把钥匙转过去」的结果，不是另一把钥匙：杆的粗细、长度、描边必须与 36-04 逐像素对得上，"
                "否则切换那一帧会看到杆跳一下。同样与第一关共用。",
         content="内容 x 44..162 / y 66..87"),
]

S37 = [
    dict(id="37-01", name="左格：身边多了一只泰迪熊", file="stage3b/s3b_left_bear.png",
         seg="3.7", prio="P0", gen=S3B,
         short="左格整幅 (40,34)–(604,686)",
         pos="3.7 · Stage/Panels/LeftBear (40,34) 左上对齐，1:1 铺满左格，替换掉 LeftGirl；同时它的 modulate "
             "被压到 (0.55, 0.53, 0.5)，配合全屏 Dim 0.62 —— 这层暗是滤镜做的，不在贴图里。",
         rect="(40,34)–(604,686)　564×652",
         role="同一张床、同一个姿势，只是枕头右边多了一只坐着的泰迪熊。",
         disp="1:1 564×652",
         advice="**必须与 32-01 同画布、同构图**（头、手、被子、枕头位置一模一样），只多一只熊 —— "
                "两张切换的那一帧，玩家不该看出「人挪了」。熊现在在贴图右上（约 x 300..410 / y 40..300），"
                "别压到脸上。",
         content="满画布不透明"),

    dict(id="37-02", name="台灯那团暖光（加法混合）", file="stage3b/s3b_warm_glow.png",
         seg="3.7", prio="P1", gen=S3B,
         short="台灯周围 (530,−10)–(1050,510)",
         pos="3.7 · Stage/WarmGlow (790,250) 居中，z 51（在压暗层 Dim 之上、气泡之下），加法混合；"
             "2 s 淡到 0.85。",
         rect="(530,-10)–(1050,510)　520×520",
         role="只剩台灯亮时那一团暖光，把「灯还在」这件事从压暗里提出来（提示词要求用滤镜做，不画死在贴图里）。",
         disp="1:1 520×520",
         advice="中心暖白 → 边缘全透明的干笔柔光。因为是加法混合，中间**不能是纯白**（会过曝成一片死白），"
                "边缘要飞出笔触；不要画任何形状或物件。",
         content="内容满画布，四边渐隐"),
]

S38 = [
    dict(id="38-01", name="下方填词气泡", file="stage3b/s3b_bubble_38.png",
         seg="3.8", prio="P1", gen=S3B,
         short="画面下方 (346,509)–(934,687)",
         pos="3.8 · Stage/Bubbles/Bubble38 (640,598) 居中，z 70，画面下方正中；先显「Baby, ____.」，"
             "词填进去后同一只气泡换整句（不重新淡入）。",
         rect="(346,509)–(934,687)　588×178",
         role="填词用的白实心气泡：中间那句留白等着被填，就是本关的最后一个交互。",
         disp="1:1 588×178",
         advice="588×178，中间要留出「一句模板 + 一个词」的宽度，字号 32。模板里的下划线是文字本身，"
                "不要画进贴图 —— 画进去会和填进去的词叠在一起。",
         content="满画布：白实心 + 手绘边"),

    dict(id="38-02", name="台灯开关（点一下关灯）", file="stage3/s3_switch.png",
         seg="3.7", prio="P0", gen=S3,
         short="右格左侧 (645,192)–(755,332)",
         pos="3.2 起就摆在右格（z 13，压住柜面与抽屉，被妈妈的手 z 14 与大对话框挡着）；3.7 才轮得到它 —— "
             "按一下，这一段交出去，接着是「睡吧」。",
         rect="(645,192)–(755,332)　110×140",
         role="台灯的小开关，按一下关灯。",
         disp="1:1 110×140",
         advice="110×140 透明底。它和台灯不是一套画风（来自旧的 stage3 那批占位图），如果要统一，"
                "按 36-01 的线稿笔性重画最省事；命中半径 130 px 按 (700,262) 判。",
         content="内容 x 16..93 / y 16..123"),
]

GROUPS = [
    ("通用层（全程）", G),
    ("3.1 · 黑场：一盏灯，两句内心话", S31),
    ("3.2 · 双格亮起：妈妈的手与那块毛巾", S32),
    ("3.3 · 手撤走：柜面浮现，右格下半沉进黑", S33),
    ("3.4 · 摊开的掌心：拧盖、药片弹出来", S34),
    ("3.5 · 变白、模糊，大对话框", S35),
    ("3.6 · 台灯与八音盒：上发条", S36),
    ("3.7 · 压暗，只剩台灯与一只熊", S37),
    ("3.8 · 填词：宝宝啊，睡吧", S38),
]
ALL = [e for _, grp in GROUPS for e in grp]


# ---------------------------------------------------------------- 工具

def png_size(path):
    with open(path, "rb") as f:
        head = f.read(33)
    w, h = struct.unpack(">II", head[16:24])
    ct = head[25]
    return w, h, ("透明底" if ct in (4, 6) else "不透明")


def set_font(run, size=10.5, bold=False, color=INK, italic=False):
    run.font.name = FONT
    run.font.size = Pt(size)
    run.font.bold = bold
    run.font.italic = italic
    run.font.color.rgb = color
    rpr = run._element.get_or_add_rPr()
    rf = rpr.find(qn("w:rFonts"))
    if rf is None:
        rf = rpr.makeelement(qn("w:rFonts"), {})
        rpr.append(rf)
    rf.set(qn("w:eastAsia"), FONT)
    rf.set(qn("w:ascii"), FONT)
    rf.set(qn("w:hAnsi"), FONT)


def add_rich(p, text, size=10.5, color=INK, bold=False, italic=False):
    """把 **…** 当作加重：成对的星号之间的那段用粗体，星号本身不落进文档。"""
    for i, seg in enumerate(text.split("**")):
        if not seg:
            continue
        set_font(p.add_run(seg), size, bold or (i % 2 == 1), color, italic)


def para(doc, text="", size=10.5, bold=False, color=INK, align=None,
         space_before=0, space_after=3, italic=False):
    p = doc.add_paragraph()
    if align is not None:
        p.alignment = align
    pf = p.paragraph_format
    pf.space_before = Pt(space_before)
    pf.space_after = Pt(space_after)
    pf.line_spacing = 1.18
    if text:
        add_rich(p, text, size, color, bold, italic)
    return p


def heading(doc, text, level=2):
    p = doc.add_paragraph(text, style="Heading %d" % level)
    p.paragraph_format.space_before = Pt(14 if level == 2 else 10)
    p.paragraph_format.space_after = Pt(6)
    p.paragraph_format.keep_with_next = True
    for r in p.runs:
        set_font(r, 16 if level == 2 else 13, True, ACCENT if level == 3 else INK)
    return p


def shade_paragraph(p, fill="F3F2EF"):
    ppr = p._p.get_or_add_pPr()
    shd = ppr.makeelement(qn("w:shd"), {})
    shd.set(qn("w:val"), "clear")
    shd.set(qn("w:color"), "auto")
    shd.set(qn("w:fill"), fill)
    ppr.append(shd)


def label_line(doc, label, text):
    p = doc.add_paragraph()
    p.paragraph_format.space_before = Pt(0)
    p.paragraph_format.space_after = Pt(2)
    p.paragraph_format.line_spacing = 1.15
    set_font(p.add_run(label), 10.5, True, ACCENT)
    add_rich(p, text, 10.5, INK)
    return p


def display_px(w, h):
    """等比缩放：最大 2 倍放大，最长边不超过 500px，高度不超过 400px。不裁切。"""
    k = min(2.0, 500.0 / w, 400.0 / h)
    return w * k, h * k, k


def table(doc, cols, widths, rows, foot=None):
    t = doc.add_table(rows=1, cols=len(cols))
    t.style = "Table Grid"
    t.alignment = WD_TABLE_ALIGNMENT.CENTER
    t.autofit = False
    for i, (c, w) in enumerate(zip(cols, widths)):
        t.columns[i].width = Inches(w)
        cell = t.rows[0].cells[i]
        cell.width = Inches(w)
        cell.text = ""
        p = cell.paragraphs[0]
        p.paragraph_format.space_after = Pt(0)
        set_font(p.add_run(c), 9, True, INK)
    for vals in rows:
        row = t.add_row()
        for i, val in enumerate(vals):
            c = row.cells[i]
            c.width = Inches(widths[i])
            c.text = ""
            p = c.paragraphs[0]
            p.paragraph_format.space_after = Pt(0)
            p.paragraph_format.line_spacing = 1.0
            set_font(p.add_run(val), 8.5, i == 0, INK if i < len(vals) - 1 else ACCENT)
    if foot:
        para(doc, foot, 9.5, False, GREY, space_before=6, space_after=8)
    return t


# ---------------------------------------------------------------- 文档

def build():
    doc = Document()
    sec = doc.sections[0]
    sec.page_width = Inches(8.268)
    sec.page_height = Inches(11.693)
    sec.left_margin = Inches(1.25)
    sec.right_margin = Inches(1.25)
    sec.top_margin = Inches(0.9)
    sec.bottom_margin = Inches(0.9)

    normal = doc.styles["Normal"]
    normal.font.name = FONT
    normal.font.size = Pt(10.5)
    normal.font.color.rgb = INK
    normal._element.rPr.rFonts.set(qn("w:eastAsia"), FONT)

    # 封面
    para(doc, "《甜梦》第一周目 · 第三关「睡吧」", 20, True, INK,
         WD_ALIGN_PARAGRAPH.CENTER, 22, 4)
    para(doc, "美术素材替换对照表", 20, True, INK,
         WD_ALIGN_PARAGRAPH.CENTER, 0, 10)
    para(doc, "仅收录有效素材 · 附美术原图 / 尺寸 / 出现位置 / 在画面里的作用 / 替换建议",
         11, False, GREY, WD_ALIGN_PARAGRAPH.CENTER, 0, 14)
    para(doc, "项目：SweetDream v0.9　｜　统计日期：2026-11-06　｜　有效贴图：%d 张" % len(ALL),
         10.5, False, INK, WD_ALIGN_PARAGRAPH.CENTER, 0, 3)
    para(doc, "范围：memory_08「Sleep Now」= level_memory_08_sleep_v2.tscn（level_index 第 10 关，"
              "memory_08b_sleep.tres）· 段落 3.1 → 3.8 · 六个手势",
         10.5, False, INK, WD_ALIGN_PARAGRAPH.CENTER, 0, 3)
    para(doc, "（第一关 / 第二关的对照表见 docs/第一周目第一大关_美术替换对照素材.docx、"
              "docs/第一周目第二关_放风筝_美术替换对照素材.docx）",
         9.5, False, GREY, WD_ALIGN_PARAGRAPH.CENTER, 0, 16)

    # 一、口径
    heading(doc, "一、范围与判定口径", 2)
    label_line(doc, "范围：", "第一周目 level_index.tres 第 10 关「睡吧」这一场，以及它用到的六件交互、"
               "五只气泡、四层全局 UI。旧版卧室关（level_memory_08_sleep.tscn / bedroom_stage.gd / "
               "assets/art/stage3 里大部分图）仍在仓库里留作备份，但已不被索引引用，本册不收录。")
    label_line(doc, "有效素材 = ", "这一场运行时确实被加载并显示的 PNG。判定来源："
               "level_memory_08_sleep_v2.tscn 的 ext_resource；sleep_panel_stage.gd 里 Stage3bAssets / "
               "Stage3Assets 的动态加载；SleepBeat.tscn 的 key_texture / key_bar_texture；"
               "全局 GameFrame（frame_style = 3）与 HighlightEffect。只在注册表里定义、本关没引用的一律不收录"
               "（见第五节）。")
    label_line(doc, "优先级：", "P0 主体大图（人物 / 柜面 / 道具 / 灯，必换）｜ P1 气泡与画框（次必换）｜ "
               "P2 光晕（通常不必换，只做风格统一）。")
    label_line(doc, "读图说明：", "每张图按原始比例完整显示、不裁切；最长边限 500 px、高限 400 px、"
               "最大放大 2 倍。图片所在段落铺了一层极浅的灰底，仅用来让透明底（白色线稿、白毛巾）看得清，"
               "这层灰底不属于素材本身。")
    label_line(doc, "坐标：", "全部为 1280×720 基准分辨率下的屏幕像素（project.godot 里 viewport 1280×720、"
               "stretch = canvas_items，窗口怎么缩放都用这套坐标）。「屏幕占位」是这个节点在画面上占的矩形，"
               "「画布内内容」是贴图里真正有像素的那一块 —— 两者不同时说明画布是留白的，别按矩形去画。")
    label_line(doc, "编号：", "G- = 全程通用的全局层；31…38 = 提示词里的 3.1…3.8 段。"
               "总览表「段落」列用的就是这组简写。")

    # 二、版式
    heading(doc, "二、这一关的版式（先看这张，再看单张）", 2)
    para(doc, "这一关没有背景图。整屏是一张**黑纸**，上面并排放两格暖白纸面，全部由 ColorRect 与贴图拼出来：",
         10.5, False, INK, space_after=6)
    table(doc, ["区域 / 落点", "屏幕矩形 / 坐标", "是什么", "由谁画"],
          [0.98, 1.52, 1.9, 1.36],
          [["左格", "(40,34)–(604,686)\n564×652", "躺着糖糖的那格纸面", "ColorRect LeftCell + 32-01 整幅贴图"],
           ["右格", "(636,34)–(1240,686)\n604×652", "床头柜那一列", "ColorRect RightCell + 33-01 / 32-04"],
           ["柜面线", "y ≈ 334，横贯右格", "木色桌沿：道具都站在这条线上", "33-01 贴图里 y 294..354 那条带"],
           ["右格下半", "(636,334)–(1240,686)", "三层抽屉", "32-04"],
           ["额头落点", "(322,246)", "毛巾 / 药片 / 手要放到的地方", "判定点（写死在 sleep_beat.gd）"],
           ["掌心落点", "(362,524)", "药片要放到的掌心中央", "判定点"],
           ["瓶口 / 瓶盖", "(806,124)", "瓶盖、拧盖特写、药片冒出点", "判定点 + 33-02 / 33-03"],
           ["发条转轴", "(1060.8, 288.4)", "钥匙绕这一点转", "判定点（KEY_POS + 杆端偏移）"]],
          foot="这些坐标写死在 sleep_beat.gd 的常量里（FOREHEAD / PALM / CAP_POS / KEY_POS …）与 "
               "level_memory_08_sleep_v2.tscn 的节点 position 里。换美术时按这张表摆位置，不用改代码。")
    label_line(doc, "没有贴图的部分：", "黑纸底、两格纸面、3.3 的黑区、3.7 的压暗、3.5 的模糊、"
               "3.3 / 3.5 的整屏变白、收尾的黑场 —— 全是 ColorRect + shader，没有文件可覆盖；"
               "3.5 的字块（118×54 纸片 + 一行字）与 3.8 的两个白词，也是代码画的。")

    # 三、总览
    heading(doc, "三、素材总览（%d 张）" % len(ALL), 2)
    rows = []
    for e in ALL:
        w, h, _ = png_size(os.path.join(ART, e["file"]))
        rows.append([e["id"], os.path.basename(e["file"]), "%d×%d" % (w, h),
                     e["seg"], e["short"], e["prio"]])
    table(doc, ["编号", "文件名", "尺寸(px)", "段", "出现位置 / 屏幕占位", "优先级"],
          [0.58, 1.55, 0.72, 0.4, 2.16, 0.34], rows,
          foot="合计 %d 张：全局 %d · 3.1 %d · 3.2 %d · 3.3 %d · 3.4 %d · 3.5 %d · 3.6 %d · 3.7 %d · 3.8 %d。"
               % (len(ALL), len(G), len(S31), len(S32), len(S33), len(S34), len(S35), len(S36),
                  len(S37), len(S38)))

    # 四、卡片
    heading(doc, "四、逐段对照卡片", 2)
    for title, grp in GROUPS:
        heading(doc, title, 3)
        for e in grp:
            path = os.path.join(ART, e["file"])
            w, h, alpha = png_size(path)
            dw, dh, k = display_px(w, h)

            para(doc, "%s　%s　%s" % (e["id"], e["name"], os.path.basename(e["file"])),
                 12.5, True, INK, space_before=10, space_after=3)

            p = doc.add_paragraph()
            p.alignment = WD_ALIGN_PARAGRAPH.CENTER
            p.paragraph_format.space_before = Pt(2)
            p.paragraph_format.space_after = Pt(2)
            p.paragraph_format.keep_with_next = True
            shade_paragraph(p)
            p.add_run().add_picture(path, width=Inches(dw / 96.0), height=Inches(dh / 96.0))

            para(doc, "图 %s　%s　·　图中显示 %d×%d px（原图 %d×%d，约 %d%%）" %
                 (e["id"], os.path.basename(e["file"]), round(dw), round(dh), w, h, round(k * 100)),
                 9, False, GREY, WD_ALIGN_PARAGRAPH.CENTER, 0, 5)

            label_line(doc, "图片大小：", "%d×%d px（%s）" % (w, h, alpha))
            label_line(doc, "画布内内容：", e["content"])
            label_line(doc, "游戏内显示：", e["disp"])
            label_line(doc, "屏幕占位：", e["rect"])
            label_line(doc, "出现位置：", e["pos"])
            label_line(doc, "在这里的作用：", e["role"])
            label_line(doc, "替换建议：", e["advice"])
            label_line(doc, "原图：", "assets/art/%s　｜　生成器：%s　｜　优先级：%s" %
                       (e["file"], e["gen"], e["prio"]))

    # 五、未收录
    heading(doc, "五、不收录的图（本关不出现）", 2)
    label_line(doc, "旧卧室版那 15 张：", "s3_bg_bedroom / s3_bg_white / s3_quilt / s3_cabinet / s3_mother / "
               "s3_hand_mother / s3_hand_open / s3_towel / s3_pill / s3_musicbox / s3_wind_key / s3_bear / "
               "s3_bedrail_shadow / s3_sheet_corner / s3_icu_light。旧场景 level_memory_08_sleep.tscn 与 "
               "bedroom_stage.gd、interact_towel / dose / wind / switch 仍留在仓库里做备份，但 "
               "level_index.tres 已经指向 memory_08b_sleep.tres，这些图运行时一张都不会加载。"
               "**不要照着它们产出正式美术** —— 版式、构图、尺寸全作废了。")
    label_line(doc, "s3_hospital_bed：", "旧版结局页 EpisodeEnding 那张黑白病床；结局页已改成纯黑 + 底部对话框"
               "（ui_cry_bubble），这张图现在没有地方用，属结局、不在本关。")
    label_line(doc, "s3b_warm_glow 的另一半：", "3.7 的压暗（Dim 0.62）不是贴图，是 ColorRect 的 alpha；"
               "把暗画进 s3b_warm_glow 会让台灯周围也一起灰掉。")
    label_line(doc, "拧盖特写（3.4 的单独界面）：", "DoseCapFocus 整屏是**代码画的**（椭圆盖顶 + 瓶颈 + 瓶身，"
               "全部用 draw_* 与常量画，没有一张贴图）。想换成美术版，要先加贴图字段再改绘制，不是覆盖文件能解决的。")
    label_line(doc, "全局 UI 的其余几张：", "ui_dialogue_bubble / ui_dialogue_next / ui_dialogue_tag 属于"
               "底部字幕与名牌，本关台词全走 SleepBubble（自带贴图），不显示；ui_picture_frame / "
               "ui_sketch_frame（棕）/ ui_sketch_frame_sky / ui_sketch_frame_green / ui_sketch_frame_5 "
               "是别的 frame_style，本关只用 SketchInk。")

    # 六、要点
    heading(doc, "六、替换操作要点", 2)
    for i, s in enumerate([
        "同名、同路径、同画布尺寸覆盖 PNG（宽高严格等于本表「图片大小」）。场景 .tscn、.tres 数据、"
        "脚本里的引用与坐标都不用改。",
        "覆盖后重跑 godot --headless --path . --import 刷新 .godot/imported 缓存，再跑 tools/validate.gd 与 "
        "tools/sleep_probe.tscn（会走一遍并在 15 个关键帧截图），最后 tools/sleep_flow_test.tscn 确认六段手势仍通。",
        "一张图多处使用、跨关共用，改之前先确认：office_stage1/1MusicBox 里的 4 张（盒身 / 盒盖 / 两把钥匙）"
        "**第一关与第三关共用**；fx_glow_soft 全篇共用；ui_sketch_frame_ink 目前只有这一关用（frame_style = 3）。",
        "32-01 与 37-01 必须成套：同画布、同构图，只差一只泰迪熊；36-04 与 36-05 必须成套：同画布、杆逐像素重合。"
        "这两组不一致，切换的那一帧就会跳。",
        "透明底图不要填白底，不透明贴图不要开 alpha：32-01 / 34-01 / 37-01 / 32-04 是满幅不透明的（纸色已烘进去），"
        "33-01 与 32-02 是大部分透明的（留白给别的层），两类不能混。",
        "尺寸相关的红线：柜面线 y = 334、额头 (322,246)、掌心 (362,524)、瓶口 (806,124)、转轴 (1060.8,288.4)。"
        "这五个点决定道具「站不站得住、放不放得对」，改贴图不改这五点。",
        "若确实要改画布尺寸，必须同步改 .tscn 的 position / scale / centered，以及 sleep_beat.gd 里的常量与 "
        "hint_radius_px，不能只换图。",
    ], 1):
        para(doc, "%d. %s" % (i, s), 10.5, False, INK, space_after=4)

    # 七、自检
    heading(doc, "七、换完怎么验", 2)
    para(doc, "四条命令都在开发档上跑（user://sweet_dream_dev.json），不碰玩家存档：",
         10.5, False, INK, space_after=4)
    for cmd, desc in [
        ("godot --headless --path . --import", "把新图吃进 .godot/imported；漏跑会看到旧图"),
        ("godot --headless --path . --script res://tools/validate.gd", "资源校验，期望 FAILED: 0"),
        ("godot --path . tools/sleep_probe.tscn", "走一遍 3.1→3.8，15 个关键帧截图到 docs/shots/（v1_intro_lamp … v12_black）"),
        ("godot --headless --path . tools/sleep_flow_test.tscn", "六段手势是否仍能走完，期望 ALL DONE: true"),
    ]:
        p = doc.add_paragraph()
        p.paragraph_format.space_before = Pt(2)
        p.paragraph_format.space_after = Pt(2)
        p.paragraph_format.left_indent = Pt(10)
        set_font(p.add_run(cmd), 9.5, True, ACCENT)
        set_font(p.add_run("　→　" + desc), 9.5, False, GREY)

    para(doc, "—— 本表由 tools/gen_doc_art_replace_sleep.py 生成，换图后可重跑刷新。",
         9, False, GREY, WD_ALIGN_PARAGRAPH.CENTER, 14, 0)

    doc.save(OUT)
    print("OK:", OUT)
    print("items:", len(ALL))


if __name__ == "__main__":
    build()
