class_name SaveSlotsPanel
extends Control
## 存档位面板：存档 / 读档共用。
##
## 它不写文件，也不碰关卡 —— 只把「玩家点了第几个位子」发出去，
## 真正的写入 / 装载由 PauseMenu（或 MainMenu）决定。
## 这样主菜单的「读档」和 ESC 里的「存档 / 读档」走的是同一套 UI。

signal closed
signal slot_action(index: int, mode: String)

@onready var veil: ColorRect = $Veil
@onready var card: Panel = $Card
@onready var title_label: Label = $Card/Margin/VBox/Title
@onready var rows: VBoxContainer = $Card/Margin/VBox/Rows
@onready var footer: Label = $Card/Margin/VBox/Footer
@onready var close_button: Button = $Card/Margin/VBox/Bottom/Close

var _mode: String = "load"
var _is_open: bool = false
## 覆盖确认：第一次点已占用的位子只「选中」，第二次才真的写
var _confirm: int = -1
var _message_key: String = ""
var _tw: Tween = null


func _ready() -> void:
	visible = false
	modulate.a = 0.0
	card.add_theme_stylebox_override("panel", UiStyle.card_style())
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	veil.gui_input.connect(_on_veil_input)

	_setup_button(close_button)
	close_button.pressed.connect(close)
	Loc.language_changed.connect(_on_language_changed)


func is_open() -> bool:
	return _is_open


func open(mode: String) -> void:
	_mode = mode if mode == "save" else "load"
	_confirm = -1
	_message_key = ""
	_is_open = true
	visible = true
	modulate.a = 0.0
	_build()

	card.pivot_offset = card.size * 0.5
	card.scale = Vector2(0.985, 0.985)
	_kill_tween()
	_tw = create_tween().set_parallel(true)
	_tw.tween_property(self, "modulate:a", 1.0, 0.32) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tw.tween_property(card, "scale", Vector2.ONE, 0.42) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func refresh() -> void:
	if _is_open:
		_confirm = -1
		_build()


func set_message(key: String) -> void:
	_message_key = key
	footer.text = Loc.t(key) if not key.is_empty() else ""


func close() -> void:
	if not _is_open:
		return
	_is_open = false
	_kill_tween()
	_tw = create_tween()
	_tw.tween_property(self, "modulate:a", 0.0, 0.22) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tw.tween_callback(func() -> void:
		visible = false
		closed.emit())


func close_now() -> void:
	_is_open = false
	_kill_tween()
	visible = false
	modulate.a = 0.0


# ---------------------------------------------------------------- 构建

func _build() -> void:
	title_label.text = Loc.t("ui.slots.title_" + _mode)
	close_button.text = Loc.t("ui.slots.back")

	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()

	for i in range(GameGlobal.SLOT_COUNT):
		var info := GameGlobal.slot_info(i)
		var b := UiStyle.button(_row_text(i, info), 19)
		b.custom_minimum_size = Vector2(0, 88)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if _mode == "load" and info.is_empty():
			b.disabled = true
		if _confirm == i:
			UiStyle.set_button_selected(b, true)
		b.pressed.connect(_on_row_pressed.bind(i, info))
		rows.add_child(b)

	footer.text = Loc.t(_message_key) if not _message_key.is_empty() else ""


func _row_text(index: int, info: Dictionary) -> String:
	var head := Loc.t("ui.slots.slot") % (index + 1)
	if info.is_empty():
		return "%s\n%s" % [head, Loc.t("ui.slots.empty")]

	var where := Loc.t(String(info.get("level_title", "")))
	var what := String(info.get("interact_title", ""))
	what = Loc.t(what) if not what.is_empty() else Loc.t("ui.slots.chapter_end")
	var when := String(info.get("saved_at", ""))
	return "%s\n%s · %s\n%s" % [head, where, what, when]


func _on_row_pressed(index: int, info: Dictionary) -> void:
	if _mode == "load":
		if info.is_empty():
			return
		slot_action.emit(index, "load")
		return

	# save：空位直接存；已占用要再点一次，避免手滑覆盖
	if info.is_empty() or _confirm == index:
		slot_action.emit(index, "save")
		return
	_confirm = index
	_build()
	set_message("ui.slots.overwrite")


func _on_language_changed(_code: String) -> void:
	if _is_open:
		_build()


# ---------------------------------------------------------------- 关闭 / 样式

func _on_veil_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		close()


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return
	var k := event as InputEventKey
	if k != null and k.pressed and k.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


func _setup_button(b: Button) -> void:
	if b == null:
		return
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_color_override("font_color", UiStyle.BODY)
	b.add_theme_color_override("font_hover_color", UiStyle.INK)
	b.add_theme_color_override("font_pressed_color", UiStyle.INK)
	b.add_theme_stylebox_override("normal", UiStyle.rounded(Color(0, 0, 0, 0), 12))
	b.add_theme_stylebox_override("hover",
			UiStyle.rounded(Color(1.0, 0.975, 0.935, 0.70), 12))
	b.add_theme_stylebox_override("pressed",
			UiStyle.rounded(Color(1.0, 0.955, 0.895, 0.90), 12))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func _kill_tween() -> void:
	if _tw != null and _tw.is_valid():
		_tw.kill()
