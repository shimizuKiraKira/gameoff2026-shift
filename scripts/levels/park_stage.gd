class_name ParkStage
extends Node2D
## 关卡自己的「景」：公园这片天。
##
## 它只订阅 LevelDirector 的全局信号，听见对应的 interact_id + variant 就自己演：
##   · fog      —— 雾漫上来（选完雾之后回到选择，雾要散）
##   · bed      —— 太阳落下去 → 天色暗下来 → 月亮升起来 → 草坪上出现一张床（同样会退回去）
##   · wind     —— 风起来了：几条流动的白线扫过画面 + 风声淡入
##                 （正解那张词卡不带 variant，所以这一拍走 else 分支）
##   · snapped  —— 线断了，风筝掉下来，落在草地上
##
## 风筝本身不在开场出现：**线轴第一次真的被转动**（Reel.line_out() > 0）那一刻，
## 它才跟着从线轴上「牵」出来 —— 位置由线的放出量决定，绳子由这里画
## （从线轴出线点一路垂到风筝的尾巴），飘荡时绳子跟着一起摆。
##
## 它不碰交互判定、不写一句台词，也不认识「第几关」——
## 和 SunReveal 一样，属于这一关的美术。

@export var wind_id: StringName = &"mem07_wind"
@export var reel_id: StringName = &"mem07_reel"
@export var variant_fog: StringName = &"fog"
@export var variant_bed: StringName = &"bed"
@export var variant_snapped: StringName = &"snapped"

@export_group("Wind")
## 画几条风线
@export var wind_lines: int = 14
## 风线的整体速度倍率
@export var wind_speed: float = 1.0
## 风起来之后风声淡到多少 dB
@export var wind_db: float = -16.0
## 风起来用多久淡入
@export var wind_fade_in: float = 2.8

@export_group("Kite")
## 线轴（从它身上取「线的起点」，也向它要「线放出来多少」）
@export var reel_path: NodePath = ^"../../Interacts/Reel"
## 出线的点（线轴本地坐标，和 InteractReel.line_from 对得上）
@export var reel_line_offset: Vector2 = Vector2(6.0, -26.0)
## 线还没放出来时风筝在哪儿（贴着线轴，画面右下）
@export var kite_launch: Vector2 = Vector2(806.0, 392.0)
## 线放满之后，风筝在画面右侧的这个位置为中心飘
@export var kite_fly: Vector2 = Vector2(1010.0, 214.0)
## 飘荡范围：两条不同频率的正弦叠起来，再夹进这个框里，永远出不去
@export var kite_box: Rect2 = Rect2(842.0, 126.0, 350.0, 212.0)
@export var sway_x: float = 36.0
@export var sway_y: float = 23.0
@export var kite_scale: float = 0.86
## 线接在风筝的哪儿（风筝本地坐标，向下为正；贴图那根短尾巴就在这个位置）
@export var kite_tail: Vector2 = Vector2(4.0, 48.0)

@export_group("String")
## 松的时候线垂多少（绷紧了几乎没有）
@export var string_sag: float = 26.0
@export var string_segments: int = 20
@export var string_color: Color = Color(1.0, 1.0, 1.0, 0.80)

@export_group("Fall")
## 断线之后没有「被吹远」这回事：牵引力一没，风筝就按重力掉进草坪。
@export var fall_gravity: float = 1250.0
## 空气阻力（每秒吃掉多少速度）
@export var fall_drag: float = 0.55
## 还没停的横风，越掉越弱
@export var fall_wind: float = 130.0
## 纸鸢的飘：左右摆的幅度，同样越掉越弱
@export var fall_flutter: float = 160.0
## 落定在草地上时风筝中心的高度（草地在前景，比那排树低）
@export var kite_ground_y: float = 470.0
## 落地后躺平的角度
@export var kite_rest_rot: float = 0.38
## 落地那一下压扁多少（0 = 不压）
@export var land_squash: float = 0.55

@export_group("Sunset")
## 太阳往下落多远（从进场位置算起的 y 偏移）；落到头之前就淡没了，
## 所以它不会压到那排树上
@export var sun_drop: float = 210.0
## 月亮从多低的地方升上来
@export var moon_rise: float = 96.0
## 床从多高的地方落定
@export var bed_sink: float = 20.0

@export_group("Sky")
## 进场时那层还没散开的云（0 = 一进来就是蓝天）
@export var opening_cloud: float = 0.72

## 掉落用固定子步算：60fps 与 144fps 下轨迹一模一样，
## 触地那一帧也不会因为「一帧跨太远」而被判成一次大反弹。
const FALL_STEP: float = 1.0 / 120.0
## 风线只在屏幕里循环，右边界 = 1280 + 一点余量
const SCREEN_W: float = 1280.0

var _cloud: Sprite2D = null
var _fog_a: Sprite2D = null
var _fog_b: Sprite2D = null
var _night: ColorRect = null
var _moon: Sprite2D = null
var _sun: Sprite2D = null
var _bed: Sprite2D = null
var _kite: Sprite2D = null
var _reel: Node2D = null

var _cloud_k: float = 1.0
var _fog_k: float = 0.0
var _night_k: float = 0.0
var _sun_k: float = 0.0
var _moon_k: float = 0.0
var _bed_k: float = 0.0

var _fog_want: float = 0.0

## 风：_wind_want 是开关，_wind_k 是实际淡入淡出量（指数平滑，反复切也不打结）
var _wind_want: float = 0.0
var _wind_k: float = 0.0
## 风线的状态表（x / y / 长度 / 速度 / 透明度 / 粗细 / 相位）
var _streaks: Array = []
var _rnd: RandomNumberGenerator = RandomNumberGenerator.new()

## 风筝：_kite_on = 已经牵出来了；_kite_k = 出现进度；_line_k = 线放出去多少
var _kite_on: bool = false
var _kite_k: float = 0.0
var _line_k: float = 0.0
## 线断开之后这条绳子归线轴那边画（自己掉在地上），这边不再画
var _string_cut: bool = false
## 当前这一帧的绳子（本地坐标），断线时原样交给线轴去算掉落
var _string_pts: PackedVector2Array = PackedVector2Array()

## 断线之后风筝的那套状态：位置 / 速度 / 角度 / 自转，全部按秒积分
var _falling: bool = false
var _landed: bool = false
var _fall_t: float = 0.0
var _fall_acc: float = 0.0
var _fall_pos: Vector2 = Vector2.ZERO
var _fall_vel: Vector2 = Vector2.ZERO
var _fall_rot: float = 0.0
var _fall_spin: float = 0.0
## 落地后顺着余速蹭出去的那一点，以及落地那一下的压扁
var _land_slide: float = 0.0
var _squash: float = 0.0
var _squash_target: float = 0.0
## 掉落的朝向最接近的「整圈等价角」：结算时只转回这么一点，
## 不会为了对齐 kite_rest_rot 倒着转好几圈（那是另一种「抽搐」）
var _fall_rot_base: float = 0.0

## 「选过床」开关。四拍全部由它起头，各拍自己算进度 ——
## 不排队、不建补间，所以反复选床 / 退回也不会打结。
var _bed_on: bool = false

## 雾的横移、风线的流动、风筝的摆都需要一个持续相位（Node2D 本身没有 t）
var _clock: float = 0.0
var _moon_home: Vector2 = Vector2.ZERO
var _sun_home: Vector2 = Vector2.ZERO
var _bed_home: Vector2 = Vector2.ZERO


func _ready() -> void:
	_cloud = get_node_or_null("OpeningCloud") as Sprite2D
	_fog_a = get_node_or_null("FogA") as Sprite2D
	_fog_b = get_node_or_null("FogB") as Sprite2D
	_night = get_node_or_null("Night") as ColorRect
	_moon = get_node_or_null("Moon") as Sprite2D
	_sun = get_node_or_null("Sun") as Sprite2D
	_bed = get_node_or_null("Bed") as Sprite2D
	_kite = get_node_or_null("Kite") as Sprite2D
	_reel = get_node_or_null(reel_path) as Node2D

	_cloud_k = clampf(opening_cloud, 0.0, 1.0)
	if _moon != null:
		_moon.modulate.a = 0.0
		_moon_home = _moon.position
	if _sun != null:
		_sun_home = _sun.position
	if _bed != null:
		_bed.modulate.a = 0.0
		_bed_home = _bed.position
	if _night != null:
		_night.modulate.a = 0.0

	# 风筝开场不出现：等线轴真的被转动才牵出来
	if _kite != null:
		_kite.visible = false
		_kite.modulate.a = 0.0
		_kite.position = kite_launch

	_rnd.seed = 20261027
	for i in range(wind_lines):
		_streaks.append(_new_streak(true))

	_restore_from_save()
	_apply(0.0)

	LevelDirector.interact_answered.connect(_on_interact_answered)
	LevelDirector.interact_reverted.connect(_on_interact_reverted)


func _exit_tree() -> void:
	if LevelDirector.interact_answered.is_connected(_on_interact_answered):
		LevelDirector.interact_answered.disconnect(_on_interact_answered)
	if LevelDirector.interact_reverted.is_connected(_on_interact_reverted):
		LevelDirector.interact_reverted.disconnect(_on_interact_reverted)
	# 别把公园的风带进下一关（下一关进场也会收，这里只是收得更干净）
	AudioDirector.fade_wind(-60.0, 0.8)


## 读档回到这一关：已经选过风 → 风照旧在吹；线轴已经转过 → 风筝早就在天上了
func _restore_from_save() -> void:
	if GameGlobal.is_interact_done(wind_id):
		_wind_want = 1.0
		_wind_k = 1.0
		AudioDirector.fade_wind(wind_db, 1.2)


func _on_interact_answered(interact_id: StringName, variant: StringName) -> void:
	if interact_id == wind_id:
		if variant == variant_fog:
			_fog_want = 1.0
		elif variant == variant_bed:
			_bed_on = true
		else:
			# 正解那张卡不带 variant（数据里 option_id = wind、variant 留空），
			# 所以这里不能只认 variant == "wind" —— 以前就是这么写的，
			# 于是「风起来」这一拍其实从来没演过，风筝一直是画面上现成的。
			_start_wind()
	elif interact_id == reel_id and variant == variant_snapped:
		_start_fall()


## 回退：把刚才那一眼演出来的东西收回去（雾散、天亮）
func _on_interact_reverted(interact_id: StringName, variant: StringName) -> void:
	if interact_id != wind_id:
		return
	if variant == variant_fog:
		_fog_want = 0.0
	elif variant == variant_bed:
		_bed_on = false


## 风来了：白线扫过画面 + 风声淡进来。
## 只起头一次 —— 反复选雾 / 选床退回不会让它叠两层。
func _start_wind() -> void:
	if _wind_want > 0.5:
		return
	_wind_want = 1.0
	AudioDirector.fade_wind(wind_db, wind_fade_in)
	AudioDirector.play_sfx(&"wind_gust")


func _process(delta: float) -> void:
	_apply(delta)
	# 只有需要画东西的时候才重绘：这一层平时不该有每帧开销
	if _wind_k > 0.004 or (_kite_on and not _string_cut):
		queue_redraw()


## 风线画在风筝下面（父节点先画，子精灵后画）——
## ParkStage 自己的 _draw 正好夹在 Backdrop（z = -20）和 Kite 之间
func _draw() -> void:
	if _wind_k > 0.004:
		_draw_wind()
	if _kite_on and not _string_cut and _kite_k > 0.004:
		_draw_string()


## 全部目标值都用指数平滑逼近，不建补间 ——
## 雾和夜色可能被反复切（选雾 → 退回 → 选床 → 退回），
## 两条补间抢同一个 alpha 是这套代码里最容易出事的地方。
func _apply(delta: float) -> void:
	_clock += delta
	var t: float = _clock
	var follow: float = Vfx.follow(delta, 2.4)
	_fog_k = lerpf(_fog_k, _fog_want, follow)

	# 床这一支是四拍串行的：太阳落下去 → 天色暗下来 → 月亮升起来 → 床落到草坪上。
	# 「后一拍能不能开工」直接读前一拍**已经到位**的进度，所以顺序是硬保证的：
	# 太阳没落到位，夜不会开始；夜没暗到位，月亮不会出来；月亮没升到位，床不出现。
	_sun_k = lerpf(_sun_k, 1.0 if _bed_on else 0.0, Vfx.follow(delta, 1.5))
	var night_want: float = 1.0 if (_bed_on and _sun_k >= 0.90) else 0.0
	_night_k = lerpf(_night_k, night_want, Vfx.follow(delta, 1.8))
	var moon_want: float = 1.0 if (_bed_on and _night_k >= 0.78) else 0.0
	_moon_k = lerpf(_moon_k, moon_want, Vfx.follow(delta, 1.4))
	var bed_want: float = 1.0 if (_bed_on and _moon_k >= 0.80) else 0.0
	# 床进来时慢一点（有分量），退回时快一点（别留一层鬼影）
	var bed_follow: float = 2.0 if _bed_on else 4.5
	_bed_k = lerpf(_bed_k, bed_want, Vfx.follow(delta, bed_follow))

	# 风：雾散得比它慢，风来得比它快一点
	_wind_k = lerpf(_wind_k, _wind_want, Vfx.follow(delta, 1.1 if _wind_want > 0.5 else 3.2))
	_cloud_k = lerpf(_cloud_k, 0.0, Vfx.follow(delta, 0.9))

	if _cloud != null:
		_cloud.modulate.a = 0.9 * _cloud_k
		_cloud.scale = Vector2.ONE * (1.0 + 0.06 * (1.0 - _cloud_k))

	if _fog_a != null:
		_fog_a.modulate.a = 0.52 * _fog_k
		_fog_a.position.x = 420.0 + sin(t * 0.12) * 26.0
	if _fog_b != null:
		_fog_b.modulate.a = 0.40 * _fog_k
		_fog_b.position.x = 900.0 - sin(t * 0.09) * 22.0

	# 太阳：慢起快落地往下沉，过了 62% 就开始淡 —— 收在树冠上沿以前
	if _sun != null:
		var sink: float = Vfx.ease_in(_sun_k)
		_sun.position = _sun_home + Vector2(-34.0 * sink, sun_drop * sink)
		_sun.scale = Vector2.ONE * (1.0 + 0.08 * sink)
		_sun.modulate.a = 1.0 - Vfx.smooth01(clampf((_sun_k - 0.62) / 0.38, 0.0, 1.0))

	if _night != null:
		_night.modulate.a = 0.62 * _night_k
	# 月亮：自己一条进度，从天边下面升进画面，不再搭夜色的顺风车
	if _moon != null:
		_moon.modulate.a = 0.95 * Vfx.smooth01(_moon_k)
		_moon.position.y = _moon_home.y + moon_rise * (1.0 - Vfx.ease_out(_moon_k))
	# 床：最后一拍才落进草坪，从上方压下来一点点就停
	if _bed != null:
		var settle: float = Vfx.ease_out(_bed_k)
		_bed.modulate.a = _bed_k
		_bed.position.y = _bed_home.y + bed_sink * (1.0 - settle)
		_bed.scale = Vector2.ONE * (0.92 + 0.08 * settle)

	_update_streaks(delta, t)

	if _kite == null:
		return
	if _falling:
		_apply_fall(delta)
		return
	_apply_fly(delta, t)


# ---------------------------------------------------------------- 风筝（在天上）

## 放线上的进度：从线轴那边读，不建信号也不碰它的内部状态。
## 它也是「风筝什么时候出现」的唯一依据 —— 读档回来线已经放出去一半，
## _line_k 一跟上，风筝自然就在半空接着飘。
func _update_line(delta: float) -> void:
	var out: float = 0.0
	if _reel != null and _reel.has_method("line_out"):
		out = float(_reel.call("line_out"))
	if out > 0.002:
		_kite_on = true
	_line_k = lerpf(_line_k, clampf(out, 0.0, 1.0), Vfx.follow(delta, 9.0))


func _apply_fly(delta: float, t: float) -> void:
	_update_line(delta)
	_kite_k = lerpf(_kite_k, 1.0 if _kite_on else 0.0, Vfx.follow(delta, 3.4))
	if _kite_k <= 0.004:
		_kite.visible = false
		return
	_kite.visible = true
	_kite.modulate.a = _kite_k

	var lift: float = Vfx.ease_out(_line_k)
	var p: Vector2 = kite_launch.lerp(kite_fly, lift)
	# 两条不同频率的正弦叠起来：看不出周期，也不会像钟摆那样死板
	var sx: float = sin(t * 0.47) * 0.66 + sin(t * 1.13 + 1.7) * 0.34
	var sy: float = sin(t * 0.61 + 0.9) * 0.62 + sin(t * 1.49 + 2.4) * 0.38
	# 线短的时候不乱摆（风筝才刚离手），放满了才飘得开
	var amp: float = 0.35 * _kite_k + 0.65 * Vfx.smooth01(_line_k)
	p += Vector2(sx * sway_x, sy * sway_y) * amp
	p.x = clampf(p.x, kite_box.position.x, kite_box.end.x)
	p.y = clampf(p.y, kite_box.position.y, kite_box.end.y)
	_kite.position = p

	# 顺风微倾：往右飘的时候头压低一点，再加上一点点自己的呼吸
	_kite.rotation = 0.11 * sx * amp + 0.03 * sin(t * 1.7)
	_kite.scale = Vector2.ONE * (kite_scale * lerpf(0.62, 1.0, _kite_k)
			* (1.0 + 0.015 * sin(t * 1.9)))


# ---------------------------------------------------------------- 绳子

## 线的起点（本地）：线轴的出线点
func _anchor() -> Vector2:
	if _reel != null:
		return to_local(_reel.global_position + reel_line_offset)
	return reel_line_offset


## 线接在风筝的那一点（本地）：随风筝的角度一起转
func _kite_tail_point() -> Vector2:
	return _kite.position + (kite_tail * kite_scale).rotated(_kite.rotation)


## 线：从线轴出线点垂到风筝尾巴。松的时候垂得多，绷紧了几乎是一条直线。
func _draw_string() -> void:
	var from: Vector2 = _anchor()
	var to: Vector2 = _kite_tail_point()
	var sag: float = (string_sag * (1.0 - Vfx.smooth01(_line_k)) + 3.0) * _kite_k
	var n: int = maxi(string_segments, 4)
	_string_pts = PackedVector2Array()
	for i in range(n + 1):
		var k: float = float(i) / float(n)
		var p: Vector2 = from.lerp(to, k)
		p.y += sin(k * PI) * sag
		# 被风吹着的一点点抖：越靠风筝那头越明显（手是稳的）
		p.x += sin(_clock * 1.9 + k * 4.2) * 1.7 * k * _line_k
		p.y += sin(_clock * 2.7 + k * 3.1) * 1.1 * k * _line_k
		_string_pts.append(p)

	var a: float = string_color.a * _kite_k
	draw_polyline(_string_pts, Color(0.10, 0.14, 0.18, 0.16 * _kite_k), 2.6, true)
	draw_polyline(_string_pts, Color(string_color.r, string_color.g, string_color.b, a), 1.6, true)


# ---------------------------------------------------------------- 风线

func _new_streak(anywhere: bool) -> Dictionary:
	var len_px: float = _rnd.randf_range(120.0, 310.0)
	var x: float = _rnd.randf_range(0.0, SCREEN_W) if anywhere else -len_px
	return {
		"x": x,
		"y": _rnd.randf_range(66.0, 424.0),
		"len": len_px,
		"spd": _rnd.randf_range(210.0, 470.0),
		"a": _rnd.randf_range(0.26, 0.55),
		"w": _rnd.randf_range(2.0, 3.6),
		"ph": _rnd.randf_range(0.0, TAU),
	}


## 风线往右流动：出了右边界就从左边重来一条（位置 / 长度都重抽）
func _update_streaks(delta: float, _t: float) -> void:
	if _wind_k <= 0.004:
		return
	var gain: float = 0.55 + 0.45 * _wind_k
	for i in range(_streaks.size()):
		var s: Dictionary = _streaks[i]
		s["x"] = float(s["x"]) + float(s["spd"]) * wind_speed * gain * delta
		if float(s["x"]) > SCREEN_W + float(s["len"]):
			_streaks[i] = _new_streak(false)
		else:
			_streaks[i] = s


## 几条流动的白线：每条的透明度在两端收细（中间最亮），像风吹过的痕迹
func _draw_wind() -> void:
	const SEGS := 6
	for s in _streaks:
		var x0: float = float(s["x"])
		var y0: float = float(s["y"])
		var len_px: float = float(s["len"])
		var ph: float = float(s["ph"])
		var w: float = float(s["w"])
		var base_a: float = float(s["a"]) * _wind_k
		if base_a <= 0.004:
			continue
		var pts := PackedVector2Array()
		for j in range(SEGS + 1):
			var k: float = float(j) / float(SEGS)
			pts.append(Vector2(
					x0 + len_px * k,
					# 一条略微上扬的弧 + 一层很慢的起伏：不是一根直尺
					y0 + sin(ph + k * 2.6 + _clock * 0.55) * 3.2 - 7.0 * sin(k * PI)))
		for j in range(SEGS):
			var k: float = (float(j) + 0.5) / float(SEGS)
			var a: float = base_a * sin(k * PI)
			if a <= 0.002:
				continue
			# 浅蓝天空上一条纯白细线是看不见的（白压白），所以分三层：
			# 一道冷影打底 → 一圈柔白晕 → 一条白芯。
			# 影子给轮廓，白芯给「白色线条」这件事本身。
			draw_line(pts[j], pts[j + 1], Color(0.40, 0.53, 0.66, a * 0.55), w + 2.6, true)
			draw_line(pts[j], pts[j + 1], Color(1.0, 1.0, 1.0, a * 0.45), w + 3.4, true)
			draw_line(pts[j], pts[j + 1], Color(1.0, 1.0, 1.0, minf(a * 1.15, 0.85)), w, true)


# ---------------------------------------------------------------- 断线 → 掉落

## 断线的那一刻：风筝的牵引力没了，只剩这一阵还没停的风。
## 先把「刚才那根还连着的线」原样交给线轴，让它在手底下散开、掉到草地上 ——
## 交接的是同一串点，所以画面上看不到接缝。
func _start_fall() -> void:
	if _falling or _kite == null:
		return
	_falling = true
	_string_cut = true
	# 线交出去之后这一层不再画它：必须立刻重绘一次，否则最后那一帧的线会留在画面上
	queue_redraw()
	_hand_string_over()
	_fall_t = 0.0
	_fall_acc = 0.0
	_fall_pos = _kite.position
	_fall_vel = Vector2(72.0, -42.0)
	_fall_rot = _kite.rotation
	_fall_spin = 0.55
	_landed = false
	_land_slide = 0.0


## 把绳子交给线轴：它那边有质點 + 段长约束，掉下去才会堆成一根线，而不是一条补间曲线
func _hand_string_over() -> void:
	if _reel == null or not _reel.has_method("detach_string"):
		return
	if _string_pts.size() < 2:
		return
	var world := PackedVector2Array()
	for p in _string_pts:
		world.append(to_global(p))
	_reel.call("detach_string", world)


## 掉落：固定 1/120s 子步积分。以前按帧 delta 直接积，
## 掉帧时一帧能跨过地面 —— 于是同一帧里被判定成「触地 → 反弹 → 再触地」，
## 风筝就在草地上高频地一上一下，看起来像抽搐。
func _apply_fall(delta: float) -> void:
	_fall_acc = minf(_fall_acc + delta, FALL_STEP * 8.0)
	while _fall_acc >= FALL_STEP:
		_fall_acc -= FALL_STEP
		_fall_substep(FALL_STEP)

	# 压扁量走指数平滑，不瞬间赋值：触地那一下只是「快速压下去」，
	# 不是一帧之内把缩放跳过去（那也是一次看得见的抽动）。
	_squash = lerpf(_squash, _squash_target, Vfx.follow(delta, 22.0))
	_squash_target = lerpf(_squash_target, 0.0, Vfx.follow(delta, 6.0))

	_kite.visible = true
	_kite.modulate.a = 1.0
	_kite.position = _fall_pos
	_kite.rotation = _fall_rot
	_kite.scale = Vector2(kite_scale * (1.0 + 0.09 * _squash),
			kite_scale * (1.0 - 0.13 * _squash))


func _fall_substep(h: float) -> void:
	_fall_t += h
	if _landed:
		# 躺在草地上：转正到躺平的姿势，顺着余速再蹭一小段就停
		_fall_rot = lerpf(_fall_rot, _fall_rot_base + kite_rest_rot, Vfx.follow(h, 6.0))
		_fall_pos.x += _land_slide * h
		_land_slide = lerpf(_land_slide, 0.0, Vfx.follow(h, 5.0))
		return

	# 横风与纸鸢自己的一摆一摆，都随下落衰减
	var wind: float = fall_wind * exp(-1.7 * _fall_t)
	var flutter: float = sin(_fall_t * 5.2) * fall_flutter * exp(-1.0 * _fall_t)
	_fall_vel.y += fall_gravity * h
	_fall_vel.x += (wind + flutter) * h
	_fall_vel *= maxf(1.0 - fall_drag * h, 0.0)
	_fall_pos += _fall_vel * h
	_fall_spin = lerpf(_fall_spin, 0.95, Vfx.follow(h, 1.6))
	_fall_rot += _fall_spin * h
	if _fall_pos.y >= kite_ground_y:
		_touch_grass()


## 触到草地：还有劲就弹一下（一次比一次小），劲不够了就直接躺住。
## 只有一记像样的反弹才算「弹」，剩下的小碎步直接收 —— 否则会在草面上
## 蹭出一串几乎看不见、但一直在动的抖动。
func _touch_grass() -> void:
	_fall_pos.y = kite_ground_y
	var impact: float = _fall_vel.y
	if impact > 320.0:
		_fall_vel.y = -impact * 0.24
		_fall_vel.x *= 0.55
		_fall_spin *= -0.30
		_squash_target = clampf(impact / 1400.0, 0.25, 1.0)
		return
	_landed = true
	_land_slide = _fall_vel.x * 0.35
	_fall_vel = Vector2.ZERO
	_squash_target = land_squash
	# 结算到「最接近的整圈」：只把这一点点角度转回来，不会倒着转好几圈
	_fall_rot_base = roundf(_fall_rot / TAU) * TAU
