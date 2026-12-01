class_name InteractBlocks
extends BaseInteract
## 交互预制体 · 字块归位
##
## 床上散着几块字，点一下它自己飞回上面的对话框 —— 不用排序、不用拼，
## 每块字都知道自己该落在哪一格（顺序就是 InteractData.options 的顺序）。
## 全部归位之后，那句话自己连起来，这一件交互就做完了。
##
## 它只负责「字块」这件事：那句话是什么、念完之后说什么，全在数据里。

@export_group("Blocks")
## 字块的字号与内边距
@export var block_font: int = 40
@export var pad_x: float = 20.0
@export var pad_y: float = 14.0
## 对话框那一行的中线高度（本地坐标）
@export var slot_y: float = -272.0
## 归位后「字与字」之间留的空。中文句子是连写的，留缝就散了；
## 英文每个词之间本来就要空一格，所以按语言分开给。
@export var join_gap_zh: float = 0.0
@export var join_gap_en: float = 10.0
## 飞回去用多久
@export var fly_time: float = 0.62

@export_group("Box")
## 对话框的边距与外框颜色
@export var box_pad: Vector2 = Vector2(44.0, 26.0)
@export var ink_color: Color = Color(0.34, 0.26, 0.20)
@export var card_color: Color = Color(1.0, 0.995, 0.975)

var _opts: Array[InteractOption] = []
var _rest: Array[Vector2] = []
var _size: Array[Vector2] = []
var _text_w: Array[float] = []
var _placed: Array[bool] = []
var _fly: Array[float] = []
var _hover_idx: int = -1
var _slot_x: Array[float] = []
var _total_w: float = 0.0
var _resolving: bool = false


func _on_ready() -> void:
	if data != null:
		_opts = data.option_list()

	var i := 0
	while true:
		var node := get_node_or_null("Block%d" % i) as Node2D
		if node == null:
			break
		_rest.append(node.position)
		_placed.append(false)
		_fly.append(0.0)
		i += 1
	# 场景里摆了几块就做几块：没摆到的选项直接丢掉，不至于点到空气
	if _rest.size() < _opts.size():
		_opts.resize(_rest.size())
	_loc_changed()
	Loc.language_changed.connect(_on_lang)


func _on_lang(_code: String) -> void:
	_loc_changed()
	queue_redraw()


## 字号与语言有关：英文块比中文块宽，格子要重算。
## 归位那一行的位置按「只算字」来排 —— 卡片的那圈内边距是给散落的字块用的，
## 一旦落进句子就不该再占位置，否则中文读起来是一截一截的。
func _loc_changed() -> void:
	_size.clear()
	_slot_x.clear()
	_text_w.clear()
	var gap: float = join_gap_zh if Loc.language().begins_with("zh") else join_gap_en
	var total: float = 0.0
	for opt in _opts:
		var s: String = Loc.t(opt.label)
		var tw: float = Vfx.measure(s, block_font)
		_text_w.append(tw)
		_size.append(Vector2(tw + pad_x * 2.0, float(block_font) + pad_y * 2.0))
		total += tw
	total += gap * float(maxi(_opts.size() - 1, 0))
	_total_w = total
	var x: float = -total * 0.5
	for tw in _text_w:
		_slot_x.append(x + tw * 0.5)
		x += tw + gap


func _on_unlock() -> void:
	queue_redraw()


func _on_process(delta: float) -> void:
	_hover_idx = -1
	if not _resolving:
		for i in range(_rest.size()):
			if _placed[i]:
				continue
			if _rect_at(i).has_point(mouse):
				_hover_idx = i
	queue_redraw()


# ---------------------------------------------------------------- 命中

func _rect_at(i: int) -> Rect2:
	if i >= _size.size():
		return Rect2()
	var s: Vector2 = _size[i]
	var pos: Vector2 = _pos_of(i)
	return Rect2(pos - s * 0.5, s)


## 一块字此刻在哪：散着的时候在原位（有一点呼吸浮动），归位后落在自己的格子里
func _pos_of(i: int) -> Vector2:
	var k: float = Vfx.ease_out(_fly[i]) if i < _fly.size() else 0.0
	var rest: Vector2 = _rest[i] if i < _rest.size() else Vector2.ZERO
	var target := Vector2(_slot_x[i] if i < _slot_x.size() else 0.0, slot_y)
	if k <= 0.001:
		return rest + Vector2(0.0, sin(t * 1.1 + float(i) * 1.7) * 3.0)
	if k >= 0.999:
		return target
	return rest.lerp(target, k) + Vector2(0.0, -sin(k * PI) * 26.0)


func _hit_test(p: Vector2) -> bool:
	if _resolving:
		return false
	for i in range(_rest.size()):
		if not _placed[i] and _rect_at(i).has_point(p):
			return true
	return false


func _on_press(p: Vector2) -> void:
	if _resolving:
		return
	for i in range(_rest.size()):
		if not _placed[i] and _rect_at(i).has_point(p):
			_send_home(i)
			return


# ---------------------------------------------------------------- 归位

func _send_home(i: int) -> void:
	if _placed[i]:
		return
	_placed[i] = true
	hovered = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	AudioDirector.play_sfx(&"paper")
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: _fly[i] = v, 0.0, 1.0, fly_time) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	AudioDirector.play_sfx(&"cloth", -22.0)
	queue_redraw()
	_check_done()


func _check_done() -> void:
	if _resolving:
		return
	for v in _placed:
		if not v:
			return
	_resolving = true
	unlocked = false
	announce_answered(&"")
	hide_prompt()
	if data != null and not data.sfx_success.is_empty():
		AudioDirector.play_sfx(data.sfx_success)
	cue_success()
	# 整句话亮一下再念
	await get_tree().create_timer(0.7, false).timeout
	if data != null:
		await speak(data.line_list())
	finish()


# ---------------------------------------------------------------- 存档

func save_state() -> Dictionary:
	var s := super.save_state()
	s["placed"] = _placed.duplicate()
	return s


func restore_state(state: Dictionary) -> void:
	super.restore_state(state)
	if state.is_empty():
		return
	var raw: Variant = state.get("placed", [])
	if raw is Array:
		for i in range(mini(_placed.size(), (raw as Array).size())):
			_placed[i] = bool((raw as Array)[i])
			_fly[i] = 1.0 if _placed[i] else 0.0
	_resolving = false
	_loc_changed()


func _restore_solved() -> void:
	for i in range(_placed.size()):
		_placed[i] = true
		_fly[i] = 1.0
	_resolving = false


func is_resolving() -> bool:
	return _resolving


# ---------------------------------------------------------------- 绘制

func _draw() -> void:
	if data == null:
		return
	_draw_box()
	for i in range(_opts.size()):
		_draw_block(i)


## 上面那个「对话框」：一条很淡的圆角框，字块归位后正好落在框里
func _draw_box() -> void:
	if _total_w <= 0.0:
		return
	var h: float = float(block_font) + pad_y * 2.0
	var r := Rect2(-_total_w * 0.5 - box_pad.x, slot_y - h * 0.5 - box_pad.y,
			_total_w + box_pad.x * 2.0, h + box_pad.y * 2.0)
	draw_colored_polygon(Art.rrect(r, 26.0), Color(1.0, 1.0, 1.0, 0.16))
	var pts := Art.rrect(r, 26.0)
	pts.append(pts[0])
	draw_polyline(pts, Color(ink_color.r, ink_color.g, ink_color.b, 0.16), 2.0, true)


func _draw_block(i: int) -> void:
	if i >= _size.size():
		return
	var k: float = Vfx.ease_out(_fly[i]) if i < _fly.size() else 0.0
	var pos := _pos_of(i)
	var s: Vector2 = _size[i]
	var hot: float = 1.0 if i == _hover_idx else 0.0
	var settle: float = clampf(k, 0.0, 1.0)

	var rr := Rect2(pos - s * 0.5 - Vector2(0.0, 4.0 * hot), s)
	# 归位之后不再有「卡片」的厚度，只剩字落在纸上
	var card_a: float = lerpf(0.92, 0.0, settle)
	if card_a > 0.01:
		Art.wash(self, rr.get_center() + Vector2(0.0, 26.0), s.x * 0.42, 14.0,
				Color(0.40, 0.30, 0.20, 0.12 * card_a), 4, 0.02, i + 2)
		draw_colored_polygon(Art.rrect(rr, 14.0),
				Color(card_color.r, card_color.g, card_color.b, card_a))
		var edge := Color(0.72, 0.60, 0.46, 0.40 * card_a).lerp(
				Color(0.88, 0.58, 0.30, 0.85 * card_a), hot)
		var pts := Art.rrect(rr, 14.0)
		pts.append(pts[0])
		draw_polyline(pts, edge, 2.0, true)

	var col := Color(ink_color.r, ink_color.g, ink_color.b, lerpf(0.94, 0.88, settle))
	Vfx.text(self, pos, Loc.t(_opts[i].label), block_font, col,
			Color(1.0, 0.99, 0.96, 0.55 * card_a), 6)
