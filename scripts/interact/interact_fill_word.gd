class_name InteractFillWord
extends BaseInteract
## 交互预制体 · 填词
## 纸面上一句被留白的话 + 几张词卡。选中的词落进空格，纸面外的事（日头、天色）
## 由关卡自己的装饰响应 LevelDirector.interact_completed 去演 —— 这里只负责「填」。
##
## 正解走 correct=true；彩蛋项用 variant 标记，一样算通过，只是把分支名带出去。

@export_group("Sentence")
@export var sentence_baseline: float = -70.0
@export var sentence_size: int = 54
@export var blank_width: float = 210.0
@export var blank_gap: float = 22.0
## 两行版式：head（「太阳是」）单独居中一行，横线 + 句号（「____。」）
## 另起一行居中，词卡就在横线下方那一行。关掉时保持老的横排一行。
@export var two_line: bool = false
## 第二行（横线 + 句号）相对节点原点的 y。head 仍在 sentence_baseline。
@export var second_line_y: float = 4.0

## 分支没有台词可念时，让画面自己展示多久再退回。
## 太阳关删掉彩蛋字幕之后靠它撑住「看一眼」的时长，否则彩蛋会一闪就没。
@export var silent_preview_hold: float = 1.8

## 纸面是画出来的，不是子节点 —— 子节点会盖在 _draw() 写的字上面。
@export_group("Paper")
@export var paper_texture: Texture2D
@export var paper_scale: float = 0.78

@export_group("Chips")
@export var chip_size: Vector2 = Vector2(190.0, 80.0)
@export var chip_gap: float = 22.0
@export var chip_y: float = 70.0
@export var shuffle_chips: bool = true
## 词卡前面标 A / B / C，像试卷的选择题（太阳关用）。
## 只影响显示：填进空格的仍然是词本身，不带字母。
@export var chip_letters: bool = false

const CHIP_LETTERS := "ABCDEF"

@export_group("Ink")
@export var ink_color: Color = Color(0.30, 0.22, 0.17)
@export var card_color: Color = Color(1.0, 0.995, 0.975)
@export var fill_glow: Color = Color(1.0, 0.84, 0.52)

var _chips: Array[InteractOption] = []
var _hover_idx: int = -1
## 每张词卡当前的「抬起量」0..1。hover 时平滑推到 1，移开再平滑回落 ——
## 以前是直接写 off = -6，鼠标一进一出词卡就整块瞬移，看着像卡了一下。
var _lift: Array[float] = []
var _filled: bool = false
var _fill_k: float = 0.0
var _chosen: String = ""
var _shake: float = 0.0
var _shake_idx: int = -1
## 正演着「先看一眼」的分支（绿太阳）：词已经落进空格、纸面外正在演，
## 但这一关还没做完 —— 演完要自己退回选词。
var _previewing: bool = false


func _on_ready() -> void:
	if data != null:
		_chips = data.option_list()
	if shuffle_chips:
		_chips.shuffle()
	_lift.resize(_chips.size())
	_lift.fill(0.0)


func _on_unlock() -> void:
	pass


func _on_process(delta: float) -> void:
	_shake = maxf(0.0, _shake - delta * 3.0)
	if _filled:
		_fill_k = minf(1.0, _fill_k + delta * 2.4)
	elif _fill_k > 0.0:
		# 回退：同一条曲线倒着走 —— 词从空格里退出去，词卡从画面下方升回原位。
		# 直接把它归零会让四张卡一瞬间跳回来，看着像闪了一下。
		_fill_k = maxf(0.0, _fill_k - delta * 2.8)

	_hover_idx = -1
	if _fill_k <= 0.001:
		for i in range(_chips.size()):
			if _chip_rect(i).has_point(mouse):
				_hover_idx = i

	# 抬起量指数平滑：与帧率无关，60fps / 144fps 都是同一条曲线
	var follow: float = Vfx.follow(delta, 16.0)
	for i in range(_lift.size()):
		var want: float = 1.0 if i == _hover_idx else 0.0
		_lift[i] = lerpf(_lift[i], want, follow)


func _hit_test(p: Vector2) -> bool:
	# 词落进空格之后（无论是完成还是只看一眼）都不再接新的点击
	if _filled or _previewing:
		return false
	for i in range(_chips.size()):
		if _chip_rect(i).has_point(p):
			return true
	return false


func _chip_rect(i: int) -> Rect2:
	var n := maxi(_chips.size(), 1)
	var total: float = float(n) * chip_size.x + float(n - 1) * chip_gap
	var x0: float = -total * 0.5
	return Rect2(x0 + float(i) * (chip_size.x + chip_gap), chip_y,
			chip_size.x, chip_size.y)


# ---------------------------------------------------------------- 交互

func _on_press(p: Vector2) -> void:
	if _filled or _previewing:
		return
	for i in range(_chips.size()):
		if not _chip_rect(i).has_point(p):
			continue
		var opt := _chips[i]
		if opt.hold_preview:
			_preview(opt)
		elif opt.correct or not opt.variant.is_empty():
			_accept(opt)
		else:
			_reject(i, opt)
		return


## 「先看一眼」：词照样落进空格，纸面外的景（绿太阳）照样演，
## 但这一关不算做完 —— 演完把词退出来，选择权交回玩家。
## 与 _accept 共用同一条 announce_answered，所以 SunReveal 分不出这是预览还是正解，
## 回退时靠 announce_reverted 让它把太阳收回去。
func _preview(opt: InteractOption) -> void:
	if _previewing or _completed:
		return
	_previewing = true
	_filled = true
	_chosen = opt.label
	_shake_idx = -1
	_shake = 0.0
	hovered = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)

	if not opt.sfx_override.is_empty():
		override_success_sfx(opt.sfx_override)
	if data != null and not data.sfx_open.is_empty():
		AudioDirector.play_sfx(data.sfx_open)

	announce_answered(opt.variant)

	var serial := _preview_serial
	var preview_lines := opt.line_list()
	if opt.preview_bubble or preview_lines.is_empty():
		# 台词交给关卡自己的对话气泡（人物头顶那块），或者压根没台词：
		# 这里只负责让画面停够时间，别一闪就退回去。
		await get_tree().create_timer(silent_preview_hold, false).timeout
	else:
		await speak(preview_lines)
	# 这段等待里可能已经换关 / 被别的路径接手（读档、暂停菜单返回主菜单）
	if serial != _preview_serial or _completed:
		return
	_revert(opt)


## 把这一眼收回来：清掉「已答过」与填进去的词，让 _fill_k 平滑退回 0
func _revert(opt: InteractOption) -> void:
	_previewing = false
	_filled = false
	_chosen = ""
	announce_reverted(opt.variant)
	if not opt.preview_hint.strip_edges().is_empty():
		say(opt.preview_hint, 2.2, false)


func _accept(opt: InteractOption) -> void:
	_previewing = false
	solved = true
	unlocked = false
	hide_prompt()
	hovered = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)

	_filled = true
	_chosen = opt.label
	_shake_idx = -1
	if not opt.sfx_override.is_empty():
		override_success_sfx(opt.sfx_override)

	if data != null and not data.sfx_open.is_empty():
		AudioDirector.play_sfx(data.sfx_open)

	# 词刚落进空格就喊一声：太阳从现在开始爬，不等下面两句台词念完。
	announce_answered(opt.variant)

	await get_tree().create_timer(0.35, false).timeout
	cue_success()

	var lines := opt.line_list()
	if lines.is_empty() and data != null:
		lines = data.line_list()
	await speak(lines)
	finish(opt.variant)


func _reject(i: int, opt: InteractOption) -> void:
	_shake_idx = i
	_shake = 1.0
	miss(i)
	if not opt.miss_text.strip_edges().is_empty():
		say(opt.miss_text, 2.2, false)
	await get_tree().create_timer(1.2, false).timeout
	maybe_nudge()


# ---------------------------------------------------------------- 存档状态

func is_resolving() -> bool:
	return (_filled or _previewing) and not _completed


## 预览分支回退：把词卡的 hover / 词 / 音效覆盖都清干净，
## 让下一次无论选 green 还是 warm 都从同一个「什么都没选」的状态开始。
func _on_reverted(_variant: StringName) -> void:
	_filled = false
	_previewing = false
	_chosen = ""
	_hover_idx = -1
	_shake = 0.0
	_shake_idx = -1
	if _lift.size() != _chips.size():
		_lift.resize(_chips.size())
	for i in range(_lift.size()):
		_lift[i] = 0.0


func save_state() -> Dictionary:
	var s := super.save_state()
	var order: Array[String] = []
	for o in _chips:
		order.append(String(o.option_id))
	s["order"] = order
	s["chosen"] = _chosen
	return s


func restore_state(state: Dictionary) -> void:
	super.restore_state(state)
	if state.is_empty():
		return

	# 词卡的排列也是「这一刻的画面」：读回来不该重新洗一次
	var order: Variant = state.get("order", [])
	if order is Array and not _chips.is_empty():
		var by_id: Dictionary = {}
		for o in _chips:
			by_id[String(o.option_id)] = o
		var reordered: Array[InteractOption] = []
		for raw in (order as Array):
			var id := String(raw)
			if by_id.has(id):
				reordered.append(by_id[id] as InteractOption)
		if reordered.size() == _chips.size():
			_chips = reordered
		_lift.resize(_chips.size())
		_lift.fill(0.0)

	_chosen = String(state.get("chosen", ""))


func _restore_solved() -> void:
	_previewing = false
	_filled = true
	_fill_k = 1.0


# ---------------------------------------------------------------- 绘制

func _draw() -> void:
	if data == null:
		return
	_draw_paper()
	_draw_sentence()
	_draw_chips()


func _draw_paper() -> void:
	if paper_texture == null:
		return
	var size: Vector2 = paper_texture.get_size() * paper_scale
	draw_texture_rect(paper_texture, Rect2(-size * 0.5, size), false)


## 云朵纸片的墨迹左右不对称：贴图 720 宽，但 sentence_baseline 那行
## 左侧实心从相对中心 -254 才开始、右侧到 +354 —— 墨迹中心本身就比贴图中心
## 右偏约 50px。整句按贴图中心（total/2）摆，中文「太阳是 」短没事，
## 英文 "The sun feels " 长，首字母就压到左描边上（穿模）。
## 这里从贴图 alpha 现算那一行墨迹的左右内沿，句子按墨迹中心摆；
## 整句比墨迹宽时再收字号，保证不越界。
const SENTENCE_SAFE_MARGIN := 16.0
var _paper_ink: Dictionary = {}


## 取 sentence_baseline 那一行的墨迹范围（相对贴图标尺），带缓存。
func _paper_ink_rect() -> Dictionary:
	if _paper_ink.is_empty() and paper_texture != null:
		var img: Image = paper_texture.get_image()
		var w := img.get_width()
		var h := img.get_height()
		# 贴图中心对应节点原点；sentence_baseline 为负（向上）
		var sy := clampi(int(h * 0.5 + sentence_baseline), 0, h - 1)
		var left := -1
		var right := -1
		for x in range(w):
			if img.get_pixel(x, sy).a > 0.5:
				if left < 0:
					left = x
				right = x
		if left < 0:
			left = 0
			right = w - 1
		_paper_ink = {
			"center": ((left + right) * 0.5 - w * 0.5) * paper_scale,
			"half": (right - left) * 0.5 * paper_scale - SENTENCE_SAFE_MARGIN,
		}
	return _paper_ink


## 每行宽度：单行是一整条（head + 横线 + tail）；两行取较长的那一行。
func _line_widths(size: int) -> Array:
	var w_head := Vfx.measure(Loc.t(data.template_head), size)
	var w_tail := Vfx.measure(Loc.t(data.template_tail), size)
	if two_line:
		return [w_head, blank_width + blank_gap + w_tail]
	return [w_head + blank_gap * 2.0 + blank_width + w_tail]


func _sentence_font_size() -> int:
	var ink := _paper_ink_rect()
	var safe_half: float = ink.get("half", 320.0)
	var size := sentence_size
	for _i in range(12):
		var fits := true
		for w in _line_widths(size):
			if w > safe_half * 2.0:
				fits = false
				break
		if fits:
			break
		size -= 2
	return maxi(12, size)


## 各段的横坐标 + 填词的落点。两行版：head 独占第一行居中，
## 横线 + 句号组成第二行居中；单行版保持老的整句居中。
func _metrics() -> Dictionary:
	var size := _sentence_font_size()
	var head := Loc.t(data.template_head)
	var tail := Loc.t(data.template_tail)
	var w_head := Vfx.measure(head, size)
	var w_tail := Vfx.measure(tail, size)
	var ink_center: float = _paper_ink_rect().get("center", 0.0)
	if two_line:
		# 第二行整组（横线 + 间距 + 句号）按墨迹中心居中后，横线自身中心
		# = ink_center - (blank_gap + w_tail)/2，比墨迹中心偏左半个「间距+句号」。
		# head 必须对齐的是**横线**中心（也就是输入框正中），不是墨迹中心，
		# 否则「太阳是」看起来就比底下的空格右偏 —— 中文句号宽，偏得最明显。
		var row2_w := blank_width + blank_gap + w_tail
		var bx := ink_center - row2_w * 0.5
		var row_center := bx + blank_width * 0.5
		var head_x := row_center - w_head * 0.5
		return {
			"size": size,
			"head_x": head_x,
			"bx": bx,
			"tail_x": bx + blank_width + blank_gap,
			"head_y": sentence_baseline,
			"tail_y": second_line_y + 24.0,
			"line_y": second_line_y + 12.0,
			"fill": Vector2(row_center, second_line_y - 5.0),
		}
	var total := w_head + blank_gap * 2.0 + blank_width + w_tail
	var x := ink_center - total * 0.5
	return {
		"size": size,
		"head_x": x,
		"bx": x + w_head + blank_gap,
		"tail_x": x + w_head + blank_gap + blank_width + blank_gap,
		"head_y": sentence_baseline,
		"tail_y": sentence_baseline,
		"line_y": sentence_baseline + 12.0,
		"fill": Vector2(x + w_head + blank_gap + blank_width * 0.5, sentence_baseline - 20.0),
	}


func _draw_sentence() -> void:
	var m := _metrics()
	var size: int = m["size"]
	Vfx.text_at(self, Vector2(m["head_x"], m["head_y"]), Loc.t(data.template_head),
			size, ink_color)

	var bx: float = m["bx"]
	var by: float = m["line_y"]
	draw_line(Vector2(bx, by), Vector2(bx + blank_width, by - 2.0),
			Color(ink_color.r, ink_color.g, ink_color.b, 0.78), 4.0)
	draw_line(Vector2(bx + 2.0, by + 5.0), Vector2(bx + blank_width - 8.0, by + 3.0),
			Color(ink_color.r, ink_color.g, ink_color.b, 0.32), 2.0)

	Vfx.text_at(self, Vector2(m["tail_x"], m["tail_y"]), Loc.t(data.template_tail),
			size, ink_color)

	# 填进去的词：透明度快出慢收，缩放从 1.22 平滑回落到 1。
	# 用线性系数会「匀速放大然后硬停」，那一下看着就是卡顿 —— 这里走 ease_out，
	# 速度在落点自然收到 0。
	#
	# 判断用 _fill_k 而不是 _filled：回退时 _filled 已经为假，但词还要走完退场曲线，
	# 否则它会在一帧里凭空消失。
	if _fill_k <= 0.001:
		return
	var a: float = Vfx.ease_out(clampf(_fill_k * 1.6, 0.0, 1.0))
	var k: float = 1.0 + 0.22 * pow(1.0 - clampf(_fill_k * 3.0, 0.0, 1.0), 3.0)
	var center: Vector2 = m["fill"]
	for i in range(6):
		var k2 := float(i) / 5.0
		draw_circle(center, 36.0 + 112.0 * k2,
				Color(fill_glow.r, fill_glow.g, fill_glow.b, 0.058 * a * (1.0 - k2)))

	draw_set_transform(center, 0.0, Vector2(k, k))
	Vfx.text(self, Vector2.ZERO, Loc.t(_chosen), int(float(sentence_size) * 1.02),
			Color(ink_color.r, ink_color.g, ink_color.b, a),
			Color(1, 1, 1, 0.5 * a), 6)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_chips() -> void:
	for i in range(_chips.size()):
		var r := _chip_rect(i)
		var lift: float = _lift[i] if i < _lift.size() else 0.0
		var off: float = -6.0 * lift
		if _shake_idx == i:
			off += sin(t * 42.0) * 12.0 * _shake

		var fade := 1.0
		var drop := 0.0
		if _fill_k > 0.001:
			var mine: bool = _chips[i].correct or not _chips[i].variant.is_empty()
			var t0: float = 0.16 if mine else 0.28
			# 退场：淡出与下坠都走缓动，末段自然收住，不会「滑到一半突然消失」
			var p: float = clampf((_fill_k - t0) / 0.5, 0.0, 1.0)
			fade = 1.0 - Vfx.smooth01(p)
			drop = 64.0 * Vfx.ease_in(p)
			if fade <= 0.02:
				continue

		var rr := Rect2(r.position + Vector2(off, off * 0.5 + drop), r.size)
		Art.wash(self, rr.get_center() + Vector2(0, 44), rr.size.x * 0.42, 12.0,
				Color(0.42, 0.31, 0.20, 0.14 * fade), 5, 0.02, i + 3)
		draw_colored_polygon(Art.rrect(rr, 14.0),
				Color(card_color.r, card_color.g, card_color.b, fade))

		var idle_edge := Color(0.72, 0.60, 0.46, 0.40 * fade)
		var hot_edge := Color(0.88, 0.58, 0.30, 0.85 * fade)
		var edge := idle_edge.lerp(hot_edge, lift)
		var pts := Art.rrect(rr, 14.0)
		pts.append(pts[0])
		draw_polyline(pts, edge, 2.0, true)

		var caption := Loc.t(_chips[i].label)
		if chip_letters:
			caption = "%s. %s" % [CHIP_LETTERS.substr(i, 1), caption]
		Vfx.text(self, rr.get_center(), caption, 38,
				Color(ink_color.r, ink_color.g, ink_color.b, fade),
				Color(1, 1, 1, 0.45 * fade), 6)
