#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""生成《甜梦》第一周目·第二关「放风筝」美术替换对照素材 docx。

范围（按 level_index.tres 的顺序，第一周目第二大关「放风筝」整段）：
    memory_06       书桌做风筝
    memory_07       天空放风筝（漫画分镜）
    memory_07_cry   掉眼泪 / 掌心里的糖
    memory_07_kite_away  风筝飞走 CG

只收录运行时确实被加载并显示的 PNG；图片全部按原始比例完整显示、不裁切。
换正式美术后重跑本脚本即可刷新这份对照表：
    python3 tools/gen_doc_art_replace_kite.py

用法：零第三方依赖之外的 python-docx（1.2+）。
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
OUT = os.path.join(ROOT, "docs", "第一周目第二关_放风筝_美术替换对照素材.docx")

FONT = "微软雅黑"
INK = RGBColor(0x22, 0x20, 0x1E)
GREY = RGBColor(0x66, 0x62, 0x5C)
ACCENT = RGBColor(0x8A, 0x3A, 0x2E)


# ---------------------------------------------------------------- 数据
# 每条：编号 / 中文名 / 文件 / 关卡 / 出现位置 / 作用 / 游戏内显示 / 替换建议 / 生成器 / 优先级 / 总览简称

G = [
    dict(id="G-01", name="速写漫画分镜画框", file="ui_sketch_frame.png", level="通用", prio="P1",
         gen="gen_sketch_frame.py", pos_short="四场全程全屏画框",
         pos="四场全程 · 全局 GameFrame/SketchBorder（CanvasLayer 5），全屏 1280×720，压在世界上、旁白与对话框之下。四场 LevelData.frame_style 均为 1。",
         role="给整段「放风筝」统一的手绘速写分镜边框：粗黑抖动钢笔线 + 断续铅笔起稿线、四角出头交叉；框外不透明，顺手切掉超出画幅的部分。",
         disp="1:1 全屏 1280×720",
         advice="保持 1280×720 与四边手绘边框，画幅中央必须全透明；只改线条质感与纸白框外，不要填白、不要自带页码或 UI。ui_picture_frame.png 是 frame_style=0 的旧灰框备用样式，这四场都没启用，别改错文件。"),
    dict(id="G-02", name="柔光 / 台灯暖光 / 呼吸高亮", file="fx_glow_soft.png", level="通用", prio="P2",
         gen="gen_art.py", pos_short="四场交互高亮 + 书桌台灯/窗光",
         pos="四场：交互解锁时全局 HighlightEffect 挂一圈呼吸柔光（书桌 hint_radius 280、放风筝词卡 300 / 线轴 190、掌心糖 104）；书桌关另有 Scenery/LampGlow (1040,150) ×(3.4,2.6) α0.045 与 WindowLight (620,300) ×(2.4,2.0) α0.03。Interact_Craft/StationGlow 在本关 station_glow_alpha=0，不显示。",
         role="一层无形状的径向柔光：程序把它拉成圆罩表示「这里可以点」，或拉成极大极淡的椭圆当台灯暖光 / 窗光。",
         disp="被程序任意拉伸（256px 原图可放到 560px 或压成扁椭圆），无定值",
         advice="中心亮白 → 边缘全透明的无形状光斑；程序会拉伸、旋转、调色，绝不能画具体物件、硬边或文字。改画布尺寸要同步各 .tscn 的 scale。"),
    dict(id="G-03", name="成品弹出的光点粒子", file="fx_spark.png", level="06", prio="P2",
         gen="gen_art.py", pos_short="书桌关每步成品出现时的光点",
         pos="书桌关 · InteractCraft._use() → Vfx.motes()：每完成一步，在台面中央 (640,350) 周围 120×120 区域升起 14 颗粒子，五步共五次。",
         role="材料滑进红虚线框、成品弹出那一下的金色尘埃，给「做出来了」一个很轻的反馈。",
         disp="粒子缩放 0.05–0.16 → 单颗约 3–10 px",
         advice="一颗柔边圆点、透明底即可；不要画星形、箭头或文字。四场里只有书桌关用得到。"),
]

S06 = [
    dict(id="06-01", name="俯拍书桌背景", file="stage2/s2_bg_desk.png", level="06", prio="P0",
         gen="gen_desk_scene.py（须最后跑）", pos_short="书桌关全屏背景",
         pos="memory_06 · Backdrop，centered = false，(0,0) 左上角对齐，z = -20，全屏；上方压着 Scenery 两层柔光，中央是 Interact_Craft。",
         role="整段的底：纸白桌面 + 极淡木纹 / 纸纹、右上暖黄台灯光、右侧两张斜摊宣纸（淡墨字）、中上毛笔与红色小印章、左下台灯杆曲线。中央刻意留一大块空白。",
         disp="1:1 全屏 1280×720",
         advice="整幅不透明桌面；(640,350) 附近必须留白给红色虚线框和五步成品。七件材料、红虚线框（InteractCraft._draw 运行时画）、底部台词气泡都不要画进底图。生成器会覆盖 gen_stage2_assets.py 的旧暖木桌版本。"),
    dict(id="06-02", name="细竹条（第 1 步 · 骨架）", file="stage2/s2_bamboo.png", level="06", prio="P0",
         gen="gen_stage2_assets.py", pos_short="桌面 Item0 (890,150)",
         pos="Interact_Craft/Item0，屏幕 (890,150)（Craft 实例 (640,372) + 本地 (250,-222)），scale_k 0.92；第 1 步被拖进中央红虚线框。",
         role="制作风筝的第一件原料，拖进框后变成 s2_kite_frame（骨架）。",
         disp="≈ 294×28 px",
         advice="横向细竹条、透明底、320×30；七件材料要维持相近的视觉重量，别把竹条画成整根粗竹。"),
    dict(id="06-03", name="宣纸（第 2 步 · 糊纸）", file="stage2/s2_paper_sheet.png", level="06", prio="P0",
         gen="gen_stage2_assets.py", pos_short="桌面 Item1 (1080,330)",
         pos="Item1，屏幕 (1080,330)（本地 (440,-42)），scale_k 0.95；第 2 步。",
         role="第二件原料，糊到骨架上，成品切到 s2_kite_skinned。",
         disp="≈ 209×152 px",
         advice="220×160 透明底，一张摊开的宣纸；不要画成叠好的一摞或带字的作业本。"),
    dict(id="06-04", name="颜料（第 3 步 · 上色）", file="stage2/s2_paint.png", level="06", prio="P0",
         gen="gen_stage2_assets.py", pos_short="桌面 Item2 (940,430)",
         pos="Item2，屏幕 (940,430)（本地 (300,58)），scale_k 0.9；第 3 步。",
         role="第三件原料，给燕子点眼睛 / 上色，成品切到 s2_kite_painted。",
         disp="≈ 117×117 px",
         advice="130×130 透明底，一盒颜料或调色盘；与剪刀、胶水同一套线稿笔性。"),
    dict(id="06-05", name="剪刀（第 4 步 · 剪形）", file="stage2/s2_scissors.png", level="06", prio="P0",
         gen="gen_stage2_assets.py", pos_short="桌面 Item3 (1110,157)",
         pos="Item3，屏幕 (1110,157)（本地 (470,-215)），scale_k 0.95；第 4 步。",
         role="第四件原料，沿画好的线剪出翅膀，成品切到 s2_kite_trimmed。",
         disp="≈ 143×72 px",
         advice="150×76 透明底，横向张开的剪刀；保持扁长比例，别画成竖着的。"),
    dict(id="06-06", name="胶水（第 5 步 · 粘牢）", file="stage2/s2_glue.png", level="06", prio="P0",
         gen="gen_stage2_assets.py", pos_short="桌面 Item4 (250,330)",
         pos="Item4，屏幕 (250,330)（本地 (-390,-42)），scale_k 0.9；第 5 步，做完这一步整件交互完成。",
         role="最后一件原料，粘好后成品切到 s2_kite_glued（完成的风筝）。",
         disp="≈ 76×117 px",
         advice="84×130 透明底，竖立的胶水瓶；五件原料按「拖进框」的顺序放在桌面四周，别挤在中央。"),
    dict(id="06-07", name="旧教材 A（错项）", file="stage2/s2_old_book_a.png", level="06", prio="P0",
         gen="gen_desk_scene.py", pos_short="桌面 Item5 (165,150)",
         pos="Item5，屏幕 (165,150)（本地 (-475,-222)），scale_k 0.85；左上与 B 叠放，命中按「离鼠标最近」判定（_nearest_item）。",
         role="两个错项之一：点 / 拖它只会晃一下、念一句糖糖的 OS，不惩罚也不推进步骤。",
         disp="≈ 170×221 px",
         advice="200×260 透明底，泛黄旧教材、书脊微翘；与 B 要能看出是两本叠着的书，但别共用同一张图（错项各说一句话）。"),
    dict(id="06-08", name="旧教材 B（错项）", file="stage2/s2_old_book_b.png", level="06", prio="P0",
         gen="gen_desk_scene.py", pos_short="桌面 Item6 (290,140)",
         pos="Item6，屏幕 (290,140)（本地 (-350,-232)），scale_k 0.85；与 A 部分重叠。",
         role="第二个错项，同样只给一句 OS、不推进步骤。",
         disp="≈ 170×221 px",
         advice="200×260 透明底，倾斜角度与 A 略错开，方便玩家分辨点到了哪一本。"),
    dict(id="06-09", name="风筝成品 ① 骨架", file="stage2/s2_kite_frame.png", level="06", prio="P0",
         gen="gen_stage2_assets.py", pos_short="台面中央 (640,350) 五阶段",
         pos="Interact_Craft/Made，屏幕 (640,350)（station 本地 (0,-22) + Craft (640,372)），made_scale 1.05；replace_made = true，同一时刻只显示最新那一步，前一张原地淡出。",
         role="五阶段成品的第 1 张：竹条绑成的菱形骨架。",
         disp="≈ 294×231 px",
         advice="五张成品必须同画布 280×220、同一只风筝、同一角度、同一中心，只改制作阶段；改尺寸或把风筝画偏会让五步切换时「跳一下」。"),
    dict(id="06-10", name="风筝成品 ② 糊纸", file="stage2/s2_kite_skinned.png", level="06", prio="P0",
         gen="gen_stage2_assets.py", pos_short="台面中央 (640,350) 五阶段",
         pos="同 06-09（Made 节点 / replace_made），第 2 步显示。",
         role="五阶段成品的第 2 张：骨架上蒙好宣纸。",
         disp="≈ 294×231 px",
         advice="与其余四张成套替换，画布与构图框严格一致。"),
    dict(id="06-11", name="风筝成品 ③ 上色", file="stage2/s2_kite_painted.png", level="06", prio="P0",
         gen="gen_stage2_assets.py", pos_short="台面中央 (640,350) 五阶段",
         pos="同 06-09，第 3 步显示。",
         role="五阶段成品的第 3 张：纸上画了墨燕、点了眼睛。",
         disp="≈ 294×231 px",
         advice="与其余四张成套替换；这一步开始出现燕子图案，要和后面 CG 里的那只燕子是同一只。"),
    dict(id="06-12", name="风筝成品 ④ 剪形", file="stage2/s2_kite_trimmed.png", level="06", prio="P0",
         gen="gen_stage2_assets.py", pos_short="台面中央 (640,350) 五阶段",
         pos="同 06-09，第 4 步显示。",
         role="五阶段成品的第 4 张：沿墨线剪出燕子翅膀的轮廓。",
         disp="≈ 294×231 px",
         advice="与其余四张成套替换，外轮廓变化要克制，别让风筝整体大小跳变。"),
    dict(id="06-13", name="风筝成品 ⑤ 完成", file="stage2/s2_kite_glued.png", level="06", prio="P0",
         gen="gen_stage2_assets.py", pos_short="台面中央 (640,350) 五阶段",
         pos="同 06-09，第 5 步显示并一直留到切关。",
         role="五阶段成品的最后一张：粘好、能拿去放的完整燕子风筝。",
         disp="≈ 294×231 px",
         advice="与其余四张成套替换；这一张是玩家记住「自己做的风筝」的样子，后面三场里的风筝建议沿用同一造型。"),
]

S07 = [
    dict(id="07-01", name="纸白偏蓝的天空通底", file="kc_sky.png", level="07", prio="P0",
         gen="gen_kite_comic.py", pos_short="放风筝关全屏背景",
         pos="memory_07 · Sky，z = -20，centered = false，(0,0) 全屏；云、两只别人的风筝、纸白窄格、分格白沟全部叠在它上面。",
         role="天空漫画分镜的底色：纸白偏蓝、极淡渐变，让白线稿与半透明气泡都能读出来。",
         disp="1:1 全屏 1280×720",
         advice="整幅不透明天空；不要把云、风筝、白沟、对话气泡画进背景（它们都是独立贴图或运行时画的）。"),
    dict(id="07-02", name="线稿云 A", file="kc_cloud_a.png", level="07", prio="P0",
         gen="gen_kite_comic.py", pos_short="天空 (250,152)",
         pos="CloudA，(250,152)，1:1；开场四句、右格划入、选词、放线、断线全程都在。",
         role="左上一朵静止的线稿云，给天空一点空间和「今天天气真好」的轻盈感。",
         disp="460×240 px（1:1）",
         advice="透明底、白色柔边线稿云；不要自带投影或蓝色天空块（背景已经画了）。"),
    dict(id="07-03", name="线稿云 B", file="kc_cloud_b.png", level="07", prio="P0",
         gen="gen_kite_comic.py", pos_short="天空 (1120,230)",
         pos="CloudB，(1120,230)，scale 0.85；与 A 同一层，全程显示。",
         role="右上第二朵云，和 A 一起把画面上方撑开；放线时主角风筝会升到它附近。",
         disp="≈ 340×179 px",
         advice="400×210 透明底，形状与 A 有别；两张云都不要画进 cg_sky.png 或其它背景。"),
    dict(id="07-04", name="燕子风筝（别人那只 + 主角那只）", file="kc_kite_a.png", level="07", prio="P0",
         gen="gen_kite_comic.py", pos_short="KiteSmall (480,318) / KiteMain 升空",
         pos="一图两用：KiteSmall (480,318) ×0.82 ≈180×180（开场天空里别人的风筝，选词后随 _static_a 淡出）；KiteMain 默认隐藏，从 (900,548) 随线轴 line_out() 升到 (1000,158)，断线后再往右上飘 (≈1112,42)、缩小、淡出。",
         role="菱形 + 十字骨 + 短尾的燕子风筝线稿；既是「天上好多人在放风筝」的远景，也是玩家自己放上去的那只。",
         disp="180×180（小）／缩放 0.92×(0.55+0.45·line_out) ≈ 111–202 px（主角）",
         advice="220×220 透明底、中心对齐；尾巴接点在贴图中心下方 (0,52)（kite_tail），主线从线轴 (272,404) 牵到它，换图别把重心或尾巴画偏。断掉的那截线由 Stage._draw() 每帧画，不要烘焙进图里。"),
    dict(id="07-05", name="远处的小风筝 B", file="kc_kite_b.png", level="07", prio="P1",
         gen="gen_kite_comic.py", pos_short="天空 (880,158)",
         pos="KiteFar，(880,158)，1:1；与 KiteSmall 一起在选词之后淡出。两条背景牵引线由 SkyStrings（z = -2）顺着美术那根线补到画面底边，压在纸白格下。",
         role="远处第三只风筝，让「好多孩子在放风筝」这句台词成立。",
         disp="176×176 px（1:1）",
         advice="176×176 透明底，形状和 kc_kite_a 略作区分；牵引线是代码画的，别在图里画长线。"),
    dict(id="07-06", name="可平移的底格（草地背景）", file="kc_panel.png", level="07", prio="P0",
         gen="make_kc_panel.py", pos_short="分镜窄格（右 x1280 → 左 x0）",
         pos="ComicPanel/Paper，centered = false；整格从 x=1280 划到 x=523（右窄格，停满 2 秒），再挪到 x=0（左窄格），z = 1。",
         role="分镜里那一格的满幅背景（现在是草地 + 天）：把底下的天空、别人的风筝线整段盖住，只留「手拿风筝 / 手 + 线轴」特写。",
         disp="523×720 px（1:1，整格平移）",
         advice="交付按 1280×720 整幅给（和游戏画布同尺寸），内容画在画布右沿那条 520px 竖条里（x=760..1279），左边透明；tools/make_kc_panel.py 会把它 1:1 裁进 523×720（左留 3px 透明、内容落在 3..522），所以两边都别加白边或描边。不要把人或风筝画进这张图（那是下面两张透明特写），否则平移时会跟画面一起动、看着像贴纸。"),
    dict(id="07-07", name="分格白沟 + 手绘竖笔", file="kc_split.png", level="07", prio="P1",
         gen="gen_kite_comic.py", pos_short="分格竖笔 x696 → x526",
         pos="SplitLayer/Divider（CanvasLayer 6），开局隐藏；右格划入时 x = 696（= 720 − 24），格子左移后 x = 526（= 550 − 24），一路显示到关末。",
         role="把画幅切成左右两格：中间一条纸白沟 + 两侧各一条手绘竖笔，白沟顶到画面上下边、切断全局画框的横线。",
         disp="48×720 px（1:1）",
         advice="48×720，白沟必须一路顶到上下边，两侧各一条竖笔；不要画横向分隔线，也不要在沟里写字。"),
    dict(id="07-08", name="手举风筝特写（选词前）", file="kc_hand_kite.png", level="07", prio="P0",
         gen="gen_kite_comic.py", pos_short="窄格内 · LINES→CHOOSE 显示",
         pos="ComicPanel/HandKite，centered = false，跟着纸白格一起平移；开场至选词阶段显示，玩家选「蓝的」进 FLY 之后隐藏。",
         role="右格划入时那格特写：手举着刚做好的风筝、线从手里飘出来。按「第二关修改案」与放线用的手 + 线轴图完全分开。",
         disp="560×720 px（1:1）",
         advice="560×720 透明底，手与风筝都画在格内；这一张里绝对不要画线轴 —— 两张特写共用一张图是之前被打回的问题。"),
    dict(id="07-09", name="手 + 线轴特写（正式放线）", file="kc_hand_reel.png", level="07", prio="P0",
         gen="gen_kite_comic.py", pos_short="窄格内 · FLY 之后显示",
         pos="ComicPanel/HandReel，默认隐藏；phase ≥ FLY（选完「蓝的」）才接管左格。轴上会转的四根辐条由 KiteComicStage._draw_reel_spin() 现画，中心 (268,452)。",
         role="正式放线那一拍的左格特写：手握着线轴；玩家绕圈时只有辐条在转，图本身是静止的。",
         disp="560×720 px（1:1）",
         advice="560×720 透明底，线轴中心要对上 (268,452)（辐条绘制中心），半径约 46–96 px；不要画进度弧 / 进度圆点（需求明确不要任何「还剩多少」的提示）。原占位图自带的红色绕圈箭头只是示意，正式美术可去掉。"),
    dict(id="07-10", name="「天空是___的」云朵题干气泡", file="ui_thought_bubble.png", level="07", prio="P1",
         gen="gen_sun_scene.py（跨关共用）", pos_short="选词拍 (900,372)",
         pos="Question/Bg，(900,372)，scale 0.78 → ≈562×218；只在 CHOOSE 那一拍出现，题干 Label 在 (660,326)–(1140,418)，三张词卡由 InteractChoose._draw() 画在下方。",
         role="三选一题干的云朵状思考气泡底图：句子在上、三张词卡在下；复用第一大关「给太阳选词」同一张图。",
         disp="≈ 562×218 px（原图 720×280）",
         advice="720×280 透明底、云朵状气泡，内部留足一行题干 + 三张词卡的空白；**跨关共用**：改这张会同时影响 memory_03 的填词太阳关。"),
    dict(id="07-11", name="说话人名牌方框", file="ui_dialogue_tag.png", level="07", prio="P1",
         gen="gen_dialogue_ui.py（跨关共用）", pos_short="气泡左上角名牌",
         pos="BubbleLayer/Bubble/Tag/Bg，位置 = 当前气泡矩形左上角 + (20,−17)；开场四句（糖糖 / 爸爸）有 speaker 时显示，选词 /「啊！」等单句小气泡不显示。名字由 Tag/Name 这个 Label 画上去。",
         role="把「谁在说话」做成贴在气泡左上的独立名牌方框，取代原先写在气泡框内的小字。",
         disp="104×46 px（1:1）",
         advice="104×46 透明底小方框，只画框 / 纸片，别在图上写字（名字是文本层）；全局 DialogueBubble 与这里共用同一文件，替换会同时影响第一大关的奶奶名牌。"),
]

S07B = [
    dict(id="07B-01", name="低头时的头帘", file="stage2/s2_hair_fringe.png", level="07B", prio="P0",
         gen="gen_cry_assets.py", pos_short="画面上沿 (0,-8)",
         pos="memory_07_cry · Body/Hair，centered = false，(0,−8)，z = 4（压住爸爸的手与自己的手）；哭的时候再下压 14 px 并随抽气轻微起伏，平静后抬回。",
         role="第一视角低头哭时压在画面上沿的那片头发 —— 告诉玩家「这是她自己看见的世界」。",
         disp="1280×320 px（1:1）",
         advice="1280×320 透明底，只有上沿一片头帘有内容，下半必须全透明；不要画脸、眼睛或眼泪（眼泪是全屏模糊滤镜做的，不是贴图）。"),
    dict(id="07B-02", name="自己的手臂（左右共用）", file="stage2/s2_arm.png", level="07B", prio="P0",
         gen="gen_cry_assets.py", pos_short="左右下角 (-140,210) / (888,210)",
         pos="Body/HandLeft centered = false (−140,210) ×1.15；Body/HandRight (888,210) 同一张图 flip_h ×1.15，z = 3。整组随抽气极慢起伏。",
         role="画面下方左右各一条自己的手臂，把「低头」这个姿势撑住；一张图水平翻转当两条用。",
         disp="≈ 552×644 px（各一条）",
         advice="480×560 透明底，只画一条手臂；右侧会水平镜像，所以别画成两只手 / 带方向性的物件（手表、袖标等）。"),
    dict(id="07B-03", name="爸爸摊开的手（掌心朝上）", file="stage2/s2_hand_top.png", level="07B", prio="P0",
         gen="gen_stage2_assets.py", pos_short="右下 (1004,502) 翻转",
         pos="Body/DadHand，(1004,502)，scale 1.18，flip_v = true（垂直翻成掌心朝上），z = 1；哭满 5 秒后从下方 260 px 升进场，糖被拿走后往右下退、淡到 38%。",
         role="爸爸从下方伸进来的那只手，掌心托着糖；层级上被自己的手 / 头帘挡住（自己的手离眼睛更近）。",
         disp="≈ 448×271 px",
         advice="380×230 透明底。**原图是从上方垂下的手，场景靠 flip_v 翻成掌心朝上**，正式美术必须保持这个朝向与掌心位置；糖的落点固定在 (996,456)，换图不要把掌心画偏。"),
    dict(id="07B-04", name="掌心里的糖（唯一可点物件）", file="stage2/s2_candy.png", level="07B", prio="P0",
         gen="gen_stage2_assets.py", pos_short="掌心 (996,456)",
         pos="Body/Candy (996,456) → Interact_Offer/Item，scale_k 1.45；第三句「别哭了，拿着吧！」出现时才解锁；点一下先胀到 1.18 倍再化掉，随后念完两句台词才切关。",
         role="这一场唯一的交互：一颗躺在爸爸掌心、可以点掉的糖。",
         disp="≈ 122×122 px",
         advice="84×84 透明底、中心对齐；命中半径 104 px 按贴图中心算，别把糖画到画布角落。高亮环由 InteractOffer._draw() 画暗色铅笔环，不要在图里自带光晕。"),
]

S07C = [
    dict(id="07C-01", name="CG 蓝天板", file="cg/cg_sky.png", level="07C", prio="P0",
         gen="gen_cg_assets.py", pos_short="CG 全屏 (640,360) ×0.68",
         pos="memory_07_kite_away · Shake/Sky，(640,360)，scale 0.68 → 1306×734，比 1280×720 视口大一圈；整幅随 Shake 节点 ±1.6 px 轻抖。",
         role="最后一镜的背景：白里透出的淡蓝天空，云是这张板自带的，不再另贴线稿云。",
         disp="≈ 1306×734 px（原图 1920×1080）",
         advice="1920×1080 不透明天空板，四边多出来的余量是给镜头抖动用的，别裁成 1280×720；不要把风筝、断线、对话框画进去。"),
    dict(id="07C-02", name="断线的燕子风筝特写", file="cg/cg_kite.png", level="07C", prio="P0",
         gen="gen_cg_assets.py", pos_short="CG 右上 (760,300) → (1080,120)",
         pos="Shake/Kite，起手 (760,300) ×1.12；0–6.4 s 飘到 (1080,120)、缩到 0.30、淡到 0.42；断掉的那截绳由 CgKiteAway._draw() 每帧从 kite_tail 接出去。",
         role="右上角越飘越小的那只燕子风筝：纸面、竹骨、墨燕、红蓝飘带、已经断掉的一小节绳头。",
         disp="≈ 470×437 px（起手）→ ≈ 126×117 px（末尾）",
         advice="420×390 透明底；绳头要收在 (202,312)（相对贴图中心 (−8,117) = kite_tail），场景从那里接断线。**不要把长绳画进图里**（画进去就抖不起来了）；造型建议与书桌关成品⑤一致。"),
]

GROUPS = [
    ("通用层（四场全程）", G),
    ("第一场 · 书桌做风筝 The Desk（memory_06）", S06),
    ("第二场 · 天空放风筝 The Sky（memory_07）", S07),
    ("第三场 · 掉眼泪 / 掌心里的糖 The Park（memory_07_cry）", S07B),
    ("第四场 · 风筝飞走 CG The Kite（memory_07_kite_away）", S07C),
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
        set_font(p.add_run(text), size, bold, color, italic)
    return p


def heading(doc, text, level=2):
    p = doc.add_paragraph(text, style="Heading %d" % level)
    p.paragraph_format.space_before = Pt(14 if level == 2 else 10)
    p.paragraph_format.space_after = Pt(6)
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
    set_font(p.add_run(text), 10.5, False, INK)
    return p


def display_px(w, h):
    """等比缩放：最大 2 倍放大，最长边不超过 500px，高度不超过 400px。不裁切。"""
    k = min(2.0, 500.0 / w, 400.0 / h)
    return w * k, h * k, k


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
    para(doc, "《甜梦》第一周目 · 第二关「放风筝」", 20, True, INK,
         WD_ALIGN_PARAGRAPH.CENTER, 22, 4)
    para(doc, "美术素材替换对照表", 20, True, INK,
         WD_ALIGN_PARAGRAPH.CENTER, 0, 10)
    para(doc, "仅收录有效素材 · 附美术原图 / 尺寸 / 出现位置 / 在画面里的作用 / 替换建议",
         11, False, GREY, WD_ALIGN_PARAGRAPH.CENTER, 0, 14)
    para(doc, "项目：SweetDream v0.9　｜　统计日期：2026-11-06　｜　有效贴图：%d 张" % len(ALL),
         10.5, False, INK, WD_ALIGN_PARAGRAPH.CENTER, 0, 3)
    para(doc, "范围：memory_06 书桌做风筝 → memory_07 天空放风筝 → memory_07_cry 掉眼泪 / 掌心里的糖 → memory_07_kite_away 风筝飞走 CG",
         10.5, False, INK, WD_ALIGN_PARAGRAPH.CENTER, 0, 3)
    para(doc, "（第一大关的对照表见 docs/第一周目第一大关_美术替换对照素材.docx）",
         9.5, False, GREY, WD_ALIGN_PARAGRAPH.CENTER, 0, 16)

    # 一、口径
    heading(doc, "一、范围与判定口径", 2)
    label_line(doc, "范围：", "第一周目（run 1）level_index.tres 里「放风筝」这一整段共四个关卡 / 场景；"
               "memory_08「睡吧」起属第三大关，菜单、二周目（PICU 病房）与暂停 / 设置等全局面板不在本册。")
    label_line(doc, "有效素材 = ", "这四场运行时确实被加载并显示的 PNG。判定来源：关卡与预制体 .tscn 的 "
               "ext_resource、活跃 InteractData 的 art_id / produced_art（Stage2Assets.tex 动态加载）、"
               "脚本里 ArtAssets.tex() / Vfx.motes() 的动态引用。仅在注册表里定义、被脚本设为隐藏、"
               "被别的贴图覆盖、或属于菜单 / 二周目 / 其它大关的图一律不收录（见第四节）。")
    label_line(doc, "优先级：", "P0 主体大图（背景 / 人物 / 道具 / 分镜特写，必换）｜ "
               "P1 分镜与对话 UI（次必换）｜ P2 光晕与小图标（通常不必换，只做风格统一）。")
    label_line(doc, "读图说明：", "每张图按原始比例完整显示、不裁切；最长边限 500 px、高限 400 px、"
               "最大放大 2 倍。图片所在段落铺了一层极浅的灰底，仅用来让透明底（白色线稿）看得清，"
               "这层灰底不属于素材本身。")
    label_line(doc, "坐标：", "全部为 1280×720 基准分辨率下的屏幕像素，圆括号是 (x, y)。")
    label_line(doc, "编号：", "G- = 四场通用的全局层；06 = 书桌做风筝；07 = 天空放风筝；"
               "07B = 掉眼泪 / 掌心里的糖；07C = 风筝飞走 CG。总览表「关卡」列用的就是这组简写。")

    # 二、总览
    heading(doc, "二、素材总览（%d 张）" % len(ALL), 2)
    cols = ["编号", "文件名", "尺寸(px)", "关卡", "出现位置", "优先级"]
    widths = [0.62, 1.72, 0.82, 0.52, 1.72, 0.36]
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
    for e in ALL:
        path = os.path.join(ART, e["file"])
        w, h, alpha = png_size(path)
        row = t.add_row()
        vals = [e["id"], os.path.basename(e["file"]), "%d×%d" % (w, h),
                e["level"], e["pos_short"], e["prio"]]
        for i, (c, val) in enumerate(zip(row.cells, vals)):
            c.width = Inches(widths[i])
            c.text = ""
            p = c.paragraphs[0]
            p.paragraph_format.space_after = Pt(0)
            p.paragraph_format.line_spacing = 1.0
            set_font(p.add_run(val), 8.5, i == 0, INK if i < 5 else ACCENT)
    para(doc, "合计 %d 张：通用层 %d · 书桌 %d · 天空分镜 %d · 掉眼泪 %d · CG %d。" %
         (len(ALL), len(G), len(S06), len(S07), len(S07B), len(S07C)),
         9.5, False, GREY, space_before=6, space_after=8)

    # 三、逐场卡片
    heading(doc, "三、逐场对照卡片", 2)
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
            shade_paragraph(p)
            p.add_run().add_picture(path, width=Inches(dw / 96.0), height=Inches(dh / 96.0))

            para(doc, "图 %s　%s　·　图中显示 %d×%d px（原图 %d×%d，约 %d%%）" %
                 (e["id"], os.path.basename(e["file"]), round(dw), round(dh), w, h, round(k * 100)),
                 9, False, GREY, WD_ALIGN_PARAGRAPH.CENTER, 0, 5)

            label_line(doc, "图片大小：", "%d×%d px（%s）" % (w, h, alpha))
            label_line(doc, "游戏内显示：", e["disp"])
            label_line(doc, "出现位置：", e["pos"])
            label_line(doc, "在这里的作用：", e["role"])
            label_line(doc, "替换建议：", e["advice"])
            label_line(doc, "原图：", "assets/art/%s　｜　生成器：%s　｜　优先级：%s" %
                       (e["file"], e["gen"], e["prio"]))

    # 四、未收录
    heading(doc, "四、未收录的图（已加载但不显示 / 属于别的关）", 2)
    label_line(doc, "s2_reel.png（150×150）：", "Interact_Reel.tscn 仍引用它，但 KiteComicStage._collect() "
               "把 Reel 节点设成 visible = false —— 纸白格里那张 kc_hand_reel.png 已经画好轴，"
               "避免两只轴叠在一起。会转的辐条由代码现画。所以四场里它不显示。")
    label_line(doc, "旧公园 / 亭子关素材：", "s2_bg_park.png、s2_bg_pavilion.png、s2_kite_flying.png、"
               "s2_sun.png、s2_moon.png、s2_bed.png、s2_bandaid.png、s2_hand_bottom.png、"
               "s2_string_coil.png、s2_notebook.png、s2_textbook.png 等 —— memory_07 已重写成漫画分镜，"
               "ParkStage 不再挂在场景里，亭子关（memory_07_pavilion）也已删除，这些图均不在四场出现。")
    label_line(doc, "ui_dialogue_bubble.png / ui_dialogue_next.png：", "全局 DialogueBubble 的竖气泡与继续箭头，"
               "只在 dialogue_box = true 且非底部气泡的关显示；这四场的台词分别是 SpeechPanel（书桌，纯 _draw）、"
               "ComicBubble（天空分镜，纯 _draw）、InkLineBox（掉眼泪 / CG，纯 _draw），都不用这两张贴图。")
    label_line(doc, "fx_rays.png（512×512）：", "只给第一大关的太阳光芒用，四场里没有任何 Vfx.rays() 调用。")
    label_line(doc, "ui_picture_frame.png：", "frame_style = 0 的旧灰框备用样式；四场 frame_style 都是 1（速写框）。")
    label_line(doc, "ui_comic_split.png / ui_comic_split_left_wide.png：", "第一大关的分格白沟，"
               "本段分镜改用自己的 kc_split.png。")
    label_line(doc, "README 的一处过时描述：", "「风筝飞走 CG 复用 kc_cloud_a/b.png 与 kc_kite_a.png」"
               "是旧版本；当前 cg_kite_away.tscn 实际引用的是 cg/cg_sky.png 与 cg/cg_kite.png，"
               "本表按场景与脚本的实际引用收录。")
    label_line(doc, "没有贴图的部分：", "底部 OS 气泡、画面内对话气泡、名牌上的字、手绘波动框、"
               "红虚线框、词卡、风筝线 / 断线 / 线轴辐条、眼泪模糊、白场转场 —— 全部由代码或 shader 绘制，"
               "换美术时没有文件可覆盖。")

    # 五、替换要点
    heading(doc, "五、替换操作要点", 2)
    for i, s in enumerate([
        "同名、同路径、同画布尺寸覆盖 PNG（宽高严格等于本表「图片大小」）。场景 .tscn、.tres 数据、脚本里的引用与坐标都不用改。",
        "覆盖后重跑 godot --headless --path . --import 刷新 .godot/imported 缓存，再用 tools/validate.gd 与 tools/kite_comic_probe.tscn / cry_probe.tscn 回看四场。",
        "一张图多处使用，改一张会牵动多处：kc_kite_a.png（别人的风筝 + 主角风筝）、s2_arm.png（左右两条手臂）、fx_glow_soft.png（全局高亮 + 台灯 / 窗光）、ui_thought_bubble.png（memory_03 + memory_07）、ui_dialogue_tag.png（全局名牌 + 分镜名牌）。",
        "五张风筝成品（06-09…06-13）必须成套替换：同画布、同角度、同中心，只改制作阶段，否则切步时会跳。",
        "s2_hand_top.png 是被场景垂直翻转使用的（原图手朝下）；kc_hand_kite.png 与 kc_hand_reel.png 是两张独立特写，不许合并；cg_kite.png 的绳头位置决定断线画在哪儿。",
        "透明底图不要填白底，不透明背景不要开 alpha；kc_panel.png / kc_sky.png / cg_sky.png 都是整幅不透明，中央留白是给其它层用的。",
        "若确实要改画布尺寸，必须同步改 .tscn 的 scale / centered、命中半径（hit_radius / hint_radius_px）与脚本里的绘制常量，不能只换图。",
    ], 1):
        para(doc, "%d. %s" % (i, s), 10.5, False, INK, space_after=4)

    para(doc, "—— 本表由 tools/gen_doc_art_replace_kite.py 生成，换图后可重跑刷新。",
         9, False, GREY, WD_ALIGN_PARAGRAPH.CENTER, 14, 0)

    doc.save(OUT)
    print("OK:", OUT)
    print("items:", len(ALL), "images:", len(ALL))


if __name__ == "__main__":
    build()
