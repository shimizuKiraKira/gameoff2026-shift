class_name SleepPanelStage
extends Node2D
## 第三大关「睡吧」的景 —— 双格漫画版。
##
## 整屏是一张黑纸，上面并排放两格暖白纸面：左格躺着糖糖，右格是床头柜那一列。
## 这一层只回答一个问题：**画面现在该长什么样**。它不判断对错，
## 只按 LevelDirector 报过来的「哪一段做完了」把布景推到下一步。
##
## 段落与《第一周目第三关示意图提示词》一一对应：
##   3.1 全黑，左上角一盏天花板灯；**玩家点灯**之后，右下角的白对话框说两句
##   3.2 双格亮起；右格上半是妈妈攥着毛巾的手，右格下半露出抽屉（不压棕）
##   3.3 手撤走 → 柜面浮现出药瓶与糖，**药瓶一露头左格就开始渐变**到摊开的掌心
##       （妈妈要在右下角说话的那一拍才把右格下半压成棕色，那句化掉时棕色退干净）
##   3.4 左格已经是掌心（3.3 里化完的），右格下半的抽屉重新露出来
##   3.5 视线先糊 → 模糊里整幅涨亮 → **满白的那一帧**上换画面（左右两格一起：
##       左格换成「吃药之后」，右格换成抽屉 + 整格相框）→ 光退 → 大对话框
##   3.6 大对话框收掉，露出柜面上的台灯与八音盒
##   3.7 发条转起来之后整间屋子压暗，只留台灯那一团光（已经是画进贴图里的夜色）
##   3.8 下方再浮出一只白对话框和两张漂浮的词
##
## 3.1 / 3.5 没有「要玩家动手」的道具（3.1 只有点灯那一下），
## 靠点灯 / 开场延时与前后两段的 settle 撑出时间：
## 这里的每段演出都必须比配置里对应的 settle 短，否则下一段会在半截上解锁。
##
## **3.3 → 3.4 不靠秒数猜**：右下角气泡化尽的那一帧，景自己喊
## `LevelDirector.release_settle_now()` 把药这件交互交出去（高亮同帧给满、
## 交互不再淡入）。毛巾的 settle 只作读档 / 演出没喊时的兜底。
## 以前是「气泡淡出 0.42 → 白闪 1.05 → settle 9.0 才解锁 → 再淡入 1.3」，
## 气泡没了以后要空转两秒多瓶盖才亮、才可点，看上去就是卡了一下。
##
## 3.6 / 3.7 反过来 —— settle 是**「下一段道具露面的那一刻」，不是余量**：
##   mem08b_words.settle = 1.4 ≈ _beat_36 里对话框挂 0.9 + 淡出 0.42，
##   发条在它开始淡入的那一帧就发光、可拧（旧值 4.0，钥匙干晾在柜面上两秒）；
##   mem08b_wind.settle = 0.35 ≈ _beat_37 里压暗 0.22 + 换夜景那一帧，
##   拉绳在夜色露头的同时就能拽（旧值 4.5，夜色亮出来了绳却点不动）。
## 改这两段的演出时长时，必须连 .tres 里的 settle 一起改。
##
## 版式（1280×720）：左格 (50,29)–(575,697)，右格 (671,29)–(1253,697)；
## **本关全程只用「只有中缝」那张相框（FrameTall）**：3.2–3.4 与 3.5 之后是同一张，
## 右格自始至终是一整格（2026-12-01 用户要求：右侧底部不再用棕色盖住，也不要用
## 带横档的那张双格框）。带横档的 FrameSplit 留在场景里但没有一帧可见，
## 3.5 换画面时那两行 visible 只是照旧把它按死。右格下半那块深棕（DimBlock）
## 只属于 3.3「妈妈在右下角说话」那一句：气泡浮起来之前压上去、气泡化尽时退干净，
## 其余段落一律是抽屉。两张相框与两张「压暗块 / 灯板」都是美术给的原尺寸，
## 场景里只摆位置、不缩放。相框都是 z=15 —— 四周边框永远在最上：
## 手（14）、发条钥匙与各交互件（12）越出格线的部分都被不透明的纸边盖住；
## 相框格线以内全透明，格内的画面层级不变。气泡(70)、黑/白场(60/66)、
## 压暗(50) 与 3.8 白字(81) 依旧在相框之上。
## 右格边框是手绘的斜边：内沿最高处 y=22、最低处 y=26，下沿 y≈685–694，
## 左右 x≈666–1252。3.7/3.8 那张 644×720 的夜景摆在 (640,20)，四边都压进
## 不透明的框线里 —— 顶上不留那道 6px 纸白，也看不见任何一边溢出框外。

const LIGHT := &"mem08b_light"
const TOWEL := &"mem08b_towel"
const MEDICINE := &"mem08b_medicine"
const WORDS := &"mem08b_words"
const WIND := &"mem08b_wind"
const LAMP := &"mem08b_lamp"
const SLEEP := &"mem08b_sleep"

## 3.1 开场：黑场里那盏灯先亮到 LAMP_DIM（“有电、但还没点开”的程度），
## 然后把灯交给玩家 —— **触发时机是玩家点灯**，不是计时器。
## 点灯之后的两句内心话、黑场化开都在 _beat_31() 里。
const LAMP_DIM := 0.62

## 3.1 点灯之后的演出长度：灯全亮 0.35 + 两句（0.36+2.4+0.42 / 0.36+2.6+0.42）
## + 空一拍 0.4 + 黑场化开 1.6 ≈ 8.9 秒。mem08b_light.tres 的 settle 照它填 9.6，
## 毛巾才不会在两句还没念完的时候就解锁。
const INTRO_SECONDS := 8.9

## 3.1 的整段里没有音乐：环境（env_bedroom_08b.tres）的 music_db 是 -60，进关时
## 主旋律就被收干净了。到 3.2 两格亮起、毛巾交到玩家手里的一拍，才把开始界面那条
## StillCalm 的钢琴版淡进来；发条拧满后它换成八音盒版（见 _start_music 与
## AudioDirector.swap_music_at），一路放到这一关结束 —— 3.8 的黑场里也不收，
## 交给结局页去接。
const MUSIC_FADE := 2.6

## 3.7 的压暗量：贴图本身已经是夜色（灯亮着、屋子暗），这层只压一点点把两格统一起来
const DIM_37 := 0.16
## 3.7 台灯外那圈加法暖光（贴图里已经有一团光，这里只补一层很淡的）
const WARM_37 := 0.32
## 3.7 下拉关灯之后，整屏在 DIM_37 上再统一暗一点点；同时把暖光收到 0。
## Dim 是 z=50 的世界层：气泡(70) 与 3.8 的「醒来 / 睡吧」白字(81) 都在它上面 ——
## 字幕的亮度、层级、可读性一点都不动，也不用盖到 CanvasLayer 上去做滤镜。
const DIM_37_OFF := 0.24
const OFF_FADE := 0.38
## 3.8 对话框在夜景上的观感：纯白纸片太跳，峰值透明度与亮度都稍微压一点，
## 让它透出底下的画。只作用于 3.8 段（3.7 台灯那句也用这只气泡，但它在
## _beat_37 里先按 BUBBLE37_PEAK 单独压过一次，两句各用各的峰值）。
const BUBBLE38_PEAK := 0.86
const BUBBLE38_TINT := Color(0.95, 0.94, 0.92)
## 3.8 那只气泡的空句：刚进选择框、选完「醒来」回来、彩蛋演完都换回这一句。
const BUBBLE38_KEY := "“Baby, ____.”"

## 3.8 的小彩蛋（2026-12-01 用户要求）：
## 选过「醒来」、气泡重新挂上「宝宝啊，____。」之后，玩家若在画面前停满
## EGG_WAIT 秒还没把「睡吧」拖进空里，妈妈会自己再问一句 —— 气泡上的字当场
## 换成「妈妈还是舍不得你呀。」（EGG_KEY），**一直挂着，等玩家点一下屏幕**才
## 原样换回来（见 _input / _egg_revert），之后整趟不再出现。
## 只改这一只气泡的「字」：气泡、字号、位置、白字卡、底部提示一件都不动；
## 换字走 SleepBubble.set_line()，切语言时这两句也各自跟着译文走。
const EGG_WAIT := 50.0
const EGG_KEY := "“Mama still can't bear to let you go.”"

## 3.7 台灯亮起后妈妈那一句的峰值透明度：夜景上纯白气泡太跳，
## 播之前整只压到 0.8 —— 气泡与字（同一条 modulate）一起透出底下的画。
## 这句播完气泡自然淡出；3.8 的 word_wake 分支会用 BUBBLE38 的值重设一次。
const BUBBLE37_PEAK := 0.8

## 3.1 点灯后右下角那只对话框（与 3.8 共用同一张白气泡图）在纯黑底上太白太实，
## 按要求把峰值透明度压到 0.7：淡入只到 0.7，气泡与字一起透出底下的黑，
## 不再是一块刺眼的纯白。只作用于 3.1 这一只（bubble_31 后面不再复用），
## 不染 rgb（tint 走纯白），只降 alpha。
const BUBBLE31_PEAK := 0.7

## 3.5 的转场节拍（整段 ≈ 4.75 秒，比 medicine 的 settle 5.0 短，
## 下一段的字块不会在光还没退干净的时候就解锁）：
##   0.00–0.90  整屏模糊涨满（两格一起糊，后面的亮才不像「突然闪一下」）
##   0.90–1.75  在模糊里整幅涨亮（暖白）
##   1.75–2.00  满白：**换画面**（左右两格、相框、药瓶全在这一帧换好）
##   2.00–3.25  光退，露出换好的一版
##   3.25–4.75  视线清回来，大对话框浮上来
const BLUR_IN := 0.9
const BLOOM_IN := 0.85
## 满白停留多久 —— 换画面就发生在这一段的开头，整段没有一帧能看见切点
const BLOOM_HOLD := 0.25
const BLOOM_OUT := 1.25
const BLUR_OUT := 1.5
## 涨亮时那层「光」的颜色：纯白会把两格压成一张白纸，暖一点才像灯打在脸上
const BLOOM_TINT := Color(1.0, 0.985, 0.95, 0.0)
## 3.5 之后那张立绘的调色：比 3.2 淡一点（原来的左格本来就是靠这一手压薄的）
const PALE_GIRL := Color(0.92, 0.90, 0.88, 1.0)

## 3.3 里左格「躺着 → 摊开的掌心」的渐变（2026-12-01 用户要求：柜面上的药瓶
## 一开始浮现，左边就跟着化过去，**不要等右下角那句话说完**）。
## PALM_DELAY 与药瓶淡入的 delay(0.8) 对齐偏早一点，PALM_FADE 必须短于
## `await _wait(2.0)` 那段空等 —— 化完时妈妈那句还没开口，左格已经是手了。
## 额头上那块毛巾跟同一条曲线一起退：它属于「躺着」那张图，掌心这边没有它。
const PALM_DELAY := 0.6
const PALM_FADE := 1.2

@onready var backdrop: Sprite2D = $"../Backdrop"
@onready var left_cell: ColorRect = $Panels/LeftCell
@onready var left_girl: Sprite2D = $Panels/LeftGirl
## 3.5 起叠在 left_girl 上面的那张「吃药之后」。两张同格同框，
## 换图靠它渐显、前一张渐隐，不靠 visible 开关硬切。
@onready var left_girl_after: Sprite2D = $Panels/LeftGirlAfter
@onready var left_bear: Sprite2D = $Panels/LeftBear
@onready var left_palm: Sprite2D = $Panels/LeftPalm
@onready var right_cell: ColorRect = $Panels/RightCell
@onready var right_drawers: Sprite2D = $Panels/RightDrawers
@onready var dim_block: Sprite2D = $Panels/DimBlock
@onready var right_shelf: Sprite2D = $Panels/RightShelf
@onready var right_night: Sprite2D = $Panels/RightNight
@onready var right_hand: Sprite2D = $Panels/RightHand
@onready var frame_split: Sprite2D = $FrameSplit
@onready var frame_tall: Sprite2D = $FrameTall
## 3.2–3.4 右格里那条「柜面 / 桌沿」横线：原来是画框自带的横隔条，
## 现在是单独一张手绘墨线（见 Stage3bAssets.TABLE_LINE）。
## z = 2：压在柜子(0)之上、相框(15)与妈妈的手(14)之下。
## 相框(15)必须压在妈妈的手(14)之上：手稿（345×347，摆在 y=10）的顶部本来就
## 越过右格上沿的墨线，3.3 手往上撤的那 24px 也会越到格外的黑纸上。
## 相框那张图在格线以外是**不透明**的深棕纸边（逐像素核过：手的整段 x 范围
## 860–1205，纸边至少盖到 y18），所以只要相框在手之上，越界的部分就被纸边
## 盖住、看不出穿模；格子以内相框是全透明的，手在格内的画面不受影响。
@onready var table_line: Sprite2D = $TableLine
@onready var bottle: Sprite2D = $Items/Bottle
## 瓶盖是景的一部分：3.3 柜面浮现时它就扣在瓶口上，点开（cap_off）之后淡化收掉。
## 放在交互件里画，就得等 3.4 解锁它才出现 —— 玩家会看见盖子「突然冒出来」。
@onready var bottle_cap: Sprite2D = $Items/BottleCap
@onready var candy: Sprite2D = $Items/Candy
@onready var lamp: Sprite2D = $Items/Lamp
@onready var musicbox: Sprite2D = $Items/Musicbox
## 3.6 的发条钥匙挂在 WIND 交互件里，由景决定它「什么时候已经在盒子上」。
## appear_on_unlock 已关掉，所以 unlock() 不会把它重新淡入一遍。
@onready var wind_beat: SleepBeat = $"../Interacts/Wind"
## 3.4 的糖与药片。药片进掌心后一直留在画面上，跟着 3.5 的模糊 / 涨白一起淡出；
## 到满白换画面那一帧由景整件收掉（见 _swap_after_pill）。
@onready var medicine_beat: SleepBeat = $"../Interacts/Medicine"
## 3.7 下拉关灯之后，盖在画面上的那根拉绳也要跟着换贴图（交互件自己带的那张）
@onready var lamp_beat: SleepBeat = $"../Interacts/LampSwitch"
@onready var towel_face: Sprite2D = $Items/TowelFace
## 3.1 天花板灯：一块暗色板 + 板上的白灯晕，一起淡入淡出
@onready var lamp_fixture: Node2D = $LampFixture
@onready var lamp_board: Sprite2D = $LampFixture/Board
@onready var lamp_glow: Sprite2D = $LampFixture/Glow
@onready var warm_glow: Sprite2D = $WarmGlow
@onready var dim: ColorRect = $Dim
@onready var black: ColorRect = $Black
## 3.3 / 3.5 的「整体变白」过渡：比黑场再高一层，盖住两格与气泡
@onready var white: ColorRect = $White
@onready var blur_layer: CanvasLayer = $Blur
@onready var blur_rect: ColorRect = $Blur/Rect

@onready var bubble_31: SleepBubble = $Bubbles/Bubble31
@onready var bubble_33: SleepBubble = $Bubbles/Bubble33
@onready var bubble_34: SleepBubble = $Bubbles/Bubble34
@onready var bubble_35: SleepBubble = $Bubbles/Bubble35
@onready var bubble_38: SleepBubble = $Bubbles/Bubble38

var _blur_mat: ShaderMaterial = null
var _busy: bool = false
## 彩蛋的等待用「代号」作废：把「睡吧」拖进去（word_fill_done）、收尾沉黑
## （_beat_end）都 +1 —— 正在 await 的那一段醒来一看代号变了就自己退场，
## 不会在结局页上凭空冒出一句问话。
var _egg_gen: int = 0
## 演过一次就不再演：之后即使在这只气泡前再停 50 秒，也不会第二次改字。
var _egg_shown: bool = false
## 「妈妈还是舍不得你呀。」已经挂上、正等玩家点一下屏幕换回去。
## 换字不等秒数，只认这一下点击（见 _input / _egg_revert）。
var _egg_waiting_click: bool = false


func _ready() -> void:
	backdrop.texture = Stage3bAssets.tex(Stage3bAssets.BLACK)
	frame_split.texture = Stage3bAssets.tex(Stage3bAssets.FRAME_SPLIT)
	frame_tall.texture = Stage3bAssets.tex(Stage3bAssets.FRAME_TALL)
	table_line.texture = Stage3bAssets.tex(Stage3bAssets.TABLE_LINE)
	left_girl.texture = Stage3bAssets.tex(Stage3bAssets.LEFT_GIRL)
	left_girl_after.texture = Stage3bAssets.tex(Stage3bAssets.LEFT_GIRL_AFTER)
	left_bear.texture = Stage3bAssets.tex(Stage3bAssets.LEFT_BEAR)
	left_palm.texture = Stage3bAssets.tex(Stage3bAssets.LEFT_PALM)
	right_hand.texture = Stage3bAssets.tex(Stage3bAssets.RIGHT_HAND)
	right_shelf.texture = Stage3bAssets.tex(Stage3bAssets.RIGHT_SHELF)
	right_drawers.texture = Stage3bAssets.tex(Stage3bAssets.RIGHT_DRAWERS)
	right_night.texture = Stage3bAssets.tex(Stage3bAssets.RIGHT_NIGHT)
	dim_block.texture = Stage3bAssets.tex(Stage3bAssets.DIM_BLOCK)
	lamp_board.texture = Stage3bAssets.tex(Stage3bAssets.LAMP_BOARD)
	lamp_glow.texture = Stage3bAssets.tex(Stage3bAssets.LAMP_GLOW)
	warm_glow.texture = Stage3bAssets.tex(Stage3bAssets.WARM_GLOW)
	bottle.texture = Stage3bAssets.tex(Stage3bAssets.BOTTLE)
	bottle_cap.texture = Stage3bAssets.tex(Stage3bAssets.CAP)
	candy.texture = Stage3bAssets.tex(Stage3bAssets.CANDY)
	lamp.texture = Stage3bAssets.tex(Stage3bAssets.LAMP)
	# 八音盒不走 Stage3Assets：提示词要求复用的是**第一关八音盒关卡**那只盒子，
	# 贴图在场景里直接贴（Musicbox / Musicbox/Lid），这里不再按 id 去 load。
	towel_face.texture = Stage3bAssets.tex(Stage3bAssets.TOWEL_FACE)

	_blur_mat = blur_rect.material as ShaderMaterial
	_set_blur(0.0)
	blur_layer.visible = false

	# 3.1 与 3.8 共用同一只白气泡（624×250，s3b_bubble_38）：这一关的「对话框」
	# 只认这一种形状。3.1 摆在右下角 (904,547)，3.8 摆在下方 (650,558)。
	bubble_31.set_skin(Stage3bAssets.tex(Stage3bAssets.BUBBLE_38))
	# 3.1 的黑场里这只气泡调低存在感（见 BUBBLE31_PEAK）；say/hold_open 淡入
	# 自然落到新的峰值，字跟着 modulate.a 一起透。
	bubble_31.set_soft_look(BUBBLE31_PEAK, Color.WHITE)
	bubble_33.set_skin(Stage3bAssets.tex(Stage3bAssets.BUBBLE_33))
	# 3.4「妈妈说话」那只墨线框（513×196）：场景里摆 scale 0.9（2026-11-18 由 0.75 放大，
	# 按玩家标注把可见框放到约 462×176，横向基本填满右格上方那道标注区）。
	# 尺寸只在场景（level_memory_08_sleep_v2.tscn 的 Bubble34）里改，这里只说明一件事：
	# 放大后这只框会压住药瓶上半截，所以把这张素材内里的白从 alpha 240 抬到了 255
	#（同 tools/import_stage3_art.py 的 _solid_bubble，只是这次直接落在素材里）——
	# 否则瓶盖 / 瓶身会从框里透出一层灰影，看着像纸面脏了。
	bubble_34.set_skin(Stage3bAssets.tex(Stage3bAssets.BUBBLE_34))
	# 3.5 那只大对话框用扁版（583×222）：同一张图抽掉中间一段空白，描边与四角不变。
	# 原稿 583×342 摆在右格里占掉大半格高，3.6 要露出来的柜面被压得太紧。
	bubble_35.set_skin(Stage3bAssets.tex(Stage3bAssets.BUBBLE_35_FLAT))
	bubble_38.set_skin(Stage3bAssets.tex(Stage3bAssets.BUBBLE_38))

	_reset_look()
	# 【2026-11-18】按存档把景摆到位，**两条进场路径都要走**：
	#   · 读档（restore_snapshot）→ game_restored → _on_restored()
	#   · 「继续游戏」/ 关间推进（start_game）→ 只 _begin_intro()，不发 game_restored
	# 以前这段只挂在 _on_restored 上，于是「继续游戏」回到这一关时，景停在
	# _reset_look() 的 3.1 初值：妈妈的手一直举着（alpha 1），柜面 / 药瓶 / 夜景
	# 全是空的，而交互已经解锁到 3.4 / 3.8 —— 屏幕上多出一只不该在的手。
	# 这里在 _ready 里无条件跑一遍（标记全空时是空操作，不影响从头开演）。
	_apply_save_look()
	play_intro.call_deferred()
	LevelDirector.interact_completed.connect(_on_completed)
	LevelDirector.game_restored.connect(_on_restored)
	for node in get_parent().get_node("Interacts").get_children():
		var beat := node as SleepBeat
		if beat == null:
			continue
		if not beat.stage_cue.is_connected(_on_cue):
			beat.stage_cue.connect(_on_cue)
		# 3.5 的字块每点中一张都要立刻回显（见 _on_word_placed）
		if not beat.word_placed.is_connected(_on_word_placed):
			beat.word_placed.connect(_on_word_placed)


# ---------------------------------------------------------------- 3.1 开场

## 黑场里先把左上角那盏灯亮起来（到 LAMP_DIM 就停），然后把灯交给玩家：
## 玩家点一下灯，灯才全亮、右下角那只白对话框才说话（见 _beat_31）。
## 这里不再自己往下演 —— 3.1 的节奏从此由玩家的那一下决定。
func play_intro() -> void:
	if GameGlobal.is_interact_done(LIGHT) or GameGlobal.is_interact_done(TOWEL):
		black.visible = false
		lamp_fixture.modulate.a = 0.0
		# 读档停在点灯之后 / 更后面：3.1 早就过去了，音乐直接起
		_start_music()
		return
	await _wait(0.7)
	var tw := create_tween()
	tw.tween_property(lamp_fixture, "modulate:a", LAMP_DIM, 1.4) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw.finished
	# 灯已经亮到能看见、提示语也跟得上来了，这时才把「可以点了」放给 LevelDirector。
	# 提前放会让提示语和光标在还黑着的画面上淡入（intro_ready_delay 只是兜底值）。
	LevelDirector.release_intro_now()


## 3.1 点灯之后：灯全亮（0.3）→ 右下角那只白对话框依次说两句 → 黑场化开、两格亮起。
## 对话框读完自己淡出（SleepBubble.say 的 hold），不需要玩家再点一下；
## 关掉它的同时黑场开始化开，3.2 的画面就是这么接上的。
func _beat_31() -> void:
	if _busy:
		return
	_busy = true
	var tw := create_tween()
	tw.tween_property(lamp_fixture, "modulate:a", 1.0, 0.35) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw.finished
	await bubble_31.say("“My head's so hot… and my whole body feels heavy…”", 2.4)
	await bubble_31.say("“Mommy said… if I go to sleep, I'll feel better…”", 2.6)
	await _wait(0.4)
	# 3.2 就从这一下开始：黑场化开的同时音乐淡进来，两格亮起时它已经在了
	_start_music()
	var tw2 := create_tween().set_parallel(true)
	tw2.tween_property(black, "color:a", 0.0, 1.6) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw2.tween_property(lamp_fixture, "modulate:a", 0.0, 1.2)
	tw2.chain().tween_callback(func() -> void: black.visible = false)
	_busy = false


## 3.2 起音乐：主界面那条 StillCalm 的**钢琴版**，电平取菜单那一档
## （两版按同一 RMS 归一过，所以关掉的那一下不必另调）。3.1 里没有音轨在跑，
## 这里响的是曲子的第一个音 —— 不是接在一条静音音轨跑掉的播放位置上从中间开口。
##
## 这一版一路循环到发条拧满为止：sleep_beat 在「完全拧完音乐盒」的那一拍
## 调 AudioDirector.swap_music_at()，从此刻的播放位置换成八音盒版 ——
## 同一个位置、同一个音高、同一个电平，换的只是乐器。3.6 → 3.7 那一刀
## 因此才说得通：音乐盒真的转起来了，旋律才变成盒子在响。
##
## 读档停在 3.7 / 3.8（WIND 已完成）时不走上面那条：那会儿盒子早就转起来了，
## 直接起八音盒版，不能倒回去让钢琴版陪一段夜景。两版同一个电平，
## 所以这一支只是换路径，不必另调 dB。
func _start_music() -> void:
	var path := AudioDirector.STAGE3_PIANO_PATH
	if GameGlobal.is_interact_done(WIND):
		path = AudioDirector.MENU_MUSIC_PATH
	AudioDirector.play_music(path, AudioDirector.MENU_MUSIC_DB, MUSIC_FADE)


# ---------------------------------------------------------------- 交互件喊话

func _on_cue(cue: StringName) -> void:
	match cue:
		&"towel_placed":
			# 交互件已经把手里的卷毛巾当场收掉了：额头上这块**立刻**浮起来，
			# 不再等 3.3 的 0.5s 交叉淡入 —— 那半秒里卷的和铺的会叠在一起。
			# （3.3 开头那次 a→1.0 的淡入照旧跑着，只是落到已满的 alpha 上。）
			var tw := create_tween()
			tw.tween_property(towel_face, "modulate:a", 1.0, 0.22)
		&"words_complete":
			# 三张集齐：**不再换成 strings.json 里那句固定文案**。
			# 以前这一拍换成「“宝宝不怕，妈妈在。”」——语序（宝宝不怕 vs 宝宝，不怕）
			# 和标点（加引号、补句号）都跟上一拍逐字拼出来的那句不一样，字刚停稳
			# 整句就跳一下。现在沿用拼接结果：同一个 _join_words 拼同一个句子，
			# 字号、气泡、位置都没动，这一拍只负责把气泡按住（见 SleepBubble.hold_text）。
			await bubble_35.hold_text(_join_words(_words_said))
		&"medicine_open":
			# 药这件交互自己带了一颗可拖的糖；景里摆的那颗让位，不然同一处两颗
			candy.modulate.a = 0.0
		&"cap_off":
			# 玩家点了一下瓶盖：不进特写了，柜面上那只红瓶盖原地淡化消失
			# （差分替换）。用时与 sleep_beat.CAP_FADE_TIME 同值 ——
			# 交互件等这半秒走完才让药片从瓶口弹出来。
			var tw := create_tween()
			tw.tween_property(bottle_cap, "modulate:a", 0.0, 0.5)
		&"wrong_candy":
			# 提示词 3.4：把糖拖过去的对话框在柜子侧上方
			bubble_34.say("“Medicine first, sweetheart. Then Mommy'll give you some candy.”", 2.8)
		&"word_fill_open":
			# 3.8 进选择框时把这只气泡压淡一点（3.7 发条那句还在原亮度）。
			# set_soft_look 只改 rgb 与峰值 alpha，不改字号 / 位置 / padding。
			bubble_38.set_soft_look(BUBBLE38_PEAK, BUBBLE38_TINT)
			await bubble_38.hold_open(BUBBLE38_KEY)
			# 「宝宝啊，____。」挂好、选择权交回玩家的这一刻开始计彩蛋的 50 秒。
			# 还没选「醒来」时 _arm_egg 自己会跳过（见 SleepBeat.is_after_wake），
			# 读档回到「只剩睡吧」这一刻走的也是这里 —— 两条路都等得到。
			_arm_egg()
		&"word_wake":
			# 策划书 6：选「醒来」才播这五句（3.7 那句已在 _beat_37 播过）。
			# 念完把选择框重新挂上，交给交互件收掉「醒来」卡、放玩家再选「睡吧」。
			for key in [
				"Baby... wake up.",
				"Mama... what's wrong?",
				"......",
				"Stay with Mama a while before you sleep...",
				"Mama... can't bear to let you go.",
			]:
				await bubble_38.say(key, 2.2)
				if not is_inside_tree():
					return
			await bubble_38.hold_open(BUBBLE38_KEY)
			var sleep_beat := get_node_or_null("../Interacts/Sleep")
			if sleep_beat != null:
				sleep_beat.call("resume_after_wake")
		&"word_fill_done":
			# 玩家真的把「睡吧」拖进去了：彩蛋的等待当场作废（哪怕正在演那两秒，
			# 下面这句也会把字盖成定稿的「宝宝啊，睡吧。」）
			_egg_cancel()
			bubble_38.set_line("“Baby, sleep now.”")
		_:
			pass


## 3.5 三张字块的 Loc key，按**句子里**的顺序排（不是点击顺序）：
## 「宝宝」和「不怕」是同一个短语（中文里中间不隔逗号），所以必须知道
## 这两个词谁是谁 —— 见 _word_gap。
const WORD_KEYS := ["Baby", "don't be scared", "Mama's here"]


## 3.5 字块：已经落进对话框的字（存 Loc key，字面仍由 strings.json 给）
var _words_said: Array[String] = []


## 每点中一张字块，框里立刻多这一个字 —— 不等三张集齐才一起冒出来。
## 每次都从头拼（不是往 label 后面追加），所以不会重复、也不会缺字；
## 同一张纸片飞不进来第二次（交互件有 done 旗），这里再用 has() 挡一道，双保险。
##
## 显示顺序**按句子里的自然顺序**，不按点击先后：先点「妈妈在」再点「不怕」，
## 框里是「不怕，妈妈在」而不是读不通的「妈妈在，不怕」；集齐那一拍也就没有
## 一处要重排（words_complete 沿用的就是这里拼好的那句）。
func _on_word_placed(word_key: String, _placed: int) -> void:
	if not _words_said.has(word_key):
		_words_said.append(word_key)
		_words_said.sort_custom(_word_before)
	bubble_35.set_text(_join_words(_words_said))


func _word_before(a: String, b: String) -> bool:
	return WORD_KEYS.find(a) < WORD_KEYS.find(b)


## 把已经落进来的词拼成一句。**连接符取决于相邻两个词是谁**，不是一律加逗号：
## 「宝宝 / 不怕」中间什么都不加（中文），英文那边加一个空格；
## 其余的缝（「不怕」→「妈妈在」）才用逗号 —— 中文全角、英文半角加空格。
## 只跟词的身份有关，跟点击先后无关，所以同一句话不管怎么点都拼成一样的标点。
func _join_words(keys: Array[String]) -> String:
	var out := ""
	for i in keys.size():
		if i > 0:
			out += _word_gap(String(keys[i - 1]), String(keys[i]))
		out += Loc.t(String(keys[i]))
	return out


## 两个相邻词之间垫什么。
##   · 同一个短语（宝宝 + 不怕 / Baby + don't be scared）：中文连写，英文只留空格；
##   · 短语之间：中文全角逗号，英文「逗号 + 空格」。
func _word_gap(a: String, b: String) -> String:
	if _same_phrase(a, b):
		return "" if Loc.language() == "zh" else " "
	return "，" if Loc.language() == "zh" else ", "


## 「宝宝」与「不怕」：句子里的第一、二张纸片，属于同一个短语。
## 正反都算 —— 点乱了也不会出现「不怕宝宝」贴成一片。
func _same_phrase(a: String, b: String) -> bool:
	return (a == WORD_KEYS[0] and b == WORD_KEYS[1]) \
			or (a == WORD_KEYS[1] and b == WORD_KEYS[0])


# ---------------------------------------------------------------- 段落推进

func _on_completed(interact_id: StringName, _variant: StringName) -> void:
	match interact_id:
		LIGHT:
			_beat_31()
		TOWEL:
			_beat_33()
		MEDICINE:
			_beat_35()
		WORDS:
			_beat_36()
		WIND:
			_beat_37()
		LAMP:
			# 台灯拉绳**向下拽够并松手**之后才轮到这里；点一下不会走到这儿
			_beat_37_lamp_off()
		SLEEP:
			_beat_end()
		_:
			pass


## 3.3：手撤走 → 柜面与药瓶/糖浮现（左格同时渐变到掌心），棕区里一句台词
func _beat_33() -> void:
	if _busy:
		return
	_busy = true
	await _wait(0.2)
	# 交互件把毛巾吸附到额头之后自己淡出，这里接过来 —— 药瓶露头之前，
	# 额头上得先有那块毛巾，不然「敷上去」那一下会缺一拍。
	var tf := create_tween()
	tf.tween_property(towel_face, "modulate:a", 1.0, 0.5)
	await _wait(0.3)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(right_hand, "modulate:a", 0.0, 1.2)
	tw.tween_property(right_hand, "position:y", right_hand.position.y - 24.0, 1.4) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(right_shelf, "modulate:a", 1.0, 1.0).set_delay(0.5)
	tw.tween_property(bottle, "modulate:a", 1.0, 0.9).set_delay(0.8)
	tw.tween_property(bottle_cap, "modulate:a", 1.0, 0.9).set_delay(0.8)
	tw.tween_property(candy, "modulate:a", 1.0, 0.9).set_delay(1.0)
	# 左格**不等台词**：药瓶一露头就搭上同一条时间线，1.2s 从「躺着」化到
	# 摊开的掌心（掌心压在糖糖之上，淡化时是一层正常的溶像，不是硬切）。
	# 额头那块毛巾跟着同一条曲线退掉 —— 它画在躺着那张图上。
	left_palm.visible = true
	left_palm.modulate.a = 0.0
	tw.tween_property(left_palm, "modulate:a", 1.0, PALM_FADE) \
			.set_delay(PALM_DELAY).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(left_girl, "modulate:a", 0.0, PALM_FADE) \
			.set_delay(PALM_DELAY).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(towel_face, "modulate:a", 0.0, PALM_FADE) \
			.set_delay(PALM_DELAY).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _wait(2.0)
	# 妈妈要在右下角说这句了：**只为这一句**把右格下半压成棕色（抽屉整块沉进去，
	# 白气泡压在上面才读得清）。棕色块的顶边 y=358 正好接在柜面（RightShelf）下沿，
	# 褪色 / 显色时都看不出接缝。3.2 与 3.4 都不压。
	var tw2 := create_tween()
	tw2.tween_property(dim_block, "modulate:a", 1.0, 1.0) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await _wait(0.8)
	await bubble_33.hold_open(
			"“Come on, be a good girl and take your medicine. It'll help you get better. Then Mommy'll give you some candy.”")
	await _wait(2.6)
	# 3.4 只收右格：棕色跟这句台词**同一拍**退干净（同一时长、同一曲线），
	# 抽屉在气泡化尽的那一帧就回到画面上 —— 不再有「气泡没了棕色还挂着」的半拍。
	# 柜面上的药瓶与糖**不**在这里退 —— 3.4 还要用它们（瓶盖拧开、糖可以拖），
	# 糖交给交互件接手时再收（见 _on_cue 的 medicine_open），瓶子留到 3.5 才收。
	# 左格早在这句开口之前就化到掌心了（见上面 PALM_FADE），这里只是把状态钉死，
	# 不会再有一下跳变 —— 原来那句「气泡没了再硬切」的观感整个撤掉。
	var handoff := bubble_33.fade_out
	var tw3 := create_tween()
	tw3.tween_property(dim_block, "modulate:a", 0.0, handoff) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var bubble_out := bubble_33.start_release()
	_swap_to_palm()
	await bubble_out.finished
	# 聊天框消失 == 3.4 开场：同帧解锁、高亮给满、瓶盖立即可点。
	# settle 只兜底，正常流程不再靠一个猜出来的秒数交棒。
	LevelDirector.release_settle_now()
	_busy = false


## 3.3 → 3.4：左格的「躺着 → 掌心」在 3.3 的药瓶那一拍就渐变完了（见 PALM_FADE），
## 这里只把终点状态钉死：3.4 的第一帧、以及读档 / 演出被打断时都落在这套值上。
func _swap_to_palm() -> void:
	towel_face.modulate.a = 0.0
	left_palm.visible = true
	left_palm.modulate.a = 1.0
	left_girl.visible = false
	left_girl.modulate.a = 0.0


## 白场：淡到全白 → 在全白里换好画面 → 再淡回来。
## 换画面那一拍必须整个藏在不透明的白里，否则会看到两张图交叉淡入。
##
## 整条做成**一条** tween 并同步返回，调用方可以拿它和别的收尾动画（3.3 那只
## 气泡的淡出）并排跑、同一拍结束；以前是两个 await 串着走，白闪的 1.05 秒
## 全落在「气泡已经没了」之后，成了看得见的一段空等。
func _flash_white(in_dur: float, swap: Callable, out_dur: float) -> Tween:
	white.visible = true
	white.color = Color(1, 1, 1, 0)
	var tw := create_tween()
	tw.tween_property(white, "color:a", 1.0, in_dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if swap.is_valid():
			swap.call())
	tw.tween_property(white, "color:a", 0.0, out_dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void: white.visible = false)
	return tw


## 3.5：先把整屏糊掉 → 在模糊里整幅涨亮 → 满白的那一帧上换画面 → 光退 → 大对话框。
##
## 换画面**不做**交叉淡入淡出：两张立绘半透明叠着的那几帧，画面里会同时挂着
## 两个人的轮廓（旧的脸、新的脸各一半），比硬切还乱。
## 现在换图整个发生在满白的一帧里 —— 亮到看不见切点，所以是「无缝」；
## 右格的柜面 / 药瓶 / 抽屉、相框的分格版 → 整格版也走同一帧，
## 左边和右边是被同一层光一起换掉的，不会一边在化、一边已经跳过去。
##
## 3.4 掌心里那颗药片也在这条过场里：它属于世界层、又在 White(66) 之下，
## 所以和两格背景吃的是同一层模糊与同一层涨白，淡出时机 / 观感完全一致。
## 交互件不会自己先化掉（SleepBeat._retire 对 MEDICINE 不走基类退场），
## 直到满白换画面那一帧才由 _swap_after_pill() 整件收掉 —— 淡出结束，切换完成。
func _beat_35() -> void:
	if _busy:
		return
	_busy = true
	# 1) 视线先糊：模糊铺满整幅（左右两格一起糊），后面的亮才不像「突然闪一下」。
	blur_layer.visible = true
	_set_blur(0.0)
	var bt := create_tween()
	bt.tween_method(_set_blur, 0.0, 1.0, BLUR_IN)
	await bt.finished
	# 2) 模糊里涨亮 → 满白时换画面（左右两格同一帧）→ 光退
	await _bloom_white(_swap_after_pill)
	# 3) 光退干净时画面已经是新的一版；视线慢慢清回来，同时把大对话框浮上来。
	#    模糊从 1.0 一路收到 0，不在结尾硬关层（收尾那一下硬关会「啪」地清楚一档）。
	var tw := create_tween().set_parallel(true)
	tw.tween_method(_set_blur, 1.0, 0.0, BLUR_OUT)
	tw.tween_property(bubble_35, "modulate:a", 1.0, 0.8).set_delay(0.3)
	await _wait(BLUR_OUT)
	blur_layer.visible = false
	_set_blur(0.0)
	_busy = false


## 3.5 的「涨亮」：整幅亮起来 → **在最亮的一帧上换好画面** → 光退。
## 换哪一版由 swap 决定（这一关只传 _swap_after_pill），所以左右两格永远是
## 同一帧换的 —— 不存在「左边先化完、右边还在跳」这种不同步。
func _bloom_white(swap: Callable) -> void:
	white.visible = true
	white.color = BLOOM_TINT
	var tw := create_tween()
	tw.tween_property(white, "color:a", 1.0, BLOOM_IN) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tw.finished
	# 满白：这一帧之前是旧版，这一帧之后是吃药之后那版。切点在白里，看不见。
	if swap.is_valid():
		swap.call()
	await _wait(BLOOM_HOLD)
	var tw2 := create_tween()
	tw2.tween_property(white, "color:a", 0.0, BLOOM_OUT) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw2.finished
	white.visible = false


## 3.5 换的那一版（整屏在满白里叫它，所以全部是硬赋值）：
##   左格：掌心 → 「吃药之后」那张（原尺寸叠在 LeftGirl 的位置上）
##   右格：柜面 / 药瓶 / 瓶盖 / 糖 全收，只剩抽屉
##   相框：分格版 → 整格版
func _swap_after_pill() -> void:
	left_palm.visible = false
	left_girl.visible = false
	left_girl.modulate = Color.WHITE
	left_girl_after.visible = true
	left_girl_after.modulate = PALE_GIRL
	right_shelf.visible = false
	right_drawers.visible = true
	# 3.3 那句台词用过的棕色块：正常情况下 3.4 开场就随气泡化尽了，
	# 这里再整件收一次，读档 / 演出被打断时也不会留一块棕在抽屉上。
	dim_block.visible = false
	bottle.modulate.a = 0.0
	bottle_cap.modulate.a = 0.0
	candy.modulate.a = 0.0
	# 本关全程是同一张只有中缝的相框（FrameTall），3.2–3.4 与这里一模一样：
	# 这两行留着只是把「横档版永不出现」这件事写死，换画面那一帧不会有框在跳。
	frame_split.visible = false
	frame_tall.visible = true
	# 整格版没有「柜面横线」这条分界，横线跟着分格框一起收
	table_line.visible = false
	# 3.4 那颗药片（连同柜面上的糖）一路留到这一帧：它在掌心里定着不动，
	# 刚刚和两格背景一起被模糊、被涨白盖住。满白＝淡出结束＝换画面的切点，
	# 这时整件收掉，玩家看不到任何「药片单独消失」的一帧，切换也在这里完成。
	if medicine_beat != null:
		medicine_beat.hide_now()


## 3.6：大对话框收掉，柜面上的台灯与八音盒露出来，发条**一上来就插在盒子上**。
## 先给那句台词一点余量再收 —— 字块集齐时对话框才刚浮现，立刻收会来不及读。
## 台灯 / 八音盒 / 发条与 3.7 夜景里的那三样共用同一套屏幕坐标（见
## docs/第一周目第三关_睡吧_框内对齐记录.md），切换那一帧不会有位置残影。
func _beat_36() -> void:
	await bubble_35.release(0.9)
	if wind_beat != null:
		wind_beat.visible = true
		wind_beat.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(lamp, "modulate:a", 1.0, 1.0)
	tw.tween_property(musicbox, "modulate:a", 1.0, 1.0).set_delay(0.25)
	if wind_beat != null:
		tw.tween_property(wind_beat, "modulate:a", 1.0, 1.0).set_delay(0.25)


## 3.7：上完发条，左格换成另一张（身边多了一只泰迪熊），右格整幅换成暖色夜景，
## 屋子压暗 —— 这次的暗与灯都是美术画在贴图里的，代码只补一层很淡的压暗与光晕。
##
## 3.6 的日间柜面与 3.7 的夜色是两张整幅贴图，柜子的位置也略有出入 ——
## 直接切会「啪」地跳一下（还顺带看见发条钥匙凭空消失）。这里先用一下短促的压暗
## 盖住这一刀，再慢慢退回 DIM_37：读起来像灯灭了一下、屋子就黑了。
func _beat_37() -> void:
	# 先压到几乎全黑（比 DIM_37 深得多），换完画面再退回来
	var tw0 := create_tween()
	tw0.tween_property(dim, "color:a", 0.82, 0.22) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tw0.finished
	left_girl.visible = false
	left_girl_after.visible = false
	left_bear.visible = true
	# 右格这一整幅里已经有灯、八音盒和柜面，把零件收掉，避免两套叠在一起。
	# 发条钥匙也是：夜景画稿里本来就画着那把钥匙，交互件那只必须在这一帧
	# 当场关掉（hide_now），不能留着 hide_on_complete 的 0.6s + 1.4s 淡出 ——
	# 那段淡出全落在夜景里，看上去就是「上完发条还残留一根摇杆」在慢慢化。
	right_drawers.visible = false
	right_shelf.visible = false
	bottle.visible = false
	bottle_cap.visible = false
	candy.visible = false
	lamp.visible = false
	musicbox.visible = false
	if wind_beat != null:
		wind_beat.hide_now()
	right_night.visible = true
	var tw := create_tween().set_parallel(true)
	tw.tween_property(dim, "color:a", DIM_37, 2.2) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(warm_glow, "modulate:a", WARM_37, 1.9)
	# 3.7：台灯亮起来之后妈妈那一句（清单 3.7）。夜景上纯白气泡太跳，
	# 播之前先把峰值透明度压低（BUBBLE37_PEAK）：淡入只到 0.8，气泡与字
	# 一起透出底下的夜景。3.8 的 word_wake 分支会再用 BUBBLE38 的值重设。
	bubble_38.set_soft_look(BUBBLE37_PEAK, Color.WHITE)
	await bubble_38.say("All right. Medicine's done. Now get some good sleep.", 2.4)


## 3.7 关灯：只有「按住拉绳向下拽够再松手」才会走到这里，点击 / 轻触不进这一拍。
##
## 两张关灯稿由 tools/gen_stage3b_lamp_off.py 对齐到开灯稿的原画布：
## 尺寸、逐像素 alpha、原点坐标全部一致，只有 RGB 里的灯光被拿掉。
## 所以这里**只换 texture**，不改 position / scale / centered / z，也不动相机、相框
## 或任何补间 —— 比例、尺寸、位置一丝不变，不会有裁切、缩放、偏移或接缝。
## 整屏「统一再暗一点」由 Dim 这层世界滤镜与 WarmGlow 淡出完成：它们都在 z 50/51，
## 而气泡(70) 与 3.8 的「醒来 / 睡吧」白字(81) 在更上层，亮度与层级原样保留。
func _beat_37_lamp_off() -> void:
	_set_night_art(true)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(warm_glow, "modulate:a", 0.0, OFF_FADE) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(dim, "color:a", DIM_37_OFF, OFF_FADE + 0.1) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# 3.8：拉完台灯直接把选择框交给玩家（「醒来 / 睡吧」两张白字）。
	# 那五句不再是进场必播 —— 按策划书 6，只有玩家选「醒来」才念（见 _on_cue）。
	# 台灯交互的 settle 只是读档兜底，这里主动放行。
	LevelDirector.release_settle_now()


## 开灯 / 关灯两版左右格与拉绳一起换，保证底图和盖在上面的绳永远同源。
func _set_night_art(off: bool) -> void:
	left_bear.texture = Stage3bAssets.tex(
			Stage3bAssets.LEFT_BEAR_OFF if off else Stage3bAssets.LEFT_BEAR)
	right_night.texture = Stage3bAssets.tex(
			Stage3bAssets.RIGHT_NIGHT_OFF if off else Stage3bAssets.RIGHT_NIGHT)
	if lamp_beat != null:
		lamp_beat.set_lamp_off(off)


## 收尾：填完「睡吧」之后整屏沉下去。
## 「家属，节哀吧」不写在这里 —— 那句由结局页承载，这一关只把画面交给黑。
##
## 3.8 的对话框气泡在 z=70，压在黑场(z=60)之上：以前这里只沉黑场、不收气泡，
## 于是黑到全屏之后那只白气泡还亮亮地浮着（截图核对看到的就是这个）。现在
## 气泡和黑场挂同一条 tween、同一时长与曲线，两者同一拍化尽。
const END_FADE := 1.7


func _beat_end() -> void:
	# 结局已经开始：彩蛋若还在等 / 正在演那两秒，一律作废，字交给收尾的黑色带走
	_egg_cancel()
	black.visible = true
	var tw := create_tween().set_parallel(true)
	tw.tween_property(black, "color:a", 1.0, END_FADE) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	bubble_38.release_with(tw, END_FADE)


# ---------------------------------------------------------------- 3.8 彩蛋

## 开等：只认「已经选过醒来」的那一刻（还没选就一秒都不等）。
##
## 计时的起点是「气泡重新挂上『宝宝啊，____。』、选择权刚交回玩家」——
## 也就是 word_wake 那五句念完、resume_after_wake 之后再发的那一次
## word_fill_open（见 _on_cue）。这 50 秒里玩家随时可以把「睡吧」拖进去，
## 那一下就会把这一段作废（word_fill_done / _beat_end → _egg_cancel）。
func _arm_egg() -> void:
	if _egg_shown:
		return
	var sleep_beat := get_node_or_null("../Interacts/Sleep") as SleepBeat
	if sleep_beat == null or not sleep_beat.is_after_wake():
		return
	_egg_gen += 1
	var gen := _egg_gen
	await get_tree().create_timer(EGG_WAIT, false).timeout
	# 等人这 50 秒里：已经填了「睡吧」/ 已经沉黑 / 已经离开这一关 —— 什么都不演
	if gen != _egg_gen or _egg_shown or not is_inside_tree():
		return
	if GameGlobal.is_interact_done(SLEEP):
		return
	_egg_shown = true
	# 换字是「当场」的：不淡入不淡出，气泡本身一直挂着、亮度位置都不动，
	# 读起来才像那句话本来就在那儿，只是刚刚被说出来。
	# 挂上之后**不自己收** —— 什么时候换回「宝宝啊，____。」由玩家的那一下点击定
	# （见 _input / _egg_revert）；中途把「睡吧」拖进去则由 _egg_cancel 作废。
	bubble_38.set_line(EGG_KEY)
	_egg_waiting_click = true


## 彩蛋这句只认「玩家点一下屏幕」：左键按下就换回空句。
##
## 走 _input 而不是 _unhandled_input —— 那一下常常正好落在「睡吧」上（按下即被
## 交互件接走、开始拖），等 unhandled 就永远等不到。这里只改字、不吞事件：
## 该拖的照拖，按在别处也照样算「点了一下」。
func _input(event: InputEvent) -> void:
	if not _egg_waiting_click:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_egg_revert()


## 把彩蛋那句换回「宝宝啊，____。」。已经被作废（填了「睡吧」/ 已沉黑）时
## 什么都不做，免得把定稿的「宝宝啊，睡吧。」再盖回空句。
func _egg_revert() -> void:
	if not _egg_waiting_click:
		return
	_egg_waiting_click = false
	bubble_38.set_line(BUBBLE38_KEY)


## 作废正在等 / 已经挂上的彩蛋（拖进「睡吧」、收尾沉黑都走这里）
func _egg_cancel() -> void:
	_egg_gen += 1
	# 已经挂着的那一句也不再等点击：马上要被定稿句盖掉、或跟着黑场一起化掉
	_egg_waiting_click = false


# ---------------------------------------------------------------- 读档

func _on_restored(_level_key: StringName) -> void:
	_apply_save_look()


## 把景摆成「存档进度对应的那一步」。只认 GameGlobal 里的完成标记，不碰交互内部步数。
## 调用点有两个（见 _ready 里的注释）：_ready（继续游戏 / 关间推进）与 _on_restored（读档）。
## 标记全空时 = 从头开演，这里什么都不该改（3.1 的黑场与灯由 play_intro 负责）。
func _apply_save_look() -> void:
	if GameGlobal.is_interact_done(TOWEL):
		black.visible = false
		right_hand.modulate.a = 0.0
		# 手收走之后紧接着就是 3.3 的收尾 / 3.4 的画面：左格已经是摊开的掌心，
		# 额头上那块毛巾收掉。少了这几行，重进 3.4 会看见糖糖还躺着、掌心却没出现。
		# 两个 alpha 一起写死：3.3 里左格是渐变过去的，存档可能停在淡化半截上。
		towel_face.modulate.a = 0.0
		left_palm.visible = true
		left_palm.modulate.a = 1.0
		left_girl.visible = false
		left_girl.modulate.a = 0.0
		# 3.4 的右格下半是抽屉，不再是妈妈的台词底下那块棕 —— 棕色只活在
		# 3.3 那一句的时长里，重进 3.4 必须把它收干净（不然抽屉被整块盖住）。
		dim_block.modulate.a = 0.0
		right_shelf.modulate.a = 1.0
		# 3.3 的画面：柜面浮现出药瓶、瓶盖与糖
		bottle.modulate.a = 1.0
		bottle_cap.modulate.a = 1.0
		candy.modulate.a = 1.0
	if GameGlobal.is_interact_done(MEDICINE):
		# 3.5 之后这些都不在画上了，左格是「吃药之后」那张
		right_shelf.visible = false
		bottle.modulate.a = 0.0
		bottle_cap.modulate.a = 0.0
		candy.modulate.a = 0.0
		left_palm.visible = false
		# 右下角的棕色块只盖到 3.4 结束，读档停在 3.5+ 时整块收掉
		dim_block.visible = false
		# 读档回来直接摆成溶解完的样子（不重播那 1 秒的过渡）
		left_girl.visible = false
		left_girl.modulate = Color.WHITE
		left_girl_after.visible = true
		left_girl_after.modulate = PALE_GIRL
		frame_split.visible = false
		frame_tall.visible = true
		table_line.visible = false
	else:
		# 读档回到 3.4 之前：这一件必须还是可见的。满白那一帧 hide_now() 会把
		# 整件的 alpha 写成 0，沿用同一份实例时糖会隐身在柜面上。
		if medicine_beat != null:
			medicine_beat.visible = true
			medicine_beat.modulate.a = 1.0
	if GameGlobal.is_interact_done(WORDS):
		lamp.modulate.a = 1.0
		musicbox.modulate.a = 1.0
		# 读档停在 3.6：发条已经插在盒子上（WIND 做完之后才由 3.7 收掉）
		if not GameGlobal.is_interact_done(WIND) and wind_beat != null:
			wind_beat.visible = true
			wind_beat.modulate.a = 1.0
	if GameGlobal.is_interact_done(WIND):
		dim.color = Color(0, 0, 0, DIM_37)
		warm_glow.modulate.a = WARM_37
		left_girl.visible = false
		left_girl_after.visible = false
		left_bear.visible = true
		right_drawers.visible = false
		right_shelf.visible = false
		bottle.visible = false
		bottle_cap.visible = false
		candy.visible = false
		lamp.visible = false
		musicbox.visible = false
		right_night.visible = true
	if GameGlobal.is_interact_done(LAMP):
		# 读档停在关灯之后：三张关灯贴图 + 整屏那点压暗一起补回来，
		# 不重播下拉，也不重放 3.7 的换画面演出。
		_set_night_art(true)
		dim.color = Color(0, 0, 0, DIM_37_OFF)
		warm_glow.modulate.a = 0.0


func _reset_look() -> void:
	# 每关开场都从「灯还亮着」起步：关灯贴图不能被上一趟带进来。
	# 这里只换 texture，左右格精灵的位置 / scale / centered 一个都不碰。
	_set_night_art(false)
	left_palm.visible = false
	# 掌心的 alpha 每关归 1：3.3 是渐变过去的，上一趟的 0.x 不能被带进来
	left_palm.modulate = Color.WHITE
	left_girl.visible = true
	# 3.5 那张「吃药之后」开场不出现；调色每关重置，免得把上一趟的淡色带回来
	left_girl.modulate = Color.WHITE
	left_girl_after.visible = false
	left_girl_after.modulate = Color(PALE_GIRL, 0.0)
	left_bear.visible = false
	right_night.visible = false
	# 本关**从头到尾**只用「只有中缝」那张相框（用户 2026-12-01 要求）：
	# 右侧底部不再用棕色盖住，也不要带横档那张双格框 —— 右格自始至终一整格，
	# 3.2 / 3.4 看见的就是抽屉。横档版按死在不可见，免得读档或场景默认值把它带回来。
	frame_split.visible = false
	frame_tall.visible = true
	table_line.visible = true
	right_hand.modulate.a = 1.0
	right_shelf.modulate.a = 0.0
	right_shelf.visible = true
	bottle.modulate.a = 0.0
	bottle_cap.modulate.a = 0.0
	candy.modulate.a = 0.0
	lamp.modulate.a = 0.0
	musicbox.modulate.a = 0.0
	if wind_beat != null:
		wind_beat.visible = false
		wind_beat.modulate.a = 1.0
	towel_face.modulate.a = 0.0
	# 右下角的棕色块**不再是常驻**（2026-12-01 用户要求：3.2 / 3.4 不要用棕色
	# 盖住右侧底部，只在 3.3 妈妈于右下角说话时压上去，见 _beat_33）：
	# 开场把它收成 0，抽屉从两格亮起就在画面上。
	dim_block.visible = true
	dim_block.modulate.a = 0.0
	dim.color = Color(0, 0, 0, 0)
	warm_glow.modulate.a = 0.0
	lamp_fixture.modulate.a = 0.0
	black.visible = true
	black.color = Color(0, 0, 0, 1)


# ---------------------------------------------------------------- 小工具

func _set_blur(v: float) -> void:
	if _blur_mat != null:
		_blur_mat.set_shader_parameter("strength", v)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout
