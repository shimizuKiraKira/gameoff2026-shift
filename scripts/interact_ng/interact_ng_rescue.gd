class_name InteractNgRescue
extends BaseInteract
## 二周目第三关 · 限时抢救（一轮 = 一件交互）。
##
## 这是全篇唯一「有时间压力」的交互。但**它不会失败**：
## 每一项都有自己的一秒数（NgStep.deadline），这一秒过去了，别人就把这一步做掉，
## 玩家看到的只是「有一双手先做了」，看不到任何「失败」二字；
## 整轮时间到，剩下的一串同样由别人接手，然后这一轮平静地结束。
## 三轮的结果由叙事固定（暂时稳定 / 更短 / 不再形成可持续循环），与玩家快慢无关 ——
## 快慢只决定「你自己做了几步」。
##
## 时间只用**一圈细刻度**和**逐渐加快的滴声**表示（策划书 4.5 明令不用红色进度条）。
##
## 步骤仍然来自 InteractData.steps（NgStep）：
##   click      点一下（床铃 / 抽屉 / 记录板）
##   drag_snap  按住某件东西拖到虚线框（抢救车 → 床边；注射器 → 掌心 / 静脉接口）
##   hold       在目标上按住（推注）
## 拖动的是哪一件由 NgStep.grab_path 指定 —— 一条链上有两件东西要被拖，本体只有一个。

enum Mode { NONE, DRAG, HOLD }

## 所有热点挂在这个节点下（每件一个 Node2D + 一张贴图）
@export var spots_path: NodePath
## 细刻度圈的圆心与半径（落在左画格里）
@export var ring_center: Vector2 = Vector2(312, 359)
@export var ring_radius: float = 224.0
## 抢救车（抽屉与注射器是它的子节点，所以车一动它们跟着走）
@export var cart_path: NodePath
## 最上层抽屉（点它弹开）
@export var drawer_path: NodePath
## 预充注射器（抽屉开了才看得见）
@export var syringe_path: NodePath
## 记录板（盖时间章的那个）
@export var board_path: NodePath
## 抽屉弹开的位移（正交视角里「拉出来」就是朝画格右下这么一点）
@export var drawer_pull: Vector2 = Vector2(26, 34)

var _spots_root: Node2D = null
var _cart: Node2D = null
var _drawer: Node2D = null
var _syringe: Node2D = null
var _board: Node2D = null
## 抽屉是否已经弹开（注射器露出来之后就不再重复弹）
var _syringe_out: bool = false

var _steps: Array[NgStep] = []
var _step_i: int = 0
## 本轮已经过去的秒数
var _t: float = 0.0
var _total: float = 0.0
var _running: bool = false
var _resolving: bool = false
var _ended: bool = false

var _mode: Mode = Mode.NONE
var _grab: Node2D = null
var _grab_off: Vector2 = Vector2.ZERO
var _drag_ok: bool = false
var _hold_t: float = 0.0
var _hold_anchor: Vector2 = Vector2.ZERO
## 放歪了：把目标圈亮一下（没有文字可以解释「不是这里」）
var _deny: float = 0.0
## 别人接手的那一下：整圈刻度闪一下暗
var _takeover_flash: float = 0.0
## 记录板上那个方章（0 → 1）
var _seal: float = 0.0
var _seal_tw: Tween = null

var _tick_at: float = 0.0
var _homes: Dictionary = {}       # 节点 -> 起始 position（父节点本地坐标）
var _moves: Dictionary = {}       # 节点 -> 正在跑的位移补间

## 引导线一律「深墨 + 淡白晕」（浅底场景里纯白虚线等于没画）
const GUIDE_INK := Color(0.10, 0.10, 0.12)
const GUIDE_HALO := Color(1.0, 1.0, 1.0)
const HOLD_RING_R := 46.0
## 时间到之后，剩下的步骤以这个节奏被别人做掉
const TAKEOVER_GAP := 0.34


func _ready() -> void:
	_spots_root = get_node_or_null(spots_path) as Node2D
	_cart = get_node_or_null(cart_path) as Node2D
	_drawer = get_node_or_null(drawer_path) as Node2D
	_syringe = get_node_or_null(syringe_path) as Node2D
	_board = get_node_or_null(board_path) as Node2D
	if _syringe != null:
		_syringe.visible = false
	_remember_homes()
	if data != null:
		_steps = data.step_list()
		_total = data.rescue_seconds
	if _steps.is_empty():
		push_error("[ng] 抢救交互 %s 没有 steps" % name)
	super()


func _remember_homes() -> void:
	_homes.clear()
	if _spots_root == null:
		return
	for n in _all_spots(_spots_root):
		_homes[n] = (n as Node2D).position


func _all_spots(root: Node) -> Array:
	var out: Array = []
	for c in root.get_children():
		if c is Node2D:
			out.append(c)
			out.append_array(_all_spots(c))
	return out


# ---------------------------------------------------------------- 生命周期

func _on_unlock() -> void:
	_ended = false
	_resolving = false
	_mode = Mode.NONE
	_step_i = 0
	_t = 0.0
	_tick_at = 0.15
	_reset_spots()
	_running = true
	queue_redraw()


## 每轮开头把东西都放回各自的位置（上一轮用完的注射器、开着的抽屉都收回去）
func _reset_spots() -> void:
	for n in _homes:
		if is_instance_valid(n):
			_kill_move(n)
			(n as Node2D).position = _homes[n]
	if _syringe != null:
		_syringe.visible = false
		_syringe.modulate.a = 1.0
	_seal = 0.0
	_hold_t = 0.0
	_grab = null


func _on_process(delta: float) -> void:
	if _deny > 0.0:
		_deny = maxf(0.0, _deny - delta * 0.85)
	if _takeover_flash > 0.0:
		_takeover_flash = maxf(0.0, _takeover_flash - delta * 1.6)
	var st := _current()
	if _mode == Mode.HOLD and st != null:
		_hold_t += delta
		if _hold_t >= st.hold_seconds:
			_mode = Mode.NONE
			_hold_t = 0.0
			_play(st.sfx)
			_complete_step(st)
	if not _running:
		return
	_t += delta
	_tick_sound()
	_check_deadline()
	if _running and _total > 0.0 and _t >= _total:
		_time_up()


## 滴声：间隔从 0.62 秒一路缩到 0.14 秒 —— 时间是"听见"变少的，不是看见的
func _tick_sound() -> void:
	if _total <= 0.0:
		return
	var k := clampf(_t / _total, 0.0, 1.0)
	if _t >= _tick_at:
		AudioDirector.play_sfx(&"ng_tick", lerpf(-20.0, -9.0, k))
		_tick_at = _t + lerpf(0.62, 0.14, k * k)


# ---------------------------------------------------------------- 限时与接手

func _current() -> NgStep:
	if _step_i < 0 or _step_i >= _steps.size():
		return null
	return _steps[_step_i]


func _check_deadline() -> void:
	var st := _current()
	if st == null or st.deadline <= 0.0 or _t < st.deadline:
		return
	# 这一秒过了：别人接手把这一步做掉，剧情继续。
	# 这里**不**判定任何「失败」，也不中断这一轮。
	_takeover(st)
	_step_i += 1
	if _step_i >= _steps.size():
		_end_round()
		return
	_flash(_target_node(_current()))


func _time_up() -> void:
	_running = false
	_auto_run_rest()


## 时间到：剩下的步骤按 TAKEOVER_GAP 的间隔被别人依次做完
func _auto_run_rest() -> void:
	while is_inside_tree() and _step_i < _steps.size():
		var st := _current()
		_takeover(st)
		_step_i += 1
		if _step_i >= _steps.size():
			break
		await get_tree().create_timer(TAKEOVER_GAP, false).timeout
	if is_inside_tree():
		_end_round()


## 别人把这一步做了：物件直接到位、目标闪一下、留一声衣袖。
func _takeover(st: NgStep) -> void:
	if st == null:
		return
	_takeover_flash = 1.0
	AudioDirector.play_sfx(&"ng_cloth", -21.0)
	var g := _grab_node(st)
	var t := _target_node(st)
	if st.kind == "drag_snap" and g != null and t != null:
		_move_to(g, t.global_position, 0.24)
	_after_done(st)


# ---------------------------------------------------------------- 步骤取节点
func _grab_node(st: NgStep) -> Node2D:
	if st == null or String(st.grab_path).is_empty():
		return null
	return get_node_or_null(st.grab_path) as Node2D


func _target_node(st: NgStep) -> Node2D:
	if st == null or not st.has_target():
		return null
	return get_node_or_null(st.target_path) as Node2D


func _radius(st: NgStep) -> float:
	return st.radius_px if st != null else 70.0


func _hit(p: Vector2) -> bool:
	var st := _current()
	if st == null:
		return false
	var gp := to_global(p)
	match st.kind:
		"click", "hold":
			var t := _target_node(st)
			return t != null and gp.distance_to(t.global_position) <= _radius(st)
		"drag_snap":
			var g := _grab_node(st)
			return g != null and gp.distance_to(g.global_position) <= _radius(st)
	return false


func _hit_test(p: Vector2) -> bool:
	if _mode != Mode.NONE:
		return _mode != Mode.NONE
	return _hit(p)


# ---------------------------------------------------------------- 输入

func _on_press(p: Vector2) -> void:
	var st := _current()
	if st == null or _mode != Mode.NONE or not _hit(p):
		return
	match st.kind:
		"click":
			_play(st.sfx)
			_complete_step(st)
		"drag_snap":
			_mode = Mode.DRAG
			_grab = _grab_node(st)
			if _grab != null:
				_grab_off = _grab.global_position - to_global(p)
				_kill_move(_grab)
			_drag_ok = false
			_play(&"ng_pick")
		"hold":
			_mode = Mode.HOLD
			_hold_t = 0.0
			_hold_anchor = p


## 手势在 _input 层收尾：漏一次松开，这件东西就永远黏在鼠标上
func _input(event: InputEvent) -> void:
	if _mode == Mode.NONE or not is_live():
		return
	if event is InputEventMouseMotion:
		_on_motion(to_local((event as InputEventMouseMotion).position))
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_on_release(to_local(mb.position))
			get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT:
			cancel_gesture()


func _on_motion(p: Vector2) -> void:
	if _mode != Mode.DRAG or _grab == null:
		return
	var st := _current()
	if st == null:
		return
	var gp := to_global(p) + _grab_off
	var par := _grab.get_parent() as Node2D
	_grab.position = par.to_local(gp) if par != null else gp
	var t := _target_node(st)
	_drag_ok = t != null and _grab.global_position.distance_to(t.global_position) <= _radius(st)


func _on_release(_p: Vector2) -> void:
	var st := _current()
	if _mode != Mode.DRAG:
		_mode = Mode.NONE
		_hold_t = 0.0
		return
	_mode = Mode.NONE
	if st == null or _grab == null:
		return
	var g := _grab
	_grab = null
	var t := _target_node(st)
	if t != null and g.global_position.distance_to(t.global_position) <= _radius(st):
		_move_to(g, t.global_position, 0.16)
		_play(&"ng_snap")
		_complete_step(st)
	else:
		_deny = 1.0
		_play(&"ng_miss")
		if _homes.has(g):
			_move_to(g, _home_global(g), 0.28)


## 节点 position（父本地）→ 全局，「回家」时用
func _home_global(n: Node2D) -> Vector2:
	var par := n.get_parent() as Node2D
	return par.to_global(_homes[n]) if par != null else _homes[n]


# ---------------------------------------------------------------- 推进

func _complete_step(st: NgStep) -> void:
	_after_done(st)
	_step_i += 1
	_mode = Mode.NONE
	_hold_t = 0.0
	_drag_ok = false
	if st.announce:
		announce_answered()
	if _step_i >= _steps.size():
		_end_round()
		return
	_flash(_target_node(_current()))


## 一步做完（无论是玩家做的还是别人接手的）之后，画面要接上的那一格
func _after_done(st: NgStep) -> void:
	if st == null:
		return
	var t := _target_node(st)
	if t != null and t == _drawer:
		_open_drawer()
	elif t != null and t == _board:
		_stamp()
	elif t != null and t == _syringe and not _syringe_out:
		_open_drawer()


func _open_drawer() -> void:
	if _syringe_out:
		return
	_syringe_out = true
	if _drawer != null:
		_move_to(_drawer, _drawer.global_position + drawer_pull, 0.22)
	AudioDirector.play_sfx(&"ng_drawer", -19.0)
	if _syringe != null:
		_syringe.visible = true
		_syringe.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(_syringe, "modulate:a", 1.0, 0.26)


## 记录板上的方章：只有一个印子，没有字
func _stamp() -> void:
	AudioDirector.play_sfx(&"ng_stamp", -15.0)
	if _seal_tw != null and _seal_tw.is_valid():
		_seal_tw.kill()
	_seal_tw = create_tween()
	_seal_tw.tween_method(_set_seal, 0.0, 1.0, 0.22)


func _set_seal(v: float) -> void:
	_seal = v
	queue_redraw()


# ---------------------------------------------------------------- 一轮结束

func _end_round() -> void:
	if _ended:
		return
	_ended = true
	_running = false
	_resolving = true
	var lines: Array = data.line_list() if data != null else []
	if not lines.is_empty():
		await LevelDirector.play_lines(lines)
	_resolving = false
	if is_inside_tree():
		finish()


## 存档闸门：抢救进行中不许存（用户确认：每轮结束后才允许存档）
func is_resolving() -> bool:
	return _resolving or _running


func cancel_gesture() -> void:
	if _mode == Mode.DRAG and _grab != null and _homes.has(_grab):
		_move_to(_grab, _home_global(_grab), 0.2)
	_mode = Mode.NONE
	_grab = null
	_hold_t = 0.0
	_drag_ok = false


# ---------------------------------------------------------------- 位移

func _kill_move(n: Node2D) -> void:
	if not _moves.has(n):
		return
	var tw: Tween = _moves[n]
	if tw != null and tw.is_valid():
		tw.kill()
	_moves.erase(n)


func _move_to(n: Node2D, gp: Vector2, dur: float) -> void:
	if n == null:
		return
	_kill_move(n)
	var par := n.get_parent() as Node2D
	var to := par.to_local(gp) if par != null else gp
	var tw := create_tween()
	tw.tween_property(n, "position", to, dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_moves[n] = tw


## 每推进一步，目标轻轻亮一下
func _flash(n: Node2D) -> void:
	var s := n as CanvasItem
	if s == null:
		return
	var a := s.modulate.a
	s.modulate = Color(1.35, 1.35, 1.35, a)
	var tw := create_tween()
	tw.tween_property(s, "modulate", Color(1.0, 1.0, 1.0, a), 0.35) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _play(id: StringName) -> void:
	if not id.is_empty():
		AudioDirector.play_sfx(id)


# ---------------------------------------------------------------- 绘制

func _draw() -> void:
	if not unlocked:
		return
	_draw_ticks()
	_draw_seal()
	var st := _current()
	if st == null:
		return
	_draw_step_highlight(st)
	if st.kind == "drag_snap":
		_draw_grab_ring(st)
		_draw_snap_frame(st)
	elif st.kind == "hold":
		_draw_hold_arc(st)


func _guide_arc(c: Vector2, r: float, a0: float, a1: float,
		width: float, alpha: float) -> void:
	draw_arc(c, r, a0, a1, 64, Color(GUIDE_HALO, alpha * 0.45), width + 3.0, true)
	draw_arc(c, r, a0, a1, 64, Color(GUIDE_INK, alpha), width, true)


func _guide_line(a: Vector2, b: Vector2, width: float, alpha: float) -> void:
	draw_line(a, b, Color(GUIDE_HALO, alpha * 0.45), width + 3.0, true)
	draw_line(a, b, Color(GUIDE_INK, alpha), width, true)


## 一圈细刻度：走过的那些刻度消失（顺时针，从 12 点开始）。
## 策划书 4.5 只允许这种「时间在退」的表达 —— 没有红色、没有横条、没有数字。
func _draw_ticks() -> void:
	var left := 1.0
	if _total > 0.0 and _running:
		left = clampf(1.0 - _t / _total, 0.0, 1.0)
	elif not _running:
		left = 0.0 if (_resolving or _ended) else 1.0
	const N := 96
	for i in range(N):
		var u := float(i) / float(N)
		var a := -PI * 0.5 + TAU * u
		var n := 13.0 if i % 8 == 0 else 7.0
		var d := Vector2(cos(a), sin(a))
		var base := 0.34 if u <= left else 0.075
		if _takeover_flash > 0.0:
			base = maxf(base, 0.45 * _takeover_flash)
		draw_line(ring_center + d * ring_radius,
				ring_center + d * (ring_radius + n),
				Color(GUIDE_INK, base), 1.6 if i % 8 == 0 else 1.1, true)
	if left > 0.001:
		var tip := ring_center + Vector2(0, -ring_radius - 22.0)
		var k := 0.28 + 0.20 * sin(t * 2.2)
		draw_colored_polygon(PackedVector2Array([
			tip, tip + Vector2(-6, -9), tip + Vector2(6, -9)]),
			Color(GUIDE_INK, k))


## 记录板上那个方章：抽出来按下去的两下已经被声音说完了，这里只有留下的印子
func _draw_seal() -> void:
	if _seal <= 0.001 or _board == null:
		return
	var c := to_local(_board.global_position) + Vector2(-6, 46)
	var r := Rect2(c - Vector2(22, 15) * _seal, Vector2(44, 30) * _seal)
	draw_rect(r, Color(GUIDE_INK, 0.30), true)
	draw_rect(r.grow(-4.0), Color(1.0, 1.0, 1.0, 0.55), false, 1.2, true)


## 这一步要抓起来拖的那件东西：一圈很淡的呼吸环。
## 拖动步骤的落点圈画在目标上，如果不给「抓手」也标一下，
## 玩家会对着目标圈猛点，不知道该去抓哪个。
func _draw_grab_ring(st: NgStep) -> void:
	var g := _grab_node(st)
	if g == null:
		return
	var c := to_local(g.global_position)
	var k := 0.5 + 0.5 * sin(t * 2.6)
	_guide_arc(c, 44.0, 0.0, TAU, 1.6, 0.10 + 0.14 * k)


func _draw_snap_frame(st: NgStep) -> void:
	var t := _target_node(st)
	if t == null:
		return
	var c := to_local(t.global_position)
	var r := _radius(st)
	draw_circle(c, r, Color(GUIDE_INK, 0.05 + 0.09 * _deny), true, -1.0, true)
	if _drag_ok:
		_guide_arc(c, r, 0.0, TAU, 2.4, 0.9)
		return
	var alpha := 0.40 + 0.5 * _deny
	const SEG := 16
	for i in range(SEG):
		var a0 := TAU * float(i) / float(SEG)
		_guide_arc(c, r, a0, a0 + TAU / float(SEG) * 0.55, 2.0, alpha)


func _draw_step_highlight(st: NgStep) -> void:
	_draw_highlight_box(st.highlight_path)
	_draw_highlight_box(st.highlight_path2)


## 一件景外面一圈虚线方框（每步大多数时候只有一件，第三轮开头有两件）。
##
## 框的大小跟着那件东西走：抢救车 213×262、记录板 129×163、接口只是一个点。
## 一律画 68×60 的话，车身上那圈会小得像贴了一张便签。
func _draw_highlight_box(path: NodePath) -> void:
	if String(path).is_empty():
		return
	var n := get_node_or_null(path) as Node2D
	if n == null:
		return
	var sz := Vector2(68, 60)
	var art := n.get_node_or_null("Art") as Sprite2D
	if art != null and art.texture != null:
		var raw: Vector2 = art.texture.get_size() * art.scale.abs()
		sz = Vector2(clampf(raw.x, 68.0, 240.0), clampf(raw.y, 60.0, 240.0))
	var r := Rect2(to_local(n.global_position) - sz * 0.5, sz)
	_dashed_rect(r, 0.30 + 0.26 * (0.5 + 0.5 * sin(t * 3.4)))


func _dashed_rect(r: Rect2, alpha: float) -> void:
	var cs := [r.position, Vector2(r.end.x, r.position.y), r.end,
			Vector2(r.position.x, r.end.y)]
	for i in range(4):
		var a: Vector2 = cs[i]
		var b: Vector2 = cs[(i + 1) % 4]
		var ln := a.distance_to(b)
		var n := maxi(3, int(ln / 13.0))
		for j in range(n):
			if j % 2 == 1:
				continue
			_guide_line(a.lerp(b, float(j) / float(n)),
					a.lerp(b, float(j + 1) / float(n)), 1.8, alpha)


func _draw_hold_arc(st: NgStep) -> void:
	if st.hold_seconds <= 0.0:
		return
	var c := _clamp_on_screen(_hold_anchor, HOLD_RING_R + 10.0)
	var k := clampf(_hold_t / st.hold_seconds, 0.0, 1.0)
	draw_circle(c, HOLD_RING_R, Color(GUIDE_INK, 0.05), true, -1.0, true)
	_guide_arc(c, HOLD_RING_R, 0.0, TAU, 1.6, 0.16)
	if k > 0.001:
		_guide_arc(c, HOLD_RING_R, -PI * 0.5, -PI * 0.5 + TAU * k, 3.0, 0.75)


func _clamp_on_screen(p: Vector2, pad: float) -> Vector2:
	var gp := to_global(p)
	var vp := get_viewport_rect().size
	gp.x = clampf(gp.x, pad, maxf(pad, vp.x - pad))
	gp.y = clampf(gp.y, pad, maxf(pad, vp.y - pad))
	return to_local(gp)


# ---------------------------------------------------------------- 存档

## 抢救中的状态不进存档（用户口径：每轮结束后才允许存；重进从该轮开头重来）。
## 所以这里一个中间量都不记 —— is_resolving() 会挡住真正的中途存档。
func restore_state(state: Dictionary) -> void:
	super(state)
	_step_i = 0
	_t = 0.0
	_running = false
	_resolving = false
	_ended = false
	_reset_spots()
