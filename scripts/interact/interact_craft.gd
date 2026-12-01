class_name InteractCraft
extends BaseInteract
## 交互预制体 · 把材料一件件拖进中央红虚线框，做成一只风筝（第二关书桌）
##
## 每一步之前先在底部对话框念一句糖糖的内心 OS（`InteractData.step_lines`），
## 由玩家点掉、气泡收干净之后才把这一手交给玩家；按住材料拖到框里松手才算数。
## 拖错位置会弹回原位，点错材料只是晃一下、说一句很轻的话 —— 不惩罚。
##
## 「用什么、什么顺序、变成什么、每步想什么」全在 InteractData 里：
##   · produced_art 非空的项，按数组顺序构成制作序列
##   · 其余的项是错项（拖进去也只会退回来）
## 所以加一步原材料只需要在数据里多写一条 + 在场景里多摆一个 ItemN。

@export_group("Station")
## 成品落下的位置（预制体本地坐标，原点 = 桌面中央）
@export var station: Vector2 = Vector2(0.0, -34.0)
## 每多一件成品，往后错开多少（叠起来看得到先做的；replace_made 为真时不起作用）
@export var made_step: Vector2 = Vector2(0.0, -7.0)
## 成品在台面上的缩放
@export_range(0.05, 2.0, 0.01) var made_scale: float = 0.46
## true  = 做的是「同一件东西」的几个阶段（风筝：骨架 → 纸 → 上色 → 剪 → 粘）：
##         台面上永远只有最新那一步的样子，前一步原地淡出。
@export var replace_made: bool = false
## 中央那块红色虚线框的大小（框心 = station）。草图里约 470×280，
## 只圈出一块空白，不画台面柔光，免得和成品糊在一起。
## 换成正式美术的 canvas 切割垫贴图之后，这个框改由贴图表示，
## 判定区（station_box / drop_padding）仍然照用，只是不再画出来。
## 【2026-11-17】书桌关整套放大到原来的 1.44 倍（用户连要求两次 1.2）：
## 垫子 0.809→1.165、燕子 made_scale 0.46→0.6624、station (0,6)→(0,-21.72)
## （绕垫心 y=69 等比推出去）、station_box 470×280→676.8×403.2、
## 关卡里的 hint_radius_px 280→403.2 —— 全部写在 level_memory_06.tscn 的实例上，
## 预制体默认值仍是草图那套 470×280。改比例时这几件事必须一起动。
@export var station_box: Vector2 = Vector2(470.0, 280.0)
## false = 不现画红虚线框（书桌关已用 ui_canvas_mat.png 当制作区）。
## 别的按序制作交互若仍用占位美术，保持默认 true 即可。
@export var draw_station_box: bool = true
## 松手落点的宽容度（框外再让一点，手指不必压在线上）
@export_range(0.0, 80.0, 1.0) var drop_padding: float = 26.0

@export_group("Hit")
## 每样原料的可点半径（原料大小差得多，用半径比矩形稳）
@export var pick_radius: float = 78.0
## 旧版台面柔光上限。书桌这一关设 0：红虚线框就是唯一的落点提示。
@export_range(0.0, 0.4, 0.01) var station_glow_alpha: float = 0.2

@export_group("Steps")
## true = 每一步之前先在底部对话框念一句 OS，点掉才允许动手。
## 只有书桌关打开；别的按序制作交互（如果以后新增）保持旧的点一下就完成。
@export var gated_steps: bool = false
## 拖到框外松手时弹回原位的速度
@export_range(1.0, 8.0, 0.1) var snap_speed: float = 3.6

var _opts: Array[InteractOption] = []
var _items: Array[Sprite2D] = []
var _rest: Array[Vector2] = []
var _wobble: Array[float] = []
var _hover_k: Array[float] = []
var _return_from: Array[Vector2] = []
var _return_k: Array[float] = []
var _hover_idx: int = -1

## 制作序列：options 里 produced_art 非空的索引，按数组顺序
var _queue: Array[int] = []
var _step: int = 0
var _made: Array[Sprite2D] = []
## 正演「材料飞进框 → 变成成品」的那一下：这段时间不接受第二次拖拽
var _busy: bool = false

## 被手接管 / 正飞向框心的那件：_on_process 必须 continue，
## 否则逐帧刷新的静止姿势会把吸附补间覆盖掉（第二关拖拽的老坑）。
var _drag_item: int = -1
var _drag_at: Vector2 = Vector2.ZERO
var _held: int = -1

## 台词门控：true 时 hit / press / motion / hover 全部拒绝
var _gated: bool = false
var _os_serial: int = 0
## 已经念过的最后一句 OS 的序号（对应 _step）。读档不重播。
var _os_step: int = -1
## 开场四句是否已经念过（读档不重播）
var _intro_played: bool = false
var _intro_finished: bool = false
var _intro_serial: int = 0

var _station_glow: Sprite2D = null
## 成品容器：成品挂在这里，_draw() 的红虚线框才不会盖住它们
var _made_root: Node2D = null


func _box() -> Rect2:
	return Rect2(station - station_box * 0.5, station_box)


func _on_ready() -> void:
	if data != null:
		_opts = data.option_list()

	for i in range(_opts.size()):
		if not String(_opts[i].produced_art).is_empty():
			_queue.append(i)

	_made_root = get_node_or_null("Made") as Node2D
	if _made_root == null:
		_made_root = Node2D.new()
		_made_root.name = "Made"
		add_child(_made_root)

	var i := 0
	while true:
		var node := get_node_or_null("Item%d" % i) as Sprite2D
		if node == null:
			break
		_items.append(node)
		_rest.append(node.position)
		_wobble.append(0.0)
		_hover_k.append(0.0)
		_return_from.append(node.position)
		_return_k.append(0.0)
		if i < _opts.size():
			var tex := Stage2Assets.tex(_opts[i].art_id)
			if tex != null:
				node.texture = tex
			node.scale = Vector2.ONE * _opts[i].scale_k
		else:
			node.visible = false
		i += 1

	_station_glow = get_node_or_null("StationGlow") as Sprite2D
	if _station_glow != null:
		_station_glow.modulate.a = 0.0


func _on_unlock() -> void:
	for node in _items:
		node.modulate.a = 1.0
	# 2.1 父子四句：先把话念完，再交手给第一步。
	# 导演那边 opening_lines 必须留空，否则两套 DialogueGate 会话互相 cancel。
	var intro: Array = data.intro_lines if data != null else []
	if not intro.is_empty() and not _intro_played and _step == 0:
		_intro_played = true
		_intro_serial += 1
		var serial := _intro_serial
		hide_prompt()
		_gated = true
		await LevelDirector.play_lines(intro)
		if serial != _intro_serial or not is_inside_tree():
			return
		_intro_finished = true
		_gated = false
	# 进关第一句 OS：导演那边 opening_lines 必须留空，
	# 否则两套 DialogueGate 会话会互相 cancel，谁也念不完。
	if gated_steps and _os_step < _step:
		_run_os(_step)


# ---------------------------------------------------------------- 每步台词

func _run_os(k: int) -> void:
	if not gated_steps or data == null or k >= data.step_lines.size():
		_gated = false
		return
	var line := data.step_lines[k] as DialogueLine
	if line == null:
		_gated = false
		return
	_os_serial += 1
	var my := _os_serial
	_gated = true
	hide_prompt()
	await LevelDirector.play_lines([line])
	# 换关 / 读档 / 被新会话顶掉：旧协程不许再把手交回玩家
	if my != _os_serial or _completed:
		return
	_gated = false
	_os_step = k
	if not data.prompt.strip_edges().is_empty():
		show_prompt(data.prompt)


func _say_gated(text: String, hold: float = 2.4, speaker: String = "") -> void:
	if text.strip_edges().is_empty():
		return
	var line := DialogueLine.new()
	line.text = text
	line.speaker = speaker
	line.hold = hold
	_os_serial += 1
	var my := _os_serial
	_gated = true
	await LevelDirector.play_lines([line])
	if my != _os_serial or _completed:
		return
	_gated = false


# ---------------------------------------------------------------- 每帧

func _on_process(delta: float) -> void:
	for i in range(_wobble.size()):
		_wobble[i] = maxf(0.0, _wobble[i] - delta * 2.8)
		_return_k[i] = maxf(0.0, _return_k[i] - delta * snap_speed)

	_hover_idx = -1
	if not _busy and not _gated and _drag_item < 0 and _step < _queue.size():
		var best := pick_radius
		for i in range(_items.size()):
			if not _items[i].visible:
				continue
			var d := _items[i].position.distance_to(mouse)
			if d < best:
				best = d
				_hover_idx = i

	var follow := Vfx.follow(delta, 16.0)
	for i in range(_hover_k.size()):
		var want: float = 1.0 if i == _hover_idx else 0.0
		_hover_k[i] = lerpf(_hover_k[i], want, follow)

	for i in range(_items.size()):
		if not _items[i].visible:
			continue
		# 手里的那件 / 正飞向框心的那件：位置由输入或补间独占
		if i == _held:
			continue
		var bob: float = sin(t * 1.05 + float(i) * 1.7) * 2.2
		var shake: float = sin(t * 36.0) * 11.0 * _wobble[i]
		var hover: float = _hover_k[i] if i < _hover_k.size() else 0.0
		var k: float = _opts[i].scale_k * (1.0 + 0.045 * hover) if i < _opts.size() else 1.0
		var base := _rest[i]
		if _return_k[i] > 0.0:
			base = _return_from[i].lerp(_rest[i], Vfx.ease_out(1.0 - _return_k[i]))
		_items[i].position = base + Vector2(shake, bob - 5.0 * hover)
		_items[i].scale = Vector2.ONE * k

	if _station_glow != null:
		var want_a: float = 0.0
		if _step < _queue.size() and not _busy and station_glow_alpha > 0.0:
			want_a = station_glow_alpha * (0.72 + 0.28 * Vfx.breathe(t, 0.35))
		_station_glow.modulate.a = lerpf(_station_glow.modulate.a, want_a, follow)


# ---------------------------------------------------------------- 拖拽

## 找离鼠标最近的一件 —— 左上两本教材是叠放的，用「第一个命中」会永远点到同一本
func _nearest_item(p: Vector2) -> int:
	var best := -1
	var bd := pick_radius
	for i in range(_items.size()):
		if not _items[i].visible:
			continue
		# 静止姿势当命中基准：动画中的 bob / shake 会让落点漂几个像素
		var at := _drag_at if i == _drag_item else _rest[i]
		var d := at.distance_to(p)
		if d < bd:
			bd = d
			best = i
	return best


func _hit_test(p: Vector2) -> bool:
	if _gated or _busy or _drag_item >= 0 or _step >= _queue.size():
		return false
	return _nearest_item(p) >= 0


func _on_press(p: Vector2) -> void:
	if _gated or _busy or _drag_item >= 0 or _step >= _queue.size():
		return
	var i := _nearest_item(p)
	if i < 0:
		return
	_drag_item = i
	_held = i
	_drag_at = _items[i].position
	_return_k[i] = 0.0
	_wobble[i] = 0.0
	hovered = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _on_motion(p: Vector2) -> void:
	if _drag_item < 0 or _gated:
		return
	_drag_at = p
	_items[_drag_item].position = p
	queue_redraw()


func _on_release(p: Vector2) -> void:
	if _drag_item < 0:
		return
	var i := _drag_item
	_drag_item = -1
	_held = -1
	# 松手坐标直接用事件里的那一个：最后一个 motion 可能没送到
	if _gated or _busy or _step >= _queue.size():
		_snap_back(i, p)
		return
	if _box().grow(drop_padding).has_point(p):
		if i == _queue[_step]:
			_use(i, p)
		else:
			_snap_back(i, p)
			_reject(i)
	else:
		_snap_back(i, p)


func _snap_back(i: int, from: Vector2) -> void:
	_return_from[i] = from
	_return_k[i] = 1.0


# ---------------------------------------------------------------- 用掉一步

func _use(i: int, from: Vector2) -> void:
	var opt := _opts[i]
	_busy = true
	_step += 1
	hovered = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	hide_prompt()

	if not opt.sfx_step.is_empty():
		AudioDirector.play_sfx(opt.sfx_step)

	# 被拖来的那件先滑进框心，再化成成品 —— 草图里「拖到中间，出现成品」
	var node := _items[i]
	_held = i
	node.position = from
	var tw := create_tween()
	tw.tween_property(node, "position", station, 0.30) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", Vector2.ONE * _opts[i].scale_k * 0.72, 0.30)
	# 等定时器而不是 tw.finished：补间被下一条 kill 时协程不会永远挂着
	await get_tree().create_timer(0.32, false).timeout
	_held = -1
	node.visible = false
	node.position = _rest[i]
	node.scale = Vector2.ONE * _opts[i].scale_k

	_spawn_made(opt)
	Vfx.motes(self, Rect2(station - Vector2(60, 60), Vector2(120, 120)), 14,
			Color(1.0, 0.96, 0.86, 0.75), -9.0, Vector2(0.05, 0.16))

	await get_tree().create_timer(0.24, false).timeout
	_busy = false
	if _step >= _queue.size():
		_complete()
	elif gated_steps:
		_run_os(_step)


## 成品：从框心轻轻弹出来，前面做的几件往后退一层
func _spawn_made(opt: InteractOption) -> void:
	var tex := Stage2Assets.tex(opt.produced_art)
	if tex == null:
		return
	if replace_made:
		_retire_made()
	var s := Sprite2D.new()
	s.texture = tex
	s.position = station + made_step * float(_made.size())
	s.scale = Vector2.ONE * made_scale * 0.4
	s.modulate.a = 0.0
	_made_root.add_child(s)
	_made.append(s)

	var tw := create_tween().set_parallel(true)
	tw.tween_property(s, "scale", Vector2.ONE * made_scale, 0.55) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "modulate:a", 1.0, 0.35) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## 上一步的样子原地淡出再删掉 —— 不删的话，两张形状不同的图会从边缘互相透出来
func _retire_made() -> void:
	for s in _made:
		if not is_instance_valid(s):
			continue
		var tw := create_tween()
		tw.tween_property(s, "modulate:a", 0.0, 0.28) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_callback(s.queue_free)
	_made.clear()


func _reject(i: int) -> void:
	var opt := _opts[i] if i < _opts.size() else null
	_wobble[i] = 1.0
	miss(i)
	if opt != null and not opt.miss_text.strip_edges().is_empty():
		# miss_speaker 非空 = 这句是人物说的（书桌关爸爸的「没关系，慢慢来」），
		# 底部对话框按说话人换字色；留空仍是旁白式提示。
		_say_gated(opt.miss_text, 2.4, opt.miss_speaker)


func _complete() -> void:
	if data == null:
		return
	solved = true
	unlocked = false
	hide_prompt()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	cue_success()
	if _station_glow != null:
		_station_glow.modulate.a = 0.0
	await speak(data.line_list())
	await speak(data.tail_list())
	finish()


# ---------------------------------------------------------------- 存档状态

func is_resolving() -> bool:
	return (_busy or _drag_item >= 0) and not _completed


func save_state() -> Dictionary:
	var s := super.save_state()
	s["step"] = _step
	s["os_step"] = _os_step
	s["intro_played"] = _intro_played
	s["intro_finished"] = _intro_finished
	return s


func restore_state(state: Dictionary) -> void:
	super.restore_state(state)
	if state.is_empty():
		return
	_step = clampi(int(state.get("step", 0)), 0, _queue.size())
	_busy = false
	_drag_item = -1
	_held = -1
	_gated = false
	# 读档回到具体那一步，已经念过的台词不再重播
	_os_step = _step
	_intro_played = bool(state.get("intro_played", _step > 0))
	_intro_finished = bool(state.get("intro_finished", _step > 0))
	_apply_progress()


func _restore_solved() -> void:
	_step = _queue.size()
	_busy = false
	_drag_item = -1
	_held = -1
	_gated = false
	_os_step = _step
	_apply_progress()


## 把「做到第 n 步」直接摆成画面：用掉的原料消失，成品按顺序排在台面上。
func _apply_progress() -> void:
	for s in _made:
		if is_instance_valid(s):
			s.queue_free()
	_made.clear()

	for idx in range(_queue.size()):
		var opt_idx: int = _queue[idx]
		if opt_idx < _items.size():
			_items[opt_idx].visible = idx >= _step
			_items[opt_idx].position = _rest[opt_idx]
			_return_k[opt_idx] = 0.0
		if not replace_made and idx < _step:
			var tex := Stage2Assets.tex(_opts[opt_idx].produced_art)
			if tex != null:
				var s := Sprite2D.new()
				s.texture = tex
				_made_root.add_child(s)
				_made.append(s)

	if replace_made:
		if _step > 0:
			var last: int = _queue[_step - 1]
			var tex := Stage2Assets.tex(_opts[last].produced_art)
			if tex != null:
				var s := Sprite2D.new()
				s.texture = tex
				s.position = station
				s.scale = Vector2.ONE * made_scale
				_made_root.add_child(s)
				_made.append(s)
	else:
		for idx in range(_made.size()):
			_made[idx].position = station + made_step * float(idx)
			_made[idx].scale = Vector2.ONE * made_scale
			_made[idx].modulate.a = 1.0
	queue_redraw()


# ---------------------------------------------------------------- 绘制

func _draw() -> void:
	# 正式美术版：中央制作区是 ui_canvas_mat.png 贴图，不再画红虚线框。
	# 注意判定区 _box() / drop_padding 照旧参与拖拽落点，只是不显示。
	if not draw_station_box:
		return
	# 中央那圈红色虚线：手绘抖边 + 跳段描线，不是几何矩形
	var box := _box()
	var ring := Art.wobble_rrect(box, 34.0, 3.4, 6.7, 13.0)
	var n := ring.size()
	if n < 4:
		return
	var pulse: float = 0.62 + 0.24 * Vfx.breathe(t, 0.35)
	var ink := Color(0.84, 0.25, 0.20, 0.84 * pulse)
	# 手里那件已经进框时整圈提亮，给落点一个明确的回馈
	if _drag_item >= 0 and box.grow(drop_padding).has_point(_drag_at):
		ink.a = minf(1.0, ink.a + 0.24)
	var i := 0
	while i < n:
		var seg := ring.slice(i, mini(i + 4, n))
		if seg.size() >= 2:
			draw_polyline(seg, ink, 3.6, true)
		i += 7
