extends Node
## 定点复现：回主菜单的 1.2 秒淡入期间点「开始回忆」，看菜单会不会被锁死。
##
## 只跑开发档（命令行里带 tools/ 时 GameGlobal 自动切到 dev 存档）。

const MENU_SCENE := "res://scenes/menu/MainMenu.tscn"

var _menu: Control = null
var _activated: Array[String] = []


func _ready() -> void:
	await get_tree().process_frame
	print("=== 淡入期间点击复现 ===")
	_menu = (load(MENU_SCENE) as PackedScene).instantiate()
	get_tree().root.add_child(_menu)
	await _wait(2.6)
	_hook_items()

	print("① 点「开始回忆」进游戏")
	_activated.clear()
	await _click_item(0)
	var waited := 0.0
	while waited < 15.0 and not (LevelDirector.is_dream_running() and not LevelDirector.is_busy()):
		await get_tree().process_frame
		waited += get_process_delta_time()
	print("  关卡就绪 用时=%.2fs busy=%s" % [waited, LevelDirector.is_busy()])
	await _wait(2.0)

	print("② Esc → 返回主菜单")
	await _press_esc()
	await _wait(0.5)
	var pause: Node = LevelDirector.get("_pause")
	await _click_at((pause.get("menu_list").get_child(4) as Control).get_global_rect().get_center())

	# 关键：等第一段压黑（0.9s）过去、菜单已经重新长出来，但第二段淡入（1.2s）还没走完
	await _wait(1.3)
	print("③ 淡入还没结束就点「开始回忆」（此刻 busy=%s）" % LevelDirector.is_busy())
	_hook_items()
	_activated.clear()
	await _click_item(0)
	print("  activated=%s  menu.locked=%s  busy=%s  dream_running=%s"
			% [not _activated.is_empty(), _menu.get("_locked"),
			LevelDirector.is_busy(), LevelDirector.is_dream_running()])

	await _wait(3.5)
	print("④ 4 秒后再看菜单")
	_dump()
	print("  再点一次「开始回忆」")
	_activated.clear()
	await _click_item(0)
	print("  activated=%s  dream_running=%s" % [not _activated.is_empty(), LevelDirector.is_dream_running()])
	print("  再点「设置」")
	_activated.clear()
	await _click_item(3)
	print("  activated=%s  settings_open=%s"
			% [not _activated.is_empty(), _menu.get("_settings").call("is_open")])

	print("=== 结束 ===")
	get_tree().quit()


func _click_item(index: int) -> bool:
	_hook_items()
	var items := _items()
	if index >= items.size():
		return false
	var item: Control = items[index]
	_activated.clear()
	await _click_at(item.get_global_rect().get_center())
	await _wait(0.35)
	return not _activated.is_empty()


func _click_at(pos: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	get_viewport().push_input(motion, true)
	await get_tree().process_frame
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = pos
	down.global_position = pos
	get_viewport().push_input(down, true)
	await get_tree().process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = pos
	up.global_position = pos
	get_viewport().push_input(up, true)
	await get_tree().process_frame


func _press_esc() -> void:
	var down := InputEventKey.new()
	down.keycode = KEY_ESCAPE
	down.physical_keycode = KEY_ESCAPE
	down.pressed = true
	get_viewport().push_input(down, true)
	await get_tree().process_frame
	var up := InputEventKey.new()
	up.keycode = KEY_ESCAPE
	up.physical_keycode = KEY_ESCAPE
	up.pressed = false
	get_viewport().push_input(up, true)
	await get_tree().process_frame


func _items() -> Array:
	var out: Array = []
	for c in _menu.menu_box.get_children():
		if c is MenuItem:
			out.append(c)
	return out


func _hook_items() -> void:
	for it in _items():
		if not it.activated.is_connected(_on_item_activated):
			it.activated.connect(_on_item_activated)


func _on_item_activated() -> void:
	_activated.append("hit")


func _dump() -> void:
	print("  menu.visible=%s process_mode=%d paused=%s locked=%s busy=%s"
			% [_menu.visible, _menu.process_mode, get_tree().paused,
			_menu.get("_locked"), LevelDirector.is_busy()])
	print("  选项数=%d" % _items().size())
	for i in range(_items().size()):
		var it: Control = _items()[i]
		print("    [%d]「%s」enabled=%s busy=%s"
				% [i, (it.get("label") as Label).text, it.get("_enabled"), it.get("_busy")])


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout
