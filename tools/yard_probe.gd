extends Node
## 晾衣架关卡探针（开发用）。跑一遍完整流程，逐拍断言 / 截图。
##
##   godot --headless --path . res://tools/yard_probe.tscn
##   godot --path . --resolution 1280x720 res://tools/yard_probe.tscn -- --shots
##   godot --path . --resolution 1280x720 res://tools/yard_probe.tscn -- --shots -- --lang=zh
##
## 断言的顺序就是玩家的顺序：
##   进关（没有台词、没有气泡、只有排序）
##   → 排好（气泡盖住指尖，说「哎呀」）
##   → 气泡散（指尖上已经夹着一只夹子，等玩家点）
##   → 点掉（红光；配置表 1.4 到「哎呀」就结束，这一关不再有收尾台词）
## 任何一步卡住都会 timeout 退出，不会静默挂死。

const OUT := "res://docs/shots/"
const TIMEOUT := 22.0

var _shots: bool = false
var _fail: int = 0


func _ready() -> void:
	_shots = _has("--shots")
	# --lang=zh：用中文再拍一轮，看译文在气泡 / 对话框里排得开不开
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			# 只改这一次运行的语言，不写进玩家设置
			Loc.set_language(a.substr(7))
	await LevelDirector.ensure_ready()
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()

	# --peek=memory_04：只进那一关看一眼
	var peek := _arg("--peek=")
	if not peek.is_empty():
		LevelDirector.set_dialogue_auto_advance(true)
		LevelDirector.start_game(StringName(peek))
		await _wait(3.4)
		await _shot("peek_" + peek)
		get_tree().quit(0)
		return

	LevelDirector.start_game(&"memory_02")
	await _wait_key(&"memory_02")
	await _wait(1.7)

	var laundry := _laundry()
	if laundry == null:
		_fail_and_quit("拿不到 mem02_laundry 交互")
		return
	print("[yard] 指尖 = ", laundry.get("_finger_tip"),
			"  peg = ", laundry.call("peg_point"))

	# ① 进关：没有台词、没有气泡
	var caption: Label = LevelDirector.get("_narration").get_node("Caption")
	_expect(caption.modulate.a < 0.05, "进关时屏幕上还有旁白字幕")
	_expect(not bool(laundry.get("_bubble").is_showing()), "进关时气泡已经出来了")
	_expect(int(laundry.get("_phase")) == 0, "进关时的阶段不是 SORTING")
	await _shot("yard_01_entry")

	# ② 排好 → 气泡盖住指尖
	await _sort_all(laundry)
	_expect(int(laundry.get("_phase")) == 1, "排好之后的阶段不是 CRY")
	if not await _wait_until(func() -> bool: return bool(laundry.get("_bubble").is_showing()), 6.0):
		_fail_and_quit("排好之后气泡没出来")
		return
	await _wait(0.55)
	await _shot("yard_02_cry")

	# 气泡必须真的盖住指尖：指尖在气泡本体的范围内
	var bubble: Node2D = laundry.get("_bubble")
	var body: Rect2 = bubble.get("body")
	var local_tip: Vector2 = laundry.get("_finger_tip") - bubble.position
	_expect(body.has_point(local_tip), "气泡没盖住指尖（指尖在气泡外面）")

	# ③ 气泡散 → 指尖上已经夹着一只夹子（不是「飞过来」的）
	if not await _wait_until(func() -> bool: return bool(laundry.call("peg_is_waiting")), TIMEOUT):
		_fail_and_quit("气泡散掉之后夹子一直没出现")
		return
	await _wait(0.3)
	_expect(bool(laundry.get("_peg").visible), "夹子没显示")
	await _shot("yard_03_peg")

	# ④ 点掉夹子 → 红光 → 台词
	_click(laundry.call("peg_point"))
	if not await _wait_until(func() -> bool: return int(laundry.get("_phase")) == 3, 3.0):
		_fail_and_quit("点夹子没有反应")
		return
	await _wait(1.25)
	await _shot("yard_04_glow")

	# ⑤ 配置表 1.4 到「哎呀」就结束了：点掉夹子之后这一关不该再出任何台词
	var panel: SpeechPanel = LevelDirector.get("_panel")
	await _wait(1.4)
	_expect(not panel.is_showing(), "配置表 1.4 没有收尾台词，底部对话框不该出现")
	await _shot("yard_04b_line")

	# ⑥ 没有台词可点 —— 夹子飞掉之后这一关自己收尾、自己切关
	var deadline := Time.get_ticks_msec() + 16000
	while _key() == &"memory_02" and Time.get_ticks_msec() < deadline:
		await _wait(0.3)
	if _key() == &"memory_02":
		_fail_and_quit("夹子点掉之后这一关没有收尾")

	if _fail == 0:
		print("[yard] OK")
	get_tree().quit(0 if _fail == 0 else 1)


# ---------------------------------------------------------------- 操作

func _laundry() -> Node:
	var map: Dictionary = LevelDirector.get("_interacts")
	return map.get(&"mem02_laundry")


## 按长度从短到长拖到位（走真实鼠标事件，测的是玩家真的能拖）
func _sort_all(laundry: Node) -> void:
	var items: Array = laundry.get("_items")
	var order: Array = []
	for i in range(items.size()):
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		return float(laundry.call("_length_of", a)) < float(laundry.call("_length_of", b)))

	var guard := 0
	while guard < 24:
		guard += 1
		var slots: Array = laundry.get("_slot_of_item")
		var moved := false
		for slot in range(order.size()):
			var idx: int = order[slot]
			if int(slots[idx]) == slot:
				continue
			var sprite: Sprite2D = items[idx]
			var to := Vector2(float(laundry.call("_slot_x", slot)), sprite.global_position.y)
			print("[yard] 拖件 ", idx, " -> 槽 ", slot, " @ ", to)
			await _drag(sprite.global_position, to)
			await _wait(0.25)
			moved = true
			break
		if not moved:
			return


func _drag(from: Vector2, to: Vector2) -> void:
	_move(from)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.position = from
	down.global_position = from
	down.pressed = true
	get_viewport().push_input(down, true)
	for i in range(1, 9):
		_move(from.lerp(to, float(i) / 8.0))
		await get_tree().process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = to
	up.global_position = to
	up.pressed = false
	get_viewport().push_input(up, true)


func _move(pos: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	get_viewport().push_input(mm, true)


func _click(pos: Vector2) -> void:
	_move(pos)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.position = pos
	down.global_position = pos
	down.pressed = true
	get_viewport().push_input(down, true)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = pos
	up.global_position = pos
	up.pressed = false
	get_viewport().push_input(up, true)


# ---------------------------------------------------------------- 工具

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _wait_until(check: Callable, timeout: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t0) < timeout * 1000.0:
		if bool(check.call()):
			return true
		await get_tree().process_frame
	return false


func _wait_key(key: StringName, timeout: float = 40.0) -> void:
	await _wait_until(func() -> bool: return _key() == key, timeout)


func _key() -> StringName:
	var d: Variant = LevelDirector.get("_current_data")
	if d == null:
		return &""
	return (d as LevelData).level_key


func _shot(shot_name: String) -> void:
	if not _shots:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(OUT + shot_name + ".png")
	print("[yard] shot ", shot_name, " -> ", err)


func _expect(ok: bool, msg: String) -> void:
	if ok:
		return
	_fail += 1
	printerr("[yard] FAIL: " + msg)


func _fail_and_quit(msg: String) -> void:
	printerr("[yard] FAIL: " + msg)
	get_tree().quit(1)


func _has(arg: String) -> bool:
	return OS.get_cmdline_user_args().has(arg)


func _arg(prefix: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""
