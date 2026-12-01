extends Node
## 回归探针：进游戏 → Esc → 返回主菜单 → 再点菜单项。连跑两轮。
##   godot --headless --path . res://tools/menu_return_probe.tscn
##
## 守的是这条曾经断过的链路：
##   LevelDirector.return_to_menu() 会先把主菜单显示出来、再淡出 1.2 秒，
##   而这段时间 _busy 还是 true。菜单如果在这时候接受点击并给自己上锁，
##   start_game() 会直接拒绝，锁就再也没人解 —— 整张菜单静悄悄死掉。
##   所以这里除了「能不能点开」，还检查 menu_box 的高度（旧条目必须当场脱离，
##   否则容器最小高度翻倍，size 会被钳在 968 再也缩不回来）。
##
## 只跑开发档（命令行里带 tools/ 时 GameGlobal 自动切到 dev 存档），
## 玩家的 sweet_dream_save.json 一个字都不会被动到。

const MENU_SCENE := "res://scenes/menu/MainMenu.tscn"
## 五条选项 + 四条 32px 间隔；返回菜单之后必须还是这个数
const MENU_BOX_HEIGHT := 5.0 * 68.0 + 4.0 * 32.0

var _menu: Control = null
var _activated: Array[String] = []
var _fails: int = 0


func _ready() -> void:
	await get_tree().process_frame
	print("=== 菜单返回回归探针 ===")
	_menu = (load(MENU_SCENE) as PackedScene).instantiate()
	get_tree().root.add_child(_menu)
	await _wait(2.6)
	_hook_items()
	_check("首次进菜单：五条选项都在", _items().size() == 5)
	_check("首次进菜单：menu_box 高度 = 468",
			is_equal_approx(_menu.menu_box.size.y, MENU_BOX_HEIGHT))

	for round_index in range(1, 3):
		print("\n--- 第 %d 轮 ---" % round_index)

		_activated.clear()
		var ok_set: bool = await _click_item(3)
		_check("菜单能点开「设置」", ok_set)
		if _menu.get("_settings").call("is_open"):
			# 走玩家真正会走的关闭路径（close() 会发 closed → MainMenu 解锁）
			_menu.get("_settings").call("close")
			await _wait(0.8)
		_check("关掉设置后菜单解锁", not bool(_menu.get("_locked")))

		_activated.clear()
		var ok_enter: bool = await _click_item(0)
		_check("菜单能点「开始回忆」", ok_enter)

		var waited := 0.0
		while waited < 15.0 and not (LevelDirector.is_dream_running() and not LevelDirector.is_busy()):
			await get_tree().process_frame
			waited += get_process_delta_time()
		_check("梦境真的开演了", LevelDirector.is_dream_running())
		await _wait(1.2)

		await _press_esc()
		await _wait(0.5)
		var pause: Node = LevelDirector.get("_pause")
		var pause_open: bool = pause.call("is_open")
		_check("Esc 打开暂停菜单", pause_open)
		if not pause_open:
			break

		await _click_at((pause.get("menu_list").get_child(4) as Control).get_global_rect().get_center())
		await _wait(3.2)
		_check("回到主菜单、树未暂停", _menu.visible and not get_tree().paused)
		_check("回到主菜单后菜单没有被锁", not bool(_menu.get("_locked")))
		_check("五条选项仍可点", _all_items_ready())
		_check("menu_box 高度回到 468",
				is_equal_approx(_menu.menu_box.size.y, MENU_BOX_HEIGHT))

	print("\n=== %s（失败 %d 项）===" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


# ---------------------------------------------------------------- 点击

func _click_item(index: int) -> bool:
	# 菜单每次 on_menu_shown 都会重建选项，这里每次点之前重新挂钩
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
	# 本地坐标：headless 下窗口尺寸是 (0,0)，最终变换会把坐标压扁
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


# ---------------------------------------------------------------- 检查

func _items() -> Array:
	var out: Array = []
	for c in _menu.menu_box.get_children():
		if c is MenuItem:
			out.append(c)
	return out


func _all_items_ready() -> bool:
	var items := _items()
	if items.size() != 5:
		return false
	for it in items:
		if not bool(it.get("_enabled")) or bool(it.get("_busy")):
			return false
	return true


func _hook_items() -> void:
	for it in _items():
		if not it.activated.is_connected(_on_item_activated):
			it.activated.connect(_on_item_activated)


func _on_item_activated() -> void:
	_activated.append("hit")


func _check(label: String, ok: bool) -> void:
	if not ok:
		_fails += 1
	print("  %s %s" % ["ok  " if ok else "FAIL", label])


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout
