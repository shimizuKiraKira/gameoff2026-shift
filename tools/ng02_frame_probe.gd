extends Node
## NG2 边框遮挡探针：直接摆 Ward 幕（器材 + 女孩 + 护士 + 气泡），
## 放大中缝两侧，确认边框 z=40 是否真的压住越界素材。

var _entry: Node = null
var _tag := "frame"
var _ztest := false
var _frame_z: int = -1


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a == "--ztest":
			_ztest = true
		elif a.begins_with("--framez="):
			_frame_z = int(a.substr(9))
	LevelDirector.set_dialogue_auto_advance(true)
	await LevelDirector.ensure_ready()
	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()
	GameGlobal._data["completed_ng"] = {
		"ng02a_machine": true,
	}
	GameGlobal.save_game()
	LevelDirector.start_game(&"ng_02_fall", 2)
	for i in range(300):
		await get_tree().process_frame
		_entry = LevelDirector.get("_current_entry")
		if _entry != null:
			break
	if _entry == null:
		printerr("[frame] FAIL: 关卡没装进来")
		GameGlobal.restore_wiped_backup()
		get_tree().quit(1)
		return
	await get_tree().create_timer(0.8, false).timeout
	var stage := _entry.get_node("Stage")
	stage.call("_show_only", _entry.get_node("Acts/Ward"))
	var black := _entry.get_node("BlackoutLayer/Black") as ColorRect
	black.color.a = 0.0
	_entry.get_node("Acts/Ward/LeftCell/DadArt").visible = false
	_entry.get_node("Acts/Ward/LeftCell/Devices").modulate.a = 1.0
	_entry.get_node("Acts/Ward/LeftCell/Devices/Vent/Readings").visible = true
	_entry.get_node("Acts/Ward/LeftCell/Devices/Monitor/Readings").visible = true
	_entry.get_node("Acts/Ward/LeftCell/Nurse").visible = false
	_entry.get_node("Acts/Ward/LeftCell/Nurse").modulate.a = 0.0
	var bubble := _entry.get_node("Overlay/Bubble")
	bubble.visible = true
	# ztest：人为把越界素材抬到 z=50 —— 旧帧 z=40 压不住，新帧 z=100 压得住
	var frame := _entry.get_node("Acts/Ward/Frame") as CanvasItem
	if _frame_z >= 0:
		frame.z_as_relative = false
		frame.z_index = _frame_z
	if _ztest:
		for np in ["Acts/Ward/LeftCell/Devices/Vent", "Acts/Ward/RightCell/ChildArt"]:
			var n := _entry.get_node(np) as CanvasItem
			if n != null:
				n.z_as_relative = false
				n.z_index = 50
	for c in _entry.get_node("Acts/Ward/Interacts").get_children():
		if c is CanvasItem:
			(c as CanvasItem).visible = false
	await get_tree().create_timer(0.5, false).timeout
	await _shot("full")
	await _shot_crop("seam", Rect2i(640, 20, 240, 680))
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
	var path := "res://docs/shots/ng02%s_%s.png" % [_tag, what]
	img.save_png(path)
	print("[frame] shot -> ", path)


func _shot_crop(what: String, r: Rect2i) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	var crop := img.get_region(r)
	crop.resize(r.size.x * 3, r.size.y * 3, Image.INTERPOLATE_NEAREST)
	var path := "res://docs/shots/ng02%s_%s.png" % [_tag, what]
	crop.save_png(path)
	print("[frame] shot -> ", path)
