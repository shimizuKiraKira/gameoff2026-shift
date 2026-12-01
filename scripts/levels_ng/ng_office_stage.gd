class_name NgOfficeStage
extends Node2D
## 二周目第一关「病房里的手」——这一关自己的景与时间轴（策划书 R1.1–R1.10）。
##
## 与旧版的分工差别：旧版是「一块固定的两格画面 + 四件东西依次点亮」，
## 而策划书要求的是**五幕**（柜子格 → 俯视横幅 → 举手格 → 被子格 → 柜子格），
## 每一幕之间「直接黑屏」1.0–1.5 秒。所以这一版把每一幕做成一个 Act 节点，
## 由这里整幕切换；交互预制体仍然只认自己的 steps，不认识幕。
##
## 它只做四件事：
##   1. 开场（R1.1）：黑屏 → 白字心声 → 柜子淡入 → 起环境声
##   2. 幕间转场：黑屏 0.35 → 保持 1.1 → 淡入 0.5（策划书 1.5 的「直接黑屏」）
##   3. 幕内的自动演出：抬手 / 手放下 / 握手 / 拉被子后的整格平移 / 模糊 / 气泡堆叠 / 白挡板
##   4. 关底：把「本关结束」压到演出之后才喊（LevelEntry.hold_finish）
##
## 台词全部走 DialogueGate，只是呈现者是本关的 NgBubble（LevelDirector.set_level_presenter）。

# ---------------------------------------------------------------- 台词（key = 英文原句）
const L_INTRO := "Tangtang... Grandma's right here. Why won't you open your eyes?"
const L_BOX_1 := "You used to love this when you were four or five..."
const L_BOX_2 := "It always made you happy... so Grandma brought it for you."
const L_NURSE_TOWEL := "There's no rush, ma'am. Just be careful not to knock the IV line while you wipe her arm."
const L_COLD := "Why's she so cold..."
const L_NURSE_OXI := "Would you hold her hand for me?"
const L_NO_PAIN := "It won't hurt, sweetie... it won't hurt..."
const L_HOLD := "No need to be scared here on your own. Grandma's right here..."
const L_TUCK := "Can't have you catching a cold. Let's get you tucked in..."
const L_DOTS := "…"
const L_MISS_1 := "Grandma misses you..."
const L_MISS_2 := "Won't you open your eyes for Grandma, sweetheart?"
const L_MISS_3 := "Tangtang, can you hear Grandma calling you?"
const L_MISS_4 := "Come on, wake up... God... please..."
const L_NURSE_OUT := "Come on, ma'am. Let's step outside and get you some air."

# ---------------------------------------------------------------- 气泡站位
## 柜子格开场：按手绘框本体比例（727×212）等比配 660×192，
## 免得被拉伸成胶囊、两端圆弧过圆；这个宽度也让最长的那句台词单行排得开。
const BOX_CABINET := Rect2(280.0, 474.0, 660.0, 192.0)
const BOX_TOPRIGHT := Rect2(672.0, 98.0, 440.0, 202.0)
const BOX_RIGHT := Rect2(726.0, 214.0, 500.0, 224.0)
## R1.6 开场那句「您帮我扶着她的手哈。」专用的框：比 BOX_RIGHT 低 102px。
## 食指指尖在 (817,218)，BOX_RIGHT 的顶边 214 会把指尖、红圈下半和夹上去的
## 血氧夹整段盖住（气泡内部 z_index=60，世界层（含 OxiGuide）都压不过它）。
## 只挪这一句，后面握手格等台词仍用 BOX_RIGHT。
const BOX_OXI := Rect2(726.0, 316.0, 500.0, 200.0)
## 被子格那句「别着凉了，盖好……」的框（用户 12-01 指定放到**底部被子**上）：
## 从原来的右上 (y=92) 整体下移到 y=440 —— 灰被区域大约在 y 360–700，
## 框 492×228 落在 440–668，底边离屏幕下沿留 52px，x 与宽度不变。
const BOX_BED := Rect2(672.0, 440.0, 492.0, 228.0)
## 关底气泡列：黑框加宽到 1100（x 90..1190，水平居中），四条从 y=52 排到 688，
## 上下铺满画框内沿。放大不走贴图缩放 —— NgBubble 用 NinePatchRect 只拉中间的
## 纯黑，两端的涂抹边保持原样，拉到这么宽也不会变成规整的直条。
const BOX_STACK := Rect2(90.0, 538.0, 1100.0, 150.0)
const BOX_DOTS := Rect2(742.0, 286.0, 262.0, 214.0)
## 气泡列每一行往上顶多少（150 框高 + 12 缝）
const STACK_STEP := 162.0
## 关底这几句是主角，字比别处大一号
const FONT_STACK := 30
## 关底最后那句白色大对话框（新对话框·有勾）：框按素材本体（329×187）等比配
## 640×364，压在黑框列上 —— 顶上留出第一条黑框的上沿、底下露出最后一条黑框，
## 就是策划稿里「一整列黑框 + 顶部叠一个大白框」的版式。
const BOX_NURSE := Rect2(320.0, 118.0, 640.0, 364.0)

## 开场两行字的实测位置（tools/ng01_intro_probe.gd 逐像素量 ink 包围盒得到）。
## 两个全屏 Label 各自按 advance 居中，但马善政楷书中英文的左右/上下留白不同：
## 中文两行未补偿时 ink 中心分别是 (627, 361.5) / (630.5, 361.5)，
## 英文是 (649.5, 367.5) / (650.5, 405.5)。这里直接把量到的偏差补掉，
## 让每种语言的每一行和整块文字都落在画面中心 (640, 360)；y 值同时保证
## 中文 17px、英文 11px 的行间空白，不重叠也不溢出。
## Vector4 = (offset_left, offset_top, offset_right, offset_bottom)。
const INTRO_LAYOUT := {
	"zh": {
		"line1": Vector4(13.0, -40.0, 1293.0, 680.0),
		"line2": Vector4(9.5, 37.0, 1289.5, 757.0),
	},
	"en": {
		"line1": Vector4(3.5, -47.0, 1283.5, 673.0),
		"line2": Vector4(-1.0, 30.0, 1279.0, 750.0),
	},
}

## 黑屏保持（策划书：1.0–1.5 秒）
const BLACK_HOLD := 1.1
const BLACK_IN := 0.34
const BLACK_OUT := 0.5

# ---------------------------------------------------------------- 水盆两态
#
# IMG_2658 = 策划原图：盆沿上本来就搭着一条**不透明**的毛巾。
# IMG_2659 = 同一只盆，毛巾拿掉了。
# 以前用 2659 打底、再叠一层 IMG_2661（填充 alpha 只有 92/255）当"毛巾"，
# 盆沿的深灰弧线会从毛巾里透出来，看着像一块玻璃；蘸水时 Ripple 又挂
# 2658，那条被拿走的毛巾会闪回来 0.9 秒。现在改成：初始直接摆原图，
# 点下去的同一帧换成无毛巾那张，涟漪只用水纹叠加层。
# 两张图的盆体在画布里的位置差 8px（见下方常量注释），切换时同步补位。
const TEX_BASIN_WITH_TOWEL := preload("res://assets/art/n_office_stage1/交互2/IMG_2658.PNG")
const TEX_BASIN_PLAIN := preload("res://assets/art/n_office_stage1/交互2/IMG_2659.PNG")
const TEX_TOWEL_FOLDED := preload("res://assets/art/n_office_stage1/交互2/IMG_2660.PNG")
# 手臂幕底图两态：没戴 / 已戴血氧夹。后者由 tools/gen_ng_arm_oxi.py 用同一张
# 素材、同一套变换烤进 2663，画布与内容除夹子外逐像素相同 —— 玩家落位那一帧
# 把本体藏掉、换成这张，看不出接缝，也没有位移/缩放。
const TEX_ARM_WITH_OXI := preload("res://assets/art/n_office_stage1/交互3/IMG_2663_OXI.PNG")
# 换底图那一下本来是一次硬切。先让画面失焦、在最糊的那一帧把图换掉，再对焦
# 回来 —— 夹子像是慢慢从眼里「显影」出来的，不是啪地跳一下。
# 峰值比关底那段（1.15）重一点：这一段只有一瞬，糊得不够就还是像闪屏。
const OXI_BLUR := 1.35
const OXI_BLUR_IN := 0.26
const OXI_BLUR_OUT := 0.62
# 两张盆图素材裁切不一样：逐像素比对证明盆体完全一致，但 2659 画布里的盆
# 比 2658 整体右移 8px（画布 850x295 vs 838x299，左半区 dx=-8 时 diff=0.00）。
# 切图时把原点补回 8px，切前切后盆的位置 / 大小纹丝不动，唯一变化是毛巾消失。
const BASIN_POS_WITH_TOWEL := Vector2(40.0, -68.0)
const BASIN_POS_PLAIN := Vector2(32.0, -68.0)

@onready var _acts: Node2D = $"../Acts"
@onready var _cabinet: Node2D = $"../Acts/Cabinet"
@onready var _basin: Node2D = $"../Acts/Basin"
@onready var _arm: Node2D = $"../Acts/Arm"
@onready var _slide: Node2D = $"../Acts/Slide"
@onready var _bed: Node2D = $"../Acts/Slide/Bed"
@onready var _bubble: NgBubble = $"../Overlay/Bubble"
@onready var _stack_root: Node2D = $"../Overlay/Bubbles"
@onready var _dim: Sprite2D = $"../Dim"
@onready var _black: ColorRect = $"../BlackoutLayer/Black"
@onready var _intro_text: Label = $"../BlackoutLayer/IntroText"
@onready var _intro_text2: Label = $"../BlackoutLayer/IntroText2"

@onready var _musicbox: BaseInteract = $"../Acts/Cabinet/Interacts/MusicBox"
@onready var _towel: BaseInteract = $"../Acts/Basin/Interacts/Towel"
@onready var _oximeter: InteractNgProp = $"../Acts/Arm/Interacts/Oximeter"
@onready var _blanket: BaseInteract = $"../Acts/Slide/Bed/Interacts/Blanket"

@onready var _basin_art: Sprite2D = $"../Acts/Basin/BasinArt"
@onready var _ripple: Sprite2D = $"../Acts/Basin/Ripple"
@onready var _arm_banner: Sprite2D = $"../Acts/Arm/Banner"
@onready var _nana_cloth: Sprite2D = $"../Acts/Arm/NanaCloth"
@onready var _nana_arm: Sprite2D = $"../Acts/Arm/NanaArm"
# 手放下段四层叠放自底向上：Bg(2640) → NanaCloth(2675) → Banner(2670) →
# NanaArm(2674)。Bg 在水盆幕和举手幕也垫着（2657/2663 的顶部透空区透出
# 墙+插座，不再用 TopBand 黑带），所以它整幕常开、不需要脚本切显隐。
@onready var _tip: Node2D = $"../Acts/Arm/TipLight"

var _started: bool = false
var _intro_done: bool = false
var _ended: bool = false
var _busy: bool = false
var _stack: Array[Node2D] = []
var _beep_acc: float = 0.0
var _beeping: bool = false
var _oxi_on_hand: bool = false


func _ready() -> void:
	LevelDirector.set_level_presenter(_bubble)
	_bubble.set_comic()
	_bubble.set_box(BOX_CABINET)
	# 开场白两行各自独立定位：Label 按字形 advance 居中，而马善政楷书的
	# 左右留白不对称，单行用同一个 Label 排两行时两条 ink 包围盒中心差 3.5px。
	# 拆成两个全屏 Label 后按截图像素分别补偿，整体和每一行都能精确落在 x=640。
	var layout: Dictionary = INTRO_LAYOUT.get(Loc.language(), INTRO_LAYOUT["zh"])
	_apply_intro_rect(_intro_text, layout["line1"])
	_apply_intro_rect(_intro_text2, layout["line2"])
	for lab in [_intro_text, _intro_text2]:
		lab.add_theme_font_override("font", Fonts.title())
		lab.add_theme_font_size_override("font_size", 64)
	_tip.visible = false
	_dim.modulate.a = 0.0

	LevelDirector.interact_completed.connect(_on_interact_completed)
	_musicbox.step_advanced.connect(_on_step_advanced)
	_towel.step_advanced.connect(_on_step_advanced)
	_towel.step_counted.connect(_on_step_counted)
	_oximeter.step_advanced.connect(_on_step_advanced)

	_place_acts_for_save()
	# 盆沿那条毛巾的两态由景直接摆：没拿走 = 原图（不透明、毛巾在画里），
	# 拿走了 = 无毛巾那张 + 折叠方块。读档重进也要对上，不能只看节点初值。
	if GameGlobal.is_interact_done(&"ng01_towel", 2):
		_apply_towel_taken()
	else:
		_set_towel_draped()
	# R1.1–R1.3 柜子格：八音盒说完之后奶奶那两句用交互1/dialogueBox.PNG 的
	# 手绘长条框，素材自带半透明白填充，柜子的墨线会从框里透出来。
	# 读档重进已经在别的幕了，别套上去；后面每一幕调 set_art() 会自动切回标准气泡。
	if not _any_done():
		_bubble.set_scrawl(true)
	_black.color.a = 1.0
	_intro_text.modulate.a = 0.0
	_intro_text2.modulate.a = 0.0
	set_process(true)
	_play_intro()


func _process(delta: float) -> void:
	# 指头光点：一圈很慢的呼吸（策划书 R1.6「指头上要有提示玩家把血氧仪拖过去的光点」）
	if _tip.visible:
		var k := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.004)
		_tip.modulate.a = 0.45 + 0.5 * k
		_tip.scale = Vector2.ONE * (0.92 + 0.10 * k)
	if _beeping:
		_beep_acc += delta
		if _beep_acc >= 1.15:
			_beep_acc = 0.0
			AudioDirector.play_sfx(&"ng_beep", -27.0)


# ---------------------------------------------------------------- 存档 / 重进
#
# 读档回来时「已经做过的那几幕」不会重演，所以幕直接摆到最后一次做过的地方。
# 不做这件事的话，玩家会看见柜子格，而毛巾交互其实已经解锁在屏幕外面。

func _place_acts_for_save() -> void:
	_show_only(_cabinet)
	var done_box := GameGlobal.is_interact_done(&"ng01_musicbox", 2)
	var done_towel := GameGlobal.is_interact_done(&"ng01_towel", 2)
	var done_oxi := GameGlobal.is_interact_done(&"ng01_oximeter", 2)
	var done_blanket := GameGlobal.is_interact_done(&"ng01_blanket", 2)
	if done_blanket:
		_show_only(_slide)
		_slide.position.x = -1280.0
		_bubble.set_box(BOX_TOPRIGHT)
	elif done_oxi:
		# 手放下那段是自动演出：读档回来直接摆成合成最终态
		#（手放下的横幅 + 奶奶俯身扶手两张画稿），剩下的半段由 _play_intro 续播。
		_show_only(_arm)
		_arm_banner.texture = _hand_down_tex()
		_show_nana_overlays()
		_bubble.set_box(BOX_RIGHT)
	elif done_towel:
		_show_only(_arm)
		_bubble.set_box(BOX_TOPRIGHT)
	elif done_box:
		# 八音盒做完了、毛巾还没点：停在这一幕的**初始态**。
		# 以前这里直接 _apply_towel_taken()，读档回来毛巾会自己变成折叠方块，
		# 玩家还没点它就"实化"了（毛巾的两态统一在 _ready 里按存档摆）。
		_show_only(_basin)
		_bubble.set_box(BOX_TOPRIGHT)


func _play_intro() -> void:
	if _started:
		return
	_started = true
	# 已经做过任何一步 = 读档 / 中途重进：黑屏直接退掉，不再念开场
	if _any_done():
		_intro_done = true
		_intro_text.text = ""
		_intro_text2.text = ""
		_black.color.a = 0.0
		LevelDirector.release_intro_now()
		# 四件都做完了却落到这里（存档正好停在关底那一帧）：演出没有重放，
		# 直接把「本关结束」补上，否则 LevelDirector 会一直等下去。
		if _all_done():
			await _wait(0.6)
			var entry := get_parent()
			if entry != null and entry.has_method("release_finish"):
				entry.call("release_finish")
		# 血氧夹做完、被子还没做：读档正好停在手放下那段自动演出的中间。
		# 景已经由 _place_acts_for_save() 摆成「手放下 + 奶奶扶着」的最终态，
		# 这里把剩下那半段（奶奶那句 → 黑屏切呼吸机格）接着演完。
		elif GameGlobal.is_interact_done(&"ng01_oximeter", 2) \
				and not GameGlobal.is_interact_done(&"ng01_blanket", 2):
			await _wait(0.8)
			await _hold_lines_then_slide()
		return

	_show_only(_cabinet)
	await _wait(0.85)
	var lines := Loc.t(L_INTRO).split("\n", false)
	_intro_text.text = lines[0] if lines.size() > 0 else ""
	_intro_text2.text = lines[1] if lines.size() > 1 else ""
	_intro_text.modulate.a = 0.0
	_intro_text2.modulate.a = 0.0
	_tween_a(_intro_text, 1.0, 1.0)
	_tween_a(_intro_text2, 1.0, 1.0)
	await _wait(2.4)
	_tween_a(_intro_text, 0.0, 0.75)
	_tween_a(_intro_text2, 0.0, 0.75)
	await _wait(0.8)
	# 柜子入场：一声摆放 / 木质的响，紧跟着黑幕退开（同帧合拍）
	AudioDirector.play_sfx(&"ng_drawer", -14.0)
	AudioDirector.play_sfx(&"ng_tick", -24.0)
	_black_to(0.0, 0.55)
	await _wait(0.5)
	_intro_done = true
	LevelDirector.release_intro_now()


# ---------------------------------------------------------------- 交互推进

func _on_step_advanced(id: StringName, step: int) -> void:
	match id:
		&"ng01_towel":
			if step == 1:
				_on_towel_picked()
			elif step == 2:
				_on_towel_dipped()
		&"ng01_oximeter":
			# 夹子一落到指尖就换图（不是等收尾台词念完才换）。
			# step_advanced 是在 _step_home 更新之前发的，落位补间也还在跑，
			# 所以交给 _place_oximeter_on_hand() 等一小会儿再动。
			if step >= (_oximeter.get("_steps") as Array).size():
				_tip.visible = false
				_place_oximeter_on_hand()


func _on_step_counted(id: StringName, index: int, _count: int) -> void:
	if id != &"ng01_towel":
		return
	# 策划书 R1.5：**第一次擦完一个来回**就出台词，不是三次之后
	if index == 1:
		_bubble.set_box(BOX_TOPRIGHT)
		_bubble.set_comic()
		_bubble.set_font_size(23)
		_bubble.say(Loc.t(L_COLD), 2.6)


func _on_towel_picked() -> void:
	# 策划书 R1.4：点一下 → 原来的搭沿毛巾消失，换成叠好的方块（同一个节点换贴图）
	_swap_towel_look(true)
	_bubble.set_box(BOX_TOPRIGHT)
	_bubble.set_comic()
	_bubble.set_font_size(21)
	_bubble.say(Loc.t(L_NURSE_TOWEL), 3.2)


func _on_towel_dipped() -> void:
	# 湿毛巾碰到水面：只让三道水纹浮上来再退回去。
	# Ripple 以前挂的是含毛巾的原图 2658，这里一闪，被拿走的毛巾就回来了 ——
	# 现在换成透明水纹叠加层（tools/gen_ng_basin_ripple.py）。
	var tw := create_tween()
	tw.tween_property(_ripple, "modulate:a", 1.0, 0.18)
	tw.tween_interval(0.22)
	tw.tween_property(_ripple, "modulate:a", 0.0, 0.5)
	AudioDirector.play_sfx(&"ng_water", -16.0)


func _on_interact_completed(id: StringName, _variant: StringName) -> void:
	if _ended:
		return
	match id:
		&"ng01_musicbox":
			_to_basin()
		&"ng01_towel":
			_to_arm()
		&"ng01_oximeter":
			_after_oximeter()
		&"ng01_blanket":
			_coda()


# ---------------------------------------------------------------- 转场
#
# 策划书 1.5：全部**直接黑屏** —— 上一段结束音收住的同一帧切黑，
# 黑屏保持 1.0–1.5 秒再出下一帧。所以这里不用白光、不用交叉淡化。

func _to_basin() -> void:
	if _busy:
		return
	_busy = true
	# 上一幕的东西**不能**在压黑之前收：hide_now 抢跑的话，黑幕淡入的
	# 0.34 秒里柜子还亮着、顶格却空了 ——「背景在、八音盒没了」的空档帧。
	# 收尾交给 _black_swap()：在最黑那一帧和它所在的幕同一帧收掉。
	_bubble.clear_now()
	await _black_swap(_basin, [_musicbox])
	_bubble.set_box(BOX_TOPRIGHT)
	_bubble.set_comic()
	_bubble.set_font_size(22)
	_busy = false
	LevelDirector.release_settle_now()


func _to_arm() -> void:
	if _busy:
		return
	_busy = true
	# R1.5 末：擦完**直接黑屏切下一格**。
	# 旧版在这里把 2675+2674 两件「抬手素材」淡入 1.1s、停 1.7s，
	# 2657 横幅同时半透明留在底下 —— 用户实报「很丑、跟示例图不符」。
	# 这一整段不演。毛巾和八音盒同一条规矩：不提前 hide_now（压黑过程里
	# 会看见「盆还在、毛巾没了」的空档），在最黑那一帧和盆同一帧收掉。
	_bubble.clear_now()
	_ripple.visible = false
	await _black_swap(_arm, [_towel])
	_busy = false
	await _wait(0.2)
	# R1.6 开场：右下角出现血氧仪 + 护士那句
	_bubble.set_box(BOX_OXI)
	_bubble.set_comic()
	_bubble.set_font_size(22)
	_bubble.say(Loc.t(L_NURSE_OXI), 3.2)
	_tip.visible = true
	LevelDirector.release_settle_now()


## 压黑 → **最黑那一帧**同时「收掉上一幕的交互件 + 换幕」→ 保持 → 淡入。
##
## `retire` 里的交互件必须和它所在的幕**同一帧**消失，早一步晚一步都不行：
##   收早了（压黑之前 hide_now）—— 黑幕淡入的 0.34 秒里背景还亮着、
##     东西已经没了，就是用户报的「八音盒先消失、柜子后消失」的空档帧；
##   收晚了 —— 下一幕已经露出来，上一幕的东西还叠在画面上。
## 唯一安全的时刻是黑幕压满的那一帧，那一帧画面全黑，怎么切都看不见。
## （血氧夹是另一类：夹子被烤进底图、同一帧换图，不算「消失」，不走这里。）
func _black_swap(to_act: Node2D, retire: Array[BaseInteract] = []) -> void:
	_black_to(1.0, BLACK_IN)
	await _wait(BLACK_IN)
	_show_only(to_act)
	for n in retire:
		if n != null:
			n.hide_now()
	await _wait(BLACK_HOLD)
	_black_to(0.0, BLACK_OUT)
	await _wait(BLACK_OUT)


func _black_to(a: float, dur: float) -> void:
	var tw := create_tween()
	tw.tween_property(_black, "color:a", a, dur).set_trans(Tween.TRANS_SINE)


# ---------------------------------------------------------------- R1.6 末 → R1.7 手放下
#
# 血氧夹夹好、奶奶那句「不疼哈，不疼」念完之后是**自动演出**，不等玩家点：
#   1. 整幅换成手放下的图片（IMG_2670，血氧夹还留在指尖上）
#   2. 奶奶俯身扶着糖糖手的两张整幅画稿浮现（IMG_2675 衣袖 + IMG_2674 手，
#      都是 1280×720 原尺寸，按 (0,0) 直接叠在横幅上）
#   3. 奶奶说「你不用害怕，奶奶在」
#   4. 黑屏切进呼吸机 / 被子格
# 旧版「点一下 → 换回举手图 + 袖臂从下缘升起」整段已按用户要求删掉。
#
# 12-01 用户节奏调整：换「手放下」这张底图的整段原本 0.45 停顿 + 0.3 淡出 +
# 0.45 淡入 ≈ 1.2s，中间还有 0.75s 是「举手图已经淡掉、新图还没站住」的半空画面，
# 观感很拖。现在底图**整幅硬切**进来（见 HAND_DOWN_HOLD 下方注释），
# 站住之后**固定等 2 秒**再让奶奶那两层浮现。

## 「夹子戴好」那一格只留一口气，够眼睛确认夹子夹上了就走
const HAND_DOWN_HOLD := 0.15
## 底图交接不再做淡出 / 淡入（用户 12-01 晚指定）：手放下这一层要**跟背景同一帧**
## 进来，不许缓慢进入。原来的 0.08 淡出 + 0.20 淡入合起来 0.28 秒，这段里整张
## 横幅（床面、条纹手臂、糖糖的手、垂下来的导线）都是半透明的，背后只剩 Bg
## 那面墙和插座 —— 读起来就是「床先没了、手再慢慢显出来」。
## 现在停顿到点后直接换 texture，换图只发生在这一帧，手和背景一起立住。

## 底图完全站住之后等多久才让奶奶俯身的图层（衣袖 + 手）开始浮现。
## 用户 12-01 指定 2 秒：原来是 0.7s，两拍贴在一起、奶奶像抢戏。
const NANA_DELAY := 2.0

## 夹子落到指尖：本体藏掉，底图换成「同一只手 + 已经戴好夹子」的那张。
##
## 底图是 tools/gen_ng_arm_oxi.py 用**同一张素材、同一套变换**烤的（同画布
## 1280x720），所以除夹子那一小块，两帧逐像素相同 —— 玩家看不到位移/缩放。
## 等 0.2s 是因为落位补间 0.18s：补间没走完就换图，夹子会从松手点跳一下。
##
## 但「除夹子外逐像素相同」不等于切起来不跳：夹子本身是**凭空出现**的，
## 一对黑白线条硬切，眼睛立刻能抓到。所以换图这一步包在失焦里做：
## 糊上去 → 峰值那一帧换图 + 收本体 → 对焦回来。玩家看到的是夹子在眼前
## 慢慢显影，接缝、像素差都被失焦吃掉了。
func _place_oximeter_on_hand() -> void:
	if _oxi_on_hand:
		return
	_oxi_on_hand = true
	await _wait(0.2)
	if not is_inside_tree():
		return
	var base := LevelDirector.filter_blur()
	var blur_in := create_tween()
	blur_in.tween_method(func(v: float) -> void: LevelDirector.set_filter_value(&"blur", v),
			base, OXI_BLUR, OXI_BLUR_IN) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await blur_in.finished
	if not is_inside_tree():
		return
	# 最糊的这一帧换底图：两张图在此刻都只剩色块，谁替谁看不出来
	_arm_banner.texture = TEX_ARM_WITH_OXI
	_oximeter.snap_to_home()
	_oximeter.hide_now()
	var blur_out := create_tween()
	blur_out.tween_method(func(v: float) -> void: LevelDirector.set_filter_value(&"blur", v),
			OXI_BLUR, base, OXI_BLUR_OUT) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _after_oximeter() -> void:
	if _busy:
		return
	_busy = true
	# 上一件（血氧夹 + 指头光点 + 气泡）当场收掉，别等换图那一下才消失。
	# 夹子本体已经在上一步换成「画在手上」的底图了，这里只做兜底。
	_set_beeping(false)
	_arm_banner.texture = TEX_ARM_WITH_OXI
	_oximeter.snap_to_home()
	_oximeter.hide_now()
	_tip.visible = false
	_bubble.clear_now()
	# 让「夹子戴好」这一格停一下再走：不然换图后立刻切走，
	# 玩家只会看到夹子闪一下。12-01 收到 0.15s —— 只要一眼能确认夹子夹上了。
	await _wait(HAND_DOWN_HOLD)
	# 整幅硬切（用户 12-01 晚）：手放下这一层跟背景同一帧进来，不做淡入。
	# 停顿到点后直接换 texture —— 不先把自己淡到 0 再淡回来，中间没有
	# 「只剩背景、手还没到」的空档。modulate 兜底写回 1.0，防止中途读档
	# 或上一轮演出把 a 留在半透明上。
	_arm_banner.texture = _hand_down_tex()
	_arm_banner.modulate.a = 1.0
	# 底图站住 → 空 2 秒（用户 12-01 指定）→ 奶奶俯身：先衣袖后手，
	# 两张画稿先后浮现（间隔 0.35s，各淡 0.7s）
	await _wait(NANA_DELAY)
	_nana_cloth.visible = true
	_nana_arm.visible = true
	var app := create_tween()
	app.tween_property(_nana_cloth, "modulate:a", 1.0, 0.7)
	app.parallel().tween_property(_nana_arm, "modulate:a", 1.0, 0.7) \
			.set_delay(0.35)
	await app.finished
	_busy = false
	await _hold_lines_then_slide()


## 奶奶那句说完 → 黑屏切呼吸机格。读档正好停在这一段时也走同一条路。
func _hold_lines_then_slide() -> void:
	if _ended:
		return
	_bubble.set_box(BOX_RIGHT)
	# 用户 12-01 指定：这句换成 IMG_2661 手绘方框（尾巴在左上，指向奶奶）
	_bubble.set_gran()
	_bubble.set_font_size(24)
	var lines: Array = [_line(L_HOLD, "Grandma", 3.2)]
	await LevelDirector.play_lines(lines)
	await _wait(0.4)
	await _black_swap(_slide)
	_bubble.set_box(BOX_BED)
	_bubble.set_comic()
	_bubble.set_font_size(22)
	# 被子格真正露出来这一帧才把被子交给玩家，别按 settle 猜秒数
	LevelDirector.release_settle_now()


## 读档停在手放下段时，把两张画稿直接摆成最终态（不重放淡入）。
func _show_nana_overlays() -> void:
	for n in [_nana_cloth, _nana_arm]:
		n.visible = true
		n.modulate.a = 1.0


# ---------------------------------------------------------------- 关底：省略号 → 模糊 → 气泡列 → 白挡板
#
# 关底不碰音乐：MissDream 从发条拧满起就是 -12 dB，这里不再压低、也不收尾，
# 原电平一路穿过黑屏；第二关 env_ng_fall 指同一条流、同档 -12 dB，
# apply_environment 接过去不换曲、不从头、听感上没有音量变化。

func _coda() -> void:
	if _ended:
		return
	_ended = true
	# 被子那句的框别拖进关底演出
	_bubble.clear_now()
	await _wait(0.2)
	# R1.8 末：糖糖格整格向左滑出，柜子格从右侧滑入（单次平移、不回弹）
	var slide := create_tween()
	slide.tween_property(_slide, "position:x", -1280.0, 1.15) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await slide.finished
	AudioDirector.play_sfx(&"ng_door", -22.0)
	_bubble.set_box(BOX_DOTS)
	_bubble.set_comic_small()
	# 省略号只留描边气泡和字：白色垫底会变成一块悬空的白色圆角块（穿帮）
	_bubble.set_fill_visible(false)
	_bubble.set_font_size(34)
	_bubble.say(Loc.t(L_DOTS), 2.4)
	await _wait(2.6)
	_bubble.clear_now()

	# R1.9：画面整体模糊 + 压暗，奶奶的对话框逐条冒出来把上一条顶上去
	LevelDirector.set_filter_blur(1.15, 3.4)
	var dim_tw := create_tween()
	dim_tw.tween_property(_dim, "modulate:a", 0.34, 3.0)
	AudioDirector.play_sfx(&"ng_breath", -20.0)
	await _wait(1.0)

	var says := [L_MISS_1, L_MISS_2, L_MISS_3, L_MISS_4]
	for i in range(says.size()):
		_push_bubble(Loc.t(says[i]))
		await _wait(1.05)

	await _wait(0.9)
	# R1.10：白色大对话框直接浮现在黑框列之上 —— 黑框一条不盖、不填充，
	# 白框就压在整列之上（z 82 > 黑框 60），保留底下全部黑框的冲击力。
	_bubble.z_index = 82
	_bubble.set_nurse()
	_bubble.set_box(BOX_NURSE)
	_bubble.set_font_size(42)
	var lines: Array = [_line(L_NURSE_OUT, "Nurse", 3.4)]
	await LevelDirector.play_lines(lines)
	await _wait(1.1)

	# 音乐保持 -12 dB 原封不动，黑屏 1 秒进下一关；第二关同流同档直接接上。
	_black_to(1.0, 0.9)
	await _wait(1.2)
	LevelDirector.set_level_presenter(null)
	var entry := get_parent()
	if entry != null and entry.has_method("release_finish"):
		entry.call("release_finish")


# ---------------------------------------------------------------- 气泡列

func _push_bubble(text: String) -> void:
	# 新框从画面下缘外面「顶」进来：一开始就整条可见（不做淡入 —— 淡入会变成
	# 「凭空出现」，推动感全没了），靠位移冲上来。
	var n := NgBubble.new()
	_stack_root.add_child(n)
	n.set_dark(true)
	n.set_font_size(FONT_STACK)
	n.set_box(BOX_STACK)
	n.show_static(text)
	n.modulate.a = 1.0
	n.position.y = STACK_STEP
	n.rise_to(0.0, 0.34)
	# 旧框晚 40ms 才动：先让新框撞上去，再被顶着往上走。
	# 末尾那下过冲回弹（TRANS_BACK）是「被推」和「自己飘上去」的分界。
	for b in _stack:
		b.rise_by_impact(-STACK_STEP, 0.40, 0.04)
	_stack.append(n)
	AudioDirector.play_sfx(&"ng_tick", -30.0)


# ---------------------------------------------------------------- 工具

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _apply_intro_rect(lab: Label, v: Vector4) -> void:
	lab.offset_left = v.x
	lab.offset_top = v.y
	lab.offset_right = v.z
	lab.offset_bottom = v.w


func _tween_a(node: CanvasItem, a: float, dur: float) -> void:
	var tw := create_tween()
	tw.tween_property(node, "modulate:a", a, dur).set_trans(Tween.TRANS_SINE)


func _show_only(act: Node2D) -> void:
	for c in _acts.get_children():
		c.visible = c == act


func _any_done() -> bool:
	for id in [&"ng01_musicbox", &"ng01_towel", &"ng01_oximeter", &"ng01_blanket"]:
		if GameGlobal.is_interact_done(id, 2):
			return true
	return false


func _all_done() -> bool:
	for id in [&"ng01_musicbox", &"ng01_towel", &"ng01_oximeter", &"ng01_blanket"]:
		if not GameGlobal.is_interact_done(id, 2):
			return false
	return true


# ---------------------------------------------------------------- 毛巾两态 / 折叠态尺寸
#
# 初始态不再叠半透明贴图：IMG_2661 的填充 alpha 只有 92/255，盆沿的
# 深灰弧线会透过它，读起来像一片玻璃。直接摆策划原图 IMG_2658（毛巾
# 本来就在画里、不透明），点下去同一帧换成无毛巾的 IMG_2659。
#
# 折叠态 IMG_2660 内容 196×204；沿用旧的 0.52 只有 102×106，像缩水一半。
# 放到 0.92 → 180×188，与原图那条搭沿毛巾（约 218×162）体量相当，
# 只是更方一点，正好读作「同一条毛巾叠起来了」。
#
# 顶边必须钉住：IMG_2660 内容顶在画布 y=75、画布中心 y=196，于是
# 内容顶相对 Rig = -(196-75)×scale = -121×scale。Rig 在 (740,104)，
# 画框内沿 y=41 → cloth.position.y = 41 - 104 + 121×scale = 48.32：
# 方块只往下长，上边沿一直贴着画框内沿，不会从画框外面钻进来。
# 方块视觉中心比 Rig 低约 31px（擦拭箭头因此要下移 34px，见 InteractNgProp）。
#
# 蘸水的落位圈心 BasinWater 在 (446,92)，比 Rig 的 104 高 12px ——
# 吸附过去之后方块会整体上移 12px，顶边的圆角就被画框切平了。
# 所以 tscn 里给毛巾挂了 `land_offset = (0,12)`（和八音盒同一套机制），
# 每次落位都拉回 y=104 那条线。改 scale 或改水盆坐标时两处要一起动。
const TOWEL_FOLDED_SCALE := 0.92
const TOWEL_FOLDED_TOP_FROM_CENTER := 121.0   # 196 - 75，IMG_2660 画布中心到内容顶
const TOWEL_RIG_Y := 104.0                    # InteractNg_Towel.tscn 里 Rig 的 y
const TOWEL_FRAME_TOP := 41.0                 # IMG_2654 黑框的窗口上沿


## 还没点毛巾：盆沿的毛巾就是原图的一部分，交互件本体（含阴影）整只藏起来。
## 只藏 Cloth 不够 —— Rig/Shadow 会在盆里留一团没有主人的灰影。
func _set_towel_draped() -> void:
	_basin_art.texture = TEX_BASIN_WITH_TOWEL
	_basin_art.position = BASIN_POS_WITH_TOWEL
	_basin_art.visible = true
	var rig := _towel.get_node_or_null("Rig") as Node2D
	if rig != null:
		rig.visible = false


func _swap_towel_look(picked: bool) -> void:
	# 原搭沿毛巾消失：整张盆换成没有毛巾的版本（瞬时，不做交叉淡化），
	# 再把折叠方块摆到原来那条毛巾的位置上。
	# 2659 的盆在画布里比 2658 右移 8px，原点左移补回，盆体保持原地。
	_basin_art.texture = TEX_BASIN_PLAIN
	_basin_art.position = BASIN_POS_PLAIN
	var rig := _towel.get_node_or_null("Rig") as Node2D
	if rig == null:
		return
	rig.visible = true
	var cloth := rig.get_node_or_null("Cloth") as Sprite2D
	if cloth == null:
		return
	cloth.texture = TEX_TOWEL_FOLDED
	cloth.scale = Vector2(TOWEL_FOLDED_SCALE, TOWEL_FOLDED_SCALE)
	cloth.position = Vector2(0.0,
			TOWEL_FRAME_TOP - TOWEL_RIG_Y
			+ TOWEL_FOLDED_TOP_FROM_CENTER * TOWEL_FOLDED_SCALE)
	if picked:
		# 抓取矩形跟着放大。方块视觉中心比 Rig 低约 31px，底边落在 Rig+125，
		# 所以半高取 128 才盖得住四个角（半宽 100 > 方块的 90）。
		_towel.set("body_hit", Vector2(100.0, 128.0))


func _apply_towel_taken() -> void:
	_swap_towel_look(true)


func _set_beeping(on: bool) -> void:
	_beeping = on
	_beep_acc = 0.0
	if on:
		AudioDirector.play_sfx(&"ng_beep", -25.0)


func _hand_down_tex() -> Texture2D:
	return preload("res://assets/art/n_office_stage1/交互4/IMG_2670.PNG")


func _line(key: String, speaker: String, hold: float) -> DialogueLine:
	var l := DialogueLine.new()
	l.text = key
	l.speaker = speaker
	l.hold = hold
	return l
