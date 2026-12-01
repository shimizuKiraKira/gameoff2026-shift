extends Node
## 临时排障：只跑到毛巾，逐步打印状态并截图。

var _entry: Node = null


func _ready() -> void:
	# 回归工具不等玩家点击：字幕打完自动推进，保持原有跑批节奏
	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = 1.0
	await LevelDirector.ensure_ready()
	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["cleared_run_2"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()
	# 直接跳过八音盒
	GameGlobal._data["completed_ng"] = {"ng01_musicbox": true}
	GameGlobal.save_game()

	LevelDirector.start_game(&"ng_01_hands", 2)
	await _wait_level()
	await _settle(1.4)
	await _shot("dbg_00_mount")

	var it := await _until(&"ng01_towel")
	if it == null:
		_fail("毛巾没解锁")
		return
	print("[dbg] towel unlocked, step=", it.get("_step_i"))
	print("[dbg] towel global=", (it as Node2D).global_position,
			" body=", (it.get_node_or_null("Rig") as Node2D).global_position)
	print("[dbg] hint_center=", it.call("hint_center"))
	for id in ["Rig", "Rig/Shadow", "Rig/Cloth"]:
		var n := it.get_node_or_null(id) as Node2D
		print("[dbg]   ", id, " -> ", "null" if n == null else str(n.global_position),
				" vis=", "null" if n == null else str(n.visible))

	await _shot("dbg_01_towel_idle")

	# 第一步：点毛巾的**角**（原来圆形判定只有 96，角上点不动）
	var corner: Vector2 = it.call("hint_center") + Vector2(-78, -48)
	print("[dbg] click at corner ", corner)
	await _click(corner)
	await _settle(0.4)
	print("[dbg] after click step=", it.get("_step_i"))
	await _shot("dbg_02_towel_click")

	# 第二步：拖到水盆
	var basin: Node2D = _entry.get_node("Targets/BasinWater")
	print("[dbg] basin=", basin.global_position)
	# 第二步：故意歪着放（离圆心 70px，仍在 96 的圈里）
	await _drag(it.call("hint_center"), basin.global_position + Vector2(52, 44), 16)
	await _settle(0.5)
	print("[dbg] after drag step=", it.get("_step_i"))
	await _shot("dbg_03_towel_basin")

	# 第三步：先把毛巾拖到手臂上
	var forearm: Node2D = _entry.get_node("Targets/Forearm")
	await _drag(it.call("hint_center"), forearm.global_position, 14)
	await _settle(0.4)
	print("[dbg] after arm step=", it.get("_step_i"))
	await _shot("dbg_03b_towel_arm")

	# 第四步：擦三次
	for i in range(3):
		await _drag(forearm.global_position + Vector2(-60, 0),
				forearm.global_position + Vector2(120, -12), 12)
		await _settle(0.45)
		print("[dbg] wipe ", i + 1, " step=", it.get("_step_i"),
				" counter=", it.get("_counter"))
	await _shot("dbg_04_towel_wipe")

	await _settle(3.0)
	print("[dbg] solved=", it.get("solved"), " step=", it.get("_step_i"))
	await _shot("dbg_05_towel_done")
	_restore_save_backup()
	get_tree().quit(0)


func _wait_level() -> void:
	for i in range(300):
		_entry = LevelDirector.get("_current_entry")
		if _entry != null:
			return
		await get_tree().create_timer(0.05, false).timeout


func _until(id: StringName) -> Node:
	for i in range(600):
		var acts: Dictionary = LevelDirector.get("_interacts")
		var n := acts.get(id) as Node
		if n != null and bool(n.get("unlocked")) and not bool(n.get("solved")):
			return n
		await get_tree().create_timer(0.05, false).timeout
	return null


func _settle(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _mouse(to: Vector2, pressed: bool = false) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = to
	get_viewport().push_input(ev, true)


func _move(to: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = to
	get_viewport().push_input(ev, true)


func _click(at: Vector2) -> void:
	_move(at)
	await get_tree().create_timer(0.05, false).timeout
	_mouse(at, true)
	await get_tree().create_timer(0.12, false).timeout
	_mouse(at, false)
	await get_tree().create_timer(0.1, false).timeout


func _drag(from: Vector2, to: Vector2, steps: int) -> void:
	_move(from)
	await get_tree().create_timer(0.06, false).timeout
	_mouse(from, true)
	await get_tree().create_timer(0.08, false).timeout
	for i in range(1, steps + 1):
		_move(from.lerp(to, float(i) / float(steps)))
		await get_tree().create_timer(0.03, false).timeout
	_mouse(to, false)
	await get_tree().create_timer(0.1, false).timeout


func _shot(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	img.save_png("res://docs/shots/%s.png" % name)
	print("[dbg] shot ", name)


func _fail(msg: String) -> void:
	push_error("[dbg] " + msg)
	print("[dbg] FAIL ", msg)
	get_tree().quit(1)

## 开发工具共用一个 user:// 目录：跑完把 wipe_save 备份的玩家进度放回去，
## 否则一次探针就能把玩家的自动存档换成测试数据。
func _restore_save_backup() -> void:
	if not FileAccess.file_exists("user://save_wiped_backup.json"):
		return
	var src := FileAccess.open("user://save_wiped_backup.json", FileAccess.READ)
	if src == null:
		return
	var raw := src.get_as_text()
	var dst := FileAccess.open("user://sweet_dream_save.json", FileAccess.WRITE)
	if dst == null:
		return
	dst.store_string(raw)
	print("[ng] 玩家存档已还原")
