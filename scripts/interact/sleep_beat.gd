class_name SleepBeat
extends BaseInteract
## 第三大关「睡吧」双格版式里的一段交互。
##
## 七段各是一种手势，但共用同一副骨架（拿起 / 拖动 / 落点 / 点一下 / 转圈），
## 所以合成一个预制体、用 `beat` 选分支，而不是复制七份几乎一样的脚本：
##   LIGHT     3.1 黑场里点一下左上角那盏天花板灯（灯本来就是景画的，这里只要一块热区）
##   TOWEL     把妈妈手里的毛巾拖到额头
##   MEDICINE  点一下瓶盖 → 景里那只红瓶盖原地淡化消失（差分替换），药片自己
##             从瓶口弹到柜面上 → 把药片拖到掌心（把糖拖过去＝错）
##   WORDS     点字块，让它们回到右上那只大对话框里
##   WIND      点发条，转够四下八音盒才响
##   LAMP      **按住台灯拉绳往下拽够一段**才关灯；点一下 / 轻碰不换状态。
##             这一件不挂底部字幕，改用绳下方那只朝下的橙色箭头（见 PULL_ARROW_*）
##   WORD_FILL 把「睡吧」拖进「宝宝啊，____。」（拖「醒来」会被吹走）
##
## 位置全部用绝对坐标（本节点固定摆在 0,0）：这一关的版式是死的两格，
## 不像别的关那样有视差；挪格子时只改场景，不改这里。

## 需要景配合的那一刻（3.8 先把下方那只白对话框摆出来 / 3.5 字块集齐）。
## 向上喊一声，由景决定怎么摆 —— 这里不直接摸 Stage 的节点。
signal stage_cue(cue: StringName)

## 3.5 字块：**每点中一张**就喊一声 —— `word_key` 是这张的 Loc key（「Baby」等，
## 译文在 strings.json），`placed` 是含这一下已经落了几张（1..3）。
## 景据此立刻把这一个字回显进对话框，不必等三张集齐；集齐时仍走
## `stage_cue(&"words_complete")` 换上那句完整的（见 sleep_panel_stage.gd）。
signal word_placed(word_key: String, placed: int)

## LIGHT 排在最后：前面六个的序号是写进 .tscn 的（`beat = 0..5`），
## 往中间插会让所有场景里的交互换手。
enum Beat { TOWEL, MEDICINE, WORDS, WIND, LAMP, WORD_FILL, LIGHT }

## 这一段是哪种手势
@export var beat: Beat = Beat.TOWEL
## 拖到位后吸附的半径（像素）
@export var snap_radius: float = 120.0
## 卡片飞走用多久
@export var fly_time: float = 0.55
## 八音盒的发条钥匙（WIND 用），两张一套 —— 复用第一关那只八音盒的钥匙，
## 不在代码里写路径，也不进 Stage3Assets（那套是第三关自己的占位图）。
##   key_texture     状态 1：蝴蝶柄（正对镜头，两个圈）
##   key_bar_texture 状态 2：直杆（同一把钥匙侧过去 90°，圈只剩一条边）
## 两张图的杆在像素上完全重合（x 45..159 / y 66..87），所以同一个转轴、同一个
## 偏移对两种形态都成立 —— 这也是第一关 interact_touch.gd 敢把它们叠在一起的前提。
@export var key_texture: Texture2D
@export var key_bar_texture: Texture2D

const INK := Color(0.17, 0.15, 0.13)
const PAPER := Color(0.98, 0.96, 0.9)
## 毛巾的起点与大小。美术给的是两件：手里那一卷（551×328，画面内容 519×262）
## 与铺在额头上的那一块（270×174，画面内容 205×113，场景里的 Items/TowelFace）。
## 起手 0.81（原始 0.45 被妈妈的手挡得只剩一小截：先放大 1.5 倍到 0.675，
## 再按「初始状态再大一点」的要求 ×1.2 → 0.81，画面内容 420×212）；
## 卷的一路拖一路缩，到额头正好缩到和那块布同宽（落定后那块布宽 169，
## 169/519 ≈ 0.326），交接的那一帧才不会「跳一下」。
const TOWEL_HOME := Vector2(1036, 228)
const TOWEL_SCALE := 0.81
## 起手那一点歪角（卷毛巾在妈妈手里斜靠着）
const TOWEL_ROT := -0.18
const PLACE_SCALE := 0.326
## 药片是旧图（素材包没给新的）：药瓶从 130 宽缩到 87 宽之后，
## 原来的 84×50 药片会有半个瓶子大，按 0.55 摆才是一粒。
## 这是它**在柜面上**的尺寸（46×27），拖起来不改、回位也回这一个。
const PILL_SCALE := 0.55
## 拖到掌心时的最大倍数（84×50 → 105×63）。
## 药片不是「落进掌心之后才变大」—— 那样会像松手后补了一下放大；
## 它随拖动一路长大，到掌心正好是这一个值，往回拖就照着同一条线缩小（见 _pill_scale_at）。
const PILL_PALM_SCALE := 1.25

# 版式坐标（跟场景里两格的位置绑死；改格子时一起改）
## 毛巾的落点 = 景里 Items/TowelFace 铺开之后那块布的中心：贴齐额头、下沿离眉毛
## 还差几个像素（按参考图红框对齐后的实际位置，见场景里 TowelFace 的
## position / rotation / scale 三个值，那三个数才是「放好之后」的画面）。
## 吸附判定也按这一点算（场景里 snap_radius 放大到 185，整张脸都还够得着）。
const FOREHEAD := Vector2(273, 185)
## 妈妈的手画在 Stage/Panels 的 z 14 上，毛巾得压在它底下才是「手捏着毛巾」。
## 交互件的父节点 Interacts 自身 z 12，所以这里只给 1（12 + 1 = 13 < 14）。
const TOWEL_Z := 1
const PALM := Vector2(266, 342)
const BOTTLE_POS := Vector2(772, 137)
const CANDY_POS := Vector2(1028, 294)
## 瓶盖的位置（景里的东西，交互只按这一点判命中）
const CAP_POS := Vector2(825, 183)
## 瓶口那一线：药片从这里冒出来（瓶身上沿，正好在瓶盖底下）
const PILL_MOUTH := Vector2(825, 199)
## 抛起的最高点
const PILL_APEX := Vector2(869, 124)
## 落点：柜面上瓶子右边那块空处 —— 提示词要的是「弹出**一个药在桌子上**」，
## 所以它得真的落在台面上：药片底要压住柜面那条墨线（y≈315），不是悬在半空。
const PILL_LAND := Vector2(909, 306)
## 点一下瓶盖之后，景里那只红瓶盖原地淡化收掉用多久。
## 与 sleep_panel_stage.gd 的 cap_off 补间同值：这边等它走完才让药片出瓶 ——
## 瓶口就在盖子底下，盖子还半透明浮着的时候弹药会穿帮。
const CAP_FADE_TIME := 0.5
## 药片进掌心之后先「定」这么久再交给 3.5 的过场。沿用原来入掌补间的 0.4s，
## 节奏一点没变，但这半拍里药片的位置 / 尺寸 / 透明度全都不动 —— 它已经停在
## 玩家松手的那一点，不再被一段补间挪到固定 PALM，也不会被藏掉。
const PILL_SETTLE := 0.4
## 发条钥匙的**信号点**（第一关那只八音盒的钥匙，插杆往左顶进盒子右侧）。
## 这个点现在就是 3.7 夜景贴图里那把蝴蝶钥匙的双环中心：
##   夜景贴图内 (553,216) + 贴图原点 (640,20) = 屏幕 (1193,236)。
## 提示语、高亮半径、命中判定都按它算；真正的转轴见 KEY_SHAFT_OFFSET。
const KEY_POS := Vector2(1193, 236)
## 杆端（贴图里杆的左端）相对 KEY_POS 的偏移：夜景里那把钥匙是 0.73 倍，
## 从双环中心 (143,80) 回到杆端 (45,76) = 往左 71.5、往上 3.0。
## 第一关是把 Key 节点的原点放在杆端上的 —— 圈塌下去时才会**绕着杆**塌，
## 而不是绕贴图中心缩，看着才像「这把钥匙在转」，不像「一张画在缩」。
## 于是杆端落在 (1121.5,233)：正好顶进 3.6 八音盒的右壁，一进来就是插着的。
const KEY_SHAFT_OFFSET := Vector2(-71.5, -3.0)
## 0.73 倍：按 3.7 夜景里那只蝴蝶钥匙的圈径反推（模板匹配最佳值）。
const KEY_SCALE := 0.73
## 贴图画布中心相对转轴的偏移（画布 119.5,77 − 杆端 45,76）。两张图同画布、同杆，
## 所以这个数对蝴蝶和直杆同时成立。
const KEY_OFFSET := Vector2(74.5, 1.0)
## 蝴蝶柄侧过去时压到多扁（1 = 不压）。和第一关 interact_touch.gd 的
## key_face_squash 同值：0.15 ≈ 圈侧过来只剩一条边。
const KEY_FACE_SQUASH := 0.15
## 转动时整把钥匙带一点点摆角（弧度），像手拧过去的
const KEY_TURN_TILT := 0.035
## 3.6 发条钥匙的命中框（屏幕坐标，按素材逐像素实测）。
## 素材在 assets/art/office_stage1/1MusicBox/：
##   Butterfly Winding Key.PNG  画布 239×154，alpha 实形 x44..166 / y36..124；
##                               其中杆 x44..110 / y66..87，双环（8 字）x108..166 / y36..124。
##   prop_music_box_body.PNG    画布 229×250，摆在 (1066,233)，alpha 实形 x25..202
##                               → 屏幕右缘 1066 − 229/2 + 202 = 1153.5。
## 钥匙转轴 pivot = KEY_POS + KEY_SHAFT_OFFSET = (1121.5,233)，对应贴图像素 (45,76)，
## scale = KEY_SCALE = 0.73，所以 屏幕 x = 1121.5 + (u−45)×0.73、y = 233 + (v−76)×0.73：
##   双环 x1167.5..1209.8 / y203.8..268.0；杆 x1120.8..1169.0 / y225.7..241.0。
## 杆在 x<1153.5 的那一段插进盒身、被盒子盖住，不是可点的发条。
## 命中框 = 「露在盒外的杆」∪「双环」，各留 8px 点击余量；左边界严格钳在盒体右缘
## 1153.5，所以点八音盒本体的任何位置都不会上弦。旧的圆判定 (1193,236) r=120
## 会一路罩到 x=1073，把盒子右半整个吃进来 —— 这正是「点盒子也触发」的原因。
const WIND_SHAFT_RECT := Rect2(1153.5, 217.7, 23.5, 31.3)
const WIND_RING_RECT := Rect2(1159.5, 195.8, 58.3, 80.2)
## 转满一圈分几下点：4 下 × 90° = 360°，正好走完 1→2→1→2 回到状态 1
const WIND_STEPS := 4
## 一下点下去转 90° 用多久
const WIND_STEP_TIME := 0.30
## 3.6 发条不再挂底部字幕：钥匙上方钉一只**黄色**朝下箭头指着双环
## （2026-12-01，仿照 3.7 拉绳箭头的同一套做法；素材 s3b_wind_arrow 与橙箭头同形）。
## 位置来自用户截图里那只红箭头的实测（截图 1920×1079 → 屏幕 ×0.667）：
## 红箭头 x1168..1180 / y102..178，尖端离双环顶 203.8 约 26px。这里取中心
## (1174,140)，贴图 122×202 @ 0.42 → 51×85，尖端 y≈182 —— 跟红箭头同一处，
## 不碰双环（y 203.8 起）、不碰八音盒盒身（右缘 1153.5 以左）。
## 黄色在纸白墙面上的对比度天生比橙低，透明度压到 0.6（用户点名「低一点」）；
## 再往下（≤0.5）就会陷进墙色里，往上（≥0.7）开始扎眼。
const WIND_ARROW_POS := Vector2(1174.0, 140.0)
const WIND_ARROW_SCALE := 0.42
const WIND_ARROW_ALPHA := 0.6
## 台灯拉绳：3.7 / 3.8 的夜景贴图里本来就画了一根（屏幕 x≈760..788、y≈196..257，
## 杆心 x≈774、坠子中心 (774,244)）。以前这里另摆一张独立画稿 s3b_pull_switch，
## 那张是「细长杆 + 小椭圆坠」（30×86），和夜景那根「短杆 + 大圆坠」根本不是同一支笔，
## 无论怎么等比缩放都对不上，画面上就出现一大一小两个坠子。
## 现在 s3b_pull_switch.png 直接从夜景贴图里逐像素裁出这根绳
## （夜景局部 (112,159)–(156,253)，44×94；中心 (134,206) + 夜景原点 (640,20) = 屏幕 (774,226)）。
## 图里只有绳体不透明、四周全透；精灵居中、scale 恒 1、z 压到柔光之下，
## 于是盖上去的每一个像素都和底下那根完全相同 —— 视觉上只有一根绳，
## 交互的热区也正好落在这根绳上。
## 夜景若挪位，必须同步重裁这张图、并改这里的 SWITCH_POS（= 裁图中心 + 夜景原点）。
const SWITCH_POS := Vector2(774, 226)
const SWITCH_SCALE := 1.0
## 3.7 关灯**只认向下拉**：握住绳子往下拽够 PULL_TRAVEL 再松手才算数。
## 点击（位移 0）、轻触（手抖几像素）、往上/往旁边拖，都直接把手势丢掉，
## 不播音效、不 miss、不改任何状态 —— 状态切换统一发生在 _on_release。
## 46px ≈ 一个半坠子的距离；64px 是反馈线最多能跟到哪儿（再长就画出格了）。
const PULL_TRAVEL := 46.0
const PULL_MAX := 64.0
## 拉绳热区：与原来 _on_press 用的 130 一致，只是挪到 _hit_test 里让光标也对得上
const PULL_HIT := 130.0
## 下拉进度画在绳子下方（绳底 y≈273），不碰绳体本身，也不新增可点区域
const PULL_FEED_FROM := Vector2(774, 282)
## 3.7 不再挂底部字幕：改用一只朝下的橙色箭头钉在绳的正下方，一眼就是「往下拽」。
## 屏幕上跟「往下」有关的三段东西（改摆位时三处一起对）：
##   绳体         x 752..796 / y 179..273（44×94，中心 SWITCH_POS = 774,226）
##   下拉反馈线   从 PULL_FEED_FROM (774,282) 往下最长 PULL_MAX 64px → 到 y≈346 为止（见 _draw）
##   柜面上沿     横线在 y≈320..355（夜景整幅画着，见 s3b_right_night.png）
## 所以箭头整只落在柜面下沿以下：中心 (774,396) → 顶边 353.6，离反馈线尾 346 还有
## 7.6px，上下浮动 ±5px 时最近也留 2.6px —— 任何一帧都不会压在「往下拽」这条轨迹上，
## 也不盖绳和坠子；左右 748..800 全在柜体立面里、不跨中缝。
## 贴图 122×202 @ 0.42 → 51×85，顶边 353.6 → 中心 y = 353.6 + 85/2 ≈ 396。
const PULL_ARROW_POS := Vector2(774.0, 396.0)
const PULL_ARROW_SCALE := 0.42
## 不画满：这张素材是纯色实心的，100% 摆在夜景里会像贴上去的一块塑料。
## 压到 0.72 之后它会透出底下的木纹与暖光，读起来像画里淡淡的一笔，
## 但仍是画面里唯一的高饱和橙，指路的作用不减（再往下压到 0.6 左右，
## 深色柜体上就只剩一团发灰的影子，「朝下」这个形状先糊掉）。
const PULL_ARROW_ALPHA := 0.72
## 两只提示箭头（3.7 橙 / 3.6 黄）共用的一上一下浮动：幅度只有几像素，
## 箭头自己在动，「往这儿动手」才不只是一张贴纸。
const HINT_ARROW_BOB := 5.0
const HINT_ARROW_BOB_SPEED := 2.4
## 3.1 那盏天花板灯是**景**画的（LampFixture 摆在本节点同一个原点 0,0）：
## 暗板 410×370 摆在 (30,10)、灯晕 387×348 摆在 (41,21)，两者同心在约 (234,195)。
## 这一件自己不画任何东西，只给这块地方一个圆热区 —— 点灯晕、点板子边缘都算点中，
## 点黑场不算。热区给 190 是照着灯晕半径给的（盖住整块板的内圈）。
const LIGHT_POS := Vector2(234, 195)
const LIGHT_HIT := 190.0
## 字块飞进去的那一点 = 3.5 那只对话框的中心（场景里 Bubble35 摆 (993,158)、缩放 0.77）。
## 2026-12-01 横向居中修正：气泡主体（纹理 x 0..556）对齐床头柜桌面板
## （RightDrawers 摆 (688,250)，桌板在纹理 x 49..540 → 屏幕 737..1228，中心 982.5），
## 主体中心随缩放偏在原点左侧 10.4px，故 position.x = 982.5 + 10.4 ≈ 993。
## 挪对话框就得跟着挪这里，否则纸片会落在框外。
const BUBBLE_SLOT := Vector2(993, 158)
const BLANK_SLOT := Vector2(650, 570)
## 「点了一下」与「拖动」的分界：按下到松手，指针走过的最大位移不超过这个像素数，
## 就算单纯点了一下。3.4 的药品 / 糖果只认「拖进掌心」这一种手势：
## 点一下不该有任何反馈 —— 既不播 miss 的 rattle、也不计 miss、不弹对话框。
## 以前没有这条界线，松手位置离掌心远就一律走 miss()，于是「只想看看那粒药」
## 单击一下就会「咔啦」响一声，还被记成一次放错。
const TAP_SLOP := 10.0

## 3.8 白字的落点与倾角（对照设计稿 3.8：词是「随手写在画上」的一笔）。
## 角度用「度」写，负值 = 逆时针（右端往上翘），与手写往右上走的走势一致。
## 「醒来」在左格下方 (492,344) −7°；「睡吧」在右格抽屉立面 (800,380) −13°：
## 右格那只不能太靠中缝，柜子左侧那道竖棱在 x≈758/788，压上去会让黑线从字里穿过。
const WAKE_POS := Vector2(492, 344)
const WAKE_TILT := -7.0
const SLEEP_POS := Vector2(800, 380)
const SLEEP_TILT := -13.0
## 3.8 两只白字与气泡一起融进夜景：原来是纯白几乎不透明（alpha 0.96），
## 压到 0.82 并染一点暖灰，字还清楚可读，但不再像贴在暗画上的两块白纸。
const WORD_FILL_ALPHA := 0.82
const WORD_FILL_TINT := Color(0.96, 0.95, 0.93)
## 3.5 的三张字块要压在右上那只大对话框**之上**。
## 景里的对话框挂在 `Stage/Bubbles`（z 70），而字块生在交互件里（场景里 `Interacts/Words` 自己 z 12）：
## 原来纸片用 z 13，飞到 (944,158) 正好钻进对话框背后，最后半程整块被白纸吃掉，
## 看上去像「点了以后字块凭空消失」。60 → 屏上 12+60=72，压过 Bubbles(70)、
## 又低于 3.8 那只 Sleep 交互(81)，两段的先后关系不乱。
const WORDS_Z := 60

## ---------------------------------------------------------------- 3.5 纸片排布
## 三张纸片原来是一律 118×54、坐标写死，Label 也钉成 118 宽。坑在两套字体度量：
## `lb.size = 118` 是在**挂字体覆盖之前**设的，Control 那时按主题字体（PFanHuTuTi）
## 的最小宽度把控件撑开 —— 26 号下 `don't be scared` 排 157.7、`Mama's here` 排 128.3；
## 而字是用手写体（MaShanZheng，两者只有 118.3 / 105.6）画的。框比字宽、左上角却
## 还钉在 −59，于是字在这只偏宽的框里居中 → 整段往右滑 (157.7−118.3)/2 ≈ 19.7px
## （`Mama's here` 11.4px），右侧直接顶出纸边。2026-12-01 截图按墨迹量到 18.0 / 5.1px，
## 与这套算法对得上。
## 现在：卡宽由字量出来（字宽 + 两侧留白），Label 先挂字体再定宽、框宽**等于**字宽
## 并与纸片同心，grow 方向改成 BOTH（万一再被最小宽度撑一次，也是两边一起长）。
## 三张卡之间留固定缝，整排按 CARD_ROW_CX 居中；语言一换整排重量一遍
## （见 _relayout_words），中文 / 英文各排各的、都不会偏。
const CARD_H := 54.0
## 纸片的最小宽度：中文两个字也要有一块像样的纸
const CARD_MIN_W := 118.0
## 词与纸边之间的呼吸（每侧）
const CARD_PAD_X := 12.0
## 卡与卡之间的缝
const CARD_GAP := 18.0
## 字号：短词按 26 排，整排塞不下再一起降（见 _words_font_size）
const CARD_FONT := 26
const CARD_FONT_MIN := 14
## 整排的中心与基线：左格内沿 50..575 的中线 312.5，y 沿用原来的 648
## （纸片压在被子那片空处，提示语在它们上面一行）。宽度会变，这两个数不动，
## 只是左右各让出 / 收进一点，整排始终落在左格里。
const CARD_ROW_CX := 312.5
const CARD_ROW_Y := 648.0
## 整排最多能占多宽：左格内沿 50..575（525 宽），两侧各留 22 的余量，
## 纸片再长也不会贴到框线上。英文三个词按 26 号排是 476，正好在里头。
const CARD_ROW_MAX := 480.0

## ---------------------------------------------------------------- 引导字幕
## 七条提示（天花板灯 / 额头 / 瓶盖 / 字块 / 发条上弦 / 拉绳 / 填词）统一显示在
## 视口底部中央。这里**不能靠 anchor**：Prompt 是 Control，父节点却是 Node2D，
## Godot 4.6 实测父节点不是 Control 时 anchor 的参考矩形为 0（设 0.5 / 1.0 也不挪位），
## 于是位置 100% 由 offset_* 这一组绝对像素决定。以前靠关卡场景对实例子节点做
## offset 覆盖来摆位，编辑器里看着正常；导出包一旦没吃到覆盖就回落到预制体默认的
## (-300,40)–(300,86)（以父节点原点 (0,0) 为中心）→ 字幕跑到屏幕左上角、左半截出屏。
## 现在由代码按 get_viewport_rect() 显式算，并在视口尺寸变化时重算：覆盖吃不吃到、
## 窗口多大，结果都是同一条底部居中的字幕。
const PROMPT_WIDTH := 900.0
const PROMPT_HEIGHT := 64.0
const PROMPT_BOTTOM_MARGIN := 40.0

var _sprites: Array[Sprite2D] = []
var _home: Dictionary = {}          # Sprite2D -> 原位
var _base_z: Dictionary = {}        # Sprite2D -> 原始层
var _base_scale: Dictionary = {}    # Sprite2D -> 原始缩放（毛巾起手不是 1:1）
var _drag: Sprite2D = null
## 这次按下的起点，以及按住期间指针离起点最远走过多少（判「点一下 / 拖动」，见 TAP_SLOP）
var _press_pos: Vector2 = Vector2.ZERO
var _drag_far: float = 0.0

var _pill: Sprite2D = null
var _candy: Sprite2D = null
## 发条钥匙：一只转轴 + 两层图（直杆在下、蝴蝶在上）。
## 不是「一张图在转」—— 转过多少只决定这两层谁露出来，见 _apply_key()。
var _key_pivot: Node2D = null
var _key_face: Sprite2D = null
var _key_bar: Sprite2D = null
## 这一圈转到哪儿了（0..1，1 = 整整一圈，画面上又回到状态 1）
var _phase: float = 0.0
## 正在转的那半秒：新的一下要先把它掐掉，否则两条补间抢同一个 _phase
var _key_tw: Tween = null
## 点开瓶盖之后的淡化窗口：这一件不接受操作，也不许存档
var _cap_fading: bool = false
## 药片正在从瓶口往外弹 —— 同样是一段不能被打断、也不能存档的中间态
var _popping: bool = false
## 药片已经进掌心、还没交给 3.5 过场的那半拍（存档要拦住这一段）
var _pill_settling: bool = false
## 药片已经定在掌心：之后的回位 / 取消手势都不该把它拉回柜面
var _pill_placed: bool = false

var _opened: bool = false
var _turns: int = 0
var _placed: int = 0
var _busy: bool = false
## 3.8：选过「醒来」（五句演完回到选择框，只剩「睡吧」）与五句正在念的旗。
## 前者要进存档，否则读档回来「醒来」会重新冒出来；后者拦存档（中间态）。
var _wake_chosen: bool = false
var _wake_lines: bool = false

## 3.7 下拉手势：按住的那一刻只是「握住绳子」，进度只画在 _draw 里，
## 任何节点属性、声音、完成状态都要等松手判定通过之后才动。
var _pull_active: bool = false
var _pull_start_y: float = 0.0
var _pull_amount: float = 0.0
var _pull_switch: Sprite2D = null
## 3.7 那只朝下的提示箭头（不是可拖的东西，不进 _sprites，也不参与命中）
var _pull_arrow: Sprite2D = null
## 3.6 那只朝下的黄色提示箭头（同上，指发条双环）
var _wind_arrow: Sprite2D = null


func _on_ready() -> void:
	# 提示语必须压在道具之上：预制体里的 Prompt 是场景里先出现的子节点，
	# 后面 _mk() 加进来的精灵会盖在它上面，药瓶正好挡住「（按住瓶盖转开）」的头两个字。
	if prompt_label != null:
		prompt_label.z_index = 50
		_place_prompt()
		# 窗口 / 分辨率 / 拉伸变了也保持底部居中（CanvasLayer 之外的 Control 不会自己跟着走）
		var vp := get_viewport()
		if vp != null and not vp.size_changed.is_connected(_place_prompt):
			vp.size_changed.connect(_place_prompt)
	# 3.7 / 3.6 的提示都改成画面里的箭头（见 PULL_ARROW_* / WIND_ARROW_*）：
	# 底部那句字幕整只藏掉 —— 字幕和箭头说的是同一件事，一起挂反而把视线
	# 拽到屏幕底边，而要动手的东西都在上半屏。只藏 Label，不动 data.prompt /
	# prompt_after：词条与 .tres 仍留档，切语言 / 存档位 / 校验工具都不受影响。
	# 3.2「药和糖」同理（2026-12-02 按需求撤掉底字幕）：瓶盖上的热区和那颗会弹
	# 出来的药片已经把「点瓶盖 → 把药片拖进掌心」说清楚了，底部再挂一句只是重复。
	if (beat == Beat.LAMP or beat == Beat.WIND or beat == Beat.MEDICINE) \
			and prompt_label != null:
		prompt_label.visible = false
	match beat:
		Beat.TOWEL:
			_build_towel()
		Beat.MEDICINE:
			_build_medicine()
		Beat.WORDS:
			_build_words()
		Beat.WIND:
			_build_wind()
		Beat.LAMP:
			_build_lamp()
		Beat.WORD_FILL:
			_build_word_fill()
	# WIND 的钥匙从 3.6 一开始就插在盒子上（景在 _beat_36 里放它出来），
	# 所以这一件解锁时不再自己淡入；但开场必须先藏着，别让 3.1~3.5 冒出一把钥匙。
	# appear_on_unlock 已在场景里关掉，unlock() 便不会重置 visible / modulate。
	if beat == Beat.WIND:
		visible = false


## 语言切换时基类只刷底部提示语；脚本生成的词卡 Label 是 _build_* 时一次性
## Loc.t() 写死的，不跟着刷新就会在英文模式里留着一只中文「睡吧」（3.8）
## 或中文纸片（3.5）。这里按存下来的 key 重取一遍：已经淡出 / 飞走的词卡
## 刷新不影响画面，还挂在景上的那只当场换字。
func _on_language_changed(code: String) -> void:
	super._on_language_changed(code)
	for n in get_children():
		if not (n is Sprite2D) or not n.has_meta(&"loc_key"):
			continue
		var key := String(n.get_meta(&"loc_key"))
		for c in n.get_children():
			if c is Label:
				(c as Label).text = Loc.t(key)
	# 3.5 的纸片宽度是量着字定的（见 CARD_*）：换了语言要按新语言整排重排一遍，
	# 否则英文的长词会顶出中文宽度的纸边，三张卡还会互相压住。
	if beat == Beat.WORDS:
		_relayout_words()


## 把引导字幕钉在视口底部中央：anchors 显式归零（父节点是 Node2D，anchor 无效），
## 位置按视口尺寸算，宽高固定；开自动折行 + 居中，长句 / 英文 / 换语言都不会被裁。
## 编辑器与导出包走的是同一段代码，不再有任何「实例子节点 offset 覆盖」参与定位。
func _place_prompt() -> void:
	if prompt_label == null:
		return
	var p := prompt_label
	p.set_anchors_preset(Control.PRESET_TOP_LEFT)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_END
	var vp := get_viewport_rect().size
	p.position = Vector2((vp.x - PROMPT_WIDTH) * 0.5,
			vp.y - PROMPT_BOTTOM_MARGIN - PROMPT_HEIGHT)
	p.size = Vector2(PROMPT_WIDTH, PROMPT_HEIGHT)
	p.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.clip_text = false
	# 统一深墨 + 浅色描边：3.1 / 3.7 / 3.8 原本是深色底上的浅色字，
	# 挪到屏幕底部的纸白上会读不出来。
	p.add_theme_color_override("font_color", Color(0.17, 0.15, 0.13, 0.92))
	p.add_theme_color_override("font_shadow_color", Color(1, 0.99, 0.96, 0.85))
	p.add_theme_constant_override("shadow_offset_y", 0)
	p.add_theme_constant_override("shadow_outline_size", 8)


func _on_unlock() -> void:
	match beat:
		Beat.WORD_FILL:
			stage_cue.emit(&"word_fill_open")
		Beat.MEDICINE:
			# 药与糖从 3.3 起就摆在柜面上（那是景的事）。这一件接手之后要能拖，
			# 得有自己的糖精灵 —— 让景把它自己那份收掉，否则同一个位置叠着两颗糖。
			stage_cue.emit(&"medicine_open")
			# 场景里关掉了 appear_on_unlock：3.3 气泡化尽的同一帧就得交到玩家手里，
			# 不能再花 1.3 秒把自己和提示语慢慢淡进来（那就是「卡了一下」的观感）。
			# 糖在 _build_medicine 里先藏着，免得 3.2 / 3.3 的柜面上多出第二颗。
			modulate.a = 1.0
			if _candy != null:
				_candy.visible = true
			if _opened:
				_show_after_prompt()
			# unlock() 刚给提示语挂了一条淡入：掐掉，这一帧就写满
			if prompt_label != null:
				if _prompt_tw != null and _prompt_tw.is_valid():
					_prompt_tw.kill()
				prompt_label.modulate.a = 1.0
		_:
			pass


# ---------------------------------------------------------------- 手势

## 3.6 上发条：只认露在八音盒外面的那把钥匙（杆 + 双环），不认盒身。
## 两个矩形的数值来源见 WIND_SHAFT_RECT / WIND_RING_RECT 上方的实测说明。
## _hit_test（光标）与 _press_wind（真的转一下）共用它，免得两处半径再写歪。
func _in_wind_key(p: Vector2) -> bool:
	return WIND_SHAFT_RECT.has_point(p) or WIND_RING_RECT.has_point(p)


func _hit_test(p: Vector2) -> bool:
	if _busy:
		return false
	# 3.1 的灯同样不是这里的精灵 —— 整盏灯都是景画的，只有一块圆热区
	if beat == Beat.LIGHT:
		return _near(LIGHT_POS, p, LIGHT_HIT)
	# 3.7 的拉绳往下拽时鼠标会离开热区；手还按着就一直算「握着」，光标不变回去
	if beat == Beat.LAMP:
		return _pull_active or _near(SWITCH_POS, p, PULL_HIT)
	# 瓶盖是景的（不是这里的精灵），得单独判一下，否则点上去没有反应
	if beat == Beat.MEDICINE and not _opened and _near(CAP_POS, p, 62.0):
		return true
	# 发条也不在 _sprites 里（它不拖不飞，是两层叠在转轴上的图）：
	# 命中与 _press_wind 共用 _in_wind_key()，光标才和能点到的范围对得上。
	if beat == Beat.WIND and _in_wind_key(p):
		return true
	for s in _sprites:
		if s.visible and _in_hit(s, p):
			return true
	return false


func _on_press(p: Vector2) -> void:
	match beat:
		Beat.MEDICINE:
			_press_medicine(p)
		Beat.WORDS:
			_press_words(p)
		Beat.WIND:
			_press_wind(p)
		Beat.LAMP:
			if _busy or not _near(SWITCH_POS, p, PULL_HIT):
				return
			# 只握住绳子：点一下 / 轻触走到这里也只记一个起点，松手时位移不足
			# 会被原样丢掉，不 finish、不播音效、不 miss、不改画面。
			_pull_active = true
			_pull_start_y = p.y
			_pull_amount = 0.0
			# 手一搭上绳子就把箭头收掉：它已经把「往下拽」交代完了，
			# 再挂着会和刚画出来的那条反馈线挤在同一根竖线上。
			_set_pull_arrow_visible(false)
			queue_redraw()
		Beat.LIGHT:
			# 点一下灯就交出去：亮起来 / 两句内心话 / 黑场化开都由景接（_beat_31）
			if _near(LIGHT_POS, p, LIGHT_HIT):
				_busy = true
				cue_success()
				finish()
		_:
			_begin_drag(p)


func _on_motion(p: Vector2) -> void:
	if _pull_active:
		# 只记进度、只重画反馈线：拉绳精灵与底图那根绳是逐像素重合的，
		# 一旦把副本挪开就会露出「两根绳、两个坠子」，所以过程中绝不动画面。
		_pull_amount = clampf(p.y - _pull_start_y, 0.0, PULL_MAX)
		queue_redraw()
		return
	if _drag != null:
		_drag_far = maxf(_drag_far, p.distance_to(_press_pos))
		_drag.position = p
		if beat == Beat.TOWEL:
			_towel_drag_look(p)
		elif beat == Beat.MEDICINE and _drag == _pill:
			# 药片：拎到哪里就是多大，往左一路长大、往右一路缩回去（糖不参与）
			_drag.scale = _pill_scale_at(p)


## 3.2 的透视感：毛巾越往左（往额头那边）拖越小，到落点正好是铺开那块的宽度。
## 路程按横向归一（从妈妈的手到额头），smoothstep 让起手那一段几乎不变小、
## 靠近额头才明显收拢；角度也一起摆正，松手那一下不再有可见的跳变。
func _towel_drag_look(p: Vector2) -> void:
	if _drag == null:
		return
	var k: float = clampf((TOWEL_HOME.x - p.x) / (TOWEL_HOME.x - FOREHEAD.x), 0.0, 1.0)
	k = smoothstep(0.0, 1.0, k)
	_drag.scale = Vector2.ONE * lerpf(TOWEL_SCALE, PLACE_SCALE, k)
	_drag.rotation = lerpf(TOWEL_ROT, 0.0, k)


func _on_release(p: Vector2) -> void:
	if _pull_active:
		_finish_pull(p)
		return
	if _drag == null:
		return
	var sprite := _drag
	_drag = null
	match beat:
		Beat.TOWEL:
			_drop_towel(sprite, p)
		Beat.MEDICINE:
			_drop_medicine(sprite, p)
		Beat.WORD_FILL:
			_drop_chip(sprite, p)
		_:
			_return_home(sprite)


## 3.7 唯一的触发口。用**松手位置**重新量一次下拉距离，避免「拉过头再缩回来」
## 也蒙混过关；不够就当这一下没发生，连提示语都不动。
func _finish_pull(p: Vector2) -> void:
	var dist := clampf(p.y - _pull_start_y, 0.0, PULL_MAX)
	_pull_active = false
	_pull_amount = 0.0
	queue_redraw()
	if dist < PULL_TRAVEL:
		# 拉得不够 / 往上拖 / 只是点了一下：这一下当没发生，箭头原样挂回去
		_set_pull_arrow_visible(true)
		return
	_busy = true
	cue_success()
	finish()


## 下拉进度：绳底往下的一小段暖线，拉够阈值时线尾亮一个点。
## 只画不算交互，也不碰任何节点属性，所以「现有动画状态」一律不动。
func _draw() -> void:
	if beat != Beat.LAMP or not _pull_active:
		return
	var k := minf(_pull_amount / PULL_TRAVEL, 1.0)
	var end := PULL_FEED_FROM + Vector2(0.0, _pull_amount)
	draw_line(PULL_FEED_FROM, end, Color(1.0, 0.86, 0.62, 0.30 + 0.45 * k), 3.0, true)
	if k >= 1.0:
		draw_circle(end + Vector2(0.0, 7.0), 4.0, Color(1.0, 0.93, 0.76, 0.9))


# ---------------------------------------------------------------- 3.2 毛巾

func _build_towel() -> void:
	# z 由 TOWEL_Z 说了算：毛巾是**妈妈手里**的东西，得在手的下面（见常量注释）。
	var towel := _mk(Stage3bAssets.TOWEL, TOWEL_HOME, TOWEL_Z)
	towel.scale = Vector2(TOWEL_SCALE, TOWEL_SCALE)
	towel.rotation = TOWEL_ROT
	towel.set_meta(&"drag_z", TOWEL_Z)
	_keep(towel)


func _drop_towel(sprite: Sprite2D, p: Vector2) -> void:
	if not _near(FOREHEAD, p, snap_radius):
		miss(0)
		_return_home(sprite)
		return
	_busy = true
	cue_success()
	# 收尾只补一小段：拖拽途中已经一路缩到额头那块的宽度（见 _on_motion），
	# 这里只把位置与角度摆正，不再做 0.42s 的大幅缩小 —— 那会让交接多等半秒。
	var tw := create_tween().set_parallel(true)
	tw.tween_property(sprite, "position", FOREHEAD, 0.18) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(sprite, "rotation", 0.0, 0.18)
	tw.tween_property(sprite, "scale", Vector2(PLACE_SCALE, PLACE_SCALE), 0.18)
	await tw.finished
	# 交接：景里立刻浮起铺在额头上的那块布，手里这卷**当场消失**。
	# 以前是整件交互淡出、TowelFace 再用 0.5s 淡入 —— 两张图叠着化 0.5s，
	# 看上去像额头上同时有一卷和一块。hide_on_complete 的整体淡出还在跑，
	# 但它唯一的可见子节点已经藏了，什么都不会闪。
	sprite.visible = false
	stage_cue.emit(&"towel_placed")
	finish()


# ---------------------------------------------------------------- 3.4 药与糖

func _build_medicine() -> void:
	# 瓶身和**瓶盖**都留在景里：3.3 柜面浮现时瓶盖就扣在瓶口上，
	# 不是等交互解锁才「啪」地冒出来。这一件只带要拖的糖，
	# 以及点开瓶盖之后才生出来的那粒药。
	_candy = _mk(Stage3bAssets.CANDY, CANDY_POS, 11)
	_candy.set_meta(&"kind", &"candy")
	# 这一件为了「解锁即满」关掉了 appear_on_unlock，节点从进关起就是 visible。
	# 糖必须先藏着，等 _on_unlock() 接手那颗糖时才放出来 —— 3.2 / 3.3 柜面上
	# 摆的是景里那颗（medicine_open 那一帧它才让位），这里不能提前露面。
	_candy.visible = false
	_keep(_candy)


func _press_medicine(p: Vector2) -> void:
	if not _opened:
		if _near(CAP_POS, p, 62.0):
			_open_cap()
		return
	if _pill != null and _in_hit(_pill, p):
		_begin_drag_from(_pill, p)
		return
	if _candy != null and _in_hit(_candy, p):
		_begin_drag_from(_candy, p)


## 点一下瓶盖：不进特写，当场做差分替换。
## 景里那只红瓶盖原地淡化收掉（cap_off），等它走完药片才从瓶口弹出来 ——
## 瓶口就在盖子底下，盖子还半透明浮着的时候弹药会穿帮。
func _open_cap() -> void:
	if _opened or _cap_fading:
		return
	_opened = true
	_cap_fading = true
	_busy = true
	unlocked = false
	hovered = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	hide_prompt()
	# 开盖**不出声**（2026-12-02 需求：3.4 只有药片落进掌心那一下响）。
	# 仍走 data.sfx_open，数据里已留空；想加回来只改 mem08b_medicine.tres。
	if data != null and not data.sfx_open.is_empty():
		AudioDirector.play_sfx(data.sfx_open)
	# 盖子的淡化归景管（那只盖子是景的），这里只等它走完
	stage_cue.emit(&"cap_off")
	await get_tree().create_timer(CAP_FADE_TIME, false).timeout
	_cap_fading = false
	_busy = false
	_pop_pill()


## 药片从瓶口弹出来，落回柜面（提示词 3.4：「药瓶自动弹出一个药在桌子上」）。
## 分三段：冒头 → 抛到顶点 → 落下砸在台面上。颜色/尺寸都不变，
## 只是从小长大一点 —— 它刚从瓶口里挤出来。
func _pop_pill() -> void:
	if _popping or _pill != null:
		return
	var pill := _mk(Stage3bAssets.PILL, PILL_MOUTH, 13)
	pill.scale = Vector2(PILL_SCALE * 0.55, PILL_SCALE * 0.55)
	pill.modulate.a = 0.0
	_keep(pill)
	_pill = pill
	_popping = true
	unlocked = false
	# 药片弹出也静音（它是「开盖」的尾声，属于需求里那句「打开药瓶不要响」）。
	# 原来这里有一记 rattle（-16 dB），2026-12-02 撤掉。

	var tw := create_tween()
	tw.tween_property(pill, "modulate:a", 1.0, 0.12)
	tw.parallel().tween_property(pill, "scale", Vector2(PILL_SCALE * 0.86, PILL_SCALE * 0.86), 0.26) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(pill, "position", PILL_APEX, 0.26) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# 落下：重力说了算，越掉越快；顺带歪一点，落地才不是一块贴纸
	tw.tween_property(pill, "position", PILL_LAND, 0.42) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(pill, "scale", Vector2(PILL_SCALE, PILL_SCALE), 0.42)
	tw.parallel().tween_property(pill, "rotation", -0.14, 0.42) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# 砸在台面上：压一下、弹回来、摆正
	tw.tween_property(pill, "scale", Vector2(PILL_SCALE * 1.16, PILL_SCALE * 0.84), 0.08) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(pill, "scale", Vector2(PILL_SCALE, PILL_SCALE), 0.22) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(pill, "rotation", 0.0, 0.22)
	await tw.finished

	# 落定之后它的「原位」就是桌面：拖出去没放进掌心，松手要滑回桌上那一点，
	# 不能回瓶口 —— 那看起来像「药又爬回瓶盖上」。
	_home[pill] = PILL_LAND
	# _keep() 是在它刚从瓶口挤出来、只有 0.3 倍的时候记的底，
	# 不补这一句，拖丢一次会被 _return_home 拉回半大（23×14）。
	_base_scale[pill] = Vector2.ONE * PILL_SCALE
	_popping = false
	unlocked = true
	hovered = false
	_show_after_prompt()
	maybe_nudge()


## 3.4 拧开瓶盖之后的第二句字幕。
## 2026-12-01 按需求撤掉「（把药片放到掌心）」：左格那只摊开的掌心已经把落点点明了，
## 底部再念一遍是重复的第三处提示（药瓶那句 + 掌心 + 字幕）。
## 所以 data.prompt_after 现在留空，这里见空串就**收掉**字幕 —— 不能什么都不做，
## 否则瓶盖那句会一直挂到底，读起来像「还没拧开」。
## 以后真要加回第二句，只改 mem08b_medicine.tres 的 prompt_after 即可，这里不用动。
func _show_after_prompt() -> void:
	if data == null or data.prompt_after.strip_edges().is_empty():
		hide_prompt()
		return
	show_prompt(data.prompt_after)


## 药片「长多大」只由它此刻在哪儿决定 —— 拖到哪里就多大多大，往回拖就照着同一条线缩回去。
##
## 只按**横向**归一（柜面原位 → 掌心，909 → 266，全程 643px），不按到掌心的直线距离：
## 玩家拎着它往左走时手会上下浮，除以竖直分量的话药片会跟着抖；
## 横向投影则保证「往右退多少、k 就退多少」，不会出现「往右拖却还在变大」。
## smoothstep 让起手那一段几乎不变（46×27 拎起来还是一粒），靠近掌心才明显长大 ——
## 一抓起来就胖一圈会读成「被放大了」，不像「被托近了」。
func _pill_k(p: Vector2) -> float:
	var span := maxf(PILL_LAND.x - PALM.x, 1.0)
	return smoothstep(0.0, 1.0, clampf((PILL_LAND.x - p.x) / span, 0.0, 1.0))


func _pill_scale_at(p: Vector2) -> Vector2:
	return Vector2.ONE * lerpf(PILL_SCALE, PILL_PALM_SCALE, _pill_k(p))


func _drop_medicine(sprite: Sprite2D, p: Vector2) -> void:
	# 单纯点了一下（指针几乎没离开按下那一点）：东西原地不动，一声不出。
	# 这里必须在 miss() 之前拦掉 —— 以前「点一下药 / 糖」松手位置离掌心很远，
	# 会当成放错了走 miss(0)，于是听得到 rattle、miss_count 也 +1，
	# 玩家只是看一眼那粒药就被判了一次失败。松手点也量一次，
	# 免得某些输入只给按下 + 松开、不发移动事件。
	_drag_far = maxf(_drag_far, p.distance_to(_press_pos))
	if _drag_far <= TAP_SLOP:
		_return_home(sprite)
		return
	if not _near(PALM, p, snap_radius + 60.0):
		miss(0)
		_return_home(sprite)
		return
	if _tag(sprite, &"kind") == &"candy":
		miss(0)
		# 提示词 3.4：拖错了的对话框在柜子侧上方，不走屏幕底部那套字幕
		stage_cue.emit(&"wrong_candy")
		_return_home(sprite)
		return
	_busy = true
	cue_success()
	# 药片进掌心之后**只定住，不再动它**（走到这里的只可能是药片，糖在前面被拦掉）：
	#   · 位置就取玩家松手的这一点，不再补一段滑向固定 PALM 的动画 —— 那等于把
	#     玩家放手的位置重置掉，紧接着的 visible = false 就是「药一进掌心就没了」；
	#   · 尺寸、透明度、可见性一律保持，不隐藏、不回位、不缩小；
	#   · 只把「拿起来」时抬高的层放回原层，让它和柜面那些画稿吃同一层模糊 / 白场，
	#     3.5 的过场才能把它和背景一起盖住。
	# _home / _base_scale 同步成此刻的样子：之后任何回位路径都不会把它拉回桌面。
	sprite.position = p
	sprite.z_index = int(_base_z.get(sprite, 13))
	sprite.modulate.a = 1.0
	_home[sprite] = sprite.position
	_base_scale[sprite] = sprite.scale
	_pill_placed = true
	_pill_settling = true
	# 半拍静止停留（时长沿用原来的入掌补间），让玩家看清药确实躺在掌心里，
	# 之后才 finish 启动 3.5 的过场。药片**不在这里收**：见下面 _retire() 与景的
	# _swap_after_pill() —— 它要一路留到淡出结束的满白那一帧，随背景一同退场。
	await get_tree().create_timer(PILL_SETTLE, false).timeout
	_pill_settling = false
	finish()


# ---------------------------------------------------------------- 3.5 字块

func _build_words() -> void:
	var words: Array[String] = ["Baby", "don't be scared", "Mama's here"]
	# 三张纸片沿左格下沿排一行：原来竖着压在糖糖脸上，挡住表情；
	# 现在落在被子那片空处，提示语「点字块」正好在它们上面一行。
	# 宽度不再写死 —— 先量这一排词要多宽，塞不下就整排一起降字号，
	# 再由 _words_homes() 以左格中线为轴摆开（见 CARD_* 的注释）。
	var font_size := _words_font_size(words)
	var widths := _words_widths(words, font_size)
	var homes := _words_homes(widths)
	for i in 3:
		# z 用 WORDS_Z 而不是默认的 13：纸片要盖过那只白对话框（见常量注释）
		var card := _card(words[i], widths[i], homes[i], WORDS_Z, font_size)
		card.set_meta(&"slot", i)
		# word key 也记在卡上：点中时原样报给景，景自己过 Loc ——
		# 句子仍只活在 strings.json 里，两边不各存一份字。
		card.set_meta(&"word", words[i])
		_keep(card)


## 一行字在这个字号下的排布宽度。**和 Label 的最小宽度是同一个量** ——
## 纸片的宽度、"字有没有超出纸边"、字号要不要降，全按这一个数算。
func _text_width(text: String, font_size: int) -> float:
	return Fonts.title().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## 三张卡各自的宽度：字宽 + 两侧留白，再托一个 CARD_MIN_W 的底。
func _words_widths(keys: Array[String], font_size: int) -> Array[float]:
	var out: Array[float] = []
	for k in keys:
		var tw := _text_width(Loc.t(k), font_size)
		out.append(maxf(CARD_MIN_W, tw + CARD_PAD_X * 2.0))
	return out


## 整排占的横向总长（卡宽之和 + 卡与卡之间的缝）。
func _words_total(widths: Array[float]) -> float:
	var total := CARD_GAP * float(maxi(widths.size() - 1, 0))
	for w in widths:
		total += w
	return total


## 整排塞不下就一起降字号：字宽与字号近似成正比，降一档量一次，够用就走。
## 三张卡永远同一个字号 —— 一长一短两张卡用两种字号，笔画粗细会一眼看出不齐。
func _words_font_size(keys: Array[String]) -> int:
	var fs: int = CARD_FONT
	while fs > CARD_FONT_MIN:
		if _words_total(_words_widths(keys, fs)) <= CARD_ROW_MAX:
			return fs
		fs -= 1
	return CARD_FONT_MIN


## 整排以 CARD_ROW_CX 为轴摆开：卡与卡之间是固定的一道缝，纸片随词变宽时
## 只是往两边各长一点，不会一头挤死、一头空出一大片。
func _words_homes(widths: Array[float]) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var x := CARD_ROW_CX - _words_total(widths) * 0.5
	for w in widths:
		out.append(Vector2(x + w * 0.5, CARD_ROW_Y))
		x += w + CARD_GAP
	return out


## 换语言之后整排重排：字号、卡宽、卡位一起按新语言重新量。
## 只换 text 不重量的话，英文的长词会顶出中文宽度的纸边、三张卡还会互相压住。
## 已经点过（正飞进对话框 / 已经化掉）的卡只换字与卡宽，不挪位 —— 它的位置不归这里管了。
func _relayout_words() -> void:
	var keys: Array[String] = ["Baby", "don't be scared", "Mama's here"]
	var font_size := _words_font_size(keys)
	var widths := _words_widths(keys, font_size)
	var homes := _words_homes(widths)
	for n in get_children():
		if not (n is Sprite2D) or not n.has_meta(&"slot"):
			continue
		var card := n as Sprite2D
		var slot := int(card.get_meta(&"slot"))
		if slot < 0 or slot >= widths.size():
			continue
		_fit_card(card, widths[slot], font_size)
		if not _flag(card, &"done"):
			card.position = homes[slot]
			_home[card] = homes[slot]


## 把一张已经建好的卡改成新的宽度与字号：纸面、字、命中框（meta size）一起改，
## 字仍然钉在纸面正中。Label 的框宽跟着字重算，所以换语言不会再把字挤到一边。
func _fit_card(card: Sprite2D, width: float, font_size: int) -> void:
	var size := Vector2(width, CARD_H)
	card.set_meta(&"size", size)
	card.set_meta(&"font_size", font_size)
	var lb: Label = null
	for c in card.get_children():
		if c is ColorRect:
			var bg := c as ColorRect
			bg.size = size
			bg.position = -size * 0.5
		elif c is Label:
			lb = c as Label
	if lb == null:
		return
	if card.has_meta(&"loc_key"):
		lb.text = Loc.t(String(card.get_meta(&"loc_key")))
	lb.add_theme_font_size_override("font_size", font_size)
	# 与 _card 同一条保险：最小宽度撑大时两边一起长，框心不跑
	lb.grow_horizontal = Control.GROW_DIRECTION_BOTH
	lb.grow_vertical = Control.GROW_DIRECTION_BOTH
	var tw := _text_width(lb.text, font_size)
	lb.size = Vector2(tw, size.y)
	lb.position = Vector2(-lb.size.x * 0.5, -size.y * 0.5)


func _press_words(p: Vector2) -> void:
	for s in _sprites:
		if s.visible and not _flag(s, &"done") and _in_hit(s, p):
			_place_word(s)
			return


func _place_word(card: Sprite2D) -> void:
	card.set_meta(&"done", true)
	_placed += 1
	cue_success()
	var slot := int(card.get_meta(&"slot"))
	# 点中的这一拍就把字报给景回显：信号发出时纸片才开始飞，
	# 所以框里的字与手指是同一拍出现的，没有额外等待。
	word_placed.emit(String(card.get_meta(&"word")), _placed)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(card, "position", BUBBLE_SLOT + Vector2((slot - 1) * 104.0, 0), fly_time) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "scale", Vector2(0.9, 0.9), fly_time)
	# 字块飞进对话框之后化掉：那张大对话框随后会整句显出来，纸片留在上面就是盖字
	tw.tween_property(card, "modulate:a", 0.0, fly_time * 0.7).set_delay(fly_time * 0.3)
	if _placed < 3:
		return
	_busy = true
	await tw.finished
	stage_cue.emit(&"words_complete")
	await get_tree().create_timer(1.4, false).timeout
	finish()


# ---------------------------------------------------------------- 3.6 上发条

func _build_wind() -> void:
	# 盒子在景里（3.6 由它淡入），这一件只带那只发条钥匙。
	# 钥匙贴图是第一关八音盒关卡那一只（场景里贴进来），不是原先第三关的 s3_wind_key。
	if key_texture == null:
		push_warning("SleepBeat 没给 key_texture：发条钥匙画不出来")
		return
	if key_bar_texture == null:
		push_warning("SleepBeat 没给 key_bar_texture：发条只能停在状态 1")

	# 转轴放在**杆的左端**（插进盒子里的那一点）：圈往杆上塌、钥匙绕杆转。
	# 第一关的 Rig/Key 就是这么摆的，这里照抄同一个关系。
	#
	# z 必须用**绝对 0**（z_as_relative 关掉）：3.6 的八音盒是景里的
	# Stage/Items/Musicbox（z 1），钥匙的杆端要插进盒身、被盒子的右壁盖住
	# —— 以前转轴用相对 13（合到 25），整把钥匙画在盒子前面，杆端平摊在
	# 盒身上，看着像「钥匙摆在盒子前面」而不是「插在盒子上」。
	# 绝对 0 又仍在纸面格（z 0、树序在 Interacts 之前）之上，画面不会穿帮。
	_key_pivot = Node2D.new()
	_key_pivot.position = KEY_POS + KEY_SHAFT_OFFSET
	_key_pivot.z_as_relative = false
	_key_pivot.z_index = 0
	add_child(_key_pivot)

	# 直杆垫在下面、蝴蝶压在上面：两张图的杆像素重合，于是「圈塌下去」的全过程里
	# 杆始终是实的，不会出现两层半透明叠在一起、整把钥匙发虚的那一帧。
	_key_bar = _key_layer(key_bar_texture if key_bar_texture != null else key_texture)
	_key_face = _key_layer(key_texture)
	_apply_key(0.0)

	# 提示箭头（黄）。z 用**绝对 8**：压在纸面格(0)、八音盒(z 1) 之上，
	# 仍在相框(15) 之下；它悬在墙面空白处，不碰双环也不碰盒身。
	# 不进 _sprites、不走 _keep：不是可点的东西，也不该参与命中判定。
	var arrow := _mk(Stage3bAssets.WIND_ARROW, WIND_ARROW_POS, 8)
	arrow.z_as_relative = false
	arrow.z_index = 8
	arrow.scale = Vector2(WIND_ARROW_SCALE, WIND_ARROW_SCALE)
	arrow.modulate = Color(1, 1, 1, WIND_ARROW_ALPHA)
	arrow.set_meta(&"home_y", WIND_ARROW_POS.y)
	_wind_arrow = arrow


## 发条的一层：贴在转轴上、偏移到画布中心。两张图共用同一套 position/offset/scale。
func _key_layer(tex: Texture2D) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.offset = KEY_OFFSET
	s.scale = Vector2(KEY_SCALE, KEY_SCALE)
	_key_pivot.add_child(s)
	return s


## 把「这一圈转到哪儿」换算成画面。phase 0..1 = 整整一圈。
##
## 一圈里钥匙**两次**正对镜头（0 / 0.5）、**两次**侧过去（0.25 / 0.75），
## 所以 f = 1 − |cos| 按 0 → 1 → 0 → 1 → 0 来回走：
## 点一下（转 90°）就是 1→2，再点一下 2→1，四下走满一圈回到状态 1。
## f = 0 时只剩蝴蝶，f = 1 时只剩直杆 —— 中间那段和第一关 _apply_key_turn() 同一条曲线。
func _apply_key(phase: float) -> void:
	if _key_face == null or _key_bar == null:
		return
	_phase = clampf(phase, 0.0, 1.0)
	var theta := TAU * _phase
	var f := 1.0 - absf(cos(theta))
	_key_bar.modulate.a = smoothstep(0.10, 0.45, f)
	# 圈往杆的中轴线（转轴那一行）上压扁，同时一路收淡 ——
	# 压到最扁还留着不透明的话，那圈粗描边会糊成一道黑杠。
	_key_face.scale = Vector2(KEY_SCALE, KEY_SCALE * lerpf(1.0, KEY_FACE_SQUASH, f))
	_key_face.modulate.a = 1.0 - smoothstep(0.12, 0.88, f)
	if _key_pivot != null:
		_key_pivot.rotation = sin(theta) * KEY_TURN_TILT


func _press_wind(p: Vector2) -> void:
	if _busy or _turns >= WIND_STEPS or not _in_wind_key(p):
		return
	_turns += 1
	AudioDirector.play_sfx(&"windkey")
	if _key_tw != null and _key_tw.is_valid():
		_key_tw.kill()
	# 一下 = 90°，起手收手都停得住（SINE in-out），像手拧过去的那一下
	_key_tw = create_tween()
	_key_tw.tween_method(_apply_key, _phase, float(_turns) / float(WIND_STEPS), WIND_STEP_TIME) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if _turns < WIND_STEPS:
		return
	_busy = true
	cue_success()
	await _key_tw.finished
	# 第四下的 90° 走完 = 发条正好转满一整圈，也就是「音乐盒完全拧完」的那一拍。
	# 3.2 起一路循环的钢琴版在这里换成八音盒版：两版等长同速（51.429s）、
	# 按同一 RMS 归一（LUFS 只差 0.68 dB），所以新曲从旧曲**此刻的播放位置**
	# 接上就是同一小节、同一拍点、同一响度 —— 换的只是乐器。
	# 两边电平都取菜单那一档，这一下连音量凸起都没有。
	AudioDirector.swap_music_at(AudioDirector.MENU_MUSIC_PATH,
			AudioDirector.MENU_MUSIC_DB)
	# 四下发条转满一整圈，钥匙正好回到状态 1（蝴蝶正对镜头）——
	# 不用再补一条「回正」：这一圈的最后 90° 本来就是它自己转回来的。
	await get_tree().create_timer(0.25, false).timeout
	finish()


# ---------------------------------------------------------------- 3.7 开关

func _build_lamp() -> void:
	# 这张图是夜景里那根绳的逐像素副本（只有绳体不透明，四周全透）：
	# 居中摆在 SWITCH_POS、scale 恒 1，就会严丝合缝地压在背景那根上。
	# z 必须压到高亮柔光（HighlightEffect z=6）之下：柔光是加法叠加，
	# 若副本画在柔光之上，绳区会被它挡掉，出现一块方形暗斑。
	# 3 > 夜景(0)，< 柔光(6)，于是绳和背景吃到完全相同的柔光/压暗。
	var sw := _mk(Stage3bAssets.PULL_SWITCH, SWITCH_POS, 3)
	sw.centered = true
	sw.z_as_relative = false
	sw.z_index = 3
	sw.scale = Vector2(SWITCH_SCALE, SWITCH_SCALE)
	_keep(sw)
	_pull_switch = sw

	# 提示箭头。z 用**绝对 8**：压在夜景(0)、柜面墨线(2) 之上，仍在相框(15)、
	# 压暗层(50) 之下 —— 于是它和绳、和整幅夜景吃同一份压暗 / 暖光，
	# 看起来是画里的一只标记，而不是贴在屏幕上的 UI。
	# 不进 _sprites、不走 _keep：它不是可拖的东西，也不该参与命中判定。
	var arrow := _mk(Stage3bAssets.PULL_ARROW, PULL_ARROW_POS, 8)
	arrow.z_as_relative = false
	arrow.z_index = 8
	arrow.scale = Vector2(PULL_ARROW_SCALE, PULL_ARROW_SCALE)
	arrow.modulate = Color(1, 1, 1, PULL_ARROW_ALPHA)
	arrow.set_meta(&"home_y", PULL_ARROW_POS.y)
	_pull_arrow = arrow


## 箭头显隐：拿到绳子 / 拉够了就收，没拉够再挂回去（见 _on_press / _finish_pull）
func _set_pull_arrow_visible(on: bool) -> void:
	if _pull_arrow == null:
		return
	_pull_arrow.visible = on


## 提示箭头在原地一上一下地浮：幅度只有几像素，不碰它指着的东西。
## 只在该件跑着的时候动（基类 _process 只在 unlock 之后调到这里）。
func _on_process(_delta: float) -> void:
	_bob_hint_arrow(_pull_arrow)
	_bob_hint_arrow(_wind_arrow)


func _bob_hint_arrow(a: Sprite2D) -> void:
	if a == null or not a.visible:
		return
	a.position.y = float(a.get_meta(&"home_y")) \
			+ sin(t * HINT_ARROW_BOB_SPEED) * HINT_ARROW_BOB


## 景在关灯后 / 重进关卡时调用：盖在画面上的这根绳也要跟着换，
## 否则底图暗了、绳还亮着，同一根绳会看成「贴了两层」。
## 只换贴图，尺寸 / 位置 / 缩放 / 绳体蒙版都不动。
func set_lamp_off(off: bool) -> void:
	if beat != Beat.LAMP or _pull_switch == null:
		return
	_pull_switch.texture = Stage3bAssets.tex(
			Stage3bAssets.PULL_SWITCH_OFF if off else Stage3bAssets.PULL_SWITCH)


# ---------------------------------------------------------------- 3.8 填词

func _build_word_fill() -> void:
	# 提示词 3.8：「两个词需要是白色的 并且在图层之上」——
	# 所以不是 3.5 那种纸片，是直接浮在画面上的白字（对应示意图里那两团白手写）。
	# 节点本身 z 81，比压暗层（50）与气泡（70）都高，白字才不会被夜色吃掉。
	# 策划书 6（一周目最后台词）：一进 3.8 是「醒来 / 睡吧」两张卡；
	# 选「醒来」播完五句后回来，才把「醒来」收掉、只剩「睡吧」（见 _choose_wake）。
	var wake := _word("wake up", WAKE_POS, 4, WAKE_TILT)
	wake.set_meta(&"id", &"wake")
	_keep(wake)
	var sleep := _word("sleep", SLEEP_POS, 4, SLEEP_TILT)
	sleep.set_meta(&"id", &"sleep")
	_keep(sleep)


## 只有一行白字、没有底卡片。`tilt_deg` 是整只词的倾角（度，负 = 逆时针）：
## 转的是承载 Label 的这只 Sprite2D，绕的正是 `position`，所以挪位/拖拽都不改倾角。
func _word(text: String, pos: Vector2, z: int, tilt_deg: float = 0.0) -> Sprite2D:
	var s := Sprite2D.new()
	s.position = pos
	s.z_index = z
	s.rotation = deg_to_rad(tilt_deg)
	var size := Vector2(230.0, 74.0)
	var lb := Label.new()
	lb.text = Loc.t(text)
	lb.size = size
	lb.position = -size * 0.5
	lb.add_theme_font_override("font", Fonts.title())
	lb.add_theme_font_size_override("font_size", 46)
	lb.add_theme_color_override("font_color", Color(WORD_FILL_TINT.r, WORD_FILL_TINT.g,
			WORD_FILL_TINT.b, WORD_FILL_ALPHA))
	lb.add_theme_color_override("font_shadow_color", Color(0.08, 0.06, 0.05, 0.55))
	lb.add_theme_constant_override("shadow_offset_x", 2)
	lb.add_theme_constant_override("shadow_offset_y", 3)
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_child(lb)
	add_child(s)
	s.set_meta(&"size", size)
	# 记下原文 key：切语言时 _on_language_changed 靠它重新 Loc.t() 换字。
	s.set_meta(&"loc_key", text)
	return s


func _drop_chip(sprite: Sprite2D, p: Vector2) -> void:
	if not _near(BLANK_SLOT, p, 200.0):
		miss(0)
		_return_home(sprite)
		return
	var id := _tag(sprite, &"id")
	_busy = true
	cue_success()
	var tw2 := create_tween().set_parallel(true)
	tw2.tween_property(sprite, "position", BLANK_SLOT, 0.42) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# 填进去的那张纸片要化掉：对话框随后会整句显出来，纸片压在字上就是
	# 「宝宝 睡吧 吧。」这种叠字。
	tw2.tween_property(sprite, "modulate:a", 0.0, 0.34).set_delay(0.16)
	if id == &"wake":
		# 策划书 6：选「醒来」不是作答 —— 卡一化掉就收走，然后播那五句；
		# 播完回到选择框时只剩「睡吧」。不 announce_answered、不 finish。
		hide_prompt()
		await tw2.finished
		sprite.visible = false
		sprite.set_meta(&"done", true)
		_wake_lines = true
		stage_cue.emit(&"word_wake")
		return
	# 「睡吧」才是这一件的正解：另一只词跟着收，句子定稿后交给景收尾。
	announce_answered()
	_fade_other_chips(sprite)
	await tw2.finished
	# 提示语当场收掉：这一段还要停 2.6 秒让句子落下来，字填进去了还挂着
	# 「把词拖进空里」会像是没做完。
	hide_prompt()
	stage_cue.emit(&"word_fill_done")
	await get_tree().create_timer(2.6, false).timeout
	finish()


## 景把「醒来」那五句念完后调这里：把「醒来」彻底收掉（不再可选），
## 「睡吧」回原位、气泡重新挂上「宝宝啊，____。」，选择权交回玩家。
func resume_after_wake() -> void:
	if beat != Beat.WORD_FILL or not _busy:
		return
	_wake_lines = false
	_wake_chosen = true
	for n in _sprites:
		if not n.has_meta(&"id"):
			continue
		var which := _tag(n, &"id")
		if which == &"wake":
			n.visible = false
			n.set_meta(&"done", true)
		elif which == &"sleep":
			_return_home(n)
	_busy = false
	restore_prompt()
	stage_cue.emit(&"word_fill_open")


## 3.8 是不是已经走过「醒来」那一支（「醒来」收掉、只剩「睡吧」、等玩家再选）。
## 景的彩蛋只认这一刻之后的停留：还没选「醒来」时，停多久都不演
## （见 sleep_panel_stage.gd 的 EGG_*）。
func is_after_wake() -> bool:
	return beat == Beat.WORD_FILL and _wake_chosen and not solved


## 把除 keep 以外的词卡一起淡掉（带一点上飘，别让它像被硬关掉）
func _fade_other_chips(keep: Sprite2D) -> void:
	for n in get_children():
		if n == keep or not (n is Sprite2D) or not n.has_meta(&"id"):
			continue
		var tw := create_tween().set_parallel(true)
		tw.tween_property(n, "modulate:a", 0.0, 0.5)
		tw.tween_property(n, "position:y", n.position.y - 46.0, 0.5) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


# ---------------------------------------------------------------- 存档 / 手势收尾

## 3.4 这一件**不**走基类的「等 0.6s，再自己用 1.4s 淡掉」：
## 药片已经定在掌心里，它得和两格背景一起被 3.5 的模糊 / 涨白盖住，
## 而不是在过场刚开始就独自化掉（那正是「药品立即消失」的老问题）。
## 整件由景在满白换画面那一帧 hide_now() 收掉 —— 淡出结束，切换才完成。
## 其余六件原样走基类的悄悄退场，一点不改。
func _retire() -> void:
	if beat != Beat.MEDICINE:
		super._retire()


## 瓶盖淡化的半秒、药片飞在半空、拉绳拽在半路、药片刚定在掌心还没交给过场 ——
## 这几种中间态存下来都接不上后半段：淡化存下来读回去没有「药片出瓶」可等，
## 药片存下来没有「落地」可接，入掌这半拍存下来没有「过场」可接。
func is_resolving() -> bool:
	return _cap_fading or _popping or _pull_active or _pill_settling or _wake_lines


## 存档 / 读档：「醒来」那一分支演完后回来只剩「睡吧」，这个状态要留下来。
func save_state() -> Dictionary:
	var s := super.save_state()
	s["wake_chosen"] = _wake_chosen
	return s


func restore_state(state: Dictionary) -> void:
	super.restore_state(state)
	if beat != Beat.WORD_FILL or not bool(state.get("wake_chosen", false)):
		return
	_wake_chosen = true
	_remove_wake_chip()


func _remove_wake_chip() -> void:
	for n in _sprites:
		if n.has_meta(&"id") and _tag(n, &"id") == &"wake":
			n.visible = false
			n.set_meta(&"done", true)


## 读档停在「已经关灯」之后：拉绳要跟着底图一起换成关灯版，
## 否则底图暗了、盖在上面的那根绳还亮着。
func _restore_solved() -> void:
	if beat == Beat.LAMP:
		set_lamp_off(true)
	elif beat == Beat.MEDICINE:
		# 读档停在 3.5 之后：药片与糖都随旧画面一起收掉了，别再摆回掌心。
		# 基类紧接着会按 hide_on_complete 把整件设成 visible=false / alpha=0。
		_pill_placed = true


## 暂停 / 读档前把手松开（树一停就收不到松开事件，手会一直黏在绳子上）
func cancel_gesture() -> void:
	_pull_active = false
	_pull_amount = 0.0
	# 暂停 / 读档前手松开：箭头也挂回去（它只在「握着绳子」那一下被收掉）
	if not solved:
		_set_pull_arrow_visible(true)
	# 药片拖到一半被暂停 / 读档：按原位、原尺寸收回。
	# 不管它的话，暂停回来画面中间会留一颗「半大、停在半路」的药。
	# 已经定在掌心之后 _drag 就是 null 了，这一句不会再碰它 —— 药片保持
	# 松手时的位置，等 3.5 的过场把它和背景一起带走。
	if _drag != null and _drag == _pill:
		_pill.position = _home.get(_pill, PILL_LAND)
		_pill.scale = _base_scale.get(_pill, Vector2.ONE * PILL_SCALE)
		_pill.z_index = int(_base_z.get(_pill, 13))
		_drag = null
	queue_redraw()


# ---------------------------------------------------------------- 工具

func _mk(id: StringName, pos: Vector2, z: int) -> Sprite2D:
	# 两套素材并存：旧关卡那批（s3_*）在 Stage3Assets，这一关新出的（s3b_*）在
	# Stage3bAssets，各自只认自己的目录。按前缀分流，调用处就不用记两套 API。
	var tex := Stage3bAssets.tex(id) if String(id).begins_with("s3b_") \
			else Stage3Assets.tex(id)
	if tex == null:
		push_warning("SleepBeat 缺素材：" + String(id))
	return _mk_tex(tex, pos, z)


## 贴图直接给（复用别的关卡的图时走这条 —— 那些 id 不归这两张表管）
func _mk_tex(tex: Texture2D, pos: Vector2, z: int) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.position = pos
	s.z_index = z
	add_child(s)
	return s


## 一张纸色小卡 + 一行手写字。命中框记在 meta 里 —— 无贴图的 Sprite2D 量不出尺寸。
##
## 宽窄与字号由调用方给（3.5 按词量出来，见 _build_words）：纸片永远比字宽一点、
## Label 永远和字一样宽并与纸面同心 —— **这一点是「字在卡里居中」的全部前提**。
## 别把 Label 的宽度钉成纸片宽度：它会被最小宽度（按主题字体量）撑开、再沿 END
## 往右长，字就整体右偏（英文模式的老毛病，见 CARD_* 的注释）。
func _card(text: String, width: float, pos: Vector2, z: int, font_size: int) -> Sprite2D:
	var s := Sprite2D.new()
	s.position = pos
	s.z_index = z
	var size := Vector2(width, CARD_H)
	var bg := ColorRect.new()
	bg.color = PAPER
	bg.size = size
	bg.position = -size * 0.5
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_child(bg)
	var lb := Label.new()
	lb.text = Loc.t(text)
	lb.add_theme_font_override("font", Fonts.title())
	lb.add_theme_font_size_override("font_size", font_size)
	lb.add_theme_color_override("font_color", INK)
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 【居中真正的保险】Label 的最小宽度是按**主题字体**（PFanHuTuTi）量的，
	# 而字是用手写体覆盖画出来的，两者差三四十像素。控件一旦被最小宽度撑大，
	# 默认沿 END（往右）长 —— 左上角钉在原地，字就整体右偏（这就是老毛病）。
	# 改成 BOTH：撑大时两边一起长，框心始终是纸片中心，字永远居中。
	lb.grow_horizontal = Control.GROW_DIRECTION_BOTH
	lb.grow_vertical = Control.GROW_DIRECTION_BOTH
	s.add_child(lb)
	# 字的排布宽度：跟排布时用的是同一个量（_text_width），纸上留白才左右相等。
	# 设完宽度再按**实际宽度**摆位置：万一引擎把 size 又撑大了一点，
	# 框仍然是居中在纸片上的，字不会再往一边滑。
	var tw := _text_width(lb.text, font_size)
	lb.size = Vector2(tw, size.y)
	lb.position = Vector2(-lb.size.x * 0.5, -size.y * 0.5)
	add_child(s)
	s.set_meta(&"size", size)
	# 3.5 的字块也记下 key：切成英文后纸片上的中文同样要当场换掉。
	s.set_meta(&"loc_key", text)
	s.set_meta(&"font_size", font_size)
	return s


func _keep(s: Sprite2D) -> void:
	_sprites.append(s)
	_home[s] = s.position
	_base_z[s] = s.z_index
	_base_scale[s] = s.scale


func _in_hit(s: Sprite2D, p: Vector2) -> bool:
	var size: Vector2
	if s.has_meta(&"size"):
		size = (s.get_meta(&"size") as Vector2) * s.scale
	elif s.texture != null:
		size = s.texture.get_size() * s.scale
	else:
		return false
	# 小道具（药片 64×40、瓶盖 120×60）按贴图原尺寸判定会窄得点不住，
	# 这里给一个下限：手不必那么准，也不至于把相邻的两件一起抓起来。
	size = Vector2(maxf(size.x, 104.0), maxf(size.y, 76.0))
	# 带 offset 的精灵（发条钥匙）画出来的中心不是 position，得把 offset 算进去，
	# 否则判定框会整体偏掉半个贴图。
	var d: Vector2 = p - (s.position + s.offset * s.scale)
	return absf(d.x) <= size.x * 0.5 and absf(d.y) <= size.y * 0.5


## meta 的取值一律先问 has_meta —— 直接给 get_meta 传默认值，值缺失时 Godot 仍会打一条错误日志
func _tag(s: Sprite2D, key: StringName) -> StringName:
	return s.get_meta(key) as StringName if s.has_meta(key) else &""


func _flag(s: Sprite2D, key: StringName) -> bool:
	return bool(s.get_meta(key)) if s.has_meta(key) else false


func _near(point: Vector2, p: Vector2, r: float) -> bool:
	return point.distance_to(p) <= r


func _begin_drag(p: Vector2) -> void:
	for s in _sprites:
		if s.visible and not _flag(s, &"done") and _in_hit(s, p):
			_begin_drag_from(s, p)
			return


func _begin_drag_from(s: Sprite2D, p: Vector2) -> void:
	_drag = s
	# 记下起手点：松手时用「走过多远」区分「点一下」和「拖了一段」（见 TAP_SLOP）
	_press_pos = p
	_drag_far = 0.0
	# 拿起来一般要压到别的东西上面（40），但**手心里的东西**不能：
	# 毛巾拖起来还得在妈妈的手底下，否则一抓起来就翻到手指前面去了。
	s.z_index = int(s.get_meta(&"drag_z")) if s.has_meta(&"drag_z") else 40


func _return_home(s: Sprite2D) -> void:
	var home: Vector2 = _home.get(s, s.position)
	var z: int = int(_base_z.get(s, 12))
	var tw := create_tween().set_parallel(true)
	tw.tween_property(s, "position", home, 0.32) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "modulate:a", 1.0, 0.32)
	# 回到它自己的起手大小，不是 1:1 —— 毛巾那卷是 0.45，回位时被拉回原尺寸会「弹大」
	tw.tween_property(s, "scale", _base_scale.get(s, Vector2.ONE), 0.32)
	tw.chain().tween_callback(func() -> void: s.z_index = z)
