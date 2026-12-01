extends Node
## 3.8 切语言回归：气泡的「宝宝啊，____。」与白字「睡吧」必须跟着切。
## 先把前六件标完成让景直接停在 3.8，拍一张中文；当场切到英文再拍一张，
## 并断言两处文字都换了。用法（非 headless）：
##   godot --path . --resolution 1280x720 res://tools/sleep_lang_probe.tscn

const OUT := "res://docs/shots/"

var _fails := 0


func _ready() -> void:
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	DisplayServer.window_move_to_foreground()
	await get_tree().process_frame
	Settings.set_language("zh")
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	# 前六件全做完 → 一进关就是 3.8（景按存档摆好，Sleep 交互自己 unlock 出气泡）
	for id in ["mem08b_light", "mem08b_towel", "mem08b_medicine",
			"mem08b_words", "mem08b_wind", "mem08b_lamp"]:
		GameGlobal.mark_interact_done(StringName(id))
	await LevelDirector.start_game(&"memory_08")
	await _wait(1.6)
	# 存档直达 3.8 时 Sleep 件不一定会重放 word_fill_open（见 _apply_save_look），
	# 这里主动把气泡挂上，确保测的是「气泡已经显示中文后再切语言」这条路。
	var stage_node := get_tree().root.find_child("Stage", true, false)
	if stage_node != null:
		stage_node.call("_on_cue", &"word_fill_open")
	var sleep_node := get_tree().root.find_child("Sleep", true, false)
	if sleep_node != null:
		sleep_node.set("visible", true)
		sleep_node.set("modulate", Color.WHITE)
	await _wait(0.5)

	var stage := get_tree().root.find_child("Stage", true, false)
	var bubble_node := get_tree().root.find_child("Bubble38", true, false)
	var bubble: Label = null
	if bubble_node != null:
		bubble = bubble_node.get_node_or_null("Text") as Label
	var chip := _sleep_chip()
	if stage == null or bubble == null or chip == null:
		print("[sleep-lang] FAIL: 找不到 stage / 气泡 / 白字 stage=", stage,
				" bubble=", bubble_node, " chip=", chip)
		if bubble_node != null:
			for c in bubble_node.get_children():
				print("  bubble child: ", c.name, " ", c.get_class())
		get_tree().quit()
		return
	_expect("zh 气泡", bubble.text, "“宝宝啊，____。”")
	_expect("zh 白字", chip.text, "睡吧")
	await _shot("sleep_lang_zh")

	Settings.set_language("en")
	await _wait(0.2)
	_expect("en 气泡", bubble.text, "“Baby, ____.”")
	_expect("en 白字", chip.text, "sleep")
	await _shot("sleep_lang_en")

	Settings.set_language("zh")
	await _wait(0.2)
	_expect("zh 回切气泡", bubble.text, "“宝宝啊，____。”")
	_expect("zh 回切白字", chip.text, "睡吧")
	print("[sleep-lang] ", "PASS" if _fails == 0 else "FAIL(%d)" % _fails)
	get_tree().quit()


## Sleep 交互里那只带 loc_key 的精灵下的 Label（3.8 的白字）
func _sleep_chip() -> Label:
	var root := get_tree().root.find_child("Sleep", true, false)
	if root == null:
		return null
	for n in root.get_children():
		if n.has_meta(&"loc_key") and String(n.get_meta(&"loc_key")) == "sleep":
			for c in n.get_children():
				if c is Label:
					return c
	return null


func _expect(name: String, got: String, want: String) -> void:
	if got == want:
		print("[sleep-lang] OK ", name, " = ", got)
	else:
		_fails += 1
		print("[sleep-lang] FAIL ", name, " got=", got, " want=", want)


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
		img.save_png(OUT + name + ".png")
	print("shot -> ", name)


func _await_draw(box: Dictionary) -> void:
	await RenderingServer.frame_post_draw
	box["drawn"] = true
