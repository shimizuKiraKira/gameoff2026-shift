extends Node
## 二周目第一关「毛巾 → 拖到水盆」引导提示的取景探针（开发用）。
##   godot --path . --resolution 1280x720 res://tools/ng_towel_arrow_probe.tscn -- --tag=before
##
## 一共出三张：
##   0_click  刚解锁、还没点（第 0 步）
##   1_drag   点过一下、护士那句念完之后（第 1 步，用户反例图对应的状态）
##   2_idle   第 1 步闲置 5 秒之后（招手的三道墨环会出来）
## 用来核对「毛巾旁边的圈 / 目标位置的圈 / 拖动箭头」这三处引导。
## 跳过八音盒：把它的完成标记写进 dev 档，进关就直接轮到毛巾。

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
	GameGlobal._data["completed_ng"] = {"ng01_musicbox": true}
	GameGlobal.save_game()

	LevelDirector.start_game(LEVEL_KEY, 2)
	await _wait_level()

	var it: Node = await _until(&"ng01_towel")
	if it == null:
		_fail("毛巾没有解锁")
		return
	await _settle(0.5)
	await _capture("towel_arrow_%s_0_click" % _tag)
	print("[towel-arrow] step0=", it.get("_step_i"),
			" body=", (it.get_node("Rig") as Node2D).global_position)

	# 第一步：点一下毛巾（换叠好的方块 + 护士那句气泡）
	await _click(it.hint_center())
	await _settle(3.6)
	print("[towel-arrow] step1=", it.get("_step_i"))
	await _capture("towel_arrow_%s_1_drag" % _tag)

	# 招手环：不真的等 5 秒 —— 关卡在长时间闲置后会自动接管进度，
	# 毛巾会被挪到手臂格。直接把「正在招手」摆到某一拍，只验这一帧的画面。
	it.set("_ping", 0.6)
	it.set("_idle", 5.0)
	await _capture("towel_arrow_%s_2_ping" % _tag)

	# 回归：引导只改了画法，判定链一步都不能少（点 → 蘸水 → 上手臂 → 擦三次）
	var water: Node2D = _entry.get_node("Acts/Basin/Targets/BasinWater")
	var arm: Node2D = _entry.get_node("Acts/Basin/Targets/Forearm")
	await _drag(it.hint_center(), water.global_position, 18)
	await _settle(0.4)
	if int(it.get("_step_i")) < 2:
		_fail("拖过水面没推进")
	await _drag(it.hint_center(), arm.global_position, 14)
	await _settle(0.4)
	if int(it.get("_step_i")) < 3:
		_fail("拖到手臂没推进")
	for i in range(3):
		await _drag(arm.global_position, arm.global_position + Vector2(160, 20), 10)
		await _settle(0.35)
	if int(it.get("_step_i")) < 4:
		_fail("擦三次没推进")
	print("[towel-arrow] REGRESSION OK step=", it.get("_step_i"))

	_restore_save_backup()
	print("[towel-arrow] DONE")
	get_tree().quit(0)


func _until(id: StringName) -> Node:
	var spins := 0
	while spins < 500:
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


func _click(pos: Vector2) -> void:
	_press(pos)
	await get_tree().process_frame
	_release(pos)
	await get_tree().process_frame


func _drag(from: Vector2, to: Vector2, steps: int) -> void:
	_press(from)
	await get_tree().process_frame
	for i in range(1, steps + 1):
		_move(from.lerp(to, float(i) / float(steps)))
		await get_tree().process_frame
	_release(to)
	await get_tree().process_frame


func _capture(name: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	var path := "res://docs/shots/%s.png" % name
	img.save_png(path)
	print("[towel-arrow] shot -> ", path)


func _fail(msg: String) -> void:
	printerr("[towel-arrow] FAIL: " + msg)
	_restore_save_backup()
	get_tree().quit(1)


func _restore_save_backup() -> void:
	GameGlobal.restore_wiped_backup()
