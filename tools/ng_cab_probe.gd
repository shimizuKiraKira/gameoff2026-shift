extends Node
## 二周目第一关「柜子格」的快速取景探针（开发用）。
##   godot --path . --resolution 1280x720 res://tools/ng_cab_probe.tscn -- --tag=before
##
## 只做三件事：等开场演到柜子格 → 拍一张 → 把八音盒拖到柜面上再拍一张。
## 用来核对「背景 / 柜子落位 / 放置提示圈与箭头」这几处构图，跑一遍十几秒。

const LEVEL_KEY := &"ng_01_hands"

var _entry: Node = null
var _tag := "cur"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)

	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = 1.0
	await LevelDirector.ensure_ready()

	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()

	LevelDirector.start_game(LEVEL_KEY, 2)
	await _wait_level()
	await _until_intro_free()
	await _settle(0.6)

	var it: Node = await _until(&"ng01_musicbox")
	if it == null:
		_fail("八音盒没有解锁")
		return
	var slot: Node2D = _entry.get_node("Acts/Cabinet/Targets/CabinetSlot")
	var body: Node2D = it.get_node("Rig")
	print("[cab] start=", body.global_position, " slot=", slot.global_position)
	await _capture("cab_%s_1_start" % _tag)

	await _drag(it.hint_center(), slot.global_position, 24)
	await _settle(1.2)
	await _capture("cab_%s_2_snap" % _tag)
	print("[cab] landed=", body.global_position, " step=", it.get("_step_i"))

	# 发条点 4 下（两态来回切），第四下之后上盖绕右下角掀开
	var key: Node2D = it.get_node("Rig/Key/Hit")
	for i in range(4):
		await _click(key.global_position)
		await _settle(0.45)
		await _capture("cab_%s_3_key%d" % [_tag, i + 1])
	await _settle(0.9)
	await _capture("cab_%s_4_open" % _tag)
	print("[cab] open phase=%.2f step=%d" % [float(it.get("_phase")), int(it.get("_step_i"))])

	_restore_save_backup()
	get_tree().quit(0)


func _until_intro_free() -> void:
	var blk: ColorRect = _entry.get_node_or_null("BlackoutLayer/Black")
	var spins := 0
	while spins < 400:
		spins += 1
		if blk != null and blk.color.a < 0.02:
			return
		await get_tree().create_timer(0.05, false).timeout


func _until(id: StringName) -> Node:
	var spins := 0
	while spins < 400:
		spins += 1
		var acts: Dictionary = LevelDirector.get("_interacts")
		var n := acts.get(id) as Node
		if n != null and bool(n.get("unlocked")) and not bool(n.get("solved")):
			return n
		await get_tree().create_timer(0.05, false).timeout
	return null


func _wait_level() -> void:
	var spins := 0
	while spins < 200:
		spins += 1
		await get_tree().process_frame
		var e: Node = LevelDirector.get("_current_entry")
		if e != null:
			_entry = e
			await _settle(0.4)
			return
	_fail("关卡没有装进来")


func _settle(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _move(pos: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	get_viewport().push_input(mm, true)


func _press(pos: Vector2) -> void:
	_move(pos)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = pos
	ev.global_position = pos
	ev.pressed = true
	get_viewport().push_input(ev, true)


func _release(pos: Vector2) -> void:
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = pos
	up.global_position = pos
	up.pressed = false
	get_viewport().push_input(up, true)


func _drag(from: Vector2, to: Vector2, steps: int) -> void:
	_press(from)
	await get_tree().process_frame
	for i in range(1, steps + 1):
		_move(from.lerp(to, float(i) / float(steps)))
		await get_tree().process_frame
	_release(to)
	await get_tree().process_frame


func _click(pos: Vector2) -> void:
	_press(pos)
	await get_tree().process_frame
	_release(pos)
	await get_tree().process_frame


func _capture(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	var path := "res://docs/shots/%s.png" % name
	img.save_png(path)
	print("[cab] shot -> ", path)


func _fail(msg: String) -> void:
	printerr("[cab] FAIL: " + msg)
	_restore_save_backup()
	get_tree().quit(1)


func _restore_save_backup() -> void:
	GameGlobal.restore_wiped_backup()
