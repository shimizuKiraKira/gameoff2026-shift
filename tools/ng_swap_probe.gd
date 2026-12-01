extends Node
## 二周目第一关「幕切换空档帧」探针（开发用，非 headless 才出图）。
##   godot --path . --resolution 1280x720 res://tools/ng_swap_probe.tscn -- --tag=before
##
## 验的是**收尾时序**，不是流程：每一幕结束时，上一幕的交互件（八音盒 / 毛巾）
## 必须和它所在的幕**同一帧**消失。历史上的写法是先 `hide_now()` 再压黑，
## 于是黑幕淡入的 0.34 秒里画面上是「柜子在、架上空的」——空档一眼可见。
##
## 逐帧判定（一处满足即记一帧违规）：
##   上一幕还亮着 + 下一幕还没出来 + 交互件已经不可见 + 黑幕没压满(≥0.98)
##
## 出图：
##   swap_<tag>_a_mid.png   八音盒转场压黑到 ~50% 那一帧
##   swap_<tag>_a_bad.png   第一帧违规（有违规时才出）；b_* 是毛巾那一段
## 结论行：[swap] verdict=box:N towel:N（>0 即失败）

const LEVEL_KEY := &"ng_01_hands"

var _entry: Node = null
var _tag := "cur"
var _black: ColorRect = null
var _bad := 0
var _shot_mid := {}
var _shot_bad := {}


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
	GameGlobal.save_game()

	LevelDirector.start_game(LEVEL_KEY, 2)
	await _wait_level()
	_black = _entry.get_node_or_null("BlackoutLayer/Black") as ColorRect

	# ---- 第一段：八音盒 → 水盆幕 ----------------------------------------
	var box := await _until(&"ng01_musicbox")
	if box == null:
		_fail("八音盒没解锁")
		return
	var slot: Node2D = _entry.get_node("Acts/Cabinet/Targets/CabinetSlot")
	var key: Node2D = box.get_node("Rig/Key/Hit")
	await _drag(box.hint_center(), slot.global_position, 22)
	await _settle(0.5)
	for i in range(3):
		await _click(key.global_position)
		await _settle(0.5)

	var cabinet := _entry.get_node("Acts/Cabinet") as CanvasItem
	var basin := _entry.get_node("Acts/Basin") as CanvasItem
	var box_ci := box as CanvasItem
	var bad_a := 0
	_click(key.global_position)          # 第四下 = 最后一步
	var t0 := Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t0) / 1000.0 < 5.0:
		await get_tree().process_frame
		await _maybe_mid("a", cabinet)
		if cabinet.visible and not basin.visible \
				and (not box_ci.visible or box_ci.modulate.a <= 0.01) \
				and _black.color.a < 0.98:
			bad_a += 1
			await _maybe_bad("a")
	print("[swap] a: bad_frames=%d" % bad_a)
	await _settle(0.4)
	await _capture("swap_%s_a_end" % _tag)

	# ---- 第二段：毛巾 → 手臂幕 ------------------------------------------
	var it := await _until(&"ng01_towel")
	if it == null:
		_fail("毛巾没解锁")
		return
	await _until_clear()
	await _settle(0.6)
	await _click(it.hint_center())
	await _settle(0.4)
	var water: Node2D = _entry.get_node("Acts/Basin/Targets/BasinWater")
	var arm_t: Node2D = _entry.get_node("Acts/Basin/Targets/Forearm")
	await _drag(it.hint_center(), water.global_position, 18)
	await _settle(0.4)
	await _drag(it.hint_center(), arm_t.global_position, 16)
	await _settle(0.5)

	var arm := _entry.get_node("Acts/Arm") as CanvasItem
	var towel_ci := it as CanvasItem
	var bad_b := 0
	# 毛巾没有收尾台词（tres 里 lines 为空）→ 第三擦一松手 finish 立刻触发，
	# 空档窗口就在那一瞬间。所以第三擦必须放进采样循环里做，前两擦在外面。
	for i in range(2):
		await _drag(arm_t.global_position, arm_t.global_position + Vector2(170, 20), 12)
		await _settle(0.5)
	var t1 := Time.get_ticks_msec()
	var third := false
	while float(Time.get_ticks_msec() - t1) / 1000.0 < 6.0:
		await get_tree().process_frame
		if not third:
			third = true
			await _drag(arm_t.global_position, arm_t.global_position + Vector2(170, 20), 12)
			continue
		await _maybe_mid("b", basin)
		if basin.visible and not arm.visible \
				and (not towel_ci.visible or towel_ci.modulate.a <= 0.01) \
				and _black.color.a < 0.98:
			bad_b += 1
			await _maybe_bad("b")
	print("[swap] b: bad_frames=%d" % bad_b)
	await _settle(0.4)
	await _capture("swap_%s_b_end" % _tag)

	print("[swap] verdict=box:%d towel:%d" % [bad_a, bad_b])
	if bad_a + bad_b > 0:
		_fail("有 %d + %d 帧「背景还在、交互件已经没了」" % [bad_a, bad_b])
		return
	print("[swap] DONE")
	_restore_save_backup()
	get_tree().quit(0)


## 中帧 = 压黑到约一半、且**上一幕还亮着**的那一帧（只认淡入方向）。
## 淡出时上一幕早换掉了，不能当证据。
func _maybe_mid(label: String, out_act: CanvasItem) -> void:
	if _shot_mid.has(label):
		return
	if out_act.visible and _black.color.a > 0.42 and _black.color.a < 0.62:
		_shot_mid[label] = true
		await _capture("swap_%s_%s_mid" % [_tag, label])


func _maybe_bad(label: String) -> void:
	if _shot_bad.has(label):
		return
	_shot_bad[label] = true
	await _capture("swap_%s_%s_bad" % [_tag, label])


func _wait_level() -> void:
	for i in range(300):
		_entry = LevelDirector.get("_current_entry")
		if _entry != null:
			await _settle(0.4)
			return
		await get_tree().create_timer(0.05, false).timeout
	_fail("关卡没装进来")


func _until(id: StringName) -> Node:
	for i in range(600):
		var acts: Dictionary = LevelDirector.get("_interacts")
		var n := acts.get(id) as Node
		if n != null and bool(n.get("unlocked")) and not bool(n.get("solved")):
			return n
		await get_tree().create_timer(0.05, false).timeout
	return null


func _until_clear() -> void:
	for i in range(400):
		if _black != null and _black.color.a < 0.02:
			return
		await get_tree().create_timer(0.05, false).timeout


func _settle(sec: float) -> void:
	if sec > 0.0:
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
	_move(pos)
	await get_tree().process_frame
	_press(pos)
	await get_tree().process_frame
	_release(pos)
	await get_tree().process_frame


func _drag(from: Vector2, to: Vector2, steps: int) -> void:
	_move(from)
	await get_tree().process_frame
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
	print("[swap] shot -> ", path)


func _fail(msg: String) -> void:
	printerr("[swap] FAIL: " + msg)
	_restore_save_backup()
	get_tree().quit(1)


func _restore_save_backup() -> void:
	GameGlobal.restore_wiped_backup()
