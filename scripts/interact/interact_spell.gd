class_name InteractSpell
extends BaseInteract
## 交互预制体 · 把被风吹散的话拖回来（第二关：爸爸在风筝下面说的话）
##
## 一句话先完整地排在槽位上，停一会儿，被风吹散成字块；
## 玩家把字块拖回空槽 —— 拖到已经有块的槽位就两块换位，随时可以再换，不用重来。
## 一句拼好就换下一句（InteractData.rounds），最后一句拼完才算这一关做完。
##
## 槽位与字块全部由 _draw() 画，不建节点：字块数是数据决定的，
## 加一句话只需要在数据里多写一份 SpellRound。

@export_group("Slots")
@export var slot_y: float = 62.0
@export var slot_height: float = 82.0
@export var slot_gap: float = 16.0
@export var slot_min_width: float = 96.0

@export_group("Chips")
@export var chip_height: float = 74.0
## 散落时离槽位那一行多远（负 = 更高，像被吹上去）
@export var scatter_y: float = -132.0
## 散落时的上下错落幅度
@export var scatter_spread: float = 62.0
## 松开时离槽中心多近算放进去
@export var snap_radius: float = 108.0
@export var chip_text_size: int = 34

@export_group("Intro")
## 完整句子先停多久让玩家看清
@export var intro_hold: float = 1.05
## 被吹散用多久
@export var scatter_time: float = 0.62

@export_group("Ink")
@export var ink_color: Color = Color(0.99, 0.97, 0.92)
@export var chip_color: Color = Color(0.30, 0.42, 0.52, 0.55)
@export var slot_edge: Color = Color(0.94, 0.98, 1.0, 0.42)
@export var hot_edge: Color = Color(1.0, 0.90, 0.68, 0.95)

var _rounds: Array[SpellRound] = []
var _round: int = 0
var _words: Array[String] = []
var _slot_widths: Array[float] = []
var _slot_xs: Array[float] = []

## 字块的显示顺序：_chips[i] = 这个字块对应第几个词（也就是它该去的槽位）
var _chips: Array[int] = []
## 每块在散落时停的位置
var _scatter: Array[Vector2] = []
## 每块在哪个槽（-1 = 还在外面飘）
var _slot_of: Array[int] = []

var _drag: int = -1
var _drag_pos: Vector2 = Vector2.ZERO
var _drag_from_slot: int = -1
var _hover_slot: int = -1

## 开场「完整一句话」的计时（0 起，intro_hold 之后才开始散）
var _intro: float = 0.0
var _round_done: bool = false
## 拼对的那一下：所有槽亮一下
var _flash: float = 0.0


func _on_ready() -> void:
	if data != null:
		_rounds = data.round_list()
	if _rounds.is_empty():
		push_warning("[spell] %s 没有 rounds —— 这一关会什么都拼不出来"
				% String(name))
		return
	_build_round(0)


# ---------------------------------------------------------------- 一轮的布置

func _build_round(idx: int) -> void:
	_round = clampi(idx, 0, _rounds.size() - 1)
	_round_done = false
	_intro = 0.0
	_drag = -1
	_drag_from_slot = -1
	_hover_slot = -1
	_flash = 0.0

	_words = _rounds[_round].words.duplicate()

	_slot_widths.clear()
	var total: float = 0.0
	for w in _words:
		var sw: float = maxf(_word_width(w) + 46.0, slot_min_width)
		_slot_widths.append(sw)
		total += sw
	total += slot_gap * float(maxi(_words.size() - 1, 0))

	var x: float = -total * 0.5
	_slot_xs.clear()
	for i in range(_words.size()):
		_slot_xs.append(x + _slot_widths[i] * 0.5)
		x += _slot_widths[i] + slot_gap

	# 显示顺序打乱，但种子固定 —— 存档读回来还是同一副牌
	_chips.clear()
	for i in range(_words.size()):
		_chips.append(i)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4211 + _round * 97
	for i in range(_chips.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: int = _chips[i]
		_chips[i] = _chips[j]
		_chips[j] = tmp

	_slot_of.clear()
	_scatter.clear()
	for i in range(_chips.size()):
		_slot_of.append(-1)
		var cx: float = float(i) - float(_chips.size() - 1) * 0.5
		_scatter.append(Vector2(
				cx * (chip_height + 22.0),
				scatter_y + sin(float(i) * 2.1 + float(_round)) * scatter_spread))
	queue_redraw()


func _word_width(key: String) -> float:
	return Vfx.measure(Loc.t(key), chip_text_size)


# ---------------------------------------------------------------- 位置

## 开场散开程度：0 = 还排在槽位上（完整一句），1 = 散光了
func _scatter_k() -> float:
	if intro_hold <= 0.001:
		return 1.0
	return clampf((_intro - intro_hold) / maxf(scatter_time, 0.01), 0.0, 1.0)


func _slot_rect(s: int) -> Rect2:
	if s < 0 or s >= _slot_xs.size():
		return Rect2()
	var w: float = _slot_widths[s]
	return Rect2(_slot_xs[s] - w * 0.5, slot_y - slot_height * 0.5, w, slot_height)


## 字块当前该画在哪（拖动中的那块用鼠标位置）
func _chip_center(i: int) -> Vector2:
	if i == _drag:
		return _drag_pos
	var s := _slot_of[i]
	if s >= 0:
		return Vector2(_slot_xs[s], slot_y)
	# 还没入槽：从「正确位置」飘到散落点
	var home := Vector2(_slot_xs[_chips[i]], slot_y)
	var away := _scatter[i] if i < _scatter.size() else home + Vector2(0, scatter_y)
	var p: Vector2 = home.lerp(away, Vfx.smooth01(_scatter_k()))
	p.y += sin(t * 0.85 + float(i) * 1.7) * 3.5 * _scatter_k()
	return p


func _chip_rect(i: int) -> Rect2:
	var c := _chip_center(i)
	var w: float = maxf(_word_width(_words[_chips[i]]) + 34.0, 74.0)
	return Rect2(c.x - w * 0.5, c.y - chip_height * 0.5, w, chip_height)


# ---------------------------------------------------------------- 输入

func _hit_test(p: Vector2) -> bool:
	if _round_done or _scatter_k() < 0.999:
		return false
	for i in range(_chips.size()):
		if _chip_rect(i).has_point(p):
			return true
	return false


func _on_process(delta: float) -> void:
	_intro += delta
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 2.2)

	_hover_slot = -1
	if _drag < 0 and _scatter_k() >= 0.999 and not _round_done:
		_hover_slot = _slot_at(mouse)


func _on_press(p: Vector2) -> void:
	if _round_done or _scatter_k() < 0.999 or data == null:
		return
	for i in range(_chips.size() - 1, -1, -1):
		if not _chip_rect(i).has_point(p):
			continue
		_drag = i
		_drag_from_slot = _slot_of[i]
		_slot_of[i] = -1
		_drag_pos = p
		if not data.sfx_pick.is_empty():
			AudioDirector.play_sfx(data.sfx_pick)
		return


func _on_motion(p: Vector2) -> void:
	if _drag < 0:
		return
	var vp := get_viewport_rect()
	var g := to_global(p)
	g.x = clampf(g.x, vp.position.x + 60.0, vp.end.x - 60.0)
	g.y = clampf(g.y, vp.position.y + 40.0, vp.end.y - 40.0)
	_drag_pos = to_local(g)


func _on_release(p: Vector2) -> void:
	if _drag < 0:
		return
	var i := _drag
	_drag = -1
	var s := _slot_at(p)
	if s < 0:
		# 没放进任何槽：留在外面（原来的槽位也空出来），不惩罚
		_drag_from_slot = -1
		return
	var other := _chip_in_slot(s)
	if other >= 0 and other != i:
		# 槽里已经有一块：两块换位（被顶走的那块退到原来的槽，或留在外面）
		_slot_of[other] = _drag_from_slot
	_slot_of[i] = s
	_drag_from_slot = -1
	if not data.sfx_open.is_empty():
		AudioDirector.play_sfx(data.sfx_open)
	if _is_solved():
		_on_round_done()


## 离鼠标最近的槽（在槽里，或离槽中心够近）
func _slot_at(p: Vector2) -> int:
	var best := -1
	var best_d: float = snap_radius
	for s in range(_words.size()):
		var r := _slot_rect(s)
		if r.has_point(p):
			return s
		var d: float = p.distance_to(r.get_center())
		if d < best_d:
			best_d = d
			best = s
	return best


func _chip_in_slot(s: int) -> int:
	for i in range(_slot_of.size()):
		if _slot_of[i] == s:
			return i
	return -1


## 每一块都在自己该在的槽里
func _is_solved() -> bool:
	if _chips.is_empty():
		return false
	for i in range(_chips.size()):
		if _slot_of[i] < 0 or _slot_of[i] != _chips[i]:
			return false
	return true


# ---------------------------------------------------------------- 一轮拼好

func _on_round_done() -> void:
	if _round_done:
		return
	_round_done = true
	_flash = 1.0
	unlocked = false
	hide_prompt()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if data != null and not data.sfx_success.is_empty():
		AudioDirector.play_sfx(data.sfx_success)

	var serial := _preview_serial
	await speak(_rounds[_round].line_list())
	if serial != _preview_serial or _completed:
		return

	var next := _round + 1
	if next >= _rounds.size():
		cue_success()
		await speak(data.tail_list())
		finish()
		return

	# 还有下一句：把槽位腾空、新字块飘进来
	_build_round(next)
	unlocked = true
	if not _completed:
		restore_prompt()


# ---------------------------------------------------------------- 存档状态

func is_resolving() -> bool:
	return _round_done and not _completed


func cancel_gesture() -> void:
	if _drag < 0:
		return
	_slot_of[_drag] = _drag_from_slot
	_drag = -1
	_drag_from_slot = -1


func save_state() -> Dictionary:
	var s := super.save_state()
	var chips: Array[int] = []
	for v in _chips:
		chips.append(int(v))
	var slots: Array[int] = []
	for v in _slot_of:
		slots.append(int(v))
	s["round"] = _round
	s["chips"] = chips
	s["slots"] = slots
	s["intro"] = intro_hold + scatter_time
	return s


func restore_state(state: Dictionary) -> void:
	super.restore_state(state)
	if state.is_empty() or _rounds.is_empty():
		return

	var saved_chips: Variant = state.get("chips", [])
	if saved_chips is Array and (saved_chips as Array).size() == _words.size():
		_chips.clear()
		for raw in (saved_chips as Array):
			_chips.append(int(raw))

	var slots: Variant = state.get("slots", [])
	if slots is Array and (slots as Array).size() == _chips.size():
		_slot_of.clear()
		for raw in (slots as Array):
			_slot_of.append(int(raw))

	# 读档不该再看一遍「完整句子散开」：直接是散开后的样子
	_intro = intro_hold + scatter_time
	_round_done = _is_solved()


func _restore_solved() -> void:
	# 已经全部拼完：把最后一句摆成对的
	if _rounds.is_empty():
		return
	_build_round(_rounds.size() - 1)
	for i in range(_chips.size()):
		_slot_of[i] = _chips[i]
	_round_done = true
	_intro = intro_hold + scatter_time
	_flash = 0.0


# ---------------------------------------------------------------- 绘制

func _draw() -> void:
	if _words.is_empty():
		return
	_draw_slots()
	_draw_chips()


func _draw_slots() -> void:
	for s in range(_words.size()):
		var r := _slot_rect(s)
		var hot: bool = s == _hover_slot
		var filled: bool = _chip_in_slot(s) >= 0
		var edge := slot_edge.lerp(hot_edge, 1.0 if hot else 0.0)
		if _flash > 0.0:
			edge = edge.lerp(hot_edge, Vfx.smooth01(_flash) * 0.8)
		var alpha: float = edge.a * (0.35 if filled else 1.0)

		var pts := Art.rrect(r, 16.0)
		pts.append(pts[0])
		draw_polyline(pts, Color(edge.r, edge.g, edge.b, alpha), 2.0, true)

		# 空槽底部一条淡淡的下划线：告诉玩家这里还能放
		if not filled:
			var y := r.position.y + r.size.y * 0.5 + 22.0
			draw_line(Vector2(r.position.x + 18.0, y),
					Vector2(r.end.x - 18.0, y),
					Color(edge.r, edge.g, edge.b, alpha * 0.30), 2.0)


func _draw_chips() -> void:
	for i in range(_chips.size()):
		var c := _chip_center(i)
		var dragging: bool = i == _drag
		var w: float = maxf(_word_width(_words[_chips[i]]) + 34.0, 74.0)
		var k: float = 1.06 if dragging else 1.0
		var r := Rect2(c - Vector2(w, chip_height) * 0.5 * k, Vector2(w, chip_height) * k)
		var fade: float = 1.0
		# 正在散开的那一段：越靠后的字块越晚出现，像被风一片片卷走
		if _scatter_k() < 0.999:
			fade = clampf(_scatter_k() * 1.4 + 0.25, 0.0, 1.0)

		Art.wash(self, r.get_center() + Vector2(0, 40), r.size.x * 0.44, 11.0,
				Color(0.10, 0.14, 0.18, 0.26 * fade), 4, 0.02, i + 21)
		draw_colored_polygon(Art.rrect(r, 15.0),
				Color(chip_color.r, chip_color.g, chip_color.b, chip_color.a * fade))

		var edge := slot_edge if not dragging else hot_edge
		var pts := Art.rrect(r, 15.0)
		pts.append(pts[0])
		draw_polyline(pts, Color(edge.r, edge.g, edge.b, edge.a * fade), 2.0, true)

		Vfx.text(self, r.get_center(), Loc.t(_words[_chips[i]]), chip_text_size,
				Color(ink_color.r, ink_color.g, ink_color.b, fade),
				Color(0.10, 0.14, 0.18, 0.55 * fade), 7)
