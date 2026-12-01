extends Node
## 策划书 6 回归：3.8 一进来两张卡（醒来 / 睡吧）；拖「醒来」进空后
## 播五句，播完回到选择框且只剩「睡吧」；再拖「睡吧」才收尾黑场。
## 用法：godot --path . --resolution 1280x720 res://tools/sleep_wake_probe.tscn -- --lang=zh|en

const OUT := "res://docs/shots/"
const BLANK := Vector2(650, 570)
const WAKE := Vector2(492, 344)
const SLEEP := Vector2(800, 380)

var _fails := 0
var _prefix := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			Settings.set_language(a.substr(7))
	_prefix = "" if Loc.language().begins_with("zh") else Loc.language() + "_"
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	DisplayServer.window_move_to_foreground()
	await get_tree().process_frame
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	for id in ["mem08b_light", "mem08b_towel", "mem08b_medicine",
			"mem08b_words", "mem08b_wind", "mem08b_lamp"]:
		GameGlobal.mark_interact_done(StringName(id))
	await LevelDirector.start_game(&"memory_08")
	await _wait(1.6)

	# 存档直达时 Sleep 件不会自己 unlock；手动让它可见 + 挂气泡，跟真实进场同构
	var beat := _beat()
	var stage := get_tree().root.find_child("Stage", true, false)
	if beat == null or stage == null:
		_fail("找不到 Sleep / Stage")
		await _done()
		return
	beat.set("visible", true)
	beat.set("modulate", Color.WHITE)
	beat.call("unlock")
	await _wait(0.6)

	_expect("两卡都在", _chip_visible("wake") and _chip_visible("sleep"), true)
	_expect("气泡=选择", _bubble_text(), "“宝宝啊，____。”" if _prefix == "" else "“Baby, ____.”")
	await _shot("wake_1_choice")

	# 选「醒来」：拖进空里，五句开始念
	await _drag(WAKE, BLANK, 0.9)
	await _wait(0.8)
	_expect("醒来已收", _chip_visible("wake"), false)
	await _shot("wake_2_lines")
	# 五句 × (淡入0.36 + hold2.2 + 淡出0.42) ≈ 29.8s，留足余量
	await _wait(31.0)
	_expect("回到选择", _bubble_text(), "“宝宝啊，____。”" if _prefix == "" else "“Baby, ____.”")
	_expect("只剩睡吧", _chip_visible("wake") or not _chip_visible("sleep"), false)
	_expect("未判完成", GameGlobal.is_interact_done(&"mem08b_sleep"), false)
	await _shot("wake_3_back_choice")

	# 再选「睡吧」：这一件才算完成
	await _drag(SLEEP, BLANK, 0.9)
	await _wait(3.5)
	_expect("睡吧完成", GameGlobal.is_interact_done(&"mem08b_sleep"), true)
	await _shot("wake_4_done")
	await _done()


func _beat() -> Node:
	for n in get_tree().root.find_children("*", "Node2D", true, false):
		if n.has_method("resume_after_wake") and n.data != null \
				and String(n.data.interact_id) == "mem08b_sleep":
			return n
	return null


func _chip_visible(id: String) -> bool:
	var beat := _beat()
	if beat == null:
		return false
	for n in beat.get_children():
		if n.has_meta(&"id") and String(n.get_meta(&"id")) == id:
			return n.visible
	return false


func _bubble_text() -> String:
	var b := get_tree().root.find_child("Bubble38", true, false)
	if b == null:
		return ""
	var l := b.get_node_or_null("Text") as Label
	return l.text if l != null else ""


func _expect(name: String, got, want) -> void:
	if got == want:
		print("[sleep-wake] OK ", name, " = ", got)
	else:
		_fails += 1
		print("[sleep-wake] FAIL ", name, " got=", got, " want=", want)


func _fail(name: String) -> void:
	_fails += 1
	print("[sleep-wake] FAIL ", name)


func _done() -> void:
	print("[sleep-wake] ", "PASS" if _fails == 0 else "FAIL(%d)" % _fails)
	get_tree().quit()


func _drag(from: Vector2, to: Vector2, dur: float) -> void:
	_press(from)
	var steps := 16
	for i in range(1, steps + 1):
		await get_tree().create_timer(dur / steps, false).timeout
		_motion(from.lerp(to, float(i) / steps))
	_release(to)


func _press(p: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	e.pressed = true
	e.position = p
	e.global_position = p
	get_viewport().push_input(e, true)


func _motion(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	get_viewport().push_input(e, true)


func _release(p: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	e.pressed = false
	e.position = p
	e.global_position = p
	get_viewport().push_input(e, true)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _shot(name: String) -> void:
	var box := {"drawn": false}
	_await_draw(box)
	for i in range(60):
		if bool(box["drawn"]):
			break
		await get_tree().create_timer(0.016, false).timeout
	RenderingServer.force_draw(true, 1.0 / 60.0)
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(OUT + _prefix + name + ".png")
	print("shot -> ", _prefix + name)


func _await_draw(box: Dictionary) -> void:
	await RenderingServer.frame_post_draw
	box["drawn"] = true
