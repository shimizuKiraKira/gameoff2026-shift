class_name DoseCapFocus
extends Control
## 拧药瓶盖的特写（第三大关「药和糖」专用，只负责「拧」这一下）。
##
## 为什么要有它：原来是在卧室那张小图上按着瓶盖绕圈 —— 侧面看的盖子在原地打转，
## 更像一张被转动的卡片，不像真在拧。拧盖这个动作的视觉前提是**俯视**：
## 盖顶摊成一个椭圆，手指绕着它走，盖子顺着螺纹一点点爬上来。
## 所以玩家一碰瓶盖，这里就把画面压成一片暖白、只留一只放大的药瓶。
##
## 这一段的规矩：
##   · 只在盖顶的椭圆里按下才算抓住；
##   · 绕椭圆逆时针走（真实螺纹松开的方向），顺时针只会顶一下、不退进度；
##   · 每走满一圈，盖子沿瓶颈上移一截（视觉上也略微变大，像离眼睛更近）；
##   · 累积到 turns_needed 圈，盖底越过瓶口，脱扣上浮、淡出，然后 emit closed。
##
## 它不认识关卡、不认识 InteractData 的其余部分 —— 拧完只喊一声，
## 吃药片 / 吃糖仍然由 InteractDose 接着走。

## 特写收干净了（画面已淡出）。InteractDose 收到它之后才把瓶口当成「开着」。
signal closed
## 盖子脱扣的那一瞬。卧室里那只小盖子要在这时撤掉 ——
## 等到 closed 才撤，特写淡出的那半秒里会看见它还挂在瓶子上。
signal cap_off

## 淡入 / 淡出用时
const IN_DUR := 0.32
const OUT_DUR := 0.46
## 脱扣之后等多久才开始淡出（留时间看盖子浮起来）
const HOLD_AFTER_RELEASE := 0.62

## 要拧几圈才脱扣（策划要求 3–4 圈）
@export var turns_needed: float = 4.0
## 每转一圈，盖子在屏幕上抬多高 —— 与瓶颈高度配合，正好在最后一圈让开瓶口
@export var lift_per_turn: float = 26.0

# ---------------------------------------------------------------- 瓶子几何（1280×720 设计坐标）
#
# 全部按「从斜上方俯视」摆：盖顶是椭圆，盖子是一个被压扁的圆柱，
# 瓶颈接在下面，肩部再往下张开成瓶身。数值改这里，绘制与判定一起跟着变。
#
# 一个容易踩的坑：盖子的轮廓下沿是 C.y + CAP_RY + CAP_WALL（不是 C.y + CAP_WALL），
# 瓶口的前沿要藏在这条线里面，否则盖子还没拧，口就露出来了。

const C := Vector2(640.0, 262.0)      ## 盖顶椭圆的中心（还没抬起来时）
const CAP_RX := 202.0                 ## 盖顶椭圆的横向半径
const CAP_RY := 108.0                 ## 盖顶椭圆的纵向半径（俯视角越平，这个值越小）
const CAP_WALL := 64.0                ## 盖子的侧壁高度（药瓶盖本来就高）
const NECK_RX := 156.0                ## 瓶颈半径
const NECK_RY := 30.0                 ## 瓶口椭圆的纵向半径
const NECK_H := 150.0                 ## 瓶口到瓶肩的距离
const BODY_HW := 300.0                ## 瓶身半宽
const BODY_BOTTOM := 780.0            ## 瓶身下沿（故意超出画面，看不到底）
const SHOULDER_H := 198.0             ## 肩部弧线的竖直跨度

const FIELD_TOP := Color(0.973, 0.966, 0.953)
const FIELD_LOW := Color(0.934, 0.926, 0.911)
const GLASS := Color(0.72, 0.55, 0.34)
const GLASS_LIT := Color(0.95, 0.82, 0.62)
const GLASS_DARK := Color(0.47, 0.33, 0.18)
const CAP_FACE := Color(0.978, 0.975, 0.965)
const CAP_FACE_LOW := Color(0.938, 0.934, 0.920)
const CAP_RIM := Color(0.928, 0.923, 0.908)
const CAP_SIDE := Color(0.900, 0.894, 0.878)
const CAP_SIDE_DARK := Color(0.842, 0.836, 0.820)
const CAP_MARK := Color(0.780, 0.772, 0.756)
const GUIDE := Color(0.45, 0.34, 0.22)

enum Phase { IDLE, IN, TWIST, OUT }

var _phase: int = Phase.IDLE
var _t: float = 0.0
## 已经拧了几圈（0 .. turns_needed）
var _turns: float = 0.0
## 画面上用来画的那一份（跟得稍慢一点，盖子的移动才不会有像素级的抖动）
var _turns_draw: float = 0.0
## 脱扣之后的进度 0..1：盖子继续往上浮、变淡、歪一点
var _release: float = 0.0
## 往「拧紧」方向转时的一点回弹，只是手感反馈
var _wrong: float = 0.0

var _grab: bool = false
var _last_angle: float = 0.0
var _open_sfx: StringName = &""
## 提示的原文 key：暂停里切了语言，回来还要重新取一次词
var _hint_key: String = ""

@onready var _prompt: Label = get_node_or_null("Prompt")


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	visible = false
	set_process(false)
	Loc.language_changed.connect(_on_language_changed)


func _on_language_changed(_code: String) -> void:
	if _prompt != null and not _hint_key.is_empty():
		_prompt.text = Loc.t(_hint_key)


# ---------------------------------------------------------------- 生命周期

## 由 InteractDose 在玩家按下瓶盖时调用。hint 是 InteractData 里那句提示的 key，
## 原样传进来再 Loc.t —— 这样特写里的字和卧室里那句永远是同一句。
func open(hint: String, open_sfx: StringName = &"") -> void:
	if _phase != Phase.IDLE:
		return
	_open_sfx = open_sfx
	_hint_key = hint
	_turns = 0.0
	_turns_draw = 0.0
	_release = 0.0
	_wrong = 0.0
	_grab = false
	_t = 0.0
	_phase = Phase.IN

	visible = true
	modulate.a = 0.0
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	if _prompt != null:
		_prompt.text = Loc.t(hint)
		_prompt.modulate.a = 0.0
	set_process(true)
	queue_redraw()

	var tw := create_tween()
	tw.tween_interval(0.10)
	tw.tween_property(self, "modulate:a", 1.0, IN_DUR) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_callback(_on_faded_in)


func _on_faded_in() -> void:
	if _phase != Phase.IN:
		return
	_phase = Phase.TWIST
	# 玩家如果是「按住不放」进来的，手还按着 —— 直接接上，不用再按一次
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		var p := _design_pos(get_local_mouse_position())
		if _cap_hit(p):
			_grab = true
			_last_angle = _angle_at(p)


## 暂停 / 读档前把手松开（否则树一停，收不到松开事件，手一直黏在盖子上）
func release_grab() -> void:
	_grab = false


# ---------------------------------------------------------------- 输入

func _gui_input(event: InputEvent) -> void:
	if _phase != Phase.TWIST:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			if _cap_hit(_design_pos(mb.position)):
				_grab = true
				_last_angle = _angle_at(_design_pos(mb.position))
				accept_event()
		elif _grab:
			_grab = false
			accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _grab:
			_drag_to(_design_pos(mm.position))
			accept_event()
		else:
			mouse_default_cursor_shape = \
					Control.CURSOR_DRAG if _cap_hit(_design_pos(mm.position)) else Control.CURSOR_ARROW


## 玩家绕着椭圆走了一步：把角度差折算成圈数。
## 屏幕上逆时针 = 角度变小 = 松开方向，所以这里只吃负的 delta。
func _drag_to(p: Vector2) -> void:
	var pivot := _cap_center()
	var rx := _rx_now()
	var ry := _ry_now()
	var d := p - pivot
	var nx := d.x / maxf(rx, 1.0)
	var ny := d.y / maxf(ry, 1.0)
	# 贴着圆心的地方角度会乱跳（手一动就转好几圈），留一圈死区
	if Vector2(nx, ny).length() < 0.20:
		return
	var a := atan2(ny, nx)
	var delta := wrapf(a - _last_angle, -PI, PI)
	_last_angle = a
	# 一次事件转过 34° 以上只可能是切窗口 / 手离开窗口又按回来，不算
	if absf(delta) > 0.6:
		return

	if delta < 0.0:
		_turns = minf(_turns - delta / TAU, turns_needed)
		if _turns >= turns_needed - 0.0001:
			_turns = turns_needed
			_release_cap()
	else:
		# 拧紧的方向：只让盖子轻轻顶一下，进度不倒退（不惩罚）
		_wrong = minf(_wrong + delta, 0.55)


func _angle_at(p: Vector2) -> float:
	var d := p - _cap_center()
	return atan2(d.y / maxf(_ry_now(), 1.0), d.x / maxf(_rx_now(), 1.0))


## 盖子的可抓范围：按整个「盖顶 + 侧壁」的轮廓算，稍微放宽一点
func _cap_hit(p: Vector2) -> bool:
	var d := p - _cap_center()
	var nx := d.x / (_rx_now() * 1.06)
	var ny := d.y / (_ry_now() * 1.06)
	return nx * nx + ny * ny <= 1.0


# ---------------------------------------------------------------- 每帧

func _process(delta: float) -> void:
	_t += delta
	_turns_draw = lerpf(_turns_draw, _turns, Vfx.follow(delta, 12.0))
	_wrong = lerpf(_wrong, 0.0, Vfx.follow(delta, 8.0))
	if _phase == Phase.OUT:
		_release = minf(_release + delta / 1.15, 1.0)
	_update_prompt(delta)
	queue_redraw()


## 提示只在「还没开始拧」的时候有用。手一转起来它就淡掉 ——
## 一是把画面让给盖子，二是进度弧会从顶上扫过去，压在字上不好看。
func _update_prompt(delta: float) -> void:
	if _prompt == null:
		return
	var want: float = 0.0
	if _t > 0.10 + IN_DUR * 0.7:
		want = 0.82 * (1.0 - Vfx.smooth01(clampf(_turns / 0.55, 0.0, 1.0)))
	_prompt.modulate.a = move_toward(_prompt.modulate.a, want, delta * 1.8)


# ---------------------------------------------------------------- 脱扣

func _release_cap() -> void:
	if _phase != Phase.TWIST:
		return
	_phase = Phase.OUT
	_grab = false
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	if not _open_sfx.is_empty():
		AudioDirector.play_sfx(_open_sfx)
	cap_off.emit()

	# 先让玩家看盖子浮起来，再把整片画面淡掉
	var out := create_tween()
	out.tween_interval(HOLD_AFTER_RELEASE)
	out.tween_property(self, "modulate:a", 0.0, OUT_DUR) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	out.tween_callback(_on_closed)


func _on_closed() -> void:
	visible = false
	set_process(false)
	_phase = Phase.IDLE
	closed.emit()


# ---------------------------------------------------------------- 几何小工具

func _mouth_y() -> float:
	return C.y + CAP_WALL


## 盖子往上抬了多少（屏幕像素）。最后一圈之后还要继续浮一段。
func _lift_px() -> float:
	return lift_per_turn * _turns_draw + 150.0 * Vfx.smooth01(_release)


func _cap_scale() -> float:
	return 1.0 + 0.05 * (_turns_draw / maxf(turns_needed, 0.01))


func _rx_now() -> float:
	return CAP_RX * _cap_scale()


func _ry_now() -> float:
	return (CAP_RY + CAP_WALL * 0.5) * _cap_scale()


## 手的圆心：取整个盖子的视觉中心（盖顶椭圆下移半个侧壁），跟随盖子一起上升。
## 用「当前」位置而不是初始位置 —— 玩家的手腕是绕着看得见的盖子走的。
func _cap_center() -> Vector2:
	return Vector2(C.x + 26.0 * _release,
			C.y - _lift_px() + CAP_WALL * 0.5 + 1.5 * sin(_wrong * 9.0))


## 控件坐标 → 设计坐标（画布按 1280×720 排，窗口大小变了整体缩放）
func _design_pos(p: Vector2) -> Vector2:
	var k: float = maxf(size.x, 1.0) / 1280.0
	var origin := Vector2(size.x * 0.5 - 640.0 * k, size.y * 0.5 - 360.0 * k)
	return (p - origin) / k


func _sstep(a: float, b: float, x: float) -> float:
	return Vfx.smooth01(clampf((x - a) / maxf(b - a, 0.0001), 0.0, 1.0))


func _ellipse_pts(cen: Vector2, rx: float, ry: float, seg: int,
		tilt: float = 0.0, pivot: Vector2 = Vector2.ZERO, dy: float = 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(seg):
		pts.append(_cap_pt(TAU * float(i) / float(seg), rx, ry, cen, dy, tilt, pivot))
	return pts


## 椭圆上的一段弧（a0 → a1）。0 / PI 之间取的正好是朝向观众的那半圈。
func _arc_pts(cen: Vector2, rx: float, ry: float, a0: float, a1: float,
		seg: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(seg + 1):
		var a: float = lerpf(a0, a1, float(i) / float(maxi(seg, 1)))
		pts.append(cen + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


## 椭圆上的一个点。tilt 用于「脱扣之后盖子歪一下」：整枚盖子绕自己的中心转一点。
func _cap_pt(a: float, rx: float, ry: float, cen: Vector2, dy: float,
		tilt: float, pivot: Vector2) -> Vector2:
	var p := cen + Vector2(cos(a) * rx, sin(a) * ry + dy)
	if absf(tilt) > 0.0001:
		p = pivot + (p - pivot).rotated(tilt)
	return p


# ---------------------------------------------------------------- 绘制

func _draw() -> void:
	if not visible:
		return
	var k: float = maxf(size.x, 1.0) / 1280.0
	var origin := Vector2(size.x * 0.5 - 640.0 * k, size.y * 0.5 - 360.0 * k)
	draw_set_transform(origin, 0.0, Vector2(k, k))

	_draw_field()
	_draw_bottle()
	_draw_cap()
	_draw_guide()

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 背景：一片暖白，中间稍微亮一点，把视线收到瓶子上
func _draw_field() -> void:
	draw_polygon(
			PackedVector2Array([Vector2(-60.0, -60.0), Vector2(1340.0, -60.0),
					Vector2(1340.0, 780.0), Vector2(-60.0, 780.0)]),
			PackedColorArray([FIELD_TOP, FIELD_TOP, FIELD_LOW, FIELD_LOW]))
	Art.wash(self, Vector2(640.0, 336.0), 470.0, 350.0, Color(1.0, 1.0, 1.0, 0.40), 5, 0.0, 11)


# ---------------------------------------------------------------- 瓶子

func _draw_bottle() -> void:
	_draw_body()
	_draw_neck()
	_draw_threads()
	_draw_mouth()
	# 脱扣之后，瓶口里透出一点暖光 —— 这是「开了」的那一声
	if _release > 0.01:
		Art.wash(self, Vector2(C.x, _mouth_y() - 8.0), NECK_RX * 0.92, 66.0,
				Color(1.0, 0.93, 0.74, 0.55 * _release), 4, 0.0, 21)


## 瓶身：颈以下张开成肩，再直落到画面外。颜色按横向位置逐点给，
## 左暗右亮 —— 玻璃的圆柱感全靠这一层顶点色，不用贴图。
func _draw_body() -> void:
	var top_y := _mouth_y() + NECK_H
	var n := 20
	var pts := PackedVector2Array()
	for i in range(n + 1):
		var f := float(i) / float(n)
		# 肩是从颈直接「翻」出去的：起步就有斜率，不然颈和肩之间会多一道台阶
		var s: float = 1.0 - pow(1.0 - f, 2.1)
		pts.append(Vector2(C.x - lerpf(NECK_RX + 2.0, BODY_HW, s),
				lerpf(top_y, top_y + SHOULDER_H, f)))
	pts.append(Vector2(C.x - BODY_HW, BODY_BOTTOM))
	pts.append(Vector2(C.x + BODY_HW, BODY_BOTTOM))
	for i in range(n, -1, -1):
		var f := float(i) / float(n)
		var s: float = 1.0 - pow(1.0 - f, 2.1)
		pts.append(Vector2(C.x + lerpf(NECK_RX + 2.0, BODY_HW, s),
				lerpf(top_y, top_y + SHOULDER_H, f)))

	var cols := PackedColorArray()
	for p in pts:
		var q := clampf((p.x - (C.x - BODY_HW)) / (BODY_HW * 2.0), 0.0, 1.0)
		var c := GLASS
		c = c.lerp(GLASS_DARK, 1.0 - _sstep(0.0, 0.40, q))
		c = c.lerp(GLASS_LIT, _sstep(0.52, 0.76, q) * (1.0 - 0.70 * _sstep(0.90, 1.0, q)))
		cols.append(c)
	draw_polygon(pts, cols)


## 瓶颈：一段直筒。上口由瓶口椭圆收住，下沿埋进肩里。
func _draw_neck() -> void:
	var top := _mouth_y()
	var bot := top + NECK_H + 4.0
	var n := 10
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in range(n + 1):
		pts.append(Vector2(C.x - NECK_RX, lerpf(top, bot, float(i) / float(n))))
	for i in range(n, -1, -1):
		pts.append(Vector2(C.x + NECK_RX, lerpf(top, bot, float(i) / float(n))))
	for p in pts:
		var q := clampf((p.x - (C.x - NECK_RX)) / (NECK_RX * 2.0), 0.0, 1.0)
		# 颈比瓶身亮一点点：光从这里进来，盖子底下才有一层「玻璃」
		var c := GLASS.lerp(GLASS_LIT, 0.10)
		c = c.lerp(GLASS_DARK, 1.0 - _sstep(0.0, 0.30, q) * 0.92)
		c = c.lerp(GLASS_LIT, _sstep(0.48, 0.70, q) * 0.80)
		cols.append(c)
	draw_polygon(pts, cols)
	# 颈与肩的接缝：一道很浅的暗，读起来才像「转下去的」
	draw_colored_polygon(_ellipse_pts(Vector2(C.x, top + NECK_H), NECK_RX + 3.0, 10.0, 28),
			Color(0.34, 0.22, 0.10, 0.16))


## 螺纹：盖子爬上去之后才露出来，是「在拧」最直接的证据。
## 只画正面中间那一段（不走满半圈），两端才不会从瓶颈的轮廓里戳出去。
func _draw_threads() -> void:
	var a0 := PI * 0.16
	var a1 := PI * 0.84
	for i in range(3):
		var y := _mouth_y() + 38.0 + float(i) * 30.0
		draw_polyline(_arc_pts(Vector2(C.x, y), NECK_RX - 3.0, 13.0, a0, a1, 18),
				Color(0.34, 0.22, 0.10, 0.26), 5.0, true)
		draw_polyline(_arc_pts(Vector2(C.x, y - 3.5), NECK_RX - 3.0, 13.0, a0, a1, 18),
				Color(1.0, 0.94, 0.82, 0.30), 2.0, true)


## 瓶口：外沿一圈玻璃、里面是暗的。盖子抬过 80 像素之后才看得见 —— 
## 也就是最后一圈、脱扣的前一刻，正好是「开了」的那一眼。
## 口沿不能比瓶颈宽，否则瓶颈两侧会多出两只「角」。
func _draw_mouth() -> void:
	var y := _mouth_y()
	draw_colored_polygon(_ellipse_pts(Vector2(C.x, y), NECK_RX - 1.0, NECK_RY + 3.0, 56),
			Color(0.87, 0.73, 0.51))
	draw_colored_polygon(_ellipse_pts(Vector2(C.x, y + 3.0), NECK_RX - 8.0, NECK_RY - 1.0, 56),
			Color(0.45, 0.32, 0.18))
	draw_colored_polygon(_ellipse_pts(Vector2(C.x, y + 7.0), NECK_RX - 27.0, NECK_RY - 13.0, 48),
			Color(0.29, 0.19, 0.10))
	# 口沿内侧的一点反光
	draw_polyline(_arc_pts(Vector2(C.x, y + 1.0), NECK_RX - 10.0, NECK_RY - 3.0, 0.0, PI, 20),
			Color(1.0, 0.92, 0.76, 0.28), 2.0, true)


# ---------------------------------------------------------------- 盖子

func _draw_cap() -> void:
	var lift := _lift_px()
	var s := _cap_scale()
	var rx := CAP_RX * s
	var ry := CAP_RY * s
	var wall := CAP_WALL
	var cen := Vector2(C.x + 26.0 * _release, C.y - lift)
	var tilt := 0.09 * _release
	var pivot := cen + Vector2(0.0, wall * 0.5)

	# 盖在瓶颈上的影子：盖得越久影子越实，抬起来就散掉
	var fade: float = 1.0 - clampf(lift / 100.0, 0.0, 1.0)
	if fade > 0.02:
		Art.wash(self, Vector2(C.x + 8.0, _mouth_y() + 6.0), NECK_RX * 0.86,
				NECK_RY * 0.95, Color(0.34, 0.22, 0.10, 0.11 * fade), 3, 0.0, 5)

	_draw_cap_wall(cen, rx, ry, wall, tilt, pivot)
	_draw_cap_knurl(cen, rx, ry, wall, tilt, pivot)
	_draw_cap_face(cen, rx, ry, tilt, pivot)


## 侧壁：盖顶椭圆的下半圈 + 下方同样一段偏移出来的下半圈，围成一条带。
func _draw_cap_wall(cen: Vector2, rx: float, ry: float, wall: float,
		tilt: float, pivot: Vector2) -> void:
	var segs := 44
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in range(segs + 1):
		var a := PI * float(i) / float(segs)
		pts.append(_cap_pt(a, rx, ry, cen, 0.0, tilt, pivot))
	for i in range(segs + 1):
		var a := PI - PI * float(i) / float(segs)
		pts.append(_cap_pt(a, rx, ry, cen, wall, tilt, pivot))

	var total := pts.size()
	for i in range(total):
		var p := pts[i]
		var q := clampf((p.x - (cen.x - rx)) / (rx * 2.0), 0.0, 1.0)
		var c := CAP_SIDE
		c = c.lerp(CAP_SIDE_DARK, 1.0 - _sstep(0.0, 0.46, q))
		c = c.lerp(Color(1.0, 1.0, 1.0), _sstep(0.58, 0.86, q) * 0.22)
		# 下沿压一点暗，盖子才不是一块贴纸
		if i > segs:
			c = c.lerp(CAP_SIDE_DARK, 0.35)
		cols.append(c)
	draw_polygon(pts, cols)


## 防滑竖纹。每条线是一个方位角上的棱，转过多少角度，纹路就跟着挪多少 ——
## 玩家手上转的圈，屏幕上完全对得上是同一件事。
func _draw_cap_knurl(cen: Vector2, rx: float, ry: float, wall: float,
		tilt: float, pivot: Vector2) -> void:
	var n := 46
	for i in range(n):
		var a := TAU * float(i) / float(n) - TAU * _turns_draw
		var front := sin(a)
		if front <= -0.02:
			continue
		var top_p := _cap_pt(a, rx, ry, cen, 0.0, tilt, pivot)
		var bot_p := _cap_pt(a, rx, ry, cen, wall, tilt, pivot)
		var al: float = 0.05 + 0.09 * clampf(front, 0.0, 1.0)
		draw_line(top_p, bot_p, Color(0.52, 0.51, 0.49, al), 2.2, true)


## 盖顶：一圈边、一块带纵向渐变的面、一道贴着前缘的接触阴影、一枚会跟着转的压印点
func _draw_cap_face(cen: Vector2, rx: float, ry: float,
		tilt: float, pivot: Vector2) -> void:
	draw_colored_polygon(_ellipse_pts(cen, rx, ry, 64, tilt, pivot), CAP_RIM)

	# 面本身：顶点色从上到下压一点，盖子才有厚度，不是一张白纸
	var pts := _ellipse_pts(cen, rx - 7.0, ry - 6.0, 64, tilt, pivot)
	var cols := PackedColorArray()
	for p in pts:
		var f := clampf((p.y - (cen.y - ry)) / (ry * 2.0), 0.0, 1.0)
		cols.append(CAP_FACE.lerp(CAP_FACE_LOW, f * f * 0.9))
	draw_polygon(pts, cols)

	# 前缘内侧的接触阴影：一条从边缘往里收的窄带
	var far := rx - 7.0
	var near := rx - 26.0
	var far_y := ry - 6.0
	var near_y := ry - 19.0
	var band := PackedVector2Array()
	var band_cols := PackedColorArray()
	for i in range(25):
		var a: float = PI * float(i) / 24.0
		band.append(_cap_pt(a, far, far_y, cen, 0.0, tilt, pivot))
		band_cols.append(Color(0.52, 0.51, 0.49, 0.16))
	for i in range(24, -1, -1):
		var a: float = PI * float(i) / 24.0
		band.append(_cap_pt(a, near, near_y, cen, 0.0, tilt, pivot))
		band_cols.append(Color(0.52, 0.51, 0.49, 0.0))
	draw_polygon(band, band_cols)

	# 高光：左上角一大片很淡的白
	var hl := _cap_pt(-PI * 0.70, rx * 0.26, ry * 0.22, cen, 0.0, tilt, pivot)
	Art.wash(self, hl, rx * 0.46, ry * 0.34, Color(1.0, 1.0, 1.0, 0.40), 5, 0.01, 9)

	# 压印的小点：它绕着盖心走，顶面才看得出在转
	var ma := -TAU * _turns_draw + 0.7
	var mp := _cap_pt(ma, rx * 0.56, ry * 0.56, cen, 0.0, tilt, pivot)
	draw_circle(mp, 4.2, Color(CAP_MARK, 0.55))
	draw_circle(mp + Vector2(0.0, -1.4), 2.4, Color(1.0, 1.0, 1.0, 0.55))
	# 中心的小凹点（和参考图一样，拧的时候它是不动的）
	var dc := cen
	if absf(tilt) > 0.0001:
		dc = pivot + (dc - pivot).rotated(tilt)
	draw_circle(dc, 3.0, Color(0.90, 0.896, 0.884, 0.9))
	draw_circle(dc + Vector2(0.0, 0.8), 1.8, Color(1.0, 1.0, 1.0, 0.6))


# ---------------------------------------------------------------- 引导

## 轨道 + 进度弧 + 一颗慢慢走的光点。没有文字说明，也不画箭头 ——
## 光点往哪边走，手就往哪边绕；走满一圈，弧就长一截。
func _draw_guide() -> void:
	if _release > 0.02:
		return
	var cen := _cap_center()
	var rx := CAP_RX + 52.0
	var ry := _ry_now() + 38.0

	var pulse: float = Vfx.breathe(_t, 0.22)
	# 已经开始拧了就把轨道让出去 —— 教学只要开场那几秒，之后它是碍事的
	var k: float = clampf(_turns_draw / maxf(turns_needed, 0.01), 0.0, 1.0)
	var teach: float = 1.0 - Vfx.smooth01(clampf(k / 0.34, 0.0, 1.0))
	var base_a: float = (0.075 + 0.045 * pulse + (0.05 if _grab else 0.0)) * teach

	# 虚线轨道
	var segs := 56
	if base_a > 0.004:
		for i in range(1, segs + 1):
			if i % 2 == 0:
				continue
			var a0 := TAU * float(i - 1) / float(segs)
			var a1 := TAU * float(i) / float(segs)
			draw_line(cen + Vector2(cos(a0) * rx, sin(a0) * ry),
					cen + Vector2(cos(a1) * rx, sin(a1) * ry),
					Color(GUIDE.r, GUIDE.g, GUIDE.b, base_a), 2.0, true)

	# 已经拧过去的那些圈：从正上方开始，逆时针长出来
	if k > 0.002:
		var pts := PackedVector2Array()
		var n := 72
		for i in range(n + 1):
			var a := -PI * 0.5 - TAU * k * float(i) / float(n)
			pts.append(cen + Vector2(cos(a) * rx, sin(a) * ry))
		draw_polyline(pts, Color(1.0, 0.87, 0.62, 0.34), 3.0, true)

	# 领路的光点
	if teach > 0.02:
		var da := -PI * 0.5 - TAU * fmod(_t * 0.40, 1.0)
		var dp := cen + Vector2(cos(da) * rx, sin(da) * ry)
		draw_circle(dp, 10.0, Color(1.0, 0.93, 0.76, (0.10 + 0.06 * pulse) * teach))
		draw_circle(dp, 4.6, Color(1.0, 0.94, 0.80, 0.55 * teach))
