class_name NgAutumnStage
extends Node2D
## 二周目第二关「病房里的秋天」——这一关自己的景与时间轴（提示词 R2.1–R2.8）。
##
## 全关是**五幕整幕切换**，每一幕自己一组画格：
##   Window  R2.1  黑屏里只开一格窗：风筝在动 → 断线 → 连线的风筝从右飞走（断掉的线向左下飘走淡出）
##   Ward    R2.2  两格：左爹右糖糖 → 左格渐变换成器材（监护仪 + 呼吸机）
##           R2.3  点仪器 → 示数浮现、线条动起来 → 爸爸三句
##           R2.4  报错音 → 护士直接进左格（压在器材之上）
##           R2.5  点一下 → 护士台词（镜像气泡，尾巴冲着她）→ 黑屏转场
##   Sky     R2.5' 左格天上风筝、右格主角的手
##           R2.6  点手 → 右格换成「父亲捧着她的手」→ 三句（对话框在左格）
##   之后**不黑屏**：右格的手格滑到左格，右格渐变变成柜子格
##   Cabinet R2.6'/R2.7  复用二周目第一关的柜子与八音盒（发条拧满、开着盖）
##           把糖罐拖到柜面上 → 两句（新对话框（无勾））
##   Final   R2.8  新边框：左爸爸扶床栏杆、右天空（云 + 最上层柜门）
##           爸爸三句（IMG_2736，左上）→ 护士两句（IMG_2736，上下左右颠倒）
##           → 左手向右上抽走（边走边淡）→ 叹气 + 脚步声 → 关门 → 黑屏
##
## 台词一个字都不写在这里：全部是 DialogueLine 的英文 key，
## 由 Loc 从 resources/localization/strings.json 取（中英各一列，
## 中文严格取自《文案配置表》二周目LEVEL2）。

# ---------------------------------------------------------------- 台词 key
const L_R2_2_A := "…Tangtang, Daddy's here."
const L_R2_2_B := "Still not awake, huh..."
const L_R2_8_A := "Tangtang..."
const L_R2_8_B := "Can you still hear Daddy talking to you..."
const L_R2_8_C := "Daddy still wants to see you grow up..."
const L_R2_8_N1 := "Sorry to cut in, but visiting hours are over..."
const L_R2_8_N2 := "Let her rest a little longer."

# ---------------------------------------------------------------- 画格几何
#
# 三张画框的洞口（透明区）逐像素量出来的：
const WIN_HOLE := Rect2(799.0, 74.0, 422.0, 486.0)       # IMG_2696 的黑遮罩里那一格窗
const CELL_LEFT := Rect2(43.0, 33.0, 675.0, 650.0)        # IMG_2699 左格
const CELL_RIGHT := Rect2(755.0, 33.0, 493.0, 650.0)      # IMG_2699 右格
const FL_CELL_L := Rect2(33.0, 34.0, 750.0, 647.0)        # IMG_2727 左格（宽）
const FL_CELL_R := Rect2(870.0, 34.0, 372.0, 647.0)       # IMG_2727 右格（窄）
## 立绘统一按「上下卡在边框里」定高：720 → 650
const ART_SCALE := 650.0 / 720.0

# ---------------------------------------------------------------- 开场风筝的线接点
#
# 窗格里的线是静态贴图（IMG_2711 / 断线后的 IMG_2712），没有程序化曲线，
# 所以"系在燕尾上"完全靠线尖与风筝的相对坐标。过去只手填了一个 y，
# 线尖实际落在燕尾下面，开局第一帧就是断的。这里把两端都写成素材像素坐标，
# 由 _seat_window_kite() 按各节点 scale 反解风筝位置，避免再次手填错。
## IMG_2711 / IMG_2712 的线尖：alpha 包围盒右上角 (509, 7)
const KITE_STRING_TIP_TEX := Vector2(509.0, 7.0)
## IMG_2697 的燕尾接点：x≈100 那一列的下缘是 y≈175，往里收 5px
const KITE_TAIL_TEX := Vector2(100.0, 170.0)

# ---------------------------------------------------------------- 气泡站位
#
# 五张气泡的宽高比是贴图里画死的（按 alpha 包围盒），框必须同比例缩放，
# 否则软泡沫会被拉成胶囊、圆气泡会被压扁。比例写在每条后面备查。
## R2.2/R2.3 爸爸的台词：IMG_2714 大胶囊（707×235 = 3.01），压在左格右上（草图 image3）
const BOX_DAD_WARD := Rect2(240.0, 96.0, 470.0, 156.0)
## R2.5 护士：圆气泡（229×198 = 1.16）镜像后尾巴朝左，立在护士右侧（草图 image7）
const BOX_NURSE_WARD := Rect2(390.0, 70.0, 356.0, 308.0)
## R2.6 爸爸：带尾气泡（280×160 = 1.75），压在左格下三分之一（草图 image10）
const BOX_DAD_SKY := Rect2(150.0, 390.0, 448.0, 256.0)
## R2.7 爸爸：新对话框（无勾）（329×187 = 1.76），柜子格底部（草图 image14，约占格宽七成）
const BOX_JAR := Rect2(790.0, 444.0, 408.0, 234.0)
## R2.8 爸爸：IMG_2736（409×188 = 2.18），压在左格左上（提示词「IMG_2736（左上）」）
const BOX_DAD_FINAL := Rect2(60.0, 58.0, 452.0, 208.0)
## R2.8 护士：IMG_2736（409×188=2.18）旋转 180°，面积与旧有勾框（462×263）相当：
## 516/237 = 2.177，中心 (318, 210.5) 与旧框 (309, 205.5) 基本重合
const BOX_NURSE_FINAL := Rect2(60.0, 92.0, 516.0, 237.0)

# ---------------------------------------------------------------- 时间
const BLACK_IN := 0.34
const BLACK_HOLD := 1.1
const BLACK_OUT := 0.5
## 窗外那只风筝从出现到断线
const KITE_FLY := 3.2
## 断线之后留在画里的时间
const KITE_TAIL := 1.6

@onready var _acts: Node2D = $"../Acts"
@onready var _window: Node2D = $"../Acts/Window"
@onready var _ward: Node2D = $"../Acts/Ward"
@onready var _sky: Node2D = $"../Acts/Sky"
@onready var _cab: Node2D = $"../Acts/Cabinet"
@onready var _final: Node2D = $"../Acts/Final"

@onready var _bubble: Ng2Bubble = $"../Overlay/Bubble"
@onready var _black: ColorRect = $"../BlackoutLayer/Black"

# 窗
@onready var _kite_root: Node2D = $"../Acts/Window/KiteRoot"
@onready var _kite_fly: Node2D = $"../Acts/Window/KiteFly"
@onready var _kite_string: Sprite2D = $"../Acts/Window/KiteRoot/String"
@onready var _kite_broken: Sprite2D = $"../Acts/Window/KiteBroken"

# 病房格
@onready var _dad_art: Sprite2D = $"../Acts/Ward/LeftCell/DadArt"
@onready var _devices: Node2D = $"../Acts/Ward/LeftCell/Devices"
@onready var _vent_text: Sprite2D = $"../Acts/Ward/LeftCell/Devices/Vent/Readings"
@onready var _mon_text: Sprite2D = $"../Acts/Ward/LeftCell/Devices/Monitor/Readings"
@onready var _nurse: Sprite2D = $"../Acts/Ward/LeftCell/Nurse"
@onready var _child_art: Sprite2D = $"../Acts/Ward/RightCell/ChildArt"

# 天空格
@onready var _kite2: Node2D = $"../Acts/Sky/LeftCell/Kite2"
@onready var _hand_art: Sprite2D = $"../Acts/Sky/RightCell/HandArt"
@onready var _hand_art2: Sprite2D = $"../Acts/Sky/RightCell/HandArtHeld"

# 柜子格
@onready var _cab_sky_left: Node2D = $"../Acts/Cabinet/SkyLeft"
@onready var _slider: Node2D = $"../Acts/Cabinet/Slider"
@onready var _hand_cell_bg: Sprite2D = $"../Acts/Cabinet/Slider/HandCell/Bg"
@onready var _hand_cell_art: Sprite2D = $"../Acts/Cabinet/Slider/HandCell/Art"
@onready var _cab_cell: Node2D = $"../Acts/Cabinet/CabCell"

# 收尾格
@onready var _dad_hand: Sprite2D = $"../Acts/Final/LeftCell/DadHand"

@onready var _machine: BaseInteract = $"../Acts/Ward/Interacts/Machine"
@onready var _nurse_it: BaseInteract = $"../Acts/Ward/Interacts/NurseHit"
@onready var _hand_it: BaseInteract = $"../Acts/Sky/Interacts/HandHit"
@onready var _jar_it: BaseInteract = $"../Acts/Cabinet/CabCell/Interacts/Jar"

const TEX_BUBBLE_DAD := preload("res://assets/art/n_office_stage2/交互三/IMG_2714_solid.PNG")
## R2.5 护士台词：改用一周目草地关的宽对话框（内圈 274×237=1.156，与原圆气泡
## 1.157 同比例，BOX_NURSE_WARD 不用动；原圆气泡放大发糊）。尾巴在右下，
## 镜像后朝左对着护士——沿用 flip_h。
const TEX_BUBBLE_NURSE := preload("res://assets/art/office_stage1/3The Meadow/ui_dialogue_bubble_wide.PNG")
## R2.6「对话框素材用这个」——2026-11-30 按用户提供原稿「新对话框（有勾）.PNG」重做：
## 原稿只有 375×230、内部 alpha≈181，直接放大到 448×256 描边发虚；这里先把填充
## 提满 alpha，再按实机 2× 尺寸（896×512）Lanczos + 轻锐化派生 _ng2_hd，
## 右上小勾与手绘颗粒都保留。Ng2Bubble 按 alpha 包围盒等比缩放，不拉变形。
## 原稿已原样存进同目录，_solid 是 2026-11-08 的旧版，别再指回去。
const TEX_BUBBLE_TAIL := preload("res://assets/art/n_office_stage2/交互五/新对话框（有勾）_ng2_hd.PNG")
const TEX_BUBBLE_NONE := preload("res://assets/art/n_office_stage2/交互五/新对话框（无勾）_solid.PNG")
## R2.8 护士收尾两句：换成 IMG_2736（用户指定），仍旧上下左右颠倒——
## 素材尾巴在右上，颠倒后落在左下，与原来有勾气泡颠倒后的方向一致。
const TEX_BUBBLE_CHECK := preload("res://assets/art/n_office_stage2/交互六/IMG_2736.PNG")
const TEX_BUBBLE_FINAL := preload("res://assets/art/n_office_stage2/交互六/IMG_2736.PNG")
const TEX_HAND_HELD := preload("res://assets/art/n_office_stage2/交互四/IMG_2724.PNG")
const TEX_HAND_OPEN := preload("res://assets/art/n_office_stage2/交互四/IMG_2718.PNG")

## 柜子格：手格从右格滑到左格的距离（右格 x − 左格 x）
const SLIDE_DX := CELL_RIGHT.position.x - CELL_LEFT.position.x

# ---------------------------------------------------------------- 握手稿（IMG_2724）站位
#
# 用户要求：两只手整体放大，爸爸手最左那条轮廓线紧贴画框，不能漏灰缝。
# 握手稿 554×720，墨线 alpha 包围盒最左列 x=8（实测，不是透明边距）。
# 统一放大到 1.10：右格会裁掉右侧一小段胳膊，左格则几乎铺满；
#  tops/bottom 各裁进框条 71px，稿子上沿/下沿的硬裁口也被框条盖住。
# 左线向框条里塞 4px，避免抗锯齿留下一条灰边。
const HAND_ART_SCALE := 1.1
const HAND_ART_INK_X := 8.0
const HAND_ART_TUCK := 4.0
## 右格/左格共用同一个本地 x：右格 = 本值 + SLIDE_DX，正好都咬住各自左框。
const HAND_ART_X := CELL_LEFT.position.x - HAND_ART_INK_X * HAND_ART_SCALE - HAND_ART_TUCK
const HAND_ART_Y := CELL_LEFT.position.y + (CELL_LEFT.size.y - 720.0 * HAND_ART_SCALE) / 2.0

# ---------------------------------------------------------------- 关底手部素材
#
# IMG_2733（爸爸的手+胳膊）顶端是**硬裁断**的，必须藏进画框上沿的框条里，
# 否则袖口上方会留一条白缝（用户截图）。按贴图 alpha 包围盒量：
# 素材 397×447、内容 x 26..370 / y 0..432，原点在左上（centered=false）。
#   scale 0.90 @ (390,60)  → 顶边 y=60，离左格洞口上沿（y=34）差 26px ← 白缝
#   scale 0.97 @ (382.3,32) → 顶边 y=32（压进框条 2px），手不挪位
# 放大的锚点取「手指抓床栏那一点」贴图坐标 (110,400)，所以手的位置一点不变：
#   390 + 110×(0.90−0.97) = 382.3，60 + 400×(0.90−0.97) = 32
# 改其中一个数就必须按这个锚点重算另一个。
const DAD_HAND_ANCHOR := Vector2(110.0, 400.0)

## 关底：手向右上抽走的位移与时长（位移 + 淡出同一段）
const HAND_WITHDRAW_OFFSET := Vector2(78.0, -58.0)
const HAND_WITHDRAW_TIME := 2.2

var _started: bool = false
var _ended: bool = false
var _busy: bool = false
var _t: float = 0.0
var _kite_home: Vector2 = Vector2.ZERO
var _kite2_home: Vector2 = Vector2.ZERO
var _child_home_scale: Vector2 = Vector2.ONE
var _hand_guard: Node2D = null
## 关底父亲的手在场景里的原位（抽走动画从这儿起）
var _dad_hand_home: Vector2 = Vector2.ZERO


func _ready() -> void:
	LevelDirector.set_level_presenter(_bubble)
	_bubble.set_font_size(24)
	_kite_home = _kite_root.position
	_kite2_home = _kite2.position
	_child_home_scale = _child_art.scale
	# 开场第一帧之前就把线尖钉进燕尾；断线替身用同一组接点，交接时不会跳。
	_seat_window_kite()
	_kite_fly.position = _kite_home
	_kite_fly.rotation = 0.0
	_kite_fly.visible = false
	_kite_broken.visible = false
	_devices.modulate.a = 0.0
	_nurse.modulate.a = 0.0
	_nurse.visible = false
	_hand_art2.visible = false
	_dad_hand.visible = true
	_dad_hand_home = _dad_hand.position
	_black.color.a = 1.0
	_show_only(_window)

	LevelDirector.interact_completed.connect(_on_completed)
	LevelDirector.interact_answered.connect(_on_answered)
	# R2.3 的「出现示数」钉在点下仪器的那一帧（step_advanced = 第一步刚做完），
	# 台词是 prop 念完 completion_lines 才 finish 的 —— 挂在 completed 上就迟了整段台词。
	if _machine != null and not _machine.step_advanced.is_connected(_on_machine_step):
		_machine.step_advanced.connect(_on_machine_step)

	_place_for_save()
	_play_intro()
	set_process(true)


func _process(delta: float) -> void:
	_t += delta
	# 窗外的风筝在抖（提示词 R2.1「风筝是在动的」，草图 image1 就是一只在风里的燕）
	if _window.visible:
		_kite_root.position = _kite_home \
				+ Vector2(sin(_t * 2.3) * 3.0, sin(_t * 3.1) * 4.0)
		_kite_root.rotation = sin(_t * 1.7) * 0.02
	# 天空格里那只：抖得轻一点（它已经是"挂在天上"的东西，不是在被放）
	if _sky.visible or _cab.visible:
		_kite2.position = _kite2_home \
				+ Vector2(sin(_t * 1.9) * 2.4, sin(_t * 2.6) * 2.8)
	# 糖糖的胸口：呼吸机在给她送气，4‰ 的纵向起伏
	if _ward.visible and _child_art != null:
		_child_art.scale.y = _child_home_scale.y * (1.0 + sin(_t * 0.82) * 0.004)


# ---------------------------------------------------------------- 存档 / 重进
#
# 读档回来不会重演已经过去的那几幕，所以整幕直接摆到最后一次做过的地方。
func _any_done() -> bool:
	for id in [&"ng02a_machine", &"ng02a_nurse", &"ng02a_hand", &"ng02a_jar"]:
		if GameGlobal.is_interact_done(id, 2):
			return true
	return false


func _all_done() -> bool:
	for id in [&"ng02a_machine", &"ng02a_nurse", &"ng02a_hand", &"ng02a_jar"]:
		if not GameGlobal.is_interact_done(id, 2):
			return false
	return true


func _place_for_save() -> void:
	var done_nurse := GameGlobal.is_interact_done(&"ng02a_nurse", 2)
	var done_hand := GameGlobal.is_interact_done(&"ng02a_hand", 2)
	var done_jar := GameGlobal.is_interact_done(&"ng02a_jar", 2)
	var done_machine := GameGlobal.is_interact_done(&"ng02a_machine", 2)
	if _all_done():
		_show_only(_final)
		_bubble.set_style(TEX_BUBBLE_FINAL)
		_bubble.set_box(BOX_DAD_FINAL)
		return
	if done_jar or done_hand:
		_show_only(_cab)
		_slider.position.x = 0.0
		_hand_cell_bg.scale = HAND_BG_SCALE_L
		_hand_cell_art.position = HAND_ART_POS_L
		_hand_cell_art.scale = Vector2(HAND_ART_SCALE, HAND_ART_SCALE)
		_cab_cell.modulate.a = 1.0
		_cab_sky_left.visible = false
		_bubble.set_style(TEX_BUBBLE_NONE)
		_bubble.set_box(BOX_JAR)
		_bubble.set_font_size(24)
		return
	if done_nurse:
		_show_only(_sky)
		_hand_art.visible = false
		_hand_art2.visible = true
		_bubble.set_style(TEX_BUBBLE_TAIL)
		_bubble.set_box(BOX_DAD_SKY)
		_bubble.set_font_size(23)
		return
	if done_machine:
		_show_only(_ward)
		_dad_art.visible = false
		_devices.modulate.a = 1.0
		_vent_text.visible = true
		_mon_text.visible = true
		_nurse.visible = true
		_nurse.modulate.a = 1.0
		_bubble.set_style(TEX_BUBBLE_NURSE, true, false, Vector2(58.0, 40.0))
		_bubble.set_box(BOX_NURSE_WARD)
		_bubble.set_font_size(24)
		return


func _play_intro() -> void:
	if _started:
		return
	_started = true
	if _any_done():
		_black.color.a = 0.0
		LevelDirector.release_intro_now()
		if _all_done():
			# 存档正停在关底那一帧：演出没有重放，直接把"本关结束"补上
			await _wait(0.6)
			await _coda(true)
		return
	await _play_window()
	await _to_ward()
	# 台词与器材都走完才把手交给玩家 —— 机器的点击要落在「器材已经摆好」的画面上
	await LevelDirector.play_lines(_lines([[L_R2_2_A, 3.0, 1.2], [L_R2_2_B, 3.0, 2.4]]))
	await _reveal_devices()
	LevelDirector.release_intro_now()


# ---------------------------------------------------------------- 第一幕：窗外
func _play_window() -> void:
	_show_only(_window)
	_black.color.a = 1.0
	AudioDirector.play_sfx(&"ng_wind_out", -17.0)
	await _wait(0.9)
	_black_to(0.0, 0.7)
	# 风筝在窗格里飞（抖动由 _process 负责），给它一点时间被看见
	await _wait(KITE_FLY)
	if not is_inside_tree():
		return
	# 断线：画面上只保留一份「风筝+连着的半截线」（IMG_2712）——
	# 原 KiteRoot 当场整组退场，由同版式的 KiteFly 接替从右飞走；
	# 断掉的下半截（IMG_2713）向左下飘、同时淡出，落幕后收掉，不留残层。
	AudioDirector.play_sfx(&"ng_reel", -22.0)
	_kite_root.visible = false
	_kite_broken.visible = true
	_kite_broken.modulate.a = 1.0
	# 断线只换贴图（2711 → 2712），接点必须完全一样；替身的线/燕尾仍同属
	# KiteFly 这个父节点，后面 tween 只动父节点，因此飞走途中也不会分离。
	_seat_window_kite()
	_kite_fly.visible = true
	_kite_fly.position = _kite_root.position
	_kite_fly.rotation = _kite_root.rotation
	var fly := create_tween().set_parallel(true)
	fly.tween_property(_kite_fly, "position", _kite_fly.position + Vector2(640.0, -150.0), 1.5) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	fly.tween_property(_kite_fly, "rotation", 0.34, 1.5)
	var drop := create_tween().set_parallel(true)
	drop.tween_property(_kite_broken, "position", _kite_broken.position + Vector2(-110.0, 150.0), KITE_TAIL) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	drop.tween_property(_kite_broken, "modulate:a", 0.0, KITE_TAIL)
	drop.chain().tween_callback(_kite_broken.hide)
	await _wait(KITE_TAIL)


func _to_ward() -> void:
	await _black_swap(_ward)
	_bubble.set_style(TEX_BUBBLE_DAD, false, false, Vector2(46.0, 26.0))
	_bubble.set_box(BOX_DAD_WARD)
	_bubble.set_font_size(23)


## 左格：爸爸的立绘淡出，器材渐变浮现（提示词 R2.2「左边格是器材（左边渐变切换）」）
func _reveal_devices() -> void:
	if _busy:
		return
	_busy = true
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_dad_art, "modulate:a", 0.0, 0.9) \
			.set_trans(Tween.TRANS_SINE)
	tw.tween_property(_devices, "modulate:a", 1.0, 1.0) \
			.set_trans(Tween.TRANS_SINE).set_delay(0.35)
	await tw.finished
	_dad_art.visible = false
	_busy = false


# ---------------------------------------------------------------- 交互流转
func _on_answered(id: StringName, _variant: StringName) -> void:
	if id == &"ng02a_hand":
		_hold_hand()


func _on_completed(id: StringName, _variant: StringName) -> void:
	if _ended:
		return
	match id:
		&"ng02a_machine":
			_alarm_and_nurse()
		&"ng02a_nurse":
			_to_sky()
		&"ng02a_hand":
			_slide_to_cabinet()
		&"ng02a_jar":
			_coda(false)


# ---------------------------------------------------------------- R2.3：点击仪器那一帧，示数浮现
func _on_machine_step(_id: StringName, step: int) -> void:
	if step >= 1:
		_flicker_readings()


# ---------------------------------------------------------------- R2.4 / R2.5：报错 → 护士进格
func _alarm_and_nurse() -> void:
	AudioDirector.play_sfx(&"ng_alarm", -13.0)
	await _wait(0.5)
	_nurse.visible = true
	var tw := create_tween()
	tw.tween_property(_nurse, "modulate:a", 1.0, 0.85) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw.finished
	# 护士的台词用镜像圆气泡（尾巴冲着她），框横跨两格上缘
	_bubble.set_style(TEX_BUBBLE_NURSE, true, false, Vector2(58.0, 40.0))
	_bubble.set_box(BOX_NURSE_WARD)
	_bubble.set_font_size(24)
	LevelDirector.release_settle_now()


## 示数出现/变化的那一下：先亮起来，再轻微起伏（不给"读数在跳"以外的解释）
func _flicker_readings() -> void:
	for s in [_vent_text, _mon_text]:
		if s == null:
			continue
		s.visible = true
		s.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(s, "modulate:a", 1.0, 0.32)
		tw.tween_property(s, "modulate:a", 0.72, 0.22)
		tw.tween_property(s, "modulate:a", 1.0, 0.26)
	AudioDirector.play_sfx(&"ng_beep", -20.0)


func _to_sky() -> void:
	if _busy:
		return
	_busy = true
	await _black_swap(_sky)
	_bubble.set_style(TEX_BUBBLE_TAIL, false, false, Vector2(44.0, 30.0))
	_bubble.set_box(BOX_DAD_SKY)
	_bubble.set_font_size(23)
	_busy = false
	LevelDirector.release_settle_now()


## R2.6：点手 → 右格换成「父亲捧着她的手」（点下去的那一刻就换，不等台词）
##
## 两张画稿的尺寸不一样（张开的手 466×595、捧着 554×720），挂在同一个 sprite 上
## 换贴图会**跳一格大小**，所以两张各自一个节点、各自按右格定高摆好，这里只切显隐。
func _hold_hand() -> void:
	if _hand_art == null or _hand_art2 == null:
		return
	_hand_art.visible = false
	_hand_art2.visible = true
	AudioDirector.play_sfx(&"ng_cloth", -19.0)


# ---------------------------------------------------------------- R2.6 末：手格滑到左边，右格变柜子
#
# 手格（HandCell）本来就按**左格坐标**摆着，Slider.position.x 推到 SLIDE_DX
# 时它正好落在右格里 —— 这就是「滑动」的全部机关。
# 右格比左格窄 182px，所以滑进去的同一段时间里把格内两样东西改成左格尺寸：
#   底图 2719 是纯平的纸白，横向拉伸看不出来（tween 就行）；
#   画稿 2724 不能拉伸，改成「在左格里居中」—— 宽 500 留在 675 的格里，两侧是纸白。
const HAND_BG_SCALE_R := Vector2(493.0 / 546.0, 650.0 / 720.0)
const HAND_BG_SCALE_L := Vector2(675.0 / 546.0, 650.0 / 720.0)
## 两态共用同一站位：右手稿的左线在两格都贴框，不再居中留 87px 灰边。
const HAND_ART_POS_R := Vector2(HAND_ART_X, HAND_ART_Y)
const HAND_ART_POS_L := Vector2(HAND_ART_X, HAND_ART_Y)


func _slide_to_cabinet() -> void:
	if _busy:
		return
	_busy = true
	_show_only(_cab)
	# 起始态 = 天空格最后一帧：左格还是那片天、手格停在右格位置上
	_slider.position.x = SLIDE_DX
	_cab_cell.modulate.a = 0.0
	_cab_sky_left.visible = true
	_hand_cell_bg.scale = HAND_BG_SCALE_R
	_hand_cell_art.position = HAND_ART_POS_R
	_hand_cell_art.scale = Vector2(ART_SCALE, ART_SCALE)
	await _wait(0.15)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_slider, "position:x", 0.0, 1.25) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_hand_cell_bg, "scale", HAND_BG_SCALE_L, 1.25) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_hand_cell_art, "position", HAND_ART_POS_L, 1.25) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	# 右格渐变变柜子（提示词「然后右侧变成【柜子】的格子（渐变变化）」）
	tw.tween_property(_cab_cell, "modulate:a", 1.0, 1.15) \
			.set_trans(Tween.TRANS_SINE).set_delay(0.35)
	await tw.finished
	_cab_sky_left.visible = false
	_bubble.set_style(TEX_BUBBLE_NONE, false, false, Vector2(44.0, 28.0))
	_bubble.set_box(BOX_JAR)
	_bubble.set_font_size(24)
	_busy = false
	LevelDirector.release_settle_now()


# ---------------------------------------------------------------- R2.8 + 收尾
func _coda(instant: bool) -> void:
	if _ended:
		return
	_ended = true
	if not instant:
		AudioDirector.play_sfx(&"ng_alarm", -26.0)
		await _black_swap(_final)
	else:
		_black.color.a = 0.0
	# 爸爸三句：新对话框（IMG_2736）压在左格左上
	_bubble.set_style(TEX_BUBBLE_FINAL, false, false, Vector2(46.0, 26.0))
	_bubble.set_box(BOX_DAD_FINAL)
	_bubble.set_font_size(23)
	await LevelDirector.play_lines(_lines([
		[L_R2_8_A, 3.0, 0.5], [L_R2_8_B, 3.2, 2.4], [L_R2_8_C, 3.2, 2.4]]))
	# 护士提醒探视时间：有勾气泡上下左右颠倒
	await _wait(0.7)
	_bubble.set_style(TEX_BUBBLE_CHECK, false, true, Vector2(44.0, 28.0))
	_bubble.set_box(BOX_NURSE_FINAL)
	_bubble.set_font_size(24)
	await LevelDirector.play_lines(_lines([
		[L_R2_8_N1, 3.4, 0.4], [L_R2_8_N2, 3.0, 2.4]]))
	# 左侧父亲的手：向右上抽走，边走边淡（不是原地淡出）
	await _hand_withdraw()
	# 手走干净之后才叹气（提示词 R2.8「叹气」）
	AudioDirector.play_sfx(&"ng_sigh", -14.0)
	await _wait(0.9)
	AudioDirector.play_sfx(&"ng_steps", -18.0)
	await _wait(0.7)
	AudioDirector.play_sfx(&"ng_door", -20.0)
	_black_to(1.0, 0.9)
	await _wait(1.2)
	LevelDirector.set_level_presenter(null)
	var entry := get_parent()
	if entry != null and entry.has_method("release_finish"):
		entry.call("release_finish")


# ---------------------------------------------------------------- R2.8 手抽走
#
# 提示词 R2.8 原来是「左手慢慢切走」，实际要的是「爸爸把手从床栏上收回去」：
# 原地淡出会看着像素材被擦掉，所以位移与淡出同时跑 —— 手向右上抬起、边走边消，
# 消干净之后才起叹气声（叹气是手离开后的反应，不是淡出的伴奏）。
func _hand_withdraw() -> void:
	if _dad_hand == null:
		return
	_dad_hand.modulate.a = 1.0
	_dad_hand.position = _dad_hand_home
	var tw := create_tween()
	tw.set_parallel(true)
	# 位移：起手就走、越走越缓（像把手轻轻收回去）；淡出：前段还看得见、后段化掉
	tw.tween_property(_dad_hand, "position", _dad_hand_home + HAND_WITHDRAW_OFFSET,
			HAND_WITHDRAW_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(_dad_hand, "modulate:a", 0.0, HAND_WITHDRAW_TIME) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tw.finished
	_dad_hand.visible = false


# ---------------------------------------------------------------- 工具
func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _black_to(a: float, dur: float) -> void:
	var tw := create_tween()
	tw.tween_property(_black, "color:a", a, dur).set_trans(Tween.TRANS_SINE)


func _black_swap(to_act: Node2D) -> void:
	_black_to(1.0, BLACK_IN)
	await _wait(BLACK_IN)
	_show_only(to_act)
	await _wait(BLACK_HOLD)
	_black_to(0.0, BLACK_OUT)
	await _wait(BLACK_OUT)


func _show_only(act: Node2D) -> void:
	for c in _acts.get_children():
		c.visible = c == act


## 按线尖素材坐标反解风筝位置：线尖与燕尾接点在世界空间重合。
## 开场组与断线后的飞走组走同一套算法，避免两份手填坐标各自漂移。
func _seat_window_kite() -> void:
	var pairs: Array = [
		[_kite_root.get_node("Kite"), _kite_root.get_node("String")],
		[_kite_fly.get_node("Art"), _kite_fly.get_node("String")],
	]
	for pair in pairs:
		var kite := pair[0] as Sprite2D
		var line := pair[1] as Sprite2D
		if kite == null or line == null:
			continue
		kite.position = Vector2(
				KITE_STRING_TIP_TEX.x * line.scale.x - KITE_TAIL_TEX.x * kite.scale.x,
				KITE_STRING_TIP_TEX.y * line.scale.y - KITE_TAIL_TEX.y * kite.scale.y)


func _lines(spec: Array) -> Array:
	var out: Array = []
	for row in spec:
		var l := DialogueLine.new()
		l.text = String(row[0])
		l.hold = float(row[1])
		l.delay_before = float(row[2])
		l.big = false
		out.append(l)
	return out
