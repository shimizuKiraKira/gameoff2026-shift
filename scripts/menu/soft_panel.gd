class_name SoftPanel
extends Control
## 一块「薄雾上的纸」：关于 / 回忆手记共用的小弹窗。
## 没有边框、没有按钮，只有一层很淡的雾、一张柔和的纸、一行写着 Close 的字。
## 内容全部由 MainMenu 传进来（文字来自 MenuData 与 InteractData），面板自己不带任何文案。

signal closed

const BODY_COLOR := Color(0.33, 0.30, 0.29, 0.95)
const HEAD_COLOR := Color(0.55, 0.45, 0.36, 1.0)
const ACCENT_COLOR := Color(0.27, 0.24, 0.22, 1.0)
const DIM_COLOR := Color(0.48, 0.46, 0.45, 0.9)

@onready var veil: ColorRect = $Veil
@onready var card: Panel = $Card
@onready var title_label: Label = $Card/Margin/VBox/Title
@onready var scroll: ScrollContainer = $Card/Margin/VBox/Scroll
@onready var body: VBoxContainer = $Card/Margin/VBox/Scroll/Body
@onready var close_label: Label = $Card/Margin/VBox/Close

var _is_open: bool = false
var _tw: Tween = null


func _ready() -> void:
	visible = false
	modulate.a = 0.0
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	veil.gui_input.connect(_on_veil_input)
	close_label.mouse_filter = Control.MOUSE_FILTER_STOP
	close_label.gui_input.connect(_on_close_input)

	# 滚动条只在需要时出现，而且淡到几乎看不见 —— 不要一条硬邦邦的深灰
	var bar := scroll.get_v_scroll_bar()
	bar.custom_minimum_size = Vector2(3.0, 0.0)
	bar.modulate = Color(1, 1, 1, 0.16)


func is_open() -> bool:
	return _is_open


func open(title: String, intro: String, sections: Array, empty_text: String,
		close_text: String) -> void:
	title_label.text = Loc.t(title)
	close_label.text = Loc.t(close_text)
	_fill(Loc.t(intro), sections, Loc.t(empty_text))

	_is_open = true
	visible = true
	modulate.a = 0.0

	# 让卡片高度跟着内容走：短内容不会留一大片空，长内容才滚动
	# 两帧：第一帧 ScrollContainer 把 Body 撑到可用宽度，第二帧自动换行的
	# Label 才会按那个宽度算出真实行高（否则一律按单行上报，卡片会缩得过小）。
	await get_tree().process_frame
	await get_tree().process_frame
	_resize_to_content()

	card.scale = Vector2(0.985, 0.985)
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = create_tween().set_parallel(true)
	_tw.tween_property(self, "modulate:a", 1.0, 0.45) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tw.tween_property(card, "scale", Vector2.ONE, 0.55) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _resize_to_content() -> void:
	scroll.scroll_vertical = 0
	var content_h: float = body.get_combined_minimum_size().y
	var fixed_h: float = 42.0 + 36.0 \
			+ title_label.get_combined_minimum_size().y \
			+ close_label.get_combined_minimum_size().y + 3.0 + 42.0
	var h: float = clampf(content_h + fixed_h, 280.0, 566.0)
	card.offset_top = -h * 0.5
	card.offset_bottom = h * 0.5
	card.pivot_offset = card.size * 0.5


func close() -> void:
	if not _is_open:
		return
	_is_open = false
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = create_tween().set_parallel(true)
	_tw.tween_property(self, "modulate:a", 0.0, 0.35) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tw.tween_property(card, "scale", Vector2(0.99, 0.99), 0.35) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tw.chain().tween_callback(_finish_close)


func _finish_close() -> void:
	visible = false
	closed.emit()


# ---------------------------------------------------------------- 内容

func _fill(intro: String, sections: Array, empty_text: String) -> void:
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()

	if not intro.strip_edges().is_empty():
		body.add_child(_make_label(intro, 22, DIM_COLOR))

	if sections.is_empty():
		if not empty_text.strip_edges().is_empty():
			body.add_child(_make_label(empty_text, 23, DIM_COLOR))
		return

	for raw in sections:
		if raw is not Dictionary:
			continue
		var sec: Dictionary = raw
		var head := String(sec.get("head", ""))
		if not head.strip_edges().is_empty():
			body.add_child(_make_label(Loc.t(head), 19, HEAD_COLOR))
		var text_body := String(sec.get("body", ""))
		if text_body.strip_edges().is_empty():
			continue
		var size := 20 if bool(sec.get("small", false)) else 24
		var col := ACCENT_COLOR if bool(sec.get("accent", false)) else BODY_COLOR
		if bool(sec.get("small", false)):
			col = DIM_COLOR
		body.add_child(_make_label(Loc.t(text_body), size, col))


func _make_label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


# ---------------------------------------------------------------- 关闭

func _on_veil_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		close()


func _on_close_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		close()


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return
	var k := event as InputEventKey
	if k != null and k.pressed and k.keycode == KEY_ESCAPE:
		close()
