class_name ComicBubble
extends Node2D
## 漫画分镜关的画面内对话气泡（放风筝关专用，半透明手绘圆角框）。
##
## 台词分两种：
##   · 门控（present）：开场四句交给全局 DialogueGate，玩家左键推进 ——
##     逐字没显示完点一下补完整句，完整之后再点一下才切下一句，绝不自动换句。
##   · 自动（show_line）：选词 /「啊！」/「呜呜……」这些单句仍按 hold 自己淡出，
##     不吞点击，玩家在念台词时照样能点画面上的东西。
##
## 人物名称不写在气泡里，而是左上单独一个名牌方框（ui_dialogue_tag.png，
## 与第一关「西瓜的凉」的奶奶同一套）：糖糖 / 爸爸都走这里。
##
## 三档版式：
##   · bottom 图 1 横跨画面中下的大横气泡（开场四句）
##   · top    选词那一拍挪到画面上方，不盖三张词卡、也不盖「天空是___的」；
##            气泡整体挂在 CanvasLayer 9，压住中间那条分格白沟，不会被分割覆盖
##   · small  图 5 右格中部的小圆气泡（「啊！」/「呜呜……」）
##
## 全程纯状态机（delay → 逐字 → hold → 淡出），没有协程、没有补间：
## 同一个 modulate:a 只有这一处在写，被 clear_now() / 下一句打断也不会留鬼影。

const CHAR_DELAY := 0.028
const INK := Color(0.19, 0.18, 0.17, 0.92)
const PAPER := Color(1.0, 0.996, 0.975, 0.78)
const BOTTOM_RECT := Rect2(196.0, 452.0, 888.0, 174.0)
const TOP_RECT := Rect2(196.0, 64.0, 888.0, 168.0)
const SMALL_RECT := Rect2(760.0, 228.0, 320.0, 148.0)
## 名牌方框的中心相对气泡左上角（对齐全局 DialogueBubble 的 Tag 摆法）
const TAG_OFFSET := Vector2(20.0, -17.0)

enum State { IDLE, DELAY, TYPING, HOLD, FADE }

@onready var text_label: Label = get_node_or_null("Text")
@onready var who_label: Label = get_node_or_null("Who")
@onready var tag: Node2D = get_node_or_null("Tag")
@onready var tag_name: Label = get_node_or_null("Tag/Name")

var _state: State = State.IDLE
var _small: bool = false
var _top: bool = false
var _gated: bool = false
var _complete: bool = false
var _raw: String = ""
var _raw_who: String = ""
var _delay: float = 0.0
var _hold: float = 2.4
var _timer: float = 0.0
var _char_t: float = 0.0
var _shown: int = 0
var _alpha: float = 0.0
var _alpha_want: float = 0.0


func _ready() -> void:
	visible = false
	modulate.a = 0.0
	for l in [text_label, who_label, tag_name]:
		if l == null:
			continue
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_font_override("font", Fonts.ui())
		l.add_theme_color_override("font_color", INK)
	# 气泡是半透明的，底下的云线 / 风筝线会透上来压在字上；
	# 给正文描一圈很淡的白边，字仍读得清，也不破坏「能透出背景」这件事。
	if text_label != null:
		text_label.add_theme_color_override("font_shadow_color", Color(1.0, 1.0, 1.0, 0.9))
		text_label.add_theme_constant_override("shadow_outline_size", 6)
	# 旧的框内小字（「糖糖：」）下线，名牌方框接管；节点留着只为兼容旧场景。
	if who_label != null:
		who_label.visible = false
	if tag != null:
		tag.visible = false
	Loc.language_changed.connect(_on_language_changed)


func _exit_tree() -> void:
	if Loc.language_changed.is_connected(_on_language_changed):
		Loc.language_changed.disconnect(_on_language_changed)


## 自动模式：播一句，按 hold 自己淡出。返回后不等待 ——
## 关卡景下一帧看 is_idle() 就知道能不能放下一句。
func show_line(line: DialogueLine, small: bool = false, gated: bool = false) -> void:
	if line == null:
		return
	_small = small
	_gated = gated
	_complete = false
	_raw = line.text
	_raw_who = line.speaker
	_delay = maxf(line.delay_before, 0.0)
	_hold = maxf(line.hold, 0.4)
	_timer = 0.0
	_char_t = 0.0
	_shown = 0
	_state = State.DELAY if _delay > 0.0 else State.TYPING
	_alpha_want = 1.0
	visible = true
	_place()
	if text_label != null:
		text_label.text = Loc.t(_raw)
		text_label.visible_characters = 0
	_set_speaker()
	queue_redraw()


# ---------------------------------------------------------------- 门控接口
# DialogueGate 只认这四个方法 + clear_now()，和全局 DialogueBubble 完全一致。

## 门控模式：显示这一句，打完字就停住，等玩家点，不自己淡出、不自己换句。
func present(line: DialogueLine) -> void:
	show_line(line, false, true)


func is_complete() -> bool:
	return _complete


## 逐字没打完时玩家点的那一下：立刻补全，但不推进。
func reveal_all() -> void:
	if text_label == null:
		return
	text_label.visible_characters = text_label.text.length()
	_shown = text_label.text.length()
	_complete = true
	_state = State.HOLD
	_timer = 0.0
	# 点击补全时气泡也该是实的，别让淡入的一半压着整句
	_alpha = 1.0
	_alpha_want = 1.0
	modulate.a = 1.0


## 整串台词点完之后由推进器收掉（玩家点掉的，不是定时器自动关的）。
func dismiss() -> void:
	_gated = false
	_complete = false
	_alpha_want = 0.0
	_state = State.FADE
	if tag != null:
		tag.visible = false


func clear_now() -> void:
	_state = State.IDLE
	_gated = false
	_complete = false
	_alpha = 0.0
	_alpha_want = 0.0
	modulate.a = 0.0
	visible = false
	_raw = ""
	if text_label != null:
		text_label.text = ""
	if who_label != null:
		who_label.text = ""
	if tag_name != null:
		tag_name.text = ""
	if tag != null:
		tag.visible = false


## 选词那一拍起把大横气泡挪到画面上方（开场图 1 仍在下方）。
func set_top(v: bool) -> void:
	if _top == v:
		return
	_top = v
	_place()
	queue_redraw()


func is_idle() -> bool:
	return _state == State.IDLE


func is_showing() -> bool:
	return visible and _alpha > 0.02


## 探针读这一句，避免直接摸 Label
func current_text() -> String:
	return text_label.text if text_label != null else ""


func current_speaker() -> String:
	if tag_name != null:
		return tag_name.text
	return who_label.text if who_label != null else ""


func is_small() -> bool:
	return _small


func alpha() -> float:
	return _alpha


func _process(delta: float) -> void:
	# 淡入淡出：一条指数平滑，不建 tween，所以「下一句顶掉上一句」不会留下旧补间
	_alpha = lerpf(_alpha, _alpha_want, Vfx.follow(delta, 11.0))
	modulate.a = _alpha
	if _alpha_want <= 0.0 and _alpha < 0.004:
		visible = false

	match _state:
		State.DELAY:
			_timer += delta
			if _timer >= _delay:
				_timer = 0.0
				_state = State.TYPING
		State.TYPING:
			if text_label == null:
				_complete = true
				_state = State.HOLD
				return
			_char_t += delta
			while _char_t >= CHAR_DELAY and _shown < text_label.text.length():
				_char_t -= CHAR_DELAY
				_shown += 1
			text_label.visible_characters = _shown
			if _shown >= text_label.text.length():
				_timer = 0.0
				_complete = true
				_state = State.HOLD
		State.HOLD:
			# 门控的那句话一直留在屏幕上，只有玩家的下一次点击才收
			if _gated:
				return
			_timer += delta
			if _timer >= _hold:
				_alpha_want = 0.0
				_state = State.FADE
		State.FADE:
			if _alpha <= 0.02:
				_state = State.IDLE
				visible = false


func _rect() -> Rect2:
	if _small:
		return SMALL_RECT
	return TOP_RECT if _top else BOTTOM_RECT


func _place() -> void:
	var r := _rect()
	if text_label != null:
		if _small:
			text_label.offset_left = r.position.x + 20.0
			text_label.offset_top = r.position.y + 22.0
			text_label.offset_right = r.end.x - 20.0
			text_label.offset_bottom = r.end.y - 18.0
			text_label.add_theme_font_size_override("font_size", 34)
		else:
			text_label.offset_left = r.position.x + 34.0
			text_label.offset_top = r.position.y + 44.0
			text_label.offset_right = r.end.x - 34.0
			text_label.offset_bottom = r.end.y - 24.0
			text_label.add_theme_font_size_override("font_size", 30)
		text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if tag != null:
		tag.position = r.position + TAG_OFFSET
	# 旧版式里 who_label 是框内左上小字；名牌方框替代它之后不再摆位
	if who_label != null:
		who_label.visible = false


func _set_speaker() -> void:
	var named: bool = not _small and not _raw_who.strip_edges().is_empty()
	if tag != null:
		tag.visible = named
	if tag_name != null:
		tag_name.text = Loc.t(_raw_who) if named else ""
	if who_label != null:
		who_label.text = ""
		who_label.visible = false


func _draw() -> void:
	var r := _rect()
	var pts := Art.wobble_rrect(r, 26.0 if _small else 30.0, 2.6, 4.1, 18.0)
	draw_colored_polygon(pts, PAPER)
	var closing := pts.duplicate()
	closing.append(pts[0])
	draw_polyline(closing, INK, 2.8, true)


func _on_language_changed(_code: String) -> void:
	if _raw.is_empty() or text_label == null:
		return
	text_label.text = Loc.t(_raw)
	text_label.visible_characters = text_label.text.length()
	_shown = text_label.text.length()
	_set_speaker()
	_complete = true
	if _state == State.TYPING or _state == State.DELAY:
		_state = State.HOLD
		_timer = 0.0
