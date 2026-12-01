class_name BedroomStage
extends Node2D
## 第三大关「睡吧」的景。
##
## 它只做「这间屋子怎么变」，不判断对错、不认识交互 id 之外的东西：
##   · 三层视差（背景 ±4 / 中景 ±6 / 前景 ±8）+ 一段极轻的呼吸（`_sway`）——
##     只是呼吸，不是晃镜头；交互层（`SwayFollower`）取的是同一段呼吸，不另起一条曲线
##   · 暖黄 → 浅金 → 低饱和白 → ICU 冷白：颜色跟着流程一段一段退
##   · 墙上的床栏影、被子一角变成白被单、冷光渗进来
##   · 小熊自己进怀里、被子自己盖到肩下（策划书 3:10–3:45「由系统完成」）
##
## 台灯已经撤掉了（它悬在画面正中太抢眼，而且光晕是全画面最亮的一块）——
## 屋里那层暖黄改由 `Grade/Paper` 与背景本身承担，「关灯」那一下只留开关的动作。
##
## 进度只认 GameGlobal 里「哪几件已经做完」—— 读档回来也能把画面摆回同一步，
## 不需要存档额外记景。

## 这一关的六段，顺序与 LevelData.interact_order 一致
const STEPS: Array[StringName] = [
	&"mem08_towel", &"mem08_medicine", &"mem08_words",
	&"mem08_wind", &"mem08_lamp", &"mem08_sleep",
]

## 景深：同一次呼吸按「离镜头多远」分给各层。
## 交互层（`SwayFollower`）也从这里取 —— 两侧用同一套数字才对得上。
const DEPTH_FAR := 0.4
const DEPTH_RAIL := 0.5
const DEPTH_MID := 0.7
const DEPTH_FORE := 1.0

@export_group("Parallax")
## 鼠标推到画面边缘时，各层各偏多少像素（策划书 2.2：±4 / ±6 / ±8）
@export var parallax_far: Vector2 = Vector2(4.0, 3.0)
@export var parallax_mid: Vector2 = Vector2(6.0, 4.0)
@export var parallax_fore: Vector2 = Vector2(8.0, 6.0)
## 呼吸感的幅度与频率（躺着看天花板的轻微起伏）
@export var breathe_px: float = 2.2
@export var breathe_hz: float = 0.16

@export_group("Warmth")
## 开场那层暖黄（0 = 完全不压色）
@export_range(0.0, 0.4, 0.01) var warm_start: float = 0.20
## 吃完药之后的浅金
@export_range(0.0, 0.4, 0.01) var warm_mid: float = 0.11
## 白化之后残留的一点点（0 = 纯白）
@export_range(0.0, 0.4, 0.01) var warm_end: float = 0.04

@export_group("Reality")
## ICU 冷光的峰值。那张图是加法混合，开到 1.0 会在墙上烧出一大块白，
## 和窗、画框、妈妈的肩抢在一起 —— 0.7 上下才像「有光渗进来」，不像贴了张白纸。
@export_range(0.0, 1.0, 0.01) var icu_peak: float = 0.72
## 白版背景化过去要多久（从开始化到完全化开）
@export var bg_dissolve: float = 5.4
## 白版推迟多久开始化 —— 等房间先亮起来一点，化过去才看不见「有一层在动」
@export var bg_dissolve_delay: float = 1.8

@onready var backdrop: Sprite2D = $Backdrop
## 同一间屋子的「白版」，叠在背景上面靠 alpha 化过去。
## 以前是 `backdrop.texture = 白版` 硬换 —— 换的那一帧窗帘、画框、墙线整片消失。
@onready var backdrop_white: Sprite2D = $Backdrop/BackdropWhite
@onready var rail_shadow: Sprite2D = $RailShadow
@onready var mid: Node2D = $Mid
@onready var fore: Node2D = $Fore
@onready var icu_light: Sprite2D = $Mid/IcuLight
@onready var mother_hand: Sprite2D = $Mid/MotherHand
@onready var sheet_corner: Sprite2D = $Fore/SheetCorner
@onready var bear: Sprite2D = $Fore/Bear
@onready var grade: ColorRect = $Grade/Paper

var _t: float = 0.0
## 这一帧的呼吸偏移（只有上下）。背景四层各取一份，交互层取的是同一份
var _sway: Vector2 = Vector2.ZERO
var _mouse: Vector2 = Vector2.ZERO
var _mid_base: Vector2 = Vector2.ZERO
var _fore_base: Vector2 = Vector2.ZERO
var _rail_base: Vector2 = Vector2.ZERO

var _warm: float = 0.0
var _white: float = 0.0
var _icu: float = 0.0
var _rail: float = 0.0
var _warm_tw: Tween = null
var _white_tw: Tween = null
var _icu_tw: Tween = null
var _rail_tw: Tween = null

var _doll_done: bool = false
var _white_done: bool = false


func _ready() -> void:
	_mid_base = mid.position
	_fore_base = fore.position
	_rail_base = rail_shadow.position

	icu_light.texture = Stage3Assets.tex(Stage3Assets.ICU_LIGHT)
	rail_shadow.texture = Stage3Assets.tex(Stage3Assets.BEDRAIL_SHADOW)
	sheet_corner.texture = Stage3Assets.tex(Stage3Assets.SHEET_CORNER)
	bear.texture = Stage3Assets.tex(Stage3Assets.BEAR)
	backdrop_white.texture = Stage3Assets.tex(Stage3Assets.BG_WHITE)

	icu_light.modulate.a = 0.0
	rail_shadow.modulate.a = 0.0
	sheet_corner.modulate.a = 0.0
	bear.modulate.a = 0.0
	bear.scale = Vector2(0.86, 0.86)
	backdrop_white.modulate.a = 0.0

	_warm = warm_start
	_apply_grade()

	LevelDirector.interact_answered.connect(_on_answered)
	LevelDirector.interact_completed.connect(_on_completed)
	LevelDirector.game_restored.connect(_on_restored)
	_apply_progress_look(false)


func _process(delta: float) -> void:
	_t += delta
	var vp := get_viewport_rect().size
	_mouse = _mouse.lerp(get_viewport().get_mouse_position(), Vfx.follow(delta, 3.2))
	var n: float = 0.0
	if vp.x > 0.0:
		n = clampf((_mouse.x / vp.x - 0.5) * 2.0, -1.0, 1.0)
	var ny: float = 0.0
	if vp.y > 0.0:
		ny = clampf((_mouse.y / vp.y - 0.5) * 2.0, -1.0, 1.0)
	_sway = Vector2(0.0, sin(_t * TAU * breathe_hz) * breathe_px)

	backdrop.position = Vector2(-20.0, -12.0) + Vector2(n, ny) * parallax_far \
			+ layer_offset(DEPTH_FAR)
	rail_shadow.position = _rail_base + Vector2(n, ny) * parallax_far * 0.8 \
			+ layer_offset(DEPTH_RAIL)
	mid.position = _mid_base + Vector2(n, ny) * parallax_mid + layer_offset(DEPTH_MID)
	fore.position = _fore_base + Vector2(n, ny) * parallax_fore + layer_offset(DEPTH_FORE)


# ---------------------------------------------------------------- 景的节奏

## 这一帧的呼吸偏移（不含鼠标视差）。想让别的层跟着屋子一起呼吸就来拿这一份，
## 别在别处再写一条 sin —— 两条独立的曲线过上十几秒就会看出错位。
func sway_offset() -> Vector2:
	return _sway


## 某一层该偏多少：给一个景深权重（`DEPTH_*`），拿同一段呼吸乘上它
func layer_offset(depth: float) -> Vector2:
	return _sway * depth


# ---------------------------------------------------------------- 进度

func progress_step() -> int:
	var n: int = 0
	for id in STEPS:
		if GameGlobal.is_interact_done(id):
			n += 1
	return n


## 按「做到第几段」把画面摆到该有的样子（读档 / 直接进场都走它）
func _apply_progress_look(animated: bool) -> void:
	var step := progress_step()
	_warm = warm_start if step <= 1 else warm_mid
	if step >= 4:
		_doll_done = true
		bear.modulate.a = 1.0
		sheet_corner.modulate.a = 1.0
	if step >= 5:
		_white_done = true
		_warm = warm_end
		_white = 0.40
		_icu = icu_peak
		_rail = 0.0
		backdrop_white.modulate.a = 1.0
		icu_light.modulate.a = _icu
	else:
		backdrop_white.modulate.a = 0.0
		_rail = 0.0 if step < 2 else (0.18 + 0.06 * float(step - 2))
		_icu = 0.0 if step < 3 else minf(0.22 * float(step - 2), icu_peak * 0.7)
		icu_light.modulate.a = _icu
	# 毛巾递过来之后妈妈的手就收回去了（她只是把它送到你额头上）
	mother_hand.modulate.a = 0.0 if step >= 1 else 1.0
	_apply_grade()
	rail_shadow.modulate.a = _rail
	if not animated:
		return


func _on_restored(_level_key: StringName) -> void:
	_apply_progress_look(true)


func _on_answered(interact_id: StringName, _variant: StringName) -> void:
	match interact_id:
		&"mem08_medicine":
			_tween_warm(warm_mid, 3.0)
			_tween_rail(0.16, 4.0)
		&"mem08_words":
			_tween_rail(0.24, 4.5)
			_tween_icu(0.16, 5.0)
		&"mem08_wind":
			_tween_rail(0.30, 6.0)
			_tween_icu(0.34, 8.0)
		&"mem08_lamp":
			_whiten()


func _on_completed(interact_id: StringName, _variant: StringName) -> void:
	if interact_id == &"mem08_wind":
		_tuck_in()
	elif interact_id == &"mem08_towel":
		_withdraw_hand()


## 毛巾放稳之后妈妈把手收回去 —— 后面几段里她只剩声音
func _withdraw_hand() -> void:
	var tw := create_tween().set_parallel(true)
	tw.tween_property(mother_hand, "modulate:a", 0.0, 1.4) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(mother_hand, "position", mother_hand.position + Vector2(46.0, 26.0), 1.6) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


# ---------------------------------------------------------------- 收尾：白化

## 开关按下去之后房间不是变黑，是越来越白（策划书 3:10–3:45）
func _whiten() -> void:
	if _white_done:
		return
	_white_done = true
	_tween_warm(warm_end, 6.0)
	_tween_rail(0.0, 4.0)
	_tween_icu(icu_peak, 8.0)
	var tw2 := create_tween()
	tw2.tween_method(_set_white, _white, 0.80, 9.0) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# 换成「同一间屋子的白版」：不是换贴图，是让白版在这片白里慢慢化上来。
	# 硬换的那一下窗帘、窗框、画框会整片消失 —— 越接近饱和度的后半段越像穿帮。
	var bg_tw := create_tween()
	bg_tw.tween_interval(bg_dissolve_delay)
	bg_tw.tween_property(backdrop_white, "modulate:a", 1.0, bg_dissolve) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await get_tree().create_timer(5.2, false).timeout
	if not is_inside_tree():
		return
	var tw3 := create_tween()
	# 停在 0.40：再高就把最后那句「妈妈说：____」和两张词卡糊掉了
	tw3.tween_method(_set_white, _white, 0.40, 4.0) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## 小熊进怀里、被子盖到肩下：系统自己完成，玩家只需要按一下墙上的开关
func _tuck_in() -> void:
	if _doll_done:
		return
	_doll_done = true
	AudioDirector.play_sfx(&"cloth")
	var tw := create_tween().set_parallel(true)
	tw.tween_property(bear, "modulate:a", 1.0, 1.3)
	tw.tween_property(bear, "position", bear.position + Vector2(0.0, -16.0), 1.6) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var tw2 := create_tween()
	tw2.tween_interval(0.5)
	tw2.tween_property(sheet_corner, "modulate:a", 0.95, 1.6)
	tw2.parallel().tween_property(sheet_corner, "position",
			sheet_corner.position + Vector2(0.0, -22.0), 1.8) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


# ---------------------------------------------------------------- 颜色

func _apply_grade() -> void:
	grade.color = Color(1.0, 0.86, 0.62, _warm)
	var white_rect: ColorRect = $Grade/White
	white_rect.color = Color(1.0, 1.0, 1.0, _white)


func _set_warm(v: float) -> void:
	_warm = v
	_apply_grade()


func _set_white(v: float) -> void:
	_white = v
	_apply_grade()


func _set_rail(v: float) -> void:
	rail_shadow.modulate.a = v


func _set_icu(v: float) -> void:
	icu_light.modulate.a = v


func _tween_warm(to: float, dur: float) -> void:
	if _warm_tw != null and _warm_tw.is_valid():
		_warm_tw.kill()
	_warm_tw = create_tween()
	_warm_tw.tween_method(_set_warm, _warm, to, dur).set_trans(Tween.TRANS_SINE)


func _tween_rail(to: float, dur: float) -> void:
	if _rail_tw != null and _rail_tw.is_valid():
		_rail_tw.kill()
	_rail_tw = create_tween()
	_rail_tw.tween_method(_set_rail, rail_shadow.modulate.a, to, dur) \
			.set_trans(Tween.TRANS_SINE)


func _tween_icu(to: float, dur: float) -> void:
	if _icu_tw != null and _icu_tw.is_valid():
		_icu_tw.kill()
	var from_icu: float = icu_light.modulate.a
	_icu_tw = create_tween()
	_icu_tw.tween_method(_set_icu, from_icu, to, dur).set_trans(Tween.TRANS_SINE)
