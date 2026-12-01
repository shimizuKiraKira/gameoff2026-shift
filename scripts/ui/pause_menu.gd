extends CanvasLayer
## 暂停层（layer 40，PROCESS_MODE_ALWAYS）。
##
## Esc 打开：树暂停、关卡与交互停在原地，只有这一层还在动。
## 里面提供：继续 / 存档 / 读档 / 设置 / 返回主菜单。
##
## 存档记的是「当前关卡 + 当前交互 + 该交互内部做到第几步」，
## 真正的快照由 LevelDirector.build_snapshot() 生成 —— 这里只负责点哪个位子。

const ITEM_SCENE := preload("res://scenes/menu/MenuItem.tscn")
const SLOTS_SCENE := preload("res://scenes/ui/SaveSlotsPanel.tscn")
const SETTINGS_SCENE := preload("res://scenes/ui/SettingsPanel.tscn")

@onready var root: Control = $Root
@onready var card: Panel = $Root/Card
@onready var title_label: Label = $Root/Card/Margin/VBox/Title
@onready var subtitle_label: Label = $Root/Card/Margin/VBox/Subtitle
@onready var menu_list: VBoxContainer = $Root/Card/Margin/VBox/MenuList

var _is_open: bool = false
var _items: Array[MenuItem] = []
var _slots: SaveSlotsPanel = null
var _settings: SettingsPanel = null
var _tw: Tween = null


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	root.modulate.a = 0.0
	card.add_theme_stylebox_override("panel", UiStyle.card_style())

	_slots = SLOTS_SCENE.instantiate() as SaveSlotsPanel
	add_child(_slots)
	_slots.slot_action.connect(_on_slot_action)

	_settings = SETTINGS_SCENE.instantiate() as SettingsPanel
	add_child(_settings)
	_settings.closed.connect(_on_settings_closed)

	Loc.language_changed.connect(_on_language_changed)


# ---------------------------------------------------------------- 开关

func is_open() -> bool:
	return _is_open


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or k.keycode != KEY_ESCAPE:
		return
	# 子面板开着时让它们自己处理 Esc（设置 -> 回暂停页，存档位 -> 回暂停页）
	if _sub_open():
		return
	if _is_open:
		close()
		get_viewport().set_input_as_handled()
		return
	if not LevelDirector.can_pause():
		return
	open()
	get_viewport().set_input_as_handled()


func open() -> void:
	if _is_open or not LevelDirector.can_pause():
		return
	_is_open = true
	visible = true
	root.visible = true
	LevelDirector.cancel_active_gestures()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	get_tree().paused = true

	_build()
	root.modulate.a = 0.0
	card.pivot_offset = card.size * 0.5
	card.scale = Vector2(0.985, 0.985)
	_kill_tween()
	_tw = create_tween().set_parallel(true)
	_tw.tween_property(root, "modulate:a", 1.0, 0.28) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tw.tween_property(card, "scale", Vector2.ONE, 0.38) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func close() -> void:
	if not _is_open or _sub_open():
		return
	_is_open = false
	get_tree().paused = false
	_kill_tween()
	_tw = create_tween()
	_tw.tween_property(root, "modulate:a", 0.0, 0.20) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tw.tween_callback(func() -> void: visible = false)


## 读档 / 回主菜单：立刻收掉，不要淡出挡着白转场
func _hide_now() -> void:
	_is_open = false
	get_tree().paused = false
	_kill_tween()
	visible = false
	root.visible = true
	root.modulate.a = 0.0
	if _slots != null:
		_slots.close_now()
	if _settings != null:
		_settings.close_now()


func _sub_open() -> bool:
	return (_slots != null and _slots.is_open()) \
			or (_settings != null and _settings.is_open())


# ---------------------------------------------------------------- 菜单

func _build() -> void:
	title_label.text = Loc.t("ui.pause.title")
	subtitle_label.text = _position_text()
	subtitle_label.visible = not subtitle_label.text.is_empty()

	for item in _items:
		if is_instance_valid(item):
			# 先脱离再 queue_free：只排删除会让容器在这一帧里同时量到新旧两套条目
			menu_list.remove_child(item)
			item.queue_free()
	_items.clear()

	var entries := [
		{"action": "resume", "key": "ui.pause.resume"},
		{"action": "save", "key": "ui.pause.save"},
		{"action": "load", "key": "ui.pause.load"},
		{"action": "settings", "key": "ui.pause.settings"},
		{"action": "menu", "key": "ui.pause.menu"},
	]
	var i := 0
	for entry in entries:
		var item := ITEM_SCENE.instantiate() as MenuItem
		menu_list.add_child(item)
		item.custom_minimum_size = Vector2(0, 46)
		item.label.add_theme_font_size_override("font_size", 27)
		item.setup(Loc.t(String(entry["key"])))
		item.activated.connect(_on_action.bind(String(entry["action"])))
		item.appear(0.04 + 0.05 * float(i))
		_items.append(item)
		i += 1


func _position_text() -> String:
	var parts: Array[String] = []
	var level_key := LevelDirector.current_level_title_key()
	if not level_key.is_empty():
		parts.append(Loc.t(level_key))
	var interact_key := LevelDirector.current_interact_title_key()
	if not interact_key.is_empty():
		parts.append(Loc.t(interact_key))
	return " · ".join(PackedStringArray(parts))


func _on_action(action: String) -> void:
	AudioDirector.play_menu_tap()
	match action:
		"resume":
			close()
		"save":
			_open_slots("save")
		"load":
			_open_slots("load")
		"settings":
			_open_settings()
		"menu":
			_return_to_menu()
	# MenuItem 一点就把自己锁上（_busy），只有 release() 能解开。
	# 暂停页是个常驻列表：点「设置」→ 关掉设置 → 再点「设置」时，
	# 同一条目还锁着，会一动不动。这里动作派发完就放开。
	for item in _items:
		if is_instance_valid(item):
			item.release()


## 设置卡是半透明的：直接叠在暂停卡上，背面那页的「暂停」「继续游戏」
## 会透成一层重影。所以开设置时先把暂停卡收起来，关掉再点亮。
func _open_settings() -> void:
	root.visible = false
	_settings.open()


func _on_settings_closed() -> void:
	root.visible = true


func _open_slots(mode: String) -> void:
	_slots.open(mode)
	if mode == "save" and not LevelDirector.can_save():
		_slots.set_message("ui.pause.saving_unavailable")
	elif mode == "load" and not GameGlobal.has_any_slot():
		_slots.set_message("ui.slots.none")


# ---------------------------------------------------------------- 存取

func _on_slot_action(index: int, mode: String) -> void:
	if mode == "save":
		_do_save(index)
	else:
		_do_load(index)


func _do_save(index: int) -> void:
	if not LevelDirector.can_save():
		_slots.set_message("ui.pause.saving_unavailable")
		return
	var snap := LevelDirector.build_snapshot()
	if snap.is_empty():
		_slots.set_message("ui.pause.saving_unavailable")
		return
	if GameGlobal.write_slot(index, snap):
		_slots.refresh()
		_slots.set_message("ui.slots.saved")
	else:
		_slots.set_message("ui.slots.load_failed")


func _do_load(index: int) -> void:
	var snap := GameGlobal.read_slot(index)
	if snap.is_empty():
		_slots.set_message("ui.slots.load_failed")
		return
	_hide_now()
	var ok: bool = await LevelDirector.restore_snapshot(snap)
	if not ok:
		open()
		_slots.open("load")
		_slots.set_message("ui.slots.load_failed")


func _return_to_menu() -> void:
	# 转场还没走完时 return_to_menu() 会直接拒绝；这时候先把暂停页收掉，
	# 玩家就会停在一个「没有暂停页、也回不去」的半空状态。所以宁可不响应这一下。
	if LevelDirector.is_busy():
		return
	_hide_now()
	LevelDirector.return_to_menu()


func _on_language_changed(_code: String) -> void:
	if _is_open:
		_build()


func _kill_tween() -> void:
	if _tw != null and _tw.is_valid():
		_tw.kill()
