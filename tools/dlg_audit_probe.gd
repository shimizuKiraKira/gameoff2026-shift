extends Node
## 对话框排版普查用的取图探针（开发用，只读，不改游戏逻辑）。
##
##   godot --path . --resolution 1280x720 res://tools/dlg_audit_probe.tscn -- --case=ng1_big
##   godot --path . --resolution 1280x720 res://tools/dlg_audit_probe.tscn -- --case=ng1_small
##   godot --path . --resolution 1280x720 res://tools/dlg_audit_probe.tscn -- --case=narration
##
## 现有各关探针已经覆盖了大部分对话框；这里只补三张：
##   ng1_big    NG1 标准大气泡（IMG_2695）放在右上格，长句两行
##   ng1_small  NG1 标准小气泡（IMG_2693）放在右格，短句
##   narration  全局底部旁白（NarrationBox）在记忆 3 的分格画面上
##
## 输出：docs/shots/audit_<case>.png

const OUT := "res://docs/shots/"

var _case: String = "ng1_big"
var _entry: Node = null


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--case="):
			_case = a.substr(7)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	DisplayServer.window_move_to_foreground()
	await get_tree().process_frame
	await LevelDirector.ensure_ready()
	Engine.time_scale = 1.0

	match _case:
		"ng1_big", "ng1_small":
			await _run_ng1()
		"narration":
			await _run_narration()
		"speech_panel":
			await _run_speech_panel()
		"ng3_d1", "ng3_d8":
			await _run_ng3()
		_:
			print("[audit] 未知 case：", _case)
			get_tree().quit(1)
			return

	await _settle(0.5)
	RenderingServer.force_draw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(OUT + "audit_%s.png" % _case)
		print("[audit] shot -> ", OUT + "audit_%s.png" % _case)
	else:
		print("[audit] 取图为空")
	get_tree().quit(0)


func _run_ng1() -> void:
	LevelDirector.set_dialogue_auto_advance(true)
	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()
	await LevelDirector.start_game(&"ng_01_hands", 2)
	await _wait_level()
	await _until_intro_free()
	await _settle(0.3)
	var bubble: Node2D = _entry.get_node_or_null("Overlay/Bubble")
	if bubble == null:
		print("[audit] 找不到 NG1 气泡")
		return
	if _case == "ng1_big":
		bubble.call("set_art", true)
		bubble.call("set_box", Rect2(672.0, 98.0, 440.0, 202.0))
		bubble.call("set_font_size", 23)
		bubble.call("show_static", "你自己在这不用害怕哈，奶奶在这……")
	else:
		bubble.call("set_art", false)
		bubble.call("set_box", Rect2(726.0, 214.0, 500.0, 224.0))
		bubble.call("set_font_size", 22)
		bubble.call("show_static", "奶奶在这儿呢。")
	bubble.visible = true
	bubble.modulate.a = 1.0


func _run_narration() -> void:
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	await LevelDirector.start_game(&"memory_03", 1)
	await _wait_level()
	await _settle(1.2)
	LevelDirector.narrate("太阳只有刚升起来的时候才会这样吧？", 6.0, true)


## 底部宽气泡（SpeechPanel）普通版：memory_02 配了 dialogue_bottom，但没有台词数据，
## 正式流程里不会出现。这里强行 narrate 一句，只为检查版式。
func _run_speech_panel() -> void:
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	await LevelDirector.start_game(&"memory_02", 1)
	await _wait_level()
	await _settle(1.0)
	LevelDirector.narrate("先把衣服一件件挂好，再慢慢晾干。", 6.0, true)
	# narrate 把 hold 当成淡入时长传给了 SpeechPanel.say（6s），等它走完再取图
	await _settle(6.5)


## NG3 的 D1..D8：独白式画内小框（29_dialog 底板 + 白字）。
## 不用真的打抢救，进场等黑幕退掉后直接把其中一只摆出来拍。
func _run_ng3() -> void:
	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()
	await LevelDirector.start_game(&"ng_03_rescue", 2)
	await _wait_level()
	await _settle(4.0)
	var veil: ColorRect = _entry.get_node_or_null("Veil")
	if veil != null:
		veil.color.a = 0.0
	var root: Node = _entry.get_node_or_null("Interacts/Rescue1/Dialogues")
	if root == null:
		print("[audit] 找不到 NG3 对话框容器")
		return
	for c in root.get_children():
		c.visible = false
	var which := "D1" if _case == "ng3_d1" else "D8"
	var d: Node2D = root.get_node_or_null(which)
	if d == null:
		print("[audit] 找不到 ", which)
		return
	d.visible = true
	d.modulate.a = 1.0


func _wait_level() -> void:
	for i in range(240):
		await get_tree().process_frame
		var e: Node = LevelDirector.get("_current_entry")
		if e != null:
			_entry = e
			await _settle(0.4)
			return
	print("[audit] 关卡没装进来")


func _until_intro_free() -> void:
	var blk: ColorRect = _entry.get_node_or_null("BlackoutLayer/Black")
	for i in range(400):
		if blk != null and blk.color.a < 0.02:
			return
		await get_tree().create_timer(0.05, false).timeout


func _settle(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout
