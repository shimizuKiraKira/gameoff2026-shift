extends Node
## 二周目「纯黑填充条」排查/回归探针：把每一幕单独摆出来整帧出图，
## 方便肉眼比对中缝那几条 bar 是不是还是一片死黑（RGB 全 0）。
##
##   godot --path . --resolution 1280x720 res://tools/ng_ink_bar_probe.tscn -- --level=ng01 --tag=before
##   godot --path . --resolution 1280x720 res://tools/ng_ink_bar_probe.tscn -- --level=ng02 --tag=before
##
## 出图：docs/shots/ngink_<tag>_<act>.png

var _entry: Node = null
var _level := "ng01"
var _tag := "ink"
var _fails := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--level="):
			_level = a.substr(8)
		elif a.begins_with("--tag="):
			_tag = a.substr(6)

	LevelDirector.set_dialogue_auto_advance(true)
	await LevelDirector.ensure_ready()

	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()
	GameGlobal._data["completed_ng"] = {}
	GameGlobal.save_game()

	var key: StringName = &"ng_01_hands" if _level == "ng01" else &"ng_02_fall"
	LevelDirector.start_game(key, 2)
	for i in range(300):
		await get_tree().process_frame
		_entry = LevelDirector.get("_current_entry")
		if _entry != null:
			break
	if _entry == null:
		printerr("[ngink] FAIL: 关卡没装进来")
		GameGlobal.restore_wiped_backup()
		get_tree().quit(1)
		return
	await get_tree().create_timer(0.8, false).timeout

	var stage := _entry.get_node("Stage")
	var black := _entry.get_node("BlackoutLayer/Black") as ColorRect
	black.color.a = 0.0
	var bubble := _entry.get_node_or_null("Overlay/Bubble")
	if bubble != null:
		bubble.visible = false
	var bubbles := _entry.get_node_or_null("Overlay/Bubbles")
	if bubbles != null:
		bubbles.visible = false

	var acts: Array = []
	if _level == "ng01":
		_entry.get_node("Acts/Slide").position.x = 0.0
		acts = ["Cabinet", "Basin", "Arm", "Slide"]
	else:
		acts = ["Ward", "Sky", "Cabinet", "Final"]
	for act_name in acts:
		var act := _entry.get_node("Acts/" + act_name) as Node2D
		stage.call("_show_only", act)
		var cab_cell := act.get_node_or_null("CabCell") as CanvasItem
		if cab_cell != null:
			cab_cell.modulate.a = 1.0
		var interacts := act.get_node_or_null("Interacts")
		if interacts != null:
			for c in interacts.get_children():
				if c is CanvasItem:
					(c as CanvasItem).visible = false
		black.color.a = 0.0
		await get_tree().create_timer(0.45, false).timeout
		black.color.a = 0.0
		await _shot(act_name.to_lower())

	GameGlobal.restore_wiped_backup()
	get_tree().quit(0)


func _shot(what: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	var path := "res://docs/shots/ngink_%s_%s.png" % [_tag, what]
	img.save_png(path)
	print("[ngink] shot -> ", path)
